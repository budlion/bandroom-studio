import Foundation

/// A command stores a label and the state needed to reverse it. On undo the
/// current state becomes the inverse command, so redo never reruns a script,
/// reopens a file or evaluates a plug-in. Snapshots use Swift copy-on-write.
struct CommandHistory3<State, Label> {
  struct Command {
    let state: State
    let label: Label
  }

  private var past: [Command] = []
  private var future: [Command] = []
  private var depth = 0
  private var groupLabel: Label?
  private var pending: Command?
  private let limit: Int
  private let equivalent: (State, State) -> Bool

  init(limit: Int = 40, equivalent: @escaping (State, State) -> Bool) {
    precondition(limit > 0)
    self.limit = limit
    self.equivalent = equivalent
  }

  var isGrouping: Bool { depth > 0 }
  var undoAction: Label? { pending?.label ?? past.last?.label }
  var redoAction: Label? { pending == nil ? future.last?.label : nil }
  func next(forward: Bool) -> State? {
    if forward { return pending == nil ? future.last?.state : nil }
    return pending?.state ?? past.last?.state
  }
  var undoStates: [State] {
    guard let pending else { return past.map(\.state) }
    return past.suffix(limit - 1).map(\.state) + [pending.state]
  }
  var redoStates: [State] { pending == nil ? future.map(\.state) : [] }

  mutating func begin(_ label: Label? = nil) {
    if depth == 0 { groupLabel = label }
    depth += 1
  }

  mutating func end() {
    guard depth > 0 else { return }
    depth -= 1
    if depth == 0 { finish() }
  }

  mutating func finish() {
    if let pending { commit(pending) }
    pending = nil
    groupLabel = nil
    depth = 0
  }

  /// The caller supplies validated, distinct states. A drag returning to its
  /// initial value must not evict an older command or wipe the redo branch.
  mutating func record(from before: State, to after: State, label: @autoclosure () -> Label) {
    if let pending {
      if equivalent(pending.state, after) { self.pending = nil }
      return
    }
    let command = Command(state: before, label: groupLabel ?? label())
    if depth == 0 { commit(command) } else { pending = command }
  }

  /// The performance desk captures its pre-edit state before mutating a song.
  mutating func capture(_ state: State, label: Label) {
    finish()
    commit(Command(state: state, label: label))
  }

  private mutating func commit(_ command: Command) {
    past.append(command)
    if past.count > limit { past.removeFirst() }
    future.removeAll()
  }

  /// Check the destination before moving the stack pointers.
  mutating func step(forward: Bool, current: State, validate: (State) throws -> Void) rethrows -> State? {
    finish()
    guard let action = forward ? future.last : past.last else { return nil }
    try validate(action.state)
    let inverse = Command(state: current, label: action.label)
    if forward {
      future.removeLast()
      past.append(inverse)
    } else {
      past.removeLast()
      future.append(inverse)
    }
    return action.state
  }
}

/// Store the identifier, not a localized string. Existing undo entries follow
/// the selected language without retaining a view or any environment bindings.
enum StudioAction3 {
  case loop, project, title, addTrack, removeTrack, tracks, notes, clips, automation, mix, tone, rig
  case timeline, space, master, script, recording, strudel, proposal, agent

  var name: String {
    switch self {
    case .loop: return tr("循环范围", "Loop range")
    case .project: return tr("切换工程", "Project change")
    case .title: return tr("改名", "Rename")
    case .addTrack: return tr("添加音轨", "Add tracks")
    case .removeTrack: return tr("移除音轨", "Remove tracks")
    case .tracks: return tr("调整音轨", "Track changes")
    case .notes: return tr("编辑音符", "Note edit")
    case .clips: return tr("编辑音频", "Audio edit")
    case .automation: return tr("编辑自动化", "Automation")
    case .mix: return tr("混音调整", "Mix change")
    case .tone: return tr("调整音色", "Instrument change")
    case .rig: return tr("调整效果器", "Effects change")
    case .timeline: return tr("编辑小节", "Bar edit")
    case .space: return tr("调整空间", "Reverb change")
    case .master: return tr("调整母带", "Master change")
    case .script: return tr("应用脚本", "Script")
    case .recording: return tr("插入录音", "Insert recording")
    case .strudel: return tr("写入 Strudel", "Strudel edit")
    case .proposal: return tr("应用编曲方案", "Arrangement")
    case .agent: return tr("应用 Agent 编辑", "Agent edit")
    }
  }

  static func identify(_ previous: Opus, _ next: Opus) -> Self {
    if previous.id != next.id { return .project }
    if previous.strudelBinding != next.strudelBinding || previous.strudelOriginal != next.strudelOriginal {
      return .strudel
    }
    if previous.parts.count != next.parts.count {
      return previous.parts.count > next.parts.count ? .removeTrack : .addTrack
    }
    if previous.title != next.title { return .title }
    if previous.bars != next.bars { return .timeline }
    if previous.master != next.master { return .master }
    if previous.halls != next.halls || previous.rooms != next.rooms || previous.impulses != next.impulses {
      return .space
    }
    for (a, b) in zip(previous.parts, next.parts) where a != b {
      if a.id != b.id { return .tracks }
      if a.name != b.name { return .title }
      if a.notes != b.notes { return .notes }
      if a.clips != b.clips { return .clips }
      if a.curves != b.curves { return .automation }
      if a.rig != b.rig || a.rigCues != b.rigCues || a.au != b.au { return .rig }
      if a.instrument != b.instrument || a.tone != b.tone || a.piano != b.piano
        || a.auInstrument != b.auInstrument || a.zones != b.zones || a.sample != b.sample || a.root != b.root {
        return .tone
      }
      return .mix
    }
    return .tracks
  }
}
