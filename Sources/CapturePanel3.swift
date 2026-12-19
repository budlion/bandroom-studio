import SwiftUI

// Programme numbers mirror the system DLS bank. Localisation never changes the stored ID.
private let gmEnglish = [
  "Acoustic Grand Piano|Bright Piano|Electric Grand|Honky-tonk|Electric Piano 1|Electric Piano 2|Harpsichord|Clavinet",
  "Celesta|Glockenspiel|Music Box|Vibraphone|Marimba|Xylophone|Tubular Bells|Dulcimer",
  "Drawbar Organ|Percussive Organ|Rock Organ|Pipe Organ|Reed Organ|Accordion|Harmonica|Tango Accordion",
  "Nylon Guitar|Steel Guitar|Jazz Guitar|Clean Guitar|Muted Guitar|Overdrive Guitar|Distortion Guitar|Guitar Harmonics",
  "Acoustic Bass|Finger Bass|Pick Bass|Fretless Bass|Slap Bass 1|Slap Bass 2|Synth Bass 1|Synth Bass 2",
  "Violin|Viola|Cello|Contrabass|Tremolo Strings|Pizzicato Strings|Harp|Timpani",
  "Strings 1|Strings 2|Synth Strings 1|Synth Strings 2|Choir Aahs|Voice Oohs|Synth Voice|Orchestra Hit",
  "Trumpet|Trombone|Tuba|Muted Trumpet|French Horn|Brass Section|Synth Brass 1|Synth Brass 2",
  "Soprano Sax|Alto Sax|Tenor Sax|Baritone Sax|Oboe|English Horn|Bassoon|Clarinet",
  "Piccolo|Flute|Recorder|Pan Flute|Blown Bottle|Shakuhachi|Whistle|Ocarina",
  "Square Lead|Saw Lead|Calliope|Chiff|Charang|Voice Lead|Fifths|Bass + Lead",
  "Fantasy|Warm Pad|Polysynth|Choir Pad|Bowed Pad|Metallic Pad|Halo|Sweep",
  "Rain|Soundtrack|Crystal|Atmosphere|Brightness|Goblins|Echoes|Sci-Fi",
  "Sitar|Banjo|Shamisen|Koto|Kalimba|Bagpipe|Fiddle|Shanai",
  "Tinkle Bell|Agogo|Steel Drums|Woodblock|Taiko|Melodic Tom|Synth Drum|Reverse Cymbal",
  "Fret Noise|Breath|Seashore|Birdsong|Telephone|Helicopter|Applause|Gunshot",
].flatMap { $0.components(separatedBy: "|") }

extension StudioSkin {
  fileprivate var signal: Color { isLight ? rgb(0x14694c) : rgb(0x74d6bf) }
  fileprivate var inset: Color { isLight ? surface : .black.opacity(0.4) }
}

private struct PanelHeader3: View {
  @Environment(\.studioSkin) private var skin
  var icon: String
  var title: String
  var detail: String
  var body: some View {
    HStack(spacing: 12) {
      Image(systemName: icon).font(.title2).foregroundStyle(skin.accent)
      VStack(alignment: .leading, spacing: 4) {
        Text(title).font(.headline)
        Text(detail).font(.caption).foregroundStyle(.secondary).lineLimit(1)
      }
      Spacer()
    }.padding(.vertical, 4)
  }
}

struct InsertPanel3: View {
  @Environment(\.studioSkin) private var skin
  let part: Part3
  let apply: (Part3) -> Void
  @Environment(\.dismiss) private var dismiss
  @State private var plugins = [Plugins3.Item]()
  @State private var selected = ""
  @State private var knobs = [Plugins3.Knob]()
  @State private var values = [UInt64: Float]()
  @State private var query = ""
  @State private var status = tr("正在扫描已安装的效果器…", "Scanning effects…")
  @State private var valid = false
  @State private var ticket = UUID()
  @State private var testing = false
  @State private var search = ""
  @State private var instrument = false
  @State private var effectDraft: String?
  @State private var sourceDraft: String?
  @State private var presets = [AUSource3.Preset]()
  private var slot: String { instrument ? tr("乐器", "Instrument") : tr("效果器", "Effect") }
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
        icon: "slider.horizontal.3",
        title: tr("Audio Unit 乐器与效果", "Audio Unit instruments and effects"),
        detail: tr(part.name) + tr("  ·  立体声离线处理  ·  44.1 kHz", "  ·  Offline stereo  ·  44.1 kHz"))
      if part.instrument != 4 {
        Picker(
          tr("插件类型", "Type"),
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
          Text(tr("插入效果", "Insert effect")).tag(false)
          Text(tr("乐器音源", "Instrument")).tag(true)
        }.pickerStyle(.segmented)
      }
      HStack {
        TextField(tr("搜索插件或厂商", "Search plug-in or vendor"), text: $query).textFieldStyle(
          .roundedBorder)
        pad(tr("重新扫描", "Rescan"), "arrow.clockwise", false, 30) { scan() }
      }
      Picker(slot, selection: Binding(get: { selected }, set: { choose($0) })) {
        Text(
          instrument
            ? tr("内置音源与轨道采样", "Built-in sounds and samples") : tr("无插入效果", "No insert effect")
        ).tag("")
        if !selected.isEmpty && !plugins.contains(where: { $0.id == selected }) {
          Text(tr("当前插件 · \(selected)", "Current plug-in · \(selected)")).tag(selected)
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
            tr("原厂预设", "Factory preset"),
            selection: Binding(
              get: { values[UInt64.max].flatMap { Int(exactly: $0) } ?? -1 },
              set: { number in
                choose(
                  Plugins3.configuration(
                    selected, values: number < 0 ? [:] : [UInt64.max: Float(number)]))
              })
          ) {
            Text(tr("默认", "Default")).tag(-1)
            ForEach(presets) { preset in Text(preset.name).tag(preset.id) }
          }.pickerStyle(.menu)
        }
        if selected == AUSource3.dlsID, part.instrument != 3 {
          Picker(
            tr("GM 音色", "GM sound"),
            selection: Binding<Int>(
              get: { Int(clip(values[AUSource3.gmKey] ?? 0, 0, 127)) },
              set: {
                values[AUSource3.gmKey] = Float($0)
                status = tr("已修改 GM 音色", "GM sound changed")
              })
          ) {
            ForEach(AUSource3.gmNames.indices, id: \.self) { n in
              Text("\(n+1)  " + tr(AUSource3.gmNames[n], gmEnglish[n])).tag(n)
            }
          }.pickerStyle(.menu)
        }
      }
      Divider()
      if knobs.count > 8 {
        TextField(tr("查找参数", "Find a parameter"), text: $search).textFieldStyle(.roundedBorder)
      }
      ScrollView {
        LazyVStack(alignment: .leading, spacing: 10) {
          if knobs.isEmpty {
            Image(systemName: "waveform.path.ecg").font(.system(size: 44)).foregroundStyle(
              skin.signal.opacity(0.5)
            ).frame(maxWidth: .infinity).padding(.top, 24)
            Text(
              selected.isEmpty
                ? (instrument
                  ? tr(
                    "选择音源可替换离线回放与导出的音色，原轨道的采样和乐器设置会保留。",
                    "Choose an instrument for offline playback and export. The original samples and settings stay in your project."
                  )
                  : tr(
                    "从上方选择效果器，参数将随工程保存。",
                    "Select an effect above. Its settings will be saved with the project."))
                : tr("此插件未提供可调参数或仍在载入。", "This plug-in is loading or has no adjustable parameters.")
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
      Text(status).foregroundStyle(valid ? skin.signal : skin.accent).font(.caption).fixedSize(
        horizontal: false, vertical: true)
      HStack(spacing: 5) {
        pad(tr("取消", "Cancel")) { dismiss() }
        if !selected.isEmpty {
          pad(tr("默认值", "Reset")) { choose(selected) }
          pad(tr("验证", "Test")) { test() }.disabled(!valid || testing)
        }
        Spacer()
        pad(tr("应用", "Apply"), "checkmark", true) {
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
    .background(skin == .classic ? rgb(0x171717) : skin.panel).preferredColorScheme(skin.scheme)
    .tint(skin.accent)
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
          status = tr("参数已修改 · 可验证渲染", "Settings changed · ready to test")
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
    }.padding(10).background(
      skin.isLight ? skin.surface : Color.white.opacity(0.05),
      in: RoundedRectangle(cornerRadius: skin.radius))
  }
  private func scan() {
    let token = UUID()
    let saved = valid ? (encoded ?? "") : savedID
    let source = instrument
    ticket = token
    status =
      instrument
      ? tr("正在扫描已安装的乐器…", "Scanning instruments…") : tr("正在扫描已安装的效果器…", "Scanning effects…")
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
      status = tr("扫描超时，可重新扫描或移除效果", "Scan timed out. Rescan or clear the plug-in.")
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
      status =
        plugins.isEmpty
        ? tr(
          "未发现可用插件，请检查系统 Audio Unit 设置", "No plug-ins found. Check the system Audio Unit settings.")
        : tr("已发现 \(plugins.count) 个" + slot, "Available plug-ins · \(plugins.count)")
      return
    }
    status = tr("正在载入插件…", "Loading plug-in…")
    DispatchQueue.main.asyncAfter(deadline: .now() + 14) {
      if ticket == token && !valid && status == tr("正在载入插件…", "Loading plug-in…") {
        ticket = UUID()
        status = tr("插件载入超时，请更换插件", "Loading timed out. Try another plug-in.")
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
          status =
            tr("已载入 · \(params.0.count) 个可调参数", "Loaded · \(params.0.count) controls")
            + (source ? tr(" · 离线回放及导出生效", " · offline playback and export") : "")
        case .failure(let error):
          status = tr("载入失败 · ", "Could not load · ") + displayStatus(error.localizedDescription)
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
    status =
      isSource
      ? tr("正在离线测试音符响应…", "Testing note response offline…")
      : tr("正在离线测试脉冲响应…", "Testing impulse response offline…")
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
            peak > 0
            ? String(
              format: tr("渲染通过 · 峰值 %.1f dBFS", "Rendered · peak %.1f dBFS"), 20 * log10(peak))
            : tr("测试结果静音，请检查参数", "No signal. Check the settings.")
        case .failure(let e):
          status = tr("渲染失败 · ", "Render failed · ") + displayStatus(e.localizedDescription)
        }
      }
    }
    DispatchQueue.main.asyncAfter(deadline: .now() + 15) {
      if ticket == token && testing {
        ticket = UUID()
        testing = false
        status = tr("插件未及时响应", "Plug-in timed out")
      }
    }
  }
}

struct CapturePanel3: View {
  @Environment(\.studioSkin) private var skin
  @State private var draft: Opus
  @State private var selected: UUID
  let at: Double
  let commit: (Opus) -> Void
  @Environment(\.dismiss) private var dismiss
  @Environment(\.scenePhase) private var phase
  @StateObject private var midi = Keyboard3()
  @StateObject private var recorder = Recorder3()
  let output: String
  @State private var input = ""
  @State private var source: UInt32 = 0
  @State private var midiChannel = 0
  @State private var channels: Set<Int> = [0]
  @State private var stereo = false
  @State private var page = 0
  @State private var selection: PhraseSelection3?
  @State private var phraseBusy = false
  private var desk: Desk3?
  @State private var monitor = false
  @State private var through = false
  @State private var takes = [[UUID]]()
  @State private var active = 0
  @State private var changed = false
  @State private var problem = ""
  @State private var leave = false
  init(desk: Desk3) {
    self.init(score: desk.score, selected: desk.focus, at: desk.at, output: desk.device, commit: { desk.install($0, action: .recording) })
    self.desk = desk
    _selection = State(initialValue: PhraseSelection3(desk))
  }
  init(score: Opus, selected: UUID, at: Double, output: String = "", commit: @escaping (Opus) -> Void) {
    self.output = output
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
  private var midiActive: Bool { midi.connected || midi.connecting }
  private var device: AudioPort3? {
    input.isEmpty ? recorder.inputs.first : recorder.inputs.first(where: { $0.id == input })
  }
  private var inputCount: Int { device?.channels ?? (input.isEmpty ? 1 : 0) }
  private var canRecord: Bool {
    AudioPort3.supports(channels.sorted(), stereo: stereo, available: inputCount)
      && remaining > 0 && available > 0
  }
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
      Picker(tr("录制类型", "Source"), selection: $page) {
        Text("MIDI").tag(0)
        Text(tr("音频", "Audio")).tag(1)
        if desk != nil && !changed { Text(tr("四小节跟录", "4-bar take")).tag(2) }
      }.pickerStyle(.segmented).disabled(engaged || phraseBusy)
      if page == 2, let desk, let selection {
        PhrasePanel3(desk: desk, selection: selection, busy: $phraseBusy)
      } else {
        regularInputs
      }
    }.padding(18).frame(
      idealWidth: 550, maxWidth: 660, minHeight: 290, idealHeight: 575, maxHeight: 720
    )
    .background(skin == .classic ? rgb(0x171717) : skin.panel).preferredColorScheme(skin.scheme)
    .tint(skin.accent)
    .interactiveDismissDisabled(engaged || changed || phraseBusy)
    .onAppear {
      midi.outputUID = output
      midi.scan()
      recorder.scan()
    }
    .onChange(of: page) { _, _ in
      midi.disconnect()
      problem = ""
    }
    .onChange(of: input) { _, _ in
      stereo = false
      channels = [0]
      problem = ""
    }
    .onChange(of: selected) { _, _ in midi.disconnect() }
    .onChange(of: source) { _, _ in if midiActive { midi.disconnect() } }
    .onChange(of: midiChannel) { _, _ in midi.disconnect() }
    .onChange(of: midi.ports.map(\.id)) { _, ids in
      if !ids.contains(source) { source = 0 }
    }
    .onChange(of: phase) { _, new in
      if new == .background {
        midi.disconnect()
        recorder.stop()
      }
    }
    .onDisappear {
      midi.shutdown()
      recorder.stop()
    }
    .confirmationDialog(
      tr("放弃本次录制的内容？", "Discard these takes?"), isPresented: $leave, titleVisibility: .visible
    ) {
      Button(tr("放弃录音", "Discard recording"), role: .destructive) { dismiss() }
      Button(tr("继续编辑", "Keep editing"), role: .cancel) {}
    }
  }

  @ViewBuilder private var regularInputs: some View {
    PanelHeader3(
      icon: "record.circle", title: tr("录音室", "Recording"),
      detail: String(
        format: tr(
          "从第 %d 小节  ·  第 %.2f 拍开始  ·  可录 %.1f 秒", "Bar %d  ·  Beat %.2f  ·  %.1f s available"),
        draft.clock.bar(at) + 1,
        at - draft.clock.start(of: draft.clock.bar(at)) + 1, remaining))
    ScrollView {
      VStack(alignment: .leading, spacing: 14) {
        Picker(
          page == 0 ? tr("录入轨道", "Record to") : tr("参考轨道", "Reference track"),
          selection: $selected
        ) {
          ForEach(draft.parts) { p in Text(tr(p.name)).tag(p.id) }
        }.disabled(engaged || midiActive)
        if page == 0 { keyboard } else { microphone }
        if !takes.isEmpty { takeList }
      }.padding(.horizontal, 3).padding(.vertical, 8)
        .settle3(page)
    }
    if !problem.isEmpty { Text(problem).font(.caption).foregroundStyle(skin.accent) }
    Divider()
    HStack {
      pad(tr("取消", "Cancel")) { if changed { leave = true } else { dismiss() } }.disabled(engaged)
      Spacer()
      pad(tr("写入工程", "Add to project"), "checkmark", true) {
        do {
          if let selection, let desk { try selection.validate(desk) }
          commit(try draft.checked())
          dismiss()
        } catch { problem = displayStatus(error.localizedDescription) }
      }.disabled(engaged || !changed)
    }
  }

  @ViewBuilder private var keyboard: some View {
    HStack {
      Picker(tr("输入", "Input"), selection: $source) {
        Text(tr("选择 MIDI 端口", "Select MIDI port")).tag(UInt32(0))
        ForEach(midi.ports) { p in Text(p.name).tag(p.id) }
      }
      Spacer()
      pad(tr("刷新", "Refresh"), "arrow.clockwise", false, 28) { midi.scan() }
    }.disabled(midiActive)
    HStack {
      Picker(tr("通道", "Channel"), selection: $midiChannel) {
        Text(tr("全部", "All")).tag(0)
        ForEach(1...16, id: \.self) { i in Text("CH \(i)").tag(i) }
      }.disabled(midiActive)
      Spacer()
      if midi.connected {
        pad(tr("全部松开", "All notes off"), "stop.circle", false, 28) { midi.panic() }
      }
      pad(
        midi.connecting ? tr("取消", "Cancel") : (midi.connected ? tr("断开", "Disconnect") : tr("连接", "Connect")), "cable.connector",
        midi.connected
      ) {
        if midiActive { midi.disconnect() } else { midi.connect(source, track, midiChannel) }
      }.disabled(source == 0 || track.instrument == 4 || midi.running)
    }
    Toggle(tr("监听内置音色", "Monitor built-in sounds"), isOn: $midi.monitor).onChange(of: midi.monitor)
    { _, _ in midi.listen() }
    VStack(alignment: .leading, spacing: 9) {
      HStack {
        Circle().fill(midi.connected ? skin.signal : Color.secondary).frame(width: 8, height: 8)
        Text(displayStatus(midi.label)).lineLimit(2)
        Spacer()
        Image(systemName: "pianokeys").foregroundStyle(midi.pedal ? skin.accent : Color.secondary)
      }
      Text(
        String(
          format: tr("%06.2f s   ·   %d 个音符", "%06.2f s   ·   %d notes"), midi.elapsed, midi.count)
      ).monospacedDigit()
        .foregroundStyle(skin.signal)
    }.padding(14).background(skin.inset, in: RoundedRectangle(cornerRadius: skin.radius))
    if track.instrument == 4 {
      Text(tr("请选择乐器轨道录入音符。", "Select an instrument track to record notes.")).foregroundStyle(
        skin.accent)
    } else if midi.ports.isEmpty {
      Text(
        tr(
          "未发现 MIDI 输入。连接 USB 键盘，或将键盘的 MIDI OUT 接到声卡的 MIDI IN。",
          "Connect a USB keyboard or run MIDI OUT on the keyboard to MIDI IN on the interface.")
      ).foregroundStyle(.secondary)
    }
    Text(
      tr(
        "录制音符、力度、CC64 延音、CC11 表情和弯音。重复录制会叠加到所选轨道，超出乐器音域的键会跳过。",
        "Records notes, velocity, sustain (CC64), expression (CC11) and pitch bend. New takes overdub the selected track. Out-of-range notes are skipped."
      )
    ).font(.caption).foregroundStyle(
      .secondary)
    recordButton(midi.running, midi.connected && remaining > 0) {
      if midi.running {
        midi.stop()
        return
      }
      problem = ""
      guard draft.noteCount < 100000 else {
        problem = tr("已达工程音符上限", "Project note limit reached")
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
        Picker(tr("输入", "Input"), selection: $input) {
          Text(tr("系统默认", "System default")).tag("")
          if !input.isEmpty && device == nil {
            Text(tr("设备未连接", "Device offline")).tag(input)
          }
          ForEach(recorder.inputs) { d in Text(d.description).tag(d.id) }
        }
        Spacer()
        pad(tr("刷新", "Refresh"), "arrow.clockwise", false, 28) {
          recorder.scan()
        }
      }
      channelPicker
      if let device {
        let selected = channels.sorted().compactMap { index -> String? in
          guard device.labels.indices.contains(index), !device.labels[index].isEmpty else { return nil }
          return "IN \(index + 1) · \(device.labels[index])"
        }
        if !selected.isEmpty {
          Text(selected.joined(separator: "  /  ")).font(.caption).foregroundStyle(skin.accent)
        }
        if selected.contains(where: { $0.localizedCaseInsensitiveContains("loopback") }) {
          Text(tr("回环通道可能录入电脑声音。请检查信号来源，避免重复监听。",
            "Loopback can include system audio. Check the source and avoid monitoring it twice."))
            .font(.caption).foregroundStyle(skin.accent)
        }
      }
      Toggle(tr("耳机监听", "Headphone monitoring"), isOn: $monitor)
      Toggle(tr("使用参考轨道的效果器蓝图", "Copy the reference track’s pedal graph"), isOn: $through)
      Text(
        monitor
          ? tr(
            "请先连接耳机并关闭声卡直通监听。软件监听为单声道，录音保留所选通道的干声。",
            "Use headphones and turn off direct monitoring on the interface. Software monitoring is mono. Recording keeps the selected channels dry.")
          : tr(
            "保留干声，启用蓝图后可在新轨继续调节。",
            "Records dry audio. You can edit the copied effects on the new track.")
      )
      .foregroundStyle(monitor ? skin.accent : Color.secondary).font(.caption)
    }.disabled(recorder.busy)
    VStack(alignment: .leading, spacing: 9) {
      Text(displayStatus(recorder.status)).foregroundStyle(skin.signal)
      ForEach(Array(recorder.levels.enumerated()), id: \.offset) { i, v in
        HStack {
          Text("IN \((channels.sorted().dropFirst(i).first ?? i)+1)").font(.caption)
          ProgressView(value: clip((20 * log10(max(0.001, v)) + 60) / 60, 0, 1)).tint(
            v > 0.98 ? Color.red : skin.signal)
        }
      }
      Text(
        String(
          format: tr("%06.2f s  ·  剩余 %.1f MiB", "%06.2f s  ·  %.1f MiB available"),
          recorder.elapsed, Double(available) / 1_048_576)
      )
      .font(.caption.monospacedDigit())
    }.padding(14).frame(maxWidth: .infinity, alignment: .leading).background(
      skin.inset, in: RoundedRectangle(cornerRadius: skin.radius))
    recordButton(recorder.busy, canRecord) {
      if recorder.busy {
        recorder.stop()
        return
      }
      let list = channels.sorted()
      let paired = stereo
      guard draft.parts.count + (paired ? 1 : list.count) <= 96 else {
        problem = tr(
          "工程最多 96 轨，请减少输入通道", "The project supports up to 96 tracks. Select fewer inputs.")
        return
      }
      let board = through ? rig : nil
      problem = ""
      recorder.begin(
        input: input, channels: list, duration: remaining, bytes: available, monitor: monitor,
        rig: board, stereo: paired, output: output
      ) { files, seconds in
        var ids = [UUID]()
        for (channel, data) in zip(list, files) {
          let suffix = paired ? "–\(channel+2)" : ""
          let name = "Take \(takes.count+1) · IN \(channel+1)\(suffix)"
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
  @ViewBuilder private var channelPicker: some View {
    if inputCount == 0 {
      Text(tr("请重新连接所选声卡并刷新，或选择其他输入。", "Reconnect the interface and refresh, or select another input."))
        .foregroundStyle(skin.accent)
    } else {
      Picker(tr("录制通道", "Recording channels"), selection: $stereo) {
        Text(tr("独立单声道", "Separate mono")).tag(false)
        Text(tr("立体声对", "Stereo pair")).tag(true).disabled(inputCount < 2)
      }.pickerStyle(.segmented).onChange(of: stereo) { _, paired in
        let first = channels.min() ?? 0
        if paired {
          let pair = AudioPort3.stereoPairs(inputCount).first { $0.contains(first) }
          channels = Set(pair ?? [0, 1])
        } else {
          channels = [max(0, min(first, inputCount - 1))]
        }
      }
      if stereo {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 96))], spacing: 6) {
          ForEach(AudioPort3.stereoPairs(inputCount), id: \.self) { pair in
            pad("IN \(pair[0]+1)–\(pair[1]+1)", "", Set(pair) == channels, 30) {
              channels = Set(pair)
            }
          }
        }
        Text(tr("左右声道合录为一条立体声轨。", "Capture left and right on one stereo track."))
          .font(.caption)
      } else {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 62))], spacing: 6) {
          ForEach(0..<inputCount, id: \.self) { i in
            pad("IN \(i+1)", "", channels.contains(i), 30) {
              if channels.contains(i) { channels.remove(i) } else { channels.insert(i) }
            }
          }
        }
        Text(tr("每个选中的输入独立成轨。", "Record each selected input to its own track."))
          .font(.caption)
      }
    }
  }
  private func recordButton(_ running: Bool, _ ready: Bool, action: @escaping () -> Void)
    -> some View
  {
    Button(action: action) {
      Label(
        running ? tr("停止", "Stop") : tr("开始录制", "Start recording"),
        systemImage: running ? "stop.fill" : "record.circle"
      )
      .font(.headline).frame(maxWidth: .infinity, minHeight: 40).foregroundStyle(.white)
      .background(
        running ? rgb(0x993f38) : (skin.isLight ? skin.accent : rgb(0x236858)),
        in: RoundedRectangle(cornerRadius: skin.radius))
    }.buttonStyle(.plain).disabled(!running && !ready).opacity(running || ready ? 1 : 0.45)
  }
  private var takeList: some View {
    VStack(alignment: .leading, spacing: 7) {
      Text(
        tr(
          "录音版本 · 仅选中的版本发声，其余分轨静音保留",
          "Takes · Only the selected take plays. Other takes remain muted.")
      ).foregroundStyle(.secondary).font(.caption)
      ForEach(takes.indices, id: \.self) { i in
        let seconds =
          draft.parts.first(where: { takes[i].contains($0.id) })?.clips.first?.duration ?? 0
        pad(
          String(
            format: tr("Take %d   ·   %d 轨   %.2f s", "Take %d   ·   %d tracks   %.2f s"), i + 1,
            takes[i].count, seconds),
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
