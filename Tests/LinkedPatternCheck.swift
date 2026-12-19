import Foundation

@MainActor enum LinkedPatternCheck {
  static func run() throws {
    func check(_ ok: Bool, _ label: String) throws {
      guard ok else { throw OpusError("Linked Strudel: " + label) }
      print("PASS linked Strudel", label)
    }
    func reject(_ label: String, _ action: () throws -> Opus) throws {
      do { _ = try action() } catch { return }
      throw OpusError("Unexpected linked Strudel success: " + label)
    }

    let source = Data("// Bandroom cycles 1\nstack(note(\"c4 d4\").s(\"piano\"),s(\"bd sd\"))".utf8)
    let edit = Data(#"stack(note("c4 e4").s("piano"),s("bd sd"))"#.utf8)
    var seed = Opus()
    seed.bars[0].n = 3
    var project = try Strudel3.read(source, into: seed, bar: 1)
    let ids = project.parts.dropFirst().map(\.id)
    try check(project.strudelBinding == StrudelBinding3(
      bar: 1, cycles: 1, partIDs: ids, startBeat: 3), "meter-aware binding and cycle hint")
    let before = Tone3(pitch: 58, start: 0, duration: 3)
    let after = Tone3(pitch: 70, start: 7, duration: 1)
    project.parts[1].notes = [before] + project.parts[1].notes + [after]
    project.parts[1].name = "My piano"
    project.parts[1].pan = -0.3
    project.parts[1].volume = 0.44
    project.parts[0].sidechain = ids[0]
    project.parts.swapAt(1, 2)
    let saved = try Opus.read(project.data3())
    let scripted = try saved.scripted("""
      if ("strudelOriginal" in score || "strudelBinding" in score) throw Error("private metadata")
      studio.mix(0,{pan:0.25})
      """)
    try check(saved == project && scripted.strudelBinding == saved.strudelBinding
      && scripted.strudelOriginal == source && scripted.parts[0].pan == 0.25,
      "project round trip and hidden script metadata")

    func update(_ score: Opus, _ text: Data = edit) throws -> Opus {
      try Strudel3.replacing(text, cycles: 1, in: score, bar: 1)
    }
    let result = try update(saved)
    let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let shelf = StrudelDrafts3(directory: root)
    shelf.load(saved, bar: 0)
    try check(shelf.prefersUpdate(in: saved), "first visit uses the committed pattern's own tracks")
    let rebound = try Strudel3.read(source, into: saved, bar: 1)
    shelf.load(rebound, bar: 0)
    try check(saved.id == rebound.id && saved.strudelOriginal == rebound.strudelOriginal
      && !shelf.prefersUpdate(in: rebound) && Data(shelf.text.utf8) == source,
      "checking out an identical pattern on different tracks keeps the draft but drops automatic update")
    shelf.text = String(decoding: edit, as: UTF8.self)
    try check(!shelf.prefersUpdate(in: result) && shelf.prefersUpdate(in: saved),
      "compare the committed baseline, not the unfinished text, even when the track IDs match")
    let trial = Desk3(exercise: rebound)
    let preview = try StrudelTake3.build(shelf.text, in: rebound, revision: trial.revision,
      bar: shelf.bar, cycles: shelf.cycles, replacing: true)
    try check(preview.isUpdate && trial.score == rebound && !shelf.prefersUpdate(in: rebound),
      "explicit preview remains available without adopting a different link")
    try preview.install(on: trial, text: shelf.text, bar: shelf.bar, cycles: shelf.cycles)
    shelf.rememberCommit(trial.score)
    shelf.flush()
    let reopened = StrudelDrafts3(directory: root)
    reopened.load(trial.score, bar: 0)
    try check(reopened.prefersUpdate(in: trial.score) && !reopened.prefersUpdate(in: saved)
      && trial.score.parts.prefix(saved.parts.count) == saved.parts[...],
      "explicit commit adopts only the new link and persists across relaunch")
    trial.history(false)
    try check(!reopened.prefersUpdate(in: trial.score) && Data(reopened.text.utf8) == edit,
      "undoing a commit leaves its draft intact and does not retarget it")
    let expected = saved.parts[2]
    let piano = result.parts[2]
    var mix = piano
    mix.notes = expected.notes
    try check(result.id == saved.id && result.parts.count == 3
      && result.parts.prefix(2) == saved.parts.prefix(2) && mix == expected
      && piano.notes.map(\.pitch) == [58, 60, 64, 70]
      && piano.notes[0] == before && piano.notes[1] == expected.notes[1] && piano.notes[3] == after
      && result.strudelBinding == saved.strudelBinding && result.strudelOriginal == edit,
      "reorder, sidechain, mix, outside notes and unchanged UUIDs")
    let again = try update(result)
    try check(again == result, "re-applying identical code is a no-op")
    let desk = Desk3(exercise: saved)
    desk.install(result)
    desk.history(false)
    try check(desk.score == saved, "one undo restores notes, source and binding")
    desk.history(true)
    try check(desk.score == result, "redo restores one complete transaction")

    var dirty = saved
    dirty.parts[2].notes[1].velocity = 1
    try reject("manual note edit") { try update(dirty) }
    dirty = saved
    dirty.parts[2].notes[0].duration = 3.25
    try reject("crossing sustain") { try update(dirty) }
    dirty = saved
    var duplicate = dirty.parts[1].notes[0]
    duplicate.id = UUID()
    dirty.parts[1].notes.append(duplicate)
    try reject("duplicate simultaneous event") { try update(dirty) }
    dirty = saved
    dirty.parts[2].notes[2].duration = 3
    try reject("end crossing") { try update(dirty) }
    dirty = saved
    dirty.parts.remove(at: 1)
    try reject("deleted linked track") { try update(dirty) }
    dirty = saved
    dirty.bars[0].n = 4
    try reject("meter moved start") { try update(dirty) }
    try reject("different bar") { try Strudel3.replacing(edit, cycles: 1, in: saved, bar: 0) }
    try reject("different count") { try Strudel3.replacing(edit, cycles: 2, in: saved, bar: 1) }
    try reject("different layer count") { try update(saved, Data(#"note("c4")"#.utf8)) }
    try reject("different voice") {
      try update(saved, Data(#"stack(note("c4").s("guitar"),s("bd"))"#.utf8))
    }
    try reject("invalid input") { try update(saved, Data(#"note("c4");score.parts=[]"#.utf8)) }
    dirty = saved
    dirty.strudelBinding?.partIDs = [ids[0], ids[0]]
    try reject("duplicate track IDs") { try dirty.checked() }
    dirty.strudelBinding = nil
    let legacy = try Opus.read(dirty.data3())
    try reject("legacy source without binding") { try update(legacy) }
    let original = try Strudel3.export(legacy, original: true)
    try check(original == source && desk.score == result, "legacy export and conflict isolation")

    var full = saved
    while full.parts.count < 96 { full.parts.append(Part3(name: "Other", instrument: 0)) }
    let atCapacity = try update(full)
    try check(atCapacity.parts.count == 96 && atCapacity.parts[2].notes.map(\.pitch) == [58, 60, 64, 70],
      "in-place update at track limit")
  }
}
