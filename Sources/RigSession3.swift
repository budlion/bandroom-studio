import Foundation

/// A graph is an isolated draft until Done. Local history never changes the
/// host's redo branch, including a drag that ends exactly where it started.
struct RigSession3 {
  private enum Target {
    case stage(UUID)
    case score(project: UUID, track: UUID, revision: UUID)
  }
  private let target: Target
  private let original: GuitarRig
  private(set) var rig: GuitarRig
  private var history = CommandHistory3<GuitarRig, StudioAction3>(equivalent: ==)

  init(stage: Studio) {
    target = .stage(stage.stageRevision)
    original = stage.song.rig
    rig = original
  }

  init(desk: Desk3) {
    target = .score(project: desk.score.id, track: desk.part.id, revision: desk.revision)
    original = desk.part.rig
    rig = original
  }

  var canUndo: Bool { history.undoAction != nil }
  var canRedo: Bool { history.redoAction != nil }

  mutating func adjusting(_ active: Bool) {
    history.finish()
    if active { history.begin(.rig) }
  }

  mutating func edit(_ next: GuitarRig) {
    guard next != rig, next.valid else { return }
    history.record(from: rig, to: next, label: .rig)
    rig = next
  }

  mutating func step(_ forward: Bool) {
    if let next = history.step(forward: forward, current: rig, validate: { _ in }) {
      rig = next
    }
  }

  private var conflict: OpusError {
    OpusError(tr("工程已更改，蓝图草稿仍在。请检查后再决定是否放弃。",
      "The project changed. Your draft is still open. Review it before discarding."))
  }

  func apply(to stage: Studio) throws {
    guard rig != original else { return }
    guard case .stage(let revision) = target, stage.stageRevision == revision,
      !stage.rec, !stage.busy, stage.song.rig == original else { throw conflict }
    stage.snapshot(.rig)
    stage.song.rig = rig
  }

  func apply(to desk: Desk3) throws {
    guard rig != original else { return }
    guard case let .score(project, track, revision) = target,
      desk.revision == revision, desk.score.id == project, desk.focus == track,
      let index = desk.score.parts.firstIndex(where: { $0.id == track }),
      desk.score.parts[index].rig == original else { throw conflict }
    var candidate = desk.score
    candidate.parts[index].rig = rig
    desk.install(candidate, action: .rig)
    guard desk.score == candidate else { throw OpusError(desk.error) }
  }
}
