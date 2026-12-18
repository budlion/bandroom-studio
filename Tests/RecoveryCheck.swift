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
    try checkStem(desk)
  }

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
