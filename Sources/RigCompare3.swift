import SwiftUI

/// The cursor, target and two preset choices are part of the audition. A take
/// cannot be applied to a later revision, another track or a different phrase.
struct RigRequest3: Equatable {
  let revision: UUID
  let track: UUID
  let cursor: Double
  let first: Int
  let a: Int
  let b: Int

  func end(in score: Opus) -> Int { min(score.bars.count, first + 4) }

  func projects(_ original: Opus) throws -> [Opus] {
    let presets = GuitarRig.presets
    guard original.bars.indices.contains(first), presets.indices.contains(a),
      presets.indices.contains(b), let index = original.parts.firstIndex(where: { $0.id == track })
    else { throw Failure.invalid }
    guard a != b else {
      throw OpusError(tr("请为 A 和 B 选择不同的预设。", "Choose different presets for A and B."))
    }
    let part = original.parts[index]
    guard [1, 4].contains(part.instrument) else {
      throw OpusError(tr("请选择吉他或录音轨。", "Select a guitar or audio track."))
    }
    let clock = original.clock
    let start = clock.start(of: first)
    let finish = clock.start(of: end(in: original))
    let begin = clock.seconds(start), stop = clock.seconds(finish)
    guard !part.rigCues.contains(where: { $0.beat >= start && $0.beat < finish }) else {
      throw OpusError(tr("所选小节已有效果场景。请换一段，以保留原有切换。",
        "These bars contain rig scenes. Choose a different passage to preserve them."))
    }
    let notes = part.notes.contains { note in
      clock.seconds(note.start) + note.lag < stop &&
        clock.seconds(note.start + note.duration) + note.lag > begin
    }
    let audio = part.clips.contains { clip in
      let time = clock.seconds(clip.start)
      return clip.enabled && clip.gain > 0 && time < stop && time + clip.duration > begin
    }
    guard notes || audio, !part.mute, part.solo || !original.parts.contains(where: \.solo),
      ["volume", "expression"].allSatisfy({ key in
        part.value(key, at: start) > 0 || part.value(key, at: finish.nextDown) > 0 ||
          (part.curves[key] ?? []).contains { $0.beat > start && $0.beat < finish && $0.value > 0 }
      })
    else {
      throw OpusError(tr("选中轨在这里没有声音。请检查音符、录音、静音、独奏和音量。",
        "The selected track is silent here. Check notes, audio, mute, solo and levels."))
    }
    let active = part.rigCues.last(where: { $0.beat < start })?.rig ?? part.rig
    return try [original] + [a, b].map { preset in
      var rig = presets[preset].2
      // Presets can include a new guitar voice. Change only the effects, so
      // the instrument attacks and every recorded sample remain identical.
      rig.source = active.source
      if !active.bypass, active.links == nil, active.output == rig.output,
        active.pedals.count == rig.pedals.count,
        zip(active.pedals, rig.pedals).allSatisfy({ x, y in
          x.kind == y.kind && x.values == y.values && x.on == y.on
        })
      { return original }
      var cues = part.rigCues
      cues.append(RigCue3(beat: start, rig: rig))
      if finish < clock.length && !cues.contains(where: { $0.beat == finish }) {
        cues.append(RigCue3(beat: finish, rig: active))
      }
      var candidate = original
      candidate.parts[index].rigCues = cues.sorted { $0.beat < $1.beat }
      return try candidate.checked()
    }
  }

  func render(_ original: Opus) throws -> RigComparison3 {
    try Task.checkCancellation()
    let versions = try projects(original)
    let clock = original.clock
    let clips = try Audition3.compare(versions, from: clock.times[first], to: clock.times[end(in: original)])
    try Task.checkCancellation()
    if let problem = clips[0].blocked { throw OpusError(problem) }
    guard clips.dropFirst().contains(where: { $0.blocked == nil }) else {
      throw OpusError(tr("两套预设均未产生可听的变化。请检查选中轨或更换预设。",
        "Neither preset changed the sound. Check the selected track or choose other presets."))
    }
    return RigComparison3(request: self, projects: versions, clips: clips)
  }
}

struct RigComparison3 {
  let request: RigRequest3
  let projects: [Opus]
  let clips: [Audition3.Clip]
  private(set) var heard = Set<Int>()

  mutating func finished(_ take: Int, successfully: Bool) {
    guard successfully, clips.indices.contains(take), clips[take].blocked == nil else { return }
    heard.insert(take)
  }

  func canKeep(_ take: Int, for current: RigRequest3) -> Bool {
    take > 0 && current == request && heard.contains(take)
  }

  @MainActor func apply(_ take: Int, for current: RigRequest3, to desk: Desk3) throws {
    guard canKeep(take, for: current), desk.revision == request.revision,
      desk.focus == request.track, desk.at == request.cursor, desk.score == projects[0]
    else { throw OpusError(tr("请基于当前工程完整试听此版。", "Listen to this version in full on the current project.")) }
    desk.install(projects[take])
    guard desk.score == projects[take] else { throw OpusError(desk.error) }
  }
}

struct RigCompare3: View {
  @ObservedObject var d: Desk3
  @Environment(\.dismiss) private var dismiss
  @Environment(\.studioSkin) private var skin
  @Environment(\.scenePhase) private var phase
  @State private var first = 0
  @State private var a = 2
  @State private var b = 4
  @State private var comparison: RigComparison3?
  @State private var selected = 0
  @State private var player: Preview3?
  @State private var render: Task<Void, Never>?
  @State private var generation = UUID()
  @State private var status = ""

  private var request: RigRequest3 {
    RigRequest3(revision: d.revision, track: d.focus, cursor: d.at, first: first, a: a, b: b)
  }
  private var bars: String {
    let last = request.end(in: d.score)
    if last == first + 1 { return tr("第 \(last) 小节", "Bar \(last)") }
    return tr("第 \(first + 1)–\(last) 小节", "Bars \(first + 1)–\(last)")
  }
  private func label(_ i: Int) -> String {
    i == 0 ? tr("原稿", "Original") : i == 1 ? "A" : "B"
  }
  private func preset(_ choice: Binding<Int>, _ name: String) -> some View {
    let rig = GuitarRig.presets[choice.wrappedValue].2
    let chain = rig.pedals.filter(\.on).map { tr($0.kind.title(false), $0.kind.title(true)) }
    return VStack(alignment: .leading, spacing: 6) {
      HStack(spacing: 6) {
        Text(name).font(.headline).foregroundStyle(skin.accent).frame(width: 22)
        Picker(name, selection: choice) {
          ForEach(GuitarRig.presets.indices, id: \.self) { index in
            let entry = GuitarRig.presets[index]
            Text(tr(entry.0, entry.1)).tag(index)
          }
        }.labelsHidden().pickerStyle(.menu).frame(maxWidth: .infinity, alignment: .leading)
      }
      Text(chain.isEmpty ? tr("无效果器", "No pedals") : chain.joined(separator: " → "))
        .font(.caption).foregroundStyle(skin.muted).fixedSize(horizontal: false, vertical: true)
    }.padding(9).frame(maxWidth: .infinity, alignment: .leading)
      .background(skin.surface, in: RoundedRectangle(cornerRadius: 9))
  }

  private var choices: some View {
    HStack(spacing: 6) {
      ForEach(0..<3, id: \.self) { i in
        let active = selected == i && player != nil
        Button {
          if active { stop() } else { listen(i) }
        } label: {
          VStack(spacing: 4) {
            HStack(spacing: 4) {
              Image(systemName: active ? "stop.fill" : "play.fill")
              Text(label(i)).font(.headline).lineLimit(1).minimumScaleFactor(0.7)
            }
            if let comparison {
              let clip = comparison.clips[i]
              if clip.blocked != nil {
                Text(tr("不可用", "Unavailable"))
              } else if comparison.heard.contains(i) {
                Label(tr("已听完", "Heard"), systemImage: "checkmark")
              } else {
                Text(String(format: "%+.1f dB", 20 * log10(Double(clip.gain)))).monospacedDigit()
              }
            }
          }.font(.caption).frame(maxWidth: .infinity, minHeight: 46)
        }.buttonStyle(.bordered)
          .tint(selected == i ? Color.accentColor : Color.secondary)
          .accessibilityLabel((active ? tr("停止 ", "Stop ") : tr("试听 ", "Play ")) + label(i))
      }
    }
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 10) {
      HStack {
        Label(tr("效果器对比", "Compare rigs"), systemImage: "waveform")
          .font(.headline).foregroundStyle(skin.accent)
        Spacer()
        Button(tr("关闭", "Close")) { reset(); dismiss() }.frame(minHeight: 44)
      }
      ScrollView {
        VStack(alignment: .leading, spacing: 10) {
          Text(tr(d.part.name)).font(.title3.bold()).lineLimit(2)
          Stepper(bars, value: $first, in: 0...max(0, d.score.bars.count - 1))
          Text(tr("从起始小节试听最多 4 小节。采纳只为此轨在该段写入效果场景，保留乐器和原始录音。",
            "Hear up to four bars in the full mix. Keeping a take adds rig scenes for this track and range only. The instrument and recordings stay intact."))
            .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
          ViewThatFits(in: .horizontal) {
            HStack(alignment: .top) {
              preset($a, "A").frame(minWidth: 222)
              preset($b, "B").frame(minWidth: 222)
            }
            VStack { preset($a, "A"); preset($b, "B") }
          }
          if comparison != nil { choices }
          if !status.isEmpty {
            Text(status).font(.callout).fixedSize(horizontal: false, vertical: true)
          }
        }.frame(maxWidth: .infinity, alignment: .leading)
      }
      actions
    }.padding(14).frame(idealWidth: 550, idealHeight: 440)
      .background(skin.panel).tint(skin.accent)
      .onAppear { d.stop(); first = d.bar }
      .onChange(of: request) { _, _ in
        first = min(first, max(0, d.score.bars.count - 1))
        if comparison != nil || render != nil || !status.isEmpty {
          reset()
          status = tr("选择或工程已改变，请重新生成试听。", "The selection or project changed. Prepare a new comparison.")
        }
      }
      .onChange(of: phase) { _, next in if next != .active { stop() } }
      .onDisappear { reset() }
  }

  private var actions: some View {
    HStack(spacing: 6) {
      if render != nil {
        ProgressView().controlSize(.small)
        Button(tr("取消", "Cancel")) { reset() }
      } else if comparison == nil {
        pad(tr("生成试听", "Prepare comparison"), "waveform", true, 44) { prepare() }
      } else {
        if player != nil {
          pad(tr("停止", "Stop"), "stop.fill", false, 44) { stop() }
        } else {
          Button(tr("重选", "Reset")) { reset() }.frame(minHeight: 44)
        }
        Spacer(minLength: 0)
        let title = selected == 0 ? tr("采纳", "Keep") : tr("采纳 ", "Keep ") + label(selected)
        pad(title, "checkmark", true, 44) { keep() }
          .disabled(player != nil || comparison?.canKeep(selected, for: request) != true)
      }
    }
  }

  private func stop() {
    if player != nil { status = tr("已停止试听。", "Playback stopped.") }
    player?.stop()
    player = nil
  }
  private func reset() {
    generation = UUID()
    render?.cancel()
    render = nil
    stop()
    selected = 0
    comparison = nil
    status = ""
  }
  private func prepare() {
    reset()
    let id = generation, source = d.score, current = request
    status = tr("正在渲染原稿与两套效果…", "Rendering the original mix and both alternatives…")
    render = Task {
      let worker = Task.detached(priority: .userInitiated) { try current.render(source) }
      let result = await withTaskCancellationHandler {
        await worker.result
      } onCancel: { worker.cancel() }
      guard !Task.isCancelled, id == generation, current == request else { return }
      render = nil
      switch result {
      case .success(let takes):
        comparison = takes
        status = tr("点按版本试听。响度补偿仅用于试听，完整听完某版后可采纳。",
          "Play any version. Levels are matched for preview only. Hear a take in full to keep it.")
      case .failure(let error): status = tr(error.localizedDescription)
      }
    }
  }

  private func listen(_ index: Int) {
    stop()
    guard let comparison, comparison.request == request else { reset(); return }
    selected = index
    let clip = comparison.clips[index]
    if let blocked = clip.blocked { status = blocked; return }
    let output = Preview3()
    player = output
    status = tr("正在试听 ", "Playing ") + label(index)
    output.run(clip.wav, length: clip.seconds, level: clip.gain, device: d.device,
      finished: { [weak output] success in
        guard let output, player === output else { return }
        stop()
        guard comparison.request == request else { reset(); return }
        self.comparison?.finished(index, successfully: success)
        status = success ? tr("试听结束。", "Playback complete.") : tr("试听中断，请重试。", "Playback interrupted. Try again.")
      }
    ) { [weak output] error in
      guard let output, player === output, let error else { return }
      stop()
      status = tr(error)
    }
    DispatchQueue.main.asyncAfter(deadline: .now() + clip.seconds + 5) { [weak output] in
      guard let output, player === output else { return }
      stop()
      status = tr("音频输出超时，请检查设备。", "Audio output timed out. Check the selected device.")
    }
  }

  private func keep() {
    guard let comparison, player == nil else { return }
    do {
      try comparison.apply(selected, for: request, to: d)
      reset()
      dismiss()
    } catch { status = tr(error.localizedDescription) }
  }
}
