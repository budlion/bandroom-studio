import SwiftUI
import UniformTypeIdentifiers

#if os(macOS)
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
  @Environment(\.scenePhase) private var phase
  var body: some View {
    ZStack {
      if s.producing { StudioView3(s: s, d: d) } else { Rack(s: s) }
    }.settle3(s.producing, .navigation, travel: 0)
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
  var body: some View {
    let duration = d.score.duration
    Picker(tr("WAV 尾音", "WAV tail"), selection: $d.wavTail) {
      Text(tr("关闭", "Off")).tag(0)
      ForEach(1...Render3.maxTailSeconds, id: \.self) { seconds in
        Text(tr("\(seconds) 秒", "\(seconds) s")).tag(seconds)
          .disabled(duration + Double(seconds) > 900)
      }
    }.pickerStyle(.menu)
  }
}

/// Use available workspace points rather than device names or orientation.
struct StudioLayout3 {
  let size: CGSize
  var panoramic: Bool {
    size.width >= 1500 && size.height >= 640 && size.width >= 2.05 * size.height
  }
  var landscape: Bool { size.width >= 540 && size.height < 560 }
  // Reserve full mixer strips, including panel and scroll padding, then give
  // the remaining width to the note or audio editor.
  func editorWidth(tracks: Int) -> CGFloat {
    let available = size.width - 34
    let stride = Mixer3.stripWidth + Mixer3.spacing
    let gutter = 26 - Mixer3.spacing
    let count = min(CGFloat(tracks), ((available - 820 - gutter) / stride).rounded(.down))
    return min(1250, max(740, available - max(1, count) * stride - gutter))
  }
}

struct StudioView3: View {
  @AppStorage(StudioSkin.key) private var skin: StudioSkin = .initial
  @ObservedObject var s: Studio
  @ObservedObject var d: Desk3
  @Environment(\.scenePhase) private var phase
  @Environment(\.dynamicTypeSize) private var textSize
  @State private var name = ""
  @State private var rename = 0
  @State private var zoom = 1
  @State private var pendingDelete = false
  @State private var details = false
  @State private var paired = true
  @State var editing = false
  private var tools: [String] {
    s.enMode
      ? ["Notes", "Automation", "Mixer", "Meter & Tempo", "Audio", "Tone & FX", "Space", "Master"]
      : ["音符", "自动化", "混音台", "拍号与速度", "波形", "音色与效果", "空间", "母带"]
  }
  private let symbols = [
    "music.quarternote.3", "point.topleft.down.to.point.bottomright.curvepath", "slider.vertical.3",
    "metronome", "waveform", "guitars", "building.columns", "dial.medium",
  ]
  var body: some View {
    GeometryReader { g in
      let layout = StudioLayout3(size: g.size)
      if layout.landscape {
        landscape(layout.size)
      } else {
        standard(layout)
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
    .disabled(d.sheet == .rig)
    .accessibilityHidden(d.sheet == .rig)
    .overlay {
      if d.sheet == .rig {
        RigSheet3(part: d.part, apply: d.apply) { d.sheet = nil }
          .frame(maxWidth: .infinity, maxHeight: .infinity)
          .background(skin.base.ignoresSafeArea())
      }
    }
    .sheet(item: Binding(get: { d.sheet == .rig ? nil : d.sheet }, set: { d.sheet = $0 })) { which in
      modal(which).preferredColorScheme(skin.scheme)
    }
    .fileImporter(
      isPresented: $d.importing,
      allowedContentTypes: d.kind == "project" ? [.data] : [.audio, .data]
    ) { r in
      d.attempt { d.load(try r.get()) }
    }
    .fileExporter(
      isPresented: $d.saving, document: d.output, contentType: d.type, defaultFilename: d.filename
    ) { r in
      d.attempt {
        let f = try r.get()
        d.hint = s.l("已导出 ", "Exported ") + f.lastPathComponent
      }
      d.output = Document(Data())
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
      .background(WindowPalette3(skin: skin).allowsHitTesting(false))
    #endif
    .fontDesign(skin.isCandy || skin.isLight ? .rounded : nil)
  }
  private func standard(_ layout: StudioLayout3) -> some View {
    let width = layout.size.width
    let small = width < (s.enMode ? 1190 : 1060)
    let h = max(layout.size.height, small ? 700 : 680)
    let split = layout.panoramic && paired
    let editorWidth = layout.editorWidth(tracks: d.score.parts.count)
    let primary = split && d.tab == 2 ? (d.part.instrument == 4 ? 4 : 0) : d.tab
    return ScrollView(.vertical, showsIndicators: false) {
      VStack(spacing: 7) {
        header(small, compact: width < 560, centered: layout.panoramic)
        toolbar(width: width)
        LaneBook3(d: d, zoom: $zoom, rename: { editName(2) }).frame(
          height: h - (small ? 546 : 510))
        HStack(spacing: 10) {
          tabs(width: split ? editorWidth : width, paired: split, selected: primary)
            .frame(width: split ? editorWidth : nil)
          if split {
            Label(tools[2], systemImage: symbols[2]).font(.headline).foregroundStyle(skin.accent)
            Text(tr(d.part.name)).lineLimit(1)
            Spacer(minLength: 0)
          }
          if layout.panoramic {
            pad(split ? s.l("单栏", "Single pane") : s.l("并排混音", "Split mixer"),
              split ? "rectangle" : "rectangle.split.2x1", split, 32) { paired.toggle() }
              .accessibilityValue(split ? s.l("双栏", "Two panes") : s.l("单栏", "One pane"))
          }
        }
        HStack(spacing: 10) {
          panel(primary).frame(width: split ? editorWidth : nil)
          if split { panel(2) }
        }
        footer
      }.padding(small ? 6 : 12).frame(width: width)
    }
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
            Button(s.l("撤销", "Undo")) { d.history(false) }.disabled(d.undo.isEmpty)
              .keyboardShortcut("z")
            Button(s.l("重做", "Redo")) { d.history(true) }.disabled(d.redo.isEmpty)
              .keyboardShortcut("z", modifiers: [.shift, .command])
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
          if !roomy {
            Button(s.l("切换到英文", "Switch to Chinese")) { s.enMode.toggle() }
            Menu(s.l("皮肤", "Themes")) {
              ForEach(StudioSkin.allCases, id: \.self) { style in
                Button(style.title(s.enMode)) { skin = style }
              }
            }
          }
        } label: {
          face(s.l("编辑", "Editor"), editing ? symbols[d.tab] : "slider.horizontal.3", editing, 33)
        }.menuStyle(.borderlessButton).fixedSize()
          .accessibilityValue(editing ? tools[d.tab] : s.l("音轨", "Tracks"))
        Spacer(minLength: 0)
        project(compact: true)
        exports(compact: true)
        if roomy {
          language
          SkinChooser(skin: $skin, english: s.enMode, compact: true)
        }
        pad(width >= 812 ? s.l("乐器", "Instruments") : "", "pianokeys", true, 33) {
          s.openInstruments(d.part.instrument)
        }.accessibilityLabel(s.l("乐器演奏", "Play instruments"))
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
    editor(tab).frame(maxWidth: .infinity).frame(height: height).settle3(tab, travel: 0)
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
    case .rig: EmptyView()  // The graph occupies the entire resizable workspace.
    case .insert: InsertPanel3(part: d.part, apply: d.apply)
    case .capture:
      CapturePanel3(score: d.score, selected: d.focus, at: d.at, output: d.device) { d.install($0) }
    case .take:
      if let take = s.lastTake {
        TakeInsert3(s: s, d: d, take: take)
      } else {
        Button(s.l("关闭", "Close")) { d.sheet = nil }.padding()
      }
    case .versions: Versions3(d: d)
    case .script: Script3(d: d)
    case .assistant: IdeaDesk3(s: s, d: d)
    case .loop: LoopEditor3(d: d)
    }
  }
  func show(_ sheet: Sheet3) {
    d.stop()
    d.sheet = sheet
  }
  var language: some View {
    pad(s.l("EN", "ZH"), "", false, 33) { s.enMode.toggle() }
      .accessibilityLabel(s.l("切换到英文", "Switch to Chinese"))
  }
  func header(_ small: Bool, compact: Bool, centered: Bool) -> some View {
    VStack(spacing: 6) {
      HStack(spacing: 8) {
        if !compact && (!small || skin.isCandy || skin.isLight) {
          let size: CGFloat = skin.isCandy && !small ? 49 : 37
          ThemeMark(skin: skin).frame(width: size, height: size)
        }
        if !small {
          VStack(alignment: .leading, spacing: 1) {
            if skin.isCandy {
              CandyWordmark()
            } else {
              Text("BANDROOM").font(.system(size: 18, weight: .black, design: .serif)).tracking(1.5)
            }
            Text(s.l("制 作 台    3.0", "STUDIO   3.0")).font(.caption2).tracking(1.8)
          }.foregroundStyle(skin.accent).fixedSize()
          Divider().frame(height: 30)
        }
        Button {
          editName(1)
        } label: {
          VStack(alignment: .leading, spacing: 2) {
            Text(tr(d.score.title)).font(
              .system(size: small ? 15 : 19, weight: .semibold, design: skin.heading)
            ).lineLimit(1)
            let trackCount = d.score.parts.count == 1 ? "1 track" : "\(d.score.parts.count) tracks"
            let barCount = d.score.bars.count == 1 ? "1 bar" : "\(d.score.bars.count) bars"
            Text(compact ? s.l("\(d.score.parts.count) 轨 · \(d.score.bars.count) 小节", "\(trackCount) · \(barCount)") :
              s.l(
                "\(d.score.parts.count) 轨   ·   \(d.score.bars.count) 小节   ·   \(clockText(d.score.duration))",
                "\(trackCount)   ·   \(barCount)   ·   \(clockText(d.score.duration))"
              )
            ).font(.caption).monospacedDigit().foregroundStyle(skin.muted).lineLimit(1)
              .minimumScaleFactor(0.45).allowsTightening(true)
          }
        }.buttonStyle(.plain).frame(maxWidth: centered ? 305 : nil, alignment: .leading)
        Spacer(minLength: 0)
        if !small {
          if !centered { transport(compact: false) }
          language
          SkinChooser(skin: $skin, english: s.enMode)
        }
        project(compact: compact)
        exports(compact: compact)
        playInstruments(compact)
      }
      if small {
        HStack(spacing: 5) {
          transport(compact: compact)
          Spacer(minLength: 0)
          language
          SkinChooser(skin: $skin, english: s.enMode, compact: compact)
        }
      }
    }.rack(true, band: true)
      .overlay { if centered { transport(compact: false) } }
  }
  private func playInstruments(_ compact: Bool) -> some View {
    let title = s.l("乐器演奏", "Play instruments")
    return pad(compact ? s.l("乐器", "Instruments") : title, "pianokeys", true, 33) {
      s.openInstruments(d.part.instrument)
    }.accessibilityLabel(title).help(title).accessibilityIdentifier("studio.instruments")
  }
  func clockText(_ sec: Double) -> String {
    String(format: "%02d:%02d", Int(sec) / 60, Int(sec) % 60)
  }
  func transport(compact: Bool) -> some View {
    HStack(spacing: 5) {
      let b = d.score.bars[d.bar]
      let elapsed = clockText(d.score.clock.seconds(d.at))
      ViewThatFits(in: .horizontal) {
        Text(String(format: "%03d  ·  %@   %d/%d", d.bar + 1, elapsed, b.n, b.d)).lcd(14)
          .fixedSize()
        Text(elapsed).lcd(14).lineLimit(1).minimumScaleFactor(0.65)
      }
      pad("", "backward.end.fill", false, 33) { d.seek(0) }
        .accessibilityLabel(s.l("回到开头", "Rewind"))
      pad(
        !compact && d.progress != nil ? "\(Int((d.progress ?? 0)*100))%" : "",
        d.playing || d.progress != nil ? "stop.fill" : "play.fill", true, 34
      ) {
        if d.playing || d.progress != nil { d.stop() } else { d.bounce("play") }
      }.keyboardShortcut(.space, modifiers: [])
        .accessibilityLabel(d.playing || d.progress != nil ? s.l("停止", "Stop") : s.l("播放", "Play"))
        .accessibilityValue(d.progress.map { "\(Int($0 * 100))%" } ?? "")
      pad(compact ? "" : s.l("录音", "Record"), "record.circle", false, 33) { show(.capture) }
        .accessibilityLabel(s.l("录音", "Record"))
    }
  }
  func project(compact: Bool) -> some View {
    Menu {
      if compact {
        Text(tr(d.score.title))
        Divider()
      }
      Button(s.l("新建空白工程", "New blank project")) {
        d.save(version: true)
        d.install(Opus())
      }
      Button(
        s.l("打开工程 · JSON / MIDI / MusicXML / ABC", "Open project · JSON / MIDI / MusicXML / ABC")
      ) { d.request("project") }
      Button(s.l("插入演奏到新轨", "Insert take on new tracks")) { show(.take) }
        .disabled(s.lastTake == nil)
      Button(s.l("从演奏台复制当前作品", "Copy current song from the performance desk")) {
        d.save(version: true)
        d.install(Opus.from(s.song))
      }
      Menu(s.l("示范作品", "Demos")) {
        Button(s.l("烟雨渡 · 江月", "Jiangyue")) {
          d.attempt {
            let v = try Opus.demo()
            d.save(version: true)
            d.install(v)
          }
        }
        Button(s.l("摇滚卡农", "Rock Canon")) {
          d.save(version: true)
          d.install(Opus.from(.canon()))
        }
        Button(s.l("玉阶听泉", "Jade Steps")) {
          d.attempt {
            d.save(version: true)
            d.install(Opus.from(try .jade()))
          }
        }
      }
      Divider()
      Button(s.l("保存当前版本", "Save current version")) { d.save(version: true) }.keyboardShortcut("s")
      Button(s.l("版本库和比较", "Versions and comparison")) { show(.versions) }
      Button(s.l("工程改名", "Rename project")) { editName(1) }
      Button(s.l("脚本编曲 · JS / Strudel", "Script editor · JS / Strudel")) { show(.script) }
      #if os(macOS)
        Button(
          s.agentEnabled
            ? s.l("关闭本机 Agent 控制", "Disable local agent")
            : s.l("开启本机 Agent 控制", "Enable local agent")
        ) {
          if s.agentEnabled {
            LiveControl.shared.stop()
            s.agentEnabled = false
          } else {
            d.attempt {
              try LiveControl.shared.start(s)
              s.agentEnabled = true
            }
          }
        }
      #endif
    } label: {
      face(
        compact ? "" : s.l("工程", "Project"), s.agentEnabled ? "terminal" : "folder", s.agentEnabled,
        33)
    }.accessibilityLabel(s.l("工程", "Project")).menuStyle(.borderlessButton).fixedSize()
  }
  func exports(compact: Bool) -> some View {
    Menu {
      Button(s.l("工程 JSON · 含音频", "Project JSON · includes audio")) { d.bounce("json") }
      Button(s.l("立体声 WAV", "Stereo WAV") + " · \(d.rate) Hz / \(d.bits) bit") { d.bounce("wav") }
      Button(s.l("所选轨 WAV", "Selected track WAV")) { d.bounce("stem") }
      WAVTailPicker3(d: d)
      Button(s.l("MIDI 文件", "MIDI file")) { d.bounce("mid") }
      Button("MusicXML") { d.bounce("musicxml") }
      Divider()
      Button(s.l("五线谱 · HTML", "Staff notation · HTML")) { d.bounce("staff") }
      Button(s.l("简谱 · HTML", "Numbered notation · HTML")) { d.bounce("number") }
      Button(s.l("吉他六线谱 · HTML", "Guitar tab · HTML")) { d.bounce("tab") }
    } label: {
      face(compact ? "" : s.l("导出", "Export"), "square.and.arrow.up", false, 33)
    }.accessibilityLabel(s.l("导出", "Export")).menuStyle(.borderlessButton).fixedSize()
  }
  private var addTrack: some View {
    Menu {
        Button(s.l("音频轨", "Audio track")) {
          d.add(4)
          d.tab = 4
        }
        ForEach(Array(Set(cn.indices.map { family($0, s.enMode) })).sorted(), id: \.self) { group in
          Menu(group) {
            ForEach(cn.indices.filter { family($0, s.enMode) == group }, id: \.self) { t in
              Button(
                (s.enMode ? en[t] : cn[t]) + ([7, 8].contains(t) ? s.l(" · 实录", " · sampled") : "")
              ) {
                d.add(t)
                d.tab = t == 4 ? 4 : 0
              }
            }
          }
        }
    } label: {
      face(s.l("新音轨", "New track"), "plus", true, 30)
    }.menuStyle(.borderlessButton).fixedSize()
  }

  @ViewBuilder private var trackActions: some View {
        Button(s.l("轨道改名", "Rename track")) { editName(2) }
        Button(s.l("上移", "Move up")) { d.update { $0.parts.swapAt(d.index, d.index - 1) } }
          .disabled(d.index == 0)
        Button(s.l("下移", "Move down")) { d.update { $0.parts.swapAt(d.index, d.index + 1) } }
          .disabled(
            d.index + 1 == d.score.parts.count)
        Button(s.l("移除", "Remove"), role: .destructive) { pendingDelete = true }.disabled(
          d.score.parts.count == 1)
  }

  private func importAudio() {
    d.tab = 4
    d.request("clip")
  }

  private func toolbar(width: CGFloat) -> some View {
    let full = width >= (s.enMode ? 1260 : 1070)
    let short = width < 560
    return HStack(spacing: short ? 4 : 7) {
      addTrack
      pad(width < 380 ? "AI" : s.l("AI 编曲", "AI Arrange"), "sparkles", false, 30) { show(.assistant) }
        .accessibilityLabel(s.l("AI 编曲", "AI Arrange"))
      if !short {
        pad(s.l("循环", "Loop"), "repeat", d.loop != nil, 30) { show(.loop) }
      }
      if full {
        pad(s.l("复制", "Duplicate"), "plus.square.on.square", false, 30) {
          d.append(d.part.duplicate())
        }
        Menu { trackActions } label: {
          face(s.l("音轨", "Track"), "ellipsis", false, 30)
        }.menuStyle(.borderlessButton).fixedSize()
      }
      pad(short ? "" : s.l("蓝图", "Blueprint"), "point.3.connected.trianglepath.dotted", false, 30) {
        show(.rig)
      }.accessibilityLabel(s.l("效果器蓝图", "Effects blueprint")).help(s.l("蓝图", "Blueprint"))
      if full {
        pad("AU", "puzzlepiece.extension", d.part.au != nil || d.part.auInstrument != nil, 30) {
          show(.insert)
        }
        pad(s.l("导入音频", "Import audio"), "waveform.badge.plus", false, 30) { importAudio() }
        pad(s.l("脚本", "Script"), "chevron.left.forwardslash.chevron.right", false, 30) { show(.script) }
        pad(s.l("版本", "Versions"), "clock.arrow.circlepath", false, 30) { show(.versions) }
      }
      Spacer(minLength: 0)
      pad("", "arrow.uturn.backward", false, 30) { d.history(false) }.disabled(d.undo.isEmpty)
        .keyboardShortcut("z").accessibilityLabel(s.l("撤销", "Undo"))
      if width >= 560 {
        pad("", "arrow.uturn.forward", false, 30) { d.history(true) }.disabled(d.redo.isEmpty)
          .keyboardShortcut("z", modifiers: [.shift, .command]).accessibilityLabel(s.l("重做", "Redo"))
      }
      if width >= 710 {
        pad("", "minus.magnifyingglass", false, 30) { zoom = max(1, zoom / 2) }.disabled(zoom == 1)
          .accessibilityLabel(s.l("缩小", "Zoom out"))
        Text("×\(zoom)").font(.caption.monospacedDigit()).foregroundStyle(skin.accent)
        pad("", "plus.magnifyingglass", false, 30) { zoom = min(64, zoom * 2) }
          .disabled(zoom >= min(64, d.score.bars.count)).accessibilityLabel(s.l("放大", "Zoom in"))
      }
      if !full {
        Menu {
          if short {
            Button(s.l("重做", "Redo")) { d.history(true) }.disabled(d.redo.isEmpty)
              .keyboardShortcut("z", modifiers: [.shift, .command])
            Button(d.loop == nil ? s.l("循环", "Loop") : s.l("编辑循环", "Edit loop")) { show(.loop) }
          }
          Button(s.l("脚本", "Script")) { show(.script) }
          Button(s.l("导入音频", "Import audio")) { importAudio() }
          Button("Audio Units") { show(.insert) }
          Button(s.l("版本", "Versions")) { show(.versions) }
          Divider()
          Button(s.l("复制音轨", "Duplicate track")) { d.append(d.part.duplicate()) }
          trackActions
        } label: {
          face(width < 375 ? "" : s.l("更多", "More"), "ellipsis.circle", false, 30)
        }.menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
          .accessibilityLabel(s.l("更多操作", "More actions"))
      }
    }.padding(.horizontal, 2).frame(minHeight: 35)
  }

  private func tabs(width: CGFloat, paired: Bool, selected: Int) -> some View {
    let available = tools.indices.filter { !paired || $0 != 2 }
    let visible = width >= (s.enMode ? 910 : 775) ? available
      : (width >= 620 ? [0, 1, 2, 5] : [0, 2]).filter { !paired || $0 != 2 }
    return HStack(spacing: 6) {
      ForEach(visible, id: \.self) { i in
        pad(tools[i], width < 360 ? "" : symbols[i], selected == i, 32) { d.tab = i }
      }
      if visible.count < available.count {
        let additional = !visible.contains(selected)
        Menu {
          ForEach(available.filter { !visible.contains($0) }, id: \.self) { i in
            Button { d.tab = i } label: {
              Label(tools[i], systemImage: selected == i ? "checkmark" : symbols[i])
            }
          }
        } label: {
          face(additional ? tools[selected] : s.l("其他工具", "More tools"), "chevron.down", additional, 32)
        }.menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
      } else if skin.isCandy && width >= 1050 {
        CandyBuddy(kind: 1).frame(width: 35, height: 35).padding(.leading, 6)
        Image(systemName: "music.note").foregroundStyle(skin.track(2))
        CandyBuddy(kind: 2).frame(width: 35, height: 35)
      }
      Spacer(minLength: 0)
    }.padding(.horizontal, 2).frame(minHeight: 38)
  }
  @ViewBuilder private func editor(_ tab: Int) -> some View {
    switch tab {
    case 0: NoteEdit3(part: d.part, clock: d.score.clock, at: d.at, apply: d.apply).id(d.focus)
      .environmentObject(d)
    case 1: Automation3(part: d.part, clock: d.score.clock, at: d.at, apply: d.apply).id(d.focus)
    case 2:
      Mixer3(score: d.score, selected: d.focus, focus: { d.focus = $0 }, apply: { d.install($0) })
    case 3: TempoPanel3(d: d)
    case 4: WaveEdit3(part: d.part, clock: d.score.clock, at: d.at, apply: d.apply).id(d.focus)
    case 5: TonePanel3(d: d) { s.openInstruments(d.part.instrument) }
    case 6: RoomPanel3(d: d)
    default: MasterPanel3(d: d)
    }
  }
  var footer: some View {
    HStack {
      if s.lastTake != nil {
        pad(s.l("插入演奏", "Insert take"), "waveform.badge.plus", true, 32) { show(.take) }
          .accessibilityHint(s.l(
            "将刚录制的演奏插入新轨，保留已有编曲。",
            "Add your latest performance on new tracks. Keep the existing arrangement."))
          .fixedSize()
      }
      Image(systemName: "music.note").foregroundStyle(skin.accent)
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

/// Opening or cancelling the panel never installs a score.
private struct TakeInsert3: View {
  @Environment(\.studioSkin) private var skin
  @ObservedObject var s: Studio
  @ObservedObject var d: Desk3
  @Environment(\.dismiss) private var dismiss
  @State private var revision: UUID
  @State private var cursor: Double
  @State private var bar: Int
  @State private var take: PerformanceTake3
  @State private var byBar = false
  @State private var failure = ""

  init(s: Studio, d: Desk3, take: PerformanceTake3) {
    self.s = s
    self.d = d
    _revision = State(initialValue: d.revision)
    _cursor = State(initialValue: d.at)
    _bar = State(initialValue: d.bar)
    _take = State(initialValue: take)
  }

  private var start: Double { byBar ? d.score.clock.start(of: bar) : cursor }
  private var stale: Bool { d.revision != revision || s.lastTake?.id != take.id }

  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      Label(s.l("插入演奏", "Insert take"), systemImage: "waveform.badge.plus")
        .font(.headline).foregroundStyle(skin.accent)
      ScrollView {
        VStack(alignment: .leading, spacing: 10) {
          Text(tr(d.score.title)).font(.title3.bold())
          ForEach(take.parts) { part in
            HStack {
              Text(tr(part.name))
              Spacer()
              if let clip = part.clips.first {
                Text(String(format: "%.2f s", clip.duration))
              } else {
                let count = part.notes.count
                Text(s.l("\(count) 个音符", count == 1 ? "1 note" : "\(count) notes"))
              }
            }.monospacedDigit()
          }
          Divider()
          Picker(s.l("插入位置", "Position"), selection: $byBar) {
            Text(s.l("当前光标", "Cursor")).tag(false)
            Text(s.l("指定小节", "Bar start")).tag(true)
          }.pickerStyle(.segmented)
          if byBar {
            Stepper(s.l("第 \(bar + 1) 小节", "Bar \(bar + 1)"), value: $bar, in: 0...(d.score.bars.count - 1))
          } else {
            let number = d.score.clock.bar(cursor) + 1
            Text(s.l("第 \(number) 小节", "Bar \(number)") + String(format: " · %.2f s", d.score.clock.seconds(cursor)))
              .monospacedDigit()
          }
          if take.parts.contains(where: { !$0.notes.isEmpty }) {
            Text(s.l("演奏速度 \(take.bpm) BPM。音符将跟随工程速度。", "Played at \(take.bpm) BPM. Notes follow project tempo."))
          }
          if take.parts.contains(where: { !$0.clips.isEmpty }) {
            Text(s.l("麦克风原音会嵌入工程，保持原时长。", "The original microphone audio is embedded at its recorded duration."))
          }
          Text(s.l("每件乐器新增一轨。必要时延长工程，可一步撤销。",
            "One new track per instrument. Adds bars if needed. One undo restores the project."))
          if d.score.parts.contains(where: \.solo) {
            Text(s.l("工程中有独奏轨。取消独奏后可听到新轨。", "Turn off Solo to hear the new tracks.")).bold()
          }
          if stale {
            Text(s.l("录音或工程已改变，请重新打开。", "Take or project changed. Reopen the insert panel.")).bold()
          } else if !failure.isEmpty {
            Text(displayStatus(failure)).bold().textSelection(.enabled)
          }
        }.frame(maxWidth: .infinity, alignment: .leading)
          .fixedSize(horizontal: false, vertical: true).font(.callout)
      }
      HStack {
        pad(s.l("取消", "Cancel"), "", false, 36) { dismiss() }.keyboardShortcut(.cancelAction)
        Spacer()
        pad(s.l("写入新轨", "Add tracks"), "waveform.badge.plus", true, 36) {
          do {
            try s.insertTake(take.id, revision: revision, at: start)
            dismiss()
          } catch { failure = error.localizedDescription }
        }.disabled(stale)
      }
    }.padding().background(skin.panel)
      .onChange(of: start) { _, _ in failure = "" }
      #if os(macOS)
        .frame(minWidth: 400, idealWidth: 480, minHeight: 340, idealHeight: 405)
      #endif
  }
}
