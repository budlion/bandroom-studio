import SwiftUI

enum ProjectAction3: CaseIterable {
  case blank, rename, copyStage, jiangyue, canon, jade
  var title: String {
    switch self {
    case .blank: return tr("新建空白工程", "New blank project")
    case .rename: return tr("工程改名", "Rename project")
    case .copyStage: return tr("从演奏台复制当前作品", "Copy current song from the performance desk")
    case .jiangyue: return tr("烟雨渡 · 江月", "Jiangyue")
    case .canon: return tr("摇滚卡农", "Rock Canon")
    case .jade: return tr("玉阶听泉", "Jade Steps")
    }
  }
}

struct Demos3: View {
  let choose: (StudioRequest3) -> Void
  var body: some View {
    Menu(tr("示范作品", "Demos")) {
      ForEach([ProjectAction3.jiangyue, .canon, .jade], id: \.self) { action in
        Button(action.title) { choose(.project(action)) }
      }
    }
  }
}

struct TrackOptions3: View {
  let english: Bool
  let choose: (StudioRequest3) -> Void
  var body: some View {
    Button(tr("音频轨", "Audio track")) { choose(.add(4)) }
    ForEach(Array(Set(cn.indices.map { family($0, english) })).sorted(), id: \.self) { group in
      Menu(group) {
        ForEach(cn.indices.filter { family($0, english) == group }, id: \.self) { t in
          Button((english ? en[t] : cn[t]) + ([7, 8].contains(t) ? tr(" · 实录", " · sampled") : "")) {
            choose(.add(t))
          }
        }
      }
    }
  }
}

struct TrackChanges3: View {
  @ObservedObject var d: Desk3
  let choose: (StudioRequest3) -> Void
  var body: some View {
    Button(tr("复制音轨", "Duplicate track")) { choose(.duplicate) }.disabled(d.score.parts.count >= Opus.trackLimit)
    Button(tr("轨道改名", "Rename track")) { choose(.rename) }
    Button(tr("上移", "Move up")) { choose(.up) }.disabled(d.index == 0)
    Button(tr("下移", "Move down")) { choose(.down) }.disabled(d.index + 1 >= d.score.parts.count)
    Button(tr("移除", "Remove"), role: .destructive) { choose(.remove) }
      .disabled(d.score.parts.count == 1)
  }
}

struct ExportOptions3: View {
  @ObservedObject var d: Desk3
  let choose: (StudioRequest3) -> Void
  var body: some View {
    Button(tr("工程 JSON · 含音频", "Project JSON · includes audio")) { choose(.export("json")) }
    Button(tr("立体声 WAV", "Stereo WAV") + " · \(d.rate) Hz / \(d.bits) bit") { choose(.export("wav")) }
    Button(tr("所选轨 WAV", "Selected track WAV")) { choose(.export("stem")) }
    WAVTailPicker3(d: d)
    Button(tr("MIDI 文件", "MIDI file")) { choose(.export("mid")) }
    Button("MusicXML") { choose(.export("musicxml")) }
    Divider()
    Button(tr("五线谱 · HTML", "Staff notation · HTML")) { choose(.export("staff")) }
    Button(tr("简谱 · HTML", "Numbered notation · HTML")) { choose(.export("number")) }
    Button(tr("吉他六线谱 · HTML", "Guitar tab · HTML")) { choose(.export("tab")) }
  }
}

#if os(macOS)
  /// SwiftUI measures the grid before a legacy NSScrollView reserves its gutter.
  /// Place a real scroller beside the scrollable area so it cannot clip the last
  /// column. The NSClipView stays in charge of wheel and trackpad gestures.
  @Observable private final class DirectoryScrollLink3 {
    @ObservationIgnored weak var scroll: NSScrollView?
    var content = CGRect.zero
  }

  private struct DirectoryMarker3: NSViewRepresentable {
    let link: DirectoryScrollLink3
    final class Marker: NSView {
      weak var link: DirectoryScrollLink3?
      override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        link?.scroll = enclosingScrollView
        enclosingScrollView?.setAccessibilityIdentifier("tools.scroll")
      }
    }
    func makeNSView(context: Context) -> Marker {
      let marker = Marker()
      marker.link = link
      return marker
    }
    func updateNSView(_ view: Marker, context: Context) {}
  }

  // Only this leaf observes the changing clip offset. Scrolling does not
  // rebuild the search field, route checks or tool grid on every frame.
  private struct DirectoryRail3: View {
    let link: DirectoryScrollLink3
    let tint: Color
    var body: some View {
      GeometryReader { viewport in
        if link.content.height > viewport.size.height + 0.5 {
          DirectoryScrollBar3(link: link, content: link.content, height: viewport.size.height, tint: tint)
            .frame(width: 16, height: viewport.size.height)
            .frame(maxWidth: .infinity, alignment: .trailing)
        }
      }
    }
  }

  private struct DirectoryScrollBar3: NSViewRepresentable {
    let link: DirectoryScrollLink3
    let content: CGRect
    let height: CGFloat
    let tint: Color

    final class Bar: NSScroller {
      weak var link: DirectoryScrollLink3?
      var paint = NSColor.controlAccentColor
      override class var isCompatibleWithOverlayScrollers: Bool { false }
      override func draw(_ dirtyRect: NSRect) {
        paint.withAlphaComponent(0.13).setFill()
        NSBezierPath(roundedRect: bounds.insetBy(dx: 3, dy: 0), xRadius: 5, yRadius: 5).fill()
        paint.withAlphaComponent(0.86).setFill()
        NSBezierPath(roundedRect: rect(for: .knob).insetBy(dx: 3, dy: 1), xRadius: 5, yRadius: 5).fill()
      }
      @objc func moveThumb() {
        guard let scroll = link?.scroll, let doc = scroll.documentView else { return }
        let clip = scroll.contentView
        let maxY = max(0, doc.frame.height - clip.bounds.height)
        let delta = clip.bounds.height * 0.9
        let y: CGFloat
        switch hitPart {
        case .decrementPage: y = clip.bounds.minY - delta
        case .incrementPage: y = clip.bounds.minY + delta
        default: y = CGFloat(doubleValue) * maxY
        }
        clip.scroll(to: CGPoint(x: 0, y: min(maxY, max(0, y))))
        scroll.reflectScrolledClipView(clip)
      }
    }
    func makeNSView(context: Context) -> Bar {
      let bar = Bar(frame: NSRect(x: 0, y: 0, width: 16, height: 120))
      bar.scrollerStyle = .legacy
      bar.target = bar
      bar.action = #selector(Bar.moveThumb)
      bar.setAccessibilityIdentifier("tools.scrollbar")
      return bar
    }
    func updateNSView(_ bar: Bar, context: Context) {
      bar.link = link
      bar.setAccessibilityLabel(tr("工具列表", "Tool list"))
      bar.paint = NSColor(tint)
      bar.knobProportion = min(1, height / max(1, content.height))
      bar.doubleValue = Double(min(1, max(0, -content.minY / max(1, content.height - height))))
      bar.needsDisplay = true
    }
  }
#endif

struct ToolDirectory3: View {
  @ObservedObject var d: Desk3
  let hasTake: Bool
  let select: (StudioRequest3) -> Void
  @Environment(\.studioSkin) private var skin
  @Environment(\.dynamicTypeSize) private var typeSize
  @AppStorage("studio.showTips") private var showTips = true
  @State private var query = ""
  @State var advanced = false
  #if os(macOS)
    @State private var scrollLink = DirectoryScrollLink3()
  #endif
  private var search: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }
  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      HStack {
        ViewThatFits(in: .horizontal) {
          Label(tr("全部工具", "All tools"), systemImage: "square.grid.2x2").font(.title3.bold()).fixedSize()
          Image(systemName: "square.grid.2x2").accessibilityLabel(tr("全部工具", "All tools"))
        }
        Spacer(minLength: 2)
        Button {
          query = ""
          advanced.toggle()
        } label: {
          Label(advanced ? tr("常用工具", "Essentials") : ToolGroup3.advanced.title,
            systemImage: advanced ? "chevron.left" : "slider.horizontal.3")
            .font(.callout.bold()).lineLimit(1).minimumScaleFactor(0.78)
            .padding(.horizontal, 12).frame(minHeight: 36)
            .background(skin.surface, in: Capsule()).frame(minHeight: 44).contentShape(Rectangle())
        }.foregroundStyle(skin.accent).layoutPriority(1).accessibilityIdentifier("tools.advanced")
          .accessibilityValue(advanced ? tr("已展开", "Expanded") : tr("已收起", "Collapsed"))
        Button { select(.tool(.settings)) } label: {
          Image(systemName: "gearshape").font(.title3).frame(width: 44, height: 44).contentShape(Rectangle())
        }.accessibilityLabel(StudioTool3.settings.title).help(StudioTool3.settings.title)
          .accessibilityIdentifier("tools.preferences")
        Button(tr("完成", "Done")) { d.sheet = nil }.keyboardShortcut(.cancelAction)
          .frame(minHeight: 44).accessibilityIdentifier("tools.done")
      }
      HStack {
        Image(systemName: "magnifyingglass").foregroundStyle(skin.muted)
        TextField(tr("搜索工具或功能", "Search tools or features"), text: $query)
          .textFieldStyle(.plain).accessibilityIdentifier("tools.search")
          .autocorrectionDisabled()
        if !query.isEmpty {
          Button { query = "" } label: { Image(systemName: "xmark.circle.fill").frame(width: 44, height: 44) }
            .accessibilityLabel(tr("清空", "Clear"))
        }
      }.padding(.horizontal, 12).frame(minHeight: 44).background(skin.base, in: RoundedRectangle(cornerRadius: 12))
      ScrollViewReader { proxy in
        ScrollView(.vertical) {
          VStack(alignment: .leading, spacing: 12) {
            if showTips && search.isEmpty && !advanced {
              let active = StudioTool3.editors[d.tab]
              HStack(alignment: .center, spacing: 10) {
                Image(systemName: "lightbulb").foregroundStyle(skin.accent)
                Text(active.title + " · " + active.tip).font(.callout).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                Button { showTips = false } label: { Image(systemName: "xmark").frame(width: 44, height: 44) }
                  .accessibilityLabel(tr("关闭小提示，可在设置中恢复", "Hide tips. Enable again in Settings."))
                  .accessibilityIdentifier("tools.hideTips")
              }
            }
            ForEach(ToolGroup3.allCases, id: \.self) { group in
              let entries = group.matches(search, expanded: advanced)
              if !entries.isEmpty {
                Text(group.title).font(.headline).foregroundStyle(skin.accent)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: typeSize.isAccessibilitySize ? 260 : 156), spacing: 8)], spacing: 8) {
                  ForEach(entries, id: \.self) { item in
                    cell(item).accessibilityIdentifier("tool." + item.rawValue)
                  }
                }
              }
            }
            if !search.isEmpty && ToolGroup3.allCases.allSatisfy({ $0.matches(search, expanded: advanced).isEmpty }) {
              Text(tr("没找到工具。试试“录音”或“混响”。", "No matches. Try “record” or “reverb”."))
                .foregroundStyle(skin.muted).padding(.vertical)
            }
          }.padding(.vertical, 4).padding(.trailing, 6)
            .frame(maxWidth: .infinity, alignment: .leading).id("tools.top")
            #if os(macOS)
            .background { DirectoryMarker3(link: scrollLink) }
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .named("tools.viewport")) } action: {
              scrollLink.content = $0
            }
            #endif
        }.scrollDismissesKeyboard(.interactively)
          .settle3(advanced, .panel, travel: 5)
          #if os(macOS)
          .coordinateSpace(.named("tools.viewport"))
          .scrollIndicators(.hidden)
          .padding(.trailing, 16)
          .overlay { DirectoryRail3(link: scrollLink, tint: skin.accent) }
          #else
          .scrollIndicators(.visible, axes: .vertical)
          .scrollIndicatorsFlash(onAppear: true)
          #endif
          .onChange(of: search) { _, _ in proxy.scrollTo("tools.top", anchor: .top) }
          .onChange(of: advanced) { _, _ in proxy.scrollTo("tools.top", anchor: .top) }
      }
    }.buttonStyle(StudioPress3()).padding(.horizontal, 18).padding(.vertical, 10)
      .foregroundStyle(skin.text).background(skin.panel)

  }
  @ViewBuilder private func cell(_ tool: StudioTool3) -> some View {
    let reason = tool.destination == .submenu ? nil : d.routing(.directory, hasTake: hasTake).rejection(.tool(tool))
    let submenu = tool.destination == .submenu
    let label = HStack(spacing: 9) {
      Image(systemName: tool.icon).foregroundStyle(skin.accent).frame(width: 22)
      VStack(alignment: .leading, spacing: 2) {
        Text(tool.title).font(.callout.weight(.medium))
        if let reason { Text(reason).font(.caption).foregroundStyle(skin.muted) }
      }.fixedSize(horizontal: false, vertical: true)
      Spacer(minLength: 0)
      if submenu { Image(systemName: "chevron.down").font(.caption) }
    }.padding(.horizontal, 10).padding(.vertical, 6).frame(minHeight: 48)
      .background(skin.surface, in: RoundedRectangle(cornerRadius: 10)).contentShape(Rectangle())
    if submenu {
      Menu {
        if tool == .projects {
          ForEach([ProjectAction3.blank, .rename, .copyStage], id: \.self) { action in
            Button(action.title) { select(.project(action)) }
          }
          Demos3(choose: select)
        } else if tool == .tracks {
          Menu(tr("新音轨", "New track")) { TrackOptions3(english: StudioLanguage.shared.english, choose: select) }
            .disabled(d.score.parts.count >= Opus.trackLimit)
          TrackChanges3(d: d, choose: select)
        } else { ExportOptions3(d: d, choose: select) }
      } label: { label }
        #if os(macOS)
          .menuStyle(.button).buttonStyle(.plain)
        #endif
        .menuIndicator(.hidden)
    } else {
      if reason != nil {
        label.accessibilityElement(children: .combine)
      } else {
        Button { select(.tool(tool)) } label: { label }
      }
    }
  }
}

struct StudioPreferences3: View {
  @StateObject private var preferences = PreferenceHistory3()
  @ObservedObject var s: Studio
  @AppStorage(StudioSkin.key) private var skin = StudioSkin.initial
  @AppStorage("studio.showTips") private var tips = true
  #if os(macOS)
    @AppStorage("studio.layout.tightRows") private var compactRows = false
    @AppStorage("studio.layout.slimMixer") private var slimMixer = true
  #endif
  var body: some View {
    let target = preferences.target
    Form {
      HStack {
        Button(target.undoTitle) { target.step(false) }.disabled(!target.canUndo)
        Button(target.redoTitle) { target.step(true) }.disabled(!target.canRedo)
      }.buttonStyle(.bordered)
      Section(s.l("外观与学习", "Appearance and learning")) {
        Picker(s.l("语言", "Language"), selection: preferences.track($s.enMode)) {
          Text("简体中文").tag(false)
          Text("English").tag(true)
        }
        LabeledContent(skin.title(s.enMode)) { SkinChooser(skin: preferences.track($skin), english: s.enMode) }
        Toggle(s.l("显示当前工具的小提示", "Show tips for the current tool"), isOn: preferences.track($tips))
          .accessibilityIdentifier("settings.tips")
      }
      #if os(macOS)
        Section(s.l("制作台布局", "Studio layout")) {
          Toggle(s.l("紧凑音轨", "Compact tracks"), isOn: preferences.track($compactRows))
          Toggle(s.l("窄混音通道", "Slim mixer strips"), isOn: preferences.track($slimMixer))
        }
      #endif
      if let desk = s.desk, s.producing {
        Section(s.l("当前会话 · 音频与导出", "Current session · Audio and export")) {
          OutputOptions3(d: desk, preferences: preferences)
        }
      }
    }.focusedSceneValue(\.musicEdits3, target).formStyle(.grouped).preferredColorScheme(skin.scheme).environment(\.studioSkin, skin).tint(skin.accent)
    #if os(macOS)
      .frame(width: 464, height: 520)
    #endif
  }
}
