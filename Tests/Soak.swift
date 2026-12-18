import CryptoKit
import Darwin
import Foundation

// Reuse one process for every load, edit and bounce to expose retained objects.
@main struct Soak {
  static func main() throws {
    let input = try JSONEncoder().encode(Song.canon())
    let start = ProcessInfo.processInfo.systemUptime
    var first = ""
    var trend = [Double]()
    let cycles = 40
    for i in 1...cycles {
      try autoreleasepool {
        let song = try Song.read(input)
        var scratch = song
        scratch.splice(20, 0, 1, copy: true)
        scratch.splice(20, 1, 0)
        let restored = try Song.read(JSONEncoder().encode(scratch))
        precondition(restored.bars == 42 && restored.scenes.count == 5)
        let data = try song.wav()
        let digest = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
        if i == 1 { first = digest }
        precondition(digest == first && data.count == 9_261_044)
      }
      var usage = rusage()
      getrusage(RUSAGE_SELF, &usage)
      let mb = Double(usage.ru_maxrss) / 1_048_576
      trend.append(mb)
      if i % 10 == 0 { fputs("pass \(i) peak \(mb) MiB\n", stderr) }
    }
    let stats: [String: Any] = [
      "passes": cycles, "audio_seconds": cycles * 105, "sha256": first, "peak_rss_mib": trend,
      "elapsed_s": ProcessInfo.processInfo.systemUptime - start,
    ]
    let data = try JSONSerialization.data(
      withJSONObject: stats, options: [.prettyPrinted, .sortedKeys])
    print(String(decoding: data, as: UTF8.self))
  }
}
