import SwiftUI

/// Device-local working copies. Neither the project, the undo stack nor an agent
/// receives an uncommitted draft. Code is stored separately from cursor metadata.
@MainActor final class StrudelDrafts3: ObservableObject {
  struct Item: Identifiable, Codable {
    var id = UUID()
    var name: String
    fileprivate var bar: Int
    fileprivate var cycles: Int
    fileprivate var sourceID: UUID?
    fileprivate var position = StrudelPosition3()
  }
  private struct Index: Codable {
    let items: [Item]
    let selected: UUID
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
      codeChanged = true
      schedule()
    }
  }
  @Published var bar = 0 { didSet { if bar != oldValue { schedule() } } }
  @Published var cycles = 1 { didSet { if cycles != oldValue { schedule() } } }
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
    // Publish a new immutable text body first, then atomically point the index at it.
    // Cursor moves rewrite only the small index. A failed commit leaves the last pair intact.
    let replacement = codeChanged ? UUID() : nil
    let previous = items[i].sourceID
    do {
      try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
      if let replacement {
        try Data(text.utf8).write(to: sourceURL(replacement), options: .atomic)
        next[i].sourceID = replacement
      }
      let bytes = try PropertyListEncoder().encode(Index(items: next, selected: selected))
      try bytes.write(to: indexURL, options: .atomic)
      items = next
      if replacement != nil, let previous { try? FileManager.default.removeItem(at: sourceURL(previous)) }
      if needsExport { error = "" }
      needsExport = false
      codeChanged = false
      dirty = false
    } catch {
      if let replacement { try? FileManager.default.removeItem(at: sourceURL(replacement)) }
      needsExport = true
      self.error = tr("草稿未保存，请先导出。", "Draft not saved. Export a copy first.")
    }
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
      if bar > lastBar { bar = lastBar }
      return
    }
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
      cycles: project.strudelBinding?.cycles ?? Self.marker(seed) ?? 1)
    items = [first]
    restore(first, seed)
    // Merely visiting the workspace does not copy a score to disk.
    codeChanged = true
  }

  func select(_ id: UUID) {
    guard id != selected, let item = items.first(where: { $0.id == id }) else { return }
    guard let next = body(item) else {
      error = tr("这份草稿无法读取。请保留当前内容。", "Unable to read the requested draft. Your current text is intact.")
      return
    }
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
    items[i].name = next
    dirty = true
    flush()
  }

  func remove() {
    guard canDelete, let i = current else { return }
    let old = selected
    select(items[i == 0 ? 1 : i - 1].id)
    guard selected != old, !dirty else { return }
    // select() may have flushed the final keystrokes to a fresh source ID.
    let oldSource = items.remove(at: i).sourceID
    dirty = true
    flush()
    if !dirty, let oldSource { try? FileManager.default.removeItem(at: sourceURL(oldSource)) }
  }

  /// File import, examples and note export always create a separate local document.
  func add(_ contents: String, name: String, bar: Int? = nil, cycles: Int? = nil) {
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
    // Store the untouched initial copy as well when the user adds a second file.
    dirty = true
    flush()
    guard !dirty else { return }
    let item = Item(name: unique, bar: bar ?? self.bar, cycles: cycles ?? Self.marker(contents) ?? 1)
    error = ""
    items.append(item)
    restore(item, contents)
    dirty = true
    codeChanged = true
    flush()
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
        add(source, name: tr("导入原文副本", "Imported source copy"), bar: project.strudelBinding?.bar,
          cycles: project.strudelBinding?.cycles)
      } else {
        add(source, name: tr("工程音符副本", "Project notes copy"), bar: 0)
      }
    } catch { self.error = error.localizedDescription }
  }
}
