import SwiftUI

struct PhrasePanel3: View {
  let desk: Desk3
  let selection: PhraseSelection3
  @Binding var busy: Bool
  @Environment(\.studioSkin) private var skin
  @Environment(\.dismiss) private var dismiss
  @Environment(\.scenePhase) private var phase
  @StateObject private var session = PhraseSession3()
  @StateObject private var keyboard = Keyboard3()
  @State private var port = UInt32(0)
  @State private var instrument = 0
  @State private var root = 60
  @State private var contacts = SurfaceContacts3()

  private func releaseKeys() {
    for id in contacts.cancel() { session.touch(id, nil) }
  }

  var body: some View {
    VStack(spacing: 8) {
      if let timing = try? selection.timing() {
        if let recording = session.recording {
          live(recording)
        } else if session.active {
          Spacer()
          ProgressView()
          if session.reviewing { Text(tr("正在试听合奏…", "Playing the take with the project…")) }
          Spacer()
        } else if let take = session.take {
          review(take)
        } else {
          setup(timing)
        }
      } else {
        Spacer()
        Text(reason).multilineTextAlignment(.center)
        Spacer()
      }
      if !session.message.isEmpty {
        Text(session.message).font(.callout).foregroundStyle(skin.accent).lineLimit(3)
      }
      controls
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .onAppear { [session] in
      let t = selection.score.parts.first { $0.id == selection.focus }?.instrument ?? 0
      instrument = t == 4 ? 0 : t
      resetRoot()
      keyboard.onTimedPerformance = { [weak session] in session?.midi($0, $1, $2, $3, $4) }
      keyboard.onDisconnect = { [weak session] in
        if session?.recording != nil { session?.stop() }
      }
      keyboard.scan()
    }
    .onDisappear {
      session.discard()
      keyboard.shutdown()
      busy = false
    }
    .onChange(of: session.active || session.take != nil) { _, value in busy = value }
    .onChange(of: instrument) { _, _ in resetRoot() }
    .onChange(of: port) { _, id in
      if id == 0 { keyboard.disconnect() }
      else { keyboard.connect(id, Part3(name: "", instrument: instrument), 0) }
    }
    .onChange(of: keyboard.ports) { _, ports in
      if !ports.contains(where: { $0.id == port }) { port = 0 }
    }
    .onChange(of: phase) { _, value in
      if value == .background {
        session.stop()
        keyboard.disconnect()
        port = 0
      }
    }
  }

  private var reason: String {
    do { _ = try selection.timing(); return "" }
    catch { return displayStatus(error.localizedDescription) }
  }

  private var bars: String {
    String(format: tr("第 %d–%d 小节", "Bars %d–%d"), selection.first + 1, selection.first + 4)
  }

  private func setup(_ timing: PhraseTiming3) -> some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 10) {
        Label(bars + "  ·  \(timing.bar.n)/\(timing.bar.d)", systemImage: "metronome")
          .font(.headline)
        Text(tr("听一小节预备拍，跟着工程伴奏弹四小节。试听后可插入独立音轨。",
          "Count in for one bar, then play along for four. Listen before inserting a new track."))
          .font(.callout).foregroundStyle(.secondary)
        Picker(tr("新轨音色", "New track"), selection: $instrument) {
          ForEach(cn.indices.filter { $0 != 4 }, id: \.self) { i in Text(tr(cn[i], en[i])).tag(i) }
        }.frame(minHeight: 44)
        Picker(tr("输入", "Input"), selection: $port) {
          Text(tr("屏幕琴键", "On-screen keys")).tag(UInt32(0))
          ForEach(keyboard.ports) { item in Text(item.name).tag(item.id) }
        }.frame(minHeight: 44)
        if port != 0 {
          Text(displayStatus(keyboard.label)).font(.caption)
          Text(tr("同时可用屏幕琴键。MIDI 录入力度与踏板延音。",
            "Screen keys stay available. MIDI captures velocity and pedal length."))
            .font(.caption).foregroundStyle(.secondary)
        }
        if instrument != 3 { octave }
      }.frame(maxWidth: .infinity, alignment: .leading).padding(3)
    }
  }

  private func live(_ recording: PhraseRecording3) -> some View {
    VStack(spacing: 6) {
      TimelineView(.periodic(from: .now, by: 0.05)) { _ in
        let seconds = recording.elapsed(mach_absolute_time())
        let timing = recording.timing
        let pulse = clip(Int(ceil(-seconds / timing.pulse)), 1, timing.bar.n)
        let bar = min(timing.first + 4, timing.clock.bar(timing.beat(seconds)) + 1)
        HStack {
          Text(seconds < 0 ? tr("预备 · \(pulse)", "Count · \(pulse)")
            : tr("录制 · 第 \(bar) 小节", "Recording · Bar \(bar)"))
            .foregroundStyle(seconds < 0 ? skin.accent : skin.text)
          Spacer()
          Text(tr("\(recording.count) 个音符", "\(recording.count) notes"))
        }.font(.headline.monospacedDigit())
        ProgressView(value: clip(seconds / timing.duration, 0, 1))
      }
      GeometryReader { proxy in
        let range = Array(min(root, high[instrument])...min(high[instrument], root + 12))
        let zones = keys(range, proxy.size.width, proxy.size.height, false)
        Canvas { c, _ in
          for z in zones {
            let r = z.rect.insetBy(dx: 0.6, dy: 1)
            let dark = black(z.n)
            let active = session.pressed.contains(z.n)
            c.fill(Path(roundedRect: r, cornerRadius: 4),
              with: .color(active ? skin.accent : dark ? rgb(0x202028) : rgb(0xf4f2ed)))
            let label = instrument == 3 ? String(z.n + 1) : pitch(z.n)
            let text = Text(label).font(.system(size: 10, weight: .bold))
              .foregroundStyle(active ? skin.onAccent : dark ? .white : .black)
            if r.width > 20 { c.draw(text, at: CGPoint(x: r.midX, y: r.maxY - 11)) }
          }
        }
        .overlay {
          Surface { finger, point, began in
            guard let point else {
              if contacts.end(finger) { session.touch(finger, nil) }
              return
            }
            guard contacts.move(finger, to: point, began: began) != nil else { return }
            session.touch(finger, zones.last { $0.rect.contains(point) }?.n)
          }.onChange(of: zones) { _, _ in releaseKeys() }
            .onDisappear(perform: releaseKeys)
        }
      }.frame(minHeight: 76)
    }
  }

  private func review(_ take: PhraseTake3) -> some View {
    VStack(spacing: 10) {
      Spacer(minLength: 0)
      Text(take.part.name).font(.headline)
      Text(bars + tr("  ·  \(take.part.notes.count) 个音符", "  ·  \(take.part.notes.count) notes"))
      Text(session.auditioned == take.id
        ? tr("可以插入新轨。", "Ready to insert as a new track.")
        : tr("听完整段合奏后可插入。", "Listen to the full mix to enable insertion."))
        .font(.callout).foregroundStyle(.secondary)
      HStack {
        pad(tr("试听", "Listen"), "play.fill", true, 44) {
          session.start(selection, desk: desk, instrument: instrument, preview: true)
        }
        pad(tr("重录", "Retry"), "arrow.counterclockwise", false, 44) {
          session.start(selection, desk: desk, instrument: instrument)
        }
      }
      Spacer(minLength: 0)
    }
  }

  private func resetRoot() {
    root = clip(60, low[instrument], max(low[instrument], high[instrument] - 12))
  }

  private var octave: some View {
    HStack {
      pad("", "minus", false, 44) { root = max(low[instrument], root - 12) }
        .disabled(root <= low[instrument]).accessibilityLabel(tr("降低八度", "Octave down"))
      Text(pitch(root) + " – " + pitch(min(high[instrument], root + 12)))
        .frame(maxWidth: .infinity)
      pad("", "plus", false, 44) { root = min(high[instrument] - 12, root + 12) }
        .disabled(root + 12 >= high[instrument]).accessibilityLabel(tr("升高八度", "Octave up"))
    }
  }

  @ViewBuilder private var controls: some View {
    if session.active {
      pad(tr("停止", "Stop"), "stop.fill", true, 44) { session.stop() }
    } else {
      HStack {
        if session.take != nil {
          pad(tr("放弃", "Discard"), "", false, 44) { session.discard() }
          Spacer()
          pad(tr("插入新轨", "Insert track"), "plus", true, 44) {
            if session.insert(into: desk) { dismiss() }
          }.disabled(session.auditioned == nil)
        } else {
          pad(tr("取消", "Cancel"), "", false, 44) { dismiss() }
          Spacer()
          if (try? selection.timing()) != nil {
            pad(tr("开始跟录", "Record"), "record.circle", true, 44) {
              session.start(selection, desk: desk, instrument: instrument)
            }.disabled(port != 0 && !keyboard.connected)
          }
        }
      }
    }
  }
}
