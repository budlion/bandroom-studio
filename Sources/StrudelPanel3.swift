import SwiftUI
import UniformTypeIdentifiers

/// A compiled take is valid for one revision and one editor configuration.
struct StrudelTake3 {
  let project: Opus
  let revision: UUID
  let firstPart: Int
  let start: Double
  let audio: Data
  let duration: Double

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
      project: project, revision: revision, firstPart: original.parts.count,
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
            if let take { save(take.audio, "pattern.wav") }
          }.disabled(take == nil)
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

  private var feedback: some View {
    VStack(alignment: .leading, spacing: 3) {
      if let take {
        let parts = take.project.parts.dropFirst(take.firstPart)
        let notes = parts.reduce(0) { $0 + $1.notes.count }
        let counts = tr(
          "新增 \(parts.count) 轨 · \(notes) 音符",
          "Tracks added \(parts.count) · Notes \(notes)")
        Text(counts + String(format: " · %.2f s", take.duration)).bold()
        Text(parts.map { $0.name }.joined(separator: " / "))
      }
      Text(
        status.isEmpty
          ? tr("仅试听新增轨。写入后可一次撤销。", "Preview new tracks only. One undo removes the import.") : status
      )
    }.frame(maxWidth: .infinity, alignment: .leading).textSelection(.enabled)
      .font(.caption)
  }

  private var actions: some View {
    HStack {
      Button(busy ? tr("取消", "Cancel") : tr("预览", "Preview")) {
        if busy { invalidate() } else { preview() }
      }
      Button(player == nil ? tr("试听", "Listen") : tr("停止", "Stop")) { listen() }.disabled(
        take == nil)
      Spacer()
      Button(tr("写入新轨", "Add tracks")) {
        guard let take, take.revision == d.revision else {
          invalidate()
          return
        }
        player?.stop()
        d.install(take.project)
        guard d.score == take.project else {
          status = d.error
          return
        }
        d.focus = take.project.parts[take.firstPart].id
        d.seek(take.start)
        dismiss()
      }.buttonStyle(.borderedProminent).disabled(take == nil || take?.revision != d.revision)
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

  private func invalidate() {
    render?.cancel()
    render = nil
    token = UUID()
    player?.stop()
    player = nil
    take = nil
    status = ""
    busy = false
  }

  private func preview() {
    invalidate()
    let id = token
    let source = code
    let score = d.score
    let rev = d.revision
    let first = bar
    let n = cycles
    busy = true
    status = tr("正在检查并渲染新轨…", "Checking and rendering new tracks…")
    render = Task {
      let worker = Task.detached(priority: .userInitiated) {
        try StrudelTake3.build(source, in: score, revision: rev, bar: first, cycles: n)
      }
      let result = await withTaskCancellationHandler {
        await worker.result
      } onCancel: {
        worker.cancel()
      }
      guard !Task.isCancelled, id == token, d.revision == rev else { return }
      busy = false
      switch result {
      case .failure(let error): status = error.localizedDescription
      case .success(let ready):
        take = ready
        status =
          score.parts.contains(where: { $0.solo })
          ? tr(
            "工程有独奏轨，新增轨写入后可能听不到。", "Project solo is active. New tracks may be inaudible in the mix."
          )
          : tr("仅试听新轨，原轨保持不变。", "New tracks only. Existing parts are unchanged.")
      }
    }
  }

  private func listen() {
    if let player {
      player.stop()
      self.player = nil
      return
    }
    guard let take, take.revision == d.revision else {
      invalidate()
      return
    }
    let voice = Preview3()
    player = voice
    voice.run(
      take.audio, length: take.duration, device: d.device,
      finished: { [weak voice] _ in
        if player === voice { player = nil }
      }
    ) { [weak voice] problem in
      if player === voice, let problem {
        player = nil
        status = problem
      }
    }
    DispatchQueue.main.asyncAfter(deadline: .now() + take.duration + 5) {
      guard player === voice else { return }
      voice.stop()
      player = nil
      status = tr("输出超时，可导出 WAV。", "Output timed out. You can export the WAV.")
    }
  }
}
