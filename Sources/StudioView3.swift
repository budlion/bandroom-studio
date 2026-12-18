import SwiftUI
import UniformTypeIdentifiers

struct Root3: View {
  @ObservedObject var s: Studio
  @StateObject private var d = Desk3()
  var body: some View {
    Group {
      if s.producing { StudioView3(s: s, d: d) } else { Rack(s: s) }
    }.onAppear { s.desk = d }
      .onChange(of: s.producing) { _, on in if on { s.stop() } else { d.stop() } }
  }
}

struct StudioView3: View {
  @ObservedObject var s: Studio
  @ObservedObject var d: Desk3
  @Environment(\.scenePhase) private var phase
  @State private var name = ""
  @State private var rename = 0
  @State private var zoom = 1
  @State private var pendingDelete = false
  private let tools = ["音符", "自动化", "混音台", "拍号与速度", "波形", "音色与效果", "空间", "母带"]
  private let symbols = [
    "music.quarternote.3", "point.topleft.down.to.point.bottomright.curvepath", "slider.vertical.3",
    "metronome", "waveform", "guitars", "building.columns", "dial.medium",
  ]
  var body: some View {
    GeometryReader { g in
      let small = g.size.width < 860
      let h = max(g.size.height, small ? 700 : 680)
      ScrollView(.vertical, showsIndicators: false) {
        VStack(spacing: 7) {
          header(small)
          toolbar
          LaneBook3(d: d, zoom: zoom, rename: { editName(2) }).frame(
            height: h - (small ? 546 : 510))
          tabs
          editor.frame(height: 282).padding(.horizontal, 8).padding(.vertical, 5)
            .background(rgb(0x201e1b), in: RoundedRectangle(cornerRadius: 7))
          footer
        }.padding(small ? 6 : 12).frame(width: g.size.width)
      }
    }.background(gradient([0x1c211d, 0x100f0d, 0x241914]).ignoresSafeArea())
      .preferredColorScheme(.dark)
      .tint(gold)
      .sheet(item: $d.sheet) { which in modal(which).preferredColorScheme(.dark) }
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
          d.hint = "已导出 " + f.lastPathComponent
        }
        d.output = Document(Data())
      }
      .alert(
        "请检查工程", isPresented: Binding(get: { !d.error.isEmpty }, set: { if !$0 { d.error = "" } })
      ) {
        Button("好") { d.error = "" }
      } message: {
        Text(d.error)
      }
      .alert(
        rename == 1 ? "作品名称" : "音轨名称",
        isPresented: Binding(
          get: { rename > 0 }, set: { if !$0 { DispatchQueue.main.async { rename = 0 } } })
      ) {
        TextField("名称", text: $name)
        Button("取消", role: .cancel) {}
        Button("确定") {
          if !name.isEmpty {
            if rename == 1 { d.update { $0.title = name } } else { d.change { $0.name = name } }
          }
        }
      }
      .confirmationDialog("移除所选轨及其片段？", isPresented: $pendingDelete) {
        Button("移除当前音轨", role: .destructive) { d.drop() }
      }
      .onChange(of: phase) { _, p in
        if p != .active { d.save(now: true) }
        if p == .background { d.stop() }
      }
      .onDisappear {
        d.stop()
        d.save(now: true)
      }
  }
  func editName(_ n: Int) {
    name = n == 1 ? d.score.title : d.part.name
    rename = n
  }
  @ViewBuilder func modal(_ which: Sheet3) -> some View {
    switch which {
    case .rig: RigSheet3(part: d.part, apply: d.apply)
    case .insert: InsertPanel3(part: d.part, apply: d.apply)
    case .capture: CapturePanel3(score: d.score, selected: d.focus, at: d.at) { d.install($0) }
    case .versions: Versions3(d: d)
    case .script: Script3(d: d)
    }
  }
  func show(_ sheet: Sheet3) {
    d.stop()
    d.sheet = sheet
  }
  func header(_ small: Bool) -> some View {
    VStack(spacing: 6) {
      HStack(spacing: 8) {
        if !small {
          artwork("Badge").resizable().frame(width: 37, height: 37)
          VStack(alignment: .leading, spacing: 1) {
            Text("BANDROOM").font(.system(size: 18, weight: .black, design: .serif)).tracking(1.5)
            Text("制 作 台    3.0").font(.caption2).tracking(1.8)
          }.foregroundStyle(gold)
          Divider().frame(height: 30)
        }
        Button {
          editName(1)
        } label: {
          VStack(alignment: .leading, spacing: 2) {
            Text(d.score.title).font(
              .system(size: small ? 15 : 19, weight: .semibold, design: .serif)
            ).lineLimit(1)
            Text(
              "\(d.score.parts.count) 轨   ·   \(d.score.bars.count) 小节   ·   \(clockText(d.score.duration))"
            ).font(.caption).monospacedDigit().foregroundStyle(.secondary)
          }
        }.buttonStyle(.plain)
        Spacer(minLength: 0)
        if !small { transport }
        project
        exports
        pad("演奏", "pianokeys", false, 33) { s.producing = false }
      }
      if small {
        HStack {
          transport
          Spacer()
        }
      }
    }.rack(true, band: true)
  }
  func clockText(_ sec: Double) -> String {
    String(format: "%02d:%02d", Int(sec) / 60, Int(sec) % 60)
  }
  var transport: some View {
    HStack(spacing: 5) {
      let b = d.score.bars[d.bar]
      Text(
        String(
          format: "%03d  ·  %@   %d/%d", d.bar + 1, clockText(d.score.clock.seconds(d.at)), b.n, b.d
        )
      ).lcd(14)
      pad("", "backward.end.fill", false, 33) { d.seek(0) }
      pad(
        d.progress != nil ? "\(Int((d.progress ?? 0)*100))%" : "",
        d.playing || d.progress != nil ? "stop.fill" : "play.fill", true, 34
      ) {
        if d.playing || d.progress != nil { d.stop() } else { d.bounce("play") }
      }.keyboardShortcut(.space, modifiers: [])
      pad("录音", "record.circle", false, 33) { show(.capture) }
    }
  }
  var project: some View {
    Menu {
      Button("新建空白工程") {
        d.save(version: true)
        d.install(Opus())
      }
      Button("打开工程 · JSON / MIDI / MusicXML / ABC") { d.request("project") }
      Button("从演奏台复制当前作品") {
        d.save(version: true)
        d.install(Opus.from(s.song))
      }
      Menu("示范作品") {
        Button("烟雨渡 · 江月") {
          d.attempt {
            let v = try Opus.demo()
            d.save(version: true)
            d.install(v)
          }
        }
        Button("摇滚卡农") {
          d.save(version: true)
          d.install(Opus.from(.canon()))
        }
        Button("玉阶听泉") {
          d.attempt {
            d.save(version: true)
            d.install(Opus.from(try .jade()))
          }
        }
      }
      Divider()
      Button("保存当前版本") { d.save(version: true) }.keyboardShortcut("s")
      Button("版本库和比较") { show(.versions) }
      Button("工程改名") { editName(1) }
      Button("脚本编曲 · JS") { show(.script) }
      #if os(macOS)
        Button(s.agentEnabled ? "关闭本机 Agent 控制" : "开启本机 Agent 控制") {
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
      face("工程", s.agentEnabled ? "terminal" : "folder", s.agentEnabled, 33)
    }.menuStyle(.borderlessButton).fixedSize()
  }
  var exports: some View {
    Menu {
      Button("工程 JSON · 含音频") { d.bounce("json") }
      Button("立体声 WAV · \(d.rate) Hz / \(d.bits) bit") { d.bounce("wav") }
      Button("所选轨 WAV") { d.bounce("stem") }
      Button("MIDI 文件") { d.bounce("mid") }
      Button("MusicXML") { d.bounce("musicxml") }
      Divider()
      Button("五线谱 · HTML") { d.bounce("staff") }
      Button("简谱 · HTML") { d.bounce("number") }
      Button("吉他六线谱 · HTML") { d.bounce("tab") }
    } label: {
      face("导出", "square.and.arrow.up", false, 33)
    }.menuStyle(.borderlessButton).fixedSize()
  }
  var toolbar: some View {
    HStack(spacing: 6) {
      Menu {
        Button("音频轨") {
          d.add(4)
          d.tab = 4
        }
        ForEach(Array(Set(cn.indices.map { family($0, false) })).sorted(), id: \.self) { group in
          Menu(group) {
            ForEach(cn.indices.filter { family($0, false) == group }, id: \.self) { t in
              Button(cn[t] + ([7, 8].contains(t) ? " · 实录" : "")) {
                d.add(t)
                d.tab = t == 4 ? 4 : 0
              }
            }
          }
        }
      } label: {
        face("新音轨", "plus", true, 29)
      }.menuStyle(.borderlessButton).fixedSize()
      pad("复制", "plus.square.on.square", false, 29) { d.append(d.part.duplicate()) }
      Menu {
        Button("轨道改名") { editName(2) }
        Button("上移") { d.update { $0.parts.swapAt(d.index, d.index - 1) } }.disabled(d.index == 0)
        Button("下移") { d.update { $0.parts.swapAt(d.index, d.index + 1) } }.disabled(
          d.index + 1 == d.score.parts.count)
        Button("移除", role: .destructive) { pendingDelete = true }.disabled(d.score.parts.count == 1)
      } label: {
        face("音轨", "ellipsis", false, 29)
      }.menuStyle(.borderlessButton).fixedSize()
      pad("蓝图", "point.3.connected.trianglepath.dotted", false, 29) { show(.rig) }
      pad("AU", "puzzlepiece.extension", d.part.au != nil || d.part.auInstrument != nil, 29) {
        show(.insert)
      }
      pad("导入音频", "waveform.badge.plus", false, 29) {
        d.tab = 4
        d.request("clip")
      }
      pad("脚本", "chevron.left.forwardslash.chevron.right", false, 29) { show(.script) }
      pad("版本", "clock.arrow.circlepath", false, 29) { show(.versions) }
      Divider().frame(height: 22)
      pad("", "arrow.uturn.backward", false, 29) { d.history(false) }.disabled(d.undo.isEmpty)
        .keyboardShortcut("z")
      pad("", "arrow.uturn.forward", false, 29) { d.history(true) }.disabled(d.redo.isEmpty)
        .keyboardShortcut("z", modifiers: [.shift, .command])
      pad("", "minus.magnifyingglass", false, 29) { zoom = max(1, zoom / 2) }.disabled(zoom == 1)
      Text("×\(zoom)").font(.caption.monospacedDigit()).foregroundStyle(gold)
      pad("", "plus.magnifyingglass", false, 29) { zoom = min(64, zoom * 2) }.disabled(
        zoom >= min(64, d.score.bars.count))
    }.strip().frame(height: 35)
  }
  var tabs: some View {
    HStack(spacing: 5) {
      ForEach(tools.indices, id: \.self) { i in
        pad(tools[i], symbols[i], d.tab == i, 32) { d.tab = i }
      }
    }.strip().frame(height: 38)
  }
  @ViewBuilder var editor: some View {
    switch d.tab {
    case 0: NoteEdit3(part: d.part, clock: d.score.clock, at: d.at, apply: d.apply).id(d.focus)
    case 1: Automation3(part: d.part, clock: d.score.clock, at: d.at, apply: d.apply).id(d.focus)
    case 2:
      Mixer3(score: d.score, selected: d.focus, focus: { d.focus = $0 }, apply: { d.install($0) })
    case 3: TempoPanel3(d: d)
    case 4: WaveEdit3(part: d.part, clock: d.score.clock, at: d.at, apply: d.apply).id(d.focus)
    case 5: TonePanel3(d: d)
    case 6: RoomPanel3(d: d)
    default: MasterPanel3(d: d)
    }
  }
  var footer: some View {
    HStack {
      Image(systemName: "music.note").foregroundStyle(gold)
      Text(d.part.name).bold().foregroundStyle(gold)
      Text(d.hint).foregroundStyle(.secondary)
      Spacer()
      Text(d.meters).monospacedDigit().foregroundStyle(gold)
    }.font(.caption).lineLimit(1).padding(.horizontal, 5).frame(height: 20)
  }
}
