import SwiftUI

@MainActor enum CommandHistoryCheck {
  static func run() throws {
    func check(_ condition: Bool, _ label: String) throws {
      guard condition else { throw OpusError("Command history failed · " + label) }
      print("PASS history", label)
    }
    let lang = StudioLanguage.shared.english
    defer { StudioLanguage.shared.english = lang }
    StudioLanguage.shared.english = true
    let settings = PreferenceHistory3()
    var bitDepth = 24, rate = 44100
    let bits = settings.track(Binding(get: { bitDepth }, set: { bitDepth = $0 }))
    let hz = settings.track(Binding(get: { rate }, set: { rate = $0 }))
    bits.wrappedValue = 24
    try check(!settings.target.canUndo, "Unchanged setting has no history")
    bits.wrappedValue = 16
    rate = 96000
    settings.target.step(false)
    try check(bitDepth == 24 && rate == 96000 && settings.target.canRedo, "Setting undo leaves unrelated values intact")
    settings.target.step(true)
    try check(bitDepth == 16 && rate == 96000, "Setting redo")
    settings.target.step(false)
    hz.wrappedValue = 48000
    try check(bitDepth == 24 && !settings.target.canRedo, "New setting clears only its own forward history")
    var source = Opus()
    source.parts.append(Part3(name: "Cello", instrument: 11))
    let transport = Desk3(exercise: Opus())
    let selection = BarLoop3(first: 1, count: 2)
    let initialID = transport.revision
    transport.setLoop(selection)
    transport.setLoop(selection)
    try check(transport.at == 4 && transport.loop == selection && transport.undo.count == 1,
      "One loop command for the selected bars")
    transport.history(false)
    try check(transport.at == 0 && transport.loop == nil && transport.revision == initialID,
      "Undo loop restores transport without changing score")
    transport.history(true)
    transport.add(1)
    try check(transport.loop == nil, "A music edit still disables playback looping")
    transport.history(false)
    try check(transport.loop == selection, "Undo an edit restores its original loop")

    let desk = Desk3(exercise: source)
    let originalRevision = desk.revision
    desk.focus = source.parts[1].id
    desk.at = 9.5
    desk.beginEdit()
    desk.endEdit()
    desk.history(false)
    desk.history(true)
    desk.install(source)
    try check(!desk.canUndo && !desk.canRedo && desk.revision == originalRevision,
      "No edit for focus, cursor, empty group or identical project")

    var stops = 0
    let stop = desk.stopAudition.sink { stops += 1 }
    defer { stop.cancel() }
    desk.drop()
    let dropped = desk.score
    desk.at = 1
    try check(desk.undo == [source] && desk.undoTitle == "Undo Remove tracks" &&
      desk.focus == source.parts[0].id, "One named command for deleting a track")
    let afterDrop = desk.revision
    desk.history(false)
    try check(desk.score == source && desk.focus == source.parts[1].id && desk.at == 9.5 &&
      !desk.canUndo && desk.redo == [dropped] && desk.revision != afterDrop &&
      desk.revision != originalRevision, "Undo restores track selection and playhead, invalidates old revisions")
    StudioLanguage.shared.english = false
    try check(desk.redoTitle == "重做 移除音轨", "Language switches relabel an existing redo")
    StudioLanguage.shared.english = true
    desk.history(true)
    try check(desk.score == dropped && desk.focus == source.parts[0].id && desk.at == 1 &&
      !desk.canRedo && stops == 3, "Redo restores the other selection and stops each stale audition")
    desk.history(false)

    let base = desk.part.volume
    desk.beginEdit()
    desk.change { $0.volume = 0.15 }
    try check(desk.canUndo && !desk.canRedo, "Dragging exposes the pending edit")
    desk.change { $0.volume = base }
    desk.endEdit()
    try check(!desk.canUndo && desk.redo == [dropped] && desk.score == source,
      "Return to initial value retains the previous redo branch")

    var invalid = source
    invalid.parts.removeAll()
    let previous = desk.revision
    desk.install(invalid)
    try check(!desk.error.isEmpty && desk.revision == previous && desk.redo == [dropped],
      "Invalid proposal leaves both stacks intact")
    desk.error = ""
    desk.beginEdit(.mix)
    for i in 1...75 { desk.change { $0.volume = Double(i) / 100 } }
    desk.beginEdit()
    desk.change { $0.pan = -0.5 }
    desk.endEdit()
    desk.endEdit()
    let mixed = desk.score
    try check(desk.undo == [source] && desk.undoTitle == "Undo Mix change" && !desk.canRedo,
      "One nested gesture drops only the stale branch, even after 75 ticks")
    desk.history(false)
    try check(desk.score == source && desk.redo == [mixed], "All grouped edits reverse together")
    desk.history(true)
    try check(desk.score == mixed && !desk.canRedo, "Grouped redo restores the accepted values")

    let other = Opus()
    desk.install(other)
    try check(desk.focus == other.parts[0].id && desk.at == 0, "New project starts at its own track")
    desk.history(false)
    try check(desk.score == mixed && desk.focus == mixed.parts[1].id && desk.at == 9.5,
      "Undo restores the previous project and its editing context")
    desk.beginEdit()
    desk.change { $0.notes.append(Tone3(pitch: 60, start: 1, duration: 1)) }
    desk.history(false)
    desk.endEdit()
    try check(desk.score == mixed && desk.redoTitle == "Redo Note edit",
      "Undo during an open gesture safely finishes the group")

    let depth = Desk3(exercise: source)
    for i in 1...45 { depth.update { $0.title = String(i) } }
    try check(depth.undo.count == 40, "History holds at most forty commands")
    for _ in 0...40 { depth.history(false) }
    try check(depth.score.title == "5" && !depth.canUndo && depth.redo.count == 40, "Oldest edit is evicted first")
    for _ in 0...40 { depth.history(true) }
    try check(depth.score.title == "45" && !depth.canRedo && depth.undo.count == 40, "Redo respects both limits")

    var stack = CommandHistory3<Int, String>(equivalent: ==)
    stack.record(from: 1, to: 2, label: "Fixture")
    do {
      _ = try stack.step(forward: false, current: 2) { _ in throw Failure.invalid }
      throw OpusError("Accepted invalid destination")
    } catch Failure.invalid {}
    try check(stack.undoStates == [1] && stack.redoStates.isEmpty, "Restore validation precedes stack mutation")

    let dir = URL.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: dir) }
    let store = Vault3(dir)
    try store.store(source)
    let saved = Desk3(vault: store)
    saved.update { $0.title = "Stored change" }
    saved.history(false)
    saved.save(now: true)
    try check(store.load()?.0 == source, "Saved undo survives reopening")
    saved.history(true)
    saved.save(now: true)
    try check(store.load()?.0 == saved.score && saved.score.title == "Stored change", "Saved redo survives reopening")
  }
}
