import SwiftUI
import UniformTypeIdentifiers

/// A compiled take is valid for one revision and one editor configuration.
struct StrudelTake3 {
  enum Mode { case original, newTracks, mix }

  struct Comparison {
    let original, mix: Audition3.Clip
    func clip(_ mode: Mode) -> Audition3.Clip? {
      switch mode {
      case .original: return original
      case .newTracks: return nil
      case .mix: return mix
      }
    }
  }

  let original: Opus
  let project: Opus
  let revision: UUID
  let bar, cycles: Int
  var firstPart: Int { original.parts.count }
  let start: Double
  let audio: Data
  let duration: Double

  func matches(_ text: String, revision: UUID, bar: Int, cycles: Int) -> Bool {
    self.revision == revision && self.bar == bar && self.cycles == cycles &&
      project.strudelOriginal?.elementsEqual(text.utf8) == true
  }

  // Compare the exact scores, including upstream audio, sends and master processing.
  // The isolated new tracks WAV remains independent of the project and its plug-ins.
  func compare() throws -> Comparison {
    let clock = original.clock
    let clips = try Audition3.compare([original, project], from: clock.seconds(start),
      to: clock.seconds(start + 4 * Double(cycles)))
    return Comparison(original: clips[0], mix: clips[1])
  }

  @MainActor func install(on desk: Desk3, text: String, bar: Int, cycles: Int) throws {
    guard matches(text, revision: desk.revision, bar: bar, cycles: cycles) else {
      throw OpusError(tr("工程或草稿已变化，请重新预览。", "Project or draft changed. Preview again."))
    }
    desk.install(project)
    guard desk.score == project else { throw OpusError(desk.error) }
    desk.focus = project.parts[firstPart].id
    desk.seek(start)
  }

  static func build(_ text: String, in original: Opus, revision: UUID, bar: Int, cycles: Int) throws
    -> Self
  {
    let project = try Strudel3.read(Data(text.utf8), cycles: cycles, into: original, bar: bar)
    let offset = original.clock.start(of: bar)
    let finish = offset + 4 * Double(cycles)
    let seconds = original.clock.seconds(finish) - original.clock.seconds(offset)
    guard seconds <= 90 else { throw OpusError("Preview limit 90 s · 请减少周期数") }
    // Solo the new parts in a clean temporary mix. No existing AU or media is loaded.
    var solo = Opus()
    solo.parts = Array(project.parts.dropFirst(original.parts.count))
    for i in solo.parts.indices {
      for j in solo.parts[i].notes.indices { solo.parts[i].notes[j].start -= offset }
    }
    solo.bars = Array(original.bars[bar...])
    let clock = solo.clock
    let end = (0..<solo.bars.count).first { clock.start(of: $0 + 1) >= finish - offset }
    if let end { solo.bars = Array(solo.bars.prefix(end + 1)) }
    let audio = try Render3.render(solo.checked())
    let count = min(audio.left.count, Int((seconds * 44100).rounded()))
    let clip = Bounce3(
      left: Array(audio.left.prefix(count)), right: Array(audio.right.prefix(count)),
      lufs: audio.lufs, peakDB: audio.peakDB)
    return try Self(
      original: original, project: project, revision: revision, bar: bar, cycles: cycles,
      start: offset, audio: clip.wav(rate: 44100, bits: 24), duration: seconds)
  }
}

struct StrudelPanel3: View {
  @ObservedObject var d: Desk3
  @Environment(\.dismiss) private var dismiss
  @Binding var code: String
  @State private var bar = 0
  @State private var cycles = 1
  @State private var take: StrudelTake3?
  @State private var mode = StrudelTake3.Mode.newTracks
  @State private var comparison: StrudelTake3.Comparison?
  @State private var status = ""
  @State private var busy = false
  @State private var importing = false
  @State private var confirm = false
  @State private var output = Document(Data())
  @State private var saving = false
  @State private var filename = ""
  @State private var player: Preview3?
  @State private var token = UUID()
  @State private var render: Task<Void, Never>?

  private var current: StrudelTake3? {
    guard let take, take.matches(code, revision: d.revision, bar: bar, cycles: cycles) else { return nil }
    return take
  }
  private var selection: Binding<StrudelTake3.Mode> {
    Binding(get: { mode }, set: { next in
      guard next != mode, !busy else { return }
      stop()
      mode = next
      status = ""
    })
  }

  static func cycleLabel(_ value: Int) -> String {
    tr("\(value) 周期", value == 1 ? "1 cycle" : "\(value) cycles")
  }

  // The native editor stays in the same slot so rotating a device does not
  // replace its text view, undo manager or marked input.
  static func sidebar(_ size: CGSize) -> CGFloat? {
    let short = size.height < 375 && size.width >= 548
    let wide = size.width >= 1010 && size.width >= 1.95 * size.height
    guard short || wide else { return nil }
    return min(384, max(266, size.width * 0.37))
  }

  private var settings: some View {
    VStack(alignment: .leading, spacing: 7) {
      HStack {
        Button(tr("打开文件", "Open file"), systemImage: "folder") {
          if !code.isEmpty && code != Strudel3.example { confirm = true } else { importing = true }
        }
        Spacer()
        Menu(tr("导出", "Export")) {
          Button(tr("当前草稿", "Editor draft")) { save(Data(code.utf8), "draft.strudel") }
          Button(tr("上次导入原文", "Last imported source")) {
            if let data = d.score.strudelOriginal { save(data, "original.strudel") }
          }.disabled(d.score.strudelOriginal == nil)
          Button(tr("当前工程音符（不含混音）", "Project notes only")) {
            do { save(try Strudel3.export(d.score, original: false), "notes.strudel") } catch {
              status = error.localizedDescription
            }
          }
          Button(tr("新增轨试听 WAV", "New tracks WAV")) {
            if let current { save(current.audio, "pattern.wav") }
          }.disabled(current == nil)
        }
      }
      ViewThatFits(in: .horizontal) {
        HStack {
          Stepper(
            tr("起始 \(bar + 1)", "Bar \(bar + 1)"), value: $bar,
            in: 0...max(0, d.score.bars.count - 1))
          Spacer(minLength: 10)
          Stepper(Self.cycleLabel(cycles), value: $cycles, in: 1...64)
        }.fixedSize(horizontal: true, vertical: false)
        VStack(alignment: .leading, spacing: 4) {
          Stepper(
            tr("起始 \(bar + 1)", "Bar \(bar + 1)"), value: $bar,
            in: 0...max(0, d.score.bars.count - 1))
          Stepper(Self.cycleLabel(cycles), value: $cycles, in: 1...64)
        }
      }.font(.callout)
      Text(tr("兼容子集 · 每周期 4 个四分拍，跟随工程速度。", "Subset · 4 quarter notes per cycle at project tempo."))
        .font(.caption).fixedSize(horizontal: false, vertical: true)
    }
  }

  private var message: String {
    if !status.isEmpty { return status }
    guard let take else {
      return tr("先预览新轨，再选原稿或合奏试听。写入后可一次撤销。",
        "Preview new tracks first, then compare the original and mix. Undo the import in one step.")
    }
    if mode == .newTracks {
      return take.original.parts.contains(where: \.solo)
        ? tr("工程有独奏轨，合奏中可能听不到新轨。", "Solo is active. New tracks may be inaudible in the mix.")
        : tr("仅试听新轨。写入后可一次撤销。", "New tracks only. One undo removes the import.")
    }
    if let clip = comparison?.clip(mode) {
      return clip.blocked ?? tr("原稿与合奏按相同区间匹配响度。", "Original and mix use the same range and matched levels.")
    }
    return tr("点试听渲染原稿与合奏，按工程混音比较。", "Listen renders the original and mix with project routing.")
  }

  private var feedback: some View {
    VStack(alignment: .leading, spacing: 3) {
      Text(message)
      if let take {
        let parts = take.project.parts.dropFirst(take.firstPart)
        let notes = parts.reduce(0) { $0 + $1.notes.count }
        let counts = tr(
          "新增 \(parts.count) 轨 · \(notes) 音符",
          "Tracks added \(parts.count) · Notes \(notes)")
        Text(counts + String(format: " · %.2f s", take.duration)).bold()
        Text(parts.map { $0.name }.joined(separator: " / "))
      }
    }.frame(maxWidth: .infinity, alignment: .leading).textSelection(.enabled)
      .font(.caption)
  }

  private var actions: some View {
    HStack {
      Button(busy ? tr("取消", "Cancel") : tr("预览", "Preview")) {
        if busy { cancelRender() } else { preview() }
      }
      Button(player == nil ? tr("试听", "Listen") : tr("停止", "Stop")) { listen() }
        .disabled(busy || current == nil || comparison?.clip(mode)?.blocked != nil)
        .accessibilityIdentifier("strudel.listen")
      Spacer()
      Button(tr("写入新轨", "Add tracks")) {
        guard let take else { return }
        stop()
        do {
          try take.install(on: d, text: code, bar: bar, cycles: cycles)
          dismiss()
        } catch { status = error.localizedDescription }
      }.buttonStyle(.borderedProminent).disabled(busy || current == nil)
    }
  }

  var body: some View {
    GeometryReader { proxy in
      let side = Self.sidebar(proxy.size)
      let layout =
        side == nil
        ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
        : AnyLayout(HStackLayout(alignment: .top, spacing: 12))
      VStack(alignment: .leading, spacing: 8) {
        if side == nil && proxy.size.height >= 326 { settings }
        layout {
          StrudelEditor3(text: $code).frame(maxWidth: .infinity, maxHeight: .infinity)
          VStack(alignment: .leading, spacing: 6) {
            ScrollView {
              VStack(alignment: .leading, spacing: 10) {
                if side != nil || proxy.size.height < 326 {
                  settings
                  Divider()
                }
                feedback
              }.frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(height: side == nil ? (proxy.size.height < 326 ? 76 : 65) : nil)
            if take != nil {
              Picker(tr("试听内容", "Listen to"), selection: selection) {
                Text(tr("原稿", "Original")).tag(StrudelTake3.Mode.original)
                Text(tr("新轨", "New tracks")).tag(StrudelTake3.Mode.newTracks)
                Text(tr("合奏", "Mix")).tag(StrudelTake3.Mode.mix)
              }.pickerStyle(.segmented).labelsHidden().disabled(busy)
                .accessibilityIdentifier("strudel.mode")
            }
            actions
          }
          .frame(width: side)
        }
      }
    }
    .onChange(of: code) { _, _ in invalidate() }
    .onChange(of: cycles) { _, _ in invalidate() }
    .onChange(of: bar) { _, _ in invalidate() }
    .onChange(of: d.revision) { _, _ in invalidate() }
    .onDisappear { invalidate() }
    .confirmationDialog(tr("替换编辑器中的草稿？", "Replace the editor draft?"), isPresented: $confirm) {
      Button(tr("打开文件", "Open file")) { importing = true }
    }
    .fileImporter(isPresented: $importing, allowedContentTypes: [.data]) { result in
      do {
        let url = try result.get()
        let access = url.startAccessingSecurityScopedResource()
        defer { if access { url.stopAccessingSecurityScopedResource() } }
        guard let text = String(data: try Strudel3.bytes(url), encoding: .utf8)
        else { throw OpusError("UTF-8 required") }
        invalidate()
        code = text
        if let marker = text.split(separator: "\n").first, marker.hasPrefix("// Bandroom cycles "),
          let n = Int(marker.dropFirst("// Bandroom cycles ".count)), (1...64).contains(n)
        {
          cycles = n
        }
      } catch { status = error.localizedDescription }
    }
    .fileExporter(
      isPresented: $saving, document: output,
      contentType: filename.hasSuffix(".wav") ? .wav : .data, defaultFilename: filename
    ) { result in
      if case .failure(let error) = result { status = error.localizedDescription }
    }
  }

  private func save(_ data: Data, _ name: String) {
    filename = name
    output = Document(data)
    saving = true
  }

  private func stop() {
    player?.stop()
    player = nil
  }

  private func cancelRender() {
    render?.cancel()
    render = nil
    token = UUID()
    status = ""
    busy = false
  }

  private func invalidate() {
    cancelRender()
    stop()
    comparison = nil
    mode = .newTracks
    take = nil
  }

  private func prepare<Value: Sendable>(
    _ label: String, work: @escaping @Sendable () throws -> Value,
    ready: @escaping @MainActor (Value) -> Void
  ) {
    cancelRender()
    let id = token
    let rev = d.revision
    busy = true
    status = label
    render = Task {
      let worker = Task.detached(priority: .userInitiated, operation: work)
      let result = await withTaskCancellationHandler {
        await worker.result
      } onCancel: {
        worker.cancel()
      }
      guard !Task.isCancelled, id == token, d.revision == rev else { return }
      render = nil
      busy = false
      status = ""
      switch result {
      case .failure(let error): status = tr(error.localizedDescription)
      case .success(let result): ready(result)
      }
    }
  }

  private func preview() {
    invalidate()
    let source = code, score = d.score, rev = d.revision, first = bar, n = cycles
    prepare(tr("正在检查并渲染新轨…", "Checking and rendering new tracks…")) {
      try StrudelTake3.build(source, in: score, revision: rev, bar: first, cycles: n)
    } ready: { result in
      guard result.matches(code, revision: d.revision, bar: bar, cycles: cycles) else { return }
      take = result
    }
  }

  private func listen() {
    if player != nil { stop(); return }
    guard let take = current, !busy else { return }
    status = ""
    if mode == .newTracks {
      play(take.audio, seconds: take.duration, level: 0.7)
    } else if let comparison {
      playComparison(comparison)
    } else {
      prepare(tr("正在渲染原稿与合奏…", "Rendering original and mix…")) {
        try take.compare()
      } ready: { result in
        guard current != nil else { return }
        comparison = result
        playComparison(result)
      }
    }
  }

  private func playComparison(_ pair: StrudelTake3.Comparison) {
    guard let clip = pair.clip(mode), clip.blocked == nil else { return }
    play(clip.wav, seconds: clip.seconds, level: clip.gain)
  }

  private func play(_ wav: Data, seconds: Double, level: Float) {
    let voice = Preview3()
    player = voice
    voice.run(
      wav, length: seconds, level: level, device: d.device,
      finished: { [weak voice] _ in
        if let voice, player === voice { player = nil }
      }
    ) { [weak voice] problem in
      if let voice, player === voice, let problem {
        player = nil
        status = tr(problem)
      }
    }
    DispatchQueue.main.asyncAfter(deadline: .now() + seconds + 5) { [weak voice] in
      guard let voice, player === voice else { return }
      stop()
      status = tr("输出超时，请检查输出设备。", "Audio timed out. Check your output device.")
    }
  }
}
