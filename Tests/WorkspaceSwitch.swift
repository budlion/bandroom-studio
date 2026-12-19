import AppKit

/// Run separately from the headless gate. Commands depend on the key window.
@MainActor enum SwitchCheck {
  private static var started = false
  static func inspect(_ studio: Studio) {
    guard !started else { return }
    started = true
    studio.enMode = true
    guard let window = NSApp.windows.first(where: { $0.title == "Bandroom" }) else { exit(2) }
    NSApp.setActivationPolicy(.regular)
    NSApp.activate(ignoringOtherApps: true)
    window.makeKeyAndOrderFront(nil)
    window.makeMain()
    Task { @MainActor in
      await settle(950)
      guard let menu = NSApp.mainMenu, let desk = studio.desk, let view = window.contentView,
        let tools = menu.items.first(where: { $0.title == "Studio" })?.submenu
      else { exit(3) }
      refresh(tools)
      guard let editors = tools.items.first(where: { $0.title == "Editors" })?.submenu,
        let mixer = editors.items.firstIndex(where: { $0.title == "Mixer" })
      else { exit(4) }
      refresh(editors)
      editors.performActionForItem(at: mixer)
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
      for round in 1...20 {
        await toggle()
        require(desk.sheet == nil && desk.tab == 2, "Return to mixer \(round)")
        await toggle()
        require(desk.sheet == .strudel && editor(view)?.string == text &&
          desk.focus == focus && desk.score == score && desk.revision == revision, "Same draft and score \(round)")
      }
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
      exit(0)
    }
  }

  private static func refresh(_ menu: NSMenu) {
    menu.delegate?.menuNeedsUpdate?(menu)
    menu.update()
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
