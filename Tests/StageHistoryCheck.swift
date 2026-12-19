import Foundation

@MainActor enum StageHistoryCheck {
  static func run() throws {
    func check(_ ok: Bool, _ label: String) throws {
      guard ok else { throw OpusError("Stage history failed · " + label) }
      print("PASS Stage history", label)
    }
    let s = Studio(restore: false)
    try s.install(Song())
    s.producing = false
    try check(!s.canUndo && !s.canRedo, "Initial state")
    let start = s.song.bpm
    s.select(1, 1)
    s.setStageTempo(start + 2)
    s.select(2, 2)
    s.undo()
    try check(s.song.bpm == start && s.track == 1 && s.bar == 1 && s.canRedo,
      "Tempo and selection undo")
    s.redo()
    try check(s.song.bpm == start + 2 && s.track == 2 && s.bar == 2 && !s.canRedo,
      "Tempo and selection redo")
    s.undo()
    s.setStageTempo(start)
    s.setStageLoop(false)
    try check(s.canRedo, "Unchanged tempo and loop keep redo")
    s.setStageLoop(true, range: 1...2)
    try check(!s.canRedo && s.canUndo && s.song.loop && s.song.lo == 1 && s.song.hi == 2,
      "New loop invalidates old redo")
    s.sheet = "library"
    s.undo()
    try check(!s.canUndo && s.song.loop, "No history dispatch through a sheet")
    s.sheet = ""
    s.busy = true
    s.undo()
    try check(!s.canUndo && s.song.loop, "No history dispatch during a render")
    s.busy = false
    s.undo()
    try check(!s.song.loop && s.song.lo == 0 && s.song.hi == 3,
      "One step restores loop and range")
    s.openInstruments(7)
    s.redo()
    s.undo()
    try check(!s.song.tracks.contains(7) && s.track == 1 && !s.song.loop,
      "An auditioned instrument cannot leak into history")
    s.switchGenre(.classical)
    try check(!s.canUndo && !s.canRedo, "Classical workspace starts independently")
    s.setStageTempo(91)
    s.switchGenre(.rock)
    try check(s.canRedo && !s.song.loop, "Rock redo survives workspace switch")
    s.redo()
    try check(s.song.loop && s.song.lo == 1, "Restored rock loop")
    s.switchGenre(.classical)
    s.undo()
    try check(s.song.bpm == 88, "Independent classical undo")

    try s.install(Song())
    s.openInstruments(7)
    s.queueStart = 0
    s.limit = 64
    s.rec = true
    s.running = true
    s.held[0] = Note(t: 7, n: 64, s: 0, d: 1)
    s.held[1] = Note(t: 7, n: 67, s: 2, d: 1)
    s.release(0)
    s.undo()
    try check(s.rec && s.running && !s.canUndo && s.song.events.count == 1, "Recording protected")
    s.stop()
    let takeID = s.lastTake?.id, ids = s.song.events.map(\.id)
    try check(takeID != nil && ids.count == 2 && s.undoStack.count == 1, "Whole take uses one step")
    s.undo()
    try check(s.song.events.isEmpty && !s.song.tracks.contains(7) && s.lastTake == nil,
      "Undo recorded part with borrowed instrument")
    s.redo()
    try check(s.song.events.map(\.id) == ids && s.song.tracks.contains(7) && s.lastTake?.id == takeID,
      "Redo recorded part with original note IDs")
    var processed = s.song
    processed.title = "Stage script"
    processed.solo[7] = true
    processed.rig.bypass.toggle()
    s.applyScript(processed, play: false)
    s.undo()
    try check(!s.song.solo[7] && s.song.rig != processed.rig, "Script effects undone together")
    s.redo()
    try check(s.song.solo[7] && s.song.rig == processed.rig && s.song.title == processed.title,
      "Script effects redone together")
    try s.replacePerformance(Song())
    s.undo()
    try check(s.song.title == processed.title && s.song.events.map(\.id) == ids,
      "Replace project can be undone")
    s.redo()
    try check(s.song.events.isEmpty, "Replace project can be redone")
    try s.install(Song())
    for bpm in 100...145 { s.setStageTempo(bpm) }
    for _ in 0..<45 { s.undo() }
    try check(!s.canUndo && s.song.bpm == 105 && s.redoStack.count == 40, "Forty-step history limit")
    s.rec = true
    s.stop()
    try check(s.canRedo && !s.canUndo, "Empty take leaves redo available")
    for _ in 0..<45 { s.redo() }
    try check(!s.canRedo && s.song.bpm == 145 && s.undoStack.count == 40, "Forty-step redo limit")
  }
}
