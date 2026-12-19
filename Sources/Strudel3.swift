import Foundation
import JavaScriptCore

/// Finite score interchange. No REPL, host functions or JavaScript evaluation of the file.
enum Strudel3 {
  static let limit = 262_144
  static let example = """
    stack(
      note("d4 ~ [f#4 a4] <e4 g4>").s("piano"),
      s("bd [hh hh] sd hh")
    )
    """

  static func bytes(_ file: URL) throws -> Data {
    guard try file.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile == true
    else { throw OpusError("Strudel requires a regular file") }
    let handle = try FileHandle(forReadingFrom: file)
    defer { try? handle.close() }
    var result = Data()
    while result.count <= limit {
      guard let chunk = try handle.read(upToCount: limit + 1 - result.count), !chunk.isEmpty
      else { break }
      result.append(chunk)
    }
    guard result.count <= limit else { throw OpusError("Strudel limit 256 KiB") }
    return result
  }

  private static func context(_ score: Opus) throws -> JSContext {
    guard let js = JSContext() else { throw Failure.invalid }
    func bind(_ key: String, _ data: Data) throws {
      let value = try JSONSerialization.jsonObject(with: data)
      js.setObject(value, forKeyedSubscript: key as NSString)
    }
    // Only notes and meter are required. Never expose recordings, AU state or saved source.
    let bars = try JSONSerialization.jsonObject(with: JSONEncoder().encode(score.bars))
    let parts = try score.parts.map { p -> [String: Any] in
      ["instrument": p.instrument, "notes": try JSONSerialization.jsonObject(with: JSONEncoder().encode(p.notes)),
       "clips": p.clips.isEmpty ? [] : [1]]
    }
    js.setObject(["bars": bars, "parts": parts], forKeyedSubscript: "score" as NSString)
    js.setObject(ScoreScript.instruments, forKeyedSubscript: "catalog" as NSString)
    try bind("defaultPart", JSONEncoder().encode(Part3(name: "", instrument: 0)))
    for file in ["production", "strudel"] {
      guard let url = Bundle.main.url(forResource: file, withExtension: "js") else {
        throw OpusError("Missing " + file + ".js")
      }
      js.evaluateScript(try String(contentsOf: url, encoding: .utf8))
      if let e = js.exception { throw OpusError(e.toString()) }
    }
    return js
  }

  static func read(_ bytes: Data, cycles: Int? = nil, into project: Opus? = nil, bar: Int = 0) throws -> Opus {
    guard bytes.count <= limit, let source = String(data: bytes, encoding: .utf8),
      !source.isEmpty, (1...64).contains(cycles ?? 4)
    else { throw OpusError("Strudel requires UTF-8, up to 256 KiB and 1–64 cycles.") }
    var score = project ?? Opus()
    let js = try context(score)
    js.setObject(source, forKeyedSubscript: "patternText" as NSString)
    js.setObject(cycles as Any?, forKeyedSubscript: "repeatCount" as NSString)
    js.setObject(bar, forKeyedSubscript: "startBar" as NSString)
    js.setObject(project == nil, forKeyedSubscript: "newScore" as NSString)
    // Keep the actual count, including a cycle hint from an exported score.
    let result = js.evaluateScript(#"""
      const hint = /^\s*\/\/ Bandroom cycles (\d+)\s*$/m.exec(patternText);
      const count = repeatCount ?? (hint ? Number(hint[1]) : 4);
      const added = strudel3.append(patternText, count, startBar, newScore);
      JSON.stringify({cycles:count, bars:score.bars, parts:score.parts.slice(-added)})
      """#)
    if let e = js.exception { throw OpusError(e.toString()) }
    guard let raw = result?.toString()?.data(using: .utf8) else { throw Failure.invalid }
    struct Import: Decodable { var cycles: Int; var bars: [Bar3]; var parts: [Part3] }
    let projected = try JSONDecoder().decode(Import.self, from: raw)
    if project == nil {
      score.bars = projected.bars
      score.parts = []
      score.title = "Strudel"
    }
    score.parts.append(contentsOf: projected.parts)
    score.strudelOriginal = bytes
    let anchor = project == nil ? 0 : bar
    score.strudelBinding = StrudelBinding3(
      bar: anchor, cycles: projected.cycles, partIDs: projected.parts.map(\.id),
      startBeat: score.clock.start(of: anchor))
    return try score.checked()
  }

  // Compiling allocates fresh UUIDs. Compare musical values as a multiset so that
  // simultaneous duplicate notes are counted and harmless reordering is allowed.
  private struct Event: Hashable {
    let pitch: Int
    let start, duration: Double
    let velocity: Int
    let style: String
    let bend, lag: Double
    init(_ note: Tone3) {
      pitch = note.pitch
      start = note.start
      duration = note.duration
      velocity = note.velocity
      style = note.style
      bend = note.bend
      lag = note.lag
    }
  }

  /// Return one candidate for Desk3.install. Never guess track ownership from a name
  /// or position, or silently append a second copy when an update conflicts.
  static func replacing(_ bytes: Data, cycles: Int, in original: Opus, bar: Int) throws -> Opus {
    let conflict = OpusError(tr(
      "关联音轨、音色或范围已变化，请写入新轨。",
      "Linked tracks, instruments or range changed. Write to new tracks."))
    let edited = OpusError(tr(
      "关联区间含手动修改的音符。请写入新轨以保留修改。",
      "Notes in the linked range changed. Write to new tracks to keep those edits."))
    var result = try original.checked()
    guard let link = original.strudelBinding, let prior = original.strudelOriginal,
      link.bar == bar, link.cycles == cycles, original.bars.indices.contains(bar),
      original.clock.start(of: bar) == link.startBeat
    else { throw conflict }

    // Compile against the same tempo map without allocating temporary tracks in
    // the real score. Updates still work when all 96 slots are occupied.
    var timeline = Opus()
    timeline.bars = original.bars
    timeline.parts = []
    let baseline = try read(prior, cycles: cycles, into: timeline, bar: bar).parts
    let generated = try read(bytes, cycles: cycles, into: timeline, bar: bar).parts
    guard baseline.count == link.partIDs.count, generated.count == baseline.count
    else { throw conflict }

    let start = link.startBeat
    let end = start + Double(cycles) * 4
    for (slot, id) in link.partIDs.enumerated() {
      guard let index = original.parts.firstIndex(where: { $0.id == id }),
        original.parts[index].instrument == baseline[slot].instrument,
        generated[slot].instrument == baseline[slot].instrument
      else { throw conflict }
      let notes = original.parts[index].notes
      guard !notes.contains(where: { $0.start < start && $0.start + $0.duration > start })
      else { throw edited }
      let inside = notes.filter { $0.start >= start && $0.start < end }
      var available = Dictionary(grouping: inside, by: Event.init)
      let counts = available.mapValues(\.count)
      guard counts == Dictionary(grouping: baseline[slot].notes, by: Event.init).mapValues(\.count)
      else { throw edited }
      let updated = generated[slot].notes
      if counts == Dictionary(grouping: updated, by: Event.init).mapValues(\.count) { continue }
      let replacement = updated.map { available[Event($0)]?.popLast() ?? $0 }
      result.parts[index].notes = notes.filter { $0.start < start } + replacement
        + notes.filter { $0.start >= end }
    }
    result.strudelOriginal = bytes
    return try result.checked()
  }

  static func export(_ score: Opus, original: Bool) throws -> Data {
    if original {
      guard let bytes = score.strudelOriginal else { throw OpusError("No imported source in this project.") }
      return bytes
    }
    let js = try context(score.checked())
    let result = js.evaluateScript("studio.exportStrudel()")
    if let e = js.exception { throw OpusError(e.toString()) }
    guard let text = result?.toString() else { throw Failure.invalid }
    return Data(text.utf8)
  }
}
