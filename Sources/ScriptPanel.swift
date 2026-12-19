import SwiftUI
import UniformTypeIdentifiers

// Keep the two drafts separate for this launch, including after applying a score.
// Only explicit export writes source code to disk.
private final class ScoreDrafts: ObservableObject {
  static let shared = ScoreDrafts()
  static let melody = """
    X:1
    T:In the Courtyard
    M:4/4
    L:1/8
    Q:1/4=96
    K:C
    C2 E2 G2 c2 | B2 G2 E2 G2 |
    A2 F2 D2 F2 | G2 E2 C4 |
    """
  static let band = """
    song.events = [];
    band.bars(4);
    band.title('Sunrise');
    band.tempo(112);
    band.rig(0);
    band.piano('concert');

    const chords = [
      ['D3', 'A3'], ['B2', 'F#3'],
      ['G2', 'D3'], ['A2', 'E3']
    ];
    const bass = ['D2', 'B1', 'G1', 'A1'];
    const lead = ['D5', 'F#5', 'E5', 'A4',
                  'B4', 'D5', 'F#5', 'E5',
                  'D5', 'B4', 'G4', 'B4',
                  'C#5', 'E5', 'D5', 'A4'];

    for (let i = 0; i < 4; i++) {
      const start = i * 16;
      band.chord(1, chords[i], start, 5, 86);
      band.chord(1, chords[i], start + 6, 2, 72);
      band.chord(1, chords[i], start + 10, 5, 80);
      band.note(2, bass[i], start, 7, 98);
      band.note(2, bass[i], start + 8, 7, 90);
      for (let j = 0; j < 4; j++) {
        band.note(0, lead[i*4+j], start+j*4, 4, 95);
      }
    }
    """
  @Published var abc = false
  @Published var notation = melody
  @Published var javascript = band
}

struct ScriptPanel: View {
  @Environment(\.studioSkin) private var skin
  @ObservedObject var s: Studio
  @ObservedObject private var drafts = ScoreDrafts.shared
  @State private var message = ""
  @State private var importing = false
  @State private var exporting = false
  @State private var task: Task<Void, Never>?
  @State private var pending: Replacement?
  private struct Replacement {
    var text: String
    var abc: Bool
  }
  private var abc: Bool { drafts.abc }
  private var text: String { abc ? drafts.notation : drafts.javascript }
  private var suffix: String { abc ? "abc" : "js" }
  private var busy: Bool { task != nil }

  var body: some View {
    VStack(spacing: 10) {
      HStack(spacing: 8) {
        Image(systemName: "chevron.left.forwardslash.chevron.right").foregroundStyle(skin.accent)
        Text(s.l("脚本编曲", "Score editor")).font(.headline)
        Spacer()
        Text(tr(s.song.title)).font(.subheadline).foregroundStyle(
          skin.isLight ? skin.muted : Color.secondary
        ).lineLimit(1)
        pad("", "xmark", false, 30) { close() }.accessibilityLabel(s.l("关闭", "Close"))
      }
      Group {
        ViewThatFits(in: .horizontal) {
          HStack {
            language.frame(width: 245)
            Spacer()
            files
          }
          VStack(spacing: 8) {
            language
            files.strip().frame(height: 35)
          }
        }
        Text(
          abc
            ? s.l("ABC 会替换全部音符，并将旋律写入钢琴轨。", "ABC replaces all notes with a piano score.")
            : s.l(
              "脚本会修改当前工程。示例会替换全部音符，每小节 16 格。",
              "Scripts edit this project. The example replaces all notes. Each bar has 16 steps.")
        )
        .font(.callout).foregroundStyle(skin.accent).frame(maxWidth: .infinity, alignment: .leading)
        .fixedSize(horizontal: false, vertical: true)
        CodeEditor(text: abc ? $drafts.notation : $drafts.javascript)
          .id(abc).padding(5).frame(maxWidth: .infinity, minHeight: 90, maxHeight: .infinity)
          .background(
            skin == .classic ? rgb(0x121211) : skin.panel,
            in: RoundedRectangle(cornerRadius: skin.radius)
          )
          .overlay { RoundedRectangle(cornerRadius: skin.radius).stroke(skin.outline.opacity(0.55)) }
      }.disabled(busy)
      if !message.isEmpty {
        ScrollView {
          Text(tr(message)).font(.system(.callout, design: .monospaced))
            .foregroundStyle(rgb(skin.isLight ? 0x9b3024 : 0xff9e85)).textSelection(.enabled)
            .frame(maxWidth: .infinity, alignment: .leading)
        }.frame(height: 58)
      }
      if busy {
        HStack {
          ProgressView().controlSize(.small)
          Text(s.l("正在生成乐谱…", "Building score…"))
          Spacer()
          pad(s.l("取消", "Cancel")) { cancel() }
        }
      } else {
        HStack {
          pad(s.l("取消", "Cancel")) { close() }
          Spacer(minLength: 0)
          Group {
            pad(s.l("仅应用", "Apply")) { run(false) }
            pad(s.l("应用并试听", "Apply & play"), "play.fill", true) { run(true) }
          }.disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
      }
    }.padding(15).frame(
      idealWidth: 690, maxWidth: 850, minHeight: 285, idealHeight: 570, maxHeight: 765
    )
    .background { if skin == .classic { gradient([0x302c27, 0x1a1715]) } else { skin.base } }
    .preferredColorScheme(skin.scheme)
    .onDisappear { cancel() }
    .onChange(of: abc) { _, _ in message = "" }
    .fileImporter(isPresented: $importing, allowedContentTypes: [.data]) { result in
      read(result)
    }
    .fileExporter(
      isPresented: $exporting, document: Document(Data(text.utf8)),
      contentType: UTType(filenameExtension: suffix) ?? .plainText,
      defaultFilename: "Bandroom." + suffix
    ) { result in
      if case .failure(let error) = result { message = error.localizedDescription }
    }
    .alert(
      s.l("替换编辑器中的草稿？", "Replace the editor draft?"),
      isPresented: Binding(
        get: { pending != nil }, set: { if !$0 { pending = nil } }), presenting: pending
    ) { replacement in
      Button(s.l("替换草稿", "Replace draft"), role: .destructive) { replace(replacement) }
      Button(s.l("取消", "Cancel"), role: .cancel) {}
    } message: { replacement in
      let name = replacement.abc ? "ABC" : "JavaScript"
      Text(
        s.l(
          "将覆盖现有 " + name + " 草稿，文件不会自动运行。",
          "The current " + name + " draft will be replaced. Files never run automatically."))
    }
  }
  private var language: some View {
    Picker(s.l("脚本语言", "Language"), selection: $drafts.abc) {
      Text("JavaScript").tag(false)
      Text(s.l("ABC 乐谱", "ABC notation")).tag(true)
    }.pickerStyle(.segmented).labelsHidden()
  }
  private var files: some View {
    HStack(spacing: 5) {
      pad(s.l("示例", "Example"), "music.note", false, 29) {
        stage(abc ? ScoreDrafts.melody : ScoreDrafts.band, abc)
      }
      pad(s.l("打开", "Open"), "folder", false, 29) { importing = true }.help(".abc / .js")
      pad(s.l("导出", "Export"), "square.and.arrow.up", false, 29) { exporting = true }
    }.fixedSize()
  }
  private func cancel() {
    task?.cancel()
    task = nil
  }
  private func close() {
    cancel()
    s.sheet = ""
  }

  private func run(_ play: Bool) {
    guard !busy else { return }
    if s.running { s.stop() }
    let source = text
    let original = s.song
    let notation = abc
    message = ""
    task = Task { @MainActor in
      let evaluated = await Task.detached(priority: .userInitiated) {
        Result { try ScoreScript.run(source, on: original, abc: notation) }
      }.value
      guard !Task.isCancelled else { return }
      task = nil
      switch evaluated {
      case .success(let value):
        s.applyScript(value, play: play)
        s.sheet = ""
      case .failure(let error):
        message = error.localizedDescription
      }
    }
  }
  private func replace(_ item: Replacement) {
    if item.abc { drafts.notation = item.text } else { drafts.javascript = item.text }
    drafts.abc = item.abc
    message = ""
  }
  private func stage(_ text: String, _ abc: Bool) {
    let old = abc ? drafts.notation : drafts.javascript
    let sample = abc ? ScoreDrafts.melody : ScoreDrafts.band
    let item = Replacement(text: text, abc: abc)
    if old != text && old != sample && !old.isEmpty { pending = item } else { replace(item) }
  }
  private func read(_ result: Result<URL, Error>) {
    do {
      let url = try result.get()
      let ext = url.pathExtension.lowercased()
      guard ext == "abc" || ext == "js" else {
        message = s.l("请选择 .abc 或 .js 纯文本文件。", "Choose a plain-text .abc or .js file.")
        return
      }
      let access = url.startAccessingSecurityScopedResource()
      defer { if access { url.stopAccessingSecurityScopedResource() } }
      let file = try FileHandle(forReadingFrom: url)
      defer { try? file.close() }
      let limit = 1024 * 1024
      let bytes = try file.read(upToCount: limit + 1) ?? Data()
      guard bytes.count <= limit else {
        message = s.l("文件需小于或等于 1 MiB。", "Files must be 1 MiB or smaller.")
        return
      }
      guard var source = String(data: bytes, encoding: .utf8), !source.contains("\0") else {
        message = s.l("请将脚本保存为 UTF-8 纯文本。", "Save the score as UTF-8 text.")
        return
      }
      if source.first == "\u{feff}" { source.removeFirst() }
      stage(source, ext == "abc")
    } catch {
      if (error as NSError).code != NSUserCancelledError { message = error.localizedDescription }
    }
  }
}

// Native plain text prevents smart quotes and dashes from changing script syntax.
#if os(macOS)
  private struct CodeEditor: NSViewRepresentable {
    @Binding var text: String
    final class Coordinator: NSObject, NSTextViewDelegate {
      var value: Binding<String>
      init(_ value: Binding<String>) { self.value = value }
      func textDidChange(_ notification: Notification) {
        if let editor = notification.object as? NSTextView { value.wrappedValue = editor.string }
      }
    }
    func makeCoordinator() -> Coordinator { Coordinator($text) }
    func makeNSView(context: Context) -> NSScrollView {
      let scroll = NSTextView.scrollableTextView()
      let editor = scroll.documentView as! NSTextView
      editor.isRichText = false
      editor.allowsUndo = true
      editor.isAutomaticQuoteSubstitutionEnabled = false
      editor.isAutomaticDashSubstitutionEnabled = false
      editor.isAutomaticTextReplacementEnabled = false
      editor.isAutomaticSpellingCorrectionEnabled = false
      editor.isContinuousSpellCheckingEnabled = false
      editor.textContainerInset = NSSize(width: 5, height: 8)
      editor.font = .monospacedSystemFont(ofSize: 14, weight: .regular)
      editor.textColor = NSColor(context.environment.studioSkin.text)
      editor.insertionPointColor = NSColor(context.environment.studioSkin.accent)
      editor.drawsBackground = false
      scroll.drawsBackground = false
      editor.string = text
      editor.delegate = context.coordinator
      return scroll
    }
    func updateNSView(_ scroll: NSScrollView, context: Context) {
      guard let editor = scroll.documentView as? NSTextView, editor.string != text else { return }
      editor.string = text
      editor.scrollRangeToVisible(NSRange(location: 0, length: 0))
    }
  }
#else
  private struct CodeEditor: UIViewRepresentable {
    @Binding var text: String
    final class Coordinator: NSObject, UITextViewDelegate {
      var value: Binding<String>
      init(_ value: Binding<String>) { self.value = value }
      func textViewDidChange(_ editor: UITextView) { value.wrappedValue = editor.text }
    }
    func makeCoordinator() -> Coordinator { Coordinator($text) }
    func makeUIView(context: Context) -> UITextView {
      let editor = UITextView()
      editor.smartQuotesType = .no
      editor.smartDashesType = .no
      editor.autocorrectionType = .no
      editor.autocapitalizationType = .none
      editor.spellCheckingType = .no
      editor.keyboardDismissMode = .interactive
      editor.font = .monospacedSystemFont(ofSize: 14, weight: .regular)
      editor.textColor = UIColor(context.environment.studioSkin.text)
      editor.tintColor = UIColor(context.environment.studioSkin.accent)
      editor.backgroundColor = .clear
      editor.text = text
      editor.delegate = context.coordinator
      return editor
    }
    func updateUIView(_ editor: UITextView, context: Context) {
      if editor.text != text {
        editor.text = text
        editor.setContentOffset(.zero, animated: false)
      }
    }
  }
#endif
