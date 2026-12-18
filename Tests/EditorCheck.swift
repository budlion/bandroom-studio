import SwiftUI

@main @MainActor struct EditorCheck {
  static func check(_ pass: Bool, _ label: String) throws {
    guard pass else { throw OpusError("Failed " + label) }
    print("PASS", label)
    fflush(stdout)
  }
  static func guide(_ marked: String) -> StrudelGuide3 {
    let pieces = marked.components(separatedBy: "|")
    return StrudelGuide3.guide(pieces.joined(), NSRange(location: pieces[0].utf16.count, length: 0))
  }
  static func main() throws {
    let app = NSApplication.shared
    func suggestions(_ marked: String) -> [String] { guide(marked).choices.map(\.label) }
    try check(suggestions("no|").first == "note", "call completion")
    try check(suggestions("stack(\n  note(60), s(\"h|\"))") == ["hh", "ht"], "drum context")
    try check(suggestions("note(\"c4\").s(\"gm_v|\")") == ["gm_violin", "gm_viola"], "voice names")
    try check(suggestions("note(\"c4\").ve|") == ["velocity"], "modifier completion")
    try check(
      suggestions("s(\"hh\").slow(2).|") == ["velocity", "late", "clip"],
      "exclude incompatible modifiers")
    try check(
      suggestions("note(60).late(0.1).|") == ["s", "sound", "velocity", "clip"],
      "speed must precede late")
    try check(suggestions("// note(\"c4\")|").isEmpty, "ignore comments")
    try check(
      suggestions("setcpm(24);\n|").contains("note")
        && !suggestions("setcpm(24);\n|").contains("setcpm"), "single tempo declaration")
    let existing = guide("// 乐句 🎵\nno|te(\"d4\")")
    try check(
      existing.range == NSRange(location: "// 乐句 🎵\n".utf16.count, length: 4)
        && existing.choices.first?.insert == "note", "preserve suffix and parentheses in UTF-16")
    try check(
      StrudelGuide3.guide("stack()", NSRange(location: 0, length: 5)).range.length == 5,
      "replace selection")
    try check(
      Set(StrudelGuide3.voices).count == 13 && Set(StrudelGuide3.kits).count == 11,
      "bounded voice and drum vocabulary")
    var source = """
      // Jade Steps · four beats per cycle
      stack(
        note("d4 [f#4 a4] ~ <b4 a4>").s("piano"),
        s("bd [hh hh] sd hh*2").velocity(0.8)
      )
      """
    let binding = Binding(get: { source }, set: { source = $0 })
    func root(_ skin: StudioSkin) -> some View {
      StrudelEditor3(text: binding).environment(\.studioSkin, skin)
        .frame(width: 390, height: 230)
    }
    let host = NSHostingView(rootView: root(.candy))
    let window = NSWindow(
      contentRect: NSRect(x: 0, y: 0, width: 390, height: 230),
      styleMask: [.titled, .resizable], backing: .buffered, defer: false)
    window.contentView = host
    func settle() {
      RunLoop.current.run(until: Date().addingTimeInterval(0.24))
      host.layoutSubtreeIfNeeded()
    }
    func find(_ view: NSView) -> NSTextView? {
      if let text = view as? NSTextView { return text }
      for sub in view.subviews { if let text = find(sub) { return text } }
      return nil
    }
    settle()
    guard let editor = find(host), let storage = editor.textStorage else { throw Failure.invalid }
    window.makeFirstResponder(editor)
    try check(
      editor.allowsUndo && !editor.isRichText && !editor.isAutomaticQuoteSubstitutionEnabled
        && !editor.isAutomaticDashSubstitutionEnabled && editor.string == source,
      "native plain text and undo")
    let ns = source as NSString
    let cursor = NSRange(location: NSMaxRange(ns.range(of: "bd ")), length: 0)
    editor.setSelectedRange(cursor)
    settle()
    let accent =
      storage.attribute(.foregroundColor, at: ns.range(of: "stack").location, effectiveRange: nil)
      as? NSColor
    let notes =
      storage.attribute(.foregroundColor, at: ns.range(of: "d4").location, effectiveRange: nil)
      as? NSColor
    try check(
      accent != nil && notes != nil && accent != notes,
      "calls and mini-notation use distinct colors")
    func capture(_ name: String) throws {
      guard let bitmap = host.bitmapImageRepForCachingDisplay(in: host.bounds) else {
        throw Failure.invalid
      }
      host.cacheDisplay(in: host.bounds, to: bitmap)
      try bitmap.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: name))
    }
    try capture("Editor.png")
    host.rootView = root(.sky)
    settle()
    try check(
      editor.selectedRange() == cursor && editor.string == source, "palette switch preserves caret")
    try capture("EditorLight.png")
    let before = source
    editor.insertText("sd ", replacementRange: cursor)
    settle()
    try check(
      source.contains("bd sd [hh") && editor.selectedRange().location == cursor.location + 3,
      "typing retains native cursor and updates binding")
    editor.breakUndoCoalescing()
    try check(editor.undoManager?.canUndo == true, "typing registered with native undo manager")
    editor.undoManager?.undo()
    settle()
    try check(source == before, "native undo restores the source")
    editor.undoManager?.redo()
    settle()
    try check(source.contains("bd sd [hh"), "native redo updates the binding")
    editor.undoManager?.undo()
    settle()
    editor.setMarkedText(
      "pin", selectedRange: NSRange(location: 3, length: 0), replacementRange: cursor)
    settle()
    try check(editor.hasMarkedText() && source == before, "marked text remains under IME control")
    editor.insertText("拼", replacementRange: editor.markedRange())
    settle()
    try check(!editor.hasMarkedText() && source.contains("拼"), "IME commit updates binding")
    let desk = Desk3(vault: nil)
    var base = Opus()
    base.bars = Array(repeating: Bar3(n: 3, d: 4, bpm: 120, endBPM: 120), count: 3)
    desk.install(base)
    let revision = desk.revision
    let take = try StrudelTake3.build(Strudel3.example, in: base, revision: revision, bar: 1, cycles: 1)
    try check(desk.score == base && desk.revision == revision && take.start == 3 &&
      take.duration == 2 && take.audio.starts(with: Data("RIFF".utf8)) &&
      take.project.parts.count == base.parts.count + 2, "non-destructive cross-bar 3/4 preview")
    desk.install(take.project)
    try check(desk.revision != take.revision && desk.score.strudelOriginal != nil, "stale take invalidation")
    desk.history(false)
    try check(desk.score == base && desk.score.strudelOriginal == nil, "single undo restores previous score and source")
    _ = app
  }
}
