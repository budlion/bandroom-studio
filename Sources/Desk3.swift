import AVFoundation
import SwiftUI
import UniformTypeIdentifiers

final class Vault3 {
  let folder: URL
  let io = DispatchQueue(label: "studio.bandroom.vault", qos: .utility)
  private let byteLimit: Int
  init(_ url: URL, byteLimit: Int = Opus.maxProjectBytes) {
    folder = url
    self.byteLimit = byteLimit
  }
  var current: URL { folder.appendingPathComponent("current.json") }
  var backup: URL { folder.appendingPathComponent("previous.json") }
  func sizes() -> [String: Int64] {
    var result = [String: Int64]()
    for file in [current] + versions() {
      if let bytes = try? file.resourceValues(forKeys: [.fileSizeKey]).fileSize {
        result[file.lastPathComponent] = Int64(bytes)
      }
    }
    return result
  }
  func load() -> (Opus, String)? {
    for f in [current, backup] {
      if let s = try? Opus.read(Files3.read(f)) {
        return (s, f == current ? "已恢复上次会话" : "上次保存异常，已恢复前一份备份")
      }
    }
    return nil
  }
  // Accessed only by the serial writer. A digest is valid only after the
  // checked score has reached disk. Unknown bytes always take the full decoder.
  private var lastWrittenDigest: String?
  func store(_ score: Opus, version: Bool = false) throws {
    let fm = FileManager.default
    try fm.createDirectory(at: folder, withIntermediateDirectories: true)
    _ = try score.checked()
    let data = try score.data3(limit: byteLimit)
    if version {
      let formatter = DateFormatter()
      formatter.dateFormat = "yyyy-MM-dd HH.mm.ss"
      let name = String(score.title.prefix(38)).replacingOccurrences(of: "/", with: "－")
        .replacingOccurrences(of: ":", with: "－")
      let shortName = name.utf8.count <= 155 ? name : "工程"
      let file =
        formatter.string(from: Date()) + " · " + shortName + " · " + UUID().uuidString.prefix(5)
        + ".json"
      try data.write(to: folder.appendingPathComponent(String(file)), options: .atomic)
    } else {
      if let raw = try? Files3.read(current) {
        let unchanged = lastWrittenDigest.map { Files3.hash(raw) == $0 } ?? false
        if unchanged || (try? Opus.read(raw)) != nil {
          try raw.write(to: backup, options: .atomic)
        }
      }
      try data.write(to: current, options: .atomic)
      lastWrittenDigest = Files3.hash(data)
    }
  }
  func versions() -> [URL] {
    let files =
      (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil))
      ?? []
    return files.filter { $0.pathExtension == "json" && $0.lastPathComponent != "current.json" }
      .sorted { $0.lastPathComponent > $1.lastPathComponent }
  }
}

struct BarLoop3: Equatable {
  let first, count: Int
  // Playback caches are stereo 16-bit PCM at the engine rate, with a 44-byte header.
  func slice(_ data: Data, clock: BeatClock3) throws -> Data {
    guard first >= 0, count > 0, first < clock.bars.count,
      count <= clock.bars.count - first, data.count >= 44,
      data.prefix(4) == Data("RIFF".utf8), data[36..<40] == Data("data".utf8)
    else { throw Failure.invalid }
    let lo = sampleFrame(clock.times[first]) * 4
    let hi = sampleFrame(clock.times[first + count]) * 4
    guard hi > lo, hi + 44 <= data.count else { throw Failure.invalid }
    var file = Data(data.prefix(44))
    for (offset, length) in [(4, hi - lo + 36), (40, hi - lo)] {
      var size = UInt32(length).littleEndian
      withUnsafeBytes(of: &size) { file.replaceSubrange(offset..<(offset + 4), with: $0) }
    }
    file.append(data[(44 + lo)..<(44 + hi)])
    return file
  }
}

private final class Playback3: @unchecked Sendable {
  let queue = DispatchQueue(label: "studio.bandroom.player", qos: .userInitiated)
  var player: AVAudioPlayer?
  func stop() {
    queue.async {
      self.player?.stop()
      self.player = nil
    }
  }
  func play(
    _ data: Data, from start: Double, clock: BeatClock3, device: String, loop: BarLoop3?,
    callback: @escaping (Double?, String?) -> Void
  ) {
    queue.async {
      do {
        #if os(iOS)
          let a = AVAudioSession.sharedInstance()
          try a.setCategory(.playback, mode: .default)
          try a.setActive(true)
        #endif
        let audio = try loop?.slice(data, clock: clock) ?? data
        let p = try AVAudioPlayer(data: audio)
        #if os(macOS)
          if !device.isEmpty {
            _ = try AudioPort3.resolve(device, outputs: true)
            p.currentDevice = device
            guard p.currentDevice == device else { throw OpusError("所选设备不可用，请在母带面板重新选择") }
          }
        #endif
        let origin = loop.map { clock.times[$0.first] } ?? 0
        if loop != nil { p.numberOfLoops = -1 }
        else { p.currentTime = clock.seconds(start) }
        self.player = p
        guard p.play() else { throw OpusError("系统音频输出不可用，可导出 WAV 试听") }
        self.check(p, clock, origin, callback)
      } catch { DispatchQueue.main.async { callback(nil, error.localizedDescription) } }
    }
  }
  func check(
    _ p: AVAudioPlayer, _ clock: BeatClock3, _ origin: Double, _ callback: @escaping (Double?, String?) -> Void
  ) {
    queue.asyncAfter(deadline: .now() + 0.075) {
      guard self.player === p else { return }
      if p.isPlaying {
        let q = clock.beat(origin + p.currentTime)
        DispatchQueue.main.async { callback(q, nil) }
        self.check(p, clock, origin, callback)
      } else {
        self.player = nil
        DispatchQueue.main.async { callback(nil, nil) }
      }
    }
  }
}

enum Sheet3: String, Identifiable {
  case capture, take, insert, rig, script, versions, assistant, loop
  var id: String { rawValue }
}
final class Desk3: ObservableObject {
  @Published private(set) var score: Opus
  @Published var focus: UUID
  @Published var at: Double = 0
  @Published var tab = 2
  @Published var sheet: Sheet3?
  @Published var hint = "选择音轨与位置，双击轨名可重命名"
  @Published var error = ""
  @Published var progress: Double?
  @Published var playing = false
  @Published var output = Document(Data())
  @Published var saving = false
  @Published var importing = false
  @Published var rate = 48000
  @Published var bits = 24
  @Published var wavTail = 0
  @Published var meters = "尚未测量"
  @Published var assetRoot = 60
  @Published var assetVelocity = 127
  @Published var versions = [URL]()
  @Published var storage = [String: Int64]()
  @Published var loop: BarLoop3?
  @Published var invitation: Selection3?
  @Published var incomingIdea: Candidate3?
  var inviteDeadline = Date.distantPast
  var kind = "project", filename = "", type: UTType = .data
  private(set) var revision = UUID()
  private(set) var undo = [Opus](), redo = [Opus]()
  private var pending: DispatchWorkItem?
  private var vault: Vault3?
  private var edited = false
  private var render: Task<Void, Never>?
  private var generation = UUID()
  private var cache: Data?
  private var player = Playback3()
  @Published var device = ""
  var part: Part3 { score.parts[index] }
  var index: Int { score.parts.firstIndex { $0.id == focus } ?? 0 }
  var bar: Int { score.clock.bar(at) }
  var modal: Bool { sheet != nil || importing || saving }
  init(
    vault: Vault3? = Vault3(URL.applicationSupportDirectory.appending(path: "Bandroom-Studio-3"))
  ) {
    self.vault = vault
    let restored = vault?.load()
    let first = restored?.0 ?? (try? Opus.demo()) ?? Opus()
    score = first
    focus = first.parts[0].id
    if let restored {
      hint = restored.1
    } else if let vault, FileManager.default.fileExists(atPath: vault.current.path) {
      error = "会话与备份均无法读取，请从版本库恢复"
    }
    versions = vault?.versions() ?? []
  }
  func attempt(_ block: () throws -> Void) {
    do { try block() } catch { self.error = error.localizedDescription }
  }
  func updateStorage() {
    guard let vault else { return }
    vault.io.async { [weak self] in
      let values = vault.sizes()
      DispatchQueue.main.async { [weak self] in self?.storage = values }
    }
  }
  func closeInvitation() {
    invitation = nil
    incomingIdea = nil
    inviteDeadline = .distantPast
  }
  func adopt(_ candidate: Candidate3, auditioned: String) throws {
    guard revision.uuidString == candidate.selection.base, auditioned == candidate.id else {
      throw OpusError(tr("请基于当前工程重新试听。", "Audition this candidate against the current project."))
    }
    install(candidate.score)
  }
  func install(_ s: Opus, restoring: Bool = false) {
    attempt {
      _ = try s.checked()
      guard s != score else { return }
      stop()
      if !restoring {
        undo.append(score)
        if undo.count > 40 { undo.removeFirst() }
        redo = []
      }
      if s.id != score.id { at = 0 }
      if !s.parts.contains(where: { $0.id == focus }) { focus = s.parts[0].id }
      cache = nil
      loop = nil
      closeInvitation()
      meters = "尚未测量"
      revision = UUID()
      at = min(at, max(0, s.length - 1.0 / 3840))
      score = s
      edited = true
      save()
    }
  }
  func apply(_ part: Part3) {
    guard let i = score.parts.firstIndex(where: { $0.id == part.id }) else { return }
    var s = score
    s.parts[i] = part
    install(s)
  }
  func update(_ f: (inout Opus) -> Void) {
    var s = score
    f(&s)
    install(s)
  }
  func change(_ f: (inout Part3) -> Void) {
    var p = part
    f(&p)
    apply(p)
  }
  func add(_ t: Int) {
    var p = Part3(name: t == 4 ? "音频" : cn[t], instrument: t)
    p.zones = Library3.zones(t)
    append(p)
  }
  func append(_ p: Part3) {
    update { $0.parts.insert(p, at: index + 1) }
    if score.parts.contains(where: { $0.id == p.id }) { focus = p.id }
  }
  func drop() {
    guard score.parts.count > 1 else { return }
    update { s in
      s.parts.remove(at: index)
      for j in s.parts.indices where s.parts[j].sidechain == focus { s.parts[j].sidechain = nil }
    }
  }
  func history(_ forward: Bool) {
    if forward, let next = redo.popLast() {
      undo.append(score)
      install(next, restoring: true)
    }
    if !forward, let prev = undo.popLast() {
      redo.append(score)
      install(prev, restoring: true)
    }
  }
  func save(version: Bool = false, now: Bool = false, leavingDesk: Bool = false) {
    guard let vault, version || edited else { return }
    if !version { pending?.cancel() }
    let snapshot = score
    let stamp = revision
    let item = DispatchWorkItem { [weak self] in
      do {
        try vault.store(snapshot, version: version)
        let files = vault.versions()
        let sizes = vault.sizes()
        DispatchQueue.main.async {
          guard let self else { return }
          self.versions = files
          self.storage = sizes
          if version {
            self.hint = "版本已存入工程库"
          } else if self.revision == stamp {
            self.edited = false
          }
        }
      } catch { DispatchQueue.main.async { self?.error = "保存失败 · " + error.localizedDescription } }
    }
    if version {
      vault.io.async(execute: item)
    } else if now {
      vault.io.sync(execute: item)
    } else {
      pending = item
      if leavingDesk {
        vault.io.async(execute: item)
      } else {
        vault.io.asyncAfter(deadline: .now() + 0.55, execute: item)
      }
    }
  }
  func seek(_ beat: Double) {
    stop()
    at = clip(beat, 0, max(0, score.length - 1.0 / 3840))
  }
  func stop() {
    generation = UUID()
    render?.cancel()
    render = nil
    player.stop()
    playing = false
    progress = nil
  }
  func play(_ data: Data) {
    let token = generation
    let position = at
    playing = true
    hint = "正在连接音频输出"
    player.play(data, from: position, clock: score.clock, device: device, loop: loop) { [weak self] q, e in
      guard let self, token == self.generation else { return }
      if let q {
        self.at = q
        self.hint = "播放中"
      } else {
        self.playing = false
        self.hint = e ?? "播放结束"
        if e == nil { self.at = 0 }
      }
    }
    DispatchQueue.main.asyncAfter(deadline: .now() + 3) { [weak self] in
      guard let self, self.generation == token, self.playing, self.at == position else { return }
      self.stop()
      self.player = Playback3()
      self.hint = "音频未响应，请检查输出或导出 WAV"
    }
  }
  func bounce(_ format: String) {
    stop()
    if format == "play", let cache {
      play(cache)
      return
    }
    let token = generation
    let snapshot = score
    let id = focus
    // Track selection can change independently of the score while rendering.
    let exportName = format == "stem" ? part.name : format
    let rate = rate
    let bits = bits
    // Playback caches use the score clock. The tail applies to WAVs and their measurements.
    let tail = format == "play" ? 0 : Double(wavTail)
    progress = 0
    hint = "正在离线处理"
    render = Task.detached(priority: .userInitiated) { [weak self] in
      do {
        let data: Data
        var metrics: String?
        if ["wav", "stem", "play", "meter"].contains(format) {
          let b = try Render3.render(snapshot, solo: format == "stem" ? id : nil, tail: tail) { ratio in
            DispatchQueue.main.async { [weak self] in
              if self?.generation == token { self?.progress = ratio }
            }
          }
          metrics = String(format: "%.1f LUFS   ·   %.2f dBTP", b.lufs, b.peakDB)
          data =
            format == "meter"
            ? Data()
            : try b.wav(rate: format == "play" ? 44100 : rate, bits: format == "play" ? 16 : bits)
        } else {
          data = try Files3.deliver(snapshot, format)
        }
        let report = metrics
        DispatchQueue.main.async { [weak self] in
          guard let self, self.generation == token else { return }
          self.progress = nil
          self.hint = "处理完成"
          if let report { self.meters = (format == "stem" ? "分轨 · " : "") + report }
          if format == "play" {
            self.cache = data
            self.play(data)
          } else if format != "meter" {
            self.export(data, format, title: snapshot.title, suffix: exportName)
          }
        }
      } catch {
        DispatchQueue.main.async { [weak self] in
          if self?.generation == token {
            self?.progress = nil
            self?.error = error.localizedDescription
          }
        }
      }
    }
  }
  func export(_ data: Data, _ format: String, title: String, suffix: String) {
    let ext =
      ["staff", "number", "tab"].contains(format) ? "html" : format == "stem" ? "wav" : format
    type = UTType(filenameExtension: ext) ?? .data
    filename =
      (String(title.prefix(max(1, 63 - suffix.count))) + "-" + String(suffix.prefix(62)))
      .replacingOccurrences(of: "/", with: "-") + "." + ext
    output = Document(data)
    saving = true
  }
  func request(_ type: String) {
    kind = type
    importing = true
  }
  func load(_ file: URL) {
    let access = file.startAccessingSecurityScopedResource()
    defer { if access { file.stopAccessingSecurityScopedResource() } }
    attempt {
      let data = try Files3.read(file)
      if kind == "project" {
        let incoming = try Opus.open(data, ext: file.pathExtension)
        save(version: true)
        install(incoming)
      } else {
        var s = score
        try s.loadAudio(
          data, file.lastPathComponent, kind: kind, index: index, at: at, root: assetRoot,
          velocity: assetVelocity)
        install(s)
      }
    }
  }
}
