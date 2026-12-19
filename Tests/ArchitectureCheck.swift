import SwiftUI

@MainActor enum ArchitectureCheck {
  static func run() throws {
    func check(_ pass: Bool, _ label: String) throws {
      guard pass else { throw OpusError("Architecture failed · " + label) }
      print("PASS architecture", label)
    }
    let host = Studio(restore: false)
    let desk = Desk3(exercise: Opus())
    host.desk = desk
    let surface = StudioView3(s: host, d: desk)
    try check(surface.studioLabel(version: "9.4.2") == surface.studioLabel(version: nil) + "   9.4.2"
      && surface.studioLabel(version: "") == surface.studioLabel(version: nil),
      "Studio uses the bundle version and omits an absent version")
    func ink(_ range: Range<Int> = 0..<1, skin: StudioSkin = .candy, english: Bool = true,
      width: CGFloat = 936, track: UUID? = nil) -> LaneInk3 {
      LaneInk3(revision: desk.revision, track: track ?? desk.focus, page: range,
        size: CGSize(width: width, height: 39), skin: skin, english: english) { _, _ in }
    }
    let baseline = ink()
    let mix = Mixer3(desk: desk)
    desk.at = 0.25
    try check(ink() == baseline && Mixer3(desk: desk) == mix, "A playhead tick reuses static lanes and mixer")
    try check(Mixer3(narrow: true, desk: desk) != mix, "Mixer layout invalidates independently")
    try check(ink(1..<2) != baseline && ink(skin: .classic) != baseline && ink(english: false) != baseline
      && ink(width: 768) != baseline && ink(track: UUID()) != baseline,
      "Page, palette, language, size and track invalidate lane ink")
    desk.at = 0
    let draft = Desk3(exercise: desk.score)
    let prior = Mixer3(desk: draft)
    draft.change { $0.mute.toggle() }
    try check(Mixer3(desk: draft) != prior && Mixer3(desk: draft) != mix,
      "Mixer equality retains neither stale edits nor another document")
    let menus = StudioTool3.allCases.filter { $0.destination == .submenu }
    try check(Set(menus) == [.tracks, .export, .projects], "Submenus have no implicit operation")
    try check(StudioTool3.editors.enumerated().allSatisfy { $1.destination == .editor($0) },
      "Tab persistence and routing agree")
    for context in [StudioRouting3.Surface.arrangement, .directory, .performance, .blocked] {
      for instrument in [0, 1, 4] {
        for hasTake in [false, true] {
          let policy = StudioRouting3(surface: context, instrument: instrument, count: 1, index: 0, hasTake: hasTake)
          try check(StudioTool3.allCases.allSatisfy { tool in
            let blocked = context == .blocked || menus.contains(tool) ||
              (context == .performance && [.instruments, .save].contains(tool)) ||
              (tool == .take && !hasTake) || (tool == .compare && instrument == 0)
            return policy.allows(tool) == !blocked
          }, "All tool states \(context) instrument \(instrument) take \(hasTake)")
        }
      }
    }

    surface.openDirectory()
    let stale = surface.menuTarget
    let initial = desk.revision
    for request in [StudioRequest3.tool(.take), .tool(.projects), .add(-1), .up, .down, .remove] {
      surface.chooseTool(request)
      try check(desk.sheet == .tools && desk.revision == initial && desk.tab == 0,
        "Rejected action preserves directory and project")
    }
    desk.sheet = .script
    stale?.open(.mixer)
    try check(desk.sheet == .script && desk.tab == 0, "Stale menu rechecks the sheet")
    desk.sheet = nil
    let full = StudioRouting3(surface: .directory, instrument: 0, count: Opus.trackLimit, index: 2, hasTake: true)
    try check(full.rejection(.add(0)) != nil && full.rejection(.duplicate) != nil &&
      full.rejection(.remove) == nil, "Bounded track actions")
    host.openInstruments(0)
    host.rec = true
    try check(!host.leaveStage(for: .directory, desk: desk) && host.rec && !host.producing,
      "Menu cannot stop a recording")
    host.rec = false
    try check(!host.leaveStage(for: .tool(.take), desk: desk) && !host.producing,
      "Unavailable tool cannot leave the performance desk")
    try check(host.leaveStage(for: .tool(.mixer), desk: desk) && host.producing && desk.revision == initial,
      "Successful handoff keeps the project")

    var history = CommandHistory3<Int, String>(limit: 2, equivalent: ==)
    history.record(from: 1, to: 2, label: "First")
    _ = history.step(forward: false, current: 2) { _ in }
    history.begin()
    history.record(from: 1, to: 3, label: "Gesture")
    _ = try? history.step(forward: false, current: 3) { _ in throw Failure.invalid }
    history.record(from: 3, to: 1, label: "Gesture")
    history.end()
    try check(history.undoStates.isEmpty && history.redoStates == [2],
      "Failed validation during a gesture preserves the original redo branch")
    func permitted(_ action: String, rec: Bool = false, stage: Bool = false, studio: Bool = false,
                   start: Bool = true) -> Bool {
      TransportPolicy3.permits(action, recording: rec, stagePlaying: stage, studioPlaying: studio, startingRecord: start)
    }
    try check(!permitted("studioPlay", stage: true) && !permitted("play", studio: true) &&
      !permitted("hit", studio: true) && !permitted("record", studio: true) &&
      permitted("studioStop", stage: true), "Competing live starts fail, stop remains available")
    try check(!permitted("play", rec: true) && !permitted("undo", rec: true) &&
      !permitted("studioPlay", rec: true) && !permitted("record", rec: true) &&
      permitted("hit", rec: true) && permitted("record", rec: true, start: false) &&
      permitted("status", rec: true), "Recording accepts notes, status and explicit stop")
  }
}
