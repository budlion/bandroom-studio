import SwiftUI

/// Only the focused, unblocked production desk can handle Studio commands.
/// The directory and menu share a destination. File pickers and editing dialogs block both.
struct StudioMenuTarget3 {
  let directory: () -> Void
  let open: (StudioTool3) -> Void
}

private struct StudioMenuKey3: FocusedValueKey { typealias Value = StudioMenuTarget3 }
private struct ArrangementKey3: FocusedValueKey { typealias Value = () -> Void }
extension FocusedValues {
  var returnToArrangement3: (() -> Void)? {
    get { self[ArrangementKey3.self] }
    set { self[ArrangementKey3.self] = newValue }
  }
  var studioMenu3: StudioMenuTarget3? {
    get { self[StudioMenuKey3.self] }
    set { self[StudioMenuKey3.self] = newValue }
  }
}

struct StudioMenus3: SwiftUI.Commands {
  @FocusedValue(\.studioMenu3) private var target
  @FocusedValue(\.returnToArrangement3) private var back
  var body: some SwiftUI.Commands {
    CommandMenu(tr("制作台", "Studio")) {
      Button(tr("全部工具", "All tools") + "…") { target?.directory() }
        .keyboardShortcut("k", modifiers: .command).disabled(target == nil)
      if let back {
        Button(tr("返回编曲", "Return to arrangement"), action: back)
          .keyboardShortcut("j", modifiers: [.command, .shift])
      }
      Group {
        entry(.learn)
        entry(.instruments)
        entry(.record)
        entry(.loop)
        Divider()
        Menu(tr("编辑器", "Editors")) {
          ForEach(StudioTool3.editors, id: \.self) { entry($0) }
        }
        entry(.blueprint)
        entry(.units)
        entry(.importAudio)
        entry(.versions)
        Divider()
        Menu(ToolGroup3.advanced.title) {
          ForEach(ToolGroup3.advanced.items, id: \.self) { tool in
            if tool == .strudel && back == nil {
              entry(tool).keyboardShortcut("j", modifiers: [.command, .shift])
            } else { entry(tool) }
          }
        }
      }.disabled(target == nil)
    }
  }
  private func entry(_ tool: StudioTool3) -> some View {
    Button(tool.title) { target?.open(tool) }
  }
}

extension StudioView3 {
  var menuTarget: StudioMenuTarget3? {
    guard canNavigate || directoryActive else { return nil }
    return StudioMenuTarget3(directory: openDirectory, open: { chooseTool(.tool($0)) })
  }
  private var directoryActive: Bool {
    navigationReady && d.sheet == .tools
  }
  func openDirectory() {
    if directoryActive { d.sheet = nil } else if canNavigate { d.sheet = .tools }
  }
  func chooseTool(_ request: StudioRequest3) {
    if directoryActive { d.sheet = nil }
    perform(request)
  }
  func directoryButton(compact: Bool) -> some View {
    let name = s.l("全部工具", "All tools")
    return HStack(spacing: 4) {
      if patternProject == d.score.id || d.score.strudelOriginal != nil {
        pad(compact ? "" : "Strudel", "chevron.left.forwardslash.chevron.right", false, 33) {
          perform(.tool(.strudel))
        }.accessibilityIdentifier("studio.strudel").accessibilityLabel(StudioTool3.strudel.title)
          .help(s.l("切换到 Strudel 工作区 ⇧⌘J", "Switch to Strudel ⇧⌘J"))
      }
      Button(action: openDirectory) {
        face(compact || patternProject == d.score.id || d.score.strudelOriginal != nil ? "" : name,
          "square.grid.2x2", false, 33)
          .frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
      }.buttonStyle(StudioPress3())
        .accessibilityLabel(name).accessibilityIdentifier("studio.tools")
        .help(s.l("搜索全部工具 ⌘K", "Search all tools ⌘K"))
    }
  }
  func perform(_ request: StudioRequest3) {
    guard canNavigate else { return }
    switch request {
    case .project(let action):
      if action == .rename { editName(1); return }
      d.attempt {
        let next: Opus
        switch action {
        case .blank: next = Opus()
        case .copyStage: next = Opus.from(s.song)
        case .jiangyue: next = try Opus.demo()
        case .canon: next = Opus.from(.canon())
        case .jade: next = Opus.from(try .jade())
        case .rename: return
        }
        d.save(version: true)
        d.install(next)
      }
    case .add(let instrument):
      d.add(instrument)
      selectEditor(instrument == 4 ? 4 : 0)
    case .rename: editName(2)
    case .duplicate: d.append(d.part.duplicate())
    case .remove: if d.score.parts.count > 1 { pendingDelete = true }
    case .up: if d.index > 0 { d.update { $0.parts.swapAt(d.index, d.index - 1) } }
    case .down: if d.index + 1 < d.score.parts.count { d.update { $0.parts.swapAt(d.index, d.index + 1) } }
    case .export(let code): d.bounce(code)
    case .tool(let tool):
      guard tool.unavailable(instrument: d.part.instrument, hasTake: s.lastTake != nil) == nil else { return }
      switch tool {
      case .learn: show(.learn)
      case .instruments: s.openInstruments(d.part.instrument)
      case .record: show(.capture)
      case .take: show(.take)
      case .loop: show(.loop)
      case .notes, .automation, .mixer, .meter, .audio, .tone, .space, .master:
        if let tab = StudioTool3.editors.firstIndex(of: tool) { selectEditor(tab) }
      case .importAudio: selectEditor(4); d.request("clip")
      case .blueprint: show(.rig)
      case .compare: show(.rigCompare)
      case .units: show(.insert)
      case .open: d.request("project")
      case .save: d.save(version: true)
      case .versions: show(.versions)
      case .strudel:
        patterns.load(d.score, bar: d.bar)
        patternProject = d.score.id
        show(.strudel)
      case .script: show(.script)
      case .arrange: show(.assistant)
      case .settings:
        #if os(macOS)
          openSettings()
        #else
          d.sheet = .preferences
        #endif
      case .export, .tracks, .projects: break // These entries have submenus, never a default action.
      }
    }
  }
}
