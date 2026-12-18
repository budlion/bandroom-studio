import Foundation
import JavaScriptCore

struct ScoreError: LocalizedError {
  let message: String
  init(_ message: String) { self.message = message }
  var errorDescription: String? { message }
}
enum ScoreScript {
  static var instruments: [[String: Any]] {
    cn.indices.map { t in
      [
        "id": t, "zh": cn[t], "en": en[t], "low": low[t], "high": high[t],
        "family": family(t, true), "modeled": modeled(t),
      ]
    }
  }
  static func run(_ code: String, on song: Song, abc: Bool) throws -> Song {
    guard code.utf8.count <= 1_048_576, let js = JSContext() else {
      throw ScoreError("脚本过大或引擎不可用 / Max 1 MiB")
    }
    // Keep the bridge data-only. Voice bytes, files, network and Studio are never exposed.
    var input = song
    input.voice = nil
    var exception: String?
    js.exceptionHandler = { _, e in
      exception =
        (e?.toString() ?? "JavaScript error") + " · line "
        + (e?.objectForKeyedSubscript("line")?.toString() ?? "?")
    }
    @discardableResult func eval(_ text: String) throws -> JSValue {
      guard let result = js.evaluateScript(text), exception == nil else {
        throw ScoreError(exception ?? "Script execution failed")
      }
      return result
    }
    func load(_ name: String) throws {
      guard let url = Bundle.main.url(forResource: name, withExtension: "js") else {
        throw ScoreError("Missing script library " + name)
      }
      try eval(String(contentsOf: url, encoding: .utf8))
    }
    // JSON.parse creates ordinary JS objects and arrays with no native accessors.
    func bind(_ name: String, _ data: Data) throws {
      js.setObject(String(decoding: data, as: UTF8.self), forKeyedSubscript: "payload" as NSString)
      try eval("var " + name + "=JSON.parse(payload);payload=undefined;")
    }
    try bind("rooms", JSONEncoder().encode(Hall.presets.map { $0.2 }))
    try bind("catalog", JSONSerialization.data(withJSONObject: instruments))
    try bind("song", JSONEncoder().encode(input))
    try bind("presets", JSONEncoder().encode(GuitarRig.presets.map { $0.2 }))
    try eval(
      """
       function uuid(){return 'xxxxxxxx-xxxx-4xxx-yxxx-xxxxxxxxxxxx'.replace(/[xy]/g,function(c){const r=Math.floor(Math.random()*16);return (c==='x'?r:(r&3)|8).toString(16)}).toUpperCase()}
      """)
    try load("notation")
    try load("score")
    if abc {
      js.setObject(code, forKeyedSubscript: "abcSource" as NSString)
      if let title = code.split(separator: "\n").first(where: { $0.hasPrefix("T:") }) {
        js.setObject(
          String(title.dropFirst(2)).trimmingCharacters(in: .whitespaces),
          forKeyedSubscript: "abcTitle" as NSString)
        try eval("song.title=abcTitle;")
      }
      try eval(
        "song.events=[];song.scenes=[];song.halls=[];song.chords[0]=\'\';band.bars(1);band.abc(abcSource,[0],1);song.loop=false;song.hi=song.chords.length-1;"
      )
    } else {
      try load("syntax")
      try load("guard")
      js.setObject(code, forKeyedSubscript: "scoreSource" as NSString)
      try eval("runScore(scoreSource)")
    }
    guard let raw = try eval("JSON.stringify(song)").toString(), raw.utf8.count <= 8_388_608,
      var obj = try JSONSerialization.jsonObject(with: Data(raw.utf8)) as? [String: Any]
    else { throw ScoreError("Invalid song result") }
    obj["voice"] = song.voice?.base64EncodedString()
    do { return try Song.read(JSONSerialization.data(withJSONObject: obj)) } catch {
      throw ScoreError(
        "工程校验失败，请检查音域、小节、段落、效果参数和音符时值。 / Invalid project, check ranges, sections and effects.")
    }
  }
}
