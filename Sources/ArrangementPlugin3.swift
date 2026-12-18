import Foundation

/// The extension point receives selected notes only. The host owns track identity,
/// time bounds, proposal construction and approval. No project is handed to a plug-in.
protocol NoteTransform3 {
  var name: String { get }
  func transform(_ note: Tone3, onset: Int) throws -> Tone3
}

enum ArrangementHost3 {
  static func plan(_ plugin: some NoteTransform3, source: Opus, scope: Selection3) throws -> Candidate3 {
    var edits = [NoteProposal3.Edit]()
    for part in source.parts where scope.tracks.contains(part.id) {
      let selected = part.notes.filter(scope.contains)
      let onsets = Set(selected.map { $0.start }).sorted()
      let positions = Dictionary(uniqueKeysWithValues: onsets.enumerated().map { ($0.element, $0.offset) })
      for note in selected {
        try Task.checkCancellation()
        guard let index = positions[note.start] else { throw Failure.invalid }
        let result = try plugin.transform(note, onset: index)
        guard result.id == note.id, result.start == note.start else { throw Failure.invalid }
        if result == note { continue }
        guard edits.count < 512 else {
          throw OpusError(tr("改动超过 512 个音符，请缩短选区。", "Over 512 changes. Choose a shorter phrase."))
        }
        edits.append(.init(part.id, note.id, result))
      }
    }
    guard !edits.isEmpty else {
      throw OpusError(tr("插件没有改变选中的音符。", "This plug-in did not change the selected notes."))
    }
    return try Candidate3(source, scope, .init(base: scope.base, edits: edits), name: plugin.name)
  }
}

/// A data-only, versioned plug-in format. No script, file or URL entry point.
struct ArrangementPlugin3: Decodable, Identifiable, NoteTransform3 {
  static let byteLimit = 16_384
  let api: Int
  let id, name: String
  let version: Int
  let steps: [Step]

  struct Step: Decodable {
    enum Operation: String, Decodable {
      case velocity, transpose, gate, delay
      var bounds: ClosedRange<Int> {
        switch self {
        case .velocity: return -63...63
        case .transpose: return -24...24
        case .gate: return 10...100
        case .delay: return 0...300
        }
      }
    }
    let op: Operation
    let value, every, offset: Int
  }

  private static var invalid: OpusError {
    OpusError(tr("无效的编曲插件，请检查版本、标识、步骤和参数。", "Invalid arrangement plug-in. Check API, ID, steps and values."))
  }
  static func read(_ file: URL) throws -> Data {
    guard try file.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile == true else { throw invalid }
    let handle = try FileHandle(forReadingFrom: file)
    defer { try? handle.close() }
    var data = Data()
    while data.count <= byteLimit {
      guard let chunk = try handle.read(upToCount: byteLimit + 1 - data.count), !chunk.isEmpty else { break }
      data.append(chunk)
    }
    guard data.count <= byteLimit else { throw invalid }
    return data
  }

  private static func validID(_ id: String) -> Bool {
    let segments = id.split(separator: ".", omittingEmptySubsequences: false)
    let lower = UInt8(ascii: "a")...UInt8(ascii: "z")
    let number = UInt8(ascii: "0")...UInt8(ascii: "9")
    return segments.count >= 2 && segments.allSatisfy { segment in
      guard let first = segment.utf8.first, lower.contains(first) else { return false }
      return segment.utf8.allSatisfy { lower.contains($0) || number.contains($0) || $0 == 45 }
    }
  }

  static func example() throws -> Self {
    guard let file = Bundle.main.url(forResource: "Chamber-Pulse.plugin", withExtension: "json")
    else { throw invalid }
    return try parse(read(file))
  }

  static func parse(_ data: Data) throws -> Self {
    guard data.count <= byteLimit,
      let object = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
      Set(object.keys) == ["api", "id", "name", "version", "steps"],
      let raw = object["steps"] as? [[String: Any]], (1...16).contains(raw.count),
      raw.allSatisfy({ Set($0.keys) == ["op", "value", "every", "offset"] }),
      let item = try? JSONDecoder().decode(Self.self, from: data),
      item.api == 1, (1...999_999).contains(item.version), item.id.utf8.count <= 80,
      validID(item.id),
      (1...56).contains(item.name.count),
      item.name.trimmingCharacters(in: .whitespacesAndNewlines) == item.name,
      item.name.rangeOfCharacter(from: .controlCharacters) == nil,
      item.steps.allSatisfy({ $0.op.bounds.contains($0.value) && (1...64).contains($0.every)
        && (0..<$0.every).contains($0.offset) })
    else { throw invalid }
    return item
  }

  func transform(_ note: Tone3, onset: Int) throws -> Tone3 {
    var result = note
    for step in steps where onset % step.every == step.offset {
      switch step.op {
      case .velocity: result.velocity = min(127, max(1, result.velocity + step.value))
      case .transpose: result.pitch += step.value
      case .gate: result.duration *= Double(step.value) / 100
      case .delay: result.lag += Double(step.value) / 1000
      }
    }
    // Candidate3 rejects an invalid range, collision or overrun for the entire proposal.
    return result
  }
}
