import AVFoundation
import CryptoKit
import Foundation
import JavaScriptCore

extension Opus {
  static func demo() throws -> Opus {
    guard let file = Bundle.main.url(forResource: "Yanyu", withExtension: "json") else {
      throw Failure.invalid
    }
    var s = Opus.from(try Song.read(Data(contentsOf: file)))
    s.title = "烟雨渡 · 江月"
    s.halls[1] = Hall.presets[2].2
    s.halls[1].mix = 0.31
    if let hall = Bundle.main.url(forResource: "SpaceIR", withExtension: "wav") {
      s.impulses[1] = try Data(contentsOf: hall)
    }
    let end = s.length
    for i in s.bars.indices {
      let last = s.bars.count
      let a: Double =
        i < 4 ? Double(60 + i * 4) : i >= last - 4 ? Double(76 - (i + 4 - last) * 6) : 76
      s.bars[i].bpm = a
      s.bars[i].endBPM = a + (i < 4 ? 4 : i >= last - 4 ? -6 : 0)
    }
    for i in s.parts.indices {
      var p = s.parts[i]
      p.zones = Library3.zones(p.instrument)
      let t = p.instrument
      if t == 7 {
        p.volume = 0.62
        p.highDB = -1.25
      }
      if t == 8 { p.volume = 0.94 }
      if t == 7 || t == 8 {
        p.sendB = t == 7 ? 0.23 : 0.32
        for k in p.notes.indices {
          let n = p.notes[k]
          if t == 8 && n.duration >= 1 {
            p.notes[k].style = k % 5 == 0 ? "slide" : "vibrato"
            p.notes[k].bend = k % 5 == 0 ? 1.6 : 0.13
          }
          if t == 7 && n.duration >= 1.5 && k % 3 == 0 {
            p.notes[k].style = "bend"
            p.notes[k].bend = 0.22
          }
        }
      }
      if (9...12).contains(t) {
        for k in p.notes.indices where p.notes[k].duration >= 0.75 { p.notes[k].style = "legato" }
      }
      if [8, 9, 10, 11, 80, 93, 95].contains(t) {
        for (q, v) in [
          (0.0, 0.69), (32.0, 0.9), (64.0, 0.77), (124.0, 0.97), (160.0, 0.71), (191.0, 1.0),
          (end, 0.52),
        ] {
          p.point("expression", Knot3(beat: q, value: v, shape: "smooth"))
        }
        for (q, v) in [(0.0, 0.12), (72.0, 0.34), (148.0, 0.12), (end, 0.48)] {
          p.point("sendB", Knot3(beat: q, value: v, shape: "smooth"))
        }
      }
      s.parts[i] = p
    }
    if let i = s.parts.firstIndex(where: { $0.instrument == 7 }) {
      s.parts.insert(s.parts.remove(at: i), at: 0)
    }
    s.master.gainDB = 3
    return try s.checked()
  }
  static func open(_ data: Data, ext: String) throws -> Opus {
    switch ext.lowercased() {
    case "mid", "midi": return try Exchange3.readMIDI(data).checked()
    case "xml", "musicxml": return try Exchange3.readXML(data).checked()
    case "strudel": return try Strudel3.read(data)
    case "abc":
      return try Opus.from(
        ScoreScript.run(String(decoding: data, as: UTF8.self), on: Song(), abc: true)
      ).checked()
    default:
      if let old = try? Song.read(data) { return try Opus.from(old).checked() }
      return try read(data)
    }
  }
  func data3(limit: Int = Opus.maxProjectBytes) throws -> Data {
    let e = JSONEncoder()
    e.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
    let data = try e.encode(self)
    guard data.count <= min(limit, Opus.maxProjectBytes) else {
      throw OpusError("工程文件过大，请减少内嵌媒体。 Project too large. Reduce embedded media.")
    }
    return data
  }
  func differences(_ old: Opus, english: Bool = false) -> [String] {
    // The CLI and the live editing protocol keep their original, locale-independent summaries.
    func label(_ zh: String, _ en: String) -> String { english ? en : zh }
    func name(_ value: String) -> String {
      english ? StudioLanguage.labels[value] ?? value : value
    }
    var changes = [String]()
    if title != old.title { changes.append(label("曲名 → ", "Title → ") + name(title)) }
    if bars != old.bars {
      changes.append(
        label("时间轴 \(old.bars.count) → \(bars.count) 小节", "Bars \(old.bars.count) → \(bars.count)"))
    }
    if halls != old.halls || rooms != old.rooms || impulses != old.impulses {
      changes.append(label("空间与混响", "Space and reverb"))
    }
    if master != old.master { changes.append(label("母带设置", "Master settings")) }
    if parts.map(\.id) != old.parts.map(\.id) {
      changes.append(
        label("轨道顺序或数量", "Track order or count") + " \(old.parts.count) → \(parts.count)")
    }
    for p in parts {
      if let a = old.parts.first(where: { $0.id == p.id }) {
        if p != a {
          var fields = [String]()
          if p.notes != a.notes {
            fields.append(label("音符", "Notes") + " \(a.notes.count) → \(p.notes.count)")
          }
          if p.clips != a.clips {
            fields.append(label("片段", "Clips") + " \(a.clips.count) → \(p.clips.count)")
          }
          if p.curves != a.curves { fields.append(label("自动化", "Automation")) }
          if p.rig != a.rig || p.au != a.au || p.auInstrument != a.auInstrument
            || p.rigCues != a.rigCues
          {
            fields.append(label("效果器", "Effects"))
          }
          changes.append(
            name(p.name) + "  "
              + (fields.isEmpty ? label("轨道设置", "Track settings") : fields.joined(separator: " · "))
          )
        }
      } else {
        changes.append("＋ " + name(p.name))
      }
    }
    for a in old.parts where !parts.contains(where: { $0.id == a.id }) {
      changes.append("－ " + name(a.name))
    }
    return changes
  }
  mutating func mapAssets(_ f: (Data) throws -> Data) rethrows {
    impulses = try impulses.map(f)
    for i in parts.indices {
      if let d = parts[i].sample { parts[i].sample = try f(d) }
      for j in parts[i].zones.indices { parts[i].zones[j].audio = try f(parts[i].zones[j].audio) }
      for j in parts[i].clips.indices { parts[i].clips[j].audio = try f(parts[i].clips[j].audio) }
    }
  }
  // Keep media in the host. Scripts only see opaque references to existing assets.
  func scripted(_ source: String) throws -> Opus {
    guard source.utf8.count <= 1_048_576, let js = JSContext() else { throw Failure.invalid }
    var error: String?
    js.exceptionHandler = { _, e in error = e?.toString() ?? "JavaScript error" }
    @discardableResult func run(_ code: String) throws -> JSValue {
      guard let v = js.evaluateScript(code), error == nil else { throw OpusError(error ?? "脚本错误") }
      return v
    }
    func bind(_ name: String, _ data: Data) throws {
      js.setObject(String(decoding: data, as: UTF8.self), forKeyedSubscript: "payload" as NSString)
      try run("var " + name + "=JSON.parse(payload);payload=undefined;")
    }
    var refs = [Data: Data]()
    var masked = self
    masked.strudelOriginal = nil
    masked.mapAssets { d in
      if d.isEmpty { return d }
      let key = Data(UUID().uuidString.utf8)
      refs[key] = d
      return key
    }
    let e = JSONEncoder()
    try bind("score", masked.data3())
    try bind("catalog", JSONSerialization.data(withJSONObject: ScoreScript.instruments))
    try bind("presets", e.encode(GuitarRig.presets.map { $0.2 }))
    try bind("rooms", e.encode(Hall.presets.map { $0.2 }))
    try bind("defaultPart", e.encode(Part3(name: "", instrument: 0)))
    for name in ["production", "strudel", "syntax", "guard"] {
      guard let url = Bundle.main.url(forResource: name, withExtension: "js") else {
        throw OpusError("缺少脚本资源 " + name)
      }
      try run(String(contentsOf: url, encoding: .utf8))
    }
    js.setObject(source, forKeyedSubscript: "sourceText" as NSString)
    guard let json = try run("runScore(sourceText);JSON.stringify(score)").toString(),
      json.utf8.count <= 64_000_000
    else { throw Failure.invalid }
    var next = try JSONDecoder().decode(Opus.self, from: Data(json.utf8))
    next.strudelOriginal = strudelOriginal
    try next.mapAssets { key in
      if key.isEmpty { return key }
      guard let media = refs[key] else { throw OpusError("脚本引用的音频不存在") }
      return media
    }
    return try next.checked()
  }
  mutating func loadAudio(
    _ data: Data, _ name: String, kind: String, index: Int, at: Double, root: Int = 60,
    velocity: Int = 127
  ) throws {
    guard !data.isEmpty, data.count <= 180 * 1024 * 1024, parts.indices.contains(index) else {
      throw Failure.invalid
    }
    let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try data.write(to: file)
    defer { try? FileManager.default.removeItem(at: file) }
    let a = try AVAudioFile(forReading: file)
    let sec = Double(a.length) / a.processingFormat.sampleRate
    guard (1...2).contains(a.processingFormat.channelCount), sec > 0, sec <= 900 else {
      throw OpusError("仅支持 15 分钟内单声道或立体声素材")
    }
    if kind == "A" || kind == "B" {
      guard sec <= 12 else { throw OpusError("IR 最长 12 秒") }
      impulses[kind == "A" ? 0 : 1] = data
    } else if kind == "zone" {
      parts[index].zones.removeAll { $0.root == root && $0.maxVelocity == velocity }
      parts[index].zones.append(Zone3(root: root, maxVelocity: velocity, audio: data))
    } else {
      let stop = clock.seconds(at) + sec
      while duration + 0.0001 < stop && bars.count < 512 {
        bars.append(Bar3(bpm: bars.last!.endBPM, endBPM: bars.last!.endBPM))
      }
      guard duration + 0.0001 >= stop else { throw OpusError("音频超出工程范围") }
      parts[index].clips.append(Clip3(name: name, audio: data, start: at, duration: sec))
    }
  }
}
enum Files3 {
  static func read(_ url: URL) throws -> Data {
    guard (try url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0) <= Opus.maxProjectBytes
    else { throw OpusError("文件过大") }
    return try Data(contentsOf: url, options: .mappedIfSafe)
  }
  static func hash(_ bytes: Data) -> String {
    SHA256.hash(data: bytes).map { String(format: "%02x", $0) }.joined()
  }
  static func deliver(_ s: Opus, _ kind: String) throws -> Data {
    switch kind {
    case "mid": return try Exchange3.midi(s)
    case "musicxml": return try Exchange3.xml(s)
    case "staff", "number", "tab": return try Notation3.html(s, mode: kind)
    default: return try s.data3()
    }
  }
}
