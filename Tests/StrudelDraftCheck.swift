import Foundation

@MainActor enum StrudelDraftCheck {
  static func run() throws {
    let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    func check(_ condition: Bool, _ label: String) throws {
      guard condition else { throw OpusError("Draft test failed: " + label) }
      print("PASS", label)
    }
    let fresh = Opus()
    let drafts = StrudelDrafts3(directory: root)
    drafts.text = "// lesson"
    drafts.flush()
    try check(!FileManager.default.fileExists(atPath: root.path(percentEncoded: false)), "A lesson without a project never stores a local draft")
    func bodies() throws -> Set<String> {
      let directory = root.appending(path: fresh.id.uuidString)
      return Set(try FileManager.default.contentsOfDirectory(atPath: directory.path(percentEncoded: false)).filter { $0.hasSuffix(".strudel") })
    }
    drafts.load(fresh, bar: 3)
    try check(drafts.items.count == 1 && !drafts.canDelete && drafts.text == Strudel3.example &&
      drafts.bar == 3 && !drafts.name.isEmpty, "Explicit example starts at the cursor")
    drafts.remove()
    try check(!drafts.items.isEmpty && !FileManager.default.fileExists(atPath: root.path(percentEncoded: false)),
      "Last document survives deletion and viewing alone stores no copy")
    let first = drafts.selected
    let partial = "// 半句 · 🎸\nnote(\"a4"
    drafts.text = partial
    drafts.bar = 1
    drafts.cycles = 2
    let cursor = StrudelPosition3(location: 2, length: 1, scrollY: 28)
    drafts.position = cursor
    drafts.rename("  First idea  ")
    let originalBodies = try bodies()
    drafts.position = StrudelPosition3()
    drafts.flush()
    try check(try bodies() == originalBodies, "Moving the cursor does not rewrite source files")
    drafts.position = cursor
    drafts.example()
    let second = drafts.selected
    drafts.rename("First idea")
    try check(!drafts.error.isEmpty && drafts.name != "First idea", "Reject duplicate draft titles")
    drafts.rename("Variation")
    drafts.select(first)
    try check(drafts.name == "First idea" && drafts.text == partial && drafts.bar == 1 &&
      drafts.cycles == 2, "Switch drafts without parsing or changing an unfinished phrase")
    drafts.load(fresh, bar: 4)
    try check(drafts.selected == first && drafts.text == partial && drafts.bar == 1,
      "Workspace reentry does not reset a draft to the cursor")
    drafts.add("// Bandroom cycles 3\nnote(\"d4\")", name: "Variation")
    try check(drafts.cycles == 3 && drafts.name == "Variation 2",
      "New copies honor cycle markers and keep existing names")
    drafts.text += " // final edit"
    drafts.remove()
    try check(try bodies().count == 2, "Deleting a modified draft removes its final source file")
    try check(drafts.items.count == 2 && drafts.selected == second, "Removing one draft retains its neighbor")
    drafts.text = "note(\"f4\")"
    let other = Opus()
    drafts.load(other, bar: 0)
    try check(drafts.items.count == 1 && drafts.selected != first && drafts.text == Strudel3.example,
      "Same-title projects never share drafts")
    let restored = StrudelDrafts3(directory: root)
    restored.load(fresh, bar: 0)
    try check(restored.selected == second && restored.text == "note(\"f4\")",
      "Switching projects flushes the last edit before the debounce deadline")
    restored.select(first)
    try check(restored.text == partial && restored.cycles == 2 && restored.position == cursor, "Unicode partial source restored after reopening")
    let oversized = String(repeating: "x", count: Strudel3.limit + 1)
    restored.add(oversized, name: "Too large")
    try check(restored.selected == first && restored.text == partial && !restored.error.isEmpty,
      "Oversized addition cannot overwrite the selected draft")
    restored.text = oversized
    try check(restored.text == partial, "Oversized paste keeps last valid text")
    restored.open(URL(filePath: "missing-" + UUID().uuidString))
    try check(!restored.error.isEmpty && restored.text == partial, "Read failure preserves the editor")
    for i in 3...8 { restored.add("note(\"d4\")", name: "Idea \(i)") }
    let last = restored.selected
    restored.example()
    try check(restored.items.count == 8 && !restored.canAdd && restored.selected == last &&
      !restored.error.isEmpty, "Full draft shelf does not silently evict documents")

    let source = Data("// Original comment\nnote(\"d4 e4\").s(\"piano\")".utf8)
    let imported = try Strudel3.read(source, cycles: 2)
    let frozen = imported
    drafts.load(imported, bar: 0)
    try check(Data(drafts.text.utf8) == source && drafts.cycles == 2,
      "Imported project seeds source and bound cycle count")
    let initial = drafts.selected
    drafts.text = partial
    drafts.generated(imported)
    try check(drafts.selected != initial && drafts.text.hasPrefix("// Bandroom cycles "),
      "Generating from notes creates a new document")
    drafts.original(imported)
    try check(Data(drafts.text.utf8) == source && drafts.items.count == 3 && imported == frozen,
      "Original bytes remain independent from edits and note generation")
    drafts.select(initial)
    try check(drafts.text == partial, "Copies never replace the active source")
    let path = root.appending(path: other.id.uuidString)
    try FileManager.default.createDirectory(at: path, withIntermediateDirectories: true)
    let bad = path.appending(path: "index.plist")
    let damaged = Data([0, 3, 4])
    try damaged.write(to: bad)
    drafts.load(other, bar: 0)
    drafts.text = "note(\"f4\")"
    drafts.flush()
    try check(drafts.needsExport && !drafts.error.isEmpty && (try? Data(contentsOf: bad)) == damaged,
      "An unreadable index is preserved for recovery")
    let unavailable = StrudelDrafts3(directory: bad)
    unavailable.load(fresh, bar: 0)
    unavailable.text = partial
    unavailable.flush()
    try check(unavailable.needsExport && unavailable.text == partial,
      "An unwritable location keeps the in-memory draft available for export")
    try draftOrigins(in: root.appending(path: "origins"), score: imported, check: check)
    try commandHistory(in: root.appending(path: "commands"), check: check)
  }

  private static func draftOrigins(in root: URL, score: Opus, check: (Bool, String) throws -> Void) throws {
    let shelf = StrudelDrafts3(directory: root)
    shelf.load(score, bar: 0)
    let source = shelf.text
    shelf.add(source, name: "Identical file", bar: 0, cycles: 2)
    try check(!shelf.prefersUpdate(in: score), "Identical pasted text does not establish track ownership")
    shelf.original(score)
    let id = shelf.selected
    shelf.remove()
    shelf.undo()
    try check(shelf.selected == id && shelf.prefersUpdate(in: score),
      "Copying committed source and undoing its deletion retain the original link")
    shelf.cycles = 1
    try check(!shelf.prefersUpdate(in: score), "A different interval cannot default to updating linked tracks")
    shelf.undo()
    let index = root.appending(path: score.id.uuidString).appending(path: "index.plist")
    let data = try Data(contentsOf: index)
    guard var legacy = try PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
      var rows = legacy["items"] as? [[String: Any]], rows.last?["origin"] != nil else {
      throw OpusError("Missing origin in local draft index")
    }
    for i in rows.indices { rows[i].removeValue(forKey: "origin") }
    legacy["items"] = rows
    try PropertyListSerialization.data(fromPropertyList: legacy, format: .binary, options: 0).write(to: index)
    let old = StrudelDrafts3(directory: root)
    old.load(score, bar: 0)
    try check(old.selected == id && old.text == source && old.cycles == 2 && old.canDelete
      && !old.needsExport && !old.prefersUpdate(in: score),
      "An index without origins still opens and requires explicit selection of linked tracks")
  }

  private static func commandHistory(in root: URL, check: (Bool, String) throws -> Void) throws {
    let song = Opus()
    let shelf = StrudelDrafts3(directory: root)
    shelf.cycles = 4
    shelf.bar = 1
    try check(!shelf.canUndo && !shelf.canRedo, "Lesson controls do not record draft history")
    shelf.load(song, bar: 2)
    let original = shelf.selected
    let path = root.appending(path: "motif.strudel")
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    let code = "// Bandroom cycles 4\nnote(\"a4\")"
    try Data(code.utf8).write(to: path)
    shelf.open(path)
    let imported = shelf.selected
    try FileManager.default.removeItem(at: path)
    let cursor = StrudelPosition3(location: 3, length: 5, scrollY: 30)
    shelf.position = cursor
    shelf.text = code + "\n// scratch 🎵"
    let edited = shelf.text
    shelf.undo()
    try check(!shelf.canUndo && shelf.canRedo && shelf.selected == original && shelf.items.count == 1,
      "Undo import restores the previous tab")
    shelf.redo()
    try check(shelf.selected == imported && shelf.text == edited && shelf.position == cursor &&
      shelf.cycles == 4 && shelf.bar == 2, "Redo import restores latest code without rereading the file")
    let oldName = shelf.name
    shelf.rename("Line A")
    shelf.bar = 0
    shelf.cycles = 3
    shelf.select(original)
    shelf.undo()
    try check(shelf.selected == imported && shelf.bar == 0 && shelf.cycles == 4 && shelf.text == edited,
      "Undo placement follows the affected tab after switching")
    shelf.undo()
    shelf.undo()
    try check(shelf.bar == 2 && shelf.name == oldName && shelf.position == cursor,
      "Undo bar and rename preserve the native selection")
    shelf.redo()
    shelf.redo()
    shelf.redo()
    try check(shelf.name == "Line A" && shelf.bar == 0 && shelf.cycles == 3 && !shelf.canRedo,
      "Redo metadata in original order")
    shelf.example()
    let previousOrder = shelf.items.map(\.id)
    shelf.select(imported)
    shelf.remove()
    shelf.undo()
    try check(shelf.selected == imported && shelf.text == edited && shelf.items.map(\.id) == previousOrder &&
      shelf.name == "Line A" && shelf.position == cursor, "Restore a deleted draft at its original index")
    shelf.redo()
    try check(!shelf.items.contains { $0.id == imported }, "Redo targets the deleted document ID")
    shelf.undo()
    shelf.rename("")
    try check(shelf.canRedo, "Rejected command leaves redo intact")
    shelf.rename("Line B")
    try check(!shelf.canRedo, "A new edit clears the forward branch")
    shelf.undo()
    shelf.position = StrudelPosition3()
    try check(shelf.canRedo, "Cursor movement does not consume redo")
    shelf.text += "\n// next take"
    shelf.flush()
    try check(!shelf.canRedo, "Editing source invalidates a pending document redo")
    let reopened = StrudelDrafts3(directory: root)
    reopened.load(song, bar: 0)
    try check(!reopened.canUndo && !reopened.canRedo && reopened.text == shelf.text,
      "Persist current documents only, never history")
    let projectFolder = root.appending(path: song.id.uuidString)
    let index = projectFolder.appending(path: "index.plist")
    let backup = projectFolder.appending(path: "backup.plist")
    let frozen = shelf.items.map(\.id)
    try FileManager.default.moveItem(at: index, to: backup)
    try FileManager.default.createDirectory(at: index, withIntermediateDirectories: false)
    shelf.undo()
    try check(shelf.needsExport && shelf.items.map(\.id) == frozen && shelf.canUndo && !shelf.canRedo,
      "An index write failure preserves the shelf and does not move the history cursor")
    try FileManager.default.removeItem(at: index)
    try FileManager.default.moveItem(at: backup, to: index)
    shelf.undo()
    try check(!shelf.needsExport && shelf.items.count == 2 && shelf.canRedo,
      "Retry the same undo after storage recovery")
    shelf.load(Opus(), bar: 0)
    try check(!shelf.canUndo && !shelf.canRedo, "No draft history crosses project boundaries")
    for i in 1...45 { shelf.rename("Take \(i)") }
    for _ in 1...45 { shelf.undo() }
    try check(!shelf.canUndo && shelf.name == "Take 5", "Draft history retains at most forty commands")
  }
}
