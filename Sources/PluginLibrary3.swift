import Foundation

/// Each manifest is a single atomic record. Renaming it enables or disables it.
/// Discovery isolates corrupt files instead of blocking the entire library.
struct PluginLibrary3 {
  let directory: URL
  static let local = Self(directory: URL.applicationSupportDirectory
    .appending(path: "Bandroom-Studio-3/ArrangementPlugins"))
  struct Entry: Identifiable {
    let plugin: ArrangementPlugin3
    let enabled: Bool
    var id: String { plugin.id }
  }
  struct Inventory {
    var entries = [Entry]()
    var rejected = [String]()
  }
  private func path(_ plugin: ArrangementPlugin3, _ enabled: Bool) -> URL {
    directory.appendingPathComponent(plugin.id + (enabled ? ".json" : ".disabled"))
  }
  func discover() throws -> Inventory {
    let fm = FileManager.default
    guard fm.fileExists(atPath: directory.path) else { return Inventory() }
    var result = Inventory()
    for file in try fm.contentsOfDirectory(at: directory, includingPropertiesForKeys: [.isSymbolicLinkKey])
      .sorted(by: { $0.lastPathComponent < $1.lastPathComponent })
      where ["json", "disabled"].contains(file.pathExtension) {
      let enabled = file.pathExtension == "json"
      guard (try? file.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink) == false,
        let plugin = try? ArrangementPlugin3.parse(ArrangementPlugin3.read(file)),
        file.lastPathComponent == path(plugin, enabled).lastPathComponent,
        !fm.fileExists(atPath: path(plugin, !enabled).path)
      else {
        result.rejected.append(file.lastPathComponent)
        continue
      }
      result.entries.append(Entry(plugin: plugin, enabled: enabled))
    }
    return result
  }
  func install(_ bytes: Data) throws {
    let plugin = try ArrangementPlugin3.parse(bytes)
    let files = FileManager.default
    try files.createDirectory(at: directory, withIntermediateDirectories: true)
    guard !files.fileExists(atPath: path(plugin, true).path),
      !files.fileExists(atPath: path(plugin, false).path) else {
      throw OpusError(tr("标识已安装。如需更换，请先移除旧版。", "ID already installed. Remove the old version before replacing it."))
    }
    let staging = directory.appendingPathComponent(UUID().uuidString + ".importing")
    try bytes.write(to: staging, options: .withoutOverwriting)
    defer { try? files.removeItem(at: staging) }
    try files.moveItem(at: staging, to: path(plugin, true))
  }
  func toggle(_ item: Entry) throws {
    try FileManager.default.moveItem(at: path(item.plugin, item.enabled), to: path(item.plugin, !item.enabled))
  }
  func remove(_ item: Entry) throws {
    let file = path(item.plugin, item.enabled)
    guard try file.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile == true else { throw Failure.invalid }
    try FileManager.default.removeItem(at: file)
  }
}
