import SwiftUI

@main @MainActor struct RecoveryCheck {
  static func check(_ condition: Bool, _ name: String) throws {
    guard condition else { throw OpusError("FAILED " + name) }
    print("PASS", name)
    fflush(stdout)
  }

  static func main() throws {
    let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
      .appendingPathComponent("recovery-" + UUID().uuidString)
    let domain = "studio.test." + UUID().uuidString
    let prefs = UserDefaults(suiteName: domain)!
    defer {
      prefs.removePersistentDomain(forName: domain)
      try? FileManager.default.removeItem(at: root)
    }
    func reopen() -> Studio { Studio(stageFolder: root, preferences: prefs) }
    let stage = reopen()
    let desk = Desk3(vault: nil)
    stage.desk = desk
    let score = desk.score, revision = desk.revision
    let instruments = stage.song.tracks
    try check(desk.part.instrument == 7 && !instruments.contains(7), "First launch starts on guzheng")
    stage.openInstruments(desk.part.instrument)
    try check(stage.track == 7 && stage.full && !stage.producing && stage.song.tracks.contains(7)
      && stage.song.volume.indices.contains(7), "Play opens the requested instrument")
    try check(stage.finishPerformance(leaving: false) && stage.track == 7 && stage.song.tracks.contains(7),
      "Backgrounding preserves the auditioned instrument")
    stage.returnToStudio()
    try check(stage.producing && !stage.dirty && stage.song.tracks == instruments
      && stage.undoStack.isEmpty, "Audition leaves no empty track or undo step")
    stage.save()
    let oldSave = try Data(contentsOf: stage.session)
    let draft = root.appendingPathComponent(Genre.rock.rawValue + ".draft.bandroom")
    stage.openInstruments(7)
    stage.snapshot()
    stage.rec = true
    stage.running = true
    stage.limit = stage.song.bars * 16
    let last = Note(t: 7, n: 62, s: 0, d: 1, v: 91)
    stage.held[1234] = last
    stage.returnToStudio()
    let archived = try Data(contentsOf: stage.session)
    try check(stage.producing && !stage.rec && stage.held.isEmpty && archived == oldSave
      && stage.dirty, "Return captures held note and preserves the manual save")
    let restored = reopen()
    try check(restored.dirty && restored.song.events.contains { $0.id == last.id }
      && restored.song.tracks.contains(7), "Draft survives relaunch")
    try check(desk.score == score && desk.revision == revision && desk.undo.isEmpty,
      "Return leaves production score unchanged")
    restored.openInstruments(7)
    restored.song.title = "Take 2"
    restored.rec = true
    restored.stop()
    let end = Date().addingTimeInterval(5)
    var found = false
    while !found && Date() < end {
      found = (try? Song.read(Data(contentsOf: draft)))?.title == "Take 2"
      if !found { RunLoop.current.run(until: Date().addingTimeInterval(0.02)) }
    }
    try check(found, "Stop alone checkpoints the recording")
    restored.song.title = "More edits"
    restored.rec = true
    restored.stop()
    restored.song.title = "Manual"
    restored.save()
    try check(!restored.dirty && !FileManager.default.fileExists(atPath: draft.path)
      && reopen().song.title == "Manual", "Save supersedes draft")
    try Data("damaged".utf8).write(to: draft)
    let fallback = reopen()
    try check(!fallback.dirty && !fallback.alert.isEmpty && fallback.song.title == "Manual",
      "Unreadable draft falls back to last saved performance")
    let failed = Studio(restore: false, stageFolder: stage.session, preferences: prefs)
    failed.openInstruments(0)
    failed.snapshot()
    failed.song.title = "Keep trying"
    failed.returnToStudio()
    try check(!failed.producing && failed.dirty && !failed.alert.isEmpty && failed.song.title == "Keep trying",
      "Failed draft write keeps the user in the performance")
    try checkTake()
    try checkStem(desk)
  }

  static func checkTake() throws {
    let s = Studio(restore: false)
    let d = Desk3(vault: nil)
    s.desk = d
    var base = Opus()
    base.bars = [Bar3(n: 3, bpm: 90, endBPM: 120), Bar3(n: 3, bpm: 120, endBPM: 140)]
    base.parts[0].notes = [Tone3(pitch: 48, start: 1, duration: 1)]
    d.install(base)
    d.seek(3.5)
    var source = Song()
    source.bpm = 82
    source.piano = .felt
    source.pan[0] = -0.5
    source.tones[0] = [0.6, 0.2, 0.7, 0.3]
    source.events = [Note(t: 0, n: 60, s: 18, d: 4), Note(t: 3, n: 1, s: 16, d: 1)]
    source.scenes = [
      RigScene(step: 8, name: "A", rig: .nylon),
      RigScene(step: 20, name: "B", rig: .parallel),
      RigScene(step: 58, name: "C", rig: .crunch),
    ]
    source.halls = [
      HallScene(bar: 1, name: "A", hall: .original, sends: [0: 0.7]),
      HallScene(bar: 2, name: "B", hall: .original, sends: [0: 0.5]),
    ]
    try s.install(source)
    s.openInstruments(0)
    s.snapshot()
    s.queueStart = 1
    s.rec = true
    s.running = true
    s.limit = 64
    s.origin = s.audio.mix.now - sampleFrame(22 * source.step)
    s.held[1] = Note(t: 0, n: 60, s: 18, d: 1, v: 87)
    s.release(1)
    s.origin = s.audio.mix.now - sampleFrame(36 * source.step)
    s.held[2] = Note(t: 1, n: 63, s: 19, d: 1, v: 103, lag: 0.015)
    s.returnToStudio()
    guard let take = s.lastTake else { throw OpusError("Missing recorded take") }
    try check(take.parts.count == 2 && take.parts[0].notes.count == 1 && d.score == base,
      "Capture excludes existing same-pitch notes, accompaniment and count-in")
    #if os(macOS)
      try checkTakePanel(s, d)
    #endif
    let old = d.revision
    d.update { $0.title = "Edited" }
    let changed = d.score
    let previousUndo = d.undo.count
    let stale: Void? = try? s.insertTake(take.id, revision: old, at: d.at)
    try check(stale == nil && d.score == changed && d.undo.count == previousUndo
      && s.lastTake != nil, "Stale project rejects insert and keeps take")
    let badID: Void? = try? s.insertTake(UUID(), revision: d.revision, at: d.at)
    try check(badID == nil && d.score == changed && d.undo.count == previousUndo,
      "A different take cannot replace a pending insertion")
    try s.insertTake(take.id, revision: d.revision, at: d.at)
    let inserted = d.score
    let piano = inserted.parts[1], guitar = inserted.parts[2]
    try check(inserted.id == changed.id && inserted.parts.first == changed.parts.first
      && inserted.bars.prefix(2).elementsEqual(changed.bars) && inserted.bars.count == 3
      && inserted.bars[2] == Bar3(n: 3, bpm: 140, endBPM: 140)
      && d.focus == piano.id && d.at == 3.5 && d.undo.count == previousUndo + 1
      && s.lastTake == nil, "Add fresh tracks at fractional cursor, extend in final meter and tempo")
    try check(piano.notes[0].start == 4 && piano.notes[0].duration == 1
      && piano.notes[0].velocity == 87 && piano.piano == .felt
      && piano.tone == source.tones[0] && piano.pan == -0.5 && piano.sendA == 0.7
      && piano.value("sendA", at: 6) == 0.7 && piano.value("sendA", at: 7.5) == 0.5
      && guitar.notes[0].start == 4.25 && guitar.notes[0].lag == 0.015
      && guitar.rig == source.scenes[0].rig
      && guitar.rigCues == [RigCue3(beat: 4.5, rig: source.scenes[1].rig)],
      "Preserve timing, dynamics, instrument patches, send automation and guitar scenes")
    d.history(false)
    try check(d.score == changed && d.undo.count == previousUndo, "One undo restores exact project")
    d.history(true)
    try check(d.score == inserted, "Redo restores the same tracks and identifiers")
    let bytes = try source.wav()
    let frames = try decode(bytes).count
    source.voice = bytes
    let recorded = Note(t: 4, n: 0, s: 16, d: 64)
    guard let voice = PerformanceTake3(source, events: [recorded], first: 16, micFrames: frames)
    else { throw OpusError("Missing voice") }
    let vocal = try voice.adding(to: base, at: 3)
    let clip = vocal.parts.last?.clips.first
    let duration = Double(frames) / 44100
    try check(clip?.audio == bytes && clip?.duration == duration && clip?.start == 3
      && vocal.duration + 1e-6 >= base.clock.seconds(3) + duration,
      "Mic keeps exact recorded seconds across a tempo change")
    var full = base
    full.parts = (0..<96).map { Part3(name: String($0), instrument: 0) }
    d.install(full)
    s.openInstruments(0)
    s.rec = true
    s.held[3] = Note(t: 0, n: 72, s: 17, d: 1)
    s.returnToStudio()
    guard let second = s.lastTake else { throw OpusError("Missing second take") }
    let prior = d.revision
    let history = d.undo.count
    let overflow: Void? = try? s.insertTake(second.id, revision: prior, at: 0)
    try check(overflow == nil && d.revision == prior && d.undo.count == history && d.score == full
      && s.lastTake?.id == second.id, "Track limit failure does not consume the recording or mutate history")
    var end = base
    end.bars = Array(repeating: Bar3(n: 1, bpm: 180, endBPM: 180), count: 512)
    let tooLong = try? take.adding(to: end, at: 511)
    try check(tooLong == nil, "Reject out-of-range take rather than silently trim")
    s.openInstruments(0)
    s.rec = true
    s.stop()
    try check(s.lastTake == nil, "An empty take cannot offer previous notes")
  }

  #if os(macOS)
    static func checkTakePanel(_ stage: Studio, _ desk: Desk3) throws {
      _ = NSApplication.shared
      let revision = desk.revision, cursor = desk.at, pending = stage.lastTake?.id
      let english = stage.enMode
      defer { stage.enMode = english }
      for (language, width, height) in [(true, 480.0, 405.0), (false, 400.0, 340.0)] {
        stage.enMode = language
        let skin = StudioSkin.candy
        let view = StudioView3(s: stage, d: desk)
        let host = NSHostingView(
          rootView: view.modal(.take).frame(width: width, height: height)
            .environment(\.studioSkin, skin).background(skin.panel)
            .environment(\.colorScheme, skin.scheme))
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: width, height: height),
          styleMask: [.titled, .resizable], backing: .buffered, defer: false)
        window.contentView = host
        window.appearance = NSAppearance(named: .darkAqua)
        RunLoop.current.run(until: Date().addingTimeInterval(0.15))
        host.layoutSubtreeIfNeeded()
        guard let image = host.bitmapImageRepForCachingDisplay(in: host.bounds) else { throw Failure.invalid }
        host.cacheDisplay(in: host.bounds, to: image)
        let file = "InsertTake-" + (language ? "en" : "zh") + ".png"
        guard let png = image.representation(using: .png, properties: [:]) else { throw Failure.invalid }
        try png.write(to: URL(fileURLWithPath: file))
        try check(desk.revision == revision && desk.at == cursor && stage.lastTake?.id == pending,
          "Opening \(file) leaves both desks unchanged")
      }
    }
  #endif

  static func checkStem(_ desk: Desk3) throws {
    var score = Opus()
    score.title = String(repeating: "Title", count: 17)
    score.bars = [Bar3(bpm: 120, endBPM: 120)]
    let a = Part3(name: "Lead", instrument: 0, notes: [Tone3(pitch: 60, start: 0, duration: 1)])
    let b = Part3(name: "Reply", instrument: 0, notes: [Tone3(pitch: 72, start: 1, duration: 1)])
    score.parts = [a, b]
    desk.install(score)
    desk.focus = a.id
    desk.bounce("stem")
    desk.focus = b.id
    let deadline = Date().addingTimeInterval(10)
    while desk.progress != nil && Date() < deadline {
      RunLoop.current.run(until: Date().addingTimeInterval(0.02))
    }
    let expected = try Render3.render(score, solo: a.id).wav(rate: desk.rate, bits: desk.bits)
    try check(desk.saving && desk.error.isEmpty && desk.filename.hasSuffix("-Lead.wav")
      && desk.output.data == expected && desk.focus == b.id, "WAV name and samples use the same track snapshot")
  }
}
