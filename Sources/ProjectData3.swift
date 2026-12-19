import CryptoKit
import Foundation

/// The same bounded JSON representation is used by the vault, CLI and live edits.
extension Opus {
  func data3(limit: Int = Opus.maxProjectBytes) throws -> Data {
    let e = JSONEncoder()
    e.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
    let data = try e.encode(self)
    guard data.count <= min(limit, Opus.maxProjectBytes) else {
      throw OpusError("工程文件过大，请减少内嵌媒体。 Project too large. Reduce embedded media.")
    }
    return data
  }
}

enum Files3 {
  /// A directory URL can still collide with a regular file. Check its decoded
  /// filesystem name without the directory hint's trailing slash.
  static func exists(_ url: URL) -> Bool {
    var path = url.path(percentEncoded: false)
    while path.last == "/" && path != "/" { path.removeLast() }
    return FileManager.default.fileExists(atPath: path)
  }
  static func read(_ url: URL) throws -> Data {
    guard (try url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0) <= Opus.maxProjectBytes
    else { throw OpusError("文件过大") }
    return try Data(contentsOf: url, options: .mappedIfSafe)
  }
  static func hash(_ bytes: Data) -> String {
    SHA256.hash(data: bytes).map { String(format: "%02x", $0) }.joined()
  }
}
