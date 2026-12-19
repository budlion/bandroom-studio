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
  static func compareRigs() throws {
    let desk = Desk3(vault: nil)
    var score = Opus()
    score.bars = Array(repeating: Bar3(n: 2, bpm: 240, endBPM: 240), count: 6)
    score.bars[2].endBPM = 180
    let guitar = Part3(name: "Guitar", instrument: 1,
      notes: [Tone3(pitch: 57, start: 2, duration: 3), Tone3(pitch: 61, start: 6, duration: 2)])
    let samples = (0..<22050).map { Float(sin(Double($0) * 0.035) * 0.15) }
    let dry = try Bounce3(left: samples, right: samples, lufs: -20, peakDB: -14)
      .wav(rate: 44100, bits: 24)
    var audio = Part3(name: "Dry recording", instrument: 4)
    audio.clips = [Clip3(name: "Fixture", audio: dry, start: 2, duration: 0.5)]
    score.parts = [guitar, audio]
    let previous = RigCue3(beat: 0, rig: GuitarRig(source: .nylon))
    score.parts[0].rigCues = [previous]
    desk.install(score)
    desk.seek(2)
    let rev = desk.revision
    func request(track: UUID = guitar.id, first: Int = 1, a: Int = 2, b: Int = 4) -> RigRequest3 {
      RigRequest3(revision: rev, track: track, cursor: 2, first: first, a: a, b: b)
    }
    let scope = request()
    var rendered = try scope.render(score)
    let seconds = score.clock.times[5] - score.clock.times[1]
    try check(rendered.clips.count == 3 &&
      rendered.clips.allSatisfy { abs($0.seconds - seconds) < 1.0 / 44100 &&
        $0.wav.starts(with: Data("RIFF".utf8)) && $0.gain > 0 && $0.gain <= 1 } &&
      rendered.clips[1].wav != rendered.clips[2].wav &&
      desk.revision == rev && desk.score == score,
      "AUD-01 four bars follow a tempo ramp in three complete, uncommitted mixes")
    let version = rendered.projects[1]
    let cues = version.parts[0].rigCues
    try check(cues.map(\.beat) == [0, 2, 10] && cues[1].rig.source == .nylon &&
      cues[2].rig == previous.rig && version.parts[0].notes == guitar.notes &&
      version.parts[1] == audio && version.master == score.master,
      "Rig scenes preserve instrument source, accompaniment and original material")
    let levels = rendered.clips.map { $0.lufs + 20 * log10(Double($0.gain)) }
    try check(levels.allSatisfy { abs($0 - levels[0]) <= 0.5 },
      "Audition gains bring all three mixes within 0.5 LU")
    let direct = GuitarRig.presets.count - 1
    let audioRequest = request(track: audio.id, a: direct)
    var recorded = try audioRequest.render(score)
    recorded.finished(1, successfully: true)
    try check(recorded.clips[1].blocked != nil && !recorded.canKeep(1, for: audioRequest) &&
      recorded.clips[2].blocked == nil && recorded.projects.allSatisfy {
        $0.parts[1].clips == audio.clips && $0.parts[0] == score.parts[0]
      }, "Recorded bytes survive both alternatives and unchanged audio cannot be kept")
    let finalPhrase = try request(first: 3).projects(score)
    try check(finalPhrase[1].parts[0].rigCues.map(\.beat) == [0, 6],
      "A phrase ending with the song adds no out-of-range restore cue")
    var boundary = score
    let following = RigCue3(beat: 10, rig: .crunch)
    boundary.parts[0].rigCues.append(following)
    let retained = try scope.projects(boundary)
    try check(retained[1].parts[0].rigCues.last == following &&
      retained[1].parts[0].rigCues.count == 3,
      "An existing scene immediately after the phrase wins")
    for beat in [2.0, 8.5] {
      var conflict = score
      conflict.parts[0].rigCues.append(RigCue3(beat: beat, rig: .crunch))
      try check((try? scope.projects(conflict)) == nil, "Never overwrite a scene at beat \(beat)")
    }
    var silent = score
    silent.parts[1].solo = true
    try check((try? scope.projects(silent)) == nil &&
      (try? request(first: 5).projects(score)) == nil && (try? request(a: 4).projects(score)) == nil,
      "Solo exclusions, empty bars and duplicate presets are rejected")
    silent = score
    silent.parts[0].au = "Untrusted"
    try check((try? scope.render(silent)) == nil, "Reject Audio Units before opening them")
    rendered.finished(1, successfully: false)
    try check((try? rendered.apply(1, for: scope, to: desk)) == nil,
      "Interrupted playback cannot commit")
    rendered.finished(1, successfully: true)
    desk.focus = audio.id
    try check((try? rendered.apply(1, for: scope, to: desk)) == nil,
      "A change of track invalidates adoption")
    desk.focus = guitar.id
    desk.seek(3)
    try check((try? rendered.apply(1, for: scope, to: desk)) == nil,
      "Moving the cursor prevents adoption of the old selection")
    desk.seek(2)
    try check((try? rendered.apply(1, for: request(a: 3), to: desk)) == nil &&
      (try? rendered.apply(2, for: scope, to: desk)) == nil &&
      (try? rendered.apply(1, for: request(first: 0), to: desk)) == nil && desk.score == score,
      "Only the exact preset and phrase heard in full can be adopted")
    try rendered.apply(1, for: scope, to: desk)
    try check(desk.score == version && desk.revision != rev,
      "Apply only the selected version without preview gain")
    desk.history(false)
    try check(desk.score == score && (try? rendered.apply(1, for: scope, to: desk)) == nil,
      "One undo restores the score and rejects the stale comparison")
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
    let dir = URL.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: dir) }
    StudioLanguage.shared.english = false
    let files = StrudelDrafts3(directory: dir)
    files.load(desk.score, bar: 0)
    for (w,h) in [(1380,900),(1024,768),(834,1194),(390,700),(667,320)] {
      let size = CGSize(width: w, height: h)
      let layout = StrudelLayout3(size: size)
      StudioLanguage.shared.english = w == 1024 || w == 390
      try check(layout.projectRail == (w == 1380) && layout.inspector == (w >= 1024)
        && layout.short == (h == 320), "IDE rails adapt to window and software keyboard")
      try render(StrudelPanel3(d: desk, code: Binding(get: { files.text }, set: { files.text = $0 }),
        workspace: files, leave: {}), "EditorIDE-\(w)", size)
    }
    for english in [true, false] {
      StudioLanguage.shared.english = english
      files.rename(english ? "Piano and drums" : "钢琴与鼓")
      let melody = """
        // D major · 4 bars
        stack(
          note("<[d4 f#4 a4 f#4] [a3 c#4 e4 c#4] [b3 d4 f#4 d4] [f#3 a3 c#4 a3]>")
            .s("piano").velocity(0.62),

          note("<d3 a2 b2 f#2>")
            .s("gm_cello").velocity(0.54),

          note("<[f#5 ~ e5] [e5 d5] [d5 ~ c#5] [c#5 b4]>")
            .s("pipa").velocity(0.72)
        )
        """
      let test = try Strudel3.read(Data(melody.utf8), cycles: 4)
      try check(test.parts.count == 3, "Three-part workspace fixture compiles")
      files.add(melody, name: english ? "Canon · Pipa" : "卡农 · 琵琶", cycles: 4)
      try render(StrudelPanel3(d: desk, code: Binding(get: { files.text }, set: { files.text = $0 }),
        workspace: files, leave: {}), english ? "EditorIDE-English" : "EditorIDE-Chinese",
        CGSize(width: 1440, height: 840))
      files.remove()
    }
    let listed = ToolGroup3.allCases.flatMap(\.items)
    try check(listed.count == StudioTool3.allCases.count && Set(listed) == Set(StudioTool3.allCases),
      "Every Studio directory command appears in exactly one group")
    try check(StudioTool3.editors == [.notes, .automation, .mixer, .meter, .audio, .tone, .space, .master],
      "Editor order matches all eight production panels")
    try check(ToolGroup3.advanced.matches("", expanded: false).isEmpty &&
      ToolGroup3.advanced.matches("", expanded: true) == [.strudel, .script, .arrange],
      "Advanced actions are collapsed until requested")
    for english in [false, true] {
      StudioLanguage.shared.english = english
      try check(StudioTool3.editors.allSatisfy { !$0.tip.isEmpty } &&
        listed.allSatisfy { !$0.title.isEmpty && !$0.icon.isEmpty && $0.matches($0.title) },
        "Localized titles, editor tips and search round trip")
      for (query, tool) in [("StruDEL", StudioTool3.strudel), ("混响", .space), ("AI", .arrange),
                             ("MIDI", .record), ("voice", .tone), ("声卡", .master), ("导出", .export)] {
        try check(ToolGroup3.allCases.flatMap { $0.matches(query, expanded: false) }.contains(tool),
          "Bilingual discovery including collapsed items " + query)
      }
    }
    try check(StudioTool3.take.unavailable(instrument: 1, hasTake: false) != nil &&
      StudioTool3.take.unavailable(instrument: 1, hasTake: true) == nil &&
      StudioTool3.compare.unavailable(instrument: 0, hasTake: false) != nil &&
      [1, 4].allSatisfy { StudioTool3.compare.unavailable(instrument: $0, hasTake: false) == nil },
      "Unavailable tools stay visible with an explanation")
    let state = Studio(restore: false)
    state.desk = desk
    let surface = StudioView3(s: state, d: desk)
    let index = desk.tab
    surface.openDirectory()
    try check(desk.sheet == .tools && surface.menuTarget != nil, "Directory remains reachable from native commands")
    surface.perform(.duplicate)
    try check(desk.score == score, "A background menu cannot edit behind a modal")
    surface.menuTarget?.open(.mixer)
    try check(desk.sheet == nil && desk.tab == 2, "Native command closes directory and enters mixer")
    surface.openDirectory()
    surface.menuTarget?.open(.script)
    try check(desk.sheet == .script && surface.menuTarget == nil, "Advanced commands open only one editor")
    desk.sheet = nil
    for (i, tool) in StudioTool3.editors.enumerated() {
      surface.perform(.tool(tool))
      try check(desk.tab == i, "Directory selects panel " + tool.rawValue)
    }
    desk.tab = index
    for (tool, sheet) in [(StudioTool3.arrange, Sheet3.assistant), (.script, .script), (.learn, .learn)] {
      surface.perform(.tool(tool))
      try check(desk.sheet == sheet, "Open explicitly requested " + tool.rawValue)
      desk.sheet = nil
    }
    try check(desk.score == score && desk.revision == rev, "Navigation leaves score and revision untouched")
    for (width, height) in [(365, 660), (640, 750), (720, 520)] {
      state.enMode = width != 640
      try render(ToolDirectory3(d: desk, hasTake: false) { _ in },
        "EditorDirectory-\(width)", CGSize(width: width, height: height))
    }
    state.enMode = false
    for advanced in [false, true] {
      try render(ToolDirectory3(d: desk, hasTake: false, select: { _ in }, advanced: advanced),
        advanced ? "EditorDirectory-Advanced" : "EditorDirectory-920", CGSize(width: 920, height: 760))
    }
    try check(ToolGroup3.allCases.flatMap { $0.matches("进阶", expanded: false) } == [.strudel,.script,.arrange],
      "Advanced is reachable from the pinned header and bilingual search")
    state.enMode = true
    try render(StudioPreferences3(s: state), "EditorPreferences", CGSize(width: 464, height: 520))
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
    desk.add(1)
    for (width, height) in [(320, 540), (550, 440)] {
      StudioLanguage.shared.english = width == 320
      try render(RigCompare3(d: desk), "EditorCompare-\(width)", CGSize(width: width, height: height))
    }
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
    try ArchitectureCheck.run()
    try CommandHistoryCheck.run()
    try StageHistoryCheck.run()
    try NativeCodeCheck.run()
    try LinkedPatternCheck.run()
    try StrudelDraftCheck.run()
    try rigLayouts()
    try compareRigs()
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
    let fresh = try StrudelTake3.build(Strudel3.example, in: base, revision: desk.revision, bar: 1, cycles: 1)
    try fresh.install(on: desk, text: Strudel3.example, bar: 1, cycles: 1)
    let linked = desk.score
    let edit = Strudel3.example.replacingOccurrences(of: "d4", with: "e4")
    let update = try StrudelTake3.build(edit, in: linked, revision: desk.revision, bar: 1, cycles: 1, replacing: true)
    try check(update.isUpdate && update.affected.count == 2 && update.audio.starts(with: Data("RIFF".utf8)),
      "update previews an isolated pattern without adding tracks")
    do {
      try update.install(on: desk, text: Strudel3.example, bar: 1, cycles: 1)
      throw Failure.invalid
    } catch is OpusError {}
    try check(desk.score == linked, "stale source cannot apply")
    try update.install(on: desk, text: edit, bar: 1, cycles: 1)
    try check(desk.score != linked && desk.score.parts.map(\.id) == linked.parts.map(\.id),
      "apply updates in place")
    desk.history(false)
    try check(desk.score == linked, "one undo restores the linked pattern, notes and source")
    do {
      try update.install(on: desk, text: edit, bar: 1, cycles: 1)
      throw Failure.invalid
    } catch is OpusError {}
    try check(desk.score == linked, "stale project revision cannot apply after undo")
    try panelLayouts()
    _ = app
  }
}
