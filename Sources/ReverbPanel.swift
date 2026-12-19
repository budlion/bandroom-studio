import SwiftUI

/// The editor changes the base hall. Cues contain independent snapshots of
/// the global parameters and the sends of every instrument present at capture.
struct ReverbPanel: View {
  @Environment(\.studioSkin) private var skin
  @ObservedObject var s: Studio
  @State private var balancing = false
  @State private var target = 0
  @State private var name = ""
  @State private var notice = ""
  @State private var pending: Confirmation?
  @State private var adjusting = false
  @State private var listening = false

  private struct Confirmation {
    let id: UUID
    let deleting: Bool
    let title: String
  }
  private var hall: Hall { s.song.reverb }
  private var stereoHall: Hall {
    var value = hall
    value.legacy = false
    return value
  }
  private var bar: Int { min(max(target, 0), max(s.song.bars - 1, 0)) }
  private var scene: HallScene? { s.song.halls.first { $0.bar == bar } }
  private var barTitle: String { s.l("第 \(bar+1) 小节", "Bar \(bar+1)") }
  private func percent(_ value: Double) -> String { "\(Int((value * 100).rounded()))%" }
  private func presetName(_ value: Hall) -> String {
    if let match = Hall.presets.first(where: {
      var other = $0.2
      other.enabled = value.enabled
      return other == value
    }) {
      return s.l(match.0, match.1)
    }
    return s.l("自定义", "Custom")
  }

  private func send(_ track: Int) -> Double {
    (s.song.tones[track] ?? standard)[3]
  }
  private func choose(_ n: Int) {
    if listening {
      s.stop()
      listening = false
    }
    target = min(max(n, 0), max(0, s.song.bars - 1))
    name = scene?.name ?? ""
    notice = ""
  }
  private func editCues() {
    s.stop()
    listening = false
    adjusting = false
    s.snapshot()
  }
  private func capture(replacing: UUID? = nil) {
    var all = s.song.halls
    guard scene?.id == replacing, all.count < 128 || replacing != nil else { return }
    let text = String(name.trimmingCharacters(in: .whitespacesAndNewlines).prefix(40))
    let stereo = stereoHall
    let title = text.isEmpty ? presetName(stereo) : text
    let levels = Dictionary(uniqueKeysWithValues: s.song.tracks.map { ($0, send($0)) })
    let entry = HallScene(bar: bar, name: title, hall: stereo, sends: levels)
    if let replacing, let old = all.firstIndex(where: { $0.id == replacing }) {
      all[old] = entry
    } else {
      all.append(entry)
    }
    editCues()
    s.song.reverb = stereo
    s.song.halls = all.sorted { $0.bar < $1.bar }
    name = title
    notice = s.l("已保存混响和各轨发送量", "Hall and track sends captured")
  }
  private func remove(_ id: UUID) {
    guard let item = s.song.halls.first(where: { $0.id == id }) else { return }
    editCues()
    s.song.halls.removeAll { $0.id == id }
    if item.bar == bar { name = "" }
    notice = s.l("已移除场景", "Scene removed")
  }
  private func load(_ item: HallScene) {
    choose(item.bar)
    editCues()
    var next = s.song
    next.reverb = item.hall
    for track in next.tracks {
      guard let saved = item.sends[track] else { continue }
      var tone = next.tones[track] ?? standard
      tone[3] = min(1, max(0, saved))
      next.tones[track] = tone
    }
    s.song = next
    notice = s.l("已载入，可调节后替换场景", "Loaded. Adjust, then replace to update the scene.")
  }
  private func preview() {
    if listening && s.running {
      s.stop()
      listening = false
      return
    }
    s.stop()
    s.auditionHall(bar)
    listening = s.running
  }

  var body: some View {
    VStack(spacing: 10) {
      header
      HStack(spacing: 8) {
        navigation
        Spacer(minLength: 0)
        let playing = listening && s.running
        pad(
          playing ? s.l("停止", "Stop") : s.l("试听", "Test"), playing ? "stop.fill" : "play.fill",
          true, 31
        ) { preview() }
      }
      ScrollViewReader { proxy in
        ScrollView {
          VStack(spacing: 12) {
            controls.id("controls")
            sceneEditor
            sends
            scenes
          }.padding(3)
        }
        .onChange(of: notice) { _, text in
          if !text.isEmpty { proxy.scrollTo("controls", anchor: .top) }
        }
      }
    }
    .font(.system(size: 13)).padding(16)
    .frame(idealWidth: 710, maxWidth: 820, idealHeight: 730, maxHeight: 900)
    .background { if skin == .classic { WalnutLining() } else { skin.base } }
    .preferredColorScheme(skin.scheme)
    .onAppear { choose(s.bar) }
    .onChange(of: s.running) { _, running in if !running { listening = false } }
    .onChange(of: s.song.bars) { _, _ in choose(bar) }
    .onDisappear { if listening { s.stop() } }
    .alert(
      pending?.deleting == true ? s.l("移除混响场景？", "Remove this scene?")
        : s.l("替换此小节的混响场景？", "Replace this scene?"),
      isPresented: Binding(get: { pending != nil }, set: { if !$0 { pending = nil } }),
      presenting: pending
    ) { action in
      Button(action.deleting ? s.l("移除", "Remove") : s.l("替换", "Replace"), role: .destructive) {
        if action.deleting { remove(action.id) } else { capture(replacing: action.id) }
      }
      Button(s.l("取消", "Cancel"), role: .cancel) {}
    } message: { action in
      Text(action.title)
    }
  }

  private var header: some View {
    HStack(spacing: 8) {
      Image(systemName: "building.columns.fill").font(.title2)
      Text(s.l("编曲混响", "Hall Reverb")).font(.system(size: 21, weight: .bold, design: .serif))
        .lineLimit(1).minimumScaleFactor(0.7)
      Spacer()
      Toggle(
        s.l("总开关", "Master"),
        isOn: Binding(
          get: { hall.enabled },
          set: { on in
            guard hall.enabled != on else { return }
            s.snapshot()
            var updated = stereoHall
            updated.enabled = on
            s.song.reverb = updated
          })
      ).toggleStyle(.switch).tint(skin.isLight ? skin.accent : rgb(0x42755d)).fixedSize()
      pad("", "xmark", false, 30) { s.sheet = "" }.accessibilityLabel(s.l("关闭", "Close"))
    }.foregroundStyle(skin == .classic ? rgb(0xffe4ac) : skin.accent)
  }
  private var navigation: some View {
    HStack(spacing: 6) {
      pad("", "chevron.left", false, 30) { choose(bar - 1) }.disabled(bar == 0)
      Menu {
        ForEach(0..<s.song.bars, id: \.self) { i in
          let marked = s.song.halls.first { $0.bar == i }
          Button("\(i+1)   " + (marked.map { "◆ " + $0.name } ?? s.song.chords[i])) { choose(i) }
        }
      } label: {
        Text(barTitle).lcd(14)
      }.fixedSize()
      pad("", "chevron.right", false, 30) { choose(bar + 1) }.disabled(bar + 1 >= s.song.bars)
    }
  }
  private var controls: some View {
    VStack(alignment: .leading, spacing: 9) {
      HStack {
        VStack(alignment: .leading, spacing: 2) {
          Text(s.l("基础混响", "Base hall")).font(.headline)
          Text(s.song.stereo ? s.l("立体声", "Stereo") : s.l("经典空间 · 单声道", "Classic · Mono"))
            .font(.caption).foregroundStyle(skin.isLight ? skin.muted : Color.secondary)
        }
        Spacer()
        Menu {
          ForEach(Hall.presets.indices, id: \.self) { i in
            let item = Hall.presets[i]
            Button(s.l(item.0, item.1)) {
              guard hall != item.2 else { return }
              s.snapshot()
              s.song.reverb = item.2
            }
          }
        } label: {
          HStack {
            Text(presetName(hall)).font(.headline)
            Image(systemName: "chevron.down")
          }
          .foregroundStyle(skin.accent)
        }.fixedSize()
      }
      LazyVGrid(columns: [GridItem(.adaptive(minimum: 255), spacing: 24)], spacing: 6) {
        parameter(s.l("混合", "Mix"), \.mix)
        parameter(s.l("衰减", "Decay"), \.decay)
        parameter(s.l("高频阻尼", "Damping"), \.damping)
        parameter(s.l("预延迟", "Pre-delay"), \.predelay, ms: true)
      }
      Text(s.l("试听使用基础混响和各轨发送量，暂时跳过场景。", "Preview uses the base hall and sends, ignoring scenes."))
        .foregroundStyle(skin.isLight ? skin.muted : Color.secondary).font(.caption).fixedSize(
          horizontal: false, vertical: true)
    }.rack(true, band: true)
  }
  private func parameter(_ label: String, _ path: WritableKeyPath<Hall, Double>, ms: Bool = false)
    -> some View
  {
    let amount = hall[keyPath: path]
    let readout =
      path == \.decay
      ? String(format: "%.2f s", 0.4 + 5.6 * amount)
      : ms ? "\(Int((amount*120).rounded())) ms" : percent(amount)
    return fader(label, amount, readout, skin.accent) { v in
      var updated = stereoHall
      updated[keyPath: path] = v
      s.song.reverb = updated
    }
  }
  private func fader(
    _ label: String, _ value: Double, _ readout: String, _ tint: Color,
    _ set: @escaping (Double) -> Void
  ) -> some View {
    HStack(spacing: 8) {
      Text(label).lineLimit(1).minimumScaleFactor(0.68).frame(width: 85, alignment: .leading)
      Slider(
        value: Binding(
          get: { value },
          set: { newValue in
            if !adjusting {
              s.snapshot()
              adjusting = true
            }
            set(min(1, max(0, newValue)))
          }), in: 0...1, onEditingChanged: { active in if !active { adjusting = false } }
      )
      .tint(tint).accessibilityLabel(label)
      Text(readout).monospacedDigit().font(.caption.bold()).foregroundStyle(tint).frame(
        width: 48, alignment: .trailing)
    }.frame(minHeight: 32)
  }
  private var sends: some View {
    VStack(alignment: .leading, spacing: 8) {
      Picker(s.l("轨道", "Track"), selection: $balancing) {
        Text(s.l("混响发送", "Reverb send")).tag(false)
        Text(s.l("立体声像", "Pan")).tag(true)
      }.pickerStyle(.segmented).labelsHidden().frame(maxWidth: 320)
      LazyVGrid(columns: [GridItem(.adaptive(minimum: 255), spacing: 24)], spacing: 5) {
        ForEach(s.song.tracks, id: \.self) { t in
          if balancing {
            let point = s.song.pan[t] ?? 0
            let value = Int((abs(point) * 100).rounded())
            let position = value == 0 ? "C" : (point < 0 ? "L " : "R ") + String(value)
            fader(s.name(t), (point + 1) * 0.5, position, skin.track(t)) { v in
              s.song.pan[t] = abs(v - 0.5) < 0.015 ? nil : v * 2 - 1
            }
          } else {
            fader(s.name(t), send(t), percent(send(t)), skin.track(t)) { v in
              guard s.song.tracks.contains(t) else { return }
              var tone = s.song.tones[t] ?? standard
              tone[3] = v
              s.song.tones[t] = tone
            }
          }
        }
      }
    }.padding(12).background(
      skin == .classic ? .black.opacity(0.45) : skin.panel,
      in: RoundedRectangle(cornerRadius: skin.radius))
  }
  private var sceneEditor: some View {
    VStack(alignment: .leading, spacing: 8) {
      HStack {
        Text(s.l("小节场景", "Bar scenes")).font(.headline)
        Spacer()
        Toggle(
          s.l("自动切换", "Automation"),
          isOn: Binding(
            get: { s.song.reverbAutomation },
            set: { on in
              guard on != s.song.reverbAutomation else { return }
              editCues()
              s.song.reverbAutomation = on
            })
        ).toggleStyle(.switch).tint(skin.isLight ? skin.accent : rgb(0x42755d))
      }
      HStack(spacing: 7) {
        TextField(s.l("场景名称", "Scene name"), text: $name).textFieldStyle(.roundedBorder)
          .onChange(of: name) { _, text in if text.count > 40 { name = String(text.prefix(40)) } }
        if let occupied = scene {
          pad(s.l("替换", "Replace"), "arrow.triangle.2.circlepath", true, 30) {
            pending = Confirmation(
              id: occupied.id, deleting: false, title: barTitle + " · " + occupied.name)
          }
        } else {
          pad(s.l("存入", "Store"), "plus", true, 30) { capture() }.disabled(
            s.song.halls.count >= 128)
        }
      }
      if !notice.isEmpty {
        Text(notice).font(.caption).foregroundStyle(skin.accent).fixedSize(
          horizontal: false, vertical: true)
      }
    }.rack(false)
  }
  private var scenes: some View {
    VStack(alignment: .leading, spacing: 7) {
      HStack {
        Text(s.l("已存场景", "Saved scenes")).font(.headline).foregroundStyle(skin.accent)
        Spacer()
        Text("\(s.song.halls.count) / \(s.song.bars)").monospacedDigit().font(.caption)
      }
      if s.song.halls.isEmpty {
        Text(
          s.l(
            "选定小节，调好混响后存入场景。开启自动切换后，场景会依次生效。",
            "Choose a bar and store a mix. Turn on automation to play the scenes in order.")
        )
        .foregroundStyle(skin.isLight ? skin.muted : Color.secondary).fixedSize(
          horizontal: false, vertical: true)
      }
      LazyVStack(spacing: 6) {
        ForEach(s.song.halls) { item in
          HStack(spacing: 8) {
            Text(String(format: "%02d", item.bar + 1)).lcd(13)
            VStack(alignment: .leading, spacing: 3) {
              Text(tr(item.name)).lineLimit(1).font(.headline)
              let info =
                item.hall.enabled
                ? presetName(item.hall) + " · " + percent(item.hall.mix) : s.l("旁通", "Bypass")
              Text(info).lineLimit(1).font(.caption).foregroundStyle(
                skin.isLight ? skin.muted : Color.secondary)
            }
            Spacer(minLength: 0)
            pad(s.l("载入", "Load"), "", false, 28) { load(item) }
            pad("", "trash", false, 28) {
              pending = Confirmation(id: item.id, deleting: true, title: item.name)
            }
            .accessibilityLabel(s.l("移除场景", "Remove scene"))
          }.padding(7)
            .background(
              bar == item.bar
                ? skin.accent.opacity(0.14)
                : (skin.isLight ? skin.panel : Color.black.opacity(0.36)),
              in: RoundedRectangle(cornerRadius: 5))
        }
      }
    }.padding(10)
  }
}

private struct WalnutLining: View {
  var body: some View {
    Canvas { context, size in
      for i in stride(from: 0, to: size.height, by: 2.5) {
        var p = Path()
        p.move(to: CGPoint(x: 0, y: i))
        p.addCurve(
          to: CGPoint(x: size.width, y: i),
          control1: CGPoint(x: size.width * 0.4, y: i + sin(i * 0.07) * 10),
          control2: CGPoint(x: size.width * 0.65, y: i + sin(i * 0.13) * 8))
        context.stroke(p, with: .color(.black.opacity(0.12 + sin(i * 0.63) * 0.06)), lineWidth: 1)
      }
    }.background(gradient([0x4b2b19, 0x271a12, 0x372317, 0x24170e]))
      .overlay { RoundedRectangle(cornerRadius: 10).inset(by: 6).stroke(rgb(0xb28f55).opacity(0.58)) }
      .allowsHitTesting(false)
  }
}
