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
final class Studio: ObservableObject {
  @Published var producing=true
  weak var desk:Desk3?
  @Published var agentEnabled = false
  @Published var showBoard = true
  @Published var song = Song.rock() {
    didSet {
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
  var undoStack = [Song](), mic = [Float](), timer: Timer?, origin = 0, limit = 0
  var queue = [Note](), next = 0, beat = 0, recorder: AVAudioRecorder?, preview: AVAudioPlayer?
  private struct Workspace {
    var song: Song
    var track: Int, bar: Int
    var history: [Song]
    var dirty: Bool
  }
  private var workspaces = [Genre: Workspace]()
  private func sessionURL(_ genre: Genre) -> URL {
    URL.applicationSupportDirectory.appending(
      path: "Bandroom-Rebuilt3/" + genre.rawValue + ".bandroom")
  }
  var session: URL { sessionURL(song.genre) }
  init(restore: Bool = true) {
    audio.mix.setGuitar(song)
    audio.onOutputChanged = { [weak self] silent in self?.silent = silent }
    if restore {
      let last =
        Genre(rawValue: UserDefaults.standard.string(forKey: "Bandroom3.LastGenre") ?? "") ?? .rock
      if let d = try? Data(contentsOf: sessionURL(last)) {
        do { try install(Song.read(d)) } catch { alert = l("无法读取上次保存", "Session unreadable") }
      }
    }
  }
  func switchGenre(_ style: Genre) {
    guard style != song.genre else { return }
    do {
      if let cached = workspaces[style] {
        try install(cached.song)
        dirty = cached.dirty
        undoStack = cached.history
        select(cached.track, cached.bar)
      } else if let d = try? Data(contentsOf: sessionURL(style)) {
        try install(Song.read(d))
      } else {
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
      snapshot()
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
  func save() {
    do {
      try FileManager.default.createDirectory(
        at: session.deletingLastPathComponent(), withIntermediateDirectories: true)
      try JSONEncoder().encode(song).write(to: session, options: .atomic)
      UserDefaults.standard.set(song.genre.rawValue, forKey: "Bandroom3.LastGenre")
      dirty = false
      notice = l("已保存", "Saved")
      DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) { self.notice = "" }
    } catch { alert = error.localizedDescription }
  }
  func snapshot() {
    undoStack.append(song)
    if undoStack.count > 40 { undoStack.removeFirst() }
    dirty = true
  }
  func install(_ a: Song) throws {
    let voice = try a.voice.map { try decode($0) } ?? []
    stop()
    if song.genre != a.genre {
      workspaces[song.genre] = Workspace(
        song: song, track: track, bar: bar, history: undoStack, dirty: dirty)
      workspaces[a.genre] = nil
    }
    song = a
    audio.mix.setGuitar(a)
    mic = voice
    undoStack = []
    dirty = false
    track = a.genre == .rock ? 1 : 0
    bar = 0
    pos = 0
    mode = 0
    page = 0
    input = nil
    analysis = []
  }
  func undo() {
    stop()
    guard let a = undoStack.popLast() else { return }
    if song.voice != a.voice { mic = (try? a.voice.map { try decode($0) }) ?? [] }
    song = a
    dirty = true
    select(song.tracks.contains(track) ? track : 0, min(bar, song.bars - 1))
  }
  func openInstruments(_ preferred: Int) {
    let target = preferred != 4 && song.tracks.contains(preferred) ? preferred : (track == 4 ? 0 : track)
    select(target, bar)
    mode = 0
    full = true
    producing = false
  }
  func select(_ t: Int, _ b: Int) {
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
    snapshot()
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
      snapshot()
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
    AVCaptureDevice.requestAccess(for: .audio) { ok in
      DispatchQueue.main.async {
        if ok && self.track == 4 {
          self.micBar =
            (self.song.loop && !(self.song.lo...self.song.hi).contains(self.bar))
            ? self.song.lo : self.bar
          self.start(true)
        } else if !ok {
          self.alert = self.l("请在系统设置中允许麦克风", "Allow microphone access in Settings")
        }
      }
    }
  }
  func stop() {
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
        snapshot()
        song.voice = data
        mic = samples
        song.events.removeAll { $0.t == 4 }
        song.events.append(Note(t: 4, n: 0, s: micBar * 16, d: d, v: 112))
      } catch { alert = l("未取得有效录音", "No recording captured") }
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
      song.events.append(e)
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
