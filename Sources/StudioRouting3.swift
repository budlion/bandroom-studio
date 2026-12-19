import Foundation

enum StudioRequest3 {
  case project(ProjectAction3), tool(StudioTool3), add(Int), duplicate, rename, up, down, remove, export(String)
}

enum StudioDestination3: Equatable {
  case panel(Sheet3), editor(Int), instruments, strudel, settings, audioImport, open, save, submenu
}

extension StudioTool3 {
  /// The tab order lives in the catalog. Submenus yield an explicit child request.
  var destination: StudioDestination3 {
    switch self {
    case .notes, .automation, .mixer, .meter, .audio, .tone, .space, .master:
      return .editor(Self.editors.firstIndex(of: self)!)
    case .learn: return .panel(.learn)
    case .record: return .panel(.capture)
    case .loop: return .panel(.loop)
    case .take: return .panel(.take)
    case .blueprint: return .panel(.rig)
    case .compare: return .panel(.rigCompare)
    case .units: return .panel(.insert)
    case .versions: return .panel(.versions)
    case .script: return .panel(.script)
    case .arrange: return .panel(.assistant)
    case .instruments: return .instruments
    case .strudel: return .strudel
    case .settings: return .settings
    case .importAudio: return .audioImport
    case .open: return .open
    case .save: return .save
    case .projects, .tracks, .export: return .submenu
    }
  }
}

/// A value snapshot used for presentation. Callers obtain a fresh snapshot on
/// execution so a stale menu item cannot dismiss a sheet or edit another desk.
struct StudioRouting3 {
  enum Surface { case blocked, arrangement, directory, performance }
  let surface: Surface
  let instrument: Int
  let count: Int
  let index: Int
  let hasTake: Bool

  var canBrowse: Bool { surface != .blocked }
  func allows(_ tool: StudioTool3) -> Bool { rejection(.tool(tool)) == nil }
  func rejection(_ request: StudioRequest3) -> String? {
    let blocked = tr("请先结束当前操作", "Finish the current operation first")
    guard canBrowse else { return blocked }
    if case .tool(let tool) = request {
      if tool.destination == .submenu { return tr("请选择子菜单中的操作", "Choose a submenu action") }
      if surface == .performance && (tool == .instruments || tool == .save) { return blocked }
      return tool.unavailable(instrument: instrument, hasTake: hasTake)
    }
    guard surface != .performance else { return blocked }
    switch request {
    case .add(let id) where !cn.indices.contains(id): return tr("乐器不存在", "Unknown instrument")
    case .add, .duplicate:
      if count >= Opus.trackLimit { return tr("音轨已达上限", "Track limit reached") }
    case .up where index == 0, .down where index + 1 >= count, .remove where count <= 1:
      return tr("当前音轨不能执行此操作", "This track cannot perform that action")
    default: break
    }
    return nil
  }
}

enum StudioEntry3: Equatable {
  case directory, tool(StudioTool3)
}

extension Desk3 {
  func routing(_ surface: StudioRouting3.Surface, hasTake: Bool) -> StudioRouting3 {
    StudioRouting3(surface: surface, instrument: part.instrument, count: score.parts.count,
      index: index, hasTake: hasTake)
  }
}

/// Only one live transport may start. Never stop a recording as a side effect
/// of a different remote request. Read-only status and an explicit stop remain safe.
enum TransportPolicy3 {
  static func permits(_ action: String, recording: Bool, stagePlaying: Bool,
                      studioPlaying: Bool, startingRecord: Bool) -> Bool {
    if recording {
      switch action {
      case "status", "project", "stop", "studioStatus", "studioStop", "hit": return true
      case "record": return !startingRecord
      default: return false
      }
    }
    if action == "studioPlay" { return !stagePlaying }
    if action == "play" || action == "hit" || (action == "record" && startingRecord) {
      return !studioPlaying
    }
    return true
  }
}

extension Studio {
  func stageRouting(_ desk: Desk3) -> StudioRouting3? {
    guard !producing, stageHistoryAvailable, recorder == nil,
          !desk.modal, desk.error.isEmpty else { return nil }
    return desk.routing(.performance, hasTake: lastTake != nil)
  }

  /// Leave the stage only if its recovery checkpoint succeeds. The receiving
  /// scene consumes the request once and validates it against the live document.
  func leaveStage(for request: StudioEntry3, desk: Desk3) -> Bool {
    guard let routing = stageRouting(desk) else { return false }
    if case .tool(let tool) = request, !routing.allows(tool) { return false }
    returnToStudio()
    return producing
  }
}
