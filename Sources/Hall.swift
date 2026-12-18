import Foundation

struct Hall: Equatable, Codable {
  var enabled = true
  var mix = 0.46
  var decay = 0.38
  var damping = 0.46
  var predelay = 0.18
  var legacy = false
  static let original = Hall(mix: 0.58, decay: 0.36, damping: 0.49, predelay: 0, legacy: true)
  static let presets: [(String, String, Hall)] = [
    ("木质琴房", "Wood room", Hall(mix: 0.35, decay: 0.09, damping: 0.65, predelay: 0.055)),
    ("室内乐厅", "Chamber", Hall(mix: 0.46, decay: 0.24, damping: 0.51, predelay: 0.135)),
    ("音乐厅", "Concert hall", Hall()),
    ("山谷长响", "Valley", Hall(mix: 0.52, decay: 0.66, damping: 0.64, predelay: 0.39)),
    ("穹顶教堂", "Cathedral", Hall(mix: 0.53, decay: 0.91, damping: 0.38, predelay: 0.52)),
  ]
  var valid: Bool {
    [mix, decay, damping, predelay].allSatisfy { (0...1).contains($0) }
  }
}
struct HallScene: Equatable, Codable, Identifiable {
  var id = UUID()
  var bar: Int
  var name: String
  var hall: Hall
  var sends: [Int: Double]
}
struct HallCue {
  let frame: Int
  let hall: Hall
  let sends: [Float]
}
extension Song {
  var stereo: Bool {
    !pan.isEmpty || !reverb.legacy || (reverbAutomation && halls.contains { !$0.hall.legacy })
  }
  var validHalls: Bool {
    pan.allSatisfy { cn.indices.contains($0.key) && (-1...1).contains($0.value) } && reverb.valid
      && halls.count <= bars && Set(halls.map(\.id)).count == halls.count
      && halls.map(\.bar) == Set(halls.map(\.bar)).sorted()
      && halls.allSatisfy { scene in
        (0..<bars).contains(scene.bar) && scene.hall.valid
          && scene.sends.allSatisfy { cn.indices.contains($0.key) && (0...1).contains($0.value) }
      }
  }
  func hallCue(_ scene: HallScene?, frame: Int) -> HallCue {
    let volumes = cn.indices.map { t in Float(scene?.sends[t] ?? (tones[t] ?? standard)[3]) }
    var selected = scene?.hall ?? reverb
    if !reverb.enabled { selected.enabled = false }
    return HallCue(frame: frame, hall: selected, sends: volumes)
  }
  mutating func spliceHalls(_ first: Int, _ removed: Int, _ count: Int, _ copy: Bool) {
    let end = first + removed
    let original = copy ? halls.first { $0.bar == first - 1 } : nil
    halls.removeAll { $0.bar >= first && $0.bar < end }
    for i in halls.indices where halls[i].bar >= end { halls[i].bar += count - removed }
    if var cue = original {
      cue.bar = first
      cue.id = UUID()
      halls.append(cue)
      halls.sort { $0.bar < $1.bar }
    }
  }
  static func jade() throws -> Song {
    guard let url = Bundle.main.url(forResource: "Jade", withExtension: "json") else {
      throw Failure.invalid
    }
    return try Song.read(Data(contentsOf: url))
  }
}
