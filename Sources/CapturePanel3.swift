import SwiftUI

private let sea3 = rgb(0x74d6bf)

private struct PanelHeader3: View {
  var icon: String
  var title: String
  var detail: String
  var body: some View {
    HStack(spacing: 12) {
      Image(systemName: icon).font(.title2).foregroundStyle(gold)
      VStack(alignment: .leading, spacing: 4) {
        Text(title).font(.headline)
        Text(detail).font(.caption).foregroundStyle(.secondary).lineLimit(1)
      }
      Spacer()
    }.padding(.vertical, 4)
  }
}

struct InsertPanel3: View {
  let part: Part3
  let apply: (Part3) -> Void
  @Environment(\.dismiss) private var dismiss
  @State private var plugins = [Plugins3.Item]()
  @State private var selected = ""
  @State private var knobs = [Plugins3.Knob]()
  @State private var values = [UInt64: Float]()
  @State private var query = ""
  @State private var status = "正在扫描已安装的效果器…"
  @State private var valid = false
  @State private var ticket = UUID()
  @State private var testing = false
  @State private var search = ""
  @State private var instrument = false
  @State private var effectDraft: String?
  @State private var sourceDraft: String?
  @State private var presets = [AUSource3.Preset]()
  private var slot: String { instrument ? "乐器" : "效果器" }
  private var savedID: String { (instrument ? sourceDraft : effectDraft) ?? "" }
  private func saveSlot() {
    if instrument { sourceDraft = encoded } else { effectDraft = encoded }
  }
  private var encoded: String? {
    guard !selected.isEmpty else { return nil }
    return Plugins3.configuration(selected, values: values)
  }
  var body: some View {
    VStack(alignment: .leading, spacing: 13) {
      PanelHeader3(
        icon: "slider.horizontal.3", title: "Audio Unit 乐器与效果",
        detail: part.name + "  ·  立体声离线处理  ·  44.1 kHz")
      if part.instrument != 4 {
        Picker(
          "插件类型",
          selection: Binding(
            get: { instrument },
            set: { mode in
              if valid { saveSlot() }
              ticket = UUID()
              instrument = mode
              selected = Plugins3.base(savedID)
              query = ""
              knobs = []
              values = [:]
              presets = []
              plugins = []
              valid = false
              scan()
            })
        ) {
          Text("插入效果").tag(false)
          Text("乐器音源").tag(true)
        }.pickerStyle(.segmented)
      }
      HStack {
        TextField("搜索插件或厂商", text: $query).textFieldStyle(.roundedBorder)
        pad("重新扫描", "arrow.clockwise", false, 30) { scan() }
      }
      Picker(slot, selection: Binding(get: { selected }, set: { choose($0) })) {
        Text(instrument ? "内置音源与轨道采样" : "无插入效果").tag("")
        if !selected.isEmpty && !plugins.contains(where: { $0.id == selected }) {
          Text("当前插件 · \(selected)").tag(selected)
        }
        ForEach(
          plugins.filter {
            $0.id == selected || query.isEmpty
              || ($0.name + " " + $0.maker).localizedCaseInsensitiveContains(query)
          }
        ) { item in
          Text(item.name + "  ·  " + item.maker).tag(item.id)
        }
      }.pickerStyle(.menu)
      if instrument, valid, !selected.isEmpty {
        if !presets.isEmpty {
          Picker(
            "原厂预设",
            selection: Binding(
              get: { values[UInt64.max].flatMap { Int(exactly:$0) } ?? -1 },
              set: { number in
                choose(
                  Plugins3.configuration(
                    selected, values: number < 0 ? [:] : [UInt64.max: Float(number)]))
              })
          ) {
            Text("默认").tag(-1)
            ForEach(presets) { preset in Text(preset.name).tag(preset.id) }
          }.pickerStyle(.menu)
        }
        if selected == AUSource3.dlsID, part.instrument != 3 {
          Picker(
            "GM 音色",
            selection: Binding<Int>(
              get: { Int(clip(values[AUSource3.gmKey] ?? 0, 0, 127)) },
              set: {
                values[AUSource3.gmKey] = Float($0)
                status = "已修改 GM 音色"
              })
          ) {
            ForEach(AUSource3.gmNames.indices, id: \.self) { n in
              Text("\(n+1)  " + AUSource3.gmNames[n]).tag(n)
            }
          }.pickerStyle(.menu)
        }
      }
      Divider()
      if knobs.count > 8 { TextField("查找参数", text: $search).textFieldStyle(.roundedBorder) }
      ScrollView {
        LazyVStack(alignment: .leading, spacing: 10) {
          if knobs.isEmpty {
            Image(systemName: "waveform.path.ecg").font(.system(size: 44)).foregroundStyle(
              sea3.opacity(0.5)
            ).frame(maxWidth: .infinity).padding(.top, 24)
            Text(
              selected.isEmpty
                ? (instrument ? "选择音源可替换离线回放与导出的音色，原轨道的采样和乐器设置会保留。" : "从上方选择效果器，参数将随工程保存。")
                : "此插件未提供可调参数或仍在载入。"
            )
            .foregroundStyle(.secondary).frame(maxWidth: .infinity).multilineTextAlignment(
              .center)
          }
          ForEach(
            knobs.filter { search.isEmpty || $0.name.localizedCaseInsensitiveContains(search) }
          ) { knob in
            parameter(knob)
          }
        }.padding(.horizontal, 3)
      }.frame(minHeight: 100)
      Text(status).foregroundStyle(valid ? sea3 : gold).font(.caption).fixedSize(
        horizontal: false, vertical: true)
      HStack {
        pad("取消") { dismiss() }
        if !selected.isEmpty {
          pad("默认值") { choose(selected) }
          pad("验证", "waveform") { test() }.disabled(!valid || testing)
        }
        Spacer()
        pad("应用", "checkmark", true) {
          var edit = part
          edit.au = instrument ? effectDraft : encoded
          edit.auInstrument = instrument ? encoded : sourceDraft
          apply(edit)
          dismiss()
        }.disabled(!valid || testing)
      }
    }.padding(18).frame(
      idealWidth: 530, maxWidth: 640, minHeight: 330, idealHeight: 540, maxHeight: 680
    )
    .background(rgb(0x171717)).preferredColorScheme(.dark).tint(gold)
    .onAppear {
      effectDraft = part.au
      sourceDraft = part.auInstrument
      selected = Plugins3.base(part.au ?? "")
      scan()
    }
    .onDisappear { ticket = UUID() }
  }
  private func parameter(_ k: Plugins3.Knob) -> some View {
    let value = Binding<Float>(
      get: { values[k.id] ?? k.initial },
      set: { v in
        if v.isFinite {
          values[k.id] = clip(v, k.low, k.high)
          status = "参数已修改 · 可验证渲染"
        }
      })
    return VStack(alignment: .leading, spacing: 3) {
      HStack {
        Text(k.name).font(.subheadline).lineLimit(2)
        Spacer()
        TextField(k.name, value: value, format: .number.precision(.fractionLength(0...5)))
          .labelsHidden().multilineTextAlignment(.trailing).monospacedDigit().frame(width: 88)
        Text(k.unit).font(.caption).foregroundStyle(.secondary)
      }
      Slider(value: value, in: k.low...k.high).accessibilityLabel(k.name)
    }.padding(10).background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 7))
  }
  private func scan() {
    let token = UUID()
    let saved = valid ? (encoded ?? "") : savedID
    let source = instrument
    ticket = token
    status = "正在扫描已安装的" + slot + "…"
    valid = false
    testing = false
    DispatchQueue.global().async {
      let list = Plugins3.list(instrument: source)
      DispatchQueue.main.async {
        guard token == ticket else { return }
        plugins = list
        choose(saved)
      }
    }
    DispatchQueue.main.asyncAfter(deadline: .now() + 8) {
      guard ticket == token else { return }
      ticket = UUID()
      status = "扫描超时，可重新扫描或移除效果"
      valid = selected.isEmpty
    }
  }
  private func choose(_ id: String) {
    selected = Plugins3.base(id)
    presets = []
    let source = instrument
    knobs = []
    values = [:]
    search = ""
    valid = selected.isEmpty
    testing = false
    let token = UUID()
    ticket = token
    guard !selected.isEmpty else {
      status = plugins.isEmpty ? "未发现可用插件，请检查系统 Audio Unit 设置" : "已发现 \(plugins.count) 个" + slot
      return
    }
    status = "正在载入插件…"
    DispatchQueue.main.asyncAfter(deadline: .now() + 14) {
      if ticket == token && !valid && status == "正在载入插件…" {
        ticket = UUID()
        status = "插件载入超时，请更换插件"
      }
    }
    DispatchQueue.global().async {
      let result = Result {
        source ? try AUSource3.inspect(id) : (try Plugins3.parameters(id), [AUSource3.Preset]())
      }
      DispatchQueue.main.async {
        guard token == ticket else { return }
        switch result {
        case .success(let params):
          knobs = params.0
          presets = params.1
          values = Plugins3.stored(id)
          valid = true
          status = "已载入 · \(params.0.count) 个可调参数" + (source ? " · 离线回放及导出生效" : "")
        case .failure(let error): status = "载入失败 · " + error.localizedDescription
        }
      }
    }
  }
  private func test() {
    guard let id = encoded else { return }
    let token = UUID()
    ticket = token
    testing = true
    let isSource = instrument
    status = isSource ? "正在离线测试音符响应…" : "正在离线测试脉冲响应…"
    DispatchQueue.global().async {
      let result = Result { () throws -> Float in
        if isSource { return try AUSource3.audition(id) }
        var source = [Float](repeating: 0, count: 44100 * 3)
        source[441] = 0.5
        return try Plugins3.process(source, id: id).reduce(Float(0)) { max($0, abs($1)) }
      }
      DispatchQueue.main.async {
        guard token == ticket else { return }
        testing = false
        switch result {
        case .success(let peak):
          status =
            peak > 0 ? String(format: "渲染通过 · 峰值 %.1f dBFS", 20 * log10(peak)) : "测试结果静音，请检查参数"
        case .failure(let e): status = "渲染失败 · " + e.localizedDescription
        }
      }
    }
    DispatchQueue.main.asyncAfter(deadline: .now() + 15) {
      if ticket == token && testing {
        ticket = UUID()
        testing = false
        status = "插件未及时响应"
      }
    }
  }
}

struct CapturePanel3: View {
  @State private var draft: Opus
  @State private var selected: UUID
  let at: Double
  let commit: (Opus) -> Void
  @Environment(\.dismiss) private var dismiss
  @Environment(\.scenePhase) private var phase
  @StateObject private var midi = Keyboard3()
  @StateObject private var recorder = Recorder3()
  @State private var input = ""
  @State private var source: UInt32 = 0
  @State private var midiChannel = 0
  @State private var channels: Set<Int> = [0]
  @State private var page = 0
  @State private var monitor = false
  @State private var through = false
  @State private var takes = [[UUID]]()
  @State private var active = 0
  @State private var changed = false
  @State private var problem = ""
  @State private var leave = false
  init(score: Opus, selected: UUID, at: Double, commit: @escaping (Opus) -> Void) {
    _draft = State(initialValue: score)
    _selected = State(
      initialValue: score.parts.contains { $0.id == selected }
        ? selected : score.parts.first?.id ?? selected)
    self.at = clip(at, 0, score.length)
    self.commit = commit
    _page = State(
      initialValue: score.parts.first(where: { $0.id == selected })?.instrument == 4 ? 1 : 0)
  }
  private var track: Part3 { draft.parts.first(where: { $0.id == selected }) ?? draft.parts[0] }
  private var rig: GuitarRig { track.rigCues.last(where: { $0.beat <= at })?.rig ?? track.rig }
  private var remaining: Double { draft.duration - draft.clock.seconds(at) }
  private var engaged: Bool { midi.running || recorder.busy }
  private var device: AudioPort3? { recorder.inputs.first(where: { $0.id == input }) }
  private var available: Int {
    var total = draft.impulses.reduce(0) { $0 + $1.count }
    for p in draft.parts {
      total += p.sample?.count ?? 0
      for clip in p.clips { total += clip.audio.count }
      for zone in p.zones { total += zone.audio.count }
    }
    return max(0, 180 * 1024 * 1024 - total)
  }
  var body: some View {
    VStack(alignment: .leading, spacing: 13) {
      PanelHeader3(
        icon: "record.circle", title: "录音室",
        detail: String(
          format: "从第 %d 小节  ·  第 %.2f 拍开始  ·  可录 %.1f 秒", draft.clock.bar(at) + 1,
          at - draft.clock.start(of: draft.clock.bar(at)) + 1, remaining))
      Picker("录制类型", selection: $page) {
        Text("MIDI 键盘").tag(0)
        Text("麦克风与声卡").tag(1)
      }.pickerStyle(.segmented).disabled(engaged)
      ScrollView {
        VStack(alignment: .leading, spacing: 14) {
          Picker(page == 0 ? "录入轨道" : "参考轨道", selection: $selected) {
            ForEach(draft.parts) { p in Text(p.name).tag(p.id) }
          }.disabled(engaged || midi.connected)
          if page == 0 { keyboard } else { microphone }
          if !takes.isEmpty { takeList }
        }.padding(.horizontal, 3).padding(.vertical, 8)
      }
      if !problem.isEmpty { Text(problem).font(.caption).foregroundStyle(gold) }
      Divider()
      HStack {
        pad("取消") { if changed { leave = true } else { dismiss() } }.disabled(engaged)
        Spacer()
        pad("写入工程", "checkmark", true) {
          do {
            commit(try draft.checked())
            dismiss()
          } catch { problem = error.localizedDescription }
        }.disabled(engaged || !changed)
      }
    }.padding(18).frame(
      idealWidth: 550, maxWidth: 660, minHeight: 290, idealHeight: 575, maxHeight: 720
    )
    .background(rgb(0x171717)).preferredColorScheme(.dark).tint(gold)
    .interactiveDismissDisabled(engaged || changed)
    .onAppear {
      midi.scan()
      recorder.scan()
    }
    .onChange(of: page) { _, _ in
      midi.disconnect()
      problem = ""
    }
    .onChange(of: input) { _, _ in channels = [0] }
    .onChange(of: selected) { _, _ in midi.disconnect() }
    .onChange(of: source) { _, _ in midi.disconnect() }
    .onChange(of: midiChannel) { _, _ in midi.disconnect() }
    .onChange(of: midi.ports.map(\.id)) { _, ids in
      if !ids.contains(source) {
        midi.disconnect()
        source = ids.first ?? 0
      }
    }
    .onChange(of: phase) { _, new in
      if new == .background {
        midi.disconnect()
        recorder.stop()
      }
    }
    .onDisappear {
      midi.disconnect()
      recorder.stop()
    }
    .confirmationDialog("放弃本次录制的内容？", isPresented: $leave, titleVisibility: .visible) {
      Button("放弃录音", role: .destructive) { dismiss() }
      Button("继续编辑", role: .cancel) {}
    }
  }

  @ViewBuilder private var keyboard: some View {
    HStack {
      Picker("输入", selection: $source) {
        Text("选择 MIDI 端口").tag(UInt32(0))
        ForEach(midi.ports) { p in Text(p.name).tag(p.id) }
      }
      Spacer()
      pad("刷新", "arrow.clockwise", false, 28) { midi.scan() }
    }.disabled(midi.connected)
    HStack {
      Picker("通道", selection: $midiChannel) {
        Text("全部").tag(0)
        ForEach(1...16, id: \.self) { i in Text("CH \(i)").tag(i) }
      }.disabled(midi.connected)
      Spacer()
      pad(midi.connected ? "断开" : "连接", "cable.connector", midi.connected) {
        if midi.connected { midi.disconnect() } else { midi.connect(source, track, midiChannel) }
      }.disabled(source == 0 || track.instrument == 4 || midi.running)
    }
    Toggle("监听内置音色", isOn: $midi.monitor).onChange(of: midi.monitor) { _, _ in midi.listen() }
    VStack(alignment: .leading, spacing: 9) {
      HStack {
        Circle().fill(midi.connected ? sea3 : Color.secondary).frame(width: 8, height: 8)
        Text(midi.label).lineLimit(2)
        Spacer()
        Image(systemName: "pianokeys").foregroundStyle(midi.pedal ? gold : Color.secondary)
      }
      Text(String(format: "%06.2f s   ·   %d 个音符", midi.elapsed, midi.count)).monospacedDigit()
        .foregroundStyle(sea3)
    }.padding(14).background(.black.opacity(0.4), in: RoundedRectangle(cornerRadius: 7))
    if track.instrument == 4 {
      Text("请选择乐器轨道录入音符。").foregroundStyle(gold)
    } else if midi.ports.isEmpty {
      Text("暂未发现输入端口。接入 USB 键盘或虚拟 MIDI 端口后点刷新。").foregroundStyle(.secondary)
    }
    Text("录制音符、力度、CC64 延音、CC11 表情和弯音。重复录制会叠加到所选轨道，超出乐器音域的键会跳过。").font(.caption).foregroundStyle(
      .secondary)
    recordButton(midi.running, midi.connected && remaining > 0) {
      if midi.running {
        midi.stop()
        return
      }
      problem = ""
      guard draft.noteCount < 100000 else {
        problem = "已达工程音符上限"
        return
      }
      midi.begin(draft.clock, at, capacity: 100000 - draft.noteCount) { part in
        if let i = draft.parts.firstIndex(where: { $0.id == part.id }), part != draft.parts[i] {
          draft.parts[i] = part
          changed = true
        }
      }
    }
  }

  @ViewBuilder private var microphone: some View {
    Group {
      HStack {
        Picker("输入", selection: $input) {
          Text("系统默认").tag("")
          ForEach(recorder.inputs) { d in Text("\(d.name) · \(d.channels) ch").tag(d.id) }
        }
        Spacer()
        pad("刷新", "arrow.clockwise", false, 28) {
          input = ""
          recorder.scan()
        }
      }
      let count = device?.channels ?? recorder.inputs.first?.channels ?? 1
      Text("录制通道  ·  每个通道独立成轨").font(.subheadline)
      LazyVGrid(columns: [GridItem(.adaptive(minimum: 58))], spacing: 6) {
        ForEach(0..<count, id: \.self) { i in
          pad("IN \(i+1)", "", channels.contains(i), 28) {
            if channels.contains(i) { channels.remove(i) } else { channels.insert(i) }
          }
        }
      }
      Toggle("耳机监听", isOn: $monitor)
      Toggle("使用参考轨道的效果器蓝图", isOn: $through)
      Text(monitor ? "请先连接耳机，避免扬声器回授。录音保留干声。" : "保留干声，启用蓝图后可在新轨继续调节。")
        .foregroundStyle(monitor ? gold : Color.secondary).font(.caption)
    }.disabled(recorder.busy)
    VStack(alignment: .leading, spacing: 9) {
      Text(recorder.status).foregroundStyle(sea3)
      ForEach(Array(recorder.levels.enumerated()), id: \.offset) { i, v in
        HStack {
          Text("IN \((channels.sorted().dropFirst(i).first ?? i)+1)").font(.caption)
          ProgressView(value: clip((20 * log10(max(0.001, v)) + 60) / 60, 0, 1)).tint(
            v > 0.98 ? Color.red : sea3)
        }
      }
      Text(
        String(format: "%06.2f s  ·  剩余 %.1f MiB", recorder.elapsed, Double(available) / 1_048_576)
      )
      .font(.caption.monospacedDigit())
    }.padding(14).frame(maxWidth: .infinity, alignment: .leading).background(
      .black.opacity(0.4), in: RoundedRectangle(cornerRadius: 7))
    recordButton(recorder.busy, !channels.isEmpty && remaining > 0 && available > 0) {
      if recorder.busy {
        recorder.stop()
        return
      }
      let list = channels.sorted()
      guard draft.parts.count + list.count <= 96 else {
        problem = "工程最多 96 轨，请减少输入通道"
        return
      }
      let board = through ? rig : nil
      problem = ""
      recorder.begin(
        input: input, channels: list, duration: remaining, bytes: available, monitor: monitor,
        rig: board
      ) { files, seconds in
        var ids = [UUID]()
        for (channel, data) in zip(list, files) {
          let name = "Take \(takes.count+1) · IN \(channel+1)"
          var p = Part3(name: name, instrument: 4)
          if let board { p.rig = board }
          p.clips = [Clip3(name: name, audio: data, start: at, duration: min(remaining, seconds))]
          ids.append(p.id)
          draft.parts.append(p)
        }
        takes.append(ids)
        use(takes.count - 1)
        changed = true
      }
    }
  }
  private func recordButton(_ running: Bool, _ ready: Bool, action: @escaping () -> Void)
    -> some View
  {
    Button(action: action) {
      Label(running ? "停止" : "开始录制", systemImage: running ? "stop.fill" : "record.circle")
        .font(.headline).frame(maxWidth: .infinity, minHeight: 40).foregroundStyle(.white)
        .background(rgb(running ? 0x993f38 : 0x236858), in: RoundedRectangle(cornerRadius: 8))
    }.buttonStyle(.plain).disabled(!running && !ready).opacity(running || ready ? 1 : 0.45)
  }
  private var takeList: some View {
    VStack(alignment: .leading, spacing: 7) {
      Text("录音版本 · 仅选中的版本发声，其余分轨静音保留").foregroundStyle(.secondary).font(.caption)
      ForEach(takes.indices, id: \.self) { i in
        let seconds =
          draft.parts.first(where: { takes[i].contains($0.id) })?.clips.first?.duration ?? 0
        pad(
          String(format: "Take %d   ·   %d 轨   %.2f s", i + 1, takes[i].count, seconds),
          i == active ? "speaker.wave.2" : "speaker.slash", i == active
        ) { use(i) }
      }
    }.disabled(engaged)
  }
  private func use(_ index: Int) {
    active = index
    for i in draft.parts.indices {
      let id = draft.parts[i].id
      if let group = takes.firstIndex(where: { $0.contains(id) }) {
        draft.parts[i].mute = group != index
      }
    }
  }
}
