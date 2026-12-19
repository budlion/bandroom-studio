#if os(macOS)
  import Foundation

  // Same-user control accepts bounded data, never file paths, audio, JS or AU identifiers.
  private struct Patch3: Decodable {
    var op: String
    var track: Int?
    var bar: Int?
    var count: Int?
    var bpm: Double?
    var endBPM: Double?
    var instrument: Int?
    var name: String?
    var channel: String?
    var points: [Knot3]?
    var note: Tone3?
    var value: Double?
    var tempo: Bar3?
    var rig: GuitarRig?
    var hall: Hall?
    var master: Master3?
    var id: UUID?
    func edit(_ s: inout Opus) throws {
      switch op {
      case "title":
        guard let name else { throw Failure.invalid }
        s.title = name
      case "bar":
        guard let bar, let tempo, s.bars.indices.contains(bar) else { throw Failure.invalid }
        s.bars[bar] = tempo
      case "tempoRamp":
        guard let bar, let count, let bpm, let endBPM else { throw Failure.invalid }
        try s.tempoRamp(firstBar: bar, count: count, bpm: bpm, endBPM: endBPM)
      case "add":
        guard let instrument, cn.indices.contains(instrument), s.parts.count < 96 else {
          throw Failure.invalid
        }
        s.parts.append(Part3(name: name ?? cn[instrument], instrument: instrument))
      case "master":
        guard let master else { throw Failure.invalid }
        s.master = master
      case "room":
        guard let track, let hall, s.halls.indices.contains(track) else { throw Failure.invalid }
        s.halls[track] = hall
      default:
        guard let track, s.parts.indices.contains(track) else { throw Failure.invalid }
        var p = s.parts[track]
        switch op {
        case "clone":
          guard s.parts.count < 96 else { throw Failure.invalid }
          s.parts.append(p.duplicate())
        case "rename":
          guard let name else { throw Failure.invalid }
          p.name = name
        case "curve":
          guard let channel, let points else { throw Failure.invalid }
          p.curves[channel] = points
        case "note":
          guard let note else { throw Failure.invalid }
          p.notes.removeAll { $0.id == note.id }
          p.notes.append(note)
        case "erase":
          guard let id, p.notes.contains(where: { $0.id == id }) else { throw Failure.invalid }
          p.notes.removeAll { $0.id == id }
        case "rig":
          guard let rig else { throw Failure.invalid }
          p.rig = rig
        case "mix":
          guard let value else { throw Failure.invalid }
          switch channel {
          case "volume": p.volume = value
          case "pan": p.pan = value
          case "sendA": p.sendA = value
          case "sendB": p.sendB = value
          case "solo": p.solo = value != 0
          case "mute": p.mute = value != 0
          case "lowDB": p.lowDB = value
          case "midDB": p.midDB = value
          case "highDB": p.highDB = value
          default: throw Failure.invalid
          }
        default: throw Failure.invalid
        }
        s.parts[track] = p
      }
    }
  }

  extension Desk3 {
    func remote(_ msg: [String: Any]) throws -> [String: Any] {
      guard let action = msg["action"] as? String else { throw Failure.invalid }
      let expected = msg["revision"] as? String
      func state() -> [String: Any] {
        let rows: [[String: Any]] = score.parts.enumerated().map { i, p in
          [
            "index": i, "name": p.name, "instrument": p.instrument, "id": p.id.uuidString,
            "notes": p.notes.count, "clips": p.clips.count, "volume": p.volume, "pan": p.pan,
            "mute": p.mute, "solo": p.solo,
          ]
        }
        return [
          "ok": true, "revision": controlRevision.uuidString, "title": score.title,
          "scoreRevision": revision.uuidString, "projectID": score.id.uuidString,
          "canUndo": canUndo, "canRedo": canRedo, "looping": loop != nil,
          "bars": score.bars.count, "at": at, "playing": playing, "tracks": rows,
        ]
      }
      if action == "studioStatus" { return state() }
      if action == "studioStop" {
        stop()
        return state()
      }
      guard !modal else { throw OpusError("请先退出正在使用的编辑面板") }
      guard !isGrouping else { throw OpusError("请先结束正在进行的编辑") }
      guard expected == controlRevision.uuidString else { throw OpusError("版本冲突，请重新读取 studioStatus") }
      switch action {
      case "studioTrack":
        guard let i = msg["track"] as? Int, score.parts.indices.contains(i) else {
          throw Failure.invalid
        }
        var p = score.parts[i]
        p.sample = nil
        p.zones = []
        p.clips = []
        let bytes = try JSONEncoder().encode(p)
        guard bytes.count < 1_900_000 else { throw OpusError("轨道过大，请使用本地工程文件") }
        return [
          "ok": true, "revision": controlRevision.uuidString,
          "part": try JSONSerialization.jsonObject(with: bytes),
        ]
      case "studioPreview", "studioApply":
        guard let ops = msg["edits"] as? [[String: Any]], (1...512).contains(ops.count) else {
          throw Failure.invalid
        }
        let edits = try JSONDecoder().decode(
          [Patch3].self, from: JSONSerialization.data(withJSONObject: ops))
        var s = score
        for op in edits { try op.edit(&s) }
        _ = try s.checked()
        let changes = s.differences(score)
        if action == "studioApply" { try commit(.score(s, .agent)) }
        var reply = state()
        reply["changes"] = changes
        return reply
      case "studioPlay":
        if let q = msg["at"] as? Double { seek(q) }
        bounce("play")
      case "studioUndo", "studioRedo":
        guard try commit(.history(forward: action == "studioRedo")) else {
          throw OpusError("没有对应的历史记录，请重新读取 studioStatus")
        }
      case "studioSave":
        guard save(version: true) else { throw OpusError("当前会话无法保存版本") }
        var reply = state()
        reply["saveStatus"] = "queued"
        return reply
      default: throw Failure.invalid
      }
      return state()
    }
  }
#endif
