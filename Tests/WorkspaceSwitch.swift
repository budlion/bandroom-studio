import AppKit
import SwiftUI
import QuartzCore

/// Arrival gaps on the UI thread include busy turns. These are diagnostic
/// samples, not a count of frames presented by the compositor.
@MainActor private final class FrameProbe3: NSObject {
  private var times = [CFTimeInterval]()
  private var link: CADisplayLink?
  func start(_ view: NSView) {
    let clock = view.displayLink(target: self, selector: #selector(tick))
    link = clock
    clock.add(to: .main, forMode: .common)
  }
  @objc private func tick(_ link: CADisplayLink) {
    times.append(CACurrentMediaTime())
  }
  func report() {
    link?.invalidate()
    link = nil
    let gaps = zip(times.dropFirst(), times).map { ($0.0 - $0.1) * 1000 }.sorted()
    guard !gaps.isEmpty else { print("No display callbacks, timing unavailable"); return }
    func percentile(_ p: Double) -> String {
      String(format: "%.2f", gaps[Int(Double(gaps.count - 1) * p)])
    }
    let stalls = gaps.filter { $0 > 50 }.count
    print("UI callback gaps (ms) n=\(gaps.count) p50=\(percentile(0.5)) p95=\(percentile(0.95)) p99=\(percentile(0.99)) max=\(percentile(1)) over50=\(stalls)")
  }
}

/// Run separately from the headless gate. Commands depend on the key window.
@MainActor enum SwitchCheck {
  private static var started = false
  static func inspect(_ studio: Studio) {
    guard !started else { return }
    started = true
    studio.enMode = true
    guard let window = NSApp.windows.first(where: { $0.title == "Bandroom" }) else { exit(2) }
    NSApp.setActivationPolicy(.regular)
    NSApp.activate()
    window.makeKeyAndOrderFront(nil)
    window.makeMain()
    Task { @MainActor in
      await settle(950)
      guard let menu = NSApp.mainMenu, let desk = studio.desk, let view = window.contentView,
        let tools = menu.items.first(where: { $0.title == "Studio" })?.submenu
      else { exit(3) }
      // A plain NSWindow can pass even when a SwiftUI Window scene restores its
      // default opaque material. Exercise both desks and the original title.
      @MainActor func checkTitle(_ skin: StudioSkin, _ whereShown: String) {
        let titles = window.titlebarAccessoryViewControllers.compactMap { $0 as? StudioTitle3 }
        require(window.title == "Bandroom" && window.titleVisibility == .hidden && window.titlebarAppearsTransparent
          && window.backgroundColor.usingColorSpace(.sRGB) == NSColor(skin.base).usingColorSpace(.sRGB)
          && titles.count == 1 && titles[0].view.window === window
          && titles[0].label.textColor?.usingColorSpace(.sRGB) == NSColor(skin.titleInk).usingColorSpace(.sRGB),
          "Window title and background " + whereShown)
      }
      let prefs = UserDefaults.standard
      let initial = prefs.string(forKey: StudioSkin.key).flatMap(StudioSkin.init(rawValue:)) ?? .initial
      checkTitle(initial, "on launch")
      var timestamps: [CFTimeInterval] = []
      let clock = NSHostingView(rootView: BlueprintDisplay3 { timestamps.append($0) })
      clock.frame = NSRect(x: 0, y: 0, width: 8, height: 8)
      view.addSubview(clock)
      await settle(320)
      require(timestamps.count >= 2 && timestamps.last! > timestamps.first!, "Blueprint view receives display ticks")
      clock.removeFromSuperview()
      await settle(120)
      let detached = timestamps.count
      await settle(120)
      require(timestamps.count == detached, "Blueprint ticks pause offscreen")
      refresh(tools)
      guard let editors = tools.items.first(where: { $0.title == "Editors" })?.submenu,
        let mixer = editors.items.firstIndex(where: { $0.title == "Mixer" })
      else { exit(4) }
      refresh(editors)
      guard let directory = tools.items.firstIndex(where: { $0.keyEquivalent == "k" }) else { exit(8) }
      let startSize = window.frame
      window.setContentSize(CGSize(width: 936, height: 560))
      tools.performActionForItem(at: directory)
      await settle(610)
      require(desk.sheet == .tools && window.sheets.isEmpty, "Directory stays in the active window")
      guard let scroll = directoryScroll(view), let content = scroll.documentView else {
        print("Missing scroll view"); exit(9)
      }
      guard let rail = directoryBar(view) else { print("Missing directory scrollbar"); exit(17) }
      require(!rail.isHidden && rail.frame.width > 0 && rail.rect(for: .knob).height > 0 &&
        rail.knobProportion > 0 && rail.knobProportion < 1, "Overflowing tools have a visible native scrollbar")
      let start = scroll.contentView.bounds.minY
      rail.doubleValue = 1
      require(rail.sendAction(rail.action, to: rail.target), "Native scrollbar dispatch")
      await settle(300)
      let end = scroll.contentView.bounds.maxY
      require(scroll.contentView.bounds.minY != start && abs(end - content.frame.height) < 2 &&
        rail.doubleValue > 0.99, "Scrollbar reaches the last row")
      scroll.contentView.scroll(to: .zero)
      scroll.reflectScrolledClipView(scroll.contentView)
      await settle(250)
      require(rail.doubleValue < 0.01, "Wheel or trackpad scroll updates thumb")
      if let search = searchField(view) { window.makeFirstResponder(search) }
      refresh(tools)
      refresh(editors)
      require(editors.items[mixer].isEnabled, "Mixer enabled during tool search")
      editors.performActionForItem(at: mixer)
      await settle(400)
      require(desk.sheet == nil && desk.tab == 2, "Menu routes from the open directory")
      for (index,item) in editors.items.enumerated() {
        refresh(editors)
        guard item.isEnabled else {exit(10)}
        editors.performActionForItem(at:index)
        await settle(150)
        require(desk.tab == index, "Menu activates editor " + item.title)
      }
      refresh(tools)
      tools.performActionForItem(at:directory)
      await settle(320)
      refresh(tools)
      guard let advanced = tools.items.first(where: { $0.title == "Advanced" })?.submenu else { exit(11) }
      refresh(advanced)
      let ids: [Sheet3] = [.strudel, .script, .assistant]
      require(advanced.items.count == ids.count, "Three advanced menu items")
      for (index,sheet) in ids.enumerated() {
        refresh(tools)
        refresh(advanced)
        advanced.performActionForItem(at:index)
        await settle(570)
        require(desk.sheet == sheet, "Open advanced destination " + sheet.rawValue)
        desk.sheet = nil
        await settle(550)
      }
      window.setFrame(startSize, display: true)
      refresh(tools)
      refresh(editors)
      editors.performActionForItem(at:mixer)
      await settle(350)
      let score = desk.score, revision = desk.revision, focus = desk.focus
      require(desk.tab == 2, "Menu selected Mixer")
      @MainActor func toggle() async {
        refresh(tools)
        if let advanced = tools.items.first(where: { $0.title == "Advanced" })?.submenu { refresh(advanced) }
        let event = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [.command, .shift],
          timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
          context: nil, characters: "J", charactersIgnoringModifiers: "j", isARepeat: false, keyCode: 38)!
        guard menu.performKeyEquivalent(with: event) else { print("Missing keyboard command"); exit(5) }
        await settle(360)
      }
      await toggle()
      refresh(tools)
      require(desk.sheet == .strudel && desk.modal &&
        tools.items.first(where: { $0.keyEquivalent == "k" })?.isEnabled == false,
        "IDE protects the arrangement")
      guard let code = editor(view) else { exit(6) }
      window.makeFirstResponder(code)
      code.insertText("// switching\n", replacementRange: NSRange(location: 0, length: 0))
      await settle(250)
      let text = code.string
      require(text.hasPrefix("// switching"), "Native edit")
      let probe = FrameProbe3()
      probe.start(view)
      for round in 1...20 {
        await toggle()
        require(desk.sheet == nil && desk.tab == 2, "Return to mixer \(round)")
        await toggle()
        require(desk.sheet == .strudel && editor(view)?.string == text &&
          desk.focus == focus && desk.score == score && desk.revision == revision, "Same draft and score \(round)")
      }
      probe.report()
      await toggle()
      window.setContentSize(CGSize(width: 710, height: 515))
      await settle(350)
      let before = window.frame
      await toggle()
      require(window.frame.width > before.width && window.frame.height > before.height,
        "Small window expands")
      await toggle()
      require(window.frame == before, "Return restores window")
      require(desk.sheet == nil && desk.score == score && desk.revision == revision, "No edit or extra track")
      @MainActor func historyKey(_ forward: Bool) async {
        guard let editMenu = menu.items.first(where: { $0.title == "Edit" || $0.title == "编辑" })?.submenu else { exit(12) }
        refresh(editMenu)
        // Derive characters and shifted characters from the current key layout.
        // Hand-built events can claim a shortcut while invoking the wrong item.
        let key = CGEvent(keyboardEventSource: nil, virtualKey: 6, keyDown: true)!
        key.flags = forward ? [.maskCommand,.maskShift] : .maskCommand
        let event = NSEvent(cgEvent: key)!
        require(menu.performKeyEquivalent(with: event), forward ? "Native redo command" : "Native undo command")
        await settle(380)
      }
      desk.add(0)
      let withTrack = desk.score
      await settle(450)
      require(withTrack != score, "Create a track for menu tests")
      await historyKey(false)
      require(desk.score == score && desk.canRedo, "Command Z restores the score")
      await historyKey(true)
      require(desk.score == withTrack, "Shift Command Z restores the same IDs")
      await historyKey(false)
      require(desk.score == score, "No residual menu edits")
      guard let editMenu = menu.items.first(where: { $0.title == "Edit" || $0.title == "编辑" })?.submenu else { exit(12) }
      for forward in [true, false] {
        refresh(editMenu)
        let title = forward ? desk.redoTitle : desk.undoTitle
        guard let i = editMenu.items.firstIndex(where: { $0.title == title && $0.isEnabled }) else { exit(13) }
        editMenu.performActionForItem(at: i)
        await settle(310)
        require(desk.score == (forward ? withTrack : score), "Edit menu click " + title)
      }
      // Exercise the other focused window state by entering through the actual menu.
      refresh(tools)
      guard let instruments = tools.items.firstIndex(where: { $0.title == "Play instruments" }) else { exit(14) }
      tools.performActionForItem(at: instruments)
      await settle(650)
      require(!studio.producing, "Instruments enters performance")
      prefs.set(StudioSkin.sky.rawValue, forKey: StudioSkin.key)
      await settle(500)
      checkTitle(.sky, "on Stage")
      prefs.set(initial.rawValue, forKey: StudioSkin.key)
      await settle(500)
      refresh(tools)
      guard let stageEditors = tools.items.first(where: { $0.title == "Editors" })?.submenu else { exit(15) }
      refresh(stageEditors)
      guard let notes = stageEditors.items.firstIndex(where: { $0.title == "Notes" && $0.isEnabled }) else { exit(16) }
      stageEditors.performActionForItem(at: notes)
      await settle(760)
      checkTitle(initial, "on return to Studio")
      require(studio.producing && desk.tab == 0 && desk.sheet == nil && desk.score == score,
        "Menu hands off from performance to the requested editor")
      exit(0)
    }
  }

  private static func refresh(_ menu: NSMenu) {
    menu.delegate?.menuNeedsUpdate?(menu)
    menu.update()
  }
  private static func directoryBar(_ root: NSView) -> NSScroller? {
    if let v = root as? NSScroller, v.accessibilityIdentifier() == "tools.scrollbar" { return v }
    for child in root.subviews { if let v = directoryBar(child) { return v } }
    return nil
  }
  private static func directoryScroll(_ root: NSView) -> NSScrollView? {
    if let v = root as? NSScrollView, v.accessibilityIdentifier() == "tools.scroll" { return v }
    for child in root.subviews { if let v = directoryScroll(child) { return v } }
    return nil
  }
  private static func searchField(_ root: NSView) -> NSTextField? {
    if let field = root as? NSTextField, field.isEditable { return field }
    for child in root.subviews { if let field = searchField(child) { return field } }
    return nil
  }
  private static func editor(_ root: NSView) -> NSTextView? {
    if let text = root as? NSTextView, text.isEditable, text.string.contains("stack(") { return text }
    for child in root.subviews { if let v = editor(child) { return v } }
    return nil
  }
  private static func settle(_ ms: UInt64) async {
    try? await Task.sleep(nanoseconds: ms * 1_000_000)
  }
  private static func require(_ value: Bool, _ message: String) {
    print(value ? "PASS" : "FAIL", message)
    fflush(stdout)
    if !value { exit(1) }
  }
}
