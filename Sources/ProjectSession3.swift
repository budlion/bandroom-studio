import Foundation

/// One document and its editing context. No file, playback or UI effects.
struct ProjectSession3 {
  private struct Snapshot {
    let score: Opus
    var focus: UUID
    var at: Double
    var loop: BarLoop3?
  }

  enum Edit {
    case score(Opus, StudioAction3?)
    case loop(BarLoop3?)
    case history(forward: Bool)
  }

  private var current: Snapshot
  private var commands = CommandHistory3<Snapshot, StudioAction3> {
    $0.score == $1.score && $0.loop == $1.loop
  }
  /// Live requests guard the stack as well as the music. A transport edit
  /// changes this token without invalidating score-based auditions or audio.
  private(set) var controlRevision: UUID
  private(set) var scoreRevision: UUID

  init(_ score: Opus) {
    current = Snapshot(score: score, focus: score.parts[0].id, at: 0)
    let id = UUID()
    controlRevision = id
    scoreRevision = id
  }

  var score: Opus { current.score }
  var focus: UUID {
    get { current.focus }
    set { current.focus = newValue }
  }
  var at: Double {
    get { current.at }
    set { current.at = newValue }
  }
  var loop: BarLoop3? {
    get { current.loop }
    set {
      guard newValue != current.loop else { return }
      current.loop = newValue
      controlRevision = UUID()
    }
  }

  var isGrouping: Bool { commands.isGrouping }
  var undoAction: StudioAction3? { commands.undoAction }
  var redoAction: StudioAction3? { commands.redoAction }
  var undo: [Opus] { commands.undoStates.map(\.score) }
  var redo: [Opus] { commands.redoStates.map(\.score) }
  mutating func begin(_ action: StudioAction3?) { commands.begin(action) }
  mutating func end() { commands.end() }

  /// A rejected edit or an identical value never consumes a command.
  mutating func apply(_ edit: Edit) throws -> Bool {
    var target: Snapshot
    let musicChanged: Bool
    switch edit {
    case .score(let next, let action):
      _ = try next.checked()
      guard next != score else { return false }
      target = Snapshot(score: next, focus: focus, at: next.id == score.id ? at : 0)
      // A discrete import, proposal or script cannot join a slider gesture.
      if next.id != score.id || action != nil { commands.finish() }
      let previous = current
      commands.record(from: previous, to: target,
        label: action ?? StudioAction3.identify(previous.score, next))
      musicChanged = true
    case .loop(let selection):
      if let selection {
        guard score.bars.indices.contains(selection.first), selection.count > 0,
          selection.count <= score.bars.count - selection.first else { return false }
      }
      guard selection != loop else { return false }
      target = current
      target.loop = selection
      if let selection { target.at = score.clock.start(of: selection.first) }
      commands.finish()
      commands.record(from: current, to: target, label: .loop)
      musicChanged = false
    case .history(let forward):
      guard let stored = try commands.step(forward: forward, current: current, validate: {
        _ = try $0.score.checked()
      }) else { return false }
      target = stored
      musicChanged = target.score != score
    }

    let s = target.score
    if !s.parts.contains(where: { $0.id == target.focus }) { target.focus = s.parts[0].id }
    target.at = clip(target.at, 0, max(0, s.length - 1.0 / 3840))
    current = target
    controlRevision = UUID()
    if musicChanged { scoreRevision = controlRevision }
    return true
  }
}
