import SwiftUI
import UniformTypeIdentifiers

#if os(macOS)
  /// AppKit owns the window title, traffic lights and drag area. Only replace its visible ink.
  final class StudioTitle3: NSTitlebarAccessoryViewController {
    private final class Strip: NSView {
      override func hitTest(_ point: NSPoint) -> NSView? { nil }
    }
    // A Window scene owns the default title and may restore it after an AppKit update.
    static var defaultItem: ToolbarDefaultItemKind? {
      if #available(macOS 15, *) { return .title }
      return nil
    }
    let label = NSTextField(labelWithString: "Bandroom")
    override func loadView() {
      label.font = .systemFont(ofSize: NSFont.systemFontSize, weight: .semibold)
      label.sizeToFit()
      label.setAccessibilityElement(false)  // The window already announces its title.
      let strip = Strip(frame: NSRect(x: 0, y: 0, width: label.frame.width + 16, height: 24))
      label.setFrameOrigin(NSPoint(x: 8, y: floor((strip.bounds.height - label.frame.height) / 2)))
      label.autoresizingMask = [.minYMargin, .maxYMargin]
      strip.addSubview(label)
      view = strip
    }

    static func apply(_ skin: StudioSkin, to window: NSWindow) {
      guard window.styleMask.contains(.titled), !window.isSheet else { return }
      // Both desks can be attached during a transition. Share a single accessory per window.
      let title: StudioTitle3
      if let current = window.titlebarAccessoryViewControllers.first(where: { $0 is StudioTitle3 }) as? StudioTitle3 {
        title = current
      } else {
        title = StudioTitle3()
        title.layoutAttribute = .left
        window.addTitlebarAccessoryViewController(title)
      }
      let ink = NSColor(skin.titleInk)
      if title.label.textColor != ink { title.label.textColor = ink }
      if window.titleVisibility != .hidden { window.titleVisibility = .hidden }
      if #unavailable(macOS 15) {
        // macOS 14 lacks the SwiftUI title item. Finish after the scene commits its toolbar.
        DispatchQueue.main.async { [weak window] in
          if let window, window.titleVisibility != .hidden { window.titleVisibility = .hidden }
        }
      }
    }
  }

  /// Color the window that hosts this desk, including its native title bar.
  /// The host may attach after the initial SwiftUI update or change during full screen.
  struct WindowPalette3: NSViewRepresentable {
    let skin: StudioSkin
    final class Host: NSView {
      var skin = StudioSkin.initial
      private static var appliedIcon: StudioSkin?
      override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        syncPalette()
      }
      func syncPalette() {
        guard let window else { return }
        if Self.appliedIcon != skin {
          // Restoring nil returns to the bundled purple icon. No changes to the app bundle.
          NSApp.applicationIconImage = skin.dockImageName.flatMap { NSImage(named: $0) }
          Self.appliedIcon = skin
        }
        let color = NSColor(skin.base)
        if window.backgroundColor != color { window.backgroundColor = color }
        if !window.titlebarAppearsTransparent { window.titlebarAppearsTransparent = true }
        if window.titlebarSeparatorStyle != .none { window.titlebarSeparatorStyle = .none }
        let name: NSAppearance.Name = skin.isLight ? .aqua : .darkAqua
        if window.appearance?.name != name { window.appearance = NSAppearance(named: name) }
        StudioTitle3.apply(skin, to: window)
      }
    }
    func makeNSView(context: Context) -> Host { Host() }
    func updateNSView(_ view: Host, context: Context) {
      view.skin = skin
      view.syncPalette()
    }
  }

  struct WindowZoom3: View {
    var body: some View {
      let title = tr("切换全屏", "Toggle full screen")
      pad("", "arrow.up.left.and.arrow.down.right", false, 30) {
        NSApp.keyWindow?.toggleFullScreen(nil)
      }.accessibilityLabel(title).help(title)
    }
  }
#endif

struct Root3: View {
  @ObservedObject var s: Studio
  @StateObject private var d = Desk3()
  @State private var entry: StudioEntry3?
  private var stageMenu: StudioMenuTarget3? {
    guard let policy = s.stageRouting(d) else { return nil }
    return StudioMenuTarget3(policy: policy, directory: { enter(.directory) }, open: { enter(.tool($0)) })
  }
  private func enter(_ request: StudioEntry3) {
    guard s.leaveStage(for: request, desk: d) else { return }
    entry = request
  }
  private func consumeEntry() -> StudioEntry3? {
    defer { entry = nil }
    return entry
  }
  @Environment(\.scenePhase) private var phase
  var body: some View {
    StudioLayers3(key: s.producing, kind: .navigation) {
      if s.producing {
        StudioView3(s: s, d: d, consumeEntry: consumeEntry).workspaceTransition3()
      } else {
        Rack(s: s).focusedSceneValue(\.musicEdits3, s.stageHistoryAvailable ? .stage(s) : nil)
          .focusedSceneValue(\.studioMenu3, stageMenu).workspaceTransition3()
      }
    }
      #if os(macOS)
        // The SwiftUI scene reapplies its own title bar material after NSView updates.
        // Keep it transparent so the palette reaches the entire native bar on both desks.
        .toolbarBackground(Color.clear, for: .windowToolbar)
        .toolbar(removing: StudioTitle3.defaultItem)
      #endif
      .onAppear { s.desk = d }
      .onChange(of: phase) { _, value in
        // The Studio view may already have disappeared while a save is queued.
        if value != .active { d.save(now: true) }
      }
      .onDisappear { d.save(now: true) }
      .onChange(of: s.producing) { _, on in
        if on {
          s.stop()
        } else {
          d.stop()
          let uid = d.device
          s.audio.chooseOutput(uid) { try AudioPort3.route($0, to: uid) }
        }
      }
  }
}

struct WAVTailPicker3: View {
  @ObservedObject var d: Desk3
  var preferences: PreferenceHistory3? = nil
  var body: some View {
    let duration = d.score.duration
    Picker(tr("WAV 尾音", "WAV tail"), selection: preferences?.track($d.wavTail) ?? $d.wavTail) {
      Text(tr("关闭", "Off")).tag(0)
      ForEach(1...Render3.maxTailSeconds, id: \.self) { seconds in
        Text(tr("\(seconds) 秒", "\(seconds) s")).tag(seconds)
          .disabled(duration + Double(seconds) > 900)
      }
    }.pickerStyle(.menu)
  }
}

struct StudioView3: View {
  @AppStorage(StudioSkin.key) var skin: StudioSkin = .initial
  @ObservedObject var s: Studio
  @ObservedObject var d: Desk3
  @Environment(\.scenePhase) private var phase
  @Environment(\.dynamicTypeSize) private var textSize
  @State private var name = ""
  @State private var rename = 0
  @SceneStorage("studio.timeline.zoom") var zoom = 1
  @AppStorage("studio.layout.desktop") private var desktopHeight = 0.0
  @AppStorage("studio.layout.panorama") private var wideHeight = 0.0
  @AppStorage("studio.layout.narrow") private var phoneHeight = 0.0
  @AppStorage("studio.layout.tightRows") private var compactRows = false
  #if os(macOS)
    @AppStorage("studio.layout.slimMixer") private var slimMixer = true
  #else
    private let slimMixer = false
  #endif
  @SceneStorage("studio.layout.folded") private var folded = false
  @State private var maximized = false
  @GestureState private var drag: CGFloat = 0
  @State var pendingDelete = false
  @State private var details = false
  @AppStorage("studio.layout.paired") private var paired = true
  @State var editing = false
  @StateObject var patterns = StrudelDrafts3()
  var consumeEntry: () -> StudioEntry3? = { nil }
  @State var patternProject: UUID?
  @State private var coveredSize: CGSize?
  private var coversDesk: Bool { d.sheet == .rig || d.sheet == .strudel || d.sheet == .tools }
  @AppStorage("studio.showTips") private var showTips = true
  @State private var tipOpen = false
  #if os(macOS)
    @Environment(\.openSettings) var openSettings
  #endif
  var canNavigate: Bool { navigationReady && d.sheet == nil }
  var navigationReady: Bool {
    s.producing && !d.importing && !d.saving && d.error.isEmpty && rename == 0 && !pendingDelete
  }
  func selectEditor(_ index: Int) {
    d.tab = index
    folded = false
    editing = true
  }
  private var tools: [String] { StudioTool3.editors.map(\.title) }
  private var symbols: [String] { StudioTool3.editors.map(\.icon) }
  var body: some View {
    GeometryReader { g in
      // The IDE can enlarge its window or present a software keyboard. Do
      // not rebuild the covered desk at every intermediate viewport size.
      let layout = StudioLayout3(size: coveredSize ?? g.size)
      Group {
        if layout.landscape {
          landscape(layout.size)
        } else {
          standard(layout)
        }
      }.frame(width: layout.size.width, height: layout.size.height)
        .onChange(of: d.sheet) { _, sheet in
          if sheet == .strudel { coveredSize = g.size }
          else if coveredSize != nil { coveredSize = nil }
        }
    }.background {
      if skin == .classic {
        gradient([0x1c211d, 0x100f0d, 0x241914]).ignoresSafeArea()
      } else {
        skin.base.ignoresSafeArea().motion3(skin, .palette)
      }
    }
    .preferredColorScheme(skin.scheme)
    .tint(skin.accent)
    .disabled(coversDesk)
    .accessibilityHidden(coversDesk)
    .overlay {
      StudioLayers3(key: coversDesk ? d.sheet : nil) {
        if d.sheet == .tools {
          Color.black.opacity(0.43).ignoresSafeArea().onTapGesture { d.sheet = nil }
          ToolDirectory3(d: d, hasTake: s.lastTake != nil, select: chooseTool)
            .frame(maxWidth: 1040, maxHeight: 840)
            .clipShape(RoundedRectangle(cornerRadius: 17))
            .overlay { RoundedRectangle(cornerRadius: 17).stroke(skin.muted.opacity(0.3)).allowsHitTesting(false) }
            .padding(8).accessibilityAddTraits(.isModal)
            .transition(.opacity.combined(with: .scale(scale: 0.985)))
        } else if d.sheet == .strudel {
          StrudelPanel3(d: d, code: $patterns.text, workspace: patterns) {
            patterns.flush()
            d.sheet = nil
          }.frame(maxWidth: .infinity, maxHeight: .infinity)
            .background { skin.base.ignoresSafeArea() }
            .workspaceTransition3()
        } else if d.sheet == .rig {
          RigSheet3(d: d) { d.sheet = nil }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background { skin.base.ignoresSafeArea() }
            .workspaceTransition3()
        }
      }.allowsHitTesting(coversDesk).accessibilityHidden(!coversDesk)
    }
    .focusedSceneValue(\.studioMenu3, menuTarget)
    .focusedSceneValue(\.musicEdits3, canNavigate ? .score(d) : nil)
    .sheet(item: Binding(get: { coversDesk ? nil : d.sheet }, set: { d.sheet = $0 })) { which in
      modal(which).preferredColorScheme(skin.scheme)
    }
    .fileImporter(
      isPresented: $d.importing,
      allowedContentTypes: d.kind == "project" ? [.data] : [.audio, .data]
    ) { r in
      d.attempt { d.load(try r.get()) }
    }
    .exportFile3(
      isPresented: $d.saving, item: d.output, defaultFilename: d.filename,
      onCancellation: { d.output = ExportFile3() }
    ) { r in
      d.attempt {
        let f = try r.get()
        d.hint = s.l("已导出 ", "Exported ") + f.lastPathComponent
      }
      d.output = ExportFile3()
    }
    .alert(
      s.l("请检查工程", "Check your project"),
      isPresented: Binding(get: { !d.error.isEmpty }, set: { if !$0 { d.error = "" } })
    ) {
      Button(s.l("好", "OK")) { d.error = "" }
    } message: {
      Text(displayStatus(d.error))
    }
    .alert(
      rename == 1 ? s.l("作品名称", "Project name") : s.l("音轨名称", "Track name"),
      isPresented: Binding(
        get: { rename > 0 }, set: { if !$0 { DispatchQueue.main.async { rename = 0 } } })
    ) {
      TextField(s.l("名称", "Name"), text: $name)
      Button(s.l("取消", "Cancel"), role: .cancel) {}
      Button(s.l("确定", "OK")) {
        if !name.isEmpty {
          if rename == 1 { d.update { $0.title = name } } else { d.change { $0.name = name } }
        }
      }
    }
    .confirmationDialog(
      s.l("移除所选轨及其片段？", "Remove the selected track and its clips?"), isPresented: $pendingDelete
    ) {
      Button(s.l("移除当前音轨", "Remove track"), role: .destructive) { d.drop() }
    }
    .onAppear {
      switch consumeEntry() {
      case .directory: openDirectory()
      case .tool(let tool): perform(.tool(tool))
      case nil: break
      }
    }
    .onChange(of: d.tab) { _, _ in folded = false }
    .onChange(of: phase) { _, p in
      if p == .background { d.stop() }
    }
    .onDisappear {
      d.stop()
      d.save(now: s.producing, leavingDesk: !s.producing)
    }
    .environment(\.studioSkin, skin)
    .environment(\.colorScheme, skin.scheme)
    #if os(macOS)
      .background { WindowPalette3(skin: skin).allowsHitTesting(false) }
    #endif
    .fontDesign(skin.isCandy || skin.isLight ? .rounded : nil)
  }
  private func standard(_ layout: StudioLayout3) -> some View {
    let width = layout.size.width
    let small = width < (s.enMode ? 965 : 895)
    let split = layout.panoramic && paired && !folded
    let editorWidth = layout.editorWidth(tracks: d.score.parts.count,
      strip: slimMixer ? StudioLayout3.strip : Mixer3.stripWidth)
    let primary = split && d.tab == 2 ? (d.part.instrument == 4 ? 4 : 0) : d.tab
    let prefs = layout.narrow ? $phoneHeight : (layout.panoramic ? $wideHeight : $desktopHeight)
    let needsFull = primary == 1 || primary == 4 || ((split || primary == 2) && !slimMixer)
    let minimum: CGFloat = needsFull ? 292 : (primary == 0 && !split ? 210 : 224)
    let base = layout.editorHeight(preferred: prefs.wrappedValue,
      tracks: d.score.parts.count, minimum: minimum, small: small)
    let panelHeight = layout.editorHeight(preferred: max(1, base - drag),
      tracks: d.score.parts.count, minimum: minimum, small: small)
    let unified = layout.combinedToolbar && !textSize.isAccessibilitySize
    let statusBelow = width < 1070 || textSize.isAccessibilitySize
    let expanded = maximized && !folded
    return VStack(spacing: 4) {
      header(small, showBrand: width >= (s.enMode ? 1190 : 1060), compact: width < 560, centered: layout.panoramic && !unified,
        toolbarWidth: unified ? width - 1180 : nil)
      if !unified { toolbar(width: width - 12) }
      if !expanded {
        LaneBook3(d: d, zoom: $zoom, rename: { editName(2) }, compactRows: compactRows)
          .frame(minHeight: 78, maxHeight: .infinity)
      }
      dock(layout, paired: split, selected: primary, statusBelow: statusBelow,
        preference: prefs, height: base)
      if !folded {
        GeometryReader { area in
          let content = max(0, area.size.height - 10)
          HStack(spacing: 10) {
            panel(primary, height: content).frame(width: split ? editorWidth : nil)
            if split { panel(2, height: content) }
          }
        }.frame(height: expanded ? nil : panelHeight)
      }
      if statusBelow { footer }
    }.padding(.vertical, 4).padding(.horizontal, 6)
      .frame(width: width, height: layout.size.height)
  }

  private func dock(_ layout: StudioLayout3, paired split: Bool, selected: Int, statusBelow: Bool,
    preference: Binding<Double>, height: Double) -> some View {
    let width = layout.size.width
    let tabsRoom = width - (statusBelow ? 135 : 420) - (layout.panoramic ? 145 : 0)
    let toggle = folded ? s.l("展开编辑器", "Show editor") : s.l("收起编辑器", "Hide editor")
    return HStack(spacing: 5) {
      tabs(width: tabsRoom, paired: split, selected: selected)
        .frame(width: statusBelow ? nil : max(300, tabsRoom))
      if !statusBelow { footer.frame(maxWidth: .infinity) }
      if layout.panoramic && !folded {
        pad(split ? s.l("单栏", "Single pane") : s.l("并排混音", "Split mixer"),
          split ? "rectangle" : "rectangle.split.2x1", split, 32) { paired.toggle() }
          .accessibilityValue(split ? s.l("双栏", "Two panes") : s.l("单栏", "One pane"))
      }
      if !folded && width >= 460 {
        Capsule().fill(skin.muted).frame(width: 34, height: 4)
          .frame(width: 44, height: 38).contentShape(Rectangle())
          .gesture(DragGesture(minimumDistance: 2, coordinateSpace: .global)
            .updating($drag) { value, state, _ in state = value.translation.height }
            .onEnded { value in
              preference.wrappedValue = max(1, min(layout.size.height, height - value.translation.height))
            })
          .onTapGesture(count: 2) { preference.wrappedValue = 0 }
          .accessibilityElement().accessibilityLabel(s.l("编辑区高度", "Editor height"))
          .accessibilityAdjustableAction { dir in
            preference.wrappedValue = max(1, height + (dir == .increment ? 40 : -40))
          }.help(s.l("拖动调整高度，双击还原", "Drag to resize, double-click to reset"))
          .disabled(maximized)
      }
      Group {
        Menu {
          Button(maximized && !folded ? s.l("显示音轨", "Show tracks") : s.l("放大编辑器", "Maximize editor")) {
            maximized = folded || !maximized
            folded = false
          }.keyboardShortcut("e", modifiers: [.command, .shift])
          Button(s.l("还原高度", "Reset height")) {
            preference.wrappedValue = 0
            maximized = false
            folded = false
          }
          #if os(macOS)
            Toggle(s.l("紧凑音轨", "Compact tracks"), isOn: $compactRows)
            Toggle(s.l("窄混音通道", "Slim mixer strips"), isOn: $slimMixer)
          #endif
        } label: {
          face("", "rectangle.split.1x2", false, 32)
        }.menuStyle(StudioMenuStyle3()).menuIndicator(.hidden).fixedSize()
          .accessibilityLabel(s.l("布局", "Layout")).help(s.l("布局", "Layout"))
      }
      pad("", folded ? "chevron.up" : "chevron.down", false, 32) { folded.toggle() }
        .help(toggle).accessibilityLabel(toggle).accessibilityIdentifier("studio.dock")
        .keyboardShortcut("e", modifiers: .command)
    }.frame(minHeight: 38)
  }

  // Short screens keep transport visible. Only the workspace changes when a
  // tool is selected. Returning to Tracks preserves the cursor, track and zoom.
  private func landscape(_ size: CGSize) -> some View {
    let width = size.width - 12
    let roomy = width >= 735
    return VStack(spacing: 5) {
      HStack(spacing: 5) {
        transport(compact: true).frame(maxWidth: 199)
        Spacer(minLength: 0)
        pad(s.l("音轨", "Tracks"), "music.note.list", !editing, 33) { editing = false }
        if width >= 620 {
          pad(tools[2], symbols[2], editing && d.tab == 2, 33) { d.tab = 2; editing = true }
        }
        Menu {
          if editing {
            Button(d.undoTitle) { d.history(false) }.disabled(!d.canUndo)
            Button(d.redoTitle) { d.history(true) }.disabled(!d.canRedo)
            Divider()
          }
          ForEach(tools.indices, id: \.self) { i in
            Button {
              d.tab = i
              editing = true
            } label: {
              Label(tools[i], systemImage: editing && d.tab == i ? "checkmark" : symbols[i])
            }
          }
          Divider()
          Menu(s.l("选择音轨", "Select track")) {
            ForEach(d.score.parts) { p in
              Button {
                d.focus = p.id
              } label: {
                Label(tr(p.name), systemImage: d.focus == p.id ? "checkmark" : "music.note")
              }
            }
          }
        } label: {
          face(s.l("编辑", "Editor"), editing ? symbols[d.tab] : "slider.horizontal.3", editing, 33)
        }.menuStyle(StudioMenuStyle3()).fixedSize()
          .accessibilityValue(editing ? tools[d.tab] : s.l("音轨", "Tracks"))
        Spacer(minLength: 0)
        directoryButton(compact: true)
        project(compact: true)
        if roomy { exports(compact: true) }
        pad(width >= 812 ? s.l("乐器", "Instruments") : "", "pianokeys", true, 33) {
          s.openInstruments(d.part.instrument)
        }.accessibilityLabel(s.l("乐器演奏", "Play instruments")).accessibilityIdentifier("studio.instruments")
      }.rack(true, band: true)
      if editing {
        let minimum: CGFloat = d.tab == 2 ? 260 : d.tab == 0 ? 252 : 282
        let height = max(minimum, min(282, size.height - 105))
        ScrollView(.vertical) {
          panel(d.tab, height: height)
        }.scrollBounceBehavior(.basedOnSize, axes: .vertical)
      } else {
        toolbar(width: width)
        LaneBook3(d: d, zoom: $zoom, rename: { editName(2) }, landscape: true)
      }
      footer
    }.padding(6)
      .onChange(of: d.tab) { _, _ in editing = true }
  }

  private func panel(_ tab: Int, height: CGFloat = 282) -> some View {
    StudioLayers3(key: tab) {
      editor(tab, height: height).id(tab).workspaceTransition3()
    }.frame(maxWidth: .infinity).frame(height: height)
      .padding(.horizontal, 8).padding(.vertical, 5)
      .background(skin.panel, in: RoundedRectangle(cornerRadius: skin.radius))
      .overlay {
        if skin != .classic {
          RoundedRectangle(cornerRadius: skin.radius)
            .strokeBorder(skin.outline.opacity(0.5)).allowsHitTesting(false)
        }
      }
  }

  func editName(_ n: Int) {
    name = n == 1 ? d.score.title : d.part.name
    rename = n
  }
  @ViewBuilder func modal(_ which: Sheet3) -> some View {
    switch which {
    case .preferences:
      NavigationStack {
        StudioPreferences3(s: s)
          .navigationTitle(s.l("设置", "Settings"))
          .toolbar {
            ToolbarItem(placement: .confirmationAction) {
              Button(s.l("完成", "Done")) { d.sheet = nil }.accessibilityIdentifier("settings.done")
            }
          }
      }
    case .tools, .rig, .strudel: EmptyView()  // In-window workspaces.
    case .insert: InsertPanel3(part: d.part, apply: d.apply)
    case .capture:
      CapturePanel3(desk: d)
    case .take:
      if let take = s.lastTake {
        TakeInsert3(s: s, d: d, take: take)
      } else {
        Button(s.l("关闭", "Close")) { d.sheet = nil }.padding()
      }
    case .versions: Versions3(d: d)
    case .script: Script3(d: d)
    case .rigCompare: RigCompare3(d: d)
    case .learn: LearningPath3(device: d.device, related: .related(tab: d.tab, instrument: d.part.instrument))
    case .assistant: IdeaDesk3(s: s, d: d)
    case .loop: LoopEditor3(d: d)
    }
  }
  func show(_ sheet: Sheet3) {
    d.stop()
    d.sheet = sheet
  }
  private func tabs(width: CGFloat, paired: Bool, selected: Int) -> some View {
    let available = tools.indices.filter { !paired || $0 != 2 }
    let visible = width >= (s.enMode ? 940 : 775) ? available
      : (width >= 570 ? [0, 1, 2, 5] : width < 300 ? [0] : [0, 2]).filter { !paired || $0 != 2 }
    return HStack(spacing: 6) {
      ForEach(visible, id: \.self) { i in
        pad(tools[i], width < 360 ? "" : symbols[i], !folded && selected == i, 32) {
          if i == selected { folded.toggle() } else { d.tab = i; folded = false }
        }.fixedSize()
      }
      if visible.count < available.count {
        let additional = !visible.contains(selected)
        Menu {
          ForEach(available.filter { !visible.contains($0) }, id: \.self) { i in
            Button { d.tab = i; folded = false } label: {
              Label(tools[i], systemImage: selected == i ? "checkmark" : symbols[i])
            }
          }
        } label: {
          face(width < 300 ? s.l("更多", "More") : (additional ? tools[selected] : s.l("其他工具", "More tools")), "chevron.down", !folded && additional, 32)
        }.menuStyle(StudioMenuStyle3()).menuIndicator(.hidden).fixedSize()
      } else if skin.isCandy && width >= 1100 {
        CandyBuddy(kind: 1).frame(width: 35, height: 35).padding(.leading, 6)
        Image(systemName: "music.note").foregroundStyle(skin.track(2))
        CandyBuddy(kind: 2).frame(width: 35, height: 35)
      }
      Spacer(minLength: 0)
    }.padding(.horizontal, 2).frame(minHeight: 38)
  }
  @ViewBuilder private func editor(_ tab: Int, height: CGFloat) -> some View {
    switch tab {
    case 0: NoteEdit3(part: d.part, clock: d.score.clock, at: d.at, apply: d.apply,
      pianoHeight: max(124, height - 83)).id(d.focus)
      .environmentObject(d)
    case 1: Automation3(part: d.part, clock: d.score.clock, at: d.at, apply: d.apply).id(d.focus)
    case 2:
      Mixer3(narrow: slimMixer, desk: d).equatable()
    case 3: TempoPanel3(d: d)
    case 4: WaveEdit3(part: d.part, clock: d.score.clock, at: d.at, apply: d.apply).id(d.focus)
    case 5: TonePanel3(d: d) { perform(.tool(.instruments)) }
    case 6: RoomPanel3(d: d)
    default: MasterPanel3(d: d)
    }
  }
  var footer: some View {
    HStack {
      if s.lastTake != nil {
        pad(s.l("插入演奏", "Insert take"), "waveform.badge.plus", true, 32) { perform(.tool(.take)) }
          .accessibilityHint(s.l(
            "将刚录制的演奏插入新轨，保留已有编曲。",
            "Add your latest performance on new tracks. Keep the existing arrangement."))
          .fixedSize()
      }
      if showTips {
        let tool = StudioTool3.editors[d.tab]
        Button { tipOpen.toggle() } label: {
          Image(systemName: "lightbulb").foregroundStyle(skin.accent)
            #if os(iOS)
              .frame(width: 44, height: 44)
            #else
              .frame(width: 28, height: 22)
            #endif
            .contentShape(Rectangle())
        }.buttonStyle(.plain).help(tool.tip)
          .accessibilityLabel(s.l("小提示", "Tip") + " · " + tool.title)
          .accessibilityIdentifier("studio.tip")
          .popover(isPresented: $tipOpen) {
            VStack(alignment: .leading, spacing: 10) {
              Label(tool.title, systemImage: tool.icon).font(.headline)
              Text(tool.tip).lineLimit(nil).fixedSize(horizontal: false, vertical: true)
              Button(s.l("不再显示小提示", "Hide tips")) { tipOpen = false; showTips = false }
            }.font(.body).frame(width: 230, alignment: .leading).padding()
              .presentationCompactAdaptation(.popover)
          }
      }
      Text(tr(d.part.name)).bold().foregroundStyle(skin.accent).minimumScaleFactor(0.6)
      Button {
        details = true
      } label: {
        ViewThatFits(in: .horizontal) {
          Text(displayStatus(d.hint)).fixedSize()
          Label(s.l("详情", "Details"), systemImage: "info.circle")
          Image(systemName: "info.circle")
        }.foregroundStyle(skin.muted)
      }.buttonStyle(.plain)
        .accessibilityLabel(s.l("音轨详情", "Track details"))
        .accessibilityValue([tr(d.part.name), displayStatus(d.hint), displayStatus(d.meters)].joined(separator: ", "))
        .popover(isPresented: $details) {
        VStack(alignment: .leading, spacing: 8) {
          Text(tr(d.part.name)).bold()
          Text(displayStatus(d.hint))
          Text(displayStatus(d.meters)).monospacedDigit()
        }.font(.body).lineLimit(nil).fixedSize(horizontal: false, vertical: true)
          .frame(width: 240, alignment: .leading).padding().presentationCompactAdaptation(.popover)
      }
      Spacer(minLength: 0)
      if !textSize.isAccessibilitySize {
        Text(displayStatus(d.meters)).monospacedDigit().foregroundStyle(skin.accent)
          .minimumScaleFactor(0.7)
      }
    }.font(.caption).lineLimit(1).padding(.horizontal, 5)
      .frame(minHeight: textSize.isAccessibilitySize ? 44 : (s.lastTake == nil ? 20 : 36))
  }
}
