import SwiftUI

/// Device-local working copies. Neither the project, its undo stack nor an agent
/// receives an uncommitted draft. Code is stored separately from cursor metadata.
@MainActor final class StrudelDrafts3: ObservableObject {
  /// Baseline of a committed copy, independent of subsequent typing. Checking out
  /// an older version can keep both the project UUID and source but change tracks.
  fileprivate struct Origin: Codable, Equatable {
    let binding: StrudelBinding3
    let sourceHash: String

    init?(_ score: Opus) {
      guard let binding = score.strudelBinding, let bytes = score.strudelOriginal else { return nil }
      self.binding = binding
      sourceHash = Files3.hash(bytes)
    }
  }
  struct Item: Identifiable, Codable {
    var id = UUID()
    var name: String
    fileprivate var bar: Int
    fileprivate var cycles: Int
    fileprivate var sourceID: UUID?
    fileprivate var origin: Origin?
    fileprivate var position = StrudelPosition3()
  }
  private struct Index: Codable {
    let items: [Item]
    let selected: UUID
  }

  // Only the inverse of a removal retains text. History never enters index.plist.
  // Native editors own their keystrokes independently from document operations.
  private enum Edit {
    case insert(Item, String, Int)
    case remove(UUID, activate: UUID)
    case rename(UUID, String)
    case bar(UUID, Int)
    case cycles(UUID, Int)
  }
  @Published private var past = [Edit]()
  @Published private var future = [Edit]()
  var canUndo: Bool { !storageBlocked && !past.isEmpty }
  var canRedo: Bool { !storageBlocked && !future.isEmpty }
  var undoLabel: String { actionLabel(past.last, redo: false) }
  var redoLabel: String { actionLabel(future.last, redo: true) }

  private func actionLabel(_ edit: Edit?, redo: Bool) -> String {
    let target: String
    let operation: String
    switch edit {
    case .insert(let item, _, _):
      operation = redo ? tr("新增草稿", "add draft") : tr("删除草稿", "delete draft")
      target = item.name
    case .remove(let id, _):
      operation = redo ? tr("删除草稿", "delete draft") : tr("新增草稿", "add draft")
      target = items.first { $0.id == id }?.name ?? ""
    case .rename(let id, _), .bar(let id, _), .cycles(let id, _):
      if case .rename = edit { operation = tr("草稿改名", "rename draft") }
      else if case .bar = edit { operation = tr("起始小节", "start bar") }
      else { operation = tr("周期数", "cycle count") }
      target = items.first { $0.id == id }?.name ?? ""
    case nil:
      return redo ? tr("重做草稿操作", "Redo draft action") : tr("撤销草稿操作", "Undo draft action")
    }
    return (redo ? tr("重做", "Redo ") : tr("撤销", "Undo ")) + operation + " · " + target
  }

  @Published private(set) var items: [Item] = []
  @Published private(set) var selected = UUID()
  @Published private(set) var needsExport = false
  @Published var error = ""
  @Published var text = "" {
    didSet {
      guard !restoring else { return }
      guard text.utf8.count <= Strudel3.limit else {
        text = oldValue
        error = Self.sizeMessage
        return
      }
      if !future.isEmpty { future.removeAll() }
      codeChanged = true
      schedule()
    }
  }
  @Published var bar = 0 {
    didSet {
      guard !restoring, bar != oldValue else { return }
      record(.bar(selected, oldValue))
      schedule()
    }
  }
  @Published var cycles = 1 {
    didSet {
      guard !restoring, cycles != oldValue else { return }
      record(.cycles(selected, oldValue))
      schedule()
    }
  }
  @Published var position = StrudelPosition3() {
    didSet { if position != oldValue { schedule() } }
  }

  private let directory: URL
  private var projectID: UUID?
  private var lastBar = 0
  private var restoring = false
  private var dirty = false
  private var codeChanged = false
  private var pending: Task<Void, Never>?
  private var storageBlocked = false
  private static let capacity = 8
  private static var sizeMessage: String {
    tr("每份草稿最多 256 KiB。已保留原稿。", "A draft can contain up to 256 KiB. The previous text was kept.")
  }
  private var current: Int? { items.firstIndex { $0.id == selected } }
  private var folder: URL { directory.appending(path: projectID?.uuidString ?? "") }
  private var indexURL: URL { folder.appending(path: "index.plist") }
  private func sourceURL(_ id: UUID) -> URL { folder.appending(path: id.uuidString + ".strudel") }
  var name: String { current.map { items[$0].name } ?? "" }
  var canDelete: Bool { !storageBlocked && items.count > 1 }
  var canAdd: Bool { !storageBlocked && items.count < Self.capacity }

  /// Legacy drafts, file imports and generated notes have no proven link. They
  /// can still be explicitly previewed against the project's current binding.
  func prefersUpdate(in score: Opus) -> Bool {
    guard projectID == score.id, !storageBlocked, let i = current, let origin = items[i].origin,
      origin.binding.bar == bar, origin.binding.cycles == cycles,
      score.bars.indices.contains(bar), score.clock.start(of: bar) == origin.binding.startBeat,
      origin == Origin(score) else { return false }
    return Set(origin.binding.partIDs).isSubset(of: score.parts.map(\.id))
  }

  /// Call only after the exact preview has been installed successfully.
  func rememberCommit(_ score: Opus) {
    guard projectID == score.id, !storageBlocked, let i = current, let origin = Origin(score),
      origin.binding.bar == bar, origin.binding.cycles == cycles,
      score.strudelOriginal?.elementsEqual(text.utf8) == true else { return }
    items[i].origin = origin
    schedule()
  }

  init(directory: URL = URL.applicationSupportDirectory.appending(path: "Bandroom-Strudel-Drafts-v1")) {
    self.directory = directory
  }

  private func schedule() {
    guard !restoring, projectID != nil else { return }
    dirty = true
    pending?.cancel()
    pending = Task { [weak self] in
      do { try await Task.sleep(nanoseconds: 650_000_000) } catch { return }
      self?.flush()
    }
  }

  /// Flush on desk changes, scene deactivation and before changing the active file.
  func flush() {
    pending?.cancel()
    pending = nil
    guard dirty, !storageBlocked, let i = current else { return }
    var next = items
    next[i].bar = min(lastBar, max(0, bar))
    next[i].cycles = min(64, max(1, cycles))
    next[i].position = position
    let old = items[i].sourceID
    guard publish(next, selected: selected, writing: codeChanged ? text : nil) else { return }
    if codeChanged, let old { try? FileManager.default.removeItem(at: sourceURL(old)) }
    codeChanged = false
    dirty = false
  }

  /// Publish a new immutable text body first, then atomically point the index at it.
  /// Cursor moves and metadata edits rewrite only the small index. A failed commit
  /// leaves the old pair and the undo/redo lists intact.
  private func publish(_ next: [Item], selected id: UUID, writing contents: String?) -> Bool {
    guard let i = next.firstIndex(where: { $0.id == id }) else { return false }
    var committed = next
    let replacement = contents == nil ? nil : UUID()
    do {
      try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
      if let replacement, let contents {
        try Data(contents.utf8).write(to: sourceURL(replacement), options: .atomic)
        committed[i].sourceID = replacement
      }
      let bytes = try PropertyListEncoder().encode(Index(items: committed, selected: id))
      try bytes.write(to: indexURL, options: .atomic)
      items = committed
      if needsExport { error = "" }
      needsExport = false
      return true
    } catch {
      if let replacement { try? FileManager.default.removeItem(at: sourceURL(replacement)) }
      needsExport = true
      self.error = tr("草稿未保存，请先导出。", "Draft not saved. Export a copy first.")
      return false
    }
  }

  private func record(_ inverse: Edit) {
    guard projectID != nil, !storageBlocked else { return }
    past.append(inverse)
    if past.count > 40 { past.removeFirst() }
    future.removeAll()
  }
  func undo() {
    guard let edit = past.last, let inverse = apply(edit) else { return }
    past.removeLast()
    future.append(inverse)
  }
  func redo() {
    guard let edit = future.last, let inverse = apply(edit) else { return }
    future.removeLast()
    past.append(inverse)
  }

  /// Derive the inverse from the live document. Undoing a creation after typing
  /// must allow redo to restore the latest text and position, even without the file
  /// originally imported from another app.
  private func apply(_ edit: Edit) -> Edit? {
    guard projectID != nil, !storageBlocked else { return nil }
    if codeChanged { dirty = true } // Include the untouched seed on the first edit.
    flush()
    guard !dirty else { return nil }
    var next = items
    let activate: UUID
    let inverse: Edit
    var inserted: String?
    var removed: UUID?
    switch edit {
    case .insert(let item, let contents, let at):
      guard canAdd, (0...next.count).contains(at), !next.contains(where: { $0.id == item.id }) else { return nil }
      next.insert(item, at: at)
      inserted = contents
      activate = item.id
      inverse = .remove(item.id, activate: selected)
    case .remove(let id, let other):
      guard canDelete, let i = next.firstIndex(where: { $0.id == id }) else { return nil }
      let item = next.remove(at: i)
      guard let contents = source(item) else { return nil }
      removed = item.sourceID
      activate = other
      inverse = .insert(item, contents, i)
    case .rename(let id, let name):
      guard let i = next.firstIndex(where: { $0.id == id }) else { return nil }
      inverse = .rename(id, next[i].name)
      next[i].name = name
      activate = id
    case .bar(let id, let value):
      guard let i = next.firstIndex(where: { $0.id == id }) else { return nil }
      inverse = .bar(id, next[i].bar)
      next[i].bar = min(lastBar, max(0, value))
      activate = id
    case .cycles(let id, let value):
      guard let i = next.firstIndex(where: { $0.id == id }) else { return nil }
      inverse = .cycles(id, next[i].cycles)
      next[i].cycles = value
      activate = id
    }
    guard let item = next.first(where: { $0.id == activate }),
      let contents = inserted ?? source(item),
      publish(next, selected: activate, writing: inserted) else { return nil }
    restore(item, contents)
    if let removed { try? FileManager.default.removeItem(at: sourceURL(removed)) }
    error = ""
    return inverse
  }

  private func source(_ item: Item) -> String? {
    if item.id == selected { return text }
    guard let contents = body(item) else {
      error = tr("这份草稿无法读取。请保留当前内容。", "Unable to read the requested draft. Your current text is intact.")
      return nil
    }
    return contents
  }

  private func restore(_ item: Item, _ contents: String) {
    restoring = true
    selected = item.id
    text = contents
    bar = min(lastBar, max(0, item.bar))
    cycles = min(64, max(1, item.cycles))
    position = item.position
    restoring = false
  }

  private static func marker(_ source: String) -> Int? {
    let prefix = "// Bandroom cycles "
    guard let line = source.split(whereSeparator: \.isNewline).first, line.hasPrefix(prefix),
      let n = Int(line.dropFirst(prefix.count)), (1...64).contains(n) else { return nil }
    return n
  }

  private func body(_ item: Item) -> String? {
    guard let id = item.sourceID, let data = try? Strudel3.bytes(sourceURL(id)) else { return nil }
    return String(data: data, encoding: .utf8)
  }

  func load(_ project: Opus, bar cursor: Int) {
    flush()
    lastBar = max(0, project.bars.count - 1)
    if projectID == project.id {
      if bar > lastBar {
        restoring = true
        bar = lastBar
        restoring = false
        schedule()
      }
      return
    }
    past.removeAll()
    future.removeAll()
    projectID = project.id
    storageBlocked = false
    dirty = false
    codeChanged = false
    error = ""
    needsExport = false
    if FileManager.default.fileExists(atPath: indexURL.path) {
      if let bytes = try? Strudel3.bytes(indexURL), bytes.count <= 65_536,
        let index = try? PropertyListDecoder().decode(Index.self, from: bytes),
        (1...Self.capacity).contains(index.items.count),
        Set(index.items.map(\.id)).count == index.items.count,
        Set(index.items.compactMap(\.sourceID)).count == index.items.count,
        let item = index.items.first(where: { $0.id == index.selected }),
        let contents = body(item)
      {
        items = index.items
        restore(item, contents)
        return
      }
      // Never write a fallback example over a damaged index.
      storageBlocked = true
      needsExport = true
      error = tr("本机草稿无法读取。已暂停保存，请导出副本。",
        "Local drafts could not be read. Saving is paused. Export a copy.")
    }

    let source = project.strudelOriginal.flatMap { String(data: $0, encoding: .utf8) }
    let seed = source ?? Strudel3.example
    let first = Item(
      name: source == nil ? tr("示例 · 钢琴与鼓", "Example · Piano and drums") : tr("导入原文副本", "Imported source copy"),
      bar: project.strudelBinding?.bar ?? cursor,
      cycles: project.strudelBinding?.cycles ?? Self.marker(seed) ?? 1, origin: Origin(project))
    items = [first]
    restore(first, seed)
    // Merely visiting the workspace does not copy a score to disk.
    codeChanged = true
  }

  func select(_ id: UUID) {
    guard id != selected, let item = items.first(where: { $0.id == id }) else { return }
    guard let next = source(item) else { return }
    flush()
    guard !dirty else { return }
    error = ""
    restore(item, next)
    dirty = true
    flush()
  }

  private func title(_ input: String) -> String {
    let clean = input.components(separatedBy: .controlCharacters).joined(separator: " ")
      .trimmingCharacters(in: .whitespacesAndNewlines)
    let short = String(clean.prefix(48))
    return short.utf8.count <= 512 ? short : ""
  }
  func rename(_ input: String) {
    guard let i = current, !storageBlocked else { return }
    let next = title(input)
    guard !next.isEmpty, !items.contains(where: { $0.id != selected && $0.name == next }) else {
      error = tr("请使用不同的非空名称。", "Enter a unique, nonempty name.")
      return
    }
    error = ""
    guard items[i].name != next else { return }
    if let inverse = apply(.rename(selected, next)) { record(inverse) }
  }

  func remove() {
    guard canDelete, let i = current else { return }
    let other = items[i == 0 ? 1 : i - 1].id
    if let inverse = apply(.remove(selected, activate: other)) { record(inverse) }
  }

  /// File import, examples and note export always create a separate local document.
  func add(_ contents: String, name: String, bar: Int? = nil, cycles: Int? = nil) {
    insert(contents, name: name, bar: bar, cycles: cycles, origin: nil)
  }

  private func insert(_ contents: String, name: String, bar: Int?, cycles: Int?, origin: Origin?) {
    guard projectID != nil, !storageBlocked else { return }
    guard contents.utf8.count <= Strudel3.limit else { error = Self.sizeMessage; return }
    guard canAdd else {
      error = tr("每个工程最多 8 份草稿。请先导出并删除一份。", "Eight drafts per project. Export and remove one first.")
      return
    }
    let clean = title(name)
    let root = clean.isEmpty ? tr("新草稿", "New draft") : clean
    var unique = root
    var n = 2
    while items.contains(where: { $0.name == unique }) {
      unique = String(root.prefix(45)) + " \(n)"
      n += 1
    }
    let item = Item(name: unique, bar: bar ?? self.bar, cycles: cycles ?? Self.marker(contents) ?? 1,
      origin: origin)
    if let inverse = apply(.insert(item, contents, items.count)) { record(inverse) }
  }

  func example() { add(Strudel3.example, name: tr("示例 · 钢琴与鼓", "Example · Piano and drums")) }

  func open(_ url: URL) {
    let access = url.startAccessingSecurityScopedResource()
    defer { if access { url.stopAccessingSecurityScopedResource() } }
    do {
      let bytes = try Strudel3.bytes(url)
      guard let source = String(data: bytes, encoding: .utf8) else {
        throw OpusError(tr("请选择 UTF-8 文本文件。", "Choose a UTF-8 text file."))
      }
      add(source, name: url.lastPathComponent)
    } catch { self.error = error.localizedDescription }
  }

  func generated(_ project: Opus) { copy(project, original: false) }
  func original(_ project: Opus) { copy(project, original: true) }
  private func copy(_ project: Opus, original: Bool) {
    guard project.id == projectID else {
      error = tr("工程已切换，请重新打开编辑器。", "Project changed. Reopen the editor.")
      return
    }
    do {
      let data = try Strudel3.export(project, original: original)
      guard let source = String(data: data, encoding: .utf8) else { throw OpusError("UTF-8 required") }
      if original {
        insert(source, name: tr("导入原文副本", "Imported source copy"), bar: project.strudelBinding?.bar,
          cycles: project.strudelBinding?.cycles, origin: Origin(project))
      } else {
        add(source, name: tr("工程音符副本", "Project notes copy"), bar: 0)
      }
    } catch { self.error = error.localizedDescription }
  }
}
