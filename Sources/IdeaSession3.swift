import SwiftUI

#if canImport(FoundationModels) && compiler(>=6.2)
  import FoundationModels
#endif

#if os(macOS)
  extension Desk3 {
    func proposeRemote(_ msg: [String: Any]) throws -> [String: Any] {
      guard let scope = invitation, Date() < inviteDeadline, revision.uuidString == scope.base,
        incomingIdea == nil, sheet == .assistant
      else { throw Failure.invalid }
      switch msg["action"] as? String {
      case "studioProposalContext" where msg.count == 1:
        return ["ok": true, "context": try scope.context(score)]
      case "studioPropose" where msg.count == 2:
        guard let raw = msg["proposal"] as? [String: Any] else { throw Failure.invalid }
        let proposal = try NoteProposal3.parse(JSONSerialization.data(withJSONObject: raw))
        let next = try Candidate3(score, scope, proposal, name: tr("本机提案", "Local proposal"))
        let reply: [String: Any] = ["ok": true, "preview": try next.summary()]
        incomingIdea = next
        return reply
      default: throw Failure.invalid
      }
    }
  }
#endif

enum PhrasePlanner3 {
  static var available: Bool {
    #if canImport(FoundationModels) && compiler(>=6.2)
      if #available(macOS 26.0, iOS 26.0, *) {
        if case .available = SystemLanguageModel.default.availability { return true }
      }
    #endif
    return false
  }

  enum Request: Equatable {
    case manual, unknown, clarify, recognized(Idea3)
  }

  static func inspect(_ prompt: String) -> Request {
    let text = prompt.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
      .replacingOccurrences(of: "’", with: "'")
    if text.isEmpty { return .manual }
    let words = Set(text.split { !$0.isLetter && $0 != "'" }.map(String.init))
    let negative: Set<String> = [
      "no", "not", "never", "avoid", "without", "less", "fewer", "stop", "instead", "exclude",
      "dont", "cannot", "neither", "nor", "except", "remove", "cancel", "undo", "disable",
    ]
    if prompt.count > 256 || !words.isDisjoint(with: negative)
      || words.contains(where: { $0.hasSuffix("n't") })
      || ["不", "别", "勿", "禁止", "避免", "无需", "无须", "取消", "去掉", "撤销", "拒绝", "保持原"].contains(
        where: text.contains)
    {
      return .clarify
    }
    var result: Idea3?
    for (method, zh, en): (Idea3, [String], Set<String>) in [
      (.reply, ["呼应", "对答", "回答", "应答"], ["reply", "answer", "response"]),
      (.space, ["留白", "稀疏", "少一点"], ["space", "sparse", "sparser", "thin"]),
      (.swell, ["渐强", "加强"], ["swell", "crescendo", "build"]),
      (
        .soften, ["轻奏", "轻一点", "轻柔", "柔和", "弱一点"],
        ["soft", "soften", "softer", "quiet", "quieter", "gentle"]
      ),
    ] where zh.contains(where: text.contains) || !words.isDisjoint(with: en) {
      if result != nil { return .clarify }
      result = method
    }
    return result.map(Request.recognized) ?? .unknown
  }

  static func local(_ prompt: String) -> Idea3? {
    if case .recognized(let idea) = inspect(prompt) { return idea }
    return nil
  }

  static var clarify: String {
    tr("请只写一个肯定的方向，或清空文字后直接选择。", "Use one positive direction, or clear the request and pick one.")
  }
  static var unknown: String {
    tr(
      "没能识别这条指令。请改写，或清空文字后选择方向。",
      "Unrecognized request. Rephrase it or clear the text and select a direction.")
  }

  static func choose(_ prompt: String, model: Bool, fallback: Idea3) async throws -> (Idea3, Bool) {
    let request = inspect(prompt)
    if request == .manual { return (fallback, false) }
    if request == .clarify { throw OpusError(clarify) }
    let text = prompt.trimmingCharacters(in: .whitespacesAndNewlines)
    if model {
      #if canImport(FoundationModels) && compiler(>=6.2)
        if #available(macOS 26.0, iOS 26.0, *), available {
          let session = LanguageModelSession(
            instructions: """
              Classify one arrangement request. Output one word only from this list:
              space (thin the phrase), reply (answer another voice), soften (lower velocities),
              swell (crescendo), unknown (unrelated). Never output code or other text.
              """)
          if let answer = try? await session.respond(to: text),
            let method = Idea3(
              rawValue: answer.content.trimmingCharacters(in: .whitespacesAndNewlines).lowercased())
          {
            if case .recognized(let local) = request, local != method { throw OpusError(clarify) }
            return (method, true)
          }
        }
      #endif
    }
    guard case .recognized(let idea) = request else { throw OpusError(unknown) }
    return (idea, false)
  }
}

/// All UI mutations run on the main actor. A cancelled worker can never deliver a late selection.
@MainActor final class IdeaSession3: ObservableObject {
  @Published var ideas = [Candidate3]()
  @Published var clips = [Audition3.Clip]()
  @Published private(set) var selected = 0
  @Published var compareBar = 0
  @Published var busy = false
  @Published var status = ""
  @Published var origin = ""
  @Published private(set) var heard = Set<String>()
  @Published private(set) var exported = Set<String>()
  @Published var listening = false
  private var preview: Preview3?
  private var token = UUID()
  private var task: Task<Void, Never>?

  var candidate: Candidate3? { selected > 0 && selected <= ideas.count ? ideas[selected - 1] : nil }
  var current: Audition3.Clip? { clips.indices.contains(selected) ? clips[selected] : nil }

  var canKeep: Bool {
    guard let candidate, let current, current.blocked == nil, !busy else { return false }
    return heard.contains(candidate.id)
  }

  struct ExportStamp {
    fileprivate let generation: UUID
    fileprivate let id: String
  }
  var exportStamp: ExportStamp? {
    guard let candidate, let current, current.blocked == nil else { return nil }
    return ExportStamp(generation: token, id: candidate.id)
  }
  func recordExport(_ stamp: ExportStamp) {
    guard stamp.generation == token else { return }
    exported.insert(stamp.id)
  }
  func confirmExternal() {
    guard let candidate, let current, current.blocked == nil, exported.contains(candidate.id) else {
      return
    }
    stop()
    heard.insert(candidate.id)
    status = tr("已确认在外部听完此版。", "External audition confirmed for this take.")
  }

  func select(_ index: Int) {
    guard !busy, clips.indices.contains(index), selected != index else { return }
    stop()
    selected = index
    status =
      current?.blocked
      ?? (canKeep
        ? tr("已完整试听此版。", "You have heard this take in full.")
        : index == 0
          ? tr("正在查看原稿。", "Original selected.")
          : tr("完整听完此版后可采纳。", "Listen to this take in full before keeping it."))
  }
  func stop() {
    if listening { status = tr("已停止试听。", "Audition stopped.") }
    preview?.stop()
    preview = nil
    listening = false
  }
  func reset() {
    stop()
    token = UUID()
    task?.cancel()
    task = nil
    busy = false
    clips = []
    ideas = []
    heard = []
    exported = []
    selected = 0
    status = ""
    origin = ""
  }

  func generate(_ source: Opus, scope: Selection3, prompt: String, model: Bool, method: Idea3) {
    reset()
    busy = true
    status = tr("正在规划乐句…", "Planning the phrase…")
    let generation = token
    task = Task { [weak self] in
      do {
        try Audition3.preflight(source, scope)
        let (choice, used) = try await PhrasePlanner3.choose(prompt, model: model, fallback: method)
        guard let self, self.token == generation, !Task.isCancelled else { return }
        let a = try choice.plan(source, in: scope)
        var result = [a]
        let order: [Idea3] = [.reply, .space, .swell, .soften]
        for alternate in order where alternate != choice {
          if let b = try? alternate.plan(source, in: scope), b.id != a.id {
            result.append(b)
            if let pair = try? a.merged(b, from: source) { result.append(pair) }
            break
          }
        }
        self.task = nil
        self.prepare(
          source, result, origin: used ? tr("设备端模型", "On-device model") : tr("本地规则", "Local rules"))
      } catch {
        guard let self, self.token == generation, !Task.isCancelled else { return }
        self.busy = false
        self.status = tr(error.localizedDescription)
      }
    }
  }

  func generate(_ source: Opus, scope: Selection3, plugin: ArrangementPlugin3) {
    reset()
    let generation = token
    busy = true
    status = tr("正在生成插件提案…", "Preparing the plug-in proposal…")
    let worker = Task.detached(priority: .userInitiated) {
      try Audition3.preflight(source, scope)
      return try ArrangementHost3.plan(plugin, source: source, scope: scope)
    }
    task = Task { [weak self] in
      let result = await withTaskCancellationHandler {
        await worker.result
      } onCancel: { worker.cancel() }
      guard let self, self.token == generation, !Task.isCancelled else { return }
      self.task = nil
      switch result {
      case .success(let candidate): self.prepare(source, [candidate], origin: plugin.name)
      case .failure(let error):
        self.busy = false
        self.status = error.localizedDescription
      }
    }
  }

  func prepare(_ source: Opus, _ choices: [Candidate3], origin: String) {
    reset()
    self.origin = origin
    compareBar = choices.first?.selection.first ?? 0
    ideas = choices
    busy = true
    selected = 1
    status = tr("正在渲染原稿与候选…", "Rendering the original and alternatives…")
    let generation = token
    let worker = Task.detached(priority: .userInitiated) { try Audition3.render(source, choices) }
    task = Task { [weak self] in
      let result = await withTaskCancellationHandler {
        await worker.result
      } onCancel: {
        worker.cancel()
      }
      guard let self, self.token == generation, !Task.isCancelled else { return }
      self.busy = false
      switch result {
      case .success(let clips):
        self.clips = clips
        self.status =
          self.current?.blocked
          ?? tr("完整听完此版后可采纳。", "Listen to this take in full before keeping it.")
      case .failure(let error):
        self.ideas = []
        self.selected = 0
        self.status = tr(error.localizedDescription)
      }
    }
  }

  func play(device: String, compare: Bool = false) {
    stop()
    guard let clip = current else { return }
    if let blocked = clip.blocked {
      status = blocked
      return
    }
    let start: Double
    if compare {
      guard let offset = ideas.first?.selection.offset(at: compareBar) else { return }
      start = offset
    } else {
      start = 0
    }
    let p = Preview3()
    // Even when the marker equals frame zero, a comparison is never an acceptance audition.
    let identity = compare ? nil : candidate?.id
    preview = p
    listening = true
    status = tr("正在打开音频输出…", "Opening audio output…")
    var started = false
    p.run(
      clip.wav, from: start, length: clip.seconds - start, level: clip.gain, device: device,
      finished: { [weak self, weak p] success in
        guard let self, let p, self.preview === p else { return }
        self.stop()
        if success, let identity { self.heard.insert(identity) }
        if success && compare {
          self.status = tr(
            "对比结束。采纳前请完整试听。", "Comparison finished. Listen in full before keeping a take.")
        } else {
          self.status =
            success
            ? tr("试听结束", "Audition complete") : tr("试听中断，请重试。", "Audition interrupted. Try again.")
        }
      }
    ) { [weak self, weak p] error in
      guard let self, let p, self.preview === p else { return }
      started = true
      if let error {
        self.stop()
        self.status = tr(error)
        return
      }
      self.status =
        compare
        ? tr("正在从对比小节试听。", "Comparing from the marked bar.")
        : tr("正在试听 · 响度已匹配", "Listening · level matched")
      DispatchQueue.main.asyncAfter(deadline: .now() + (clip.seconds - start) + 3) {
        [weak self, weak p] in
        guard let self, let p, self.preview === p else { return }
        self.stop()
        self.status = tr("试听中断，请重试。", "Audition interrupted. Try again.")
      }
    }
    DispatchQueue.main.asyncAfter(deadline: .now() + 3) { [weak self] in
      guard let self, self.preview === p, !started else { return }
      self.stop()
      self.status = tr("设备未响应，可导出 WAV 试听。", "Device timed out. Export a WAV to listen.")
    }
  }
}
