import Foundation

struct KeySignature3: Codable, Equatable {
  var fifths: Int
  var mode: String
  var valid: Bool { (-7...7).contains(fifths) && (mode == "major" || mode == "minor") }
}

struct Bar3: Codable, Equatable {
  var n: Int = 4, d: Int = 4
  var bpm: Double = 96, endBPM: Double = 96
  var label: String = ""
  // A declaration at this barline. nil leaves the preceding signature in force.
  var keySignature: KeySignature3?
  var beats: Double { Double(n) * 4 / Double(max(1, d)) }
  var validMeter: Bool { (1...32).contains(n) && [1, 2, 4, 8, 16].contains(d) }
}
struct BeatClock3 {
  let bars: [Bar3]
  let beats: [Double]
  let times: [Double]
  init(_ bars: [Bar3]) {
    self.bars = bars
    var q = [0.0]
    var t = [0.0]
    for bar in bars {
      q.append(q.last! + bar.beats)
      t.append(t.last! + Self.elapsed(bar, bar.beats))
    }
    beats = q
    times = t
  }
  var duration: Double { times.last ?? 0 }
  var length: Double { beats.last ?? 0 }
  func start(of bar: Int) -> Double { beats[clip(bar, 0, bars.count)] }
  private static func elapsed(_ b: Bar3, _ q: Double) -> Double {
    let difference = b.endBPM - b.bpm
    if abs(difference) < 0.00000001 { return q * 60 / b.bpm }
    return 60 * b.beats / difference * log1p(q * difference / (b.beats * b.bpm))
  }
  private func index(_ x: Double, _ a: [Double]) -> Int {
    var l = 0
    var h = a.count - 1
    while l < h {
      let m = (l + h + 1) / 2
      if a[m] <= x { l = m } else { h = m - 1 }
    }
    return min(l, max(0, bars.count - 1))
  }
  func bar(_ beat: Double) -> Int { index(beat, beats) }
  func seconds(_ beat: Double) -> Double {
    if beat <= 0 || bars.isEmpty { return 0 }
    if beat >= length { return duration }
    let i = index(beat, beats)
    return times[i] + Self.elapsed(bars[i], beat - beats[i])
  }
  func beat(_ seconds: Double) -> Double {
    if seconds <= 0 || bars.isEmpty { return 0 }
    if seconds >= duration { return length }
    let i = index(seconds, times)
    let b = bars[i]
    let t = seconds - times[i]
    let k = (b.endBPM - b.bpm) / b.beats
    let q = abs(b.endBPM - b.bpm) < 0.00000001 ? t * b.bpm / 60 : b.bpm * expm1(t * k / 60) / k
    return beats[i] + q
  }
}
struct Knot3: Codable, Equatable {
  var beat: Double
  var value: Double
  var shape: String = "linear"
}
struct Tone3: Codable, Equatable, Identifiable {
  var id = UUID()
  var pitch: Int
  var start: Double
  var duration: Double
  var velocity: Int = 88
  var style: String = "normal"
  var bend: Double = 0
  var lag: Double = 0
  static let styles = [
    "normal", "legato", "staccato", "pizzicato", "tremolo", "roll", "slide", "vibrato", "bend",
  ]
  static let names = ["原音", "连奏", "断奏", "拨奏", "震奏", "轮指", "滑音", "揉弦", "推弦"]
}
struct Clip3: Codable, Equatable, Identifiable {
  var id = UUID()
  var name: String
  var audio: Data
  var start: Double
  var offset: Double = 0
  var duration: Double
  var fadeIn: Double = 0.005, fadeOut: Double = 0.02, gain: Double = 1
  var enabled = true
}
struct Zone3: Codable, Equatable {
  var root: Int
  var maxVelocity: Int
  var audio: Data
}
struct RigCue3: Codable, Equatable {
  var beat: Double
  var rig: GuitarRig
}
struct RoomCue3: Codable, Equatable {
  var beat: Double
  var hall: Hall
}
struct Part3: Codable, Equatable, Identifiable {
  var id = UUID()
  var name: String
  var instrument: Int
  var notes = [Tone3]()
  var clips = [Clip3]()
  var volume: Double = 0.83, pan: Double = 0, sendA: Double = 0.22, sendB: Double = 0
  var mute = false, solo = false
  var rig = GuitarRig()
  var rigCues = [RigCue3]()
  var piano = PianoVoice.concert
  var tone = standard
  var lowDB: Double = 0, midDB: Double = 0, highDB: Double = 0
  var sidechain: UUID?
  var ducking: Double = 0
  var curves = [String: [Knot3]]()
  var sample: Data?
  var root: Int = 60
  var zones = [Zone3]()
  var au: String?
  var auInstrument: String?
  static let channels = ["volume", "pan", "sendA", "sendB", "expression", "pitch", "sustain"]
  static let channelNames = ["音量", "声像", "发送 A", "发送 B", "表情", "音高", "延音踏板"]
  static func range(_ key: String) -> ClosedRange<Double> {
    switch key {
    case "volume": return 0...1.5
    case "pitch": return -24...24
    case "pan": return -1...1
    default: return 0...1
    }
  }
  func base(_ key: String) -> Double {
    switch key {
    case "volume": return volume
    case "pan": return pan
    case "sendA": return sendA
    case "sendB": return sendB
    case "expression": return 1
    default: return 0
    }
  }
  func value(_ key: String, at beat: Double) -> Double {
    guard let points = curves[key], let first = points.first, let last = points.last else {
      return base(key)
    }
    if beat <= first.beat { return first.value }
    if beat >= last.beat { return last.value }
    var l = 0
    var h = points.count - 1
    while h - l > 1 {
      let mid = (l + h) / 2
      if points[mid].beat > beat { h = mid } else { l = mid }
    }
    let a = points[l]
    let b = points[h]
    if a.shape == "hold" { return a.value }
    var f = (beat - a.beat) / (b.beat - a.beat)
    if a.shape == "smooth" { f = f * f * (3 - 2 * f) }
    return a.value + (b.value - a.value) * f
  }
  mutating func point(_ key: String, _ next: Knot3) {
    var list = curves[key] ?? []
    list.removeAll { abs($0.beat - next.beat) < 0.000001 }
    list.append(next)
    curves[key] = list.sorted { $0.beat < $1.beat }
  }
  func duplicate() -> Part3 {
    var copy = self
    copy.id = UUID()
    copy.name = String(name.prefix(74)) + " · 2"
    copy.solo = false
    for i in copy.notes.indices { copy.notes[i].id = UUID() }
    for i in copy.clips.indices { copy.clips[i].id = UUID() }
    return copy
  }
}
/// Last generated interval. IDs are in pattern order, independent of mixer order.
struct StrudelBinding3: Codable, Equatable {
  var bar: Int
  var cycles: Int
  var partIDs: [UUID]
  var startBeat: Double
}
struct Opus: Codable, Equatable {
  static let trackLimit = 96
  var version = 3
  // Last imported source. It is inert and remains independent of subsequent note edits.
  var strudelOriginal: Data?
  var strudelBinding: StrudelBinding3?
  var id = UUID()
  var title = "未命名作品"
  var bars = Array(repeating: Bar3(), count: 8)
  var parts = [Part3(name: "三角钢琴", instrument: 0)]
  var halls = [Hall.presets[1].2, Hall.presets[3].2]
  var rooms = [RoomCue3]()
  var impulses = [Data(), Data()]
  var master = Master3()
  var clock: BeatClock3 { BeatClock3(bars) }
  var length: Double { bars.reduce(0) { $0 + $1.beats } }
  var duration: Double { clock.duration }
  var noteCount: Int { parts.reduce(0) { $0 + $1.notes.count } }
  /// One linear ramp in quarter-note beats, including when the meter changes.
  mutating func tempoRamp(firstBar: Int, count: Int, bpm: Double, endBPM: Double) throws {
    guard bars.indices.contains(firstBar), count > 0, count <= bars.count - firstBar,
      (20...320).contains(bpm), (20...320).contains(endBPM)
    else { throw OpusError("拍号或速度超出支持范围") }
    let range = firstBar..<(firstBar + count)
    guard bars[range].allSatisfy(\.validMeter) else { throw OpusError("拍号或速度超出支持范围") }
    let total = bars[range].reduce(0) { $0 + $1.beats }
    var elapsed = 0.0
    var current = bpm
    for i in range {
      elapsed += bars[i].beats
      bars[i].bpm = current
      current = elapsed == total ? endBPM : bpm + (endBPM - bpm) * (elapsed / total)
      bars[i].endBPM = current
    }
  }
  static func from(_ song: Song) -> Opus {
    var score = Opus()
    score.title = song.title
    score.bars = song.chords.enumerated().map { i, chord in
      var bar = Bar3(bpm: Double(song.bpm), endBPM: Double(song.bpm))
      bar.label = song.markers.firstIndex(of: i).map { song.sections[$0] } ?? chord
      return bar
    }
    score.halls[0] = song.reverb
    score.halls[0].legacy = false
    if song.reverbAutomation, let first = song.halls.first {
      score.halls[0] = first.hall
      score.halls[0].legacy = false
      score.halls[0].enabled = song.reverb.enabled && first.hall.enabled
    }
    if song.reverbAutomation {
      score.rooms = song.halls.map { RoomCue3(beat: Double($0.bar * 4), hall: $0.hall) }
    }
    score.parts = []
    for t in song.tracks {
      let events = song.events.filter { $0.t == t }
      guard !events.isEmpty || t == 0 else { continue }
      var part = Part3(name: cn[t], instrument: t)
      part.volume = song.volume[t]
      part.mute = song.mute[t]
      part.solo = song.solo[t]
      part.pan = song.pan[t] ?? 0
      part.tone = song.tones[t] ?? standard
      part.sendA = part.tone[3]
      if t == 0 { part.piano = song.piano }
      if t == 1 {
        part.rig = song.rig
        if song.automation {
          part.rigCues = song.scenes.map { RigCue3(beat: Double($0.step) / 4, rig: $0.rig) }
        }
      }
      if song.reverbAutomation {
        for scene in song.halls {
          part.point(
            "sendA",
            Knot3(beat: Double(scene.bar * 4), value: scene.sends[t] ?? part.sendA, shape: "hold"))
        }
      }
      if t == 4, let data = song.voice {
        for e in events.prefix(64) {
          part.clips.append(
            Clip3(
              name: "人声", audio: data, start: Double(e.s) / 4, offset: e.sourceOffset ?? 0,
              duration: Double(e.d) * song.step))
        }
      } else {
        part.notes = events.map {
          Tone3(
            pitch: $0.n, start: Double($0.s) / 4, duration: Double($0.d) / 4, velocity: $0.v,
            lag: $0.lag)
        }
      }
      score.parts.append(part)
    }
    return score
  }
  func checked() throws -> Opus {
    func require(_ value: Bool, _ message: String) throws {
      if !value { throw OpusError(message) }
    }
    if let source = strudelOriginal {
      try require(source.count <= 262144 && String(data: source, encoding: .utf8) != nil,
        "Invalid Strudel source")
    }
    // Tracks or bars may subsequently be removed. Resolve those conflicts on update.
    if let link = strudelBinding {
      try require(strudelOriginal?.isEmpty == false && (0..<512).contains(link.bar)
        && (1...64).contains(link.cycles) && (1...96).contains(link.partIDs.count)
        && Set(link.partIDs).count == link.partIDs.count && (0...65536).contains(link.startBeat),
        "Invalid Strudel binding")
    }
    try require(version == 3 && !title.isEmpty && title.utf8.count <= 1024, "工程版本或曲名不正确")
    try require(bars.allSatisfy { $0.keySignature?.valid != false }, "Invalid key signature")
    try require(
      (1...512).contains(bars.count)
        && bars.allSatisfy {
          $0.validMeter && (20...320).contains($0.bpm)
            && (20...320).contains($0.endBPM) && $0.label.utf8.count <= 1024
        }, "请检查拍号与速度（20–320 BPM）")
    let limit = length
    try require(duration <= 900 && duration > 0, "工程需在 15 分钟内")
    try require(
      (1...Self.trackLimit).contains(parts.count) && Set(parts.map(\.id)).count == parts.count
        && noteCount <= 100000, "最多 96 条独立音轨和 100000 个音符，轨道 ID 不能重复")
    try require(
      halls.count == 2 && halls.allSatisfy { $0.valid } && impulses.count == 2 && master.valid,
      "混响或母带参数越界")
    try require(
      rooms.count <= 512 && rooms.map(\.beat) == Set(rooms.map(\.beat)).sorted()
        && rooms.allSatisfy { (0..<limit).contains($0.beat) && $0.hall.valid }, "混响场景无效")
    var bytes = impulses.reduce(0) { $0 + $1.count }
    var nodes = 0
    for p in parts {
      try require(
        p.rigCues.count <= 512 && p.rigCues.map(\.beat) == Set(p.rigCues.map(\.beat)).sorted()
          && p.rigCues.allSatisfy { (0..<limit).contains($0.beat) && $0.rig.valid }, "轨道效果场景无效")
      try require(
        cn.indices.contains(p.instrument) && p.name.utf8.count <= 1024 && p.rig.valid
          && p.tone.count == 4 && p.tone.allSatisfy { (0...1).contains($0) }, "请检查轨道音色和蓝图")
      try require(
        (0...1.5).contains(p.volume) && (-1...1).contains(p.pan)
          && [p.sendA, p.sendB, p.ducking].allSatisfy { (0...1).contains($0) }
          && [p.lowDB, p.midDB, p.highDB].allSatisfy { (-18...18).contains($0) }, "混音参数越界")
      if let id = p.sidechain {
        try require(id != p.id && parts.contains { $0.id == id }, "侧链来源无效")
      }
      try require(
        p.notes.count <= 100000 && Set(p.notes.map(\.id)).count == p.notes.count
          && (p.instrument != 4 || p.notes.isEmpty), "音符重复或放在音频轨")
      for n in p.notes {
        try require(
          (low[p.instrument]...high[p.instrument]).contains(n.pitch) && n.start >= 0
            && n.duration >= 1.0 / 3840 && n.start + n.duration <= limit + 1e-6
            && (1...127).contains(n.velocity) && Tone3.styles.contains(n.style)
            && (-24...24).contains(n.bend) && (0...0.3).contains(n.lag),
          "「\(p.name)」存在超出音域、时值或工程长度的音符")
      }
      try require(
        p.clips.count <= 512 && Set(p.clips.map(\.id)).count == p.clips.count
          && p.zones.count <= 128 && (0...127).contains(p.root), "音频片段或采样分层无效")
      bytes += p.sample?.count ?? 0
      for z in p.zones {
        bytes += z.audio.count
        try require(
          (0...127).contains(z.root) && (1...127).contains(z.maxVelocity) && !z.audio.isEmpty,
          "采样根音或力度层无效")
      }
      for c in p.clips {
        bytes += c.audio.count
        try require(
          !c.audio.isEmpty && c.start >= 0 && c.start < limit && c.duration > 0 && c.duration <= 900
            && (0...900).contains(c.offset) && (0...900).contains(c.fadeIn)
            && (0...900).contains(c.fadeOut) && (0...4).contains(c.gain), "请检查音频偏移与长度")
      }
      nodes += p.curves.values.reduce(0) { $0 + $1.count }
      try require(
        nodes <= 250000 && (p.au?.utf8.count ?? 0) < 65536
          && (p.auInstrument?.utf8.count ?? 0) < 65536, "工程自动化点或 AU 参数过多")
      for (key, points) in p.curves {
        try require(Part3.channels.contains(key) && points.count <= 8192, "不支持的自动化参数")
        var last = -1.0
        for k in points {
          try require(
            k.beat > last && (0...limit).contains(k.beat) && Part3.range(key).contains(k.value)
              && ["linear", "smooth", "hold"].contains(k.shape), "请按时间排列曲线点，检查数值范围")
          last = k.beat
        }
      }
    }
    try require(bytes <= 180 * 1024 * 1024, "内嵌音频合计上限 180 MiB")
    return self
  }
  static let maxProjectBytes = 270 * 1024 * 1024
  static func read(_ bytes: Data) throws -> Opus {
    guard bytes.count <= maxProjectBytes else { throw OpusError("工程文件过大") }
    return try JSONDecoder().decode(Opus.self, from: bytes).checked()
  }
}

enum PhraseEdit3 {
  case quantize(grid: Int)
  case repeatBars(destination: Int, copies: Int)
}

enum PhraseError3: Error {
  case range, tracks, target, length, outside, limit
  case collision(track: Int, pitch: Int, beat: Double)
}

extension Opus {
  /// Merge only whole notes. Sustains across the selection edges remain untouched.
  /// Build all tracks first so even a late collision leaves the score unchanged.
  @discardableResult
  mutating func editBars(
    tracks: [Int], firstBar: Int, count: Int, edit: PhraseEdit3
  ) throws -> Int {
    guard bars.indices.contains(firstBar), count > 0, count <= bars.count - firstBar
    else { throw PhraseError3.range }
    guard !tracks.isEmpty, Set(tracks).count == tracks.count,
      tracks.allSatisfy({ parts.indices.contains($0) && parts[$0].instrument != 4 })
    else { throw PhraseError3.tracks }
    let map = clock
    let start = map.start(of: firstBar)
    let end = map.start(of: firstBar + count)
    var offsets = [Double]()
    switch edit {
    case .quantize(let grid):
      guard [1, 2, 3, 4, 6, 8, 12, 16].contains(grid) else { throw PhraseError3.range }
    case .repeatBars(let destination, let copies):
      guard bars.indices.contains(destination), copies > 0,
        copies <= (bars.count - destination) / count,
        destination >= firstBar + count || destination + copies * count <= firstBar
      else { throw PhraseError3.target }
      for copy in 0..<copies {
        let base = destination + copy * count
        let target = map.start(of: base)
        guard map.start(of: base + count) - target == end - start
        else { throw PhraseError3.length }
        offsets.append(target - start)
      }
    }
    let available = 100000 - noteCount
    var pending = parts
    var changed = 0
    for track in tracks {
      let original = parts[track].notes
      var notes = original
      var edited = Set<UUID>()
      for (i, note) in original.enumerated() {
        guard note.start >= start, note.start < end, note.start + note.duration <= end + 1e-9
        else { continue }
        switch edit {
        case .quantize(let grid):
          let base = map.start(of: map.bar(note.start))
          let q = base + ((note.start - base) * Double(grid)).rounded() / Double(grid)
          guard q < end, q + note.duration <= end + 1e-9 else { throw PhraseError3.outside }
          if abs(q - note.start) > 1e-9 {
            notes[i].start = q
            edited.insert(note.id)
          }
        case .repeatBars:
          guard offsets.count <= available - changed - edited.count else { throw PhraseError3.limit }
          for delta in offsets {
            var copy = note
            copy.id = UUID()
            copy.start += delta
            notes.append(copy)
            edited.insert(copy.id)
          }
        }
      }
      guard !edited.isEmpty else { continue }
      // Sweep by onset. Ignore pre-existing overlaps between untouched notes.
      var active = [Int: Double]()
      var moved = [Int: Double]()
      for note in notes.sorted(by: { $0.start < $1.start }) {
        let touched = edited.contains(note.id)
        let key = note.pitch
        let prior = touched ? active[key] : moved[key]
        if let prior, prior > note.start + 1e-9 {
          throw PhraseError3.collision(track: track, pitch: key, beat: note.start)
        }
        let stop = note.start + note.duration
        active[key] = max(active[key] ?? 0, stop)
        if touched { moved[key] = stop }
      }
      pending[track].notes = notes
      changed += edited.count
    }
    if changed > 0 { parts = pending }
    return changed
  }
}

struct OpusError: LocalizedError {
  let message: String
  init(_ message: String) { self.message = message }
  var errorDescription: String? { message }
}
