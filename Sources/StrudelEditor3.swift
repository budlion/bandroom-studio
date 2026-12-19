import SwiftUI

#if os(macOS)
  import AppKit
  private typealias PatternTextView3 = NSTextView
  private typealias PatternColor3 = NSColor
  private typealias PatternFont3 = NSFont
#else
  import UIKit
  private typealias PatternTextView3 = UITextView
  private typealias PatternColor3 = UIColor
  private typealias PatternFont3 = UIFont
#endif

/// Lexical help only. Art/strudel.js is the authority on the allowed grammar.
/// Native text systems and the parser both count positions in UTF-16.
struct StrudelGuide3: Equatable {
  struct Option: Equatable {
    let label: String
    let insert: String
    init(_ label: String, _ insert: String? = nil) {
      self.label = label
      self.insert = insert ?? label
    }
  }
  var hint: String
  var choices: [Option] = []
  var range = NSRange(location: 0, length: 0)

  static let kits = ["bd", "sd", "hh", "mt", "cr", "oh", "ht", "lt", "ride", "rim", "phh"]
  static let voices = [
    "piano", "guitar", "bass", "gm_piano", "gm_acoustic_guitar_nylon",
    "gm_acoustic_bass", "gm_church_organ", "gm_orchestral_harp", "gm_violin", "gm_viola",
    "gm_cello", "gm_contrabass", "gm_flute", "gm_oboe", "gm_clarinet", "gm_bassoon",
    "gm_french_horn", "gm_trumpet", "gm_trombone", "gm_tuba", "gm_timpani", "gm_accordion",
    "gm_harmonica", "gm_harpsichord", "gm_celesta", "gm_overdriven_guitar", "gm_distortion_guitar",
    "guzheng", "erhu", "guqin", "pipa",
  ]
  static let token = try! NSRegularExpression(
    pattern:
      #"//[^\r\n]*|"[^"\r\n]*"?|'[^'\r\n]*'?|[A-Za-z_][A-Za-z_0-9]*|(?:\d+\.?\d*|\.\d+)(?:[eE][+-]?\d+)?|\S"#
  )
  static let punctuation = try! NSRegularExpression(pattern: #"[\[\]<>~,@*{}%!]|(?<=\s)_"#)

  static func guide(_ text: String, _ selection: NSRange) -> Self {
    let ns = text as NSString
    let general = Self(hint: tr("每周期 4 个四分拍", "One cycle = four quarter notes"))
    guard selection.location <= ns.length, selection.length <= ns.length - selection.location else {
      return general
    }
    let point = selection.location
    var start = point
    var end = point + selection.length
    func word(_ unit: unichar) -> Bool {
      (65...90).contains(unit) || (97...122).contains(unit) || unit == 95
        || (48...57).contains(unit) || unit == 35
    }
    if selection.length == 0 {
      while start > 0 && word(ns.character(at: start - 1)) { start -= 1 }
      while end < ns.length && word(ns.character(at: end)) { end += 1 }
    }
    let fragment = ns.substring(with: NSRange(location: start, length: point - start))
    let range = NSRange(location: start, length: end - start)
    func offer(_ hint: String, _ items: [Option]) -> Self {
      let filtered = items.filter { fragment.isEmpty || $0.label.hasPrefix(fragment.lowercased()) }
      return Self(hint: hint, choices: filtered, range: range)
    }
    func literals(_ hint: String, _ values: [String]) -> Self {
      offer(hint, values.map { Option($0) })
    }
    // Bound work on long exports. A partial statement must never suggest executing code.
    if start > 32768 { return general }
    var calls = [String]()
    var previous = ""
    var root = ""
    var literal = false
    var comment = false
    var dot = false
    var applied = Set<String>()
    var tempo = false
    let prefix = ns.substring(to: start)
    token.enumerateMatches(in: prefix, range: NSRange(location: 0, length: start)) { hit, _, _ in
      guard let hit else { return }
      let value = ns.substring(with: hit.range)
      if value.hasPrefix("//") {
        comment = NSMaxRange(hit.range) == start
        return
      }
      if value.hasPrefix("\"") || value.hasPrefix("'") {
        literal = hit.range.length == 1 || value.first != value.last
      }
      if value == "(" {
        calls.append(previous)
        if ["note", "s", "sound", "stack"].contains(previous) && !dot {
          root = previous
          applied = []
        } else if dot {
          applied.insert(previous)
        }
        if previous == "setcpm" { tempo = true }
      } else if value == ")" {
        if let closed = calls.popLast(), closed == "stack" {
          root = "stack"
          applied = []
        }
      }
      if value != "(" { dot = previous == "." }
      previous = value
    }
    if comment { return Self(hint: tr("注释至行尾", "Comment to end of line")) }
    let arg = calls.last ?? ""
    let drum = root == "s" || root == "sound"
    if literal {
      if (arg == "note" || drum) && start > 0 {
        let numbers = ["2", "3", "4", "6", "8"]
        switch ns.character(at: start - 1) {
        case 37: return literals(tr("每周期步数 1–64", "Steps per cycle 1–64"), numbers)  // %
        case 33: return literals(tr("复写次数 1–64", "Copies 1–64"), numbers)  // !
        case 42: return literals(tr("倍速 1–64", "Speed 1–64"), numbers)  // *
        case 64: return literals(tr("时值权重 1–64", "Weight 1–64"), numbers)  // @
        default: break
        }
      }
      if arg == "note" {
        return literals(
          tr("音名或 MIDI 0–127 · ~ 休止 · [] 细分", "Pitch or MIDI 0–127 · ~ rest · [] subdivision"),
          ["c4", "d4", "e4", "f4", "g4", "a4", "b4", "c5", "~", "[c4 e4]", "<d4 a4>",
            "[d4 e4 f4]", "d4 _ e4", "a4!3", "{d4 e4 f4, a4 b4}%4"])
      }
      if arg == "s" || arg == "sound" {
        return drum
          ? literals(tr("鼓组 · * 重复 · <> 轮换", "Drums · * repeat · <> alternate"), kits + ["~", "{bd sd, hh ~ hh}%4"])
          : literals(tr("内置音色", "Built-in sound"), voices)
      }
      return general
    }
    let hasParen = end < ns.length && ns.character(at: end) == 40
    func call(_ label: String, _ body: String) -> Option {
      Option(label, hasParen ? label : label + "(" + body + ")")
    }
    if previous == "." || (previous == ")" && root != "" && fragment.isEmpty) {
      if root == "stack" {
        if !applied.isDisjoint(with: ["slow", "fast"]) { return general }
        let options = [call("fast", "2"), call("slow", "2")]
        return offer(
          tr("整体变速 · 整数 1–64", "Stack speed · integer 1–64"),
          previous == ")" ? options.map { Option("." + $0.label, "." + $0.insert) } : options)
      }
      guard ["note", "s", "sound"].contains(root) else { return general }
      var items = [Option]()
      if !drum && applied.isDisjoint(with: ["s", "sound"]) {
        items += [call("s", #""piano""#), call("sound", #""guitar""#)]
      }
      if !applied.contains("velocity") { items.append(call("velocity", "0.8")) }
      if applied.isDisjoint(with: ["slow", "fast", "late"]) {
        items += [call("fast", "2"), call("slow", "2")]
      }
      if !applied.contains("late") { items.append(call("late", "0.125")) }
      if !applied.contains("clip") { items.append(call("clip", "0.5")) }
      if previous == ")" { items = items.map { Option("." + $0.label, "." + $0.insert) } }
      return offer(tr("单声部修饰 · 变速在 late 前", "Pattern modifiers · speed before late"), items)
    }
    if previous == "(" && !["", "stack"].contains(arg) {
      switch arg {
      case "note":
        return offer(
          tr("音名用引号，MIDI 用数字", "Quote notes or enter one MIDI number"),
          [Option("c4 e4 g4", #""c4 e4 g4""#), Option("60")])
      case "s", "sound":
        let options = drum ? kits : voices
        return offer(
          tr("使用带引号的名称", "Use a quoted name"), options.map { Option($0, "\"" + $0 + "\"") })
      case "velocity": return literals(tr("力度 0–1", "Velocity 0–1"), ["0.5", "0.8", "1"])
      case "clip": return literals(tr("时值比例 0.000001–1", "Gate 0.000001–1"), ["0.25", "0.5", "1"])
      case "late":
        return literals(tr("延后 · 小于周期时长", "Shift by less than one period"), ["0", "0.125", "0.25"])
      case "fast", "slow": return literals(tr("整数 1–64", "Integer 1–64"), ["2", "3", "4", "8"])
      case "setcpm":
        return literals(tr("每分钟 5–80 周期", "5–80 cycles per minute"), ["20", "24", "30", "32"])
      default: return general
      }
    }
    guard
      previous.isEmpty || (previous == ";" && tempo && root.isEmpty)
        || (arg == "stack" && ["(", ","].contains(previous))
    else { return general }
    var items = [
      call("note", #""c4 e4 g4""#), call("s", #""bd sd hh*2 sd""#),
      call("stack", #"note("c4 e4"), s("bd hh")"#), call("sound", #""bd ~ sd ~""#),
    ]
    if !tempo && calls.isEmpty {
      items.append(Option("setcpm", hasParen ? "setcpm" : "setcpm(30);\n"))
    }
    return offer(general.hint, items)
  }
}

/// Native text APIs and stored ranges both count UTF-16 units. A stale range
/// can refer to a shorter draft or to the middle of a composed character.
struct StrudelPosition3: Codable, Equatable {
  var location = 0
  var length = 0
  var scrollY = 0.0

  func range(in text: NSString) -> NSRange {
    var start = min(max(0, location), text.length)
    if start < text.length { start = text.rangeOfComposedCharacterSequence(at: start).location }
    let count = min(max(0, length), text.length - start)
    let value = NSRange(location: start, length: count)
    return count == 0 ? value : text.rangeOfComposedCharacterSequences(for: value)
  }
}

/// Source lines, independent of wrapping. Build once per edit, not per scroll.
struct StrudelLines3 {
  let starts: [Int]
  init(_ text: NSString) {
    var position = 0
    var result = [0]
    while position < text.length {
      let line = text.lineRange(for: NSRange(location: position, length: 0))
      position = NSMaxRange(line)
      if position < text.length || [10, 13, 0x2028, 0x2029].contains(text.character(at: position - 1)) {
        result.append(position)
      }
    }
    starts = result
  }

  func index(_ position: Int) -> Int {
    var lo = 0, hi = starts.count
    while lo + 1 < hi {
      let mid = (lo + hi) / 2
      if starts[mid] <= position { lo = mid } else { hi = mid }
    }
    return lo
  }

  static func find(_ query: String, in text: NSString, from range: NSRange, backwards: Bool) -> NSRange? {
    guard !query.isEmpty, range.location >= 0, range.location <= text.length, range.length >= 0,
      range.length <= text.length - range.location else { return nil }
    let options: NSString.CompareOptions = backwards ? [.caseInsensitive, .backwards] : [.caseInsensitive]
    let scope = backwards
      ? NSRange(location: 0, length: range.location)
      : NSRange(location: NSMaxRange(range), length: text.length - NSMaxRange(range))
    let hit = text.range(of: query, options: options, range: scope)
    if hit.location != NSNotFound { return hit }
    let wrap = text.range(of: query, options: options)
    return wrap.location == NSNotFound ? nil : wrap
  }
}

struct StrudelLineMark3: Equatable {
  let number: Int
  let y: CGFloat
}

@MainActor final class StrudelControl3: NSObject, ObservableObject {
  @Published var guide = StrudelGuide3(hint: "")
  #if os(macOS)
    private let history = UndoManager()
    override init() {
      super.init()
      for name in [
        Notification.Name.NSUndoManagerDidUndoChange, Notification.Name.NSUndoManagerDidRedoChange,
      ] {
        NotificationCenter.default.addObserver(
          self, selector: #selector(historyChanged), name: name, object: history)
      }
    }
    // NSTextView can restore storage without sending a textDidChange callback.
    @objc private func historyChanged(_ notification: Notification) {
      if binding?.wrappedValue != value { changed() }
    }
  #endif
  fileprivate weak var view: PatternTextView3?
  var binding: Binding<String>?
  private var skin: StudioSkin?
  private var updating = false
  private var pending = false
  private var composing = false

  var position: Binding<StrudelPosition3>?
  private var lines = StrudelLines3("")
  private var restoring = false
  private var scrollPending = false
  // onDisappear can run after the next tab has become the active document.
  var active = true
  @Published var marks = [StrudelLineMark3]()
  @Published var line = 1
  @Published var column = 1

  private func scroll(to offset: Double) {
    guard let view, offset.isFinite else { return }
    #if os(macOS)
      guard let scroll = view.enclosingScrollView else { return }
      if let container = view.textContainer { view.layoutManager?.ensureLayout(for: container) }
      let y = min(CGFloat(offset), max(0, view.bounds.height - scroll.contentView.bounds.height))
      scroll.contentView.scroll(to: NSPoint(x: 0, y: max(0, y)))
      scroll.reflectScrolledClipView(scroll.contentView)
    #else
      view.layoutIfNeeded()
      let y = min(CGFloat(offset), max(0, view.contentSize.height - view.bounds.height))
      view.setContentOffset(CGPoint(x: 0, y: max(0, y)), animated: false)
    #endif
  }

  /// Coalesce scrolling, native selection notifications and layout passes.
  func viewportChanged() {
    guard position != nil, !scrollPending else { return }
    scrollPending = true
    DispatchQueue.main.async { [weak self] in
      self?.scrollPending = false
      self?.refreshViewport()
    }
  }

  func refreshViewport() {
    guard active, let position, let view, !marked, !restoring, !composing, !updating else { return }
    let range = selection
    #if os(macOS)
      let y = view.visibleRect.minY
      guard let manager = view.layoutManager, let container = view.textContainer else { return }
      let inset = view.textContainerOrigin.y
    #else
      let y = view.contentOffset.y
      let manager = view.layoutManager
      let container = view.textContainer
      let inset = view.textContainerInset.top
    #endif
    let saved = StrudelPosition3(location: range.location, length: range.length, scrollY: Double(max(0, y)))
    if saved != position.wrappedValue { position.wrappedValue = saved }
    let row = lines.index(range.location)
    let col = range.location - lines.starts[row] + 1
    if line != row + 1 { line = row + 1 }
    if column != col { column = col }

    // Draw only visible logical lines. Wrapped continuations have no duplicate number.
    #if os(macOS)
      let viewport = view.visibleRect.size
    #else
      let viewport = view.bounds.size
    #endif
    let rect = CGRect(x: 0, y: max(0, y - inset), width: viewport.width, height: viewport.height + inset)
    let glyphs = manager.glyphRange(forBoundingRect: rect, in: container)
    let chars = manager.characterRange(forGlyphRange: glyphs, actualGlyphRange: nil)
    let length = manager.textStorage?.length ?? 0
    var next = [StrudelLineMark3]()
    for index in lines.index(chars.location)..<lines.starts.count {
      let start = lines.starts[index]
      if start > NSMaxRange(chars) || start > length { break }
      let fragment: CGRect
      if start == length {
        fragment = manager.extraLineFragmentRect
      } else {
        let glyph = manager.glyphIndexForCharacter(at: start)
        fragment = manager.lineFragmentRect(forGlyphAt: glyph, effectiveRange: nil)
      }
      next.append(StrudelLineMark3(number: index + 1, y: fragment.minY + inset - y))
    }
    if next != marks { marks = next }
  }

  func locate(_ query: String, byLine: Bool, backwards: Bool) -> Bool {
    guard let view, !marked, !composing else { return false }
    let hit: NSRange
    if byLine {
      guard let n = Int(query), n > 0, n <= lines.starts.count else { return false }
      hit = NSRange(location: lines.starts[n - 1], length: 0)
    } else {
      guard let range = StrudelLines3.find(query, in: value as NSString, from: selection, backwards: backwards)
      else { return false }
      hit = range
    }
    #if os(macOS)
      view.setSelectedRange(hit)
    #else
      guard select(hit, in: view) else { return false }
    #endif
    view.scrollRangeToVisible(hit)
    viewportChanged()
    return true
  }
  func refocus() {
    #if os(macOS)
      if let view { view.window?.makeFirstResponder(view) }
    #else
      view?.becomeFirstResponder()
    #endif
  }

  private var marked: Bool {
    #if os(macOS)
      view?.hasMarkedText() == true
    #else
      view?.markedTextRange != nil
    #endif
  }
  private var value: String {
    #if os(macOS)
      view?.string ?? ""
    #else
      view?.text ?? ""
    #endif
  }
  #if os(iOS)
    private func select(_ range: NSRange, in view: UITextView) -> Bool {
      guard range.location != NSNotFound,
        let start = view.position(from: view.beginningOfDocument, offset: range.location),
        let end = view.position(from: start, offset: range.length),
        let selection = view.textRange(from: start, to: end)
      else { return false }
      view.selectedTextRange = selection
      return true
    }
  #endif

  private var selection: NSRange {
    #if os(macOS)
      view?.selectedRange() ?? NSRange()
    #else
      guard let view, let range = view.selectedTextRange else { return NSRange() }
      return NSRange(
        location: view.offset(from: view.beginningOfDocument, to: range.start),
        length: view.offset(from: range.start, to: range.end))
    #endif
  }

  func sync(_ text: Binding<String>, _ palette: StudioSkin, _ cursor: Binding<StrudelPosition3>?) {
    binding = text
    position = cursor
    guard let view, !marked, !composing else { return }
    let replace = value != text.wrappedValue
    guard replace || skin != palette else { return }
    updating = true
    defer { updating = false }
    let isNew = skin == nil
    skin = palette
    if replace {
      let old = selection
      let value = text.wrappedValue
      let length = value.utf16.count
      let start = isNew ? length : min(old.location, length)
      let fallback = StrudelPosition3(location: start, length: old.length)
      let range = (cursor?.wrappedValue ?? fallback).range(in: value as NSString)
      #if os(macOS)
        history.removeAllActions()
        view.string = value
        view.setSelectedRange(range)
      #else
        view.text = value
        _ = select(range, in: view)
      #endif
    }
    highlight()
    if let cursor {
      lines = StrudelLines3(value as NSString)
      if replace || isNew {
        restoring = true
        let offset = cursor.wrappedValue.scrollY
        DispatchQueue.main.async { [weak self] in
          self?.scroll(to: offset)
          self?.restoring = false
          self?.viewportChanged()
        }
      }
    }
    updateGuide()
  }

  func changed() {
    guard active, !updating else { return }
    guard !marked else {
      composing = true
      updateGuide()
      return
    }
    composing = false
    updating = true
    if binding?.wrappedValue != value { binding?.wrappedValue = value }
    highlight()
    if position != nil { lines = StrudelLines3(value as NSString) }
    updating = false
    updateGuide()
  }
  func updateGuide() {
    viewportChanged()
    guard !pending else { return }
    pending = true
    DispatchQueue.main.async { [weak self] in
      guard let self else { return }
      self.pending = false
      if self.marked {
        self.guide = StrudelGuide3(hint: tr("正在输入…", "Composing…"))
        return
      }
      if self.composing {
        self.changed()
        return
      }
      let next = StrudelGuide3.guide(self.value, self.selection)
      if self.guide != next { self.guide = next }
    }
  }
  func apply(_ option: StrudelGuide3.Option) {
    guard let view, !marked else { return }
    let current = StrudelGuide3.guide(value, selection)
    guard current == guide, current.choices.contains(option) else {
      updateGuide()
      return
    }
    // Use the native editing transaction for undo, selection and keyboard continuity.
    #if os(macOS)
      view.window?.makeFirstResponder(view)
      view.insertText(option.insert, replacementRange: current.range)
    #else
      view.becomeFirstResponder()
      guard select(current.range, in: view) else { return }
      view.insertText(option.insert)
    #endif
  }

  private func highlight() {
    guard let view, let skin, !marked else { return }
    #if os(macOS)
      guard let storage = view.textStorage else { return }
      view.insertionPointColor = NSColor(skin.accent)
    #else
      let storage = view.textStorage
      view.tintColor = UIColor(skin.accent)
    #endif
    let primary = PatternColor3(skin.text)
    let accent = PatternColor3(skin.accent)
    let quoted = PatternColor3(skin.track(2))
    let number = PatternColor3(skin.track(1))
    let comment = PatternColor3(skin.muted)
    let ns = storage.string as NSString
    let all = NSRange(location: 0, length: ns.length)
    let font = PatternFont3.monospacedSystemFont(ofSize: 14, weight: .regular)
    let attrs: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: primary]
    #if os(macOS)
      history.disableUndoRegistration()
      defer { history.enableUndoRegistration() }
    #endif
    storage.beginEditing()
    storage.addAttributes(attrs, range: all)
    // Cap the number of attributed runs for generated exports. Beyond the cap
    // the full text remains editable and the pattern reader still validates it.
    if ns.length <= 32768 {
      StrudelGuide3.token.enumerateMatches(in: storage.string, range: all) { match, _, _ in
        guard let range = match?.range else { return }
        let part = ns.substring(with: range)
        let color: PatternColor3
        if part.hasPrefix("//") {
          color = comment
        } else if part.hasPrefix("\"") || part.hasPrefix("'") {
          color = quoted
        } else if Double(part) != nil {
          color = number
        } else if [
          "note", "s", "sound", "stack", "velocity", "fast", "slow", "clip", "late", "setcpm",
        ].contains(part) {
          color = accent
        } else {
          return
        }
        storage.addAttribute(.foregroundColor, value: color, range: range)
        if part.hasPrefix("\"") || part.hasPrefix("'") {
          StrudelGuide3.punctuation.enumerateMatches(in: storage.string, range: range) {
            hit, _, _ in
            if let mark = hit?.range {
              storage.addAttribute(.foregroundColor, value: number, range: mark)
            }
          }
        }
      }
    }
    storage.endEditing()
    view.typingAttributes = attrs
  }
}

#if os(macOS)
  extension StrudelControl3: NSTextViewDelegate {
    @objc func clipChanged(_ notification: Notification) { viewportChanged() }
    func undoManager(for view: NSTextView) -> UndoManager? { history }
    func textDidChange(_ notification: Notification) { changed() }
    func textViewDidChangeSelection(_ notification: Notification) { updateGuide() }
  }

  private struct NativeStrudel3: NSViewRepresentable {
    @Binding var text: String
    let skin: StudioSkin
    let control: StrudelControl3
    let position: Binding<StrudelPosition3>?
    func makeNSView(context: Context) -> NSScrollView {
      let scroll = NSTextView.scrollableTextView()
      let view = scroll.documentView as! NSTextView
      scroll.drawsBackground = false
      scroll.hasHorizontalScroller = false
      view.drawsBackground = false
      view.isRichText = false
      view.importsGraphics = false
      view.allowsUndo = true
      view.isAutomaticQuoteSubstitutionEnabled = false
      view.isAutomaticDashSubstitutionEnabled = false
      view.isAutomaticTextReplacementEnabled = false
      view.isAutomaticSpellingCorrectionEnabled = false
      view.isContinuousSpellCheckingEnabled = false
      view.isAutomaticLinkDetectionEnabled = false
      view.isHorizontallyResizable = false
      view.textContainer?.widthTracksTextView = true
      view.textContainerInset = NSSize(width: 7, height: 9)
      view.setAccessibilityLabel(tr("Strudel 源码", "Strudel source"))
      control.view = view
      view.delegate = control
      if position != nil {
        let clip = scroll.contentView
        clip.postsBoundsChangedNotifications = true
        clip.postsFrameChangedNotifications = true
        for name in [NSView.boundsDidChangeNotification, NSView.frameDidChangeNotification] {
          NotificationCenter.default.addObserver(control, selector: #selector(StrudelControl3.clipChanged(_:)), name: name, object: clip)
        }
      }
      return scroll
    }
    func updateNSView(_ scroll: NSScrollView, context: Context) { control.sync($text, skin, position) }
  }
#else
  extension StrudelControl3: UITextViewDelegate {
    func scrollViewDidScroll(_ scrollView: UIScrollView) { viewportChanged() }
    func textViewDidChange(_ textView: UITextView) { changed() }
    func textViewDidChangeSelection(_ textView: UITextView) { updateGuide() }
  }

  private struct NativeStrudel3: UIViewRepresentable {
    @Binding var text: String
    let skin: StudioSkin
    let control: StrudelControl3
    let position: Binding<StrudelPosition3>?
    func makeUIView(context: Context) -> UITextView {
      let view = UITextView()
      view.backgroundColor = .clear
      view.keyboardDismissMode = .interactive
      view.autocorrectionType = .no
      view.autocapitalizationType = .none
      view.spellCheckingType = .no
      view.smartQuotesType = .no
      view.smartDashesType = .no
      view.smartInsertDeleteType = .no
      view.textContainerInset = UIEdgeInsets(top: 9, left: 7, bottom: 9, right: 7)
      view.accessibilityLabel = tr("Strudel 源码", "Strudel source")
      view.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
      control.view = view
      view.delegate = control
      return view
    }
    func updateUIView(_ view: UITextView, context: Context) { control.sync($text, skin, position) }
  }
#endif

struct StrudelEditor3: View {
  @Binding var text: String
  let position: Binding<StrudelPosition3>?
  @Environment(\.studioSkin) private var skin
  @StateObject private var control = StrudelControl3()
  @State private var searching = false
  @State private var byLine = false
  @State private var query = ""
  @State private var failed = false
  @FocusState private var inputFocus: Bool

  init(text: Binding<String>, position: Binding<StrudelPosition3>? = nil) {
    _text = text
    self.position = position
  }

  private func openSearch(line: Bool) {
    if byLine != line { query = "" }
    byLine = line
    failed = false
    searching = true
    inputFocus = true
  }
  private func closeSearch() {
    searching = false
    inputFocus = false
    control.refocus()
  }
  private func locate(backwards: Bool = false) {
    failed = !control.locate(query, byLine: byLine, backwards: backwards)
    if byLine && !failed { closeSearch() }
  }
  private var commandSize: CGFloat {
    #if os(macOS)
      30
    #else
      44
    #endif
  }
  private var navigation: some View {
    HStack(spacing: 4) {
      if searching {
        TextField(byLine ? tr("行号", "Line") : tr("查找", "Find"), text: $query)
          .textFieldStyle(.plain).focused($inputFocus)
          .autocorrectionDisabled().accessibilityIdentifier("strudel.query")
          .onChange(of: query) { _, _ in failed = false }
          .onSubmit { locate() }
        if failed {
          Image(systemName: "exclamationmark.circle").foregroundStyle(skin.accent)
            .accessibilityLabel(tr("没有匹配项", "No match"))
        }
        if !byLine {
          Button { locate(backwards: true) } label: {
            Image(systemName: "chevron.up").frame(width: commandSize, height: commandSize)
          }.keyboardShortcut("g", modifiers: [.command, .shift])
            .accessibilityLabel(tr("上一个", "Previous match"))
        }
        Button { locate() } label: {
          Image(systemName: byLine ? "return" : "chevron.down").frame(width: commandSize, height: commandSize)
        }.keyboardShortcut("g").accessibilityLabel(byLine ? tr("跳转", "Go") : tr("下一个", "Next match"))
        Button { closeSearch() } label: {
          Image(systemName: "xmark").frame(width: commandSize, height: commandSize)
        }.keyboardShortcut(.cancelAction).accessibilityLabel(tr("返回源码", "Back to source"))
      } else {
        Button { openSearch(line: true) } label: {
          Text(tr("行 \(control.line) · 列 \(control.column)", "Ln \(control.line) · Col \(control.column)"))
            .font(.system(.caption, design: .monospaced)).lineLimit(1)
            .frame(minHeight: commandSize).contentShape(Rectangle())
        }.keyboardShortcut("l").help(tr("跳到指定行 ⌘L", "Go to line ⌘L"))
          .accessibilityIdentifier("strudel.line")
        Spacer(minLength: 0)
        Button { openSearch(line: false) } label: {
          Image(systemName: "magnifyingglass").frame(width: commandSize, height: commandSize)
        }.keyboardShortcut("f").help(tr("查找 ⌘F", "Find ⌘F"))
          .accessibilityLabel(tr("查找", "Find")).accessibilityIdentifier("strudel.find")
      }
    }.buttonStyle(.plain).foregroundStyle(skin.muted).padding(.horizontal, 9)
      .background(skin.panel)
  }
  private var gutter: some View {
    Canvas { context, size in
      for mark in control.marks {
        let label = Text(String(mark.number)).font(.system(size: 11, design: .monospaced))
          .foregroundStyle(mark.number == control.line ? skin.accent : skin.muted.opacity(0.74))
        context.draw(label, at: CGPoint(x: size.width - 6, y: mark.y + 1), anchor: .topTrailing)
      }
    }.frame(width: 48).clipped().accessibilityHidden(true)
      .background(skin.panel.opacity(0.5)).allowsHitTesting(false)
  }

  var body: some View {
    GeometryReader { geo in
      VStack(alignment: .leading, spacing: 0) {
        if position != nil { navigation }
        HStack(spacing: 0) {
          if position != nil && geo.size.width >= 365 { gutter }
          NativeStrudel3(text: $text, skin: skin, control: control, position: position)
        }.frame(minHeight: position == nil ? 64 : 24)
          .onChange(of: geo.size) { _, _ in control.viewportChanged() }
        if position == nil || geo.size.height >= 222 {
          Divider().overlay(skin.outline.opacity(0.4))
          hints
        }
      }.background(skin.base)
        .clipShape(RoundedRectangle(cornerRadius: 10))
        .overlay { RoundedRectangle(cornerRadius: 10).strokeBorder(skin.outline.opacity(0.55)) }
    }
    .onAppear {
      control.active = true
      control.viewportChanged()
    }
    .onDisappear { control.active = false }
  }
  private var hints: some View {
    VStack(alignment: .leading, spacing: 4) {
      Label(control.guide.hint, systemImage: "chevron.left.forwardslash.chevron.right")
        .font(.caption).foregroundStyle(skin.muted).lineLimit(2)
      if !control.guide.choices.isEmpty {
        ScrollView(.horizontal) {
          HStack(spacing: 6) {
            ForEach(control.guide.choices, id: \.label) { option in
              Button {
                control.apply(option)
              } label: {
                Text(option.label).font(.system(size: 13, weight: .semibold, design: .monospaced))
                  .padding(.horizontal, 10).frame(minWidth: 38, minHeight: 30)
                  .background(skin.surface, in: RoundedRectangle(cornerRadius: 7))
                  .foregroundStyle(skin.accent)
                  #if os(iOS)
                    .frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
                  #endif
              }.buttonStyle(.plain).help(option.insert)
            }
          }
        }.scrollIndicators(.hidden, axes: .horizontal).fixedSize(horizontal: false, vertical: true)
      }
    }.padding(.horizontal, 10).padding(.vertical, 7).frame(
      maxWidth: .infinity, alignment: .leading
    )
    .background(skin.panel)
  }
}
