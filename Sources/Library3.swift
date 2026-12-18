import Foundation

/// Opt-in, embedded single-velocity recordings. Copying the returned zones
/// into a track keeps the exact samples with a project when it is shared.
enum Library3 {
  private static let guzheng = load(
    "Zheng", [38, 41, 43, 45, 48, 50, 53, 55, 57, 60, 62, 65, 67, 69, 72, 74])
  private static let erhu = load("Erhu", [62, 64, 67, 69, 71, 74, 76, 79, 81])

  static func zones(_ instrument: Int) -> [Zone3] {
    switch instrument {
    case 7: return guzheng
    case 8: return erhu
    default: return []
    }
  }

  private static func load(_ prefix: String, _ keys: [Int]) -> [Zone3] {
    keys.compactMap { key in
      guard let url = Bundle.main.url(forResource: prefix + String(key), withExtension: "wav"),
        let data = try? Data(contentsOf: url, options: .mappedIfSafe), data.count > 44
      else { return nil }
      return Zone3(root: key, maxVelocity: 127, audio: data)
    }
  }
}
