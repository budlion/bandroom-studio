import SwiftUI

/// Run from the existing isolated AppKit test host in Tests/editor.sh.
@MainActor enum NativeCodeCheck {
  static func run() throws {
    func require(_ pass: Bool, _ name: String) throws {
      guard pass else { throw OpusError("Native Strudel editor failed · " + name) }
      print("PASS", name)
    }
    let visible = CGRect(x: -1280, y: 40, width: 1280, height: 760)
    let small = CGRect(x: -470, y: 50, width: 410, height: 450)
    try require(StrudelWindow3.expanded(small, visible: visible) == visible &&
      StrudelWindow3.expanded(visible, visible: visible) == visible, "Grow small Mac windows within their display")
    let sample = "开头🎵\r\nnote(\"d4\")\ns(\"bd\")\n" as NSString
    let lines = StrudelLines3(sample)
    let note = sample.range(of: "note")
    let beat = sample.range(of: "s(")
    try require(lines.starts == [0, note.location, beat.location, sample.length] &&
      lines.index(sample.length) == 3, "UTF-16 lines with CRLF and terminal newline")
    let clamped = StrudelPosition3(location: .max, length: .max).range(in: sample)
    try require(clamped.location == sample.length && clamped.length == 0 &&
      StrudelPosition3(location: 3).range(in: sample).location == 2, "Restored caret is in bounds")
    try require(StrudelLines3.find("NOTE", in: sample, from: beat, backwards: false) == note &&
      StrudelLines3.find("note", in: sample, from: beat, backwards: true) == note &&
      StrudelLines3.find("", in: sample, from: beat, backwards: true) == nil, "Literal search wraps both ways")

    var source = (0..<100).map { "// line \($0) · 音乐" }.joined(separator: "\n")
    let initial = source
    var saved = StrudelPosition3()
    let text = Binding(get: { source }, set: { source = $0 })

    func find(_ root: NSView) -> NSTextView? {
      if let editor = root as? NSTextView, editor.string == source { return editor }
      for child in root.subviews { if let editor = find(child) { return editor } }
      return nil
    }
    let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 740, height: 480),
      styleMask: [.titled, .resizable], backing: .buffered, defer: false)
    func settle() {
      window.contentView?.layoutSubtreeIfNeeded()
      RunLoop.current.run(until: Date().addingTimeInterval(0.18))
      window.contentView?.layoutSubtreeIfNeeded()
    }
    func open() throws -> NSTextView {
      // Like a freshly rendered workspace, read the latest session at construction.
      let position = Binding(get: { saved }, set: { saved = $0 })
      let host = NSHostingView(rootView: StrudelEditor3(text: text, position: position)
        .frame(width: 740, height: 480))
      window.contentView = host
      settle()
      guard let view = find(host) else { throw OpusError("No native source view") }
      return view
    }
    let editor = try open()
    guard let control = editor.delegate as? StrudelControl3 else { throw OpusError("No source delegate") }
    try require(!control.locate("101", byLine: true, backwards: false) &&
      control.locate("80", byLine: true, backwards: false), "Reject out-of-bounds line and navigate")
    settle()
    try require(control.locate("line 79", byLine: false, backwards: false), "Select search match")
    settle()
    let cursor = saved
    let data = try JSONEncoder().encode(cursor)
    let decoded = try JSONDecoder().decode(StrudelPosition3.self, from: data)
    try require(cursor == decoded && cursor.location == (initial as NSString).range(of: "line 79").location &&
      cursor.length == 7 && cursor.scrollY > 0 && control.line == 80 && control.column == 4,
      "Line, column, selection and scroll follow search")
    try require(control.marks.contains { $0.number == 80 } && control.marks.count < 100,
      "Gutter shows visible logical lines")
    window.contentView = nil
    settle()
    saved = decoded
    let reopened = try open()
    try require(reopened.selectedRange() == cursor.range(in: initial as NSString) &&
      abs(reopened.visibleRect.minY - cursor.scrollY) < 3 && source == initial,
      "Reopen without editing, retaining selection and viewport")
    guard let current = reopened.delegate as? StrudelControl3 else { throw OpusError("No source delegate") }
    window.makeFirstResponder(reopened)
    reopened.setMarkedText("pin", selectedRange: NSRange(location: 3, length: 0), replacementRange: reopened.selectedRange())
    settle()
    try require(reopened.hasMarkedText() && source == initial &&
      !current.locate("1", byLine: true, backwards: false) && saved == decoded,
      "Line navigation and cursor persistence wait for IME composition")
    reopened.insertText("拼", replacementRange: reopened.markedRange())
    settle()
    try require(!reopened.hasMarkedText() && source.contains("拼"), "Commit IME once")
    reopened.breakUndoCoalescing()
    reopened.undoManager?.undo()
    settle()
    try require(source == initial && reopened.string == initial, "Native undo restores source after navigation")
    window.contentView = nil
  }
}
