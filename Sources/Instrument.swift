import SwiftUI

#if os(macOS)
  private struct StageOutput: View {
    @ObservedObject var s: Studio
    @ObservedObject var desk: Desk3
    let devices: [AudioPort3]
    var body: some View {
      Picker(tr("音频输出", "Audio output"), selection: Binding(
        get: { desk.device },
        set: { uid in
          guard uid != desk.device, !s.running, s.held.isEmpty else { return }
          if s.practice == nil { s.stop() } else { s.pausePractice() }
          desk.device = uid
          s.audio.chooseOutput(uid) { try AudioPort3.route($0, to: uid) }
        })
      ) {
        Text(tr("系统默认", "System default")).tag("")
        if !desk.device.isEmpty && !devices.contains(where: { $0.id == desk.device }) {
          Text(tr("设备不可用", "Unavailable")).tag(desk.device)
        }
        ForEach(devices) { device in Text(device.name).tag(device.id) }
      }.disabled(s.running || !s.held.isEmpty)
    }
  }
#endif

private struct PerformanceMIDI: View {
  @ObservedObject var s: Studio
  @Environment(\.scenePhase) private var phase
  @StateObject private var input = Keyboard3()
  @State private var showing = false
  var compact = false
  var buttonHeight: CGFloat = 28
  @State private var source: UInt32 = 0
  @State private var channel = 0
  @State private var outputs = [AudioPort3]()
  private var engaged: Bool { input.connected || input.connecting }
  private func refresh() {
    input.scan()
    #if os(macOS)
      DispatchQueue.global(qos: .utility).async {
        let ports = AudioPort3.list(outputs: true)
        DispatchQueue.main.async { outputs = ports }
      }
    #endif
  }
  var body: some View {
    pad(compact ? "" : "MIDI", s.midiPedals.isEmpty ? "cable.connector" : "pianokeys", input.connected, buttonHeight) {
      refresh()
      showing = true
    }
    .accessibilityLabel(tr("MIDI 键盘", "MIDI keyboard"))
    .accessibilityValue(displayStatus(input.label))
    .popover(isPresented: $showing) { settings }
    .onChange(of: input.ports.map(\.id)) { _, ids in
      if !ids.contains(source) { source = 0 }
    }
    .onChange(of: input.connected) { _, connected in
      guard connected else { return }
      do {
        try s.audio.start()
        s.silent = s.audio.silent
      } catch {
        input.disconnect()
        s.alert = error.localizedDescription
      }
    }
    .onChange(of: s.acceptsPerformanceMIDI) { _, active in
      if !active && engaged {
        input.panic()
        s.releaseMIDI()
      }
    }
    .onChange(of: s.practice != nil) { _, _ in
      if engaged {
        input.panic()
        s.releaseMIDI()
      }
    }
    .onChange(of: phase) { _, state in
      if state != .active {
        showing = false
        input.shutdown()
      }
    }
    .onDisappear { input.shutdown() }
  }
  private var settings: some View {
    VStack(alignment: .leading, spacing: 14) {
      HStack {
        Text(tr("MIDI 键盘", "MIDI keyboard")).font(.headline)
        Spacer()
        Button(tr("完成", "Done")) { showing = false }
      }
      Picker(tr("输入", "Input"), selection: $source) {
        Text(tr("选择 MIDI 端口", "Select MIDI port")).tag(UInt32(0))
        ForEach(input.ports) { port in Text(port.name).tag(port.id) }
      }.disabled(engaged)
      Picker(tr("通道", "Channel"), selection: $channel) {
        Text(tr("全部", "All")).tag(0)
        ForEach(1...16, id: \.self) { ch in Text("CH \(ch)").tag(ch) }
      }.disabled(engaged)
      #if os(macOS)
        if let desk = s.desk {
          StageOutput(s: s, desk: desk, devices: outputs).disabled(engaged)
        }
      #endif
      Text(input.ports.isEmpty
        ? tr("连接键盘后刷新端口。", "Connect your keyboard and refresh the ports.")
        : displayStatus(input.label)).font(.callout)
      if !s.midiPedals.isEmpty {
        Label(tr("延音踏板按下", "Sustain pedal down"), systemImage: "pianokeys")
      }
      HStack {
        if engaged {
          Button(tr("断开", "Disconnect")) { input.disconnect() }
          Button(tr("全部松开", "All notes off")) {
            input.panic()
            s.releaseMIDI()
          }
        } else {
          Button(tr("刷新", "Refresh")) { refresh() }
          Button(tr("连接", "Connect")) {
            s.bindPerformanceMIDI(input)
            input.connect(source, Part3(name: s.name(s.track), instrument: s.track), channel)
          }.disabled(source == 0)
        }
      }.buttonStyle(.bordered)
    }.frame(width: 265).padding().presentationCompactAdaptation(.popover)
  }
}

let shapes = [
  "C": "x32010", "D": "xx0232", "E": "022100", "F": "133211", "G": "320003", "A": "x02220",
  "B": "x24442", "Am": "x02210", "Bm": "x24432", "Dm": "xx0231", "Em": "022000", "C7": "x32310",
  "G7": "320001", "A7": "x02020", "D7": "xx0212", "E7": "020100",
]
enum PianoWindow3 {
  static let manualWidth: CGFloat = 52 * 33
  static let dialsWidth: CGFloat = 190
  static let gap: CGFloat = 8

  static func fitsDials(width: CGFloat, large: Bool, pinned: Bool) -> Bool {
    pinned || large || width < manualWidth || width - dialsWidth - gap >= manualWidth
  }

  static func autoSplit(width: CGFloat, short: Bool) -> Bool {
    width < (short ? 1100 : 750)
  }

  static func notes(octave: Int, window: Int, large: Bool, width: CGFloat = 0) -> [Int] {
    if large {
      let first = clip(octave * 12, 21, 84)
      return Array(first...(first + 24))
    }
    // A full manual needs 52 white keys with at least 33 points per key.
    if width >= manualWidth { return Array(21...108) }
    let start = [21, 24, 36, 48, 60, 61][clip(window, 0, 5)]
    return Array(start..<(start + 48))
  }
}

/// Keyboard and string art occupies space above the playing surface, never over a hit zone.
struct PlayingArea3 {
  let height: CGFloat
  let split, compact: Bool
  var art: CGFloat { compact || height < 360 ? 0 : split ? 32 : 56 }
  var playable: CGFloat { height - art }

  // The top 61% of a white key is shared with the black keys in keys(_:_:_:_:).
  static func labelBand(_ key: CGRect, hints: Bool) -> (name: CGRect, hint: CGFloat) {
    let clear = key.height * 0.39
    let hint = hints ? min(18, max(0, (clear - 5) / 2)) : 0
    let band = CGRect(x: key.minX, y: key.maxY - clear + 2, width: key.width,
      height: max(0, clear - hint - 6))
    return (band, hint)
  }
}

struct Instrument: View {
  static let keyHintsPreference = "bandroom.piano.keyHints"
  @AppStorage(Instrument.keyHintsPreference) private var showKeyHints = false
  @AppStorage("bandroom.piano.doubleLarge") private var doubleLarge = true
  @State private var options = false
  @AppStorage("bandroom.piano.singleLarge") private var singleLarge = false
  @AppStorage("bandroom.piano.pinDials") private var pinDials = false
  @ObservedObject var s: Studio
  @Environment(\.studioSkin) private var skin
  @Binding var computerOctave: Int
  var focusedKeys = false
  var floatingPedals = false
  var compactStage = false
  private var buttonHeight: CGFloat { compactStage ? 44 : 28 }
  @State private var pedals = false
  var t: Int { s.track }
  var classical: Bool { s.song.genre == .classical }
  var electric: Bool { t == 1 && (s.song.rig.source == .electric || s.song.rig.source == .muted) }
  var pluck: Bool { s.strings && [6, 7].contains(t) }
  private func notes(_ split: Bool, width: CGFloat) -> [Int] {
    if let lesson = s.practice, t == 0 {
      return Array((lesson.register * 12)...(lesson.register * 12 + 24))
    }
    if t == 0 {
      return PianoWindow3.notes(octave: computerOctave, window: s.oct, large: split ? doubleLarge : singleLarge, width: width)
    }
    return (low[t]...high[t]).filter {
      !pluck || (t == 6 ? !black($0) : [2, 4, 6, 9, 11].contains($0 % 12))
    }
  }
  var body: some View {
    GeometryReader { g in
      let split = s.practice == nil && t == 0 &&
        (s.split ?? PianoWindow3.autoSplit(width: g.size.width, short: floatingPedals))
      let large = split ? doubleLarge : singleLarge
      let wide = s.practice == nil && g.size.width > 970 && g.size.height >= 336 && !focusedKeys &&
        (t != 0 || PianoWindow3.fitsDials(width: g.size.width, large: large, pinned: pinDials))
      let w = max(1, g.size.width - (wide ? PianoWindow3.dialsWidth + PianoWindow3.gap : 0))
      VStack(alignment: .leading, spacing: focusedKeys ? 0 : compactStage ? 2 : 6) {
        // Keep the connected MIDI input alive when hiding the toolbar.
        toolbar(split, width: w).strip()
          .frame(height: focusedKeys ? 0 : nil).clipped()
          .allowsHitTesting(!focusedKeys).accessibilityHidden(focusedKeys)
        HStack(spacing: PianoWindow3.gap) {
          GeometryReader { box in
            let h = max(1, box.size.height)
            if t == 3 {
              drum(w, h)
            } else if t == 1 || t == 2 {
              neck(w, h)
            } else if t == 4 {
              voice
            } else {
              keyboard(w, h, split)
            }
          }.frame(width: w).background(skin == .classic ? Color.black : skin.base)
            .settle3(split, travel: 0)
            .settle3(split ? doubleLarge : singleLarge, travel: 0)
            .clipShape(RoundedRectangle(cornerRadius: skin.isCandy ? 14 : 8))
          if wide { Dials(s: s).frame(width: PianoWindow3.dialsWidth) }
        }
        if !focusedKeys && !floatingPedals && g.size.height > 310 && t != 4 &&
          s.practice == nil && (t != 0 || showKeyHints) {
          Text(t == 3 ? s.l("鼓组 · A S D F G H J K Q W E", "Kit · A S D F G H J K Q W E") : keyHint)
            .font(.caption2).foregroundStyle(.secondary).lineLimit(1).fixedSize().strip()
        }
      }
    }.padding(compactStage ? 3 : 8).background(
      skin == .classic ? rgb(classical ? 0x0d1713 : 0x171211) : skin.panel,
      in: RoundedRectangle(cornerRadius: skin.isCandy ? 18 : 10))
  }
  var keyHint: String {
    s.l(
      "白键 A–K / Q–I  ·  黑键 C V B N M / 2 3 5 6 7  ·  Shift 升半音  ·  Z / X 换八度",
      "White A–K / Q–I   ·   Black C V B N M / 2 3 5 6 7   ·   Shift for sharps   ·   Z / X octave")
  }
  var keyControls: some View {
    let mapping = PerformanceKeys(track: t)
    return HStack(spacing: 4) {
      Image(systemName: "keyboard").foregroundStyle(.secondary)
      pad("", "minus", false, 24) { computerOctave -= 1 }.disabled(computerOctave <= mapping.lower)
      Text(pitch(computerOctave * 12)).monospacedDigit().font(.caption.bold()).frame(minWidth: 24)
      pad("", "plus", false, 24) { computerOctave += 1 }.disabled(computerOctave >= mapping.upper)
    }.help(keyHint)
  }
  var pianoSelector: some View {
    Menu {
      ForEach(PianoVoice.allCases, id: \.rawValue) { preset in
        Button {
          if preset != s.song.piano {
            s.releaseAll()
            s.snapshot(.tone)
            s.song.piano = preset
          }
        } label: {
          if s.song.piano == preset {
            Label(preset.title(s.enMode), systemImage: "checkmark")
          } else {
            Text(preset.title(s.enMode))
          }
        }
      }
    } label: {
      face(s.song.piano.title(s.enMode), "pianokeys", true, buttonHeight)
    }.fixedSize().help(s.l("切换钢琴音色", "Choose piano sound"))
  }
  private func movePiano(_ direction: Int) {
    s.oct = clip(s.oct + direction, 0, 5)
    computerOctave = PerformanceKeys(track: 0).suggested(s.oct)
  }
  private func pianoSize(_ split: Bool, width: CGFloat, icons: Bool = false) -> some View {
    let large = split ? doubleLarge : singleLarge
    let range = notes(split, width: width)
    let entire = range.count == 88
    let rangeLabel = pitch(range.first!) + "–" + pitch(range.last!)
    return HStack(spacing: width < 335 ? 2 : 5) {
      pad(icons ? "" : split ? s.l("单排", "Single") : s.l("双排", "Double"), "rectangle.split.1x2", icons && split, buttonHeight) {
        s.releaseAll()
        s.split = !split
      }.contextMenu { Button(s.l("自动", "Auto")) { s.releaseAll(); s.split = nil } }
        .accessibilityLabel(split ? s.l("切换到单排", "Switch to single row") : s.l("切换到双排", "Switch to double row"))
      pad(icons ? "" : large ? s.l("缩小", "Smaller") : s.l("放大", "Larger"),
          large ? "minus.magnifyingglass" : "plus.magnifyingglass", false, buttonHeight) {
        s.releaseAll()
        if split { doubleLarge.toggle() } else { singleLarge.toggle() }
      }.accessibilityLabel(large ? s.l("缩小琴键", "Smaller keys") : s.l("放大琴键", "Larger keys"))
      pad("", "chevron.left", false, buttonHeight) {
        s.releaseAll()
        if large { computerOctave -= 1 } else { movePiano(-1) }
      }.disabled(entire || (large ? computerOctave <= PerformanceKeys(track: 0).lower : s.oct == 0))
        .accessibilityLabel(s.l("降低八度", "Lower octave"))
        .accessibilityValue(rangeLabel)
      if width >= 335 { Text(rangeLabel).font(.caption).monospacedDigit().fixedSize() }
      pad("", "chevron.right", false, buttonHeight) {
        s.releaseAll()
        if large { computerOctave += 1 } else { movePiano(1) }
      }.disabled(entire || (large ? computerOctave >= PerformanceKeys(track: 0).upper : s.oct == 5))
        .accessibilityLabel(s.l("升高八度", "Higher octave"))
        .accessibilityValue(rangeLabel)
    }
  }
  private var pianoOptions: some View {
    VStack(alignment: .leading, spacing: 12) {
      HStack {
        pianoSelector
        Spacer()
        Button(s.l("完成", "Done")) { options = false }
      }
      HStack {
        pad(s.l("练一句", "Practice"), "ear", false, 32) {
          options = false
          s.openPractice()
        }.disabled(s.rec || s.running)
        pad(s.l("电脑键位", "Key hints"), "keyboard", showKeyHints, 32) {
          showKeyHints.toggle()
        }.accessibilityValue(showKeyHints ? s.l("开", "On") : s.l("关", "Off"))
      }
      HStack {
        pad(s.l("延音", "Hold"), "", s.sustain, 30) { s.sustain.toggle() }
        Spacer()
        keyControls
      }
      HStack {
        Text(s.l("力度", "Velocity"))
        Slider(value: Binding(get: { Double(s.velocity) }, set: { s.velocity = Int($0) }), in: 1...127, step: 1)
          .accessibilityLabel(s.l("力度", "Velocity"))
        Text("\(s.velocity)").monospacedDigit()
      }
      pad(s.l("音色", "Tone"), "slider.horizontal.3", false, 30) {
        options = false
        s.sheet = "tone"
      }
    }.frame(width: 248).padding().presentationCompactAdaptation(.popover)
  }
  func toolbar(_ split: Bool, width: CGFloat) -> some View {
    let compact = t == 0 && s.practice == nil && width < 1250
    let condensed = t != 0 && t != 4 && (compactStage || width < (t == 1 && s.strum ? 1030 : 750))
    return HStack(spacing: compact ? (width < 335 ? 2 : 4) : 7) {
      if t != 4 {
        PerformanceMIDI(s: s, compact: (compact || condensed) && width < 395, buttonHeight: buttonHeight)
      }
      if t == 1 {
        pad(width < 425 ? "" : s.l("效果器", "Pedals"), "switch.2", floatingPedals ? pedals : s.showBoard, 28) {
          if floatingPedals { pedals = true } else { s.showBoard.toggle() }
        }.accessibilityLabel(s.l("效果器", "Pedals"))
          .popover(isPresented: $pedals) {
            Pedalboard(s: s).frame(width: min(570, max(240, width - 66)), height: 182)
              .padding(8).background(skin.panel).presentationCompactAdaptation(.popover)
          }
          .onChange(of: floatingPedals) { _, _ in pedals = false }
      }
      if compact {
        pianoSize(split, width: width, icons: width < 550)
        if width >= 680 { pianoSelector }
        if width >= 850 {
          pad(s.l("练一句", "Practice"), "ear", false, buttonHeight) { s.openPractice() }
            .disabled(s.rec || s.running)
        }
        pad(width < 410 ? "" : s.l("更多", "More"), "ellipsis.circle", options, buttonHeight) { options = true }
          .accessibilityLabel(s.l("音色、键位与练习", "Piano sound, key hints and practice"))
          .popover(isPresented: $options) { pianoOptions }
      } else if t == 0 {
        if s.practice == nil {
          pianoSelector
          pianoSize(split, width: width)
          pad(s.l("练一句", "Practice"), "ear", false, 28) { s.openPractice() }
            .disabled(s.rec || s.running)
        }
        let label = s.l("在钢琴上显示电脑键位", "Show computer keys on the piano")
        let visible = s.practice?.showKeys ?? showKeyHints
        pad(s.l("电脑键位", "Key hints"), visible ? "checkmark" : "keyboard", visible, 28) {
          if s.practice == nil { showKeyHints.toggle() }
          else { s.practice?.showKeys.toggle() }
        }
        .accessibilityLabel(label)
        .accessibilityValue(visible ? s.l("开", "On") : s.l("关", "Off"))
        .help(label)
      } else if condensed {
        if t == 1 || t == 2 {
          stringControls(compact: true)
        } else {
          if !s.full { Text(s.name(t)).font(.headline).foregroundStyle(skin.accent) }
          if t != 3 { keyMode }
        }
        pad(width < 460 ? "" : s.l("更多", "More"), "ellipsis.circle", options, buttonHeight) { options = true }
          .accessibilityLabel(s.l("更多乐器控制", "More instrument controls"))
          .popover(isPresented: $options) {
            VStack(spacing: 12) {
              Text(s.name(t)).font(.headline).foregroundStyle(skin.accent)
              if t == 1 && s.strum { HStack { chordShape } }
              if t != 3 { keyControls }
              HStack { velocity }
              pad(s.l("音色", "Tone"), "slider.horizontal.3", false, 30) {
                options = false
                s.sheet = "tone"
              }
            }.padding().presentationCompactAdaptation(.popover)
          }
      } else {
        Text(
          ([
            1: s.song.rig.source.title(s.enMode).uppercased(), 2: "ELECTRIC BASS", 3: "STUDIO KIT",
            6: "CONCERT HARP",
          ][t] ?? en[t].uppercased())
        )
        .tracking(1.3).font(
          .system(
            size: 15, weight: .black,
            design: skin.isCandy ? .rounded : classical ? .serif : .default)
        ).foregroundStyle(skin.accent)
      }
      if let lesson = s.practice {
        Text(pitch(lesson.register * 12) + " – " + pitch(lesson.register * 12 + 24)).font(.caption)
      } else if !compact && !condensed {
        instrumentOptions
        if t == 0 {
          let label = s.l("固定音色旋钮", "Pin tone dials")
          pad("", pinDials ? "pin.fill" : "pin", pinDials, 28) { pinDials.toggle() }
            .accessibilityLabel(label).accessibilityValue(pinDials ? s.l("开", "On") : s.l("关", "Off"))
            .help(label)
        }
      }
    }
  }
  @ViewBuilder private var keyMode: some View {
    if [6, 7].contains(t) {
      pad(pluck ? s.l("键盘", "Keys") : s.l("弦列", "Strings"), "", false, buttonHeight) { s.strings.toggle() }
    }
    if t != 0 {
      pad("", "magnifyingglass", s.magnify, buttonHeight) { s.magnify.toggle() }
        .accessibilityLabel(s.l("放大乐器", "Magnify instrument"))
    }
    pad(s.l("延音", "Hold"), "", s.sustain, buttonHeight) { s.sustain.toggle() }
  }
  @ViewBuilder private var chordShape: some View {
    ForEach(0..<6, id: \.self) { i in
      Menu {
        ForEach(-1...24, id: \.self) { j in Button(j < 0 ? "×" : "\(j)") { s.shape[i] = j } }
      } label: {
        Text(s.shape[i] < 0 ? "×" : "\(s.shape[i])").foregroundStyle(skin.accent)
      }.fixedSize()
    }
  }
  @ViewBuilder private func stringControls(compact: Bool) -> some View {
    if t == 1 {
      pad(s.strum ? s.l("指板", "Frets") : s.l("扫弦", "Strum"), "", s.strum, 25) { s.strum.toggle() }
    }
    if t == 1 && s.strum {
      Menu {
        ForEach(shapes.keys.sorted(), id: \.self) { name in
          Button(name) { s.shape = shapes[name]!.reversed().map { Int(String($0)) ?? -1 } }
        }
      } label: {
        face(s.l("和弦", "Chord"), "chevron.down", false, 25)
      }.fixedSize()
      if !compact { chordShape }
    }
    if t == 1 || t == 2 {
      Menu {
        ForEach(1...24, id: \.self) { i in Button("\(i)") { s.fret = i - 1 } }
      } label: {
        face(s.l("起始品 ", "Fret ") + "\(s.fret+1)", "", false, 25)
      }.fixedSize()
    }
  }
  @ViewBuilder private var velocity: some View {
    Text(s.l("力度", "Velocity")).font(.caption)
    Fader(
      value: Binding(
        get: { Double(s.velocity) / 127 }, set: { s.velocity = max(1, Int($0 * 127)) })
    ).frame(width: 92)
    Text("\(s.velocity)").monospacedDigit().foregroundStyle(skin.accent)
  }
  @ViewBuilder private var instrumentOptions: some View {
    if t == 1 || t == 2 { stringControls(compact: false) }
    else if t != 3 && t != 4 { keyMode }
    if t != 3 && t != 4 { keyControls }
    if t != 4 { velocity }
    pad("", "slider.horizontal.3", false, 25) { s.sheet = "tone" }
      .accessibilityLabel(s.l("音色", "Tone"))
  }
  func keyboard(_ w: CGFloat, _ h: CGFloat, _ split: Bool) -> some View {
    let notes = notes(split, width: w)
    let mapping = PerformanceKeys(track: t).pianoHints(octave: computerOctave)
    let hints = (s.practice?.showKeys ?? showKeyHints) ? mapping : [:]
    let area = PlayingArea3(height: h, split: split, compact: focusedKeys || floatingPedals)
    let top = area.art
    let height = area.playable
    let count = max(1, pluck ? notes.count : notes.filter { !black($0) }.count / (split ? 2 : 1))
    let width = max(w, CGFloat(count) * (s.practice != nil ? 20 : t == 0 ? 23 : s.magnify ? 51 : pluck ? 15 : 23))
    let zones =
      pluck
      ? notes.enumerated().map {
        Zone(
          rect: CGRect(
            x: Double($0.offset) * width / Double(count), y: 0, width: width / Double(count),
            height: height), n: $0.element)
      } : keys(notes, width, height, split)
    return ScrollViewReader { proxy in
      ScrollView(.horizontal) {
        VStack(spacing: 0) {
          if top == 0 {
            EmptyView()
          } else if skin.isCandy {
            Color.clear.frame(width: width, height: top)
          } else if [0, 5, 6, 7, 9].contains(t) {
            artwork(String(t)).resizable().frame(width: width, height: top)
          } else {
            ZStack {
              gradient(
                skin == .classic ? [0x0e0c0a, 0x473322, 0x15100d] : [0x0c2431, 0x2a605e, 0x0c2431])
              HStack {
                ForEach(0..<65, id: \.self) { i in
                  Capsule().fill(skin.accent.opacity(0.22)).frame(
                    width: 2, height: top * (0.2 + 0.65 * abs(sin(Double(i) * 0.36))))
                }
              }
              Text(en[t].uppercased() + "   ·   " + pitch(low[t]) + " – " + pitch(high[t])).font(
                .headline
              ).tracking(3).foregroundStyle(.white).shadow(radius: 3)
            }.frame(width: width, height: top).clipped()
          }
          Canvas { c, size in
            for z in zones {
              let r = z.rect
              let n = z.n
              let on = s.held.values.contains { $0.n == n } || s.practice?.illuminated == n
              if pluck {
                let wood =
                  skin == .classic
                  ? rgb(on ? 0x96541d : 0x34190c) : (on ? skin.selected : skin.base)
                c.fill(Path(r), with: .color(wood))
                c.fill(
                  Path(CGRect(x: r.midX, y: 0, width: 1.6, height: max(0, height - 23))),
                  with: .color(
                    skin.isCandy ? CandyScale.color(n) : n % 12 == 0 ? .red : skin.track(0)))
              } else {
                let dark = black(n)
                let box = Path(roundedRect: r.insetBy(dx: 0.6, dy: 1), cornerRadius: 3)
                let colors: [Color]
                if on && skin.isCandy {
                  colors = [CandyScale.color(n), rgb(0xfff5de), CandyScale.color(n)]
                } else if on {
                  colors =
                    skin == .classic
                    ? [rgb(0xffb54a), rgb(0xffda91)] : [skin.accent, rgb(0xdafbef)]
                } else if dark {
                  colors =
                    skin == .classic || skin.isLight
                    ? [0x111111, 0x363636, 0x181818, 0x050505].map(rgb)
                    : [skin.base, skin.surface, skin.base]
                } else {
                  colors = [0x9c9c9c, 0xf5f5f5, 0xffffff, 0xdfdfdf].map(rgb)
                }
                c.fill(
                  box,
                  with: .linearGradient(
                    Gradient(colors: colors), startPoint: r.origin,
                    endPoint: CGPoint(x: r.minX, y: r.maxY)))
                if dark {
                  c.stroke(box, with: .color(.black), lineWidth: 1.5)
                  if let hint = hints[n] {
                    drawHint(hint, in: r, height: min(18, r.height - 4), dark: true, context: &c)
                  }
                  continue
                }
              }
              let band = PlayingArea3.labelBand(r, hints: !hints.isEmpty)
              if let hint = hints[n] {
                drawHint(hint, in: r, height: band.hint, dark: false, context: &c)
              }
              if skin.isCandy && !pluck {
                drawScaleKey(n, in: band.name, compact: floatingPedals || r.height < 160, context: &c)
                continue
              }
              let y = pluck ? r.maxY - 14 : max(band.name.midY, band.name.maxY - 11)
              let size = min(pluck ? 11 : 14, r.width * 0.36, max(1, band.name.height * 0.8))
              c.draw(
                Text(pitch(n)).font(.system(size: size, weight: .semibold))
                  .foregroundStyle(pluck ? skin.text : .black.opacity(0.7)),
                at: CGPoint(x: r.midX, y: y))
            }
          }.frame(width: width, height: height)
            .accessibilityChildren {
              if t == 0 { AccessiblePiano3(s: s, zones: zones, mapping: mapping) }
            }
            .overlay {
              if width > w {
                ForEach(zones.indices, id: \.self) { index in
                  let z = zones[index]
                  Color.clear.frame(width: 1, height: 1).position(x: z.rect.midX, y: height / 2).id(
                    index)
                }
                .allowsHitTesting(false)
              }
            }.overlay { PlaySurface(s: s, zones: zones) }
        }
      }.scrollIndicators(.hidden, axes: .horizontal).scrollDisabled(width <= w)
        .overlay(alignment: .top) {
          if top > 0 && skin.isCandy {
            CandyStaff(title: s.name(t), note: s.held.values.map(\.n).filter { $0 >= 0 }.max())
              .frame(width: w, height: top).allowsHitTesting(false)
          }
        }
        .onChange(of: computerOctave) { _, octave in
          if width > w {
            let target = clip(octave * 12 + 10, low[t], high[t])
            if let near = zones.indices.min(by: { abs(zones[$0].n - target) < abs(zones[$1].n - target) }) {
              proxy.scrollTo(near, anchor: .center)
            }
          }
        }
    }
  }
  private func drawHint(
    _ hint: String, in r: CGRect, height: CGFloat, dark: Bool, context c: inout GraphicsContext
  ) {
    guard height > 0 else { return }
    let width = min(r.width - 2, hint.count > 1 ? 30 : 19)
    let box = CGRect(x: r.midX - width / 2, y: r.maxY - height - 2, width: width, height: height)
    let ink = rgb(0x192035)
    c.fill(Path(roundedRect: box, cornerRadius: 3), with: .color(dark ? .white : ink))
    let size = min(13, height, (width - 1) / (CGFloat(hint.count) * 0.64))
    c.draw(
      Text(hint).font(.system(size: size, weight: .bold, design: .monospaced))
        .foregroundStyle(dark ? ink : .white),
      at: CGPoint(x: box.midX, y: box.midY))
  }
  private func drawScaleKey(
    _ n: Int, in r: CGRect, compact: Bool, context c: inout GraphicsContext
  ) {
    guard r.height >= 5 else { return }
    let showScale = !compact && r.height >= 40
    let height = min(showScale ? 20 : 23, r.height)
    let width = min(40, r.width - 3)
    let box = CGRect(
      x: r.midX - width / 2, y: r.maxY - height, width: width, height: height)
    let label = showScale ? CandyScale.names[CandyScale.step(n)] : pitch(n)
    let textColor = rgb(0x262044)
    c.fill(Path(roundedRect: box, cornerRadius: height / 2), with: .color(CandyScale.color(n)))
    let size = min(14, height * 0.68, width * 0.47)
    c.draw(
      Text(label).font(.system(size: size, weight: .heavy, design: .rounded)).foregroundStyle(
        textColor),
      at: CGPoint(x: r.midX, y: box.midY))
    if showScale {
      c.draw(
        Text(pitch(n)).font(.system(size: 10, weight: .medium)).foregroundStyle(textColor),
        at: CGPoint(x: r.midX, y: box.minY - 8))
    }
  }
  /// Space outside the 2:1 kit becomes playable pads. The kick spans two cells.
  static func padZones(width: CGFloat, height: CGFloat) -> [Zone] {
    let cell = CGSize(width: width / 3, height: height / 4)
    return [4, 8, 5, 6, 3, 7, 2, 1, 9, 10, 0].enumerated().map { i, note in
      let rect = CGRect(
        x: CGFloat(i % 3) * cell.width, y: CGFloat(i / 3) * cell.height,
        width: cell.width * (note == 0 ? 2 : 1), height: cell.height)
      return Zone(rect: rect.insetBy(dx: 3, dy: 3), n: note)
    }
  }

  private func drumPads(_ width: CGFloat, _ height: CGFloat) -> some View {
    let zones = Self.padZones(width: width, height: height)
    return ZStack(alignment: .topLeading) {
      ForEach(zones.indices, id: \.self) { i in
        let z = zones[i]
        let on = s.held.values.contains { $0.n == z.n }
        let accent = skin.track(z.n)
        let label = s.l(
          ["底鼓", "军鼓", "闭镲", "中鼓", "碎镲", "开镲", "高鼓", "落地鼓", "叮叮镲", "鼓边", "踩镲"][z.n],
          labelNote(3, z.n))
        VStack(spacing: 3) {
          Text(label).bold().lineLimit(1)
          Text(String(PerformanceKeys.letters[z.n]).uppercased()).font(.caption.monospaced())
        }
        .foregroundStyle(on ? skin.base : skin.text)
        .frame(width: z.rect.width, height: z.rect.height)
        .background(on ? accent : skin.surface, in: RoundedRectangle(cornerRadius: 10))
        .overlay { RoundedRectangle(cornerRadius: 10).strokeBorder(accent.opacity(0.8), lineWidth: 1.5) }
        .position(x: z.rect.midX, y: z.rect.midY)
      }
    }.frame(width: width, height: height).overlay { PlaySurface(s: s, zones: zones) }
  }

  @ViewBuilder private func drum(_ w: CGFloat, _ h: CGFloat) -> some View {
    if h - w / 2 >= 218 && w >= 238 {
      let pads = min(410, h - w / 2 - 12)
      VStack(spacing: 6) {
        drumKit(w, w / 2)
        drumPads(w - 12, pads)
      }.frame(width: w, height: h)
    } else if w - h * 2 >= 275 && h >= 220 {
      let pads = min(550, w - h * 2 - 16)
      HStack(spacing: 10) {
        drumKit(h * 2, h)
        drumPads(pads, min(h - 12, 560))
      }.frame(width: w, height: h)
    } else {
      drumKit(w, h)
    }
  }
  private func drumKit(_ w: CGFloat, _ h: CGFloat) -> some View {
    let a = min(w, h * 2)
    let b = a / 2
    let zones = kit.map { v in
      Zone(
        rect: CGRect(
          x: (v[1] - v[3] / 2) * a, y: (v[2] - v[4] / 2) * b, width: v[3] * a, height: v[4] * b),
        n: Int(v[0]))
    }
    return artwork("3").resizable().frame(width: a, height: b).overlay {
      Canvas { c, _ in
        for z in zones where s.held.values.contains(where: { $0.n == z.n }) {
          c.stroke(
            Path(ellipseIn: z.rect), with: .color(skin.isCandy ? skin.track(z.n) : skin.accent),
            lineWidth: 3)
        }
      }
    }.overlay { PlaySurface(s: s, zones: zones) }.frame(width: w, height: h)
      .background {
        if skin.isCandy {
          HStack {
            let side = min(h * 0.45, max(0, (w - a) * 0.42))
            CandyBuddy(kind: 1).frame(width: side, height: side)
            Spacer().frame(width: a)
            CandyBuddy(kind: 2).frame(width: side, height: side)
          }
        }
      }
  }
  static func fretCount(width: CGFloat, start: Int) -> Int {
    let cap = width >= 960 ? min(24, Int((width - 46) / 62)) : 12
    return max(1, min(24 - start, cap, Int((width - 46) / 48)))
  }

  func neck(_ w: CGFloat, _ h: CGFloat) -> some View {
    let strings = t == 1 ? [64, 59, 55, 50, 45, 40] : [43, 38, 33, 28]
    let top = h * 0.34
    let row = (h - top) / Double(strings.count)
    let cols = Self.fretCount(width: w, start: s.fret)
    let cw = (w - 46) / Double(cols)
    var zones = [Zone]()
    for (i, n) in strings.enumerated() {
      let f = t == 1 && s.strum ? s.shape[i] : 0
      let a = top / Double(strings.count)
      zones.append(
        Zone(
          rect: CGRect(x: 0, y: Double(i) * a, width: w, height: a), n: f < 0 ? -1 : n + f,
          string: i + 1, fret: f))
      for j in 0...cols {
        let fret = j == 0 ? 0 : j + s.fret
        zones.append(
          Zone(
            rect: CGRect(
              x: j == 0 ? 0 : 46 + Double(j - 1) * cw, y: top + Double(i) * row,
              width: j == 0 ? 46 : cw, height: row), n: n + fret, string: i + 1, fret: fret))
      }
    }
    return VStack(spacing: 0) {
      if electric {
        ElectricBody().frame(width: w, height: top)
      } else {
        artwork(String(t)).resizable().frame(width: w, height: top)
      }
      if skin == .classic {
        Rosewood().frame(width: w, height: h - top)
      } else {
        LinearGradient(
          colors: [skin.base, skin.surface, skin.panel], startPoint: .top, endPoint: .bottom
        )
        .frame(width: w, height: h - top)
      }
    }.frame(width: w, height: h).overlay {
      Canvas { c, _ in
        for z in zones where z.rect.minY >= top {
          let r = z.rect
          let fret = z.fret ?? 0
          let line = max(0.65, CGFloat(z.string ?? 1) * 0.37)
          let wire = CGRect(x: r.minX, y: r.midY - line / 2, width: r.width, height: line)
          if fret == 0 {
            c.fill(Path(r), with: .color(.black.opacity(0.62)))
          }
          let metal = CGRect(
            x: r.minX - 1, y: r.minY, width: fret == s.fret + 1 ? 3.5 : 2.2, height: r.height)
          c.fill(
            Path(metal),
            with: .linearGradient(
              Gradient(colors: [rgb(0x69574a), rgb(0xf9eacf), rgb(0x544a46)]),
              startPoint: metal.origin, endPoint: CGPoint(x: metal.maxX, y: metal.minY)))
          if z.string == strings.count / 2 && [3, 5, 7, 9, 12, 15, 17, 19, 21, 24].contains(fret) {
            let positions =
              fret % 12 == 0 ? [r.minX + r.width * 0.36, r.minX + r.width * 0.64] : [r.midX]
            for x in positions {
              c.fill(
                Path(ellipseIn: CGRect(x: x - 3.2, y: r.maxY - 3.2, width: 6.4, height: 6.4)),
                with: .color(rgb(0xe4d7bd).opacity(0.84)))
            }
          }
          c.fill(Path(wire.offsetBy(dx: 0, dy: 1.25)), with: .color(.black.opacity(0.6)))
          let tone =
            skin.isCandy ? skin.track(z.string ?? 0) : skin.isLight ? skin.accent : rgb(0xd4cabe)
          c.fill(Path(wire), with: .color(tone))
          c.fill(
            Path(CGRect(x: r.minX, y: wire.minY, width: r.width, height: 0.65)),
            with: .color(.white.opacity(0.8)))
          if fret == 0 || z.string == 1 {
            let tag = CGRect(x: r.midX - 13, y: r.midY - 6.5, width: 26, height: 13)
            c.fill(Path(roundedRect: tag, cornerRadius: 3), with: .color(.black.opacity(0.82)))
            c.draw(
              Text(fret == 0 ? pitch(z.n) : String(fret)).font(
                .system(size: 10, weight: .bold, design: .serif)
              ).foregroundStyle(skin.isCandy ? tone : rgb(0xffefd7)),
              at: CGPoint(x: r.midX, y: r.midY))
          }
          if s.held.values.contains(where: { $0.n == z.n && $0.string == z.string }) {
            c.fill(
              Path(ellipseIn: CGRect(x: r.midX - 10, y: r.midY - 10, width: 20, height: 20)),
              with: .color(skin.isCandy ? tone : skin.accent))
          }
        }
      }
    }.overlay { PlaySurface(s: s, zones: zones) }
  }
  var voice: some View {
    VStack(spacing: 18) {
      Image(systemName: "mic.fill").font(.largeTitle).foregroundStyle(.red)
      Text(s.l("从所选小节录入，完成后替换原人声", "Record from selected bar and replace voice"))
      if !s.mic.isEmpty {
        Canvas { c, size in
          for i in 0..<Int(size.width) {
            let amp =
              abs(CGFloat(s.mic[Int(Double(i) / size.width * Double(s.mic.count))])) * size.height
            c.fill(
              Path(CGRect(x: CGFloat(i), y: size.height / 2 - amp, width: 1, height: 2 * amp + 1)),
              with: .color(skin.track(4)))
          }
        }.frame(height: 65)
      }
      pad(s.rec ? s.l("停止", "Stop") : s.l("录制人声", "Record voice"), "record.circle", true) {
        s.voiceRecord()
      }
    }.frame(maxWidth: .infinity, maxHeight: .infinity)
  }
}
struct Dials: View {
  @ObservedObject var s: Studio
  @Environment(\.studioSkin) private var skin
  @State var base: Double?
  var body: some View {
    VStack(spacing: 12) {
      HStack {
        Text(s.name(s.track)).foregroundStyle(skin.accent)
        Spacer()
        pad("", "arrow.counterclockwise", false, 26) {
          s.snapshot(.tone)
          s.song.tones[s.track] = standard
        }
      }.padding(.horizontal)
      ForEach(0..<2, id: \.self) { r in
        HStack(spacing: 24) {
          dial(r * 2)
          dial(r * 2 + 1)
        }
      }
    }.frame(maxWidth: .infinity, maxHeight: .infinity).background(
      skin == .classic
        ? gradient(
          s.song.genre == .classical
            ? [0x2a473a, 0x172a20, 0x12221c] : [0x49251d, 0x211a18, 0x2d1c19])
        : LinearGradient(colors: [skin.surface, skin.base], startPoint: .top, endPoint: .bottom),
      in: RoundedRectangle(cornerRadius: 9))
  }
  func dial(_ i: Int) -> some View {
    let x = (s.song.tones[s.track] ?? standard)[i]
    let accent = skin.isCandy ? skin.track(i) : skin.accent
    return VStack(spacing: 3) {
      Text((s.enMode ? ["Gain", "Bright", "Decay", "Space"] : ["音量", "亮度", "衰减", "空间"])[i])
        .foregroundStyle(.secondary)
      ZStack {
        Circle().fill(skin == .classic ? Color.black : skin.base)
        Circle().trim(from: 0, to: x * 0.75).stroke(accent, lineWidth: skin.isCandy ? 4 : 2)
          .rotationEffect(
            .degrees(135)
          ).padding(3)
        Circle().fill(
          skin == .classic
            ? gradient([0x656565, 0x171717])
            : LinearGradient(
              colors: [accent, accent.opacity(0.72)], startPoint: .top, endPoint: .bottom)
        ).padding(skin == .classic ? 6 : 7)
        Capsule().fill(skin == .classic ? Color.white : skin.onAccent).frame(width: 2, height: 13)
          .offset(y: -13).rotationEffect(
            .degrees(270 * x - 135))
      }.frame(width: 54, height: 54).gesture(
        DragGesture(minimumDistance: 0).onChanged { v in
          if base == nil {
            s.snapshot(.tone)
            base = x
          }
          var a = s.song.tones[s.track] ?? standard
          a[i] = clip((base ?? x) - v.translation.height / 145, 0, 1)
          s.song.tones[s.track] = a
        }.onEnded { _ in base = nil })
      Text("\(Int((x*100).rounded()))").monospacedDigit()
    }.font(.caption)
  }
}

/// Reproducible, shallow grain avoids redrawing random wood texture while playing.
private struct Rosewood: View {
  var body: some View {
    Canvas { c, box in
      let w = box.width
      let h = box.height
      for i in 0..<Int(max(0, h)) {
        let y = Double(i)
        var grain = Path()
        grain.move(to: CGPoint(x: 0, y: y))
        grain.addCurve(
          to: CGPoint(x: w, y: y), control1: CGPoint(x: 0.31 * w, y: y + sin(y * 0.24) * 4),
          control2: CGPoint(x: 0.65 * w, y: y + cos(y * 0.11) * 2))
        c.stroke(
          grain,
          with: .color(
            (i % 3 == 0 ? Color.white : Color.black).opacity(0.05 + 0.04 * sin(y * 46.13))),
          lineWidth: 0.8)
      }
    }.background(gradient([0x1f110c, 0x553020, 0x60341e, 0x3b2016, 0x21140f]))
  }
}

/// Two humbuckers, a cream pickguard, a stop bar and six individual saddles.
/// String centers match the strum hit zones above the fretboard.
private struct ElectricBody: View {
  var body: some View {
    Canvas { c, size in
      let w = size.width
      let h = size.height
      guard h > 0 && w > 0 else { return }
      let chrome = [0x382e27, 0xe2d9c4, 0x706963, 0xf8f4e6, 0x9c998a, 0x302824]
      let black = [0x292423, 0x090909, 0x302e29, 0x16120f]
      func plate(_ r: CGRect, _ colors: [Int], _ radius: CGFloat = 2) {
        let box = Path(roundedRect: r, cornerRadius: radius)
        c.fill(
          box,
          with: .linearGradient(
            Gradient(colors: colors.map(rgb)), startPoint: r.origin,
            endPoint: CGPoint(x: r.maxX, y: r.minY)))
        c.stroke(box, with: .color(.black.opacity(0.8)), lineWidth: 0.7)
      }
      func screw(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat) {
        let a = CGPoint(x: x - r, y: y - r)
        let b = CGPoint(x: x + r, y: y + r)
        let disk = Path(ellipseIn: CGRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r))
        c.fill(
          disk, with: .linearGradient(Gradient(colors: chrome.map(rgb)), startPoint: a, endPoint: b)
        )
        c.stroke(disk, with: .color(.black.opacity(0.9)), lineWidth: 0.6)
        var slot = Path()
        slot.move(to: CGPoint(x: x - r * 0.68, y: y + r * 0.36))
        slot.addLine(to: CGPoint(x: x + r * 0.68, y: y - r * 0.36))
        c.stroke(slot, with: .color(.black.opacity(0.76)), lineWidth: 0.75)
      }
      // The maple top fades to dark lacquer at the waist.
      let body = Path(CGRect(origin: .zero, size: size))
      c.fill(
        body,
        with: .radialGradient(
          Gradient(colors: [
            rgb(0xcc6c25), rgb(0x9f391a), rgb(0x621711), rgb(0x2b0e0b), rgb(0x110c0b),
          ]), center: CGPoint(x: w * 0.67, y: h * 0.32), startRadius: w * 0.03, endRadius: w * 0.43)
      )
      for i in 0..<100 {
        let x = w * Double(i) / 100
        var line = Path()
        line.move(to: CGPoint(x: x, y: 0))
        line.addCurve(
          to: CGPoint(x: x + 3, y: h), control1: CGPoint(x: x + sin(x) * 7, y: h / 3),
          control2: CGPoint(x: x - 4, y: h * 0.70))
        c.stroke(line, with: .color(.black.opacity(0.03)), lineWidth: Double(i % 5) + 0.5)
      }
      var guardPlate = Path()
      guardPlate.move(to: CGPoint(x: 0.32 * w, y: 0))
      guardPlate.addLine(to: CGPoint(x: 0.74 * w, y: 0))
      guardPlate.addCurve(
        to: CGPoint(x: 0.80 * w, y: h), control1: CGPoint(x: w * 0.78, y: h * 0.18),
        control2: CGPoint(x: w * 0.74, y: h * 0.73))
      guardPlate.addLine(to: CGPoint(x: w * 0.32, y: h))
      guardPlate.closeSubpath()
      c.fill(
        guardPlate,
        with: .linearGradient(
          Gradient(colors: [rgb(0xd7bd87), rgb(0xf6e5c8), rgb(0xe9d3aa), rgb(0xb99b74)]),
          startPoint: CGPoint(x: 0, y: 0), endPoint: CGPoint(x: 0, y: h)))
      c.stroke(guardPlate, with: .color(.black.opacity(0.9)), lineWidth: 2)
      let neck = CGRect(x: 0, y: 0, width: w * 0.40, height: h)
      c.fill(
        Path(neck),
        with: .linearGradient(
          Gradient(colors: [rgb(0x28140f), rgb(0x5a3020), rgb(0x26110e)]), startPoint: .zero,
          endPoint: CGPoint(x: 0, y: h)))
      for i in 0..<8 {
        let x = w * (0.40 - 0.044 * Double(i) - Double(i * i) * 0.0012)
        plate(CGRect(x: x - 1.3, y: 0, width: 3, height: h), chrome, 0)
        if [1, 3, 5].contains(i) {
          let inlay = CGRect(x: x - 0.035 * w, y: h * 0.24, width: w * 0.019, height: h * 0.52)
          plate(inlay, [0xafa189, 0xe6d9b7, 0xc8bca2], 1.3)
        }
      }
      let step = h / 6
      let r = min(4.5, max(1.55, step * 0.245))
      for center in [0.474 * w, 0.687 * w] {
        let a = min(w * 0.11, max(step * 3.9, w * 0.077))
        plate(CGRect(x: center - a * 0.5, y: -4, width: a, height: h + 8), black, 3)
        for pole in [center - a * 0.208, center + a * 0.208] {
          plate(
            CGRect(x: pole - a * 0.198, y: -4, width: a * 0.396, height: h + 8),
            [0x36312f, 0x131110, 0x201f1b, 0x070706])
          for j in 0..<6 { screw(pole, step * (Double(j) + 0.5), r) }
        }
      }
      plate(CGRect(x: w * 0.809, y: -4, width: w * 0.043, height: h + 8), chrome)
      plate(CGRect(x: w * 0.901, y: -5, width: w * 0.035, height: h + 10), chrome)
      for i in 0..<6 {
        let y = (Double(i) + 0.5) * step
        let x = w * (0.82 + 0.003 * Double(i % 3))
        plate(CGRect(x: x, y: y - step * 0.42, width: w * 0.018, height: step * 0.84), chrome, 1)
        let weight = min(step * 0.26, 0.8 + Double(i) * 0.38)
        let line = CGRect(x: 0, y: y - weight * 0.5, width: w * 0.916, height: weight)
        c.fill(Path(line.offsetBy(dx: 0, dy: 1.4)), with: .color(.black.opacity(0.63)))
        c.fill(Path(line), with: .color(rgb(0xaaa79d)))
        c.fill(
          Path(CGRect(x: 0, y: line.minY, width: line.width, height: 0.65)),
          with: .color(.white.opacity(0.96)))
        screw(w * 0.916, y, r)
      }
    }
  }
}

/// Vector stickers share a 100-point artboard so small badges and the stage use the same portrait.
struct CandyBuddy: View {
  let kind: Int

  var body: some View {
    Canvas { c, size in
      let side = min(size.width, size.height)
      c.translateBy(x: (size.width - side) / 2, y: (size.height - side) / 2)
      c.scaleBy(x: side / 100, y: side / 100)

      let bunny = kind == 0
      let bear = kind == 1
      let edge = rgb(0x392944)
      let cream = rgb(0xfff9ea)
      let pink = rgb(0xff91a7)
      let aqua = rgb(0x74f1d7)
      let face = bunny ? cream : rgb(bear ? 0xffbd77 : 0xffdfae)
      let shade = rgb(bunny ? 0xffdec9 : bear ? 0xe59455 : 0xffb076)
      func oval(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) -> Path {
        Path(ellipseIn: CGRect(x: x - w / 2, y: y - h / 2, width: w, height: h))
      }
      func line(_ path: Path, _ color: Color, _ width: CGFloat) {
        c.stroke(
          path, with: .color(color),
          style: StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round))
      }
      func fill(_ path: Path, _ color: Color) { c.fill(path, with: .color(color)) }
      func sticker(_ path: Path, _ color: Color) {
        line(path, cream, 8)
        fill(path, color)
        line(path, edge, 3.4)
      }
      func arc(_ x: CGFloat, _ y: CGFloat, _ dx: CGFloat, _ dy: CGFloat, _ height: CGFloat) -> Path
      {
        Path { path in
          path.move(to: CGPoint(x: x, y: y))
          path.addQuadCurve(
            to: CGPoint(x: x + dx, y: y + dy),
            control: CGPoint(x: x + dx / 2, y: y + height))
        }
      }
      let center: CGFloat = bunny ? 63 : 56
      let eyes = center + 1
      let w: CGFloat = bunny ? 71 : 79
      let h: CGFloat = bunny ? 57 : 65
      let head = oval(50, center, w, h)
      line(head, cream, 8)
      for side: CGFloat in [-1, 1] {
        let x = 50 + side * 24
        if bunny {
          let transform = CGAffineTransform(translationX: x, y: 27).rotated(by: 0.27 * side)
          sticker(oval(0, 0, 22, 43).applying(transform), cream)
          fill(oval(0, 1, 10, 28).applying(transform), pink)
        } else if bear {
          sticker(oval(x, 27, 32, 33), face)
          fill(oval(x, 28, 19, 19), rgb(0xb66141))
        } else {
          let ear = Path { p in
            p.move(to: CGPoint(x: x + side * 12, y: 48))
            p.addQuadCurve(
              to: CGPoint(x: x + side * 8, y: 11), control: CGPoint(x: x + side * 16, y: 29))
            p.addQuadCurve(
              to: CGPoint(x: x - side * 18, y: 30), control: CGPoint(x: x + side * 3, y: 7))
            p.closeSubpath()
          }
          sticker(ear, face)
          let inner = ear.applying(
            CGAffineTransform(translationX: x * 0.5 + side * 1.5, y: 14).scaledBy(x: 0.5, y: 0.5))
          fill(inner, pink)
        }
      }

      // Oversized ear cups, a soft headband and a warm shadow below the cheeks.
      if bunny {
        let band = arc(11, 64, 78, 0, -73)
        line(band, cream, 14)
        line(band, edge, 10)
        line(band, aqua, 4.5)
      }
      fill(head, shade)
      fill(oval(50, center - 2.6, w - 2, h - 5), face)
      line(head, edge, 3.4)
      if bunny {
        for x: CGFloat in [11, 89] {
          let cup = CGRect(x: x - 7, y: center - 9, width: 14, height: 25)
          let path = Path(roundedRect: cup, cornerRadius: 6)
          line(path, cream, 6)
          fill(path, aqua)
          line(path, edge, 3.4)
          fill(oval(x, center + 3, 4, 13), rgb(0x35b5be))
        }
      } else if bear {
        fill(oval(50, center + 11, 32, 25), cream)
        fill(oval(37, 38, 8, 4), rgb(0xb66141))
        fill(oval(63, 38, 8, 4), rgb(0xb66141))
      } else {
        for i: CGFloat in [-1, 0, 1] {
          fill(oval(50 + 10 * i, 32, 6, i == 0 ? 15 : 10), rgb(0xe89554))
        }
        for side: CGFloat in [-1, 1] {
          let x = 50 + side * 29
          line(arc(x, 64, side * 14, -3, -2), edge, 2.6)
          line(arc(x, 69, side * 12, 4, 2), edge, 2.6)
        }
      }

      for side: CGFloat in [-1, 1] {
        let x = 50 + 15 * side
        fill(oval(x + side * 6, eyes + 9, 12, 7.5), pink)
        if !bunny && !bear && side == 1 {
          line(arc(x - 5, eyes + 1, 10, 0, -7), edge, 3.8)
        } else {
          fill(oval(x, eyes, 9, 12), edge)
          fill(oval(x - 1.4, eyes - 2.3, 3.2, 3.4), .white)
        }
      }
      fill(oval(50, eyes + 4, bear ? 11 : 6, bear ? 7 : 4), edge)
      line(arc(50, eyes + 7, -8, 2, 7), edge, 2.8)
      line(arc(50, eyes + 7, 8, 2, 7), edge, 2.8)
    }.aspectRatio(1, contentMode: .fit).allowsHitTesting(false).accessibilityHidden(true)
  }
}

/// Fixed-do colors repeat every octave, including on the note editor.
enum CandyScale {
  static let names = ["Do", "Re", "Mi", "Fa", "Sol", "La", "Si"]
  private static let hues = [0xff90a8, 0xffb581, 0xffdb73, 0x9ce498, 0x72e0d8, 0x91c6ff, 0xc5a6ff]
  static func step(_ note: Int) -> Int { [0, 0, 1, 1, 2, 3, 3, 4, 4, 5, 5, 6][note % 12] }
  static func color(_ note: Int) -> Color { rgb(hues[step(note)]) }
}

private struct CandyStaff: View {
  @Environment(\.studioSkin) private var skin
  let title: String
  let note: Int?

  var body: some View {
    GeometryReader { g in
      let h = g.size.height
      let w = g.size.width
      let mascot = min(h * 0.94, w * 0.15)
      ZStack {
        Canvas { c, size in
          func lineY(_ x: CGFloat) -> CGFloat {
            h * (0.54 + 0.11 * sin(2 * .pi * x / (max(h * 6, 180))))
          }
          for i in -2...2 {
            let offset = h * 0.1 * CGFloat(i)
            var path = Path()
            path.move(to: CGPoint(x: 0, y: lineY(0) + offset))
            for x in stride(from: CGFloat(4), through: w + 4, by: 4) {
              path.addLine(to: CGPoint(x: x, y: lineY(x) + offset))
            }
            c.stroke(path, with: .color(.white.opacity(0.24)), lineWidth: 1)
          }
          let gap = max(h * 0.95, 40)
          for i in 0..<max(0, Int(w / gap)) {
            let x = (CGFloat(i) + 0.5) * gap
            if abs(x - w / 2) < min(w * 0.45, 62 + mascot) { continue }
            let y = lineY(x) + CGFloat([1, 2, 0, -1, 1, 0, -2][i % 7]) * h * 0.1
            let tone = CandyScale.color([0, 2, 4, 5, 7, 9, 11][i % 7])
            let b = min(h * 0.15, 10)
            c.fill(
              Path(ellipseIn: CGRect(x: x - b * 0.7, y: y - b * 0.5, width: b * 1.4, height: b)),
              with: .color(tone))
            c.fill(
              Path(CGRect(x: x + b * 0.45, y: y - b * 2.2, width: b * 0.25, height: b * 2.2)),
              with: .color(tone))
          }
        }
        HStack(spacing: 4) {
          CandyBuddy(kind: 1).frame(width: mascot, height: mascot).rotationEffect(.degrees(-9))
          Text(note.map(pitch) ?? title).lineLimit(1)
            .font(.system(size: min(19, h * 0.36), weight: .heavy, design: .rounded))
            .foregroundStyle(rgb(0x392944))
            .padding(.horizontal, 15).frame(minWidth: min(w * 0.45, 108), minHeight: h * 0.58)
            .background(note.map(CandyScale.color) ?? rgb(0xfff9ea), in: Capsule())
          CandyBuddy(kind: 2).frame(width: mascot, height: mascot).rotationEffect(.degrees(9))
        }.frame(maxWidth: w * 0.88)
      }.frame(width: w, height: h)
    }.background(gradient(skin.ribbon))
      .allowsHitTesting(false)
  }
}
