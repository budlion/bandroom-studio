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

  static func local(_ prompt: String) -> Idea3? {
    let text = prompt.lowercased()
    for (method, keys): (Idea3, [String]) in [
      (.reply, ["呼应", "对答", "回答", "reply", "answer", "response"]),
      (.space, ["留白", "稀疏", "少一点", "space", "sparse", "thin"]),
      (.swell, ["渐强", "加强", "swell", "crescendo", "build"]),
      (.soften, ["轻", "柔", "弱", "soft", "quiet", "gentle"]),
    ] where keys.contains(where: { text.contains($0) }) { return method }
    return nil
  }

  static func choose(_ prompt: String, model: Bool, fallback: Idea3) async -> (Idea3, Bool) {
    let text = String(prompt.prefix(256)).trimmingCharacters(in: .whitespacesAndNewlines)
    if model && !text.isEmpty {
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
            return (method, true)
          }
        }
      #endif
    }
    return (local(text) ?? fallback, false)
  }
}

/// All UI mutations run on the main actor. A cancelled worker can never deliver a late selection.
@MainActor final class IdeaSession3: ObservableObject {
  @Published var ideas = [Candidate3]()
  @Published var clips = [Audition3.Clip]()
  @Published var selected = 0
  @Published var busy = false
  @Published var status = ""
  @Published var origin = ""
  @Published var heard = Set<String>()
  @Published var exported = Set<String>()
  @Published var listening = false
  private var preview: Preview3?
  private var token = UUID()
  private var task: Task<Void, Never>?

  var candidate: Candidate3? { selected > 0 && selected <= ideas.count ? ideas[selected - 1] : nil }
  var current: Audition3.Clip? { clips.indices.contains(selected) ? clips[selected] : nil }

  func stop() {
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
      let (choice, used) = await PhrasePlanner3.choose(prompt, model: model, fallback: method)
      guard let self, self.token == generation, !Task.isCancelled else { return }
      do {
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
        self.origin = used ? tr("设备端模型", "On-device model") : tr("本地规则", "Local rules")
        self.prepare(source, result)
      } catch {
        self.busy = false
        self.status = tr(error.localizedDescription)
      }
    }
  }

  func prepare(_ source: Opus, _ choices: [Candidate3]) {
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
        self.status = tr(
          "试听自动匹配响度，导出保留原电平。", "Monitoring is level matched. WAV exports keep original levels.")
      case .failure(let error): self.status = tr(error.localizedDescription)
      }
    }
  }

  func play(device: String) {
    stop()
    guard let clip = current else { return }
    let p = Preview3()
    let identity = candidate?.id
    preview = p
    listening = true
    status = tr("正在打开音频输出…", "Opening audio output…")
    var started = false
    p.run(
      clip.wav, length: clip.seconds, level: clip.gain, device: device,
      finished: { [weak self, weak p] success in
        guard let self, let p, self.preview === p else { return }
        self.stop()
        if success, let identity { self.heard.insert(identity) }
        self.status =
          success
          ? tr("试听结束", "Audition complete") : tr("试听中断，请重试。", "Audition interrupted. Try again.")
      }
    ) { [weak self, weak p] error in
      guard let self, let p, self.preview === p else { return }
      started = true
      if let error {
        self.stop()
        self.status = tr(error)
        return
      }
      self.status = tr("正在试听 · 响度已匹配", "Listening · level matched")
      DispatchQueue.main.asyncAfter(deadline: .now() + clip.seconds + 3) { [weak self, weak p] in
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
