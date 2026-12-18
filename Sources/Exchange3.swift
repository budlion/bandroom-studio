import Foundation

#if canImport(FoundationXML)
  import FoundationXML
#endif

struct ExchangeError3: LocalizedError {
  let message: String
  init(_ message: String = "谱面数据不完整或超出工程范围") { self.message = message }
  var errorDescription: String? { message }
}

/// All importers use quarter notes as the unit. Integer ticks are used for bar splits,
/// triplets and note ordering so the same event cannot spill into two bars by rounding.
enum Exchange3 {
  static let ppq = 960
  static let controllers: [Int: String] = [
    7: "volume", 10: "pan", 11: "expression", 64: "sustain", 91: "sendA", 93: "sendB", 128: "pitch",
  ]
  private static func encodeControl(_ cc: Int, _ value: Double, _ channel: UInt8) -> [UInt8] {
    if cc == 128 {
      let raw = clip(Int((8192 + value * 4096).rounded()), 0, 16383)
      return [224 + channel, UInt8(raw & 127), UInt8(raw >> 7)]
    }
    var v = value * 127
    if cc == 10 { v = 64 + value * (value < 0 ? 64 : 63) }
    if cc == 64 { v = value >= 0.5 ? 127 : 0 }
    return [176 + channel, UInt8(cc), UInt8(clip(v.rounded(), 0, 127))]
  }
  private static func decodeControl(_ cc: Int, _ value: Int) -> Double {
    switch cc {
    case 128: return Double(value - 8192) / 4096
    case 10: return Double(value - 64) / (value < 64 ? 64 : 63)
    case 64: return value >= 64 ? 1 : 0
    default: return Double(value) / 127
    }
  }
  static let programs =
    [0, 24, 33, 0, 52, 19, 46, 107, 110, 40, 41, 42, 43, 73, 68, 71, 70, 60, 56, 57, 58, 47]
    + extras.map(\.program)
  static func instrument(_ program: Int, _ hint: String, drum: Bool) -> Int {
    if drum { return 3 }
    if let i = cn.firstIndex(of: hint) ?? en.firstIndex(of: hint), i != 4 { return i }
    if let i = programs.indices.first(where: { programs[$0] == program && $0 != 4 && $0 != 3 }) {
      return i
    }
    switch program {
    case 24...31: return 1
    case 32...39: return 2
    case 48...51: return 32
    case 52...54: return programs.firstIndex(of: 52) ?? 0
    default: return 0
    }
  }
  static func drumIndex(_ n: Int) -> Int {
    if let index = drums.firstIndex(of: n) { return index }
    switch n {
    case 35: return 0
    case 39, 40: return 1
    case 43, 45: return 7
    case 48: return 3
    case 52, 55, 57: return 4
    case 53, 59: return 8
    default: return 2
    }
  }
  static func escaped(_ raw: String) -> String {
    let cleaned = String(
      raw.unicodeScalars.filter {
        ($0.value >= 32 && $0.value != 65534 && $0.value != 65535) || $0 == "\n" || $0 == "\t"
      })
    return cleaned.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(
      of: "<", with: "&lt;"
    ).replacingOccurrences(of: ">", with: "&gt;").replacingOccurrences(of: "\"", with: "&quot;")
      .replacingOccurrences(of: "'", with: "&apos;")
  }

  static func tick(_ q: Double) -> Int { Int((q * Double(ppq)).rounded()) }
  static func starts(_ score: Opus) throws -> [Int] {
    _ = try score.checked()
    guard !score.parts.isEmpty, !score.bars.isEmpty, score.parts.count <= 96,
      score.bars.count <= 512, score.title.utf8.count <= 1024
    else { throw ExchangeError3() }
    var result = [0]
    for bar in score.bars {
      guard (1...32).contains(bar.n), [1, 2, 4, 8, 16].contains(bar.d),
        (20...320).contains(bar.bpm), (20...320).contains(bar.endBPM)
      else { throw ExchangeError3() }
      result.append(result.last! + tick(bar.beats))
    }
    guard result.last! < 0x0fff_ffff else { throw ExchangeError3() }
    let length = Double(result.last!) / Double(ppq)
    var count = 0
    for part in score.parts {
      count += part.notes.count
      guard count <= 100000, cn.indices.contains(part.instrument), part.name.utf8.count <= 1024
      else { throw ExchangeError3() }
      for tone in part.notes {
        guard
          part.instrument == 3
            ? drums.indices.contains(tone.pitch) : (0...127).contains(tone.pitch),
          (1...127).contains(tone.velocity),
          tone.start >= 0, tone.start < length, tone.duration > 0,
          tone.start + tone.duration <= length + 0.00001, tone.bend.isFinite, abs(tone.bend) <= 96
        else { throw ExchangeError3() }
      }
    }
    return result
  }
  static func times(_ tone: Tone3, _ end: Int) -> (Int, Int) {
    let start = min(end - 1, tick(tone.start))
    return (start, max(start + 1, min(end, tick(tone.start + tone.duration))))
  }
  static func tempoMap(_ bar: Bar3) -> [(Int, Double)] {
    let width = tick(bar.beats)
    let steps = bar.bpm == bar.endBPM ? 0 : min(64, max(2, Int(bar.beats * 8)))
    if steps == 0 { return [(0, bar.bpm)] }
    return (0...steps).map { i in
      let time = min(width - 1, width * i / steps)
      let bpm = bar.bpm + (bar.endBPM - bar.bpm) * Double(i) / Double(steps)
      return (time, bpm)
    }
  }

  private static func vl(_ value: Int) -> [UInt8] {
    var x = value
    var result = [UInt8(value & 127)]
    x >>= 7
    while x > 0 {
      result.insert(UInt8(128 | (x & 127)), at: 0)
      x >>= 7
    }
    return result
  }

  static func midi(_ score: Opus) throws -> Data {
    let starts = try starts(score)
    let end = starts.last!
    var data = Data("MThd".utf8)
    data.append(contentsOf: [0, 0, 0, 6, 0, 1, 0, UInt8(score.parts.count + 1), 3, 192])
    typealias Event = (tick: Int, order: Int, bytes: [UInt8])
    func label(_ name: String, _ type: UInt8 = 3) -> [UInt8] {
      [255, type] + vl(name.utf8.count) + Array(name.utf8)
    }
    func write(_ events: [Event]) {
      var track = Data()
      var time = 0
      let sorted = events.sorted { a, b in a.tick == b.tick ? a.order < b.order : a.tick < b.tick }
      for e in sorted {
        track.append(contentsOf: vl(e.tick - time))
        track.append(contentsOf: e.bytes)
        time = e.tick
      }
      track.append(contentsOf: vl(end - time) + [255, 47, 0])
      data.append(contentsOf: "MTrk".utf8)
      for shift in [24, 16, 8, 0] { data.append(UInt8(truncatingIfNeeded: track.count >> shift)) }
      data.append(track)
    }
    var meta: [Event] = [(0, 0, label(score.title))]
    for (i, b) in score.bars.enumerated() {
      if i == 0 || b.n != score.bars[i - 1].n || b.d != score.bars[i - 1].d {
        let click: UInt8 = b.d == 8 && b.n > 3 && b.n % 3 == 0 ? 36 : 24
        meta.append(
          (starts[i], 1, [255, 88, 4, UInt8(b.n), UInt8(b.d.trailingZeroBitCount), click, 8]))
      }
      if !b.label.isEmpty { meta.append((starts[i], 3, label(b.label, 6))) }
      if let key = b.keySignature {
        let sf = UInt8(bitPattern: Int8(key.fifths))
        meta.append((starts[i], 1, [255, 89, 2, sf, key.mode == "minor" ? 1 : 0]))
      }
      for (offset, rate) in tempoMap(b) {
        let us = Int((60_000_000 / rate).rounded())
        meta.append(
          (
            starts[i] + offset, 2,
            [255, 81, 3, UInt8(us >> 16), UInt8((us >> 8) & 255), UInt8(us & 255)]
          ))
      }
    }
    write(meta)
    var melodic = 0
    var percussion = 0
    for part in score.parts {
      let drum = part.instrument == 3
      let slot = melodic % 15
      let port = drum ? percussion : melodic / 15
      let ch = UInt8(drum ? 9 : (slot >= 9 ? slot + 1 : slot))
      var events: [Event] = [
        (0, 0, [255, 33, 1, UInt8(port)]), (0, 1, label(part.name)),
        (0, 2, label(cn[part.instrument], 4)),
      ]
      if drum {
        percussion += 1
      } else {
        events.append((0, 3, [192 + ch, UInt8(programs[part.instrument])]))
        melodic += 1
      }
      for cc in controllers.keys.sorted() {
        let key = controllers[cc]!
        for point in part.curves[key] ?? [] {
          events.append((tick(point.beat), 5, encodeControl(cc, point.value, ch)))
        }
      }
      for t in part.notes {
        let (a, b) = times(t, end)
        let n = UInt8(drum ? drums[t.pitch] : t.pitch)
        events.append((a, 6, [144 + ch, n, UInt8(t.velocity)]))
        events.append((b, 4, [128 + ch, n, 0]))
      }
      write(events)
    }
    return data
  }
}

private struct MIDIReader3 {
  let bytes: [UInt8]
  var pos = 0, limit: Int
  init(_ data: Data) {
    bytes = Array(data)
    limit = data.count
  }
  mutating func take(_ length: Int) throws -> ArraySlice<UInt8> {
    guard length >= 0, length <= limit - pos else { throw ExchangeError3("MIDI 数据截断") }
    defer { pos += length }
    return bytes[pos..<(pos + length)]
  }
  mutating func int(_ length: Int = 1) throws -> Int {
    try take(length).reduce(0) { $0 * 256 + Int($1) }
  }
  mutating func vl() throws -> Int {
    var n = 0
    for _ in 0..<4 {
      let b = try int()
      n = n * 128 + (b & 127)
      if b < 128 { return n }
    }
    throw ExchangeError3("MIDI 变长整数无效")
  }
  mutating func channelByte() throws -> Int {
    let n = try int()
    guard n < 128 else { throw ExchangeError3() }
    return n
  }
  mutating func chunk(_ name: String) throws -> Int {
    guard try take(4).elementsEqual(name.utf8) else { throw ExchangeError3("无法识别 MIDI 区块") }
    let size = try int(4)
    guard size <= limit - pos else { throw ExchangeError3() }
    return pos + size
  }
}
extension Exchange3 {
  static func readMIDI(_ data: Data) throws -> Opus {
    guard data.count <= 24 * 1024 * 1024 else { throw ExchangeError3("MIDI 文件过大") }
    var r = MIDIReader3(data)
    let header = try r.chunk("MThd")
    guard header >= 14 else { throw ExchangeError3() }
    let format = try r.int(2)
    let count = try r.int(2)
    let division = try r.int(2)
    guard format == 1 || (format == 0 && count == 1), (1...256).contains(count),
      (1...32767).contains(division)
    else { throw ExchangeError3("支持按拍计时的 MIDI 0 / 1 格式") }
    r.pos = header
    var score = Opus()
    score.parts = []
    score.bars = []
    score.title = "MIDI"
    var marks = [Int: String]()
    var tempo = [Int: Double]()
    var meters = [Int: (Int, Int)]()
    var keys = [Int: KeySignature3]()
    var end = 0
    var noteCount = 0
    var eventCount = 0
    let q = Double(division)
    for track in 0..<count {
      let boundary = try r.chunk("MTrk")
      r.limit = boundary
      var time = 0
      var running = 0
      var name = ""
      var hint = ""
      var channels = [Int: Part3]()
      var program = Array(repeating: 0, count: 16)
      var controls = [Int: [String: [Knot3]]]()
      var active = [Int: [Int]]()
      var heads = [Int: Int]()
      func finish(_ channel: Int, _ key: Int, _ idx: Int, _ stop: Int) {
        if let start = channels[channel]?.notes[idx].start {
          channels[channel]?.notes[idx].duration = max(1 / q, Double(stop) / q - start)
        }
      }
      while r.pos < boundary {
        eventCount += 1
        time += try r.vl()
        guard eventCount <= 800000, time <= division * 131072 else {
          throw ExchangeError3("MIDI 长度或事件数超限")
        }
        var tag = try r.int()
        if tag < 128 {
          guard running >= 128 else { throw ExchangeError3("MIDI 缺少状态字") }
          r.pos -= 1
          tag = running
        }
        if tag >= 240 {
          running = 0
          if tag == 240 || tag == 247 {
            let len = try r.vl()
            _ = try r.take(len)
            continue
          }
          guard tag == 255 else { throw ExchangeError3() }
          let kind = try r.int()
          let len = try r.vl()
          let payload = try r.take(len)
          if kind == 47 {
            guard len == 0 else { throw ExchangeError3() }
            r.pos = boundary
            break
          }
          if kind == 3 || kind == 4 {
            let s = String(decoding: payload.prefix(240), as: UTF8.self)
            if kind == 3 { name = s } else { hint = s }
          }
          if kind == 6 { marks[time] = String(decoding: payload.prefix(240), as: UTF8.self) }
          if kind == 81 {
            guard len == 3 else { throw ExchangeError3() }
            let us = payload.reduce(0) { $0 * 256 + Int($1) }
            guard us > 0 else { throw ExchangeError3() }
            tempo[time] = 60_000_000 / Double(us)
          }
          if kind == 88 {
            let fields = Array(payload.prefix(4))
            guard len == 4, fields[0] > 0, fields[0] <= 64, fields[1] <= 6 else {
              throw ExchangeError3()
            }
            meters[time] = (Int(fields[0]), 1 << Int(fields[1]))
          }
          if kind == 89 {
            guard len == 2, let sf = payload.first, let mode = payload.last, mode <= 1 else {
              throw ExchangeError3()
            }
            let key = KeySignature3(
              fifths: Int(Int8(bitPattern: sf)), mode: mode == 1 ? "minor" : "major")
            guard key.valid else { throw ExchangeError3() }
            keys[time * 16] = key
          }
          continue
        }
        running = tag
        let op = tag >> 4
        let ch = tag & 15
        let key = try r.channelByte()
        if op == 12 {
          program[ch] = key
          continue
        }
        if op == 13 { continue }
        let velocity = try r.channelByte()
        if op == 11 || op == 14 {
          let cc = op == 14 ? 128 : key
          if let param = controllers[cc] {
            let raw = op == 14 ? key + velocity * 128 : velocity
            let knot = Knot3(beat: Double(time) / q, value: decodeControl(cc, raw), shape: "hold")
            if controls[ch]?[param]?.last?.beat == knot.beat { controls[ch]?[param]?.removeLast() }
            guard (controls[ch]?[param]?.count ?? 0) < 8192 else {
              throw ExchangeError3("单条 MIDI 控制曲线超过 8192 个事件")
            }
            controls[ch, default: [:]][param, default: []].append(knot)
          }
        }
        guard op == 8 || op == 9 else { continue }
        let code = ch * 128 + key
        if op == 9 && velocity > 0 {
          noteCount += 1
          guard noteCount <= 100000 else { throw ExchangeError3("MIDI 音符过多") }
          if channels[ch] == nil {
            let t = instrument(program[ch], hint.isEmpty ? name : hint, drum: ch == 9)
            channels[ch] = Part3(name: "", instrument: t)
          }
          let index = channels[ch]!.notes.count
          channels[ch]!.notes.append(
            Tone3(
              pitch: ch == 9 ? drumIndex(key) : key, start: Double(time) / q, duration: 1 / q,
              velocity: velocity))
          active[code, default: []].append(index)
          end = max(end, time + 1)
        } else if let indices = active[code], (heads[code] ?? 0) < indices.count {
          let head = heads[code] ?? 0
          finish(ch, key, indices[head], time)
          heads[code] = head + 1
        }
      }
      for (code, indices) in active {
        for idx in indices.dropFirst(heads[code] ?? 0) { finish(code / 128, code % 128, idx, time) }
      }
      end = max(time, end)
      if track == 0 && !name.isEmpty { score.title = name }
      for ch in channels.keys.sorted() {
        var p = channels[ch]!
        p.name = name.isEmpty ? cn[p.instrument] : name + (channels.count > 1 ? " · \(ch+1)" : "")
        for (param, var points) in controls[ch] ?? [:] {
          if let first = points.first, first.beat > 0 {
            points.insert(Knot3(beat: 0, value: p.base(param), shape: "hold"), at: 0)
          }
          p.curves[param] = points
        }
        score.parts.append(p)
      }
      r.limit = data.count
    }
    guard !score.parts.isEmpty else { throw ExchangeError3("MIDI 没有音符") }
    let map = tempo.sorted { $0.key < $1.key }
    let sig = meters.sorted { $0.key < $1.key }
    var pos = 0
    var ti = 0
    var si = 0
    var rate = 120.0
    var n = 4
    var d = 4
    func bpm(_ value: Double) -> Double { (value * 1000).rounded() / 1000 }
    // Positions use 1/16 of an input tick to avoid accumulated drift in odd meters.
    while pos < end * 16 {
      guard score.bars.count < 512 else { throw ExchangeError3("MIDI 小节过多") }
      while si < sig.count, sig[si].key * 16 <= pos {
        (n, d) = sig[si].value
        si += 1
      }
      while ti < map.count, map[ti].key * 16 <= pos {
        rate = map[ti].value
        ti += 1
      }
      let next = pos + division * n * 64 / d
      let startBPM = bpm(rate)
      while ti < map.count, map[ti].key * 16 < next {
        rate = map[ti].value
        ti += 1
      }
      score.bars.append(
        Bar3(n: n, d: d, bpm: startBPM, endBPM: bpm(rate), label: marks[pos / 16] ?? "",
          keySignature: keys[pos]))
      pos = next
    }
    return try imported(score)
  }
}

extension Exchange3 {
  static func imported(_ draft: Opus) throws -> Opus {
    var score = draft
    guard (1...512).contains(score.bars.count), (1...96).contains(score.parts.count) else {
      throw ExchangeError3("支持 1–512 小节和 1–96 个声部")
    }
    for i in score.bars.indices {
      var b = score.bars[i]
      guard (1...32).contains(b.n), [1, 2, 4, 8, 16].contains(b.d), b.bpm.isFinite,
        b.endBPM.isFinite
      else { throw ExchangeError3("拍号或速度超出支持范围") }
      b.bpm = clip(b.bpm, 20, 320)
      b.endBPM = clip(b.endBPM, 20, 320)
      score.bars[i] = b
    }
    let limit = score.length
    for i in score.parts.indices {
      let t = score.parts[i].instrument
      guard cn.indices.contains(t), t != 4 else { throw ExchangeError3() }
      for j in score.parts[i].notes.indices {
        let length = 1.0 / 3840
        if score.parts[i].notes[j].duration < length {
          score.parts[i].notes[j].duration = length
          score.parts[i].notes[j].start = min(score.parts[i].notes[j].start, limit - length)
        }
        if t == 3 { continue }
        var n = score.parts[i].notes[j].pitch
        guard (0...127).contains(n) else { throw ExchangeError3() }
        while n < low[t] { n += 12 }
        while n > high[t] { n -= 12 }
        score.parts[i].notes[j].pitch = n
      }
    }
    _ = try starts(score)
    return score
  }

  struct Fragment {
    let start: Int, end: Int, note: Tone3, inTie: Bool, outTie: Bool
  }
  struct Group {
    let start: Int, end: Int
    var notes: [Fragment]
  }
  static func partition(_ part: Part3, _ starts: [Int], _ budget: inout Int) throws -> [[Fragment]]
  {
    var result = Array(repeating: [Fragment](), count: starts.count - 1)
    var index = 0
    for tone in part.notes.sorted(by: { $0.start < $1.start }) {
      let (s, e) = times(tone, starts.last!)
      while index + 1 < starts.count - 1 && starts[index + 1] <= s { index += 1 }
      var bar = index
      while bar < result.count && starts[bar] < e {
        budget -= 1
        guard budget >= 0 else { throw ExchangeError3("跨小节连音过多，请缩小导出范围") }
        let l = starts[bar]
        let r = starts[bar + 1]
        result[bar].append(
          Fragment(
            start: max(l, s) - l, end: min(r, e) - l, note: tone, inTie: s < l, outTie: e > r))
        bar += 1
      }
    }
    return result
  }

  /// Put identical onsets and lengths into chords. Overlaps require independent voices.
  static func voices(_ fragments: [Fragment]) throws -> [[Group]] {
    let sorted = fragments.sorted { a, b in
      if a.start != b.start { return a.start < b.start }
      if a.end != b.end { return a.end > b.end }
      return a.note.pitch < b.note.pitch
    }
    var groups = [Group]()
    for f in sorted {
      if let g = groups.last, g.start == f.start, g.end == f.end {
        guard g.notes.count < 128 else { throw ExchangeError3("同一和弦音符过多") }
        groups[groups.count - 1].notes.append(f)
      } else {
        groups.append(Group(start: f.start, end: f.end, notes: [f]))
      }
    }
    var rows = [[Group]]()
    for group in groups {
      if let row = rows.firstIndex(where: { ($0.last?.end ?? 0) <= group.start }) {
        rows[row].append(group)
      } else {
        guard rows.count < 64 else { throw ExchangeError3("同一小节重叠声部过多") }
        rows.append([group])
      }
    }
    return rows.isEmpty ? [[]] : rows
  }
  struct Value {
    let ticks: Int, type: String, dot: Bool, triplet: Bool, flags: Int
  }
  static let values: [Value] = {
    var result = [Value]()
    for (i, type) in ["whole", "half", "quarter", "eighth", "16th", "32nd", "64th"].enumerated() {
      let t = 3840 >> i
      result.append(Value(ticks: t, type: type, dot: false, triplet: false, flags: max(0, i - 2)))
      result.append(
        Value(ticks: t * 3 / 2, type: type, dot: true, triplet: false, flags: max(0, i - 2)))
      result.append(
        Value(ticks: t * 2 / 3, type: type, dot: false, triplet: true, flags: max(0, i - 2)))
    }
    return result.sorted { $0.ticks > $1.ticks }
  }()
  static func value(_ ticks: Int) -> Value {
    values.min { abs($0.ticks - ticks) < abs($1.ticks - ticks) }!
  }
  static let steps = ["C", "C", "D", "D", "E", "F", "F", "G", "G", "A", "A", "B"]
  static let drumDisplay = [53, 60, 67, 62, 69, 67, 64, 57, 65, 60, 52]
  static func bass(_ part: Part3) -> Bool {
    if part.instrument == 3 { return false }
    if [2, 11, 12, 16, 19, 20, 21, 43, 44, 45, 46].contains(part.instrument) { return true }
    let sample = part.notes.prefix(64)
    return !sample.isEmpty && sample.reduce(0) { $0 + $1.pitch } < sample.count * 56
  }
  static func xml(_ score: Opus) throws -> Data {
    let starts = try starts(score)
    var out =
      "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n<score-partwise version=\"4.0\"><work><work-title>\(escaped(score.title))</work-title></work><part-list>"
    var channel = 0
    for (index, p) in score.parts.enumerated() {
      let id = "P\(index+1)"
      let t = p.instrument
      let kit = t == 3
      let keys = kit ? drums : [0]
      let ch = kit ? 10 : channel % 15 + (channel % 15 >= 9 ? 2 : 1)
      if !kit { channel += 1 }
      out += "<score-part id=\"\(id)\"><part-name>\(escaped(p.name))</part-name>"
      for key in keys {
        out +=
          "<score-instrument id=\"\(id)-I\(key)\"><instrument-name>\(escaped(cn[t]))</instrument-name></score-instrument>"
      }
      for key in keys {
        let drum = kit ? "<midi-unpitched>\(key+1)</midi-unpitched>" : ""
        out +=
          "<midi-instrument id=\"\(id)-I\(key)\"><midi-channel>\(ch)</midi-channel><midi-program>\(programs[t]+1)</midi-program>\(drum)</midi-instrument>"
      }
      out += "</score-part>"
    }
    out += "</part-list>\n"
    var budget = 120000
    for (index, p) in score.parts.enumerated() {
      let id = "P\(index+1)"
      let kit = p.instrument == 3
      let clef =
        kit
        ? "<sign>percussion</sign>"
        : (bass(p) ? "<sign>F</sign><line>4</line>" : "<sign>G</sign><line>2</line>")
      out += "<part id=\"\(id)\">\n"
      let bars = try partition(p, starts, &budget)
      for (j, bar) in score.bars.enumerated() {
        let width = starts[j + 1] - starts[j]
        out += "<measure number=\"\(j+1)\">"
        let meter = j == 0 || bar.n != score.bars[j - 1].n || bar.d != score.bars[j - 1].d
        if meter || bar.keySignature != nil {
          out += "<attributes><divisions>960</divisions>"
          if let key = bar.keySignature {
            out += "<key><fifths>\(key.fifths)</fifths><mode>\(key.mode)</mode></key>"
          }
          if meter {
            out += "<time><beats>\(bar.n)</beats><beat-type>\(bar.d)</beat-type></time>"
          }
          if j == 0 { out += "<clef>\(clef)</clef>" }
          out += "</attributes>"
        }
        if index == 0 {
          if !bar.label.isEmpty {
            out +=
              "<direction><direction-type><rehearsal>\(escaped(bar.label))</rehearsal></direction-type></direction>"
          }
          for (offset, bpm) in tempoMap(bar) {
            if offset == 0 {
              out +=
                "<direction placement=\"above\"><direction-type><metronome><beat-unit>quarter</beat-unit><per-minute>\(bpm)</per-minute></metronome></direction-type><sound tempo=\"\(bpm)\"/></direction>"
            } else {
              out += "<sound tempo=\"\(bpm)\"><offset>\(offset)</offset></sound>"
            }
          }
        }
        let rows = try voices(bars[j])
        for (voice, row) in rows.enumerated() {
          if voice > 0 { out += "<backup><duration>\(width)</duration></backup>" }
          var cursor = 0
          for g in row {
            if g.start > cursor { out += rest(g.start - cursor, voice + 1) }
            for (noteIndex, f) in g.notes.enumerated() {
              out += xmlTone(f, voice + 1, noteIndex > 0, kit ? id : nil)
              guard out.utf8.count <= 32_000_000 else { throw ExchangeError3("乐谱过大，请分轨导出") }
            }
            cursor = g.end
          }
          if cursor < width { out += rest(width - cursor, voice + 1, row.isEmpty) }
        }
        out += "</measure>\n"
      }
      out += "</part>\n"
    }
    out += "</score-partwise>"
    guard out.utf8.count <= 32_000_000 else { throw ExchangeError3("乐谱过大，请分轨导出") }
    return Data(out.utf8)
  }

  private static func kind(_ ticks: Int) -> String {
    guard let v = values.first(where: { $0.ticks == ticks }) else { return "" }
    let extra =
      v.triplet
      ? "<time-modification><actual-notes>3</actual-notes><normal-notes>2</normal-notes></time-modification>"
      : ""
    return "<type>\(v.type)</type>" + (v.dot ? "<dot/>" : "") + extra
  }
  private static func rest(_ ticks: Int, _ voice: Int, _ whole: Bool = false) -> String {
    let type = whole ? "" : kind(ticks)
    let r = whole ? "<rest measure=\"yes\"/>" : "<rest/>"
    return "<note>\(r)<duration>\(ticks)</duration><voice>\(voice)</voice>\(type)</note>"
  }
  private static func xmlTone(_ f: Fragment, _ voice: Int, _ chord: Bool, _ drum: String?) -> String
  {
    let key = f.note.pitch
    let n = drum != nil ? drumDisplay[key] : key
    let step = steps[n % 12]
    let oct = n / 12 - 1
    let alter = black(n) ? "<alter>1</alter>" : ""
    let pizz = f.note.style == "pizzicato" ? " pizzicato=\"yes\"" : ""
    var x =
      "<note\(pizz) dynamics=\"\(Double(f.note.velocity)*100/90)\">" + (chord ? "<chord/>" : "")
    if drum != nil {
      x +=
        "<unpitched><display-step>\(step)</display-step><display-octave>\(oct)</display-octave></unpitched>"
    } else {
      x += "<pitch><step>\(step)</step>\(alter)<octave>\(oct)</octave></pitch>"
    }
    let d = f.end - f.start
    x += "<duration>\(d)</duration>"
    var notation = ""
    for tag in (f.inTie ? ["stop"] : []) + (f.outTie ? ["start"] : []) {
      x += "<tie type=\"\(tag)\"/>"
      notation += "<tied type=\"\(tag)\"/>"
    }
    if let id = drum { x += "<instrument id=\"\(id)-I\(drums[key])\"/>" }
    x += "<voice>\(voice)</voice>" + kind(d)
    if f.note.style == "tremolo" {
      notation += "<ornaments><tremolo type=\"single\">3</tremolo></ornaments>"
    }
    if f.note.bend != 0 {
      notation += "<technical><bend><bend-alter>\(f.note.bend)</bend-alter></bend></technical>"
    }
    if ["accent", "staccato", "tenuto"].contains(f.note.style) {
      let style = f.note.style
      notation += "<articulations><\(style)/></articulations>"
    }
    if !notation.isEmpty { x += "<notations>\(notation)</notations>" }
    return x + "</note>"
  }
}

/// Only the current score-part or measure is retained. Ignore page layout and engraving
/// extensions, and never load an external DTD, link, sample, or instrument definition.
private final class XMLNode3 {
  let name: String, attrs: [String: String]
  var text = "", children = [XMLNode3]()
  init(_ name: String, _ attrs: [String: String]) {
    self.name = name
    self.attrs = attrs
  }
  subscript(_ tag: String) -> XMLNode3? { children.first { $0.name == tag } }
  var value: String { text.trimmingCharacters(in: .whitespacesAndNewlines) }
  var number: Double? { Double(value) }
  var integer: Int? { Int(value) }
}

private final class ScoreReader3: NSObject, XMLParserDelegate {
  struct Track {
    var name = "", gm = 0, hint = "", kit = false, keys = [String: Int]()
  }
  var stack = [XMLNode3](), count = 0, noteCount = 0, failure: Error?, score = Opus()
  var definitions = [String: Track](), track = Track(), part: Part3?, partID = ""
  var measure = 0, start = 0.0, division = 1.0, n = 4, d = 4, transpose = 0, currentTempo = 120.0
  // A chord can split into multiple voices on the next bar. Prefer exact
  // voice matches, then accept an unambiguous continuation on the same staff.
  struct TieKey: Hashable {
    let staff: String
    let pitch: Int
    let time: Int
    init(_ staff: String, _ pitch: Int, _ time: Double) {
      self.staff = staff
      self.pitch = pitch
      self.time = Int((time * 1_000_000).rounded())
    }
  }
  var ties = [TieKey: [String: Int]]()
  override init() {
    super.init()
    score.title = "MusicXML"
    score.parts = []
    score.bars = []
  }
  func fail(_ parser: XMLParser, _ error: Error = ExchangeError3("MusicXML 格式错误或超过容量限制")) {
    if failure == nil { failure = error }
    parser.abortParsing()
  }
  func parser(
    _ parser: XMLParser, didStartElement name: String, namespaceURI: String?,
    qualifiedName: String?, attributes attrs: [String: String] = [:]
  ) {
    count += 1
    guard stack.count < 64, count <= 2_500_000, attrs.count <= 64,
      attrs.allSatisfy({ $0.value.utf8.count <= 8192 }), name.utf8.count <= 128
    else { return fail(parser) }
    if stack.isEmpty && name != "score-partwise" {
      return fail(parser, ExchangeError3("请选择未压缩的分谱式 MusicXML（score-partwise）"))
    }
    if name == "part", stack.count == 1 {
      partID = attrs["id"] ?? ""
      guard let t = definitions[partID], part == nil, score.parts.count < 96 else {
        return fail(parser)
      }
      track = t
      let inst = Exchange3.instrument(t.gm, t.hint.isEmpty ? t.name : t.hint, drum: t.kit)
      part = Part3(name: t.name.isEmpty ? cn[inst] : t.name, instrument: inst)
      measure = 0
      start = 0
      division = 1
      n = 4
      d = 4
      transpose = 0
      currentTempo = 120
      ties = [:]
    }
    stack.append(XMLNode3(name, attrs))
  }
  func parser(_ parser: XMLParser, foundCharacters string: String) {
    guard let node = stack.last else { return }
    guard node.text.utf8.count + string.utf8.count <= 65536 else { return fail(parser) }
    node.text += string
  }
  func parser(_ parser: XMLParser, foundCDATA data: Data) {
    self.parser(parser, foundCharacters: String(decoding: data, as: UTF8.self))
  }
  func parser(
    _ parser: XMLParser, didEndElement name: String, namespaceURI: String?, qualifiedName: String?
  ) {
    guard let node = stack.popLast(), failure == nil else { return }
    do {
      if name == "score-part", stack.count == 2, stack.last?.name == "part-list" {
        guard let id = node.attrs["id"], !id.isEmpty, definitions[id] == nil, definitions.count < 96
        else { throw ExchangeError3() }
        var t = Track()
        t.name = node["part-name"]?.value ?? ""
        t.hint = node["score-instrument"]?["instrument-name"]?.value ?? ""
        for child in node.children where child.name == "midi-instrument" {
          if let gm = child["midi-program"]?.integer, (1...128).contains(gm) { t.gm = gm - 1 }
          if child["midi-channel"]?.integer == 10 { t.kit = true }
          if let key = child["midi-unpitched"]?.integer, (1...128).contains(key),
            let ref = child.attrs["id"]
          {
            t.kit = true
            t.keys[ref] = key - 1
          }
        }
        definitions[id] = t
      } else if name == "measure", stack.count == 2, stack.last?.name == "part" {
        try readMeasure(node)
      } else if name == "part", stack.count == 1 {
        guard let p = part, measure > 0 else { throw ExchangeError3() }
        score.parts.append(p)
        part = nil
      } else if name == "work-title" || (name == "movement-title" && score.title == "MusicXML") {
        if !node.value.isEmpty { score.title = node.value }
      } else if stack.count >= 3 {
        stack.last?.children.append(node)
      }
    } catch { fail(parser, error) }
  }
  private func duration(_ node: XMLNode3) throws -> Double {
    guard let x = node["duration"]?.number, x > 0, x <= division * 128 else {
      throw ExchangeError3("MusicXML 缺少合法时值")
    }
    return x / division
  }
  private func readMeasure(_ m: XMLNode3) throws {
    guard part != nil, measure < 512 else { throw ExchangeError3() }
    var cursor = 0.0
    var previous = 0.0
    var mark = ""
    var keySignature: KeySignature3?
    var tempos = [Double: Double]()
    if measure < score.bars.count {
      n = score.bars[measure].n
      d = score.bars[measure].d
    }
    for e in m.children {
      switch e.name {
      case "attributes":
        // Preserve major/minor declarations at measure boundaries. Notes already
        // encode chromatic alterations, so this metadata never transposes them.
        if cursor == 0, let key = e["key"], let fifths = key["fifths"] {
          let mode = key["mode"]?.value ?? "major"
          if mode == "major" || mode == "minor" {
            guard let value = fifths.integer, (-7...7).contains(value) else {
              throw ExchangeError3()
            }
            keySignature = KeySignature3(fifths: value, mode: mode)
          }
        }
        if let val = e["divisions"] {
          guard let v = val.number, v >= 1, v <= 10_000_000 else { throw ExchangeError3() }
          division = v
        }
        if let t = e["time"] {
          guard let a = t["beats"]?.integer, let b = t["beat-type"]?.integer, (1...32).contains(a),
            [1, 2, 4, 8, 16].contains(b)
          else { throw ExchangeError3("不支持此 MusicXML 拍号") }
          n = a
          d = b
        }
        if let tr = e["transpose"] {
          let x = tr["chromatic"]?.integer ?? 0
          let y = tr["octave-change"]?.integer ?? 0
          guard (-48...48).contains(x), (-4...4).contains(y) else { throw ExchangeError3() }
          transpose = x + 12 * y
        }
      case "sound", "direction":
        let sound = e.name == "sound" ? e : e["sound"]
        let metro = e["direction-type"]?["metronome"]
        let unit =
          ["whole": 4.0, "half": 2.0, "quarter": 1.0, "eighth": 0.5, "16th": 0.25][
            metro?["beat-unit"]?.value ?? ""] ?? 1.0
        let factor = unit * (metro?["beat-unit-dot"] != nil ? 1.5 : 1)
        let value =
          sound?.attrs["tempo"].flatMap(Double.init)
          ?? metro?["per-minute"]?.number.map { $0 * factor }
        if let v = value {
          let offset = sound?["offset"]?.number ?? e["offset"]?.number ?? 0
          guard v > 0, v.isFinite, abs(offset) <= division * 128 else { throw ExchangeError3() }
          tempos[max(0, cursor + offset / division)] = v
        }
        if let label = e["direction-type"]?["rehearsal"]?.value { mark = label }
      case "backup": cursor -= try duration(e)
      case "forward": cursor += try duration(e)
      case "note":
        if e["grace"] != nil { continue }
        let len = try duration(e)
        if e["chord"] == nil {
          previous = cursor
          cursor += len
        }
        if e["rest"] != nil { continue }
        noteCount += 1
        guard noteCount <= 100000, previous >= (-0.000001), previous < 128 else {
          throw ExchangeError3()
        }
        var key: Int
        if let p = e["pitch"] {
          guard let step = p["step"]?.value, let letter = Exchange3.steps.firstIndex(of: step),
            let oct = p["octave"]?.integer, (-1...9).contains(oct)
          else { throw ExchangeError3() }
          let alter = p["alter"]?.number ?? 0
          guard abs(alter) <= 12 else { throw ExchangeError3() }
          key = (oct + 1) * 12 + letter + Int(alter.rounded()) + transpose
          if track.kit { key = Exchange3.drumIndex(key) }
        } else if let u = e["unpitched"] {
          if !track.kit {
            guard part!.notes.isEmpty else { throw ExchangeError3("混合有调和无调打击乐请先分轨") }
            part!.instrument = 3
            track.kit = true
          }
          let ref = e["instrument"]?.attrs["id"] ?? ""
          if let drum = track.keys[ref] {
            key = Exchange3.drumIndex(drum)
          } else if let step = u["display-step"]?.value,
            let semitone = Exchange3.steps.firstIndex(of: step),
            let oct = u["display-octave"]?.integer, (0...9).contains(oct)
          {
            key = Exchange3.drumDisplay.firstIndex(of: (oct + 1) * 12 + semitone) ?? 1
          } else {
            key = 1
          }
        } else {
          throw ExchangeError3("MusicXML 音符缺少音高")
        }
        let pos = start + max(0, previous)
        let voice = e["voice"]?.value ?? "1"
        let staff = e["staff"]?.value ?? "1"
        guard voice.utf8.count <= 64, staff.utf8.count <= 64 else { throw ExchangeError3() }
        let token = TieKey(staff, key, pos)
        let nextTie = TieKey(staff, key, pos + len)
        let notes = e["notations"]
        let tt =
          (e.children.filter { $0.name == "tie" }
          + (notes?.children.filter { $0.name == "tied" } ?? [])).compactMap { $0.attrs["type"] }
        if tt.contains("stop"), let matches = ties[token] {
          var selected = voice
          if matches[voice] == nil, matches.count == 1, let single = matches.keys.first {
            selected = single
          }
          if let idx = matches[selected] {
            ties[token]?.removeValue(forKey: selected)
            if ties[token]?.isEmpty == true { ties[token] = nil }
            part!.notes[idx].duration += len
            if tt.contains("start") { ties[nextTie, default: [:]][voice] = idx }
            continue
          }
        }
        let velocity = e.attrs["dynamics"].flatMap(Double.init) ?? 98
        guard velocity.isFinite else { throw ExchangeError3() }
        var tone = Tone3(
          pitch: key, start: pos, duration: len,
          velocity: Int(clip((velocity * 0.90).rounded(), 1, 127)))
        if notes?["articulations"]?["staccato"] != nil { tone.style = "staccato" }
        if e.attrs["pizzicato"] == "yes" { tone.style = "pizzicato" }
        if notes?["ornaments"]?["tremolo"] != nil { tone.style = "tremolo" }
        if let bend = notes?["technical"]?["bend"]?["bend-alter"]?.number {
          guard (-24...24).contains(bend) else { throw ExchangeError3() }
          tone.style = "bend"
          tone.bend = bend
        }
        if tt.contains("start") { ties[nextTie, default: [:]][voice] = part!.notes.count }
        part!.notes.append(tone)
      default: break
      }
    }
    let ordered = tempos.sorted { $0.key < $1.key }
    let begin = tempos[0] ?? currentTempo
    currentTempo = ordered.last?.value ?? begin
    if measure == score.bars.count {
      score.bars.append(Bar3(n: n, d: d, bpm: begin, endBPM: currentTempo, label: mark,
        keySignature: keySignature))
    } else {
      guard score.bars[measure].n == n, score.bars[measure].d == d else {
        throw ExchangeError3("不同声部的拍号不一致")
      }
      if !tempos.isEmpty {
        score.bars[measure].bpm = begin
        score.bars[measure].endBPM = currentTempo
      }
      // The project has a global key map. Prefer the first part declaring one.
      if score.bars[measure].keySignature == nil { score.bars[measure].keySignature = keySignature }
    }
    start += score.bars[measure].beats
    measure += 1
  }
}
extension Exchange3 {
  static func readXML(_ data: Data) throws -> Opus {
    guard data.count <= 32_000_000, !data.contains(0),
      let source = String(data: data, encoding: .utf8),
      !source.contains("<!ENTITY"), !source.contains("<![INCLUDE"), !source.contains("<!NOTATION")
    else {
      throw ExchangeError3("请选择 32 MB 以内、不含实体声明的 UTF-8 MusicXML")
    }
    let reader = ScoreReader3()
    let parser = XMLParser(data: data)
    parser.delegate = reader
    parser.shouldProcessNamespaces = true
    parser.shouldResolveExternalEntities = false
    parser.externalEntityResolvingPolicy = .never
    let ok = parser.parse()
    if let error = reader.failure { throw error }
    guard ok, reader.stack.isEmpty else {
      throw ExchangeError3("MusicXML 第 \(parser.lineNumber) 行解析失败")
    }
    return try imported(reader.score)
  }
}
