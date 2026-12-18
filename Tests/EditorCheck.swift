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
  static func rigLayouts() throws {
    let previous = StudioLanguage.shared.english
    defer { StudioLanguage.shared.english = previous }
    let desk = Desk3(vault: nil)
    desk.add(0)
    let rev = desk.revision, score = desk.score
    func render<V: View>(_ content: V, _ label: String, _ size: CGSize) throws {
      try autoreleasepool {
        let skin = StudioSkin.candy
        let host = NSHostingView(rootView: content.frame(width: size.width, height: size.height)
          .background(skin.panel).environment(\.studioSkin, skin)
          .environment(\.colorScheme, skin.scheme))
        let window = NSWindow(contentRect: CGRect(origin: .zero, size: size),
          styleMask: .borderless, backing: .buffered, defer: false)
        window.contentView = host
        host.layoutSubtreeIfNeeded()
        RunLoop.current.run(until: Date().addingTimeInterval(0.25))
        host.layoutSubtreeIfNeeded()
        guard let image = host.bitmapImageRepForCachingDisplay(in: host.bounds) else {
          throw Failure.invalid
        }
        host.cacheDisplay(in: host.bounds, to: image)
        guard let png = image.representation(using: .png, properties: [:]) else {
          throw Failure.invalid
        }
        try check(host.bounds.size == size && png.count > 4096, label + " renders at requested size")
        try png.write(to: URL(fileURLWithPath: label + ".png"))
      }
    }
    for (width, expected) in [(320, ToneLayout3.single), (599, .single), (600, .split),
      (867, .split), (868, .expanded)] {
      let layout = ToneLayout3(width: CGFloat(width))
      try check(layout == expected && (layout.tabs.isEmpty ||
        ToneLayout3.Page.allCases.allSatisfy { layout.tabs.contains(layout.visibleTab($0)) }),
        "Tone panel at \(width) pt always has a visible tab or all columns")
      StudioLanguage.shared.english = width.isMultiple(of: 2)
      try render(TonePanel3(d: desk) {}, "EditorTone-\(width)",
        CGSize(width: width, height: width == 867 ? 144 : 224))
    }
    try check(desk.revision == rev && desk.score == score, "Tone reflow preserves the project")
    typealias Viewport = BlueprintViewport3
    let dialRow = 3 * Viewport.dialWidth + 2 * Viewport.dialSpacing
    try check(Viewport.pedalSize.width - dialRow >= Viewport.jackSize &&
      Viewport.pedalSize.height - 2 * Viewport.switchSize >= Viewport.jackSize &&
      Viewport(zoom: 0.99).overview && !Viewport(zoom: 1).overview,
      "Editable jacks clear the dials, power and delete targets at minimum scale")
    let studio = Studio(restore: false)
    let size = CGSize(width: 655, height: 210)
    for count in [1, 5, 12] {
      let rig = GuitarRig(pedals: (0..<count).map { _ in Pedal(kind: .delay) })
      let nodes = Viewport.layout(rig, in: size)
      let boxes = nodes.map { Viewport.box($0.key, at: $0.value) }
      let camera = Viewport.fit(boxes, in: size)
      try check(boxes.count == count + 2 && boxes.allSatisfy { box in
        let a = camera.screen(box.origin)
        let b = camera.screen(CGPoint(x: box.maxX, y: box.maxY))
        return a.x >= 23.99 && a.y >= 23.99 && b.x <= size.width - 23.99 &&
          b.y <= size.height - 23.99
      }, "RIG-01 \(count) pedals and ports fit the short landscape canvas")
    }
    var chain = GuitarRig.parallel
    chain.positions["in"] = NodePoint(x: 16, y: 220)
    let saved = BlueprintBookmark3(pedals: chain.pedals.map(\.id), placed: chain.positions,
      layout: Viewport.layout(chain, in: size), size: size, camera: Viewport(zoom: 1.35, pan: CGPoint(x: 40, y: -95)),
      selected: chain.pedals[0].id.uuidString, focused: nil)
    let restored = try JSONDecoder().decode(BlueprintBookmark3.self, from: JSONEncoder().encode(saved))
    let before = chain
    let larger = CGSize(width: 1240, height: 570)
    let moved = restored.camera.resized(from: size, to: larger)
    let center = restored.camera.world(CGPoint(x: size.width / 2, y: size.height / 2))
    try check(restored.matches(chain) && restored.selected == saved.selected &&
      abs(moved.screen(center).x - larger.width / 2) < 0.001 &&
      abs(moved.screen(center).y - larger.height / 2) < 0.001 &&
      Viewport.layout(chain, in: size) == Viewport.layout(chain, in: larger),
      "RIG-01 reopens and resizes a manually placed parallel chain without moving its center")
    chain.positions["in"]?.x += 50
    try check(!restored.matches(chain) && !restored.matches(.crunch),
      "A different layout or chain cannot inherit an unrelated camera")
    studio.song.rig = before
    for (width, height) in [(320, 540), (667, 318), (1280, 690)] {
      studio.enMode = width != 667
      try render(Blueprint(s: studio), "EditorRig-\(width)", CGSize(width: width, height: height))
    }
    try check(studio.song.rig == before, "Blueprint layout leaves graph and positions unchanged")
  }
  static func panelLayouts() throws {
    let previous = StudioLanguage.shared.english
    defer { StudioLanguage.shared.english = previous }
    let desk = Desk3(vault: nil)
    let rev = desk.revision
    let song = desk.score
    let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
    var text = Strudel3.example
    let binding = Binding(get: { text }, set: { text = $0 })
    for (width, height, lang, skin) in [
      (390.0, 580.0, true, StudioSkin.candy), (390.0, 580.0, false, .candy),
      (718.0, 500.0, true, .candyBlue),
      (667.0, 302.0, true, .candy), (844.0, 315.0, false, .candyGreen),
      (1536.0, 580.0, true, .candyPink), (393.0, 770.0, true, .candy),
    ] {
      StudioLanguage.shared.english = lang
      try check(
        StrudelPanel3.cycleLabel(1) == (lang ? "1 cycle" : "1 周期")
          && StrudelPanel3.cycleLabel(64) == (lang ? "64 cycles" : "64 周期"),
        "cycle labels in the active language")
      let host = NSHostingView(
        rootView: StrudelPanel3(d: desk, code: binding)
          .padding(16).frame(width: width, height: height).background(skin.panel)
          .environment(\.studioSkin, skin).environment(\.colorScheme, skin.scheme).fontDesign(
            .rounded))
      let window = NSWindow(
        contentRect: NSRect(x: 0, y: 0, width: width, height: height),
        styleMask: [.titled, .resizable], backing: .buffered, defer: false)
      window.contentView = host
      window.appearance = NSAppearance(named: skin.isLight ? .aqua : .darkAqua)
      RunLoop.current.run(until: Date().addingTimeInterval(0.6))
      host.layoutSubtreeIfNeeded()
      func find(_ view: NSView) -> NSTextView? {
        if let e = view as? NSTextView, e.string == text { return e }
        for child in view.subviews { if let e = find(child) { return e } }
        return nil
      }
      guard let editor = find(host) else { throw Failure.invalid }
      window.makeFirstResponder(editor)
      let token = (text as NSString).range(of: "piano")
      editor.setSelectedRange(NSRange(location: token.location, length: 0))
      RunLoop.current.run(until: Date().addingTimeInterval(0.3))
      host.layoutSubtreeIfNeeded()
      guard text == Strudel3.example, rev == desk.revision, song == desk.score,
        let image = host.bitmapImageRepForCachingDisplay(in: host.bounds)
      else { throw Failure.invalid }
      host.cacheDisplay(in: host.bounds, to: image)
      let id = "EditorPanel-\(Int(width))-\(lang ? "en":"zh")"
      try image.representation(using: .png, properties: [:])?.write(
        to: root.appendingPathComponent(id + ".png"))
      let frame = editor.convert(editor.visibleRect, to: host)
      let size = CGSize(width: width - 32, height: height - 32)
      let rail = StrudelPanel3.sidebar(size)
      let expected = width >= 1000 || (height < 400 && width >= 600)
      try check((rail != nil) == expected, id + " appropriate inspector placement")
      let usable = size.width - (rail ?? 0)
      if let rail {
        try check(
          frame.maxX < width - rail && frame.height > height * 0.45, id + " separate code and tools"
        )
      }
      try check(
        host.bounds.contains(frame) && frame.width > usable * 0.75 && frame.height >= 90
          && editor.selectedRange().location == token.location,
        id + " editor and selection remain visible")
    }
  }
  static func main() throws {
    let app = NSApplication.shared
    try rigLayouts()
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
      Set(StrudelGuide3.voices).count == 31 && Set(StrudelGuide3.kits).count == 11,
      "bounded voice and drum vocabulary")
    try check(
      suggestions(#"note("d4 |")"#).contains("{d4 e4 f4, a4 b4}%4")
        && suggestions(#"note("d4").s("gu|")"#).contains("guqin")
        && suggestions(#"note("{d4 e4 f4, a4 b4}%|")"#).contains("4")
        && suggestions(#"s("bd!|")"#).contains("3")
        && suggestions("stack(note(60).slow(2)).fa|") == ["fast"]
        && suggestions("stack(note(60)).fast(2).|").isEmpty, "polymeter, new voices and stack speed")
    for voice in StrudelGuide3.voices {
      let pitch = voice == "gm_timpani" || voice == "gm_tuba" ? 48 : 62
      let input = "note(\(pitch)).s(\"\(voice)\")"
      let project = try Strudel3.read(Data(input.utf8), cycles: 1)
      try check(project.parts.first?.notes.first?.pitch == pitch, "import completion " + voice)
    }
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
    let take = try StrudelTake3.build(
      Strudel3.example, in: base, revision: revision, bar: 1, cycles: 1)
    try check(
      desk.score == base && desk.revision == revision && take.start == 3 && take.duration == 2
        && take.audio.starts(with: Data("RIFF".utf8))
        && take.project.parts.count == base.parts.count + 2, "non-destructive cross-bar 3/4 preview"
    )
    desk.install(take.project)
    try check(
      desk.revision != take.revision && desk.score.strudelOriginal != nil, "stale take invalidation"
    )
    desk.history(false)
    try check(
      desk.score == base && desk.score.strudelOriginal == nil,
      "single undo restores previous score and source")
    try panelLayouts()
    _ = app
  }
}
