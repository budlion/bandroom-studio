import SwiftUI

@main @MainActor struct IdeasCheck {
  static func check(_ value: Bool, _ name: String) throws {
    guard value else { throw OpusError("FAILED " + name) }
    print("PASS", name)
    fflush(stdout)
  }
  static func rejects(_ name: String, _ action: () throws -> Void) throws {
    do { try action() } catch {
      try check(true, name)
      return
    }
    throw OpusError("Unexpected success " + name)
  }
  static func spin(_ deadline: Double = 10, until: () -> Bool) throws {
    let end = Date().addingTimeInterval(deadline)
    while !until() && Date() < end { RunLoop.current.run(until: Date().addingTimeInterval(0.005)) }
    if !until() { throw OpusError("Timed out waiting for the main run loop") }
  }
  static func live(_ s: Studio, _ d: Desk3, _ a: Candidate3) throws {
    typealias Message = LiveControl.Message
    final class Box: @unchecked Sendable { var result: Result<Message, Error>? }
    func request(_ action: String, _ data: Message = [:]) throws -> Message {
      var command = data
      command["action"] = action
      let payload = command
      let box = Box()
      DispatchQueue.global().async {
        let result = Result { try LiveControl.request(payload) }
        DispatchQueue.main.async { box.result = result }
      }
      try spin { box.result != nil }
      return try box.result!.get()
    }
    guard ProcessInfo.processInfo.environment["BANDROOM_SOCKET_DIR"] != nil else {
      throw Failure.invalid
    }
    d.sheet = .assistant
    d.invitation = a.selection
    try LiveControl.shared.start(s, proposalsOnly: true)
    defer {
      LiveControl.shared.stop()
      d.sheet = nil
    }
    try rejects("cannot upgrade an active proposal socket") { try LiveControl.shared.start(s) }
    try check(
      try request("studioProposalContext")["ok"] as? Bool == false, "expired invitation rejected")
    d.inviteDeadline = Date().addingTimeInterval(300)
    let context = try request("studioProposalContext")
    try check(context["ok"] as? Bool == true && context["context"] != nil, "live redacted context")
    let revision = d.revision
    try check(
      AgentCapabilities3.invitationActions == ["studioProposalContext", "studioPropose"]
        && AgentCapabilities3.fullActions.isDisjoint(with: AgentCapabilities3.invitationActions),
      "invitation and full-control actions stay separate")
    let forbidden = AgentCapabilities3.fullActions.union([
      "studioScript", "studioAccept", "studioAcceptProposal", "studioDevices", "devices",
      "connectMIDI", "selectInput", "selectOutput", "microphone", "studioRecord", "capabilities",
    ])
    for op in forbidden.sorted() {
      try check(try request(op)["ok"] as? Bool == false, "proposal socket blocks " + op)
    }
    let edits: [Message] = [["op": "title", "name": "Unexpected mutation"]]
    let write: Message = ["revision": revision.uuidString, "edits": edits]
    let denied = try request("studioApply", write)
    let capture = try request("record", ["enabled": true, "track": 0, "bar": 1])
    let extended = try request("studioProposalContext", ["devices": true])
    try check(
      denied["ok"] as? Bool == false && capture["ok"] as? Bool == false
        && extended["ok"] as? Bool == false && d.revision == revision && !s.rec
        && d.incomingIdea == nil, "well-formed write and recording rejected before side effects")
    let patch = try JSONSerialization.jsonObject(with: JSONEncoder().encode(a.proposal))
    try check(
      try request("studioPropose", ["proposal": patch, "play": true])["ok"] as? Bool == false,
      "cannot smuggle playback into a proposal")
    let response = try request("studioPropose", ["proposal": patch])
    try check(
      response["ok"] as? Bool == true && d.incomingIdea?.id == a.id && !d.playing,
      "one pending preview, no automatic playback")
    try check(
      try request("studioPropose", ["proposal": patch])["ok"] as? Bool == false, "no replacement")
    LiveControl.shared.stop()
    try check(d.invitation == nil && d.incomingIdea == nil, "revocation clears untrusted input")
  }

  static func snapshot<V: View>(_ name: String, _ scene: V, _ width: CGFloat, _ height: CGFloat)
    throws
  {
    let prefs = UserDefaults(suiteName: "bandroom.temporary." + UUID().uuidString)!
    prefs.set(StudioSkin.candy.rawValue, forKey: StudioSkin.key)
    let root = scene.frame(width: width, height: height)
      .environment(\.studioSkin, .candy).environment(\.colorScheme, .dark)
      .tint(StudioSkin.candy.accent).fontDesign(.rounded).background(StudioSkin.candy.panel)
      .defaultAppStorage(prefs)
    let view = NSHostingView(rootView: root)
    let window = NSWindow(
      contentRect: NSRect(x: 0, y: 0, width: width, height: height),
      styleMask: [.borderless], backing: .buffered, defer: false)
    window.appearance = NSAppearance(named: .darkAqua)
    window.contentView = view
    view.layoutSubtreeIfNeeded()
    RunLoop.current.run(until: Date().addingTimeInterval(0.52))
    guard let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds) else {
      throw Failure.invalid
    }
    view.cacheDisplay(in: view.bounds, to: bitmap)
    guard let data = bitmap.representation(using: .png, properties: [:]) else {
      throw Failure.invalid
    }
    try data.write(to: URL(filePath: name + ".png"))
    try check(data.count > 5000, "render " + name)
  }

  static func checkRequests(_ song: Opus, _ scope: Selection3) throws {
    let blocked = [
      "不要留白", "别渐强", "无需呼应", "两声部呼应后渐强", "don't soften",
      "don’t make more space", "not a crescendo", "less space", "soften and swell",
    ]
    try check(
      blocked.allSatisfy { PhrasePlanner3.inspect($0) == .clarify },
      "negated and conflicting requests need clarification")
    try check(
      ["加一段前奏", "something different", "software update", "spaceless"].allSatisfy {
        PhrasePlanner3.inspect($0) == .unknown
      }, "unsupported instructions and English substrings stay unknown")
    try check(
      PhrasePlanner3.inspect("  ") == .manual
        && PhrasePlanner3.inspect("请把古筝轻奏") == .recognized(.soften)
        && PhrasePlanner3.inspect("call and response") == .recognized(.reply),
      "only an empty request uses the picker")
    let safe = IdeaSession3()
    for request in [blocked[0], "less space", "play jazz", "more space then crescendo"] {
      safe.generate(song, scope: scope, prompt: request, model: false, method: .space)
      try spin { !safe.busy }
      try check(
        safe.ideas.isEmpty && safe.clips.isEmpty && !safe.status.isEmpty,
        "no silent fallback for " + request)
    }
    var test = song
    test.parts[0].mute = true
    try rejects("muted selection") { try Audition3.preflight(test, scope) }
    test = song
    test.parts.append(song.parts[0].duplicate())
    test.parts[1].solo = true
    try rejects("solo outside selection") { try Audition3.preflight(test, scope) }
    test.parts[1].solo = false
    test.parts[1].au = "external"
    try rejects("AU on unselected track") { try Audition3.preflight(test, scope) }
    test.parts[1].au = nil
    test.parts[1].auInstrument = "external"
    try rejects("AU instrument on unselected track") { try Audition3.preflight(test, scope) }
    test = song
    test.parts[0].volume = 0
    try rejects("zero fader") { try Audition3.preflight(test, scope) }
    test.bars = Array(repeating: Bar3(n: 4, d: 4, bpm: 60, endBPM: 60), count: 23)
    test.parts[0].volume = 1
    let long = try Selection3(test, base: scope.base, first: 0, count: 22, tracks: scope.tracks)
    try rejects("90 second limit includes surrounding context") {
      try Audition3.preflight(test, long)
    }
    // Do not decide audibility from a fader alone. Automation can override it.
    test = song
    test.parts[0].point("expression", Knot3(beat: 0, value: 0))
    let quiet = try Idea3.soften.plan(test, in: scope)
    let silent = try Audition3.render(test, [quiet])
    try check(silent.allSatisfy { $0.blocked != nil }, "silent renders cannot qualify")
    test.parts.append(song.parts[0].duplicate())
    let unchanged = try Idea3.soften.plan(test, in: scope)
    safe.prepare(test, [unchanged], origin: "test")
    try spin(40) { !safe.busy }
    safe.confirmExternal()
    try check(
      safe.clips.count == 2 && safe.clips[0].blocked == nil && safe.clips[1].blocked != nil
        && safe.clips[0].wav == safe.clips[1].wav && safe.exportStamp == nil && !safe.canKeep,
      "audible accompaniment cannot qualify an identical candidate")
  }

  static func main() throws {
    _ = NSApplication.shared
    try pluginChecks()
    try learningChecks()
    if CommandLine.arguments.contains("--lessons") { try learningSnapshots() }
    for motion in StudioMotion3.allCases {
      try check(
        motion.seconds(reduced: true) == 0 && motion.curve(reduced: true) == nil
          && (0.05...0.25).contains(motion.seconds(reduced: false)),
        "bounded and reduced motion \(motion)")
    }
    var camera = BlueprintViewport3(zoom: 0.6, pan: CGPoint(x: 240, y: 99))
    let anchor = CGPoint(x: 530, y: 310)
    let fixed = camera.world(anchor)
    let target = camera.zoomed(to: 2.4, around: anchor)
    let origin = camera
    let flight = BlueprintFlight3(start: origin, end: target, began: 2, duration: 0.24)
    let before = flight.sample(at: 1.99)
    try check(!before.finished && before.camera.pan == origin.pan, "A stale display tick cannot rewind the camera")
    for hz in [30, 60, 90, 120] {
      var previous = origin.zoom
      for i in 0...hz {
        let t = 2.0 + Double(i) / Double(hz)
        let frame = flight.sample(at: t)
        let point = frame.camera.screen(fixed)
        guard frame.camera.zoom >= previous, frame.camera.zoom <= target.zoom,
          hypot(point.x - anchor.x, point.y - anchor.y) < 1e-7,
          frame.finished == (t >= flight.began + flight.duration)
        else { throw OpusError("Display cadence changed the camera trajectory") }
        previous = frame.camera.zoom
      }
      try check(previous == target.zoom, "Camera lands at the target at \(hz) Hz")
    }
    let jumped = flight.sample(at: 3)
    let reduced = BlueprintFlight3(start: origin, end: target, began: 2, duration: 0).sample(at: 2)
    try check(jumped.finished && jumped.camera.pan == target.pan && reduced.finished
      && reduced.camera.zoom == target.zoom, "Late and reduced-motion ticks finish exactly")
    for i in 0...120 {
      let frame = origin.interpolated(to: target, fraction: CGFloat(i) / 120)
      let point = frame.screen(fixed)
      guard frame.zoom >= camera.zoom && hypot(point.x - anchor.x, point.y - anchor.y) < 1e-7
      else { throw OpusError("Camera drift or overshoot") }
      let port = CGPoint(x: 81, y: 330)
      let back = frame.world(frame.screen(port))
      guard hypot(port.x - back.x, port.y - back.y) < 1e-7 else { throw Failure.invalid }
      camera = frame
    }
    try check(
      camera.pan == target.pan && camera.zoom == target.zoom,
      "121 camera frames preserve anchor and hit testing")
    for i in 0..<100 {
      let to = camera.zoomed(to: i.isMultiple(of: 2) ? 0.25 : 2.8, around: anchor)
      camera = camera.interpolated(to: to, fraction: 0.32)
    }
    let held = camera.screen(fixed)
    try check(
      hypot(held.x - anchor.x, held.y - anchor.y) < 1e-6, "100 rapid zoom reversals without drift")
    let s = Studio(restore: false)
    s.enMode = true
    let d = Desk3(vault: nil)
    s.desk = d
    let folder = URL(filePath: FileManager.default.currentDirectoryPath)
      .appending(path: "ideas-" + UUID().uuidString)
    let store = Vault3(folder)
    defer { try? FileManager.default.removeItem(at: folder) }
    var j = try Opus.from(.jade()).checked()
    j.title = "private title"
    for i in j.parts.indices { j.parts[i].name = "private track" }
    j.bars[48].label = "private label"
    try store.store(j)
    try store.store(j, version: true)
    try store.store(j)
    let sizes = store.sizes()
    try check(
      sizes.count == 3 && sizes["previous.json"] == sizes["current.json"]
        && sizes["current.json"] == Int64(try Data(contentsOf: store.current).count),
      "actual current, previous and named version sizes")
    try Data([0]).write(to: store.current)
    try check(store.load()?.0 == j, "interrupted write recovers previous project")
    let restored = Desk3(vault: store)
    s.desk = restored
    let revision = restored.revision
    let tracks = Set(j.parts.filter { [7, 8].contains($0.instrument) }.map(\.id))
    let scope = try Selection3(j, base: revision.uuidString, first: 48, count: 4, tracks: tracks)
    let data = try JSONSerialization.data(withJSONObject: scope.context(j))
    let text = String(decoding: data, as: UTF8.self)
    try check(
      scope.start == 192 && scope.end == 208 && !text.contains("private")
        && !text.contains("zones") && !text.contains("clips") && !text.contains("audio")
        && !text.contains("plugin"), "context excludes project, filenames, media and labels")
    let a = try Idea3.space.plan(j, in: scope)
    let b = try Idea3.reply.plan(j, in: scope)
    let both = try a.merged(b, from: j)
    try check(
      [a, b, both].map { $0.changes.count } == [5, 6, 11], "Jade bars 49–52, zheng and erhu only")
    try check(
      both.score.parts.filter { !tracks.contains($0.id) }
        == j.parts.filter { !tracks.contains($0.id) }
        && both.score.bars == j.bars && both.score.master == j.master
        && both.score.halls == j.halls,
      "locked parts, tempo, reverb and master unchanged")
    try rejects("conflicting merge") { _ = try a.merged(a, from: j) }
    try rejects("no unsolicited mix fields") {
      var obj =
        try JSONSerialization.jsonObject(with: JSONEncoder().encode(a.proposal)) as! [String: Any]
      obj["mix"] = 1
      _ = try NoteProposal3.parse(JSONSerialization.data(withJSONObject: obj))
    }
    let changed = a.proposal.edits[0]
    let locked = j.parts.first { !tracks.contains($0.id) && !$0.notes.isEmpty }!
    func deny(_ edit: NoteProposal3.Edit, _ label: String) throws {
      try rejects(label) {
        _ = try Candidate3(
          j, scope, NoteProposal3(base: scope.base, edits: [changed, edit]), name: "")
      }
    }
    try deny(.init(locked.id, locked.notes[0].id), "lock protects even a late operation")
    var note = Tone3(pitch: 64, start: 207, duration: 2)
    try deny(.init(changed.trackId, note.id, note), "new note crosses end")
    note.start = 191
    var late = note
    late.start = 206
    late.lag = 0.05
    try deny(.init(changed.trackId, late.id, late), "lag cannot move a gate across the barline")
    var crossing = j
    crossing.parts[crossing.parts.firstIndex { $0.id == changed.trackId }!].notes.append(note)
    try rejects("existing sustain crosses start") {
      _ = try Candidate3(
        crossing, scope, .init(base: scope.base, edits: [.init(changed.trackId, note.id)]), name: ""
      )
    }
    try live(s, restored, a)
    try rejects("A is not permission to accept A+B") { try restored.adopt(both, auditioned: a.id) }
    try check(
      restored.score == j && restored.revision == revision && restored.undo.isEmpty
        && restored.redo.isEmpty && store.sizes()["current.json"] == 1,
      "rejection leaves history and autosave untouched")
    try restored.adopt(both, auditioned: both.id)
    try check(restored.score == both.score && restored.undo == [j], "atomic acceptance")
    restored.history(false)
    try check(
      restored.score == j && restored.undo.isEmpty && restored.redo.count == 1,
      "undo exact candidate")
    try rejects("old proposals invalid after undo") { try restored.adopt(a, auditioned: a.id) }
    restored.save(now: true)
    s.desk = d
    var song = Opus()
    song.bars = [Bar3(n: 3, d: 8, bpm: 108, endBPM: 136), Bar3(n: 2, d: 4), Bar3(n: 5, d: 8)]
    song.parts[0].notes = (0..<5).map { Tone3(pitch: 60 + $0, start: Double($0), duration: 0.4) }
    let bounce = try Render3.render(song)
    let wave = try bounce.wav(rate: 44100, bits: 16)
    let loop = BarLoop3(first: 1, count: 2)
    let bytes = try loop.slice(wave, clock: song.clock)
    let start = sampleFrame(song.clock.times[1]) * 4 + 44
    let body = bytes.dropFirst(44)
    var repeated = Data()
    for _ in 0..<20 { repeated.append(body) }
    try check(
      body == wave[start...] && repeated.count == (wave.count - start) * 20,
      "20 identical loop buffers at mixed meter and ramp boundaries")
    try rejects("invalid loop") {
      _ = try BarLoop3(first: 3, count: 1).slice(wave, clock: song.clock)
    }
    d.install(song)
    d.setLoop(loop)
    try check(d.loop == loop, "Playback loop is active before export")
    try check(
      try Render3.render(d.score).wav(rate: 44100, bits: 16) == wave, "loop leaves export unchanged"
    )
    d.change { $0.name = "Changed" }
    try check(d.loop == nil, "edits clear playback loop")
    let small = try Selection3(
      d.score, base: d.revision.uuidString, first: 0, count: 3, tracks: [d.focus])
    try checkRequests(d.score, small)
    let session = IdeaSession3()
    try check(
      PhrasePlanner3.local("柔和一点") == .soften && PhrasePlanner3.local("more space") == .space,
      "bilingual local intent planning")
    print("On-device model available:", PhrasePlanner3.available)
    session.generate(d.score, scope: small, prompt: "soften", model: false, method: .space)
    try spin(40) { !session.busy }
    try check(
      session.clips.count == 3 && session.ideas.first?.name == Idea3.soften.title
        && session.heard.isEmpty && !session.listening,
      "original and two local takes without autoplay")
    let levels = session.clips.map { $0.lufs + 20 * log10(Double($0.gain)) }
    try check(
      levels.max()! - levels.min()! < 0.5 && session.clips.allSatisfy { $0.gain <= 1 },
      "attenuation-only match within 0.5 LU")
    let marker = sampleFrame(d.score.clock.times[1])
    try check(
      small.offset(at: 1) == Double(marker) / 44100 && small.offset(at: 3) == nil,
      "comparison marker follows the mixed-meter tempo map")
    guard let stamp = session.exportStamp else { throw Failure.invalid }
    session.compareBar = 1
    session.status = "stale player status"
    session.select(2)
    session.recordExport(stamp)
    session.confirmExternal()
    try check(
      session.compareBar == 1 && session.status != "stale player status"
        && !session.canKeep && session.heard.isEmpty, "B cannot use A's external audition")
    session.select(1)
    session.confirmExternal()
    try check(session.canKeep && session.heard.count == 1, "external confirmation binds exact take")
    session.select(0)
    try check(!session.canKeep && session.exportStamp == nil, "the original cannot be accepted")
    session.reset()
    session.recordExport(stamp)
    try check(session.exported.isEmpty && session.heard.isEmpty, "expired export callback ignored")
    session.generate(d.score, scope: small, prompt: "", model: false, method: .swell)
    session.reset()
    RunLoop.current.run(until: Date().addingTimeInterval(0.10))
    try check(
      session.clips.isEmpty && session.ideas.isEmpty && !session.busy,
      "late result cannot survive cancellation")
    let prior = s.song.events.map(\.id)
    s.mode = 2
    s.openInstruments(0)
    try check(
      !s.producing && s.mode == 0 && s.full && s.track == 0 && prior == s.song.events.map(\.id),
      "Studio opens full instrument directly without altering the stage song")
    var pitches = Set<Int>()
    let piano = PerformanceKeys(track: 0)
    for octave in piano.lower...piano.upper {
      let visible = PianoWindow3.notes(octave: octave, window: 2, large: true)
      let zones = keys(visible, 336, 394, true)
      let notes = Set(zones.map(\.n))
      let hints = Set(piano.pianoHints(octave: octave).keys)
      pitches.formUnion(notes)
      try check(
        zones.count == 26 && notes == Set(visible) && hints.isSubset(of: notes)
          && zones.filter { $0.n == visible[12] }.count == 2
          && zones.filter { !black($0.n) }.allSatisfy {
            $0.rect.width >= 42 && $0.rect.height == 197
          },
        "double keyboard large keys, shared boundary pitch and all hints at register \(octave)")
      for zone in zones {
        let target = CGPoint(x: zone.rect.midX, y: zone.rect.maxY - 4)
        guard zones.last(where: { $0.rect.contains(target) })?.n == zone.n else {
          throw Failure.invalid
        }
      }
    }
    try check(pitches == Set(21...108), "large double keyboard still reaches 88 pitches")
    for frame in [
      CGSize(width: 446, height: 550), CGSize(width: 1156, height: 572),
      CGSize(width: 1720, height: 820),
    ] {
      let nodes = BlueprintViewport3.layout(s.song.rig, in: frame)
      let boxes = nodes.map { BlueprintViewport3.box($0.key, at: $0.value) }
      let view = BlueprintViewport3.fit(boxes, in: frame)
      for box in boxes {
        let start = view.screen(box.origin)
        let end = view.screen(CGPoint(x: box.maxX, y: box.maxY))
        guard
          start.x >= 23.99 && start.y >= 23.99 && end.x <= frame.width - 23.99
            && end.y <= frame.height - 23.99
        else { throw OpusError("Clipped node") }
        let enlarged = view.zoomed(to: 2.3, around: start)
        let origin = enlarged.world(start)
        guard hypot(origin.x - box.minX, origin.y - box.minY) < 1e-6 else { throw Failure.invalid }
      }
      try check(
        boxes.count == s.song.rig.pedals.count + 2,
        "all nodes visible, zoom preserves anchor at width \(frame.width)")
    }
    if CommandLine.arguments.contains("--preview") {
      var deskSong = try Opus.from(.jade()).checked()
      d.install(deskSong)
      d.focus = deskSong.parts.first { $0.instrument == 0 }!.id
      d.tab = 5
      try snapshot("Tone", TonePanel3(d: d) {}, 940, 244)
      try snapshot("Studio", StudioView3(s: s, d: d), 1380, 860)
      try snapshot("Piano", Rack(s: s), 1320, 720)
      try snapshot("Compact", Rack(s: s), 390, 760)
      s.split = true
      try snapshot("Double", Rack(s: s), 1110, 750)
      s.select(1, 0)
      s.sheet = "blueprint"
      try snapshot("Graph", Rack(s: s), 1180, 720)
      try snapshot("GraphSmall", Rack(s: s), 470, 700)
      s.sheet = ""
      deskSong.parts[0].rig = s.song.rig
      d.install(deskSong)
      d.sheet = .rig
      try snapshot("DeskGraph", StudioView3(s: s, d: d), 1200, 750)
      d.sheet = nil
      d.seek(192)
      try snapshot("Arrange", IdeaDesk3(s: s, d: d), 630, 620)
      try snapshot("ArrangeCompact", IdeaDesk3(s: s, d: d), 390, 700)
    }
  }
}
