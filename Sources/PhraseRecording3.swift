import AVFoundation

/// Frozen when the recording sheet opens. A loop takes priority over the playhead.
struct PhraseSelection3 {
  let score: Opus
  let revision: UUID
  let focus: UUID
  let at: Double
  let loop: BarLoop3?
  var first: Int { loop?.first ?? score.clock.bar(at) }

  init(_ desk: Desk3) {
    score = desk.score
    revision = desk.revision
    focus = desk.focus
    at = desk.at
    loop = desk.loop
  }

  func validate(_ desk: Desk3) throws {
    guard revision == desk.revision, focus == desk.focus, at == desk.at, loop == desk.loop else {
      throw OpusError(tr("工程或选段已变，请重新打开录音室。", "Project or selection changed. Reopen Recording."))
    }
  }

  func timing() throws -> PhraseTiming3 {
    guard (loop?.count ?? 4) == 4, first >= 0, first <= score.bars.count - 4 else {
      throw OpusError(tr("请设置四小节循环，或关闭循环并定位到至少还剩四小节的位置。",
        "Set a four-bar loop, or turn off Loop and start with at least four bars left."))
    }
    guard score.parts.count < 96, score.noteCount < 100000 else {
      throw OpusError(tr("工程已达轨道或音符上限。", "Track or note limit reached."))
    }
    return PhraseTiming3(clock: score.clock, first: first)
  }
}

/// All offsets use the same rounded frame boundaries as Studio's loop playback.
/// Count one bar at the initial tempo, then follow the original tempo map.
struct PhraseTiming3 {
  let clock: BeatClock3
  let first: Int
  var bar: Bar3 { clock.bars[first] }
  var start: Double { clock.beats[first] }
  var end: Double { clock.beats[first + 4] }
  var frames: Range<Int> {
    sampleFrame(clock.times[first])..<sampleFrame(clock.times[first + 4])
  }
  var pulse: Double { 60 / bar.bpm * 4 / Double(bar.d) }
  var countFrames: Int { sampleFrame(Double(bar.n) * pulse) }
  var duration: Double { Double(frames.count) / 44100 }

  func beat(_ seconds: Double) -> Double {
    if seconds <= 0 { return start }
    if seconds >= duration { return end }
    return min(end, clock.beat(clock.times[first] + seconds))
  }
}

struct PhraseTake3: Identifiable {
  let id = UUID()
  let selection: PhraseSelection3
  let score: Opus
  let part: Part3

  fileprivate init(selection: PhraseSelection3, part: Part3) throws {
    guard !part.notes.isEmpty else {
      throw OpusError(tr("没有录到音符。预备拍后再弹奏。", "No notes recorded. Play after the count-in."))
    }
    var candidate = selection.score
    candidate.parts.append(part)
    self.selection = selection
    self.part = part
    score = try candidate.checked()
  }
}

extension Desk3 {
  func insertPhrase(_ take: PhraseTake3, auditioned: UUID?) throws {
    try take.selection.validate(self)
    guard auditioned == take.id else {
      throw OpusError(tr("请先听完本次跟录。", "Listen to this take before inserting."))
    }
    install(take.score)
    guard score == take.score else { throw OpusError(error) }
    focus = take.part.id
    seek(score.clock.start(of: take.selection.first))
    tab = 0
    hint = tr("已插入跟录，可一步撤销。", "Take inserted. Undo removes the new track.")
  }
}

/// Receives CoreMIDI packet times and screen events on the same host clock.
/// The UI timer is only a display. Delayed releases clamp to the final barline.
final class PhraseRecording3 {
  enum Key: Hashable {
    case touch(Int)
    case midi(Int, Int)
  }
  enum Monitor {
    case down(Note)
    case up(UUID)
  }

  let selection: PhraseSelection3
  let timing: PhraseTiming3
  let origin: UInt64
  let end: UInt64
  private var part: Part3
  private let capacity: Int
  private var held = [Key: Tone3]()
  private var pedals = Set<Int>()
  private var sustained = Set<Key>()
  private let monitor: (Monitor) -> Void
  private(set) var closed = false
  var count: Int { part.notes.count + held.count }
  var pressed: Set<Int> { Set(held.values.map(\.pitch)) }

  init(selection: PhraseSelection3, instrument: Int, playbackStart: UInt64,
    monitor: @escaping (Monitor) -> Void = { _ in }) throws {
    self.selection = selection
    timing = try selection.timing()
    guard cn.indices.contains(instrument), instrument != 4 else { throw Failure.invalid }
    let name = tr("跟录 · " + cn[instrument], "Take · " + en[instrument])
    part = Part3(name: name, instrument: instrument)
    // Keep the new track audible alongside any already soloed tracks.
    part.solo = selection.score.parts.contains(where: \.solo)
    capacity = 100000 - selection.score.noteCount
    origin = playbackStart + AVAudioTime.hostTime(forSeconds: Double(timing.countFrames) / 44100)
    end = origin + AVAudioTime.hostTime(forSeconds: timing.duration)
    self.monitor = monitor
  }

  func elapsed(_ stamp: UInt64) -> Double {
    stamp < origin ? -AVAudioTime.seconds(forHostTime: origin - stamp)
      : AVAudioTime.seconds(forHostTime: stamp - origin)
  }

  private func release(_ key: Key, _ stamp: UInt64) {
    sustained.remove(key)
    guard var note = held.removeValue(forKey: key) else { return }
    monitor(.up(note.id))
    let stop = stamp >= end ? timing.end : timing.beat(elapsed(stamp))
    note.duration = min(timing.end - note.start, max(1.0 / 3840, stop - note.start))
    part.notes.append(note)
  }

  private func strike(_ key: Key, _ pitch: Int, _ velocity: Int, _ stamp: UInt64) {
    release(key, stamp)
    let t = part.instrument
    let start = timing.beat(elapsed(stamp))
    guard count < capacity, (low[t]...high[t]).contains(pitch), (1...127).contains(velocity),
      start <= timing.end - 1.0 / 3840 else { return }
    let note = Tone3(pitch: pitch, start: start, duration: 1, velocity: velocity)
    held[key] = note
    monitor(.down(Note(id: note.id, t: t, n: pitch, s: -1, d: 1, v: velocity)))
  }

  func touch(_ finger: Int, pitch: Int?, at stamp: UInt64) {
    guard !closed, stamp >= origin, stamp < end else { return }
    let key = Key.touch(finger)
    if let pitch {
      if held[key]?.pitch != pitch { strike(key, pitch, 96, stamp) }
    } else {
      release(key, stamp)
    }
  }

  func midi(_ stamp: UInt64, _ kind: Int, _ channel: Int, _ a: Int, _ b: Int) {
    guard !closed, stamp >= origin, stamp < end else { return }
    let key = Key.midi(channel, a)
    if kind == 9 && b > 0 {
      let pitch = part.instrument == 3 ? drums.firstIndex(of: a) ?? -1 : a
      strike(key, pitch, b, stamp)
    } else if kind == 8 || kind == 9 {
      if pedals.contains(channel), held[key] != nil { sustained.insert(key) }
      else { release(key, stamp) }
    } else if kind == 11, [64, 120, 121, 123].contains(a) {
      if a == 64 && b >= 64 {
        pedals.insert(channel)
      } else {
        pedals.remove(channel)
        for case let .midi(ch, n) in Array(held.keys) where ch == channel {
          let k = Key.midi(ch, n)
          if a == 120 || a == 123 || sustained.contains(k) { release(k, stamp) }
        }
      }
    }
  }

  func finish(at stamp: UInt64) throws -> PhraseTake3 {
    guard !closed else { throw Failure.invalid }
    closed = true
    for key in Array(held.keys) { release(key, stamp) }
    part.notes.sort { $0.start < $1.start }
    return try PhraseTake3(selection: selection, part: part)
  }
}
