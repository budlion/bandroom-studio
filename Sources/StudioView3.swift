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
  var body: some View {
    ZStack {
      if s.producing { StudioView3(s: s, d: d) } else { Rack(s: s) }
    }.settle3(s.producing, .navigation, travel: 0)
      .onAppear { s.desk = d }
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

struct StudioView3: View {
  @AppStorage(StudioSkin.key) private var skin: StudioSkin = .initial
  @ObservedObject var s: Studio
  @ObservedObject var d: Desk3
  @Environment(\.scenePhase) private var phase
  @State private var name = ""
  @State private var rename = 0
  @State private var zoom = 1
  @State private var pendingDelete = false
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
      let small = g.size.width < (s.enMode ? 1190 : 1060)
      let h = max(g.size.height, small ? 700 : 680)
      ScrollView(.vertical, showsIndicators: false) {
        VStack(spacing: 7) {
          header(small, compact: g.size.width < 560)
          toolbar
          LaneBook3(d: d, zoom: zoom, rename: { editName(2) }).frame(
            height: h - (small ? 546 : 510))
          tabs
          editor.frame(height: 282).settle3(d.tab, travel: 0).padding(.horizontal, 8).padding(.vertical, 5)
            .background(skin.panel, in: RoundedRectangle(cornerRadius: skin.radius))
            .overlay {
              if skin != .classic {
                RoundedRectangle(cornerRadius: skin.radius)
                  .strokeBorder(skin.outline.opacity(0.5)).allowsHitTesting(false)
              }
            }
          footer
        }.padding(small ? 6 : 12).frame(width: g.size.width)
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
      if p != .active { d.save(now: true) }
      if p == .background { d.stop() }
    }
    .onDisappear {
      d.stop()
      d.save(now: true)
    }
    .environment(\.studioSkin, skin)
    .environment(\.colorScheme, skin.scheme)
    #if os(macOS)
      .background(WindowPalette3(skin: skin).allowsHitTesting(false))
    #endif
    .fontDesign(skin.isCandy || skin.isLight ? .rounded : nil)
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
  func header(_ small: Bool, compact: Bool) -> some View {
    VStack(spacing: 6) {
      HStack(spacing: 8) {
        if !small || skin.isCandy || skin.isLight {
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
            Text(
              s.l(
                "\(d.score.parts.count) 轨   ·   \(d.score.bars.count) 小节   ·   \(clockText(d.score.duration))",
                "\(trackCount)   ·   \(barCount)   ·   \(clockText(d.score.duration))"
              )
            ).font(.caption).monospacedDigit().foregroundStyle(skin.muted).lineLimit(1)
          }
        }.buttonStyle(.plain)
        Spacer(minLength: 0)
        if !small {
          transport(compact: false)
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
  }
  private func playInstruments(_ compact: Bool) -> some View {
    let title = s.l("乐器演奏", "Play instruments")
    return pad(compact ? s.l("演奏", "Play") : title, "pianokeys", true, 33) {
      s.openInstruments(d.part.instrument)
    }.accessibilityLabel(title).help(title)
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
      pad(
        d.progress != nil ? "\(Int((d.progress ?? 0)*100))%" : "",
        d.playing || d.progress != nil ? "stop.fill" : "play.fill", true, 34
      ) {
        if d.playing || d.progress != nil { d.stop() } else { d.bounce("play") }
      }.keyboardShortcut(.space, modifiers: [])
      pad(compact ? "" : s.l("录音", "Record"), "record.circle", false, 33) { show(.capture) }
        .accessibilityLabel(s.l("录音", "Record"))
    }
  }
  func project(compact: Bool) -> some View {
    Menu {
      Button(s.l("新建空白工程", "New blank project")) {
        d.save(version: true)
        d.install(Opus())
      }
      Button(
        s.l("打开工程 · JSON / MIDI / MusicXML / ABC", "Open project · JSON / MIDI / MusicXML / ABC")
      ) { d.request("project") }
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
  var toolbar: some View {
    HStack(spacing: 6) {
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
        face(s.l("新音轨", "New track"), "plus", true, 29)
      }.menuStyle(.borderlessButton).fixedSize()
      pad(s.l("AI 编曲", "AI Arrange"), "sparkles", false, 29) { show(.assistant) }
      pad(s.l("循环", "Loop"), "repeat", d.loop != nil, 29) { show(.loop) }
      pad(s.l("复制", "Duplicate"), "plus.square.on.square", false, 29) {
        d.append(d.part.duplicate())
      }
      Menu {
        Button(s.l("轨道改名", "Rename track")) { editName(2) }
        Button(s.l("上移", "Move up")) { d.update { $0.parts.swapAt(d.index, d.index - 1) } }
          .disabled(d.index == 0)
        Button(s.l("下移", "Move down")) { d.update { $0.parts.swapAt(d.index, d.index + 1) } }
          .disabled(
            d.index + 1 == d.score.parts.count)
        Button(s.l("移除", "Remove"), role: .destructive) { pendingDelete = true }.disabled(
          d.score.parts.count == 1)
      } label: {
        face(s.l("音轨", "Track"), "ellipsis", false, 29)
      }.menuStyle(.borderlessButton).fixedSize()
      pad(s.l("蓝图", "Blueprint"), "point.3.connected.trianglepath.dotted", false, 29) { show(.rig) }
      pad("AU", "puzzlepiece.extension", d.part.au != nil || d.part.auInstrument != nil, 29) {
        show(.insert)
      }
      pad(s.l("导入音频", "Import audio"), "waveform.badge.plus", false, 29) {
        d.tab = 4
        d.request("clip")
      }
      pad(s.l("脚本", "Script"), "chevron.left.forwardslash.chevron.right", false, 29) {
        show(.script)
      }
      pad(s.l("版本", "Versions"), "clock.arrow.circlepath", false, 29) { show(.versions) }
      Divider().frame(height: 22)
      pad("", "arrow.uturn.backward", false, 29) { d.history(false) }.disabled(d.undo.isEmpty)
        .keyboardShortcut("z")
      pad("", "arrow.uturn.forward", false, 29) { d.history(true) }.disabled(d.redo.isEmpty)
        .keyboardShortcut("z", modifiers: [.shift, .command])
      pad("", "minus.magnifyingglass", false, 29) { zoom = max(1, zoom / 2) }.disabled(zoom == 1)
      Text("×\(zoom)").font(.caption.monospacedDigit()).foregroundStyle(skin.accent)
      pad("", "plus.magnifyingglass", false, 29) { zoom = min(64, zoom * 2) }.disabled(
        zoom >= min(64, d.score.bars.count))
    }.strip().frame(height: 35)
  }
  var tabs: some View {
    HStack(spacing: 5) {
      ForEach(tools.indices, id: \.self) { i in
        pad(tools[i], symbols[i], d.tab == i, 32) { d.tab = i }
      }
      if skin.isCandy {
        CandyBuddy(kind: 1).frame(width: 35, height: 35).padding(.leading, 6)
        Image(systemName: "music.note").foregroundStyle(skin.track(2))
        CandyBuddy(kind: 2).frame(width: 35, height: 35)
      }
    }.strip().frame(height: 38)
  }
  @ViewBuilder var editor: some View {
    switch d.tab {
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
      Image(systemName: "music.note").foregroundStyle(skin.accent)
      Text(tr(d.part.name)).bold().foregroundStyle(skin.accent)
      Text(displayStatus(d.hint)).foregroundStyle(.secondary)
      Spacer()
      Text(displayStatus(d.meters)).monospacedDigit().foregroundStyle(skin.accent)
    }.font(.caption).lineLimit(1).padding(.horizontal, 5).frame(height: 20)
  }
}
