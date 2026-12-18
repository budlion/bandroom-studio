import Foundation

/// Serial store for one workspace. Snapshot encoding and rotation run on io.
final class Vault3 {
  let folder: URL
  let io = DispatchQueue(label: "studio.bandroom.vault", qos: .utility)
  private let byteLimit: Int
  init(_ url: URL, byteLimit: Int = Opus.maxProjectBytes) {
    folder = url
    self.byteLimit = byteLimit
  }
  var current: URL { folder.appendingPathComponent("current.json") }
  var backup: URL { folder.appendingPathComponent("previous.json") }
  func sizes() -> [String: Int64] {
    var result = [String: Int64]()
    for file in [current] + versions() {
      if let bytes = try? file.resourceValues(forKeys: [.fileSizeKey]).fileSize {
        result[file.lastPathComponent] = Int64(bytes)
      }
    }
    return result
  }
  func load() -> (Opus, String)? {
    for f in [current, backup] {
      if let s = try? Opus.read(Files3.read(f)) {
        return (s, f == current ? "已恢复上次会话" : "上次保存异常，已恢复前一份备份")
      }
    }
    return nil
  }
  // Accessed only by the serial writer. A digest is valid only after the
  // checked score has reached disk. Unknown bytes always take the full decoder.
  private var lastWrittenDigest: String?
  func store(_ score: Opus, version: Bool = false) throws {
    let fm = FileManager.default
    try fm.createDirectory(at: folder, withIntermediateDirectories: true)
    _ = try score.checked()
    let data = try score.data3(limit: byteLimit)
    if version {
      let formatter = DateFormatter()
      formatter.dateFormat = "yyyy-MM-dd HH.mm.ss"
      let name = String(score.title.prefix(38)).replacingOccurrences(of: "/", with: "－")
        .replacingOccurrences(of: ":", with: "－")
      let shortName = name.utf8.count <= 155 ? name : "工程"
      let file =
        formatter.string(from: Date()) + " · " + shortName + " · " + UUID().uuidString.prefix(5)
        + ".json"
      try data.write(to: folder.appendingPathComponent(String(file)), options: .atomic)
    } else {
      if let raw = try? Files3.read(current) {
        let unchanged = lastWrittenDigest.map { Files3.hash(raw) == $0 } ?? false
        if unchanged || (try? Opus.read(raw)) != nil {
          try raw.write(to: backup, options: .atomic)
        }
      }
      try data.write(to: current, options: .atomic)
      lastWrittenDigest = Files3.hash(data)
    }
  }
  func versions() -> [URL] {
    let files =
      (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil))
      ?? []
    return files.filter { $0.pathExtension == "json" && $0.lastPathComponent != "current.json" }
      .sorted { $0.lastPathComponent > $1.lastPathComponent }
  }
}
