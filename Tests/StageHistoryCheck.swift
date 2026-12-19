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

    try s.install(Song())
    let base = s.song.rig
    s.setStageTempo(110)
    s.undo()
    let alternate = GuitarRig.parallel
    var draft = RigSession3(stage: s)
    draft.edit(alternate)
    try check(s.song.rig == base && draft.rig == alternate && s.canRedo, "Draft is isolated")
    draft.step(false)
    try draft.apply(to: s)
    try check(s.canRedo && !s.canUndo && s.song.rig == base, "No net rig edit preserves stage redo")
    draft.step(true)
    draft.adjusting(true)
    var adjusted = alternate
    adjusted.output = 0.61
    draft.edit(adjusted)
    adjusted.output = 0.72
    draft.edit(adjusted)
    draft.adjusting(false)
    draft.step(false)
    try check(draft.rig == alternate, "One undo reverses an entire dial drag")
    draft.adjusting(true)
    draft.edit(adjusted)
    draft.edit(alternate)
    draft.adjusting(false)
    try check(draft.canRedo, "Returning to initial dial position preserves local redo")
    draft.step(true)
    try draft.apply(to: s)
    try check(s.song.rig == adjusted && s.undoStack.count == 1 && !s.canRedo, "One stage command")
    s.undo()
    try check(s.song.rig == base && s.canRedo, "Stage rig undo")
    let expiredStage: Void? = try? draft.apply(to: s)
    try check(expiredStage == nil && s.canRedo && draft.rig == adjusted, "Expired stage draft rejected")

    let d = Desk3(exercise: Opus())
    let initial = d.score
    d.change { $0.name = "Rename for undo" }
    d.history(false)
    var graph = RigSession3(desk: d)
    graph.edit(alternate)
    graph.step(false)
    try graph.apply(to: d)
    try check(d.canRedo && !d.canUndo && d.score == initial, "No net rig edit preserves production redo")
    graph.step(true)
    graph.edit(adjusted)
    try graph.apply(to: d)
    try check(d.part.rig == adjusted && d.undo.count == 1 && !d.canRedo, "One production command")
    d.history(false)
    try check(d.score == initial && d.canRedo, "Production rig undo")
    let expiredScore: Void? = try? graph.apply(to: d)
    try check(expiredScore == nil && d.canRedo && graph.rig == adjusted, "Expired production draft rejected")

    s.select(4, 0)
    let delayed = s.voicePermissionHandler()
    s.stop()
    delayed(false)
    try check(s.alert.isEmpty && !s.running, "An obsolete microphone permission reply is ignored")
    let superseded = s.voicePermissionHandler()
    let active = s.voicePermissionHandler()
    superseded(false)
    try check(s.alert.isEmpty, "A second permission request supersedes the first")
    active(false)
    try check(!s.alert.isEmpty && !s.running, "A current denial is reported")
  }
}
