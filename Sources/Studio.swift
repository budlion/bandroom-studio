import AVFoundation
import SwiftUI
import UniformTypeIdentifiers

struct Document: FileDocument {
  static var readableContentTypes: [UTType] { [.data] }
  var data: Data
  init(_ d: Data) { data = d }
  init(configuration: ReadConfiguration) throws {
    data = configuration.file.regularFileContents ?? Data()
  }
  func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
    FileWrapper(regularFileWithContents: data)
  }
}
/// Session-local recording snapshot. Never include accompaniment, other takes or
/// an old microphone file. Only an explicit insert can add it to an Opus.
struct PerformanceTake3 {
  let id = UUID()
  let parts: [Part3]
  let bpm: Int

  init?(_ song: Song, events: [Note], first: Int, micFrames: Int) {
    let selected = Set(song.tracks)
    guard let end = events.map(\.end).max(), first >= 0,
      events.allSatisfy({ $0.s >= first && selected.contains($0.t) && $0.d > 0 })
    else { return nil }
    var pass = song
    pass.events = events
    if events.contains(where: { $0.t == 4 }) {
      guard micFrames > 0, pass.voice != nil else { return nil }
    } else {
      pass.voice = nil
    }
    let start = Double(first) / 4
    let stop = Double(end) / 4
    var tracks = Opus.from(pass).parts.filter { !$0.notes.isEmpty || !$0.clips.isEmpty }
    guard !tracks.isEmpty else { return nil }
    for i in tracks.indices {
      var p = tracks[i]
      p.solo = false
      p.mute = false
      for j in p.notes.indices { p.notes[j].start -= start }
      for j in p.clips.indices {
        p.clips[j].start -= start
        // The stage rounds a recording up to a grid step. The actual frame
        // count is authoritative, including when a step ends between samples.
        p.clips[j].duration = Double(micFrames) / 44100
      }
      if p.instrument == 1 {
        p.rig = song.rigAt(first)
        p.rigCues = p.rigCues.compactMap { cue in
          guard start < cue.beat && cue.beat < stop else { return nil }
          return RigCue3(beat: cue.beat - start, rig: cue.rig)
        }
      }
      if let sends = p.curves.removeValue(forKey: "sendA") {
        p.sendA = sends.last(where: { $0.beat <= start })?.value ?? p.sendA
        let future = sends.filter { start < $0.beat && $0.beat < stop }
        if !future.isEmpty {
          p.curves["sendA"] = [Knot3(beat: 0, value: p.sendA, shape: "hold")]
            + future.map { Knot3(beat: $0.beat - start, value: $0.value, shape: "hold") }
        }
      }
      tracks[i] = p
    }
    parts = tracks
    bpm = song.bpm
  }

  /// Each note occupies its original number of quarter beats. Mic clips retain
  /// their real duration. Preserve the destination meter, ramps and room buses.
  func adding(to original: Opus, at beat: Double) throws -> Opus {
    guard (0..<original.length).contains(beat), let last = original.bars.last else {
      throw OpusError(tr("请选择工程内的起点。", "Choose a position inside the project."))
    }
    var score = original
    var requiredBeat = beat
    var requiredSeconds = 0.0
    let clock = original.clock
    let extra = Bar3(n: last.n, d: last.d, bpm: last.endBPM, endBPM: last.endBPM)
    func time(_ q: Double) -> Double {
      clock.seconds(q) + max(0, q - clock.length) * 60 / last.endBPM
    }
    for var p in parts {
      for i in p.notes.indices {
        p.notes[i].start += beat
        let n = p.notes[i]
        let end = n.start + n.duration
        requiredBeat = max(requiredBeat, end)
        requiredSeconds = max(requiredSeconds, time(end) + n.lag)
      }
      for i in p.clips.indices {
        p.clips[i].start += beat
        let region = p.clips[i]
        requiredSeconds = max(requiredSeconds, time(region.start) + region.duration)
      }
      for i in p.rigCues.indices { p.rigCues[i].beat += beat }
      if let sends = p.curves["sendA"] {
        // A voice recording can finish before its grid endpoint at the new tempo.
        let audible = sends.filter { point in
          guard let region = p.clips.first else { return true }
          return time(point.beat + beat) < time(region.start) + region.duration
        }
        p.curves["sendA"] = audible.map {
          Knot3(beat: $0.beat + beat, value: $0.value, shape: $0.shape)
        }
      }
      score.parts.append(p)
    }
    var length = clock.length
    while length < requiredBeat || time(length) + 1e-8 < requiredSeconds {
      guard score.bars.count < 512 else {
        throw OpusError(tr("超过 512 小节。请提前插入。", "Exceeds 512 bars. Try an earlier position."))
      }
      score.bars.append(extra)
      length += extra.beats
    }
    return try score.checked()
  }
}

final class Studio: ObservableObject {
  @Published private(set) var lastTake: PerformanceTake3?
  private var recorded = [Note]()

  func insertTake(_ id: UUID, revision: UUID, at beat: Double) throws {
    guard let desk, producing, !rec, let take = lastTake, take.id == id, revision == desk.revision else {
      throw OpusError(l("录音或工程已改变，请重新打开。", "Take or project changed. Reopen the insert panel."))
    }
    let candidate = try take.adding(to: desk.score, at: beat)
    desk.install(candidate)
    guard desk.score == candidate else { throw OpusError(desk.error) }
    desk.focus = take.parts[0].id
    desk.seek(beat)
    desk.tab = take.parts[0].instrument == 4 ? 4 : 0
    desk.hint = l("已插入演奏，可一步撤销。", "Take inserted. Undo removes the entire take.")
    lastTake = nil
    takeGeneration = UUID()
  }

  @Published var producing=true
  weak var desk:Desk3?
  @Published var agentEnabled = false
  @Published var showBoard = true
  @Published var song = Song.rock() {
    didSet {
      // Once an edit is made the borrowed instrument is part of the performance.
      auditionBase = nil
      stageRevision = UUID()
      if song.pan != oldValue.pan || song.reverb != oldValue.reverb || song.tones != oldValue.tones
      {
        if !running || previewHall || !song.reverbAutomation || song.halls.isEmpty {
          audio.mix.setRoom(song)
        }
      }
      if song.rig != oldValue.rig || song.tones[1] != oldValue.tones[1]
        || song.volume[1] != oldValue.volume[1] || song.mute != oldValue.mute
        || song.solo != oldValue.solo
      {
        audio.mix.setGuitar(song)
      }
    }
  }
  @Published var track = 1
  @Published var bar = 0
  @Published var mode = 0
  @Published var page = 0
  @Published var dirty = false
  @Published var silent = false
  @Published var full = false
  @Published var fold = false
  @Published var enMode = StudioLanguage.shared.english {
    didSet { StudioLanguage.shared.english = enMode }
  }
  @Published var running = false
  @Published var rec = false
  @Published var metro = false
  @Published var pos = 0.0
  @Published var follow = true
  @Published var zoom = 1.0
  @Published var split: Bool?
  @Published var oct = 2
  @Published var velocity = 96
  @Published var sustain = false
  @Published var magnify = false
  @Published var strum = false
  @Published var strings = true
  @Published var fret = 0
  @Published var shape = [0, 1, 0, 2, 3, -1]
  @Published var held = [Int: Note]()
  @Published var practice: Practice3?
  var practiceTimer: Timer?
  // Reserve a block away from the computer-key offsets and live API IDs.
  private static let midiKeys = -4096 ..< -2048
  @Published private(set) var midiPedals = Set<Int>()
  private var sustainedMIDI = Set<Int>()
  @Published var sheet = ""
  @Published var alert = ""
  @Published var notice = ""
  @Published var busy = false
  @Published var opening = false
  @Published var exporting = false
  @Published var draft = ""
  @Published var edit = Note(t: 0, n: 60, s: 0, d: 4)
  @Published var file = Document(Data())
  @Published var filename = ""
  @Published var type = UTType.data
  @Published var analysis = [Note]()
  @Published var input: Data?
  @Published var offset = 0.0
  @Published var span = 0
  var inputMode = false
  let audio = Audio()
  // Keep the voice bytes in Song and decode only if the voice really changes.
  // The selection belongs to its score, even when a track is added or removed.
  struct StageStep {
    let song: Song
    let track: Int, bar: Int
    let take: PerformanceTake3?
    let takeGeneration: UUID
    let revision: UUID
  }
  private typealias StageHistory = CommandHistory3<StageStep, StudioAction3>
  private var history = StageHistory { $0.revision == $1.revision }
  #if BANDROOM_TESTING
    var undoStack: [StageStep] { history.undoStates }
    var redoStack: [StageStep] { history.redoStates }
  #endif
  private var takeGeneration = UUID()
  private var recordingSnapshotted = false
  var mic = [Float](), timer: Timer?, origin = 0, limit = 0
  var queue = [Note](), next = 0, beat = 0, recorder: AVAudioRecorder?, preview: AVAudioPlayer?
  private struct Workspace {
    var song: Song
    var track: Int, bar: Int
    var history: StageHistory
    var dirty: Bool
  }
  private var workspaces = [Genre: Workspace]()
  private var auditionBase: (song: Song, track: Int)?
  private(set) var stageRevision = UUID()
  private let stageFolder: URL
  private let preferences: UserDefaults
  private let recoveryEnabled: Bool
  private let stageIO = DispatchQueue(label: "studio.bandroom.performance", qos: .userInitiated)
  private func sessionURL(_ genre: Genre, recovery: Bool = false) -> URL {
    stageFolder.appendingPathComponent(genre.rawValue + (recovery ? ".draft.bandroom" : ".bandroom"))
  }
  var session: URL { sessionURL(song.genre) }
  init(restore: Bool = true, stageFolder: URL? = nil, preferences: UserDefaults = .standard) {
    self.stageFolder = stageFolder ?? URL.applicationSupportDirectory.appending(path: "Bandroom-Rebuilt3")
    self.preferences = preferences
    recoveryEnabled = restore || stageFolder != nil
    audio.mix.setGuitar(song)
    audio.onOutputChanged = { [weak self] silent in self?.silent = silent }
    if restore {
      let last = Genre(rawValue: preferences.string(forKey: "Bandroom3.LastGenre") ?? "") ?? .rock
      do { _ = try restoreStage(last) }
      catch { alert = l("无法读取上次保存", "Session unreadable") }
    }
  }
  // A draft never replaces the last manually saved performance. If it cannot be
  // read, keep it on disk and try that saved copy instead.
  private func restoreStage(_ style: Genre) throws -> Bool {
    for recovery in [true, false] {
      let url = sessionURL(style, recovery: recovery)
      guard FileManager.default.fileExists(atPath: url.path) else { continue }
      do {
        let saved = try Song.read(Data(contentsOf: url, options: .mappedIfSafe))
        guard saved.genre == style else { throw Failure.invalid }
        try install(saved)
        dirty = recovery
        return true
      } catch {
        if !recovery { throw error }
        alert = l("演奏草稿无法读取，尝试打开上次保存。", "Unreadable draft. Trying the last saved performance.")
      }
    }
    return false
  }
  func switchGenre(_ style: Genre) {
    guard style != song.genre else { return }
    guard finishPerformance() else { return }
    do {
      if let cached = workspaces[style] {
        try install(cached.song)
        dirty = cached.dirty
        history = cached.history
        select(cached.track, cached.bar)
      } else if try !restoreStage(style) {
        try install(style == .rock ? .rock() : .classical())
      }
    } catch { alert = error.localizedDescription }
  }
  func auditionInstrument(_ t: Int, _ piano: PianoVoice? = nil) {
    stop()
    do {
      try audio.start()
      silent = audio.silent
      var patch = song
      if let piano { patch.piano = piano }
      if t == 4 && mic.isEmpty { return }
      let now = audio.mix.now
      let root = clip(60, max(0, low[t]), max(low[t], high[t] - 7))
      let ns = t == 4 ? [0] : t == 3 ? [0, 2, 1] : [root, root + 4, root + 7]
      for (i, n) in ns.enumerated() {
        audio.mix.add(
          Note(t: t, n: n, s: 0, d: 4, v: 88), now + i * 11025, t == 4 ? rate * 3 : 19300, patch,
          mic)
      }
    } catch { alert = error.localizedDescription }
  }
  func applyScript(_ value: Song, play: Bool) {
    do {
      let voice = value.voice == song.voice ? mic : try value.voice.map { try decode($0) } ?? []
      stop()
      snapshot(.script)
      lastTake = nil
      song = value
      mic = voice
      page = 0
      mode = 0
      select(value.events.first?.t ?? 0, 0)
      if play { start() }
    } catch { alert = error.localizedDescription }
  }
  func auditionRig(_ rig: GuitarRig? = nil) {
    var song = self.song
    if let rig { song.rig = rig }
    if !running { audio.mix.clear() }
    song.automation = false
    do {
      try audio.start()
      silent = audio.silent
      audio.mix.setGuitar(song)
      let start = audio.mix.now
      let chord =
        song.rig.source == .electric || song.rig.source == .muted
        ? [40, 47, 52] : [40, 47, 52, 55, 59, 64]
      for (i, n) in chord.enumerated() {
        audio.mix.add(
          Note(t: 1, n: n, s: 0, d: 6, v: 98 - i * 4), start + i * 640, sampleFrame(0.95), song, [])
      }
    } catch { alert = error.localizedDescription }
  }
  func l(_ zh: String, _ eng: String) -> String { enMode ? eng : zh }
  func name(_ t: Int) -> String { (enMode ? en : cn)[t] }
  func sectionName(_ i: Int) -> String {
    let s = song.sections[i]
    return enMode ? tr(s) : (["Intro": "前奏", "Verse": "主歌", "Chorus": "副歌", "Outro": "尾奏"][s] ?? s)
  }
  // Only access this marker from stageIO, including during a synchronous flush.
  private var persistedDraft: UUID?
  private func writeStage(_ value: Song, revision: UUID, recovery: Bool) throws {
    if recovery && persistedDraft == revision { return }
    let fm = FileManager.default
    try fm.createDirectory(at: stageFolder, withIntermediateDirectories: true)
    let bytes = try JSONEncoder().encode(value)
    guard bytes.count <= 140_000_000 else { throw OpusError("Performance exceeds the session size limit") }
    try bytes.write(to: sessionURL(value.genre, recovery: recovery), options: .atomic)
    let draft = sessionURL(value.genre, recovery: true)
    if !recovery && fm.fileExists(atPath: draft.path) { try fm.removeItem(at: draft) }
    persistedDraft = recovery ? revision : nil
    preferences.set(value.genre.rawValue, forKey: "Bandroom3.LastGenre")
  }
  private func stageFailure(_ error: Error) {
    alert = l("演奏保存失败 · ", "Could not save performance · ") + error.localizedDescription
  }
  func save() {
    guard !rec else {
      alert = l("请先停止录制。", "Stop recording before saving.")
      return
    }
    let value = song, revision = stageRevision
    do {
      try stageIO.sync { try writeStage(value, revision: revision, recovery: false) }
      if auditionBase != nil { snapshot(.addTrack) }
      auditionBase = nil
      dirty = false
      notice = l("已保存", "Saved")
      DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) { self.notice = "" }
    } catch { stageFailure(error) }
  }
  // Do not encode audio on each key release. The recorder commits the final
  // held notes and closes the microphone file before the draft is queued.
  private func checkpointRecording() {
    guard dirty, recoveryEnabled else { return }
    let value = auditionBase?.song ?? song, revision = stageRevision
    stageIO.async {
      do { try self.writeStage(value, revision: revision, recovery: true) }
      catch {
        DispatchQueue.main.async {
          if self.dirty && self.stageRevision == revision { self.stageFailure(error) }
        }
      }
    }
  }
  @discardableResult func finishPerformance(leaving: Bool = true) -> Bool {
    stop(checkpoint: false)
    if dirty && recoveryEnabled {
      let value = auditionBase?.song ?? song, revision = stageRevision
      do {
        try stageIO.sync { try writeStage(value, revision: revision, recovery: true) }
      } catch {
        stageFailure(error)
        return false
      }
    }
    guard alert.isEmpty else { return false }
    if leaving, let base = auditionBase {
      song = base.song
      select(base.track, bar)
    }
    return true
  }
  func returnToStudio() {
    guard finishPerformance() else { return }
    if dirty && recoveryEnabled {
      desk?.hint = l("演奏草稿已保存，制作台工程未变。", "Performance draft saved. Studio project unchanged.")
    }
    producing = true
  }
  var stageHistoryAvailable: Bool {
    !rec && !busy && !opening && !exporting && alert.isEmpty && sheet.isEmpty && practice == nil
  }
  var canUndo: Bool { stageHistoryAvailable && history.undoAction != nil }
  var canRedo: Bool { stageHistoryAvailable && history.redoAction != nil }
  var undoTitle: String { l("撤销", "Undo") + (history.undoAction.map { " " + $0.name } ?? "") }
  var redoTitle: String { l("重做", "Redo") + (history.redoAction.map { " " + $0.name } ?? "") }
  private var currentStep: StageStep {
    StageStep(song: auditionBase?.song ?? song, track: auditionBase?.track ?? track, bar: bar,
      take: lastTake, takeGeneration: takeGeneration, revision: stageRevision)
  }
  func snapshot() {
    switch sheet {
    case "library": snapshot(.tracks)
    case "reverb": snapshot(.space)
    case "blueprint", "scenes": snapshot(.rig)
    case "title": snapshot(.title)
    case "section", "chord", "loop", "bpm": snapshot(.timeline)
    default: snapshot(.notes)
    }
  }
  func snapshot(_ action: StudioAction3) {
    // Record one change on the first actual edit of a take. An empty pass
    // during count-in must not consume a history slot or discard redo.
    if rec {
      if recordingSnapshotted { return }
      recordingSnapshotted = true
    }
    history.capture(currentStep, label: rec ? .recording : action)
    dirty = true
  }
  /// User-initiated replacement is an edit. Initial restore and style switches
  /// use install directly so that unrelated workspaces keep their own history.
  func replacePerformance(_ next: Song) throws {
    stop()
    let previous = currentStep
    let old = next.genre == song.genre ? nil : workspaces[next.genre]
    let prior = history
    try install(next)
    if next.genre == previous.song.genre {
      history = prior
      history.capture(previous, label: .project)
    } else if let old {
      let base = StageStep(song: old.song, track: old.track, bar: old.bar, take: nil,
        takeGeneration: takeGeneration, revision: UUID())
      history = old.history
      history.capture(base, label: .project)
    }
  }
  func install(_ a: Song) throws {
    let voice = try a.voice.map { try decode($0) } ?? []
    stop()
    if song.genre != a.genre {
      workspaces[song.genre] = Workspace(
        song: auditionBase?.song ?? song, track: auditionBase?.track ?? track, bar: bar,
        history: history, dirty: dirty)
      workspaces[a.genre] = nil
    }
    lastTake = nil
    song = a
    audio.mix.setGuitar(a)
    mic = voice
    history = StageHistory { $0.revision == $1.revision }
    dirty = false
    track = a.genre == .rock ? 1 : 0
    bar = 0
    pos = 0
    mode = 0
    page = 0
    input = nil
    analysis = []
  }
  func undo() { moveHistory(forward: false) }
  func redo() { moveHistory(forward: true) }
  private func moveHistory(forward: Bool) {
    guard stageHistoryAvailable else { return }
    let current = currentStep
    var voice = mic
    let target: StageStep
    do {
      guard let next = try history.step(forward: forward, current: current, validate: { step in
        if step.song.voice != current.song.voice {
          voice = try step.song.voice.map { try decode($0) } ?? []
        }
      }) else { return }
      target = next
    } catch {
      alert = l("录音无法读取，当前演奏未变。", "Could not read the recording. Your performance is unchanged.")
      return
    }
    stop()
    // A consumed or superseded take cannot become available for insertion again.
    lastTake = target.takeGeneration == takeGeneration ? target.take : nil
    mic = voice
    song = target.song
    dirty = true
    select(song.tracks.contains(target.track) ? target.track : 0, clip(target.bar, 0, song.bars - 1))
  }
  func setStageTempo(_ bpm: Int) {
    let value = clip(bpm, 50, 210)
    guard value != song.bpm else { return }
    stop()
    snapshot(.timeline)
    song.bpm = value
  }
  func setStageLoop(_ enabled: Bool, range: ClosedRange<Int>? = nil) {
    let start = range?.lowerBound ?? song.lo
    let end = range?.upperBound ?? song.hi
    guard start >= 0, end < song.bars, enabled != song.loop || start != song.lo || end != song.hi else { return }
    snapshot(.timeline)
    song.lo = start
    song.hi = end
    song.loop = enabled
  }
  func openInstruments(_ preferred: Int) {
    let target = preferred != 4 && cn.indices.contains(preferred) ? preferred : (track == 4 ? 0 : track)
    if !song.tracks.contains(target) {
      // Extend the live mixer arrays for this instrument without permanently
      // adding an empty track when the user simply auditions a tone.
      let base = (song, track)
      song.toggle(target)
      auditionBase = base
    }
    select(target, bar)
    mode = 0
    full = true
    producing = false
  }
  func select(_ t: Int, _ b: Int) {
    voiceRequest = nil
    pausePractice(exit: true)
    releaseAll()
    track = t
    bar = b
    if !running { pos = Double(b * 16) }
    if t == 4 && mode == 1 { mode = 0 }
    if let i = song.tracks.firstIndex(of: t) { page = min(page, i) }
  }
  func splice(_ i: Int, _ count: Int, _ add: Int, copy: Bool = false) {
    stop()
    snapshot(.timeline)
    song.splice(i, count, add, copy: copy)
    select(track, min(song.bars - 1, copy ? i : bar))
  }
  private var previewHall = false
  func auditionHall(_ from: Int) {
    stop()
    bar = clip(from, 0, song.bars - 1)
    start(false, audition: true)
  }
  func start(_ record: Bool = false, audition: Bool = false) {
    guard practice == nil else { return }
    stop()
    previewHall = audition
    do {
      try audio.start()
      silent = audio.silent
    } catch {
      alert = error.localizedDescription
      return
    }
    if !audition && song.loop && !(song.lo...song.hi).contains(bar) { bar = song.lo }
    queueStart = bar
    let first = bar * 16
    limit = (!audition && song.loop ? song.hi + 1 : song.bars) * 16
    if record {
      takeGeneration = UUID()
      lastTake = nil
    }
    rec = record
    running = true
    let recordMic = record && track == 4
    let delay = record ? (recordMic ? 0.32 : song.step * 16 + 0.08) : 0.045
    if recordMic && silent {
      stop()
      alert = l("音频设备尚未连接，请检查系统音频设备后重试", "Audio device unavailable. Check audio settings.")
      return
    }
    if recordMic {
      do {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(
          UUID().uuidString + ".wav")
        let r = try AVAudioRecorder(
          url: url,
          settings: [
            AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: 44100, AVNumberOfChannelsKey: 1,
            AVLinearPCMBitDepthKey: 16,
          ])
        guard r.prepareToRecord(),
          r.record(
            atTime: r.deviceCurrentTime + delay, forDuration: Double(limit - first) * song.step)
        else { throw Failure.invalid }
        recorder = r
      } catch {
        stop()
        alert = error.localizedDescription
        return
      }
    }
    origin = audio.mix.now + sampleFrame(delay - Double(first) * song.step)
    var performance = song
    if audition { performance.reverbAutomation = false }
    audio.mix.sequence(performance, origin: origin, first: first)
    queue = song.events.filter { $0.end > first && $0.s < limit && !(recordMic && $0.t == 4) }
      .sorted { time($0) < time($1) }
    next = 0
    beat = first
    if record && !recordMic {
      for i in 1...4 { click(first - 4 * i) }
    }
    timer = Timer(timeInterval: 0.014, repeats: true) { [weak self] _ in self?.tick() }
    RunLoop.main.add(timer!, forMode: .common)
    tick()
  }
  func time(_ e: Note) -> Int { origin + sampleFrame(song.step * Double(e.s) + e.lag) }
  func click(_ s: Int) {
    audio.mix.add(
      Note(t: -1, n: s % 16 == 0 ? 1 : 0, s: s, d: 1), origin + sampleFrame(Double(s) * song.step),
      4000, song, [])
  }
  func tick() {
    audio.mix.prime()
    let now = audio.mix.now
    let x = Double(now - origin) / (44100 * song.step)
    if x >= Double(limit) {
      if song.loop && !rec && !previewHall {
        bar = song.lo
        start()
      } else {
        stop()
        bar = song.loop ? song.lo : 0
        pos = Double(bar * 16)
      }
      return
    }
    if silent && !rec && !audio.silent { silent = false }
    if abs(x - pos) > 0.18 || pos < 0 { pos = x }
    if x >= 0 && follow && bar != Int(x) / 16 { bar = Int(x) / 16 }
    while beat < limit && origin + sampleFrame(Double(beat) * song.step) <= now + 5072 {
      if metro { click(beat) }
      beat += 4
    }
    while next < queue.count && time(queue[next]) <= now + 5072 {
      var e = queue[next]
      next += 1
      if !song.audible(e.t) { continue }
      let start = time(e)
      let miss = max(0, now - start)
      if e.t == 4 { e.sourceOffset = (e.sourceOffset ?? 0) + Double(miss) / 44100 }
      if e.t == 3 && miss > 1000 { continue }
      audio.mix.add(
        e, max(now, start), max(1, sampleFrame(Double(e.d) * song.step) - miss), song, mic,
        Float(song.volume[e.t]))
    }
  }
  var micBar = 0
  func voiceRecord() {
    guard practice == nil else { return }
    if running {
      stop()
      return
    }
    let complete = voicePermissionHandler()
    AVCaptureDevice.requestAccess(for: .audio) { granted in
      DispatchQueue.main.async { complete(granted) }
    }
  }
  private var voiceRequest: UUID?
  /// A permission prompt can outlive its recording, track or workspace.
  func voicePermissionHandler() -> (Bool) -> Void {
    let request = UUID(), revision = stageRevision
    voiceRequest = request
    return { [weak self] granted in
      guard let self, self.voiceRequest == request else { return }
      self.voiceRequest = nil
      guard !self.producing, !self.running, self.track == 4, self.stageRevision == revision,
        self.stageHistoryAvailable else { return }
      guard granted else {
        self.alert = self.l("请在系统设置中允许麦克风", "Allow microphone access in Settings")
        return
      }
      self.micBar = self.song.loop && !(self.song.lo...self.song.hi).contains(self.bar)
        ? self.song.lo : self.bar
      self.start(true)
    }
  }
  func stop(checkpoint: Bool = true) {
    voiceRequest = nil
    let wasRecording = rec
    pausePractice(exit: true)
    timer?.invalidate()
    timer = nil
    releaseAll()
    audio.mix.clear()
    previewHall = false
    audio.mix.setRoom(song)
    audio.mix.setGuitar(song)
    preview?.stop()
    running = false
    rec = false
    pos = Double(bar * 16)
    if let r = recorder {
      recorder = nil
      r.stop()
      defer { try? FileManager.default.removeItem(at: r.url) }
      do {
        let data = try Data(contentsOf: r.url)
        let samples = try decode(data)
        let d = min(limit - micBar * 16, Int(ceil(Double(samples.count) / (44100 * song.step))))
        guard d > 0, song.events.filter({ $0.t != 4 }).count < 16384 else { throw Failure.invalid }
        snapshot(.recording)
        song.voice = data
        mic = samples
        song.events.removeAll { $0.t == 4 }
        let event = Note(t: 4, n: 0, s: micBar * 16, d: d, v: 112)
        song.events.append(event)
        recorded.append(event)
      } catch { alert = l("未取得有效录音", "No recording captured") }
    }
    if wasRecording {
      recordingSnapshotted = false
      lastTake = PerformanceTake3(song, events: recorded, first: queueStart * 16, micFrames: mic.count)
      recorded.removeAll()
      if checkpoint { checkpointRecording() }
    }
  }
  func hit(_ key: Int, _ n: Int, _ u: Double = 0.5, _ string: Int? = nil, _ fret: Int? = nil) {
    guard track != 4, (low[track]...high[track]).contains(n) else { return }
    if practice != nil && (practice?.playback != nil || held[key] != nil) { return }
    if held[key]?.n == n && held[key]?.string == string { return }
    release(key)
    do {
      try audio.start()
      silent = audio.silent
    } catch {
      alert = error.localizedDescription
      return
    }
    let strength = track == 3 ? 1.22 - 1.25 * abs(u - 0.5) : 0.55 + 0.7 * u
    strike(key, n, clip(Int(Double(velocity) * strength), 1, 127), string, fret)
  }
  private func strike(_ key: Int, _ n: Int, _ strength: Int, _ string: Int?, _ fret: Int?) {
    if practice != nil {
      guard track == 0, !running, !rec, !exporting, practice?.playback == nil,
        held.keys.allSatisfy(sustainedMIDI.contains) else { return }
      practice?.play(n)
    }
    let x = Double(audio.mix.now - origin) / (44100 * song.step)
    let lag = [1, 2, 6, 7].contains(track)
    let s =
      rec && x >= Double((queueStart) * 16) && x < Double(limit)
      ? clip(Int(lag ? floor(x) : x.rounded()), 0, limit - 1) : -1
    let e = Note(
      t: track, n: n, s: s, d: 1, v: strength,
      lag: lag && s >= 0 ? max(0, (x - Double(s)) * song.step) : 0, string: string, fret: fret)
    held[key] = e
    audio.mix.add(e, audio.mix.now, rate * 620, song, mic, Float(song.volume[track]))
  }
  var queueStart = 0
  func release(_ key: Int) {
    guard var e = held.removeValue(forKey: key) else { return }
    // The hardware pedal already defers note-off. Do not add the touch Hold delay.
    let tail = practice != nil || Self.midiKeys.contains(key) ? 0
      : (strum && track == 1 || [6, 7].contains(track)) ? 37485 : sustain ? rate * 3 : 0
    audio.mix.off(e.id, delay: tail)
    if rec && e.s >= 0 && song.events.count < 16384 {
      if e.t != 3 {
        e.d = clip(
          Int((Double(audio.mix.now - origin + tail) / (44100 * song.step)).rounded()) - e.s, 1,
          limit - e.s)
      }
      snapshot()
      song.events.append(e)
      recorded.append(e)
      dirty = true
    }
  }
  func releaseAll() {
    midiPedals.removeAll()
    sustainedMIDI.removeAll()
    for k in Array(held.keys) { release(k) }
  }
  func bindPerformanceMIDI(_ input: Keyboard3) {
    // Use the stage mixer for sound, recording and key highlights. The capture
    // panel's independent monitor must not play another copy of each note.
    input.monitor = false
    input.onPerformance = { [weak self] kind, channel, a, b in
      self?.performanceMIDI(kind, channel, a, b)
    }
    input.onDisconnect = { [weak self] in self?.releaseMIDI() }
  }
  func releaseMIDI() {
    midiPedals.removeAll()
    sustainedMIDI.removeAll()
    for key in Array(held.keys) where Self.midiKeys.contains(key) { release(key) }
  }
  var acceptsPerformanceMIDI: Bool {
    !producing && mode == 0 && track != 4 && sheet.isEmpty && alert.isEmpty
      && !opening && !exporting && !busy
  }
  private func performanceMIDI(_ kind: Int, _ channel: Int, _ a: Int, _ b: Int) {
    guard acceptsPerformanceMIDI else { return }
    let first = Self.midiKeys.lowerBound + channel * 128
    if kind == 11 {
      guard [64, 120, 121, 123].contains(a) else { return }
      if a == 64, b >= 64 {
        midiPedals.insert(channel)
        return
      }
      midiPedals.remove(channel)
      let all = a == 120 || a == 123
      for key in Array(held.keys) where (first..<(first + 128)).contains(key) {
        if sustainedMIDI.remove(key) != nil || all { release(key) }
      }
      return
    }
    guard kind == 8 || kind == 9 else { return }
    let key = first + a
    if kind == 8 || b == 0 {
      if held[key] != nil && midiPedals.contains(channel) {
        sustainedMIDI.insert(key)
      } else {
        release(key)
      }
      return
    }
    let note = track == 3 ? drums.firstIndex(of: a) ?? -1 : a
    guard (low[track]...high[track]).contains(note) else { return }
    sustainedMIDI.remove(key)
    release(key)
    strike(key, note, b, nil, nil)
  }
  func output(_ ext: String, _ t: Int? = nil) {
    stop()
    busy = true
    let a = song
    filename = a.title + (t.map { "-" + en[$0] } ?? "") + "." + ext
    type = UTType(filenameExtension: ext) ?? .data
    DispatchQueue.global(qos: .userInitiated).async {
      do {
        let data = try ext == "wav" ? a.wav(t) : ext == "mid" ? a.midi() : JSONEncoder().encode(a)
        DispatchQueue.main.async {
          self.file = Document(data)
          self.busy = false
          self.exporting = true
        }
      } catch {
        DispatchQueue.main.async {
          self.busy = false
          self.alert = error.localizedDescription
        }
      }
    }
  }
}
