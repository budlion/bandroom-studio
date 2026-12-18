import Foundation

let cn =
  "钢琴 吉他 贝斯 鼓组 人声 管风琴 竖琴 古筝 二胡 小提琴 中提琴 大提琴 低音提琴 长笛 双簧管 单簧管 巴松 圆号 小号 长号 大号 定音鼓".components(
    separatedBy: " ") + extras.map { $0.zh }
let en =
  "Piano,Guitar,Bass,Drums,Voice,Pipe Organ,Harp,Guzheng,Erhu,Violin,Viola,Cello,Double Bass,Flute,Oboe,Clarinet,Bassoon,French Horn,Trumpet,Trombone,Tuba,Timpani"
  .components(separatedBy: ",") + extras.map { $0.english }
let low =
  [21, 40, 28, 0, 0, 24, 24, 38, 62, 55, 48, 36, 28, 60, 58, 50, 34, 35, 52, 40, 28, 38]
  + extras.map { $0.lo }
let high =
  [
    108, 88, 67, 10, 0, 108, 103, 86, 93, 103, 93, 84, 67, 96, 91, 94, 76, 77, 82, 72, 58, 57,
  ] + extras.map { $0.hi }
let standard = [0.75, 0.5, 0.5, 0.15]
let drums = [36, 38, 42, 47, 49, 46, 50, 41, 51, 37, 44]
func pitch(_ n: Int) -> String {
  ["C", "C♯", "D", "D♯", "E", "F", "F♯", "G", "G♯", "A", "A♯", "B"][n % 12] + String(n / 12 - 1)
}
func black(_ n: Int) -> Bool { [1, 3, 6, 8, 10].contains(n % 12) }
func clip<T: Comparable>(_ n: T, _ a: T, _ b: T) -> T { min(max(n, a), b) }
struct Note: Codable, Identifiable {
  var id = UUID()
  var t: Int, n: Int, s: Int, d: Int, v = 96
  var lag = 0.0
  var string: Int?, fret: Int?, sourceOffset: Double?
  var end: Int { s + d }
}
enum Failure: Error { case invalid }
struct Song: Codable {
  var pan = [Int: Double]()
  var reverb = Hall.original
  var reverbAutomation = true
  var halls = [HallScene]()
  var scenes = [RigScene]()
  var automation = true
  var piano: PianoVoice = .concert
  var genre: Genre = .rock
  var rig: GuitarRig = .crunch
  var title = "Untitled", bpm = 96
  var chords = Array(repeating: "", count: 4), sections = ["Intro"], markers = [0]
  var extraTracks = [Int](), events = [Note]()
  var volume = Array(repeating: 0.86, count: 5), mute = Array(repeating: false, count: 5),
    solo = Array(repeating: false, count: 5)
  var tones = [Int: [Double]](), voice: Data?
  var lo = 0, hi = 3, loop = false
  var tracks: [Int] { Array(0...4) + extraTracks }
  var bars: Int { chords.count }
  var step: Double { 15 / Double(bpm) }
  func audible(_ t: Int) -> Bool { !mute[t] && (!tracks.contains { solo[$0] } || solo[t]) }
  func section(_ b: Int) -> Int { markers.lastIndex { $0 <= b } ?? 0 }
  mutating func toggle(_ t: Int) {
    guard t >= 5 && cn.indices.contains(t) else { return }
    if extraTracks.contains(t) {
      extraTracks.removeAll { $0 == t }
      events.removeAll { $0.t == t }
      tones[t] = nil
      pan[t] = nil
      for i in halls.indices { halls[i].sends[t] = nil }
      mute[t] = false
      solo[t] = false
      volume[t] = 0.86
      if extraTracks.isEmpty {
        volume.removeLast(cn.count - 5)
        mute.removeLast(cn.count - 5)
        solo.removeLast(cn.count - 5)
      }
    } else {
      if extraTracks.isEmpty {
        volume += Array(repeating: 0.86, count: cn.count - 5)
        mute += Array(repeating: false, count: cn.count - 5)
        solo += Array(repeating: false, count: cn.count - 5)
      }
      extraTracks.append(t)
    }
  }
  static func read(_ data: Data) throws -> Song {
    guard data.count <= 140_000_000,
      var obj = try JSONSerialization.jsonObject(with: data) as? [String: Any],
      let c = obj["chords"] as? [String], (1...128).contains(c.count)
    else { throw Failure.invalid }
    if obj["markers"] == nil { obj["markers"] = Array(stride(from: 0, to: c.count, by: 4)) }
    if var notes = obj["events"] as? [[String: Any]] {
      for i in notes.indices where notes[i]["lag"] == nil { notes[i]["lag"] = 0 }
      obj["events"] = notes
    }
    var defaults =
      try JSONSerialization.jsonObject(with: JSONEncoder().encode(Song())) as! [String: Any]
    defaults["hi"] = min(3, c.count - 1)
    defaults.merge(obj) { _, v in v }
    var a = try JSONDecoder().decode(
      Song.self, from: JSONSerialization.data(withJSONObject: defaults))
    let k = a.extraTracks.isEmpty ? 5 : cn.count
    if k > 5 && a.volume.count == 22 && a.solo.count == 22 && a.mute.count == 22 {
      a.volume += Array(repeating: 0.86, count: k - 22)
      a.mute += Array(repeating: false, count: k - 22)
      a.solo += Array(repeating: false, count: k - 22)
    }
    guard a.validHalls, a.scenes.count <= 128, Set(a.scenes.map { $0.id }).count == a.scenes.count,
      a.scenes.map({ $0.step }) == Set(a.scenes.map { $0.step }).sorted(),
      a.scenes.allSatisfy({ $0.step >= 0 && $0.step < a.bars * 16 && $0.rig.valid }), a.rig.valid,
      (50...210).contains(a.bpm), a.markers.first == 0, a.markers.count == a.sections.count,
      a.markers == Set(a.markers).sorted(), a.markers.last! < a.bars, a.lo >= 0, a.hi >= a.lo,
      a.hi < a.bars,
      Set(a.tracks).count == a.tracks.count, a.tracks.allSatisfy({ cn.indices.contains($0) }),
      a.volume.count == k, a.mute.count == k, a.solo.count == k,
      a.volume.allSatisfy({ (0...1).contains($0) }),
      a.tones.values.allSatisfy({ $0.count == 4 && $0.allSatisfy { (0...1).contains($0) } }),
      a.events.count <= 16384, Set(a.events.map(\.id)).count == a.events.count
    else { throw Failure.invalid }
    for e in a.events {
      guard a.tracks.contains(e.t), (low[e.t]...high[e.t]).contains(e.n), e.s >= 0,
        e.s < a.bars * 16, e.d > 0, e.d <= a.bars * 16 - e.s, (1...127).contains(e.v),
        (0...0.3).contains(e.lag), (1...6).contains(e.string ?? 1), (0...24).contains(e.fret ?? 0),
        (0...616).contains(e.sourceOffset ?? 0), e.t == 4 ? a.voice != nil : e.sourceOffset == nil
      else { throw Failure.invalid }
    }
    return a
  }
  func cut(_ e: Note, _ l: Int, _ r: Int, _ shift: Int) -> [Note] {
    if e.end <= l { return [e] }
    var b = e
    if e.s >= r {
      b.s += shift
      return [b]
    }
    var out = [Note]()
    if e.s < l {
      if e.end > r && shift == l - r && e.t != 4 && e.t != 3 {
        b.d += shift
        return [b]
      }
      b.d = l - e.s
      out.append(b)
    }
    if e.end > r && e.t != 3 {
      b.id = UUID()
      b.s = r + shift
      b.d = e.end - r
      b.lag = 0
      if e.t == 4 {
        let offset = (e.sourceOffset ?? 0) + max(0, Double(r - e.s) * step - e.lag)
        guard offset <= 616 else { return out }
        b.sourceOffset = offset
      }
      out.append(b)
    }
    return out
  }
  mutating func splice(_ i: Int, _ count: Int, _ add: Int, copy: Bool = false) {
    let j = i + count
    let delta = add - count
    guard i >= 0, j <= bars, (1...128).contains(bars + delta) else { return }
    var result = events.flatMap { cut($0, i * 16, j * 16, delta * 16) }
    if copy {
      for var e in events where e.s / 16 == i - 1 {
        e.id = UUID()
        e.s += 16
        e.d = min(e.d, (i + 1) * 16 - e.s)
        result.append(e)
      }
    }
    guard result.count <= 16384 else { return }
    spliceHalls(i, count, add, copy)
    spliceScenes(i * 16, j * 16, add * 16, copy: copy)
    events = result
    var groups = (0..<bars).map { section($0) }
    groups.replaceSubrange(i..<j, with: Array(repeating: section(max(0, i - 1)), count: add))
    chords.replaceSubrange(i..<j, with: Array(repeating: copy ? chords[i - 1] : "", count: add))
    markers = groups.indices.filter { $0 == 0 || groups[$0] != groups[$0 - 1] }
    sections = markers.map { sections[groups[$0]] }
    if lo >= i && hi < j { loop = false }
    lo = clip(lo >= j ? lo + delta : min(lo, i), 0, bars - 1)
    hi = clip(hi >= j ? hi + delta : min(hi, i - 1), lo, bars - 1)
  }
  static func blank(_ style: Genre) -> Song {
    var a = Song()
    a.genre = style
    a.reverb = Hall.presets[style == .classical ? 2 : 0].2
    if style == .classical {
      a.rig = .nylon
      a.toggle(9)
      a.toggle(11)
    } else {
      a.bpm = 120
    }
    return a
  }
  static func demo(_ star: Bool = false) -> Song {
    if !star { return .rock() }
    var a = Song()
    a.genre = .classical
    a.rig = .nylon
    a.title = "星河"
    a.bpm = 96
    a.chords = "D Bm G A D Bm G A Bm G A D".components(separatedBy: " ")
    a.markers = [0, 4, 8]
    a.sections = ["拨弦", "对话", "合奏"]
    for t in [5, 6, 7, 8, 9, 11, 13, 17, 21] { a.toggle(t) }
    if let url = Bundle.main.url(forResource: "Stars", withExtension: "csv"),
      let s = try? String(contentsOf: url, encoding: .utf8)
    {
      for line in s.split(separator: "\n") {
        let x = line.split(separator: ",").compactMap { Int($0) }
        if x.count == 4 {
          a.events.append(Note(t: x[0], n: x[1], s: x[2], d: x[3], v: x[0] == 0 ? 75 : 94))
        }
      }
    }
    return a
  }
}
