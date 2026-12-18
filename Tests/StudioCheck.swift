import AVFoundation
import SwiftUI

@main struct StudioCheck {
  @MainActor private static func checkWAVTail(_ check: (Bool, String) throws -> Void) throws {
    let desk = Desk3(vault: nil)
    var score = Opus()
    score.bars = [Bar3(n: 1, bpm: 120, endBPM: 120)]
    score.parts[0].notes = [Tone3(pitch: 60, start: 0, duration: 1)]
    desk.install(score)
    let revision = desk.revision
    let depth = desk.undo.count
    try check(desk.wavTail == 0, "WAV decay defaults to off")
    desk.wavTail = 1
    for format in ["wav", "stem"] {
      desk.saving = false
      desk.bounce(format)
      let deadline = Date().addingTimeInterval(15)
      while desk.progress != nil && Date() < deadline {
        RunLoop.current.run(until: Date().addingTimeInterval(0.01))
      }
      let frames = Int(1.5 * Double(desk.rate))
      try check(desk.error.isEmpty && desk.saving &&
        desk.output.data.count == 44 + frames * 2 * (desk.bits / 8), "WAV tail in " + format)
    }
    try check(desk.score == score && desk.undo.count == depth && desk.revision == revision,
      "WAV tail leaves the editing session unchanged")
  }

  private static func checkPianoHints(_ check: (Bool, String) throws -> Void) throws {
    let piano = PerformanceKeys(track: 0)
    let middle = piano.pianoHints(octave: 5)
    try check(
      middle[60] == "A" && middle[61] == "C" && middle[72] == "K/Q"
        && middle[73] == "2" && middle[84] == "I" && middle.count == 25,
      "white and black piano hints, including K/Q")
    var reached = Set<Int>()
    for octave in piano.lower...piano.upper {
      let hints = piano.pianoHints(octave: octave)
      reached.formUnion(hints.keys)
      for (index, key) in PerformanceKeys.letters.enumerated() {
        let matches = hints.filter { $0.value.split(separator: "/").contains(Substring(key.uppercased())) }
        let target = piano.note(index: index, shift: false, octave: octave)
        guard matches.count == (target == nil ? 0 : 1), matches.keys.first == target else {
          throw OpusError("Incorrect piano hint for \(key) at octave \(octave)")
        }
      }
    }
    try check(reached == Set(21...108), "octave changes reach all 88 notes and omit silent keys")
    try check((1..<cn.count).allSatisfy { PerformanceKeys(track: $0).pianoHints(octave: 5).isEmpty },
      "hints are piano-only")
  }

  @MainActor private static func checkTempoBridge(_ check: (Bool, String) throws -> Void) throws {
    let desk = Desk3(vault: nil)
    var source = Opus()
    source.bars = [Bar3(n: 3, label: "A"), Bar3(n: 5, label: "B")]
    desk.install(source)
    let revision = desk.revision
    let depth = desk.undo.count
    let edit: [String: Any] = [
      "op": "tempoRamp", "bar": 0, "count": 2, "bpm": 120, "endBPM": 80,
    ]
    var message: [String: Any] = [
      "action": "studioPreview", "revision": revision.uuidString, "edits": [edit],
    ]
    _ = try desk.remote(message)
    try check(desk.revision == revision && desk.score == source && desk.undo.count == depth,
      "tempo preview preserves the session")
    message["action"] = "studioApply"
    var invalid = edit
    invalid["count"] = 3
    message["edits"] = [edit, invalid]
    let rejected = (try? desk.remote(message)) == nil
    try check(rejected && desk.revision == revision && desk.score == source && desk.undo.count == depth,
      "invalid tempo range rejects the entire patch")
    message["edits"] = [edit]
    _ = try desk.remote(message)
    let scripted = try source.scripted("studio.tempoRamp(0,2,120,80)")
    try check(desk.score == scripted && desk.score.bars[1].bpm == 105 && desk.undo.count == depth + 1,
      "script and bridge agree on one mixed-meter ramp")
    _ = try desk.remote(["action": "studioUndo", "revision": desk.revision.uuidString])
    try check(desk.score == source && desk.undo.count == depth, "undo the entire tempo ramp in one step")
  }

  @MainActor private static func checkStageMIDI(_ check: (Bool, String) throws -> Void) throws {
    // Drive the performance callback and pull samples from the stage mixer
    // directly. No port scan, device connection or audio engine start.
    let stage = Studio(restore: false)
    stage.producing = false
    stage.select(0, 0)
    let input = Keyboard3()
    stage.bindPerformanceMIDI(input)
    func send(_ kind: Int, _ channel: Int, _ a: Int, _ b: Int = 0) {
      input.event(mach_absolute_time(), kind, channel, a, b)
    }
    let count = stage.song.events.count
    stage.velocity = 33
    send(9, 0, 60, 111)
    try check(!input.monitor && stage.held.count == 1 && stage.held.values.first?.v == 111
      && stage.velocity == 33, "stage uses one MIDI voice and preserves hardware velocity")
    var samples = [Float](repeating: 0, count: 4096)
    samples.withUnsafeMutableBufferPointer { stage.audio.mix.fill($0) }
    try check(samples.allSatisfy(\.isFinite) && samples.contains { abs($0) > 0.0001 },
      "stage piano MIDI produces audio without a hardware output")
    send(11, 0, 64, 127)
    send(9, 0, 60, 0)
    send(9, 1, 60, 84)
    try check(stage.held.count == 2, "pedal sustain and overlapping notes on separate channels")
    send(11, 0, 64, 0)
    try check(stage.held.count == 1 && stage.held.values.first?.v == 84, "pedal release is scoped")
    send(11, 1, 64, 90)
    send(8, 1, 60)
    send(9, 1, 60, 92)
    send(11, 1, 121)
    try check(stage.held.count == 1 && stage.held.values.first?.v == 92 && stage.midiPedals.isEmpty,
      "controller reset releases sustained notes but keeps a retriggered key")
    send(11, 1, 123)
    send(9, 15, 108, 127)
    send(11, 15, 120)
    send(9, 0, 109, 99)
    send(9, 0, 20, 99)
    try check(stage.held.isEmpty, "stage all notes off, all sound off and piano range")
    stage.held[-1] = Note(t: 0, n: 60, s: -1, d: 1)
    send(9, 0, 60, 112)
    send(11, 0, 64, 127)
    input.onDisconnect?()
    try check(stage.held.count == 1 && stage.held[-1] != nil && stage.midiPedals.isEmpty,
      "MIDI disconnect preserves computer keys")
    stage.releaseAll()
    stage.sheet = "tone"
    send(9, 0, 61, 78)
    stage.sheet = ""
    try check(stage.held.isEmpty && !stage.dirty && stage.song.events.count == count,
      "monitoring never writes to the score or plays over a modal editor")
    send(9, 0, 21, 70)
    send(11, 0, 64, 127)
    stage.select(3, 0)
    try check(stage.held.isEmpty && stage.midiPedals.isEmpty, "track changes clear pedal and voices")
    send(9, 9, 38, 72)
    try check(stage.held.values.first?.n == 1, "stage drum kit translates MIDI key numbers")
    stage.select(0, 0)
    stage.rec = true
    stage.limit = 16
    stage.origin = stage.audio.mix.now
    send(9, 0, 60, 72)
    send(11, 0, 64, 127)
    send(8, 0, 60)
    stage.audio.mix.advance(to: stage.origin + sampleFrame(2 * stage.song.step))
    send(11, 0, 64, 0)
    stage.rec = false
    try check(stage.song.events.count == count + 1 && stage.song.events.last?.v == 72
      && stage.song.events.last?.d == 2, "explicit stage recording captures pedal length and velocity")
  }

  @MainActor static func main() throws {
    func check(_ value: Bool, _ name: String) throws {
      if !value { throw OpusError("FAILED " + name) }
      print("PASS", name)
      fflush(stdout)
    }
    _ = NSApplication.shared
    let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
    let folder = root.appendingPathComponent("test-" + UUID().uuidString)
    let store = Vault3(folder)
    defer { try? FileManager.default.removeItem(at: folder) }
    let s = Studio(restore: false)
    let d = Desk3(vault: nil)
    s.desk = d
    if CommandLine.arguments.contains("--serve") {
      guard let socketDir = ProcessInfo.processInfo.environment["BANDROOM_SOCKET_DIR"] else {
        throw Failure.invalid
      }
      try LiveControl.shared.start(s)
      defer { LiveControl.shared.stop() }
      let deadline = Date().addingTimeInterval(30)
      while Date() < deadline && !FileManager.default.fileExists(atPath: socketDir + "/stop") {
        RunLoop.current.run(until: Date().addingTimeInterval(0.05))
      }
      return
    }
    try checkWAVTail(check)
    try checkPianoHints(check)
    try checkTempoBridge(check)
    try checkStageMIDI(check)
    try check(
      d.score.noteCount == 1249 && d.score.parts.count == 13 && d.score.parts[0].zones.count == 16
        && !d.score.impulses[1].isEmpty, "demo media")
    var project = Opus()
    project.bars = [
      Bar3(n: 3, d: 4, bpm: 20, endBPM: 320), Bar3(n: 6, d: 8, bpm: 320, endBPM: 20),
      Bar3(n: 7, d: 8, bpm: 101, endBPM: 101),
    ]
    let clock = project.clock
    for i in 0...10000 {
      let q = clock.length * Double(i) / 10000
      guard abs(clock.beat(clock.seconds(q)) - q) < 1e-8 else { throw Failure.invalid }
    }
    try check(
      clock.length == 9.5,
      "10001 beat/second round trips with accelerando, rallentando and 3 meters")
    let old = try Song.read(Data(contentsOf: root.appendingPathComponent("Yanyu.json")))
    let converted = try Opus.from(old).checked()
    try check(converted.noteCount == 1249 && !converted.rooms.isEmpty, "legacy hall cues and notes")
    let cloned = try project.scripted(
      """
      const a=studio.add("吉他","Lead")
      studio.note(a,[60,64,67],0,1/3,87,"vibrato")
      const b=studio.clone(a,"Rhythm")
      studio.mix(a,{pan:-0.7});studio.mix(b,{pan:0.7})
      studio.rig(a,1);studio.rig(b,2)
      studio.curve(b,"expression",[[0,0.4],[2,1]],"smooth")
      """)
    try check(
      cloned.parts[1].rig != cloned.parts[2].rig && cloned.noteCount == 6
        && cloned.parts[1].id != cloned.parts[2].id, "JS guitar independence")
    try check(abs(cloned.parts[2].value("expression", at: 1) - 0.7) < 0.0001, "automation midpoint")
    try store.store(project)
    try store.store(cloned)
    try store.store(cloned, version: true)
    try check(
      store.load()?.0 == cloned && store.versions().count == 2, "atomic save + named version")
    try Data("bad".utf8).write(to: store.current)
    try check(store.load()?.0 == project, "corrupt session recovery")
    let status = try d.remote(["action": "studioStatus"])
    let edit: [String: Any] = ["op": "mix", "track": 0, "channel": "volume", "value": 0.35]
    var msg: [String: Any] = [
      "action": "studioPreview", "revision": status["revision"]!, "edits": [edit],
    ]
    let vol = d.part.volume
    _ = try d.remote(msg)
    try check(d.part.volume == vol, "preview leaves project unchanged")
    msg["action"] = "studioApply"
    _ = try d.remote(msg)
    try check(d.part.volume == 0.35, "commit patch")
    var rejected = false
    do { _ = try d.remote(msg) } catch { rejected = true }
    try check(rejected, "stale revision refused")
    d.history(false)
    try check(d.part.volume == vol, "batch undo")
    d.history(true)
    try check(d.part.volume == 0.35, "batch redo")
    d.history(false)
    var bad = cloned
    bad.parts[2].volume = 2.5
    d.install(bad)
    try check(!d.error.isEmpty && d.part.volume == vol, "invalid changes are atomic")
    d.error = ""
    if CommandLine.arguments.contains("--silent-probe") {
      var blank = Opus()
      blank.bars = [Bar3()]
      d.install(blank)
      let start = Date()
      d.bounce("play")
      var advanced = false
      while Date().timeIntervalSince(start) < 5 {
        RunLoop.current.run(until: Date().addingTimeInterval(0.05))
        if d.at > 0.25 {
          advanced = true
          break
        }
        if d.progress == nil && !d.playing { break }
      }
      print("SILENT DEVICE PROBE", advanced, d.at, d.hint, d.error)
      d.stop()
    }
    if CommandLine.arguments.contains("--themes") {
      // Keep one hosting view alive through multiple changes. Use isolated preferences
      // so a desktop run never touches the user's chosen palette.
      let domain = "studio.test." + UUID().uuidString
      guard let prefs = UserDefaults(suiteName: domain) else { throw Failure.invalid }
      defer { prefs.removePersistentDomain(forName: domain) }
      d.tab = 2
      d.seek(93)
      let savedLanguage = s.enMode
      defer { s.enMode = savedLanguage }
      s.enMode = false
      try check(tr("钢琴") == "钢琴" && s.name(0) == "钢琴", "Simplified Chinese on both desks")
      s.enMode = true
      try check(tr("钢琴") == "Piano" && s.name(0) == "Piano" && tr(d.score.title) == "Jiangyue",
        "English on both desks")
      try check(tr("我的乐曲 1") == "我的乐曲 1", "custom titles preserved")
      let score = d.score, revision = d.revision, focus = d.focus, cursor = d.at
      let undo = d.undo, redo = d.redo
      func exercise<V: View>(_ scene: V, _ label: String, _ width: Double, _ height: Double) throws {
        let view = NSHostingView(rootView: scene.frame(width: width, height: height)
          .defaultAppStorage(prefs).preferredColorScheme(.dark))
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: width, height: height),
          styleMask: [.borderless], backing: .buffered, defer: false)
        window.contentView = view
        // Prime native controls, fonts and SwiftUI's first layout. The first and
        // last reference frames must both follow a light-to-dark transition.
        func settle(_ skin: StudioSkin) {
          prefs.set(skin.rawValue, forKey: StudioSkin.key)
          window.appearance = NSAppearance(named: skin.isLight ? .aqua : .darkAqua)
          for _ in 0..<4 {
            RunLoop.current.run(until: Date().addingTimeInterval(0.20))
            view.layoutSubtreeIfNeeded()
          }
        }
        settle(.mint)
        var images: [[Int]] = []
        let palettes = StudioSkin.allCases
        for skin in palettes + [.classic] {
          settle(skin)
          guard prefs.string(forKey: StudioSkin.key) == skin.rawValue else { throw Failure.invalid }
          guard let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds) else {
            throw Failure.invalid
          }
          view.cacheDisplay(in: view.bounds, to: bitmap)
          do {
            let name = label + "-" + (images.count == palettes.count ? "restored" : skin.rawValue) + ".png"
            try bitmap.representation(using: .png, properties: [:])?.write(
              to: root.appendingPathComponent(name))
          }
          var samples: [Int] = []
          for y in stride(from: 12, to: bitmap.pixelsHigh, by: 29) {
            for x in stride(from: 12, to: bitmap.pixelsWide, by: 31) {
              guard let c = bitmap.colorAt(x: x, y: y)?.usingColorSpace(.sRGB) else {
                throw Failure.invalid
              }
              samples += [c.redComponent, c.greenComponent, c.blueComponent].map { Int($0 * 255) }
            }
          }
          images.append(samples)
          try check(d.score == score && d.revision == revision && d.focus == focus && d.at == cursor
            && d.undo == undo && d.redo == redo && d.tab == 2, label + " preserved the session")
        }
        func changed(_ a: Int, _ b: Int) -> Double {
          let delta = zip(images[a], images[b]).filter { abs($0 - $1) > 12 }.count
          return Double(delta) / Double(max(1, images[a].count))
        }
        for i in palettes.indices {
          for j in 0..<i {
            try check(changed(i, j) > 0.045, label + " distinct: " + palettes[i].rawValue
              + " / " + palettes[j].rawValue)
          }
        }
        // A native scroller or font rasterization can move individual pixels.
        // Compare the restored RGB distributions too, independently of position.
        func colorDistance(_ a: Int, _ b: Int) -> Double {
          func channels(_ i: Int) -> [Int] {
            (0..<3).flatMap { c in
              stride(from: c, to: images[i].count, by: 3).map { images[i][$0] }.sorted()
            }
          }
          let differences = zip(channels(a), channels(b)).map { abs($0 - $1) }
          return Double(differences.reduce(0, +)) / Double(max(1, differences.count))
        }
        let last = palettes.count
        let restored = colorDistance(0, last)
        let nearestOther = (1..<last).map { colorDistance($0, last) }.min() ?? 0
        print(label, "restore delta", restored, "nearest other", nearestOther, "pixel shift", changed(0, last))
        try check(images[0].count == images[last].count && restored < 4 && restored < nearestOther,
          label + " original palette restored")
      }
      try exercise(StudioView3(s: s, d: d), "Studio", 1410, 975)
      try exercise(StudioView3(s: s, d: d), "Compact", 390, 825)
      s.select(0, 0)
      prefs.set(true, forKey: Instrument.keyHintsPreference)
      try exercise(Rack(s: s), "Keys", 1380, 920)
      s.full = true
      s.enMode = false
      try exercise(Rack(s: s), "SplitKeys", 390, 424)
      s.enMode = true
      s.full = false
      prefs.set(false, forKey: Instrument.keyHintsPreference)
      try check(s.track == 0 && s.held.isEmpty && !s.dirty, "piano hints preserved the session")
      if CommandLine.arguments.contains("--preview") {
        s.select(1, 0)
        try exercise(Rack(s: s), "Stage", 1380, 920)
      }
    }
    if CommandLine.arguments.contains("--preview") {
      s.enMode = true
      func capture(_ file: String, _ width: Double = 1410, _ height: Double = 975) throws {
        let size = NSSize(width: width, height: height)
        let view = NSHostingView(
          rootView: StudioView3(s: s, d: d).frame(width: width, height: height)
            .preferredColorScheme(.dark))
        let win = NSWindow(
          contentRect: NSRect(origin: .zero, size: size), styleMask: [.borderless],
          backing: .buffered, defer: false)
        win.contentView = view
        view.layoutSubtreeIfNeeded()
        RunLoop.current.run(until: Date().addingTimeInterval(0.48))
        let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds)!
        view.cacheDisplay(in: view.bounds, to: bitmap)
        try bitmap.representation(using: .png, properties: [:])!.write(
          to: root.appendingPathComponent(file + ".png"))
      }
      d.seek(93)
      for (i, name) in [
        "Notes", "Automation", "Mixer", "Tempo", "Wave", "Tones", "Space", "Master",
      ].enumerated() {
        if i == 4 {
          var copy = d.score
          try copy.loadAudio(
            Data(contentsOf: root.appendingPathComponent("Zheng57.wav")), "古筝", kind: "clip",
            index: 0, at: 93)
          d.install(copy)
        }
        if i == 1 {
          d.change { p in
            for (q, v) in [
              (0.0, 0.52), (30, 0.74), (65, 0.57), (92, 0.71), (148, 0.48), (191, 0.79),
              (225, 0.42),
            ] { p.point("volume", Knot3(beat: q, value: v, shape: "smooth")) }
          }
        }
        d.tab = i
        try capture(name)
        if i == 4 || i == 1 { d.history(false) }
      }
      d.tab = 0
      try capture("Compact", 390, 825)
      print("PASS snapshots")
    }
  }
}
