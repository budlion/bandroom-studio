import Foundation

extension IdeasCheck {
  static func pluginChecks() throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    let library = PluginLibrary3(directory: root)
    defer { try? FileManager.default.removeItem(at: root) }
    let recipe = """
      {"api":1,"id":"example.note.echo","name":"Hemiola","version":1,
       "steps":[{"op":"velocity","value":-9,"every":2,"offset":0},
                {"op":"gate","value":75,"every":2,"offset":1}]}
      """
    let bytes = Data(recipe.utf8)
    try library.install(bytes)
    try rejects("duplicate plug-in ID") { try library.install(bytes) }
    let entry = try library.discover().entries[0]
    try library.toggle(entry)
    let disabled = try library.discover().entries[0]
    try check(!disabled.enabled && entry.id == disabled.id, "plug-in disable persists")
    try rejects("cannot overwrite disabled entry") { try library.install(bytes) }
    try library.toggle(disabled)
    try Data("{}".utf8).write(to: root.appendingPathComponent("broken.json"))
    let list = try library.discover()
    try check(list.entries.count == 1 && list.entries[0].enabled && list.rejected == ["broken.json"],
      "enabled plug-in rediscovery isolates malformed entries")
    for (before, after) in [("example.note.echo", "../other"), ("\"api\":1", "\"api\":2"),
      ("\"version\":1", "\"version\":0"), ("\"every\":2", "\"every\":0"), ("\"offset\":0", "\"offset\":2"),
      ("velocity", "script"), ("-9", "128"), ("\"api\":1", "\"api\":1,\"url\":\"x\""),
      ("\"op\":\"gate\"", "\"op\":\"gate\",\"command\":\"x\"")] {
      try rejects("invalid manifest \(after)") {
        try library.install(Data(recipe.replacingOccurrences(of: before, with: after).utf8))
      }
    }
    try rejects("oversized plug-in") { try library.install(Data(repeating: 32, count: 16_385)) }
    var score = Opus()
    score.bars = [Bar3(), Bar3()]
    score.parts[0].notes = [Tone3(pitch: 60, start: 0, duration: 1),
      Tone3(pitch: 67, start: 0, duration: 1), Tone3(pitch: 62, start: 2, duration: 1),
      Tone3(pitch: 65, start: 3, duration: 2)]
    score.parts.append(Part3(name: "Locked", instrument: 0, notes: [Tone3(pitch: 57, start: 1, duration: 1)]))
    let d = Desk3(vault: nil)
    d.install(score)
    let base = d.revision.uuidString
    let scope = try Selection3(score, base: base, first: 0, count: 1, tracks: [score.parts[0].id])
    let result = try ArrangementHost3.plan(entry.plugin, source: score, scope: scope)
    let notes = result.score.parts[0].notes
    try check(notes[0].velocity == 79 && notes[1].velocity == 79 && notes[2].duration == 0.75 &&
      notes[3] == score.parts[0].notes[3] && result.score.parts[1] == score.parts[1] &&
      d.score == score && result.changes.count == 3, "plug-in preserves chords, crossing notes and locked tracks")
    let clips = try Audition3.render(score, [result])
    try check(clips.count == 2 && clips[1].blocked == nil, "plug-in produces audible in-context alternative")
    try rejects("unheard plug-in adoption") { try d.adopt(result, auditioned: "") }
    try d.adopt(result, auditioned: result.id)
    try check(d.score == result.score, "adopts frozen candidate")
    d.history(false)
    try check(d.score == score, "one-step plug-in undo")
    try rejects("stale plug-in proposal") { try d.adopt(result, auditioned: result.id) }
    try library.remove(entry)
    try check(try library.discover().entries.isEmpty, "removing plug-in leaves accepted music independent")
  }
}
