import SwiftUI
import UniformTypeIdentifiers

private struct BarsPicker3: View {
  var total: Int
  @Binding var first: Int
  @Binding var count: Int
  var body: some View {
    VStack(alignment: .leading, spacing: 8) {
      Stepper(tr("起始小节", "Start at bar") + "   \(first + 1)", value: $first, in: 0...(total - 1))
        .onChange(of: first) { _, n in count = min(count, total - n) }
      Stepper(tr("小节数", "Bar count") + "   \(count)", value: $count, in: 1...max(1, total - first))
    }.monospacedDigit()
  }
}

struct LoopEditor3: View {
  @ObservedObject var d: Desk3
  @Environment(\.dismiss) private var dismiss
  @State private var first = 0
  @State private var count = 1
  var body: some View {
    VStack(alignment: .leading, spacing: 16) {
      Label(tr("循环播放", "Loop playback"), systemImage: "repeat").font(.title2.bold())
      BarsPicker3(total: d.score.bars.count, first: $first, count: $count)
      Text(
        tr(
          "从所选小节开始播放，在结束线直接回到起点。尾音不叠加，编辑后关闭循环。导出仍是完整作品。",
          "Play restarts at the first bar with a hard cut. Tails do not overlap. Edits clear the loop. Exports keep the full song."
        )
      )
      .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
      HStack {
        Button(tr("取消", "Cancel")) { dismiss() }
        Spacer()
        Button(tr("关闭循环", "Turn off")) {
          d.setLoop(nil)
          dismiss()
        }.disabled(d.loop == nil)
        Button(tr("设置循环", "Set loop")) {
          d.setLoop(BarLoop3(first: first, count: count))
          dismiss()
        }.buttonStyle(.borderedProminent)
      }
    }.padding(20).frame(idealWidth: 390).onAppear {
      first = d.loop?.first ?? d.bar
      count = d.loop?.count ?? 1
    }
  }
}

struct IdeaDesk3: View {
  @ObservedObject var s: Studio
  @ObservedObject var d: Desk3
  @Environment(\.dismiss) private var dismiss
  @Environment(\.studioSkin) private var skin
  @StateObject private var session = IdeaSession3()
  @State private var first = 0
  @State private var count = 1
  @State private var tracks = Set<UUID>()
  @State private var method = Idea3.space
  @State private var prompt = ""
  @State private var model = false
  @State private var offered = false
  @State private var timer: Task<Void, Never>?
  @State private var saving = false
  @State private var exporting: IdeaSession3.ExportStamp?
  @State private var output = ExportFile3()
  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      HStack {
        Label(tr("AI 编曲", "AI Arrange"), systemImage: "sparkles")
          .font(.title2.bold()).foregroundStyle(skin.accent)
        Spacer()
        Button(tr("关闭", "Close")) { dismiss() }
      }
      scopeLabel
      Divider()
      ScrollView {
        VStack(alignment: .leading, spacing: 14) {
          if session.ideas.isEmpty { setup } else { review }
        }.frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 2)
          .settle3(session.ideas.isEmpty, .navigation)
      }
      Divider()
      if !session.status.isEmpty {
        Text(session.status).font(.callout).foregroundStyle(.secondary)
          .fixedSize(horizontal: false, vertical: true)
      }
      controls.settle3(session.busy, .selection, travel: 0)
    }
    .padding(18).frame(idealWidth: 640, idealHeight: 630)
    .background(skin.panel).tint(skin.accent)
    .onAppear { loadSelection() }
    .onChange(of: d.revision) { _, _ in
      revoke()
      session.reset()
      loadSelection()
      session.status = tr("工程有变动，请重新选择并试听。", "The project changed. Select the phrase again.")
    }
    .onChange(of: d.incomingIdea?.id) { _, _ in
      if offered, let idea = d.incomingIdea {
        revoke()
        session.prepare(d.score, [idea], origin: tr("本机 Agent", "Local agent"))
      }
    }
    .onDisappear {
      revoke()
      session.reset()
    }
    .exportFile3(
      isPresented: $saving, item: output,
      defaultFilename: "Bandroom-\(session.selected)",
      onCancellation: {
        output = ExportFile3()
        exporting = nil
      }
    ) { result in
      if case .success = result, let exporting { session.recordExport(exporting) }
      output = ExportFile3()
      exporting = nil
    }
  }
  private func loadSelection() {
    first = d.bar
    count = min(4, d.score.bars.count - first)
    tracks = d.part.instrument == 4 ? [] : [d.focus]
  }

  private var scopeLabel: some View {
    let names = d.score.parts.filter { tracks.contains($0.id) }.map { tr($0.name) }.joined(
      separator: ", ")
    let range = "\(first + 1)–\(first + count)"
    let bars = tr("第\(range) 小节", "Bars \(range)")
    let instruments = names.isEmpty ? tr("请选择乐器轨", "Choose instrument tracks") : names
    let summary: String = "\(bars)  ·  \(instruments)"
    return VStack(alignment: .leading, spacing: 4) {
      Text(tr(d.score.title)).font(.headline).lineLimit(1)
      Text(summary).font(.callout).lineLimit(2)
    }.frame(maxWidth: .infinity, alignment: .leading)
  }

  private var setup: some View {
    Group {
      if offered {
        Label(
          tr("等待本机提案 · 5 分钟内有效", "Waiting for a local proposal · 5 minutes"),
          systemImage: "lock.shield")
      }
      VStack(alignment: .leading, spacing: 12) {
        HStack {
          Text(tr("选一段乐句", "Choose a phrase")).font(.headline)
          Spacer()
          if d.score.bars.count == 53,
            Set(d.score.parts.map(\.instrument)).isSuperset(of: [7, 8, 93])
          {
            Button(tr("筝与二胡 · 49–52", "Zheng & erhu · 49–52")) {
              first = 48
              count = 4
              tracks = Set(d.score.parts.filter { [7, 8].contains($0.instrument) }.map(\.id))
              method = .space
              prompt = ""
            }
          }
        }
        BarsPicker3(total: d.score.bars.count, first: $first, count: $count)
        Text(
          tr(
            "仅勾选轨内的完整音符可改。其余音轨、跨界延音、混音和速度已锁定。",
            "Only whole notes on checked tracks can change. Other tracks, crossing notes, mix and tempo stay locked."
          )
        )
        .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        LazyVGrid(
          columns: [GridItem(.adaptive(minimum: 156), alignment: .leading)], alignment: .leading,
          spacing: 8
        ) {
          ForEach(d.score.parts) { p in
            let writable = tracks.contains(p.id)
            Button {
              if writable { tracks.remove(p.id) } else { tracks.insert(p.id) }
            } label: {
              Label(
                tr(p.name),
                systemImage: p.instrument == 4
                  ? "lock.fill" : writable ? "checkmark.circle.fill" : "circle"
              )
              .lineLimit(2).foregroundStyle(writable ? skin.accent : skin.muted)
            }.buttonStyle(.plain).disabled(p.instrument == 4)
              .accessibilityValue(
                p.instrument == 4
                  ? tr("音频轨已锁定", "Audio track locked")
                  : writable ? tr("已选中", "Selected") : tr("未选中", "Not selected"))
          }
        }
        Divider()
        Picker(tr("主要方向", "First idea"), selection: $method) {
          ForEach(Idea3.allCases, id: \.self) { value in Text(value.title).tag(value) }
        }
        TextField(
          tr("可选指令，例如让古筝留白", "Optional request, e.g. give the zheng more space"), text: $prompt
        )
        .textFieldStyle(.roundedBorder).onChange(of: prompt) { _, _ in session.status = "" }
        if PhrasePlanner3.available {
          Toggle(
            tr("用设备端模型识别指令，仅处理输入的文字", "Use the on-device model for the request text only"),
            isOn: $model)
        }
        guidance
        PluginPanel3(ready: scopeIssue == nil) { plugin in
          do {
            session.generate(d.score, scope: try selection(), plugin: plugin)
          } catch { session.status = error.localizedDescription }
        }
        #if os(macOS)
          DisclosureGroup(tr("仅允许本机 Agent 提案", "Invite a local agent to propose edits")) {
            VStack(alignment: .leading, spacing: 6) {
              Text(
                s.agentEnabled
                  ? tr("请先关闭工程菜单中的完整控制。", "Turn off full control in Project first.")
                  : tr(
                    "同一用户下的程序可读取选中音符与节拍并提交一份提案。无法播放、保存或应用。",
                    "Any process under your user account can read selected notes and timing and submit one proposal. No playback, saving or applying."
                  )
              )
              .font(.callout).fixedSize(horizontal: false, vertical: true)
              Button(tr("允许 5 分钟", "Allow for 5 minutes")) { invite() }.disabled(
                s.agentEnabled || scopeIssue != nil)
            }
          }
        #endif
      }.disabled(offered || session.busy)
        .onChange(of: first) { _, _ in session.status = "" }
        .onChange(of: count) { _, _ in session.status = "" }
        .onChange(of: tracks) { _, _ in session.status = "" }
        .onChange(of: method) { _, _ in session.status = "" }
        .onChange(of: model) { _, _ in session.status = "" }
    }
  }
  private var scopeIssue: String? {
    do {
      try Audition3.preflight(d.score, selection())
      return nil
    } catch { return tr(error.localizedDescription) }
  }
  private var requestIssue: String? {
    switch PhrasePlanner3.inspect(prompt) {
    case .clarify: return PhrasePlanner3.clarify
    case .unknown where !model || !PhrasePlanner3.available: return PhrasePlanner3.unknown
    default: return nil
    }
  }
  private var guidance: some View {
    VStack(alignment: .leading, spacing: 6) {
      if let issue = requestIssue {
        Label(issue, systemImage: "questionmark.circle").foregroundStyle(skin.accent)
        Button(tr("清空指令，使用所选方向", "Clear text and use the picker")) { prompt = "" }
          .buttonStyle(.bordered)
      } else if let request = PhrasePlanner3.local(prompt) {
        Text(tr("已识别指令，优先采用", "Request takes priority") + " · " + request.title)
      } else {
        Text(
          tr(
            "文字可留空。仅调整音符，完整试听后再采纳。",
            "Leave blank to use the picker. Listen in full before keeping any note edits."))
      }
    }.font(.callout).fixedSize(horizontal: false, vertical: true)
  }
  private func note(_ n: Tone3?) -> String {
    guard let n else { return "—" }
    return
      "\(pitch(n.pitch)) (\(n.pitch))  @\(n.start)  ×\(n.duration)  v\(n.velocity)  \(n.style)  +\(n.lag)s  ↗\(n.bend)"
  }
  private var review: some View {
    VStack(alignment: .leading, spacing: 12) {
      Text(session.origin).font(.caption).foregroundStyle(.secondary)
      HStack {
        ForEach(0...session.ideas.count, id: \.self) { i in
          let label = [tr("原稿", "Original"), "A", "B", "A + B"][i]
          pad(label, "", i == session.selected, 31) {
            session.select(i)
          }
        }
      }
      .disabled(session.busy)
      if let current = session.current {
        Text(
          String(
            format: "%.1f s    %.1f LUFS    %.2f dBTP    ×%.3f", current.seconds, current.lufs,
            current.peak, current.gain)
        )
        .font(.callout.monospacedDigit())
        .settle3(session.selected, .selection, travel: 0)
        HStack {
          Button(session.listening ? tr("停止", "Stop") : tr("完整试听", "Listen in full")) {
            if session.listening { session.stop() } else { session.play(device: d.device) }
          }.buttonStyle(.borderedProminent)
          Button(tr("导出试听 WAV", "Export WAV")) {
            exporting = session.exportStamp
            output = ExportFile3(current.wav, format: .previewWAV)
            saving = true
          }
        }.disabled(current.blocked != nil)
        if current.blocked == nil {
          comparison
        }
        if let c = session.candidate, session.exported.contains(c.id), !session.heard.contains(c.id)
        {
          Button(tr("我已在外部听完这份 WAV", "I listened to this WAV externally")) {
            session.confirmExternal()
          }
        }
      }
      if session.ideas.count == 2 {
        Text(
          tr(
            "两份提案有冲突或超出合并上限，可单独试听。",
            "These ideas conflict or exceed the combined limit. Audition each separately.")
        )
        .font(.caption)
      }
      if let c = session.candidate {
        Text(c.name + "   ·   \(c.changes.count) " + tr("项改动", "changes")).font(.headline)
        Text(
          tr(
            "音高 · 起拍 · 时值 · 力度 · 技法 · 延迟 · 弯音",
            "Pitch · beat · length · velocity · style · lag · bend")
        )
        .font(.caption).foregroundStyle(.secondary)
        LazyVStack(alignment: .leading, spacing: 10) {
          ForEach(c.changes.indices, id: \.self) { i in
            let change = c.changes[i]
            VStack(alignment: .leading, spacing: 3) {
              Text(tr(d.score.parts.first { $0.id == change.trackId }?.name ?? "")).font(
                .callout.bold())
              Text("−  " + note(change.before)).foregroundStyle(.secondary)
              Text("+  " + note(change.after))
            }.font(.caption.monospaced()).textSelection(.enabled)
            Divider()
          }
        }.settle3(session.selected)
      } else {
        Text(tr("原稿保留全部音符、效果器和混响。", "The original keeps all notes, effects and reverb."))
      }
    }
  }
  private var comparison: some View {
    VStack(alignment: .leading, spacing: 6) {
      Stepper(
        tr("对比小节", "Compare at bar") + "  \(session.compareBar + 1)",
        value: $session.compareBar, in: first...max(first, first + count - 1))
      Button(tr("从此小节试听", "Listen from this bar")) {
        session.play(device: d.device, compare: true)
      }.buttonStyle(.bordered)
      Text(
        tr(
          "切换版本会保留对比小节。对比不计完整试听。试听匹配响度，导出保留原电平。",
          "The marker stays when you switch takes. Comparisons do not count as a full listen. Monitoring is level matched. WAVs keep original levels."
        )
      )
      .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
    }.disabled(session.listening)
  }
  @ViewBuilder private var controls: some View {
    HStack {
      if offered {
        Button(tr("撤回授权", "Revoke access")) { revoke() }
      } else if session.busy {
        ProgressView().controlSize(.small)
        Spacer()
        Button(tr("取消", "Cancel")) { session.reset() }
      } else if !session.ideas.isEmpty {
        Button(tr("全部放弃", "Discard all")) { session.reset() }
        Spacer()
        if let c = session.candidate {
          Button(tr("采纳此版", "Keep this take")) {
            do {
              guard session.canKeep else { return }
              try d.adopt(c, auditioned: c.id)
              dismiss()
            } catch { session.status = tr(error.localizedDescription) }
          }.buttonStyle(.borderedProminent).disabled(!session.canKeep)
        }
      } else {
        if let issue = scopeIssue {
          Text(issue).font(.callout).fixedSize(horizontal: false, vertical: true)
        } else {
          Spacer()
          Button(tr("生成试听方案", "Prepare alternatives")) {
            do {
              session.generate(
                d.score, scope: try selection(), prompt: prompt, model: model, method: method)
            } catch { session.status = tr(error.localizedDescription) }
          }.buttonStyle(.borderedProminent).disabled(requestIssue != nil)
        }
      }
    }
  }
  private func selection() throws -> Selection3 {
    try Selection3(d.score, base: d.revision.uuidString, first: first, count: count, tracks: tracks)
  }
  #if os(macOS)
    private func invite() {
      do {
        let scope = try selection()
        try Audition3.preflight(d.score, scope)
        try LiveControl.shared.start(s, proposalsOnly: true)
        d.inviteDeadline = Date().addingTimeInterval(300)
        d.invitation = scope
        offered = true
        timer = Task { @MainActor in
          do { try await Task.sleep(for: .seconds(300)) } catch { return }
          revoke()
        }
      } catch { session.status = tr(error.localizedDescription) }
    }
  #endif
  private func revoke() {
    timer?.cancel()
    timer = nil
    #if os(macOS)
      if offered { LiveControl.shared.stop() }
    #endif
    offered = false
  }
}
