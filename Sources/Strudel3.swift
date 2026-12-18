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
    let result = js.evaluateScript("""
      const added = strudel3.append(patternText, repeatCount, startBar, newScore);
      JSON.stringify({bars:score.bars, parts:score.parts.slice(-added)})
      """)
    if let e = js.exception { throw OpusError(e.toString()) }
    guard let raw = result?.toString()?.data(using: .utf8) else { throw Failure.invalid }
    struct Import: Decodable { var bars: [Bar3]; var parts: [Part3] }
    let projected = try JSONDecoder().decode(Import.self, from: raw)
    if project == nil {
      score.bars = projected.bars
      score.parts = []
      score.title = "Strudel"
    }
    score.parts.append(contentsOf: projected.parts)
    score.strudelOriginal = bytes
    return try score.checked()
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
