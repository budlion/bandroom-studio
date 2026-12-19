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
  var isUpdate: Bool { original.parts.count == project.parts.count }
  var affected: [Part3] {
    if let ids = project.strudelBinding?.partIDs {
      return ids.compactMap { id in project.parts.first { $0.id == id } }
    }
    return Array(project.parts.dropFirst(original.parts.count))
  }
  var firstPart: Int {
    let first = project.strudelBinding?.partIDs.first
    return project.parts.firstIndex { $0.id == first } ?? min(original.parts.count, project.parts.count - 1)
  }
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
    desk.install(project, action: .strudel)
    guard desk.score == project else { throw OpusError(desk.error) }
    desk.focus = project.parts[firstPart].id
    desk.seek(start)
  }

  static func build(_ text: String, in original: Opus, revision: UUID, bar: Int, cycles: Int, replacing: Bool = false) throws
    -> Self
  {
    // An update must also work in a project with all 96 track slots occupied.
    let bytes = Data(text.utf8)
    let project: Opus
    if replacing {
      project = try Strudel3.replacing(bytes, cycles: cycles, in: original, bar: bar)
    } else {
      project = try Strudel3.read(bytes, cycles: cycles, into: original, bar: bar)
    }
    let offset = original.clock.start(of: bar)
    let finish = offset + 4 * Double(cycles)
    let seconds = original.clock.seconds(finish) - original.clock.seconds(offset)
    guard seconds <= 90 else { throw OpusError("Preview limit 90 s · 请减少周期数") }
    // Solo the new parts in a clean temporary mix. No existing AU or media is loaded.
    var solo = Opus()
    if replacing {
      var blank = Opus()
      blank.parts = []
      blank.bars = original.bars
      solo.parts = try Strudel3.read(bytes, cycles: cycles, into: blank, bar: bar).parts
    } else {
      solo.parts = Array(project.parts.dropFirst(original.parts.count))
    }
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
  @Environment(\.studioSkin) private var skin
  @Environment(\.scenePhase) private var phase
  @ObservedObject var drafts: StrudelDrafts3
  private let leave: (() -> Void)?
  private var ide: Bool { leave != nil }
  @State private var update = false
  @State private var inspector = false
  @State private var browser = false
  @AppStorage("studio.showTips") private var tips = true
  @State private var unsaved = false
  @State private var rename = false
  @State private var deleting = false
  @State private var name = ""
  @State private var collapseLeft = false
  @State private var collapseRight = false
  @State private var showOutput = true
  private var bar: Int { drafts.bar }
  private var cycles: Int {
    get { drafts.cycles }
    nonmutating set { drafts.cycles = newValue }
  }
  init(d: Desk3, code: Binding<String>, workspace: StrudelDrafts3? = nil,
    leave: (() -> Void)? = nil) {
    self.d = d
    self._code = code
    self.leave = leave
    self.drafts = workspace ?? StrudelDrafts3()
  }
  @State private var take: StrudelTake3?
  @State private var mode = StrudelTake3.Mode.newTracks
  @State private var comparison: StrudelTake3.Comparison?
  @State private var status = ""
  @State private var busy = false
  @State private var importing = false
  @State private var confirm = false
  @State private var output = ExportFile3()
  @State private var saving = false
  @State private var filename = ""
  @State private var player: Preview3?
  @State private var token = UUID()
  @State private var render: Task<Void, Never>?

  private var current: StrudelTake3? {
    guard let take, take.isUpdate == update, take.matches(code, revision: d.revision, bar: bar, cycles: cycles) else { return nil }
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
          if !ide && !code.isEmpty && code != Strudel3.example { confirm = true } else { importing = true }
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
          Button(tr("片段试听 WAV", "Pattern WAV")) {
            if let current { save(current.audio, "pattern.wav") }
          }.disabled(current == nil)
        }
      }
      ViewThatFits(in: .horizontal) {
        HStack {
          Stepper(
            tr("起始 \(bar + 1)", "Bar \(bar + 1)"), value: $drafts.bar,
            in: 0...max(0, d.score.bars.count - 1))
          Spacer(minLength: 10)
          Stepper(Self.cycleLabel(cycles), value: $drafts.cycles, in: 1...64)
        }.fixedSize(horizontal: true, vertical: false)
        VStack(alignment: .leading, spacing: 4) {
          Stepper(
            tr("起始 \(bar + 1)", "Bar \(bar + 1)"), value: $drafts.bar,
            in: 0...max(0, d.score.bars.count - 1))
          Stepper(Self.cycleLabel(cycles), value: $drafts.cycles, in: 1...64)
        }
      }.font(.callout)
      Text(tr("兼容子集 · 每周期 4 个四分拍，跟随工程速度。", "Subset · 4 quarter notes per cycle at project tempo."))
        .font(.caption).fixedSize(horizontal: false, vertical: true)
    }
  }

  private var message: String {
    if !status.isEmpty { return status }
    guard let take else {
      if update { return tr("预览关联区间，确认后再更新。", "Preview the linked region before updating it.") }
      return tr("先预览新轨，再选原稿或合奏试听。写入后可一次撤销。",
        "Preview new tracks first, then compare the original and mix. Undo the import in one step.")
    }
    if mode == .newTracks {
      if take.isUpdate { return tr("只更新关联区间，一次撤销即可复原。", "Only linked notes in this region will change. Undo once to restore them.") }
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
        let parts = take.affected
        let notes = parts.reduce(0) { $0 + $1.notes.count }
        let counts = take.isUpdate ? tr("更新 \(parts.count) 轨", "Updated tracks \(parts.count)") : tr(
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
      Button(update ? tr("更新关联轨", "Update tracks") : tr("写入新轨", "Add tracks")) {
        guard let take else { return }
        stop()
        do {
          try take.install(on: d, text: code, bar: bar, cycles: cycles)
          if let leave { leave() } else { dismiss() }
        } catch { status = error.localizedDescription }
      }.buttonStyle(.borderedProminent).disabled(busy || current == nil || current?.project == d.score)
        .accessibilityIdentifier("strudel.apply")
    }
  }

  private var exercise: some View {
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
  }

  var body: some View {
    Group {
      if ide { workbench } else { exercise }
    }
    .onChange(of: code) { _, _ in invalidate() }
    .onChange(of: update) { _, _ in invalidate() }
    .onChange(of: drafts.selected, initial: true) { _, _ in
      guard ide else { return }
      invalidate()
      update = drafts.prefersUpdate(in: d.score)
    }
    .onChange(of: cycles) { _, _ in invalidate() }
    .onChange(of: bar) { _, _ in invalidate() }
    .onChange(of: d.revision) { _, _ in
      invalidate()
      if ide { update = drafts.prefersUpdate(in: d.score) }
    }
    .onReceive(d.stopAudition) { _ in stop(); cancelRender() }
    .onChange(of: phase) { _, state in
      if state != .active {
        stop()
        if ide { drafts.flush() }
      }
    }
    .onDisappear { invalidate(); if ide { drafts.flush() } }
    .confirmationDialog(tr("替换编辑器中的草稿？", "Replace the editor draft?"), isPresented: $confirm) {
      Button(tr("打开文件", "Open file")) { importing = true }
    }
    .fileImporter(isPresented: $importing, allowedContentTypes: [.data]) { result in
      do {
        let url = try result.get()
        if ide { drafts.open(url); return }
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
    .exportFile3(
      isPresented: $saving, item: output, defaultFilename: filename
    ) { result in
      if case .failure(let error) = result { status = error.localizedDescription }
    }
  }

  private func save(_ data: Data, _ name: String) {
    filename = name
    output = ExportFile3(data, format: name.hasSuffix(".wav") ? .previewWAV : .data)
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
    let replace = update
    showOutput = true
    prepare(tr("正在检查并渲染…", "Checking and rendering…")) {
      try StrudelTake3.build(source, in: score, revision: rev, bar: first, cycles: n, replacing: replace)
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

extension StrudelPanel3 {
  private var workbench: some View {
    GeometryReader { geometry in
      let layout = StrudelLayout3(size: geometry.size)
      VStack(alignment: .leading, spacing: 6) {
        commandBar(layout)
        if drafts.needsExport {
          Button(tr("本机保存已暂停 · 导出草稿", "Local save paused · Export draft")) {
            save(Data(code.utf8), "draft.strudel")
          }.font(.callout.bold())
        }
        HStack(alignment: .top, spacing: 8) {
          if layout.projectRail && !collapseLeft {
            projectBrowser.frame(width: layout.railWidth)
              .transition(.opacity.combined(with: .offset(x: -12)))
          }
          VStack(alignment: .leading, spacing: 5) {
            if !layout.short { fileTabs }
            let id = drafts.selected
            StrudelEditor3(text: Binding(get: { drafts.text }, set: { if id == drafts.selected { drafts.text = $0 } }),
              position: Binding(get: { drafts.position }, set: { if id == drafts.selected { drafts.position = $0 } }))
              .id(drafts.selected)
              .frame(maxWidth: .infinity, maxHeight: .infinity)
            if !layout.short { outputBar(layout) }
          }
          if layout.inspector && !collapseRight {
            patternInspector.frame(width: layout.inspectorWidth)
              .transition(.opacity.combined(with: .offset(x: 12)))
          }
        }.motion3(collapseLeft, .panel).motion3(collapseRight, .panel)
        if layout.short && (!status.isEmpty || busy) {
          Text(message).font(.caption).lineLimit(1).accessibilityIdentifier("strudel.status")
        }
      }
      .padding(layout.compact ? 6 : 12).frame(maxWidth: .infinity, maxHeight: .infinity)
      .foregroundStyle(skin.text).background(skin.base)
      .disabled(browser || inspector).accessibilityHidden(browser || inspector)
      .overlay {
        StudioLayers3(key: browser || inspector) {
          if browser || inspector {
            Color.black.opacity(0.45).ignoresSafeArea().onTapGesture { browser = false; inspector = false }
            Group {
              if browser {
                drawer(tr("工程与草稿", "Project and drafts"), visible: $browser) { projectBrowser }
              } else {
                drawer(tr("片段设置", "Pattern inspector"), visible: $inspector) { patternInspector }
              }
            }.frame(maxWidth: 410, maxHeight: 650).clipShape(RoundedRectangle(cornerRadius: 15))
              .padding(8).accessibilityAddTraits(.isModal)
              .transition(.opacity.combined(with: .offset(x: browser ? -12 : 12)))
          }
        }
      }
    }
    #if os(macOS)
    .background { StrudelWindow3() }
    #endif
    .focusedSceneValue(\.draftEdits3, draftCommands)
    .focusedSceneValue(\.returnToArrangement3,
      browser || inspector || importing || saving || rename || deleting || unsaved || !drafts.error.isEmpty ? nil : returnToArrangement)
    .confirmationDialog(tr("本机草稿尚未保存", "Local draft is unsaved"), isPresented: $unsaved, titleVisibility: .visible) {
      Button(tr("导出草稿", "Export draft")) { save(Data(code.utf8), "draft.strudel") }
      Button(tr("仍然离开", "Leave anyway"), role: .destructive) { leave?() }
    } message: {
      Text(tr("请先导出副本。切换工程或退出应用可能丢失更改。",
        "Export a copy first. Switching projects or quitting could lose your changes."))
    }
    .alert(tr("草稿名称", "Draft name"), isPresented: $rename) {
      TextField(tr("名称", "Name"), text: $name)
      Button(tr("取消", "Cancel"), role: .cancel) {}
      Button(tr("确定", "OK")) { drafts.rename(name) }
    }
    .confirmationDialog(tr("删除本机草稿？", "Delete this local draft?"), isPresented: $deleting) {
      Button(tr("删除草稿", "Delete draft"), role: .destructive) { drafts.remove() }
    }
    .alert(tr("本机草稿", "Local draft"), isPresented: Binding(
      get: { !drafts.error.isEmpty && !unsaved },
      set: { if !$0 { drafts.error = "" } })) {
        Button(tr("好", "OK")) { drafts.error = "" }
    } message: { Text(drafts.error) }
  }

  private func drawer<Content: View>(_ title: String, visible: Binding<Bool>,
    @ViewBuilder content: () -> Content) -> some View {
    VStack {
      HStack {
        Text(title).font(.headline)
        Spacer()
        if browser { draftMenu }
        Button(tr("完成", "Done")) { visible.wrappedValue = false }.keyboardShortcut(.cancelAction)
      }.frame(minHeight: 44)
      content()
    }.padding(12).foregroundStyle(skin.text).background(skin.base)

  }

  private func icon(_ image: String, _ name: String, _ action: @escaping () -> Void) -> some View {
    Button(action: action) {
      Image(systemName: image).frame(minWidth: 36, minHeight: 36).contentShape(Rectangle())
        #if os(iOS)
          .frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
        #endif
    }.buttonStyle(.plain).accessibilityLabel(name).help(name)
  }

  private var draftCommands: EditTarget3? {
    guard !rename, !browser, !inspector, !deleting, !importing, !saving, !unsaved, drafts.error.isEmpty else { return nil }
    return EditTarget3(undoTitle: drafts.undoLabel, redoTitle: drafts.redoLabel,
      canUndo: drafts.canUndo, canRedo: drafts.canRedo, step: { next in
        if next { drafts.redo() } else { drafts.undo() }
      })
  }
  private func returnToArrangement() {
    invalidate()
    drafts.flush()
    if drafts.needsExport { unsaved = true } else { leave?() }
  }

  private func commandBar(_ layout: StrudelLayout3) -> some View {
    let back = tr("编曲", "Arrange")
    let tiny = layout.size.width < 470
    return HStack(spacing: tiny ? 1 : 6) {
      Button(action: returnToArrangement) {
        face(tiny ? "" : back, "chevron.left", false, 34)
      }.buttonStyle(StudioPress3())
        .accessibilityIdentifier("strudel.back").accessibilityLabel(back)
        .help(back + " ⇧⌘J")
      icon("sidebar.left", tr("工程与草稿", "Project and drafts")) {
        if layout.projectRail { collapseLeft.toggle() } else { browser = true }
      }.accessibilityIdentifier("strudel.browser")
      if !layout.compact {
        Text("Strudel").font(.headline.bold()).foregroundStyle(skin.accent)
        Text(tr(d.score.title)).foregroundStyle(skin.titleInk).motion3(skin, .palette).lineLimit(1).truncationMode(.middle)
      }
      Spacer(minLength: 0)
      Button {
        if busy { cancelRender() } else { preview() }
      } label: {
        face(tiny ? "" : (busy ? tr("取消", "Cancel") : tr("预览", "Preview")),
          busy ? "xmark" : "waveform", false, 34)
      }.buttonStyle(StudioPress3()).keyboardShortcut(.return, modifiers: .command)
        .accessibilityLabel(busy ? tr("取消", "Cancel") : tr("预览", "Preview"))
        .accessibilityIdentifier("strudel.preview").help(tr("预览 ⌘↩", "Preview ⌘↩"))
      Button { listen() } label: {
        face(layout.compact ? "" : (player == nil ? tr("试听", "Listen") : tr("停止", "Stop")),
          player == nil ? "play.fill" : "stop.fill", true, 34)
      }.buttonStyle(StudioPress3()).disabled(busy || current == nil || comparison?.clip(mode)?.blocked != nil)
        .accessibilityLabel(player == nil ? tr("试听", "Listen") : tr("停止", "Stop"))
        .accessibilityIdentifier("strudel.listen")
      Button { commitPattern() } label: {
        face(tiny ? "" : (update ? tr("更新关联轨", "Update linked") : tr("写入新轨", "Add tracks")), "checkmark", true, 34)
      }.buttonStyle(StudioPress3()).disabled(busy || current == nil || current?.project == d.score)
        .accessibilityLabel(update ? tr("更新关联轨", "Update linked tracks") : tr("写入新轨", "Add tracks"))
        .accessibilityIdentifier("strudel.apply")
      icon("sidebar.right", tr("片段设置与导出", "Pattern settings and export")) {
        if layout.inspector { collapseRight.toggle() } else { inspector = true }
      }.accessibilityIdentifier("strudel.inspector")
    }.padding(.horizontal, 5).frame(minHeight: 44)
      .background(skin.panel, in: RoundedRectangle(cornerRadius: 10))
  }

  private func commitPattern() {
    guard let take = current else { return }
    stop()
    do {
      try take.install(on: d, text: code, bar: bar, cycles: cycles)
      drafts.rememberCommit(d.score)
      returnToArrangement()
    } catch { status = error.localizedDescription }
  }

  private var draftMenu: some View {
    Menu {
      Button(drafts.undoLabel, systemImage: "arrow.uturn.backward") { drafts.undo() }
        .disabled(!drafts.canUndo)
      Button(drafts.redoLabel, systemImage: "arrow.uturn.forward") { drafts.redo() }
        .disabled(!drafts.canRedo)
      Divider()
      Group {
        Button(tr("新建草稿", "New draft")) {
          drafts.add("", name: tr("未命名", "Untitled"), bar: d.bar, cycles: 1)
        }
        Button(tr("打开文件…", "Open file…")) { importing = true }
        Button(tr("钢琴与鼓示例", "Piano and drums example")) { drafts.example() }
        Button(tr("从当前音符生成副本", "Copy from project notes")) { drafts.generated(d.score) }
        Button(tr("复制已提交的原文", "Copy committed source")) { drafts.original(d.score) }
          .disabled(d.score.strudelOriginal == nil)
      }.disabled(!drafts.canAdd)
      Divider()
      Button(tr("改名…", "Rename…")) { name = drafts.name; rename = true }
      Button(tr("导出当前草稿", "Export draft")) { save(Data(code.utf8), "draft.strudel") }
      Button(tr("删除草稿…", "Delete draft…"), role: .destructive) { deleting = true }
        .disabled(!drafts.canDelete)
    } label: {
      Image(systemName: "doc.badge.plus").frame(width: 36, height: 36)
        #if os(iOS)
        .frame(width: 44, height: 44)
        #endif
    }.menuStyle(StudioMenuStyle3()).fixedSize()
      .accessibilityLabel(tr("草稿操作", "Draft actions"))
      .help(tr("新建、导入或导出草稿", "New, import or export draft"))
      .accessibilityIdentifier("strudel.files")
  }

  private var fileTabs: some View {
    HStack(spacing: 4) {
      ScrollViewReader { proxy in
        ScrollView(.horizontal) {
          HStack(spacing: 4) {
            ForEach(drafts.items) { item in
              Button { drafts.select(item.id) } label: {
                Label(item.name, systemImage: "doc.text")
                  .lineLimit(1).font(.callout).padding(.horizontal, 12).frame(minHeight: 34)
                  .background(item.id == drafts.selected ? skin.selected : skin.panel,
                    in: RoundedRectangle(cornerRadius: 7))
              }.buttonStyle(.plain).id(item.id)
                .accessibilityAddTraits(item.id == drafts.selected ? [.isSelected] : [])
            }
          }
        }.scrollIndicators(.hidden, axes: .horizontal)
          .onChange(of: drafts.selected, initial: true) { _, id in proxy.scrollTo(id) }
      }
      // These actions target the draft shelf. Keep ⌘Z and ⇧⌘Z with native text editing.
      icon("arrow.uturn.backward", drafts.undoLabel) { drafts.undo() }
        .disabled(!drafts.canUndo).accessibilityIdentifier("strudel.drafts.undo")
      icon("arrow.uturn.forward", drafts.redoLabel) { drafts.redo() }
        .disabled(!drafts.canRedo).accessibilityIdentifier("strudel.drafts.redo")
      draftMenu
    }.fixedSize(horizontal: false, vertical: true)
  }

  private var projectBrowser: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 10) {
        HStack {
          Label(tr("本机草稿", "Local drafts"), systemImage: "folder")
          Spacer()
          Text("\(drafts.items.count)/8").monospacedDigit()
        }.font(.headline).foregroundStyle(skin.accent)
        Text(tr("未提交的草稿只保存在这台设备。", "Uncommitted drafts stay on this device."))
          .font(.caption).foregroundStyle(skin.muted)
        ForEach(drafts.items) { item in
          Button {
            drafts.select(item.id)
            browser = false
          } label: {
            Label(item.name, systemImage: drafts.selected == item.id ? "checkmark.circle.fill" : "doc.text")
              .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading).contentShape(Rectangle())
          }.buttonStyle(.plain)
        }
        Divider()
        Label(tr("工程音轨", "Project tracks"), systemImage: "music.note.list")
          .font(.headline).foregroundStyle(skin.accent)
        ForEach(d.score.parts) { part in
          HStack {
            Image(systemName: d.score.strudelBinding?.partIDs.contains(part.id) == true ? "link" : "music.note")
              .foregroundStyle(skin.accent).frame(width: 16)
            Text(tr(part.name)).lineLimit(2)
            Spacer(minLength: 0)
            Text("\(part.notes.count)").monospacedDigit().foregroundStyle(skin.muted)
          }.font(.callout).padding(.vertical, 3)
        }
      }.frame(maxWidth: .infinity, alignment: .leading).padding(12)
    }.background(skin.panel, in: RoundedRectangle(cornerRadius: 10))
  }

  private var listeningTip: String {
    if code.contains("bd") {
      return tr("把鼓点里的 bd 换成 ~，听听空出一拍后的节奏。按 ⌘↩ 预览，不会写入工程。",
        "Replace a bd hit with ~ to leave a rest. Press ⌘↩ to preview without writing tracks.")
    }
    if code.contains(".velocity(") {
      return tr("把一个声部的 velocity 调低一点。试听合奏，听听哪件乐器变得更清楚。",
        "Lower one part’s velocity. Listen to the mix and notice which instrument you can hear more clearly.")
    }
    return tr("试试把一个音换成 ~，给旋律留一点空隙。先预览，再点试听。",
      "Try replacing one note with ~ to leave a rest. Preview, then listen to the phrase.")
  }

  private var patternInspector: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 14) {
        Label(tr("片段设置", "Pattern inspector"), systemImage: "slider.horizontal.3")
          .font(.headline).foregroundStyle(skin.accent)
        settings
        if let link = d.score.strudelBinding {
          Picker(tr("写入方式", "Destination"), selection: $update) {
            Text(tr("更新关联轨", "Update linked")).tag(true)
            Text(tr("新轨", "New tracks")).tag(false)
          }.pickerStyle(.segmented).labelsHidden()
          Text(tr("关联第 \(link.bar + 1) 小节起，\(link.cycles) 周期。音符有手改时可改选新轨。",
            "Linked at bar \(link.bar + 1) for \(link.cycles) cycles. If the notes changed, choose new tracks."))
            .font(.caption).foregroundStyle(skin.muted)
        }
        Divider()
        Label(tr("试听内容", "Audition"), systemImage: "headphones").foregroundStyle(skin.accent)
        Picker(tr("试听内容", "Audition"), selection: selection) {
          Text(tr("原稿", "Original")).tag(StrudelTake3.Mode.original)
          Text(tr("片段", "Pattern")).tag(StrudelTake3.Mode.newTracks)
          Text(tr("合奏", "Mix")).tag(StrudelTake3.Mode.mix)
        }.pickerStyle(.segmented).labelsHidden().disabled(busy || current == nil)
        feedback
        if tips {
          Divider()
          Label(tr("试一试", "Try this"), systemImage: "lightbulb").foregroundStyle(skin.accent)
          Text(listeningTip).font(.callout).foregroundStyle(skin.muted)
        }
      }.padding(12).frame(maxWidth: .infinity, alignment: .leading)
    }.background(skin.panel, in: RoundedRectangle(cornerRadius: 10))
  }

  private func outputBar(_ layout: StrudelLayout3) -> some View {
    VStack(alignment: .leading, spacing: 5) {
      Button { showOutput.toggle() } label: {
        HStack(spacing: 6) {
          Image(systemName: showOutput ? "chevron.down" : "chevron.right")
          Text(tr("输出", "Output")).bold()
          if busy { ProgressView().controlSize(.small) }
          Spacer()
          Text(tr("第 \(bar + 1) 小节", "Bar \(bar + 1)") + " · " + Self.cycleLabel(cycles))
          if !layout.compact { Text("  UTF-8  ·  \(code.utf8.count) B") }
        }.font(.caption).foregroundStyle(skin.accent).frame(minHeight: 24).contentShape(Rectangle())
      }.buttonStyle(.plain)
      if showOutput {
        ScrollView {
          Text(message).font(.callout).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityIdentifier("strudel.status")
        }.frame(height: layout.compact ? 35 : 45)
      }
    }.padding(.horizontal, 10).padding(.vertical, 5).background(skin.panel, in: RoundedRectangle(cornerRadius: 8))
  }
}
