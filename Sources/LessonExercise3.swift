import SwiftUI

struct LessonExercise3: View {
  let attempt: LessonAttempt3
  let completed, retry, advance: () -> Void
  let allDone: Bool
  @Environment(\.studioSkin) private var skin
  @Environment(\.scenePhase) private var phase
  @StateObject private var d: Desk3
  @StateObject private var session = IdeaSession3()
  @State private var hint = false
  @State private var passed = false
  @State private var panel = false
  @State private var zoom = 1
  @State private var pattern = #"s("bd ~ sd ~")"#
  @State private var selection: PhraseSelection3?
  @State private var busy = false
  @State private var gain: Double?
  private var lesson: Lesson3 { attempt.lesson }

  init(attempt: LessonAttempt3, device: String, completed: @escaping () -> Void,
    retry: @escaping () -> Void, advance: @escaping () -> Void, allDone: Bool) {
    self.attempt = attempt
    self.completed = completed
    self.retry = retry
    self.advance = advance
    self.allDone = allDone
    _d = StateObject(wrappedValue: attempt.desk(device: device))
  }

  private func assess() {
    guard !passed, attempt.achieved(in: d) else { return }
    passed = true
    completed()
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      ScrollView {
        VStack(alignment: .leading, spacing: 12) {
          Text("0\(lesson.level)  ·  " + lesson.stage).font(.subheadline.bold()).foregroundStyle(skin.accent)
          Text(lesson.title).font(.title2.bold())
          Text(lesson.goal).font(.body)
          if hint {
            Label(lesson.hint, systemImage: "lightbulb").font(.callout)
              .foregroundStyle(skin.accent).fixedSize(horizontal: false, vertical: true)
          }
          actions
          if !d.error.isEmpty { Text(displayStatus(d.error)).foregroundStyle(skin.accent) }
          exercise
          if !passed {
            Text(lesson.why).font(.callout).fixedSize(horizontal: false, vertical: true)
          }
        }.padding(.trailing, 4).frame(maxWidth: .infinity, alignment: .leading)
      }
      Divider()
      if passed {
        Label(lesson.why, systemImage: "checkmark.circle.fill").font(.callout)
          .fixedSize(horizontal: false, vertical: true)
      }
      HStack {
        Button(tr("重来", "Restart"), systemImage: "arrow.counterclockwise", action: retry)
        Spacer()
        if passed {
          pad(allDone ? tr("完成", "Finish") : tr("下一课", "Next lesson"), "checkmark", true, 40, advance)
            .accessibilityIdentifier("learn.next")
        } else {
          Button(hint ? tr("收起提示", "Hide hint") : tr("给我提示", "Show hint"),
            systemImage: "lightbulb") { hint.toggle() }
            .accessibilityIdentifier("learn.hint")
        }
      }.frame(minHeight: 42)
    }
    .onChange(of: d.revision) { _, _ in assess() }
    .onChange(of: d.focus) { _, _ in assess() }
    .onChange(of: d.at) { _, _ in if lesson == .listen { assess() } }
    .onChange(of: phase) { _, value in if value == .background { d.stop(); session.stop() } }
    .onDisappear { d.stop(); session.reset() }
    .sheet(isPresented: $panel) {
      Group {
        switch lesson {
        case .pedals:
          RigSheet3(part: d.part, apply: d.apply) { panel = false }
        case .strudel:
          VStack {
            Button(tr("关闭", "Close")) { panel = false }.frame(maxWidth: .infinity, alignment: .trailing)
            StrudelPanel3(d: d, code: $pattern)
          }.padding()
        case .record:
          if let selection {
            PhrasePanel3(desk: d, selection: selection, busy: $busy).padding()
              .interactiveDismissDisabled(busy)
          }
        default: EmptyView()
        }
      }
      #if os(macOS)
        .frame(minWidth: 620, idealWidth: 900, minHeight: 490, idealHeight: 600)
      #endif
      .background(skin.base.ignoresSafeArea())
    }
  }

  private var actions: some View {
    let active = d.playing || d.progress != nil
    return HStack(spacing: 10) {
      pad(active ? tr("停止", "Stop") : tr("播放", "Play"), active ? "stop.fill" : "play.fill", true, 40) {
        session.stop()
        if active { d.stop() } else { d.seek(0); d.bounce("play") }
      }.accessibilityIdentifier("learn.play")
      if let progress = d.progress { ProgressView(value: progress).frame(maxWidth: 110) }
      else { Text(String(format: "%02d · %d", d.bar + 1, Int(d.at) % 4 + 1)).monospacedDigit() }
      Spacer()
      if lesson != .listen {
        pad(lesson == .undo ? tr("撤销", "Undo") : "", "arrow.uturn.backward", false, 40) {
          session.reset()
          d.history(false)
        }.disabled(d.undo.isEmpty).accessibilityLabel(tr("撤销", "Undo"))
          .keyboardShortcut("z")
      }
    }
  }

  @ViewBuilder private var exercise: some View {
    switch lesson {
    case .listen, .select:
      LaneBook3(d: d, zoom: $zoom, rename: {}).frame(height: 202)
        .allowsHitTesting(lesson == .select).accessibilityHidden(lesson == .listen)
    case .place, .undo:
      NoteEdit3(part: d.part, clock: d.score.clock, at: d.at, apply: d.apply)
        .environmentObject(d).frame(height: 260)
    case .mix, .reverb:
      Mixer3(score: d.score, selected: d.focus, focus: { d.focus = $0 }, apply: { d.install($0) })
        .frame(height: 280)
    case .tempo:
      TempoPanel3(d: d).frame(height: 280)
    case .automation:
      Automation3(part: d.part, clock: d.score.clock, at: d.at, apply: d.apply).frame(height: 270)
    case .tone:
      Picker(tr("音色", "Voice"), selection: Binding(get: { d.part.piano }, set: { voice in
        d.change { $0.piano = voice }
      })) {
        ForEach(PianoVoice.allCases, id: \.self) { v in Text(tr(v.title(false), v.title(true))).tag(v) }
      }.pickerStyle(.menu).frame(minHeight: 48)
    case .master:
      let db = gain ?? d.score.master.gainDB
      Text(tr("增益 dB", "Gain dB") + String(format: "   %+.1f", db)).monospacedDigit()
      Slider(value: Binding(get: { db }, set: { gain = $0 }), in: -12...0, step: 0.5) { editing in
        if !editing, let value = gain { d.update { $0.master.gainDB = value }; gain = nil }
      }.accessibilityLabel(tr("增益 dB", "Gain dB"))
    case .plugins: plugin
    case .pedals, .record, .strudel:
      let label = lesson == .pedals ? tr("蓝图", "Blueprint")
        : lesson == .record ? tr("四小节跟录", "Record four bars") : "Strudel"
      pad(label, "arrow.up.right.square", false, 44) {
        d.seek(0)
        if lesson == .record { selection = PhraseSelection3(d) }
        panel = true
      }
    }
  }

  @ViewBuilder private var plugin: some View {
    if session.current == nil {
      pad(tr("生成 Chamber Pulse", "Prepare Chamber Pulse"), "puzzlepiece.extension", false, 44) {
        d.seek(0)
        d.attempt {
          session.generate(d.score, scope: try attempt.scope(d.revision), plugin: try ArrangementPlugin3.example())
        }
      }.disabled(session.busy || d.score != attempt.baseline)
    } else {
      HStack {
        pad(session.listening ? tr("停止", "Stop") : tr("试听", "Listen"), "headphones", false, 44) {
          d.stop()
          if session.listening { session.stop() } else { session.play(device: d.device) }
        }
        pad(tr("采纳", "Keep"), "checkmark", true, 44) {
          guard let candidate = session.candidate, session.canKeep else { return }
          d.attempt { try d.adopt(candidate, auditioned: candidate.id) }
          session.reset()
        }.disabled(!session.canKeep || session.listening)
      }
    }
    if !session.status.isEmpty { Text(session.status).font(.callout) }
  }
}
