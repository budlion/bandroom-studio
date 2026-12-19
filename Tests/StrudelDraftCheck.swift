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
    try check(!FileManager.default.fileExists(atPath: root.path), "A lesson without a project never stores a local draft")
    func bodies() throws -> Set<String> {
      let directory = root.appending(path: fresh.id.uuidString)
      return Set(try FileManager.default.contentsOfDirectory(atPath: directory.path).filter { $0.hasSuffix(".strudel") })
    }
    drafts.load(fresh, bar: 3)
    try check(drafts.items.count == 1 && !drafts.canDelete && drafts.text == Strudel3.example &&
      drafts.bar == 3 && !drafts.name.isEmpty, "Explicit example starts at the cursor")
    drafts.remove()
    try check(!drafts.items.isEmpty && !FileManager.default.fileExists(atPath: root.path),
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
    restored.open(URL(fileURLWithPath: "missing-" + UUID().uuidString))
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
  }
}
