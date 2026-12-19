import Combine
import SwiftUI
import UniformTypeIdentifiers

enum Sheet3: String, Identifiable {
  case capture, take, insert, rig, script, versions, assistant, loop, learn, rigCompare, tools, preferences, strudel
  var id: String { rawValue }
}
final class Desk3: ObservableObject {
  @Published private(set) var score: Opus
  @Published var focus: UUID
  @Published var at: Double = 0
  @Published var tab = 0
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
  /// A lesson gets an in-memory score with no access to a project vault.
  init(exercise: Opus) {
    score = exercise
    focus = exercise.parts[0].id
  }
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
  let stopAudition = PassthroughSubject<Void, Never>()
  func stop() {
    stopAudition.send()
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
