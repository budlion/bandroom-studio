import SwiftUI

private struct Fader3: View {
  @Environment(\.studioSkin) private var skin
  let name: String
  let value: Double
  let bounds: ClosedRange<Double>
  let send: (Double) -> Void
  @State private var draft: Double?
  init(
    _ name: String, _ value: Double, _ bounds: ClosedRange<Double> = 0...1,
    _ send: @escaping (Double) -> Void
  ) {
    self.name = name
    self.value = value
    self.bounds = bounds
    self.send = send
  }
  var body: some View {
    HStack {
      Text(name).lineLimit(1).minimumScaleFactor(0.8).frame(width: 68, alignment: .leading)
      Slider(value: Binding(get: { draft ?? value }, set: { draft = $0 }), in: bounds) { active in
        if !active, let v = draft {
          send(v)
          draft = nil
        }
      }.frame(minWidth: 116)
      Text(String(format: "%.2f", draft ?? value)).monospacedDigit().foregroundStyle(skin.accent)
        .frame(
          width: 55, alignment: .trailing)
    }.font(.system(size: 13))
  }
}
struct TempoPanel3: View {
  private enum Scope { case bar, all, ramp }
  @Environment(\.studioSkin) private var skin
  @ObservedObject var d: Desk3
  @State private var draft = Bar3()
  @State private var scope = Scope.bar
  @State private var requestedBars = 4
  private var remaining: Int { d.score.bars.count - d.bar }
  private var rampCount: Int { min(requestedBars, remaining) }
  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 9) {
        ViewThatFits(in: .horizontal) {
          HStack {
            scopePicker
            navigation
          }.fixedSize()
          VStack(alignment: .leading, spacing: 5) {
            scopePicker
            navigation
          }
        }
        if scope == .ramp { rampControls } else { meterControls }
        bpm(tr("起始速度", "Start BPM"), $draft.bpm)
        bpm(tr("结束速度", "End BPM"), $draft.endBPM)
        HStack {
          pad(tr("恒速", "Constant")) { draft.endBPM = draft.bpm }
          pad(tr("应用", "Apply"), "checkmark", true) { commit() }
          if scope != .ramp {
            pad(tr("追加一小节", "Append bar"), "plus") { d.update { $0.bars.append(draft) } }
            pad(tr("移除末小节", "Remove last bar"), "minus") { d.update { _ = $0.bars.popLast() } }
              .disabled(d.score.bars.count <= 1)
          }
        }.strip().frame(height: 38)
        Text(
          scope == .ramp
            ? tr(
              "速度按四分音符拍数连续变化。保留每小节的拍号与标记，录音保持原速。",
              "Tempo changes continuously by quarter-note beat. Meters, markers and audio speed stay unchanged."
            )
            : tr(
              "BPM 以四分音符计。变拍后按原小节比例移动音符和曲线，录音保持原速。",
              "BPM counts quarter notes. Meter changes scale notes and curves within the bar. Audio keeps its original speed."
            )
        ).font(.caption).foregroundStyle(skin.isLight ? skin.muted : Color.secondary)
      }.padding(8).frame(maxWidth: 940, alignment: .leading)
    }.onAppear { reload() }
      .onChange(of: d.bar) { _, _ in reload() }
      .onChange(of: d.revision) { _, _ in reload() }
      .onChange(of: scope) { previous, next in
        if previous == .ramp || next == .ramp { reload() }
      }
  }
  private var scopePicker: some View {
    Picker(tr("应用范围", "Apply to"), selection: $scope) {
      Text(tr("当前小节", "This bar")).tag(Scope.bar)
      Text(tr("全曲", "All bars")).tag(Scope.all)
      Text(tr("跨小节变速", "Tempo ramp")).tag(Scope.ramp)
    }.pickerStyle(.segmented).labelsHidden().fixedSize()
  }
  private var navigation: some View {
    HStack {
      pad("", "chevron.left") { d.seek(d.score.clock.start(of: d.bar - 1)) }
        .accessibilityLabel(tr("上一小节", "Previous bar")).disabled(d.bar == 0)
      Text(tr("第 \(d.bar+1) 小节", "Bar \(d.bar+1)")).font(.headline).foregroundStyle(skin.accent)
        .fixedSize()
      pad("", "chevron.right") { d.seek(d.score.clock.start(of: d.bar + 1)) }
        .accessibilityLabel(tr("下一小节", "Next bar")).disabled(remaining == 1)
      if scope != .ramp {
        TextField(
          tr("段落标记", "Section marker"),
          text: Binding(get: { tr(draft.label) }, set: { draft.label = $0 })
        ).focusedValue(\.nativeText3, true).textFieldStyle(.roundedBorder).frame(idealWidth: 200, maxWidth: 200)
      }
    }
  }
  private var meterControls: some View {
    HStack {
      Stepper(tr("拍号   \(draft.n)", "Meter   \(draft.n)"), value: $draft.n, in: 1...32)
        .fixedSize()
      Text("/")
      Picker("", selection: $draft.d) {
        ForEach([1, 2, 4, 8, 16], id: \.self) { n in Text("\(n)").tag(n) }
      }.labelsHidden().frame(width: 74)
      ForEach([3, 4, 6], id: \.self) { n in
        pad(n == 6 ? "6/8" : "\(n)/4", "", draft.n == n && draft.d == (n == 6 ? 8 : 4), 26) {
          draft.n = n
          draft.d = n == 6 ? 8 : 4
        }
      }
    }.strip().frame(height: 35)
  }
  private var rampControls: some View {
    HStack {
      Stepper(
        tr("共 \(rampCount) 小节", "Bars   \(rampCount)"),
        value: Binding(get: { rampCount }, set: resizeRamp), in: 1...remaining
      ).fixedSize()
      pad(tr("至曲末", "To end"), "forward.end", false, 26) { resizeRamp(remaining) }
      if rampCount > 1 {
        Text(tr("第 \(d.bar+1)–\(d.bar+rampCount) 小节", "Bars \(d.bar+1)–\(d.bar+rampCount)"))
          .monospacedDigit().foregroundStyle(skin.accent)
      }
    }.strip().frame(height: 35)
  }
  private func resizeRamp(_ count: Int) {
    // Follow the existing map until the user sets a new target.
    if draft.endBPM == d.score.bars[d.bar + rampCount - 1].endBPM {
      draft.endBPM = d.score.bars[d.bar + count - 1].endBPM
    }
    requestedBars = count
  }
  private func reload() {
    draft = d.score.bars[d.bar]
    if scope == .ramp {
      draft.endBPM = d.score.bars[d.bar + rampCount - 1].endBPM
    }
  }
  func bpm(_ name: String, _ value: Binding<Double>) -> some View {
    HStack {
      Text(name).font(.subheadline)
      Slider(value: value, in: 20...320, step: 0.5)
      TextField("BPM", value: value, format: .number).focusedValue(\.nativeText3, true).textFieldStyle(.roundedBorder).frame(
        width: 68)
      Stepper("", value: value, in: 20...320).labelsHidden()
    }
  }
  func commit() {
    guard (20...320).contains(draft.bpm), (20...320).contains(draft.endBPM) else {
      d.error = tr("速度范围为 20 到 320", "Tempo must be between 20 and 320 BPM.")
      return
    }
    var s = d.score
    if scope == .ramp {
      d.attempt {
        try s.tempoRamp(firstBar: d.bar, count: rampCount, bpm: draft.bpm, endBPM: draft.endBPM)
        d.install(s)
      }
      return
    }
    let from = s.clock
    for i in s.bars.indices where scope == .all || i == d.bar {
      let label = s.bars[i].label
      let key = s.bars[i].keySignature
      s.bars[i] = draft
      s.bars[i].keySignature = key
      if i != d.bar { s.bars[i].label = label }
    }
    let to = s.clock
    func map(_ q: Double) -> Double {
      let i = from.bar(q)
      return to.beats[i] + (q - from.beats[i]) * to.bars[i].beats / from.bars[i].beats
    }
    for i in s.parts.indices {
      var p = s.parts[i]
      p.notes = p.notes.map { n in
        var v = n
        v.start = map(n.start)
        v.duration = map(n.start + n.duration) - v.start
        return v
      }
      p.curves = p.curves.mapValues {
        $0.map { Knot3(beat: min(to.length, map($0.beat)), value: $0.value, shape: $0.shape) }
      }
      for k in p.clips.indices { p.clips[k].start = map(p.clips[k].start) }
      p.rigCues = p.rigCues.map { RigCue3(beat: map($0.beat), rig: $0.rig) }
      s.parts[i] = p
    }
    s.rooms = s.rooms.map { RoomCue3(beat: map($0.beat), hall: $0.hall) }
    let q = map(d.at)
    d.install(s)
    if d.score == s { d.seek(q) }
  }
}

struct MasterPanel3: View {
  @Environment(\.studioSkin) private var skin
  @ObservedObject var d: Desk3
  var body: some View {
    ScrollView([.horizontal, .vertical]) {
      HStack(alignment: .top, spacing: 28) {
        VStack(alignment: .leading, spacing: 13) {
          Text(tr("母带  /  OUTPUT", "MASTER  /  OUTPUT")).font(.headline).foregroundStyle(
            skin.accent)
          field(tr("低频 dB", "Low dB"), \.lowDB, -24...24)
          field(tr("中频 dB", "Mid dB"), \.midDB, -24...24)
          field(tr("高频 dB", "High dB"), \.highDB, -24...24)
          field(tr("增益 dB", "Gain dB"), \.gainDB, -60...24)
        }.frame(width: 310)
        VStack(alignment: .leading, spacing: 13) {
          Text(tr("动态与限幅", "Dynamics and limiter")).font(.headline).foregroundStyle(skin.accent)
          field(tr("阈值 dB", "Thresh dB"), \.threshold, -80...0)
          field(tr("压缩比", "Ratio"), \.ratio, 1...40)
          field(tr("上限 dB", "Ceiling dB"), \.ceiling, -30...0)
          pad(tr("复位母带", "Reset master"), "arrow.uturn.backward") {
            d.update { $0.master = Master3() }
          }
        }.frame(width: 310)
        VStack(alignment: .leading, spacing: 13) {
          Text(displayStatus(d.meters)).lcd()
          OutputOptions3(d: d)
          HStack {
            pad(tr("测量", "Measure"), "chart.bar.xaxis") { d.bounce("meter") }
            pad(tr("导出混音", "Export mix"), "arrow.up.doc", true) { d.bounce("wav") }
          }
          Text(
            tr("内部引擎 44.1 kHz，导出时按需重采样。", "The engine renders at 44.1 kHz and resamples on export.")
          ).font(.caption).foregroundStyle(skin.isLight ? skin.muted : Color.secondary)
        }.frame(width: 282)
      }.padding(16)
    }
  }
  private func field(
    _ name: String, _ key: WritableKeyPath<Master3, Double>, _ r: ClosedRange<Double>
  ) -> some View {
    Fader3(name, d.score.master[keyPath: key], r) { v in d.update { $0.master[keyPath: key] = v } }
  }
}
struct RoomPanel3: View {
  @Environment(\.studioSkin) private var skin
  @ObservedObject var d: Desk3
  var body: some View {
    ScrollView([.horizontal, .vertical]) {
      HStack(alignment: .top, spacing: 26) {
        panel(0)
        panel(1)
        VStack(alignment: .leading, spacing: 9) {
          Text(tr("A · 场景编排", "A · Room scenes")).font(.headline).foregroundStyle(skin.accent)
          Text(
            tr(
              "场景随时间轴切换。使用混音台调节各轨发送量。",
              "Scenes follow the timeline. Adjust track sends in the mixer.")
          ).font(.caption).foregroundStyle(skin.isLight ? skin.muted : Color.secondary).fixedSize(
            horizontal: false, vertical: true)
          pad(tr("在光标写入 A", "Write A at cursor"), "plus") {
            d.update { s in
              s.rooms.removeAll { abs($0.beat - d.at) < 0.00001 }
              s.rooms.append(RoomCue3(beat: d.at, hall: s.halls[0]))
              s.rooms.sort { $0.beat < $1.beat }
            }
          }
          ForEach(d.score.rooms, id: \.beat) { r in
            HStack {
              Button(
                tr(
                  "第 \(d.score.clock.bar(r.beat)+1) 小节  ·  \(Int(r.hall.mix*100))%",
                  "Bar \(d.score.clock.bar(r.beat)+1)  ·  \(Int(r.hall.mix*100))%")
              ) {
                d.seek(r.beat)
                d.update { $0.halls[0] = r.hall }
              }
              Spacer()
              Button(tr("移除", "Remove")) { d.update { $0.rooms.removeAll { $0.beat == r.beat } } }
            }
          }
        }.frame(width: 215)
      }.padding(10)
    }
  }
  func panel(_ i: Int) -> some View {
    let id = i == 0 ? "A" : "B"
    let hasIR = !d.score.impulses[i].isEmpty
    return VStack(alignment: .leading, spacing: 8) {
      HStack {
        Text(id + "  ·  " + (hasIR ? tr("卷积空间", "Convolution") : tr("算法混响", "Algorithmic reverb")))
          .font(.headline).foregroundStyle(skin.accent)
        Spacer()
        Toggle(
          tr("启用", "Enable"),
          isOn: Binding(
            get: { d.score.halls[i].enabled }, set: { v in d.update { $0.halls[i].enabled = v } })
        ).fixedSize()
      }
      HStack {
        Menu(tr("房间预设", "Rooms")) {
          ForEach(Hall.presets.indices, id: \.self) { k in
            Button(tr(Hall.presets[k].0, Hall.presets[k].1)) {
              d.update {
                $0.halls[i] = Hall.presets[k].2
                $0.impulses[i] = Data()
              }
            }
          }
        }.frame(width: 106)
        Button(tr("导入 IR", "Import IR")) { d.request(id) }
        if hasIR {
          Button(tr("清除 IR", "Clear IR")) { d.update { $0.impulses[i] = Data() } }
        } else if let url = Bundle.main.url(forResource: "SpaceIR", withExtension: "wav") {
          Button(tr("实测 IR", "Hall IR")) {
            d.attempt {
              let ir = try Data(contentsOf: url)
              d.update { $0.impulses[i] = ir }
            }
          }
        }
      }
      fader(i, tr("返回量", "Return"), \.mix)
      Group {
        fader(i, tr("衰减", "Decay"), \.decay)
        fader(i, tr("阻尼", "Damping"), \.damping)
      }.disabled(hasIR)
      fader(i, tr("预延迟", "Pre-delay"), \.predelay)
      Text(
        hasIR
          ? tr(
            "卷积采用导入的 IR。内置实测来自德特莫尔德音乐厅。",
            "Convolution uses the loaded IR. The included IR was recorded in Detmold.")
          : tr("支持 12 秒内的单声道、立体声 IR", "Mono or stereo IR up to 12 seconds.")
      ).font(.caption)
        .foregroundStyle(
          skin.isLight ? skin.muted : Color.secondary)
    }.frame(width: 333)
  }
  private func fader(_ i: Int, _ name: String, _ key: WritableKeyPath<Hall, Double>) -> some View {
    Fader3(name, d.score.halls[i][keyPath: key]) { v in d.update { $0.halls[i][keyPath: key] = v } }
  }
}

/// The editor can share a wide window with the mixer. Only the portion
/// proposed to this panel determines which controls can sit side by side.
enum ToneLayout3 {
  case single, split, expanded

  init(width: CGFloat) {
    self = width < 600 ? .single : width < 868 ? .split : .expanded
  }

  enum Page: CaseIterable {
    case performance, samples, scenes
    var title: String {
      switch self {
      case .performance: tr("演奏参数", "Play")
      case .samples: tr("采样", "Samples")
      case .scenes: tr("场景", "Scenes")
      }
    }
  }

  var tabs: [Page] {
    switch self {
    case .single: Page.allCases
    case .split: [.samples, .scenes]
    case .expanded: []
    }
  }

  func visibleTab(_ selection: Page) -> Page {
    self == .split && selection == .performance ? .samples : selection
  }
}

struct TonePanel3: View {
  @Environment(\.studioSkin) private var skin
  @ObservedObject var d: Desk3
  var perform: () -> Void
  @State private var page = ToneLayout3.Page.performance

  #if os(iOS)
    private let row: CGFloat = 44
    private let gap: CGFloat = 0
  #else
    private let row: CGFloat = 26
    private let gap: CGFloat = 4
  #endif

  var body: some View {
    GeometryReader { proxy in
      let layout = ToneLayout3(width: proxy.size.width)
      #if os(iOS)
        let compact = true
      #else
        let compact = proxy.size.height < 218
      #endif
      HStack(alignment: .top, spacing: 10) {
        if layout != .single {
          ScrollView { performance(compact: compact) }
          Divider()
        }
        if layout == .expanded {
          ScrollView { samples(compact: compact) }
          Divider()
          ScrollView { scenes }
        } else {
          let selected = layout.visibleTab(page)
          VStack(spacing: gap) {
            HStack(spacing: 4) {
              ForEach(layout.tabs, id: \.self) { tab in
                Button {
                  page = tab
                } label: {
                  Text(tab.title).font(.subheadline.bold()).lineLimit(1).minimumScaleFactor(0.75)
                    .frame(maxWidth: .infinity, minHeight: row)
                    .foregroundStyle(tab == selected ? skin.onAccent : skin.text)
                    .background(tab == selected ? skin.accent : skin.surface,
                                in: RoundedRectangle(cornerRadius: 8))
                    .contentShape(Rectangle())
                }.buttonStyle(StudioPress3())
                  .accessibilityAddTraits(tab == selected ? .isSelected : [])
              }
            }
            ScrollView {
              switch selected {
              case .performance: performance(compact: compact)
              case .samples: samples(compact: compact)
              case .scenes: scenes
              }
            }.id(selected)
          }.frame(maxWidth: .infinity)
        }
      }.padding(.horizontal, 8).padding(.vertical, 2)
    }
  }

  private func performance(compact: Bool) -> some View {
    let p = d.part
    let instrument = tr(cn[p.instrument], en[p.instrument])
    let name = tr(p.name)
    return VStack(alignment: .leading, spacing: gap) {
      HStack(spacing: 5) {
        if compact {
          if p.instrument == 0 { voice } else { partName(name, instrument) }
          play(iconOnly: true)
          routing(iconOnly: true)
        } else {
          partName(name, instrument)
          play(iconOnly: false)
        }
      }.frame(minHeight: row)
      if !compact && p.instrument == 0 { voice }
      ForEach(0..<3, id: \.self) { i in
        Fader3(
          [tr("力度", "Velocity"), tr("亮度", "Brightness"), tr("延音", "Sustain")][i], p.tone[i]
        ) { v in d.change { $0.tone[i] = v } }.frame(minHeight: row)
      }
      if !compact { HStack(spacing: 4) { routing(iconOnly: false) } }
    }.frame(maxWidth: .infinity, alignment: .leading)
  }
  private func partName(_ name: String, _ instrument: String) -> some View {
    Text(name.isEmpty ? instrument : name)
      .font(.headline).foregroundStyle(skin.accent).lineLimit(1).help(instrument)
      .frame(maxWidth: .infinity, alignment: .leading)
  }
  private var voice: some View {
    Picker(
      tr("音色", "Voice"),
      selection: Binding(get: { d.part.piano }, set: { v in d.change { $0.piano = v } })
    ) {
      ForEach(PianoVoice.allCases, id: \.self) { item in
        Text(tr(item.title(false), item.title(true))).tag(item)
      }
    }.pickerStyle(.menu).lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
  }
  private func play(iconOnly: Bool) -> some View {
    let title = tr("乐器演奏", "Play instruments")
    return pad(iconOnly ? "" : title, "pianokeys", true, row, perform).fixedSize()
      .accessibilityLabel(title).help(title)
  }
  @ViewBuilder private func routing(iconOnly: Bool) -> some View {
    let units = tr("AU 乐器与效果", "Audio Units")
    let graph = tr("效果蓝图", "Pedal graph")
    pad(iconOnly ? "" : units, "puzzlepiece.extension",
        d.part.au != nil || d.part.auInstrument != nil, row) { d.sheet = .insert }
      .accessibilityLabel(units).help(units)
    pad(iconOnly ? "" : graph, "arrow.triangle.branch", false, row) { d.sheet = .rig }
      .accessibilityLabel(graph).help(graph)
  }
  private var layers: some View {
    let count = d.part.zones.count
    return Text(tr("\(count) 层", count == 1 ? "1 layer" : "\(count) layers"))
      .font(.caption.weight(.medium)).foregroundStyle(skin.muted)
      .padding(.horizontal, 6).padding(.vertical, 3).background(skin.surface, in: Capsule())
  }
  private func samples(compact: Bool) -> some View {
    let p = d.part
    return VStack(alignment: .leading, spacing: compact ? 1 : gap) {
      if !compact {
        HStack {
          Text(tr("多重采样", "Multisamples")).font(.headline).foregroundStyle(skin.accent)
          layers
        }.frame(minHeight: 24)
      }
      Stepper(value: $d.assetRoot, in: 0...127) {
        parameter(tr("样本根音", "Root note"), pitch(d.assetRoot))
      }.frame(minHeight: row)
      Stepper(value: $d.assetVelocity, in: 1...127) {
        parameter(tr("力度上限", "Max velocity"), "\(d.assetVelocity)")
      }.frame(minHeight: row)
      HStack(spacing: 4) {
        if compact { layers }
        if [7, 8].contains(p.instrument) {
          pad(tr("载入实录", "Samples"), "", false, row) { d.change { $0.zones = Library3.zones(p.instrument) } }
        }
        pad(tr("导入采样层", "Add layer"), "waveform.badge.plus", false, row) { d.request("zone") }
      }
      HStack {
        pad(tr("恢复默认音库", "Reset bank"), "", false, row) {
          d.change {
            $0.zones = []
            $0.sample = nil
          }
        }.disabled(p.zones.isEmpty && p.sample == nil)
        Text(tr("相同根音和力度上限的层会被替换。", "Matching root and velocity replace a layer."))
          .font(.caption).foregroundStyle(skin.muted).fixedSize(
            horizontal: false, vertical: true)
      }
    }.frame(maxWidth: .infinity, alignment: .leading)
  }
  private var scenes: some View {
    let p = d.part
    return VStack(alignment: .leading, spacing: gap) {
      Text(tr("轨道效果场景", "Rig scenes")).font(.headline).foregroundStyle(skin.accent).frame(
        minHeight: 24)
      Menu(tr("载入效果器预设", "Rig presets")) {
        ForEach(GuitarRig.presets.indices, id: \.self) { i in
          Button(tr(GuitarRig.presets[i].0, GuitarRig.presets[i].1)) {
            d.change { $0.rig = GuitarRig.presets[i].2 }
          }
        }
      }
      pad(tr("在光标写入蓝图", "Write rig at cursor"), "plus", false, row) {
        d.change { p in
          p.rigCues.removeAll { abs($0.beat - d.at) < 0.00001 }
          p.rigCues.append(RigCue3(beat: d.at, rig: p.rig))
          p.rigCues.sort { $0.beat < $1.beat }
        }
      }
      if p.rigCues.isEmpty {
        Text(
          tr(
            "移动光标，然后写入当前效果器设置。播放到这里时将自动切换。",
            "Move the cursor and write the current rig to switch effects at that beat.")
        )
        .font(.callout).foregroundStyle(skin.muted).fixedSize(
          horizontal: false, vertical: true)
      }
      ForEach(p.rigCues, id: \.beat) { cue in
        HStack {
          Button(
            String(
              format: tr("%.2f 拍 · %d 个效果器", "Beat %.2f · %d pedals"), cue.beat,
              cue.rig.pedals.count)
          ) {
            d.seek(cue.beat)
            d.change { $0.rig = cue.rig }
          }
          Spacer()
          Button(tr("移除", "Remove")) {
            d.change { $0.rigCues.removeAll { $0.beat == cue.beat } }
          }
        }
      }
    }.frame(maxWidth: .infinity, alignment: .leading)
  }
  private func parameter(_ name: String, _ value: String) -> some View {
    HStack {
      Text(name).lineLimit(1).minimumScaleFactor(0.8)
      Spacer(minLength: 4)
      Text(value).monospacedDigit().foregroundStyle(skin.accent)
    }
  }
}

struct OutputOptions3: View {
  @ObservedObject var d: Desk3
  var preferences: PreferenceHistory3? = nil
  @State private var devices = [AudioPort3]()
  var body: some View {
    #if os(macOS)
      HStack {
        Picker(
          tr("音频输出", "Audio output"),
          selection: Binding(
            get: { d.device },
            set: { id in
              d.stop()
              d.device = id
            })
        ) {
          Text(tr("系统默认", "System default")).tag("")
          if !d.device.isEmpty && !devices.contains(where: { $0.id == d.device }) {
            Text(tr("设备未连接", "Device offline")).tag(d.device)
          }
          ForEach(devices) { p in Text(p.description).tag(p.id) }
        }
        Button {
          refresh()
        } label: {
          Image(systemName: "arrow.clockwise")
        }.accessibilityLabel(tr("刷新设备", "Refresh devices"))
      }.onAppear { refresh() }
    #endif
    Picker(tr("WAV 采样率", "WAV rate"), selection: preferences?.track($d.rate) ?? $d.rate) {
      ForEach([44100, 48000, 96000], id: \.self) { v in Text("\(String(v)) Hz") }
    }
    Picker(tr("位深", "Bit depth"), selection: preferences?.track($d.bits) ?? $d.bits) {
      Text("16 bit").tag(16)
      Text("24 bit").tag(24)
      Text("32 float").tag(32)
    }
    WAVTailPicker3(d: d, preferences: preferences)
  }
  private func refresh() {
    DispatchQueue.global(qos: .utility).async {
      let list = AudioPort3.list(outputs: true)
      DispatchQueue.main.async { devices = list }
    }
  }
}
