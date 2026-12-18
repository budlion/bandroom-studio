import Foundation

/// A selection belongs to the musician. No field in a proposed edit can widen it.
struct Selection3: Equatable {
  let base: String
  let first, count: Int
  let tracks: Set<UUID>
  let start, end: Double
  private let clock: BeatClock3
  static func == (a: Self, b: Self) -> Bool {
    a.base == b.base && a.first == b.first && a.count == b.count && a.tracks == b.tracks
      && a.clock.bars == b.clock.bars
  }

  init(_ score: Opus, base: String, first: Int, count: Int, tracks: Set<UUID>) throws {
    guard !base.isEmpty, score.bars.indices.contains(first), count > 0,
      count <= score.bars.count - first, !tracks.isEmpty,
      tracks.isSubset(of: Set(score.parts.filter { $0.instrument != 4 }.map(\.id)))
    else { throw OpusError(tr("请选择有效的小节和乐器轨。", "Select existing bars and instrument tracks.")) }
    self.base = base
    self.first = first
    self.count = count
    self.tracks = tracks
    clock = score.clock
    start = clock.start(of: first)
    end = clock.start(of: first + count)
  }

  var auditionStart: Int { sampleFrame(max(0, clock.seconds(start) - 2)) }
  var auditionEnd: Double { min(900, clock.seconds(end) + 3) }

  // The same source-frame marker is used for every take, even across a tempo ramp.
  func offset(at bar: Int) -> Double? {
    guard (first..<(first + count)).contains(bar) else { return nil }
    return Double(sampleFrame(clock.seconds(clock.start(of: bar))) - auditionStart) / 44100
  }

  func contains(_ n: Tone3) -> Bool {
    n.start >= start && n.start < end && n.duration > 0 && n.start + n.duration <= end
      && clock.seconds(n.start + n.duration) + n.lag <= clock.seconds(end) + 1e-9
  }

  /// Never pass titles, labels, filenames, recordings, samples or plugin state to an agent.
  func context(_ s: Opus) throws -> [String: Any] {
    var size = 0
    let selected = try s.parts.filter { tracks.contains($0.id) }.map { p -> [String: Any] in
      let notes = p.notes.filter(contains)
      size += notes.count
      guard size <= 4096 else { throw OpusError("Select a shorter phrase.") }
      return [
        "trackId": p.id.uuidString, "instrument": p.instrument,
        "range": [low[p.instrument], high[p.instrument]],
        "notes": try JSONSerialization.jsonObject(with: JSONEncoder().encode(notes)),
      ]
    }
    let meters = s.bars[first..<(first + count)].map {
      ["n": Double($0.n), "d": Double($0.d), "bpm": $0.bpm, "endBPM": $0.endBPM]
    }
    return [
      "v": 1, "base": base, "firstBar": first, "bars": meters,
      "start": start, "end": end, "tracks": selected,
    ]
  }
}

struct NoteProposal3: Codable {
  struct Edit: Codable {
    let op: String
    let trackId: UUID
    let id: UUID
    let note: Tone3?
    init(_ track: UUID, _ id: UUID, _ note: Tone3? = nil) {
      op = note == nil ? "erase" : "note"
      trackId = track
      self.id = id
      self.note = note
    }
  }
  let v: Int
  let base: String
  let edits: [Edit]
  init(base: String, edits: [Edit]) {
    v = 1
    self.base = base
    self.edits = edits
  }

  static func parse(_ data: Data) throws -> Self {
    let invalid = OpusError(tr("提案格式无效或包含未授权字段。", "Invalid proposal or unexpected field."))
    guard data.count <= 1_048_576,
      let object = try JSONSerialization.jsonObject(with: data) as? [String: Any],
      Set(object.keys) == ["v", "base", "edits"],
      let edits = object["edits"] as? [[String: Any]], (1...512).contains(edits.count)
    else { throw invalid }
    for edit in edits {
      switch edit["op"] as? String {
      case "erase":
        guard Set(edit.keys) == ["op", "trackId", "id"] else { throw invalid }
      case "note":
        guard Set(edit.keys) == ["op", "trackId", "id", "note"],
          let n = edit["note"] as? [String: Any],
          Set(n.keys) == ["id", "start", "pitch", "velocity", "duration", "style", "bend", "lag"]
        else { throw invalid }
      default: throw invalid
      }
    }
    let proposal = try JSONDecoder().decode(Self.self, from: data)
    guard proposal.v == 1 else { throw invalid }
    return proposal
  }
}

/// Immutable, fully validated score. The UI installs this instance without replaying a model response.
struct Candidate3: Identifiable {
  struct Change: Codable {
    let trackId: UUID
    let before: Tone3?
    let after: Tone3?
  }
  let id: String
  let name: String
  let score: Opus
  let proposal: NoteProposal3
  let changes: [Change]
  let selection: Selection3

  init(_ source: Opus, _ scope: Selection3, _ idea: NoteProposal3, name: String) throws {
    let denied = OpusError(tr("提案已过期、冲突或超出授权范围。", "Stale, conflicting or out-of-scope edit."))
    guard idea.v == 1, idea.base == scope.base, (1...512).contains(idea.edits.count) else {
      throw denied
    }
    var result = source
    var changed = [Change]()
    var seen = [UUID: Set<UUID>]()
    for edit in idea.edits {
      guard scope.tracks.contains(edit.trackId),
        seen[edit.trackId, default: []].insert(edit.id).inserted,
        let i = result.parts.firstIndex(where: { $0.id == edit.trackId })
      else { throw denied }
      let index = result.parts[i].notes.firstIndex { $0.id == edit.id }
      let prior = index.map { result.parts[i].notes[$0] }
      guard prior.map(scope.contains) ?? true, prior != edit.note else { throw denied }
      if let n = edit.note {
        guard edit.op == "note", n.id == edit.id, scope.contains(n),
          (1...127).contains(n.velocity),
          (low[result.parts[i].instrument]...high[result.parts[i].instrument]).contains(n.pitch),
          n.lag.isFinite, (0...0.3).contains(n.lag), n.bend.isFinite,
          (-24...24).contains(n.bend), Tone3.styles.contains(n.style)
        else { throw denied }
        if let index { result.parts[i].notes[index] = n } else { result.parts[i].notes.append(n) }
      } else {
        guard edit.op == "erase", let index else { throw denied }
        result.parts[i].notes.remove(at: index)
      }
      changed.append(Change(trackId: edit.trackId, before: prior, after: edit.note))
    }
    // Distinct IDs must not silently double the same pitch at a shared onset.
    for p in result.parts {
      guard let touched = seen[p.id] else { continue }
      var starts = [Int: Set<Double>]()
      for n in p.notes where !touched.contains(n.id) {
        starts[n.pitch, default: []].insert(n.start)
      }
      for n in p.notes where touched.contains(n.id) {
        guard starts[n.pitch, default: []].insert(n.start).inserted else { throw denied }
      }
    }
    // Never expose project names through a validation error.
    guard (try? result.checked()) != nil else { throw denied }
    self.score = result
    self.proposal = idea
    self.selection = scope
    self.name = name
    self.changes = changed
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.sortedKeys]
    id = Files3.hash(try encoder.encode(idea))
  }

  func merged(_ other: Self, from source: Opus) throws -> Self {
    guard selection == other.selection else { throw Failure.invalid }
    let combined = NoteProposal3(base: selection.base, edits: proposal.edits + other.proposal.edits)
    return try Self(source, selection, combined, name: "A + B")
  }
  func summary() throws -> [String: Any] {
    [
      "proposalId": id,
      "changes": try JSONSerialization.jsonObject(with: JSONEncoder().encode(changes)),
    ]
  }
}

enum Idea3: String, CaseIterable {
  case space, reply, soften, swell

  var title: String {
    switch self {
    case .space: return tr("留白", "More space")
    case .reply: return tr("呼应", "Call and response")
    case .soften: return tr("轻奏", "Softer touch")
    case .swell: return tr("渐强", "Crescendo")
    }
  }

  func plan(_ score: Opus, in scope: Selection3) throws -> Candidate3 {
    let available = score.parts.filter {
      scope.tracks.contains($0.id) && $0.notes.contains(where: scope.contains)
    }
    guard !available.isEmpty else {
      throw OpusError(tr("选区内没有完整的音符。", "There are no complete notes in this selection."))
    }
    var edits = [NoteProposal3.Edit]()
    let preferred = self == .space ? 7 : 8
    let target = available.first(where: { $0.instrument == preferred }) ?? available[0]
    let parts = self == .space || self == .reply ? [target] : available
    for p in parts {
      let notes = p.notes.filter(scope.contains).sorted { $0.start < $1.start }
      switch self {
      case .space:
        // Keep chords intact and keep both ends of the phrase.
        let onsets = Array(Set(notes.map(\.start))).sorted()
        let remove = Set(
          onsets.dropFirst().dropLast().enumerated().compactMap {
            $0.offset.isMultiple(of: 2) ? $0.element : nil
          })
        for n in notes where remove.contains(n.start) { edits.append(.init(p.id, n.id)) }
      case .reply:
        // Use actual gaps, not a scale inferred from a section title. Silence is a valid result.
        let guide =
          score.parts.first { $0.id != p.id && $0.instrument == 93 && !$0.mute }
          ?? score.parts.first {
            !scope.tracks.contains($0.id) && !$0.mute && $0.notes.contains(where: scope.contains)
          }
        guard let guide else {
          throw OpusError(tr("需要一个对答声部。", "A second voice is needed for an answer."))
        }
        let busy = guide.notes.filter {
          $0.start < scope.end && $0.start + $0.duration > scope.start
        }
        guard !busy.isEmpty else {
          throw OpusError(tr("参考声部在选区内休止。", "The reference voice rests here."))
        }
        let crossing = p.notes.filter {
          !scope.contains($0) && $0.start < scope.end && $0.start + $0.duration > scope.start
        }
        var gaps = [Range<Double>]()
        var cursor = scope.start
        for n in (busy + crossing).sorted(by: { $0.start < $1.start }) {
          let until = min(scope.end, n.start - 0.125)
          if until - cursor >= 0.25 { gaps.append(cursor..<until) }
          cursor = max(cursor, n.start + n.duration + 0.125)
        }
        if cursor + 0.25 <= scope.end { gaps.append(cursor..<scope.end) }
        guard !gaps.isEmpty else {
          throw OpusError(tr("没有合适的空隙，保留原句。", "No open space. Keep the original phrase."))
        }
        // Reserve the final note for the last answer.
        let count = min(gaps.count, notes.count)
        for (i, n) in notes.enumerated() {
          if i >= count - 1 && i != notes.count - 1 {
            edits.append(.init(p.id, n.id))
            continue
          }
          let gap = gaps[i == notes.count - 1 ? gaps.count - 1 : i]
          var note = n
          note.start = gap.lowerBound
          note.duration = min(n.duration, gap.upperBound - gap.lowerBound)
          if note != n { edits.append(.init(p.id, n.id, note)) }
        }
      case .soften, .swell:
        for n in notes {
          let proportion = (n.start - scope.start) / (scope.end - scope.start)
          let scale = self == .soften ? 0.75 : 0.75 + 0.55 * proportion
          var note = n
          note.velocity = clip(Int((Double(n.velocity) * scale).rounded()), 1, 127)
          if note != n { edits.append(.init(p.id, n.id, note)) }
        }
      }
    }
    guard !edits.isEmpty else { throw OpusError(tr("这条乐句无需调整。", "This phrase needs no change.")) }
    return try Candidate3(score, scope, NoteProposal3(base: scope.base, edits: edits), name: title)
  }
}

struct Audition3 {
  struct Clip {
    let wav: Data
    let gain: Float
    let lufs, peak: Double
    let seconds: Double
    let blocked: String?
  }

  static func preflight(_ s: Opus, _ scope: Selection3) throws {
    guard s.parts.allSatisfy({ $0.au == nil && $0.auInstrument == nil }) else {
      throw OpusError(
        tr(
          "工程含 Audio Units。请在副本中移除插件再试听。",
          "This project uses Audio Units. Remove the plug-ins in a copy before auditioning."))
    }
    guard scope.auditionEnd - Double(scope.auditionStart) / 44100 <= 90 else {
      throw OpusError(
        tr(
          "含前后文的试听超过 90 秒，请缩短选区至 85 秒以内。",
          "The preview exceeds 90 seconds with context. Shorten the phrase to under 85 seconds."))
    }
    let solo = s.parts.contains(where: \.solo)
    for p in s.parts where scope.tracks.contains(p.id) {
      if p.mute || (solo && !p.solo) || (p.volume == 0 && (p.curves["volume"] ?? []).isEmpty) {
        let name = tr(p.name)
        throw OpusError(
          tr(
            "「\(name)」听不到。请取消勾选，或检查静音、独奏和音量。",
            "“\(name)” is inaudible. Deselect it or check mute, solo and volume."))
      }
    }
  }

  // Render all upstream history, then retain only a short context around the selected bars.
  static func render(_ source: Opus, _ ideas: [Candidate3], matchFiles: Bool = false) throws -> [Clip] {
    guard let scope = ideas.first?.selection, ideas.count <= 3,
      ideas.allSatisfy({ $0.selection == scope })
    else { throw Failure.invalid }
    try preflight(source, scope)
    var clips = [Clip]()
    var windows = [Bounce3]()
    for s in [source] + ideas.map(\.score) {
      try Task.checkCancellation()
      let clock = s.clock
      let from = scope.auditionStart
      let end = scope.auditionEnd
      let tail = min(3, max(0, end - clock.duration))
      let mix = try Render3.render(s, tail: tail)
      let range = from..<min(mix.left.count, sampleFrame(end))
      let l = Array(mix.left[range])
      let r = Array(mix.right[range])
      let lufs = try Meter3.integrated(l, r)
      let peak = 20 * log10(max(1e-8, Double(try max(Meter3.truePeak(l), Meter3.truePeak(r)))))
      let window = Bounce3(left: l, right: r, lufs: lufs, peakDB: peak)
      if matchFiles { windows.append(window) }
      let wav = try window.wav(rate: 44100, bits: 24)
      // Compare the actual PCM delivered to the user. The encoder uses deterministic dither.
      let blocked: String?
      if peak <= -100 {
        blocked = tr(
          "此版近乎无声，请检查音量和自动化。", "This take is silent or nearly silent. Check levels and automation.")
      } else if clips.first?.wav == wav {
        blocked = tr(
          "此版声音与原稿完全相同，请换一段或一个方向。",
          "This take sounds identical to the original. Try another phrase or direction.")
      } else {
        blocked = nil
      }
      clips.append(
        Clip(
          wav: wav, gain: 1, lufs: lufs, peak: peak,
          seconds: Double(range.count) / 44100, blocked: blocked))
    }
    let quietest = clips.map(\.lufs).filter { $0 > -70 }.min() ?? -160
    return try clips.enumerated().map { index, clip in
      let gain = Float(clip.lufs <= -70 ? 1 : pow(10.0, (quietest - clip.lufs) / 20))
      var wav = clip.wav
      if matchFiles && gain != 1 {
        let source = windows[index]
        let matched = Bounce3(
          left: source.left.map { $0 * gain }, right: source.right.map { $0 * gain },
          lufs: quietest, peakDB: source.peakDB + 20 * log10(Double(gain)))
        wav = try matched.wav(rate: 44100, bits: 24)
      }
      return Clip(
        wav: wav, gain: gain, lufs: clip.lufs, peak: clip.peak, seconds: clip.seconds,
        blocked: clip.blocked)
    }
  }
}
