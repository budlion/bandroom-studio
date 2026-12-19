import AVFoundation
import SwiftUI

/// The view edits one draft during a pointer gesture and commits once on release.
struct NoteEdit3: View {
  @Environment(\.studioSkin) private var skin
  @EnvironmentObject private var desk: Desk3
  @State private var rangeSheet: BarSelection3?
  let part: Part3, clock: BeatClock3, at: Double
  let apply: (Part3) -> Void
  @State private var grid = 4
  @State private var window = 4.0
  @State private var page: Double?
  @State private var bottom = 55
  @State private var chosen: UUID?
  @State private var ghost: Tone3?
  @State private var drag: DragMode?
  @State private var audition = false
  @State private var preview: Preview3?
  @State private var loadSound: Task<Void, Never>?
  @State private var info = ""
  @State private var drawLength = 2
  @State private var eraser = false
  fileprivate static var grids: [(Int, String)] {
    [
      (1, "1/4"), (2, "1/8"), (3, tr("1/8 三连", "1/8 triplet")), (4, "1/16"),
      (6, tr("1/16 三连", "1/16 triplet")), (8, "1/32"),
      (12, tr("1/32 三连", "1/32 triplet")), (16, "1/64"),
    ]
  }
  private enum DragMode {
    case draw(Tone3)
    case move(Tone3)
    case resize(Tone3)
    case delete(UUID)
    case key(Int)
  }
  private var t: Int { part.instrument }
  private var drum: Bool { t == 3 }
  private var rows: Int { min(drum ? 11 : 9, high[t] - low[t] + 1) }
  private var first: Int { clip(bottom, low[t], max(low[t], high[t] - rows + 1)) }
  private var top: Int { first + rows - 1 }
  private var active: Tone3? {
    guard let chosen else { return nil }
    return part.notes.first { $0.id == chosen }
  }
  private var step: Double { 1 / Double(grid) }
  private var span: Double { min(window, clock.length) }
  private var start: Double {
    let bar = clock.start(of: clock.bar(at))
    let follow = bar + floor(max(0, at - bar) / window) * window
    return clip(page ?? follow, 0, max(0, clock.length - span))
  }
  private var end: Double { start + span }
  private var left: Double { drum ? 57 : 46 }
  var pianoHeight: Double = 164
  private var geometry: PitchGrid3 { PitchGrid3(height: pianoHeight, rows: rows) }
  private var ruler: Double { geometry.ruler }
  private var row: Double { geometry.row }
  private func label(_ n: Int) -> String {
    guard drum else { return pitch(n) }
    return tr(
      ["底鼓", "军鼓", "闭镲", "中嗵鼓", "碎镲", "开镲", "高嗵鼓", "地嗵鼓", "叮叮镲", "鼓边", "踏镲"][n],
      [
        "Kick", "Snare", "Closed", "Mid tom", "Crash", "Open", "Hi tom", "Floor", "Ride", "Rim",
        "Pedal",
      ][n])
  }
  private func center(_ n: Int) {
    bottom = clip(n - rows / 2, low[t], max(low[t], high[t] - rows + 1))
  }
  private func focus() {
    let n =
      part.notes.first { $0.start < end && $0.start + $0.duration > start }?.pitch ?? part.notes
      .first?.pitch ?? 60
    center(n)
  }
  private func reset() {
    chosen = nil
    ghost = nil
    drag = nil
    page = nil
    eraser = false
    focus()
    stop()
  }
  private func pin(_ n: Tone3) {
    if n.pitch < first || n.pitch > top { center(n.pitch) }
    if n.start < start || n.start >= end { page = n.start }
  }
  private func commit(_ n: Tone3, _ listen: Bool = false) {
    var p = part
    if let i = p.notes.firstIndex(where: { $0.id == n.id }) {
      if p.notes[i] != n {
        p.notes[i] = n
        apply(p)
      }
    } else {
      guard p.notes.count < 100000 else {
        info = tr("已达音符上限", "Note limit reached.")
        return
      }
      p.notes.append(n)
      apply(p)
    }
    chosen = n.id
    pin(n)
    if listen && audition { sound(n) }
  }
  private func remove(_ id: UUID) {
    var p = part
    p.notes.removeAll { $0.id == id }
    if chosen == id { chosen = nil }
    apply(p)
  }
  private func stop() {
    loadSound?.cancel()
    loadSound = nil
    preview?.stop()
    preview = nil
  }
  private func sound(_ note: Tone3) {
    stop()
    var part = self.part
    part.clips = []
    part.mute = false
    part.solo = false
    part.sidechain = nil
    part.au = nil
    part.curves = [:]
    part.rigCues = []
    var sample = note
    sample.start = 0
    sample.lag = 0
    sample.duration = clip(sample.duration, 0.33, 1)
    part.notes = [sample]
    var score = Opus()
    score.bars = [Bar3(n: 2, d: 4, bpm: 150, endBPM: 150)]
    score.parts = [part]
    loadSound = Task { @MainActor in
      let worker = Task.detached(priority: .userInitiated) {
        try Render3.render(score).wav(rate: 44100, bits: 16)
      }
      do {
        let data = try await withTaskCancellationHandler(
          operation: { try await worker.value }, onCancel: { worker.cancel() })
        try Task.checkCancellation()
        let player = Preview3()
        preview = player
        player.run(data) { err in
          if let err {
            info = err
            stop()
          }
        }
      } catch { if !Task.isCancelled { info = error.localizedDescription } }
    }
  }

  var body: some View {
    Group {
      if t == 4 {
        Label(
          tr("录音轨请在波形编辑器里剪辑。", "Use the waveform editor for audio tracks."), systemImage: "waveform"
        ).foregroundStyle(skin.accent).frame(
          maxWidth: .infinity, minHeight: 140)
      } else {
        VStack(alignment: .leading, spacing: 5) {
          toolbar
          piano
          if let n = active {
            inspector(n).settle3(n.id, .selection)
          } else {
            ScrollView(.horizontal) {
              Text(
                tr(
                  "点空格写音 · 横拖定长 · 拖音符移调 · 拖右端改时值 · 点左侧琴键试听",
                  "Tap to add · Drag to set length or move · Drag the right edge to resize · Tap a key to preview"
                )
              ).font(.caption).foregroundStyle(skin.accent)
            }.scrollIndicators(.hidden, axes: .horizontal).frame(height: 32)
          }
        }
      }
    }.onAppear { reset() }.onChange(of: part.id) { _, _ in reset() }
      .onChange(of: start) { _, _ in if page == nil { focus() } }
      .onDisappear { stop() }
      .sheet(item: $rangeSheet) { selection in
        BarEditor3(desk: desk, selection: selection)
      }
      .alert(
        tr("音符编辑", "Note editor"),
        isPresented: Binding(get: { !info.isEmpty }, set: { if !$0 { info = "" } })
      ) {
        Button(tr("知道了", "OK")) { info = "" }
      } message: {
        Text(tr(info))
      }
  }
  private var toolbar: some View {
    ScrollView(.horizontal) {
      HStack(spacing: 5) {
        pad("", "chevron.left", false, 30) {
          page = max(0, start - span)
          focus()
        }.disabled(start == 0)
        pad(tr("第 \(clock.bar(start)+1) 小节", "Bar \(clock.bar(start)+1)"), "scope", page == nil, 30)
        {
          page = nil
          focus()
        }
        pad("", "chevron.right", false, 30) {
          page = min(end, clock.length - span)
          focus()
        }.disabled(end >= clock.length)
        pad(tr("小节编辑", "Bar edits"), "square.stack", false, 30) {
          stop()
          desk.stop()
          rangeSheet = BarSelection3(id: desk.revision, score: desk.score,
            bar: clock.bar(start), track: desk.index, grid: grid)
        }
        Menu {
          ForEach(Self.grids.indices, id: \.self) { i in
            Button(Self.grids[i].1) { grid = Self.grids[i].0 }
          }
        } label: {
          face(Self.grids.first { $0.0 == grid }?.1 ?? tr("网格", "Grid"), "grid", true, 30)
        }.menuStyle(StudioMenuStyle3()).fixedSize()
        if !drum {
          pad("", "arrow.down", false, 30) { center(first + rows / 2 - 6) }.disabled(
            first == low[t])
          pad("", "arrow.up", false, 30) { center(first + rows / 2 + 6) }.disabled(top == high[t])
        }
        pad("", "minus.magnifyingglass", false, 30) {
          page = start
          window = min(16, window * 2)
        }.disabled(window >= 16)
        pad("", "plus.magnifyingglass", false, 30) {
          page = start
          window = max(1, window / 2)
        }.disabled(window <= 1)
        Menu {
          ForEach([1, 2, 3, 4, 6, 8, 12, 16], id: \.self) { k in
            Button(tr("\(k) 格", k == 1 ? "1 step" : "\(k) steps")) { drawLength = k }
          }
        } label: {
          face(tr("写入 \(drawLength) 格", "Draw · \(drawLength)"), "pencil", false, 30)
        }.menuStyle(StudioMenuStyle3()).fixedSize()
        pad(tr("擦除", "Erase"), "eraser", eraser, 30) { eraser.toggle() }
        pad(tr("试听", "Preview"), "speaker.wave.2", audition, 30) {
          audition.toggle()
          if !audition { stop() }
        }
      }
    }.scrollIndicators(.hidden, axes: .horizontal)
  }
  private func inspector(_ n: Tone3) -> some View {
    ScrollView(.horizontal) {
      HStack(spacing: 6) {
        pad("", "trash", false, 30) { remove(n.id) }
        pad(label(n.pitch), "speaker.wave.2", true, 30) { sound(n) }
        pair(tr("移调", "Pitch")) { j in
          var a = n
          a.pitch = clip(n.pitch + j, low[t], high[t])
          commit(a, true)
        }
        pair(String(format: tr("位置 %.3f", "Start %.3f"), n.start)) { j in
          var a = n
          a.start = clip(n.start + Double(j) * step, 0, max(0, clock.length - n.duration))
          commit(a)
        }
        pair(String(format: tr("时长 %.3f", "Length %.3f"), n.duration)) { j in
          var a = n
          a.duration = min(
            clock.length - n.start,
            max(1.0 / 3840, min(step, n.duration), n.duration + Double(j) * step))
          commit(a)
        }
        NoteFader3(title: tr("力度", "Velocity"), value: Double(n.velocity), range: 1...127, step: 1)
        { v in
          var a = n
          a.velocity = Int(v.rounded())
          commit(a, true)
        }
        Menu {
          ForEach(Tone3.styles.indices, id: \.self) { i in
            Button(tr(Tone3.names[i])) {
              var a = n
              a.style = Tone3.styles[i]
              commit(a, true)
            }
          }
        } label: {
          face(tr(Tone3.names[Tone3.styles.firstIndex(of: n.style) ?? 0]), "music.note", false, 30)
        }.menuStyle(StudioMenuStyle3()).fixedSize()
        NoteFader3(title: tr("弯音", "Bend"), value: n.bend, range: (-24)...24, step: 0.1) { v in
          var a = n
          a.bend = v
          if abs(v) > 0.001 && a.style == "normal" { a.style = "bend" }
          commit(a, true)
        }
        NoteFader3(title: tr("延迟 ms", "Lag ms"), value: n.lag * 1000, range: 0...300, step: 1) {
          v in
          var a = n
          a.lag = v / 1000
          commit(a)
        }
        pad(tr("复制", "Copy"), "plus.square.on.square", false, 30) {
          var a = n
          a.id = UUID()
          a.start = n.start + n.duration
          guard a.start + 1.0 / 3840 <= clock.length else {
            info = tr("工程末端没有空间", "No space left at the end of the project.")
            return
          }
          a.duration = min(n.duration, clock.length - a.start)
          commit(a, true)
        }
        pad(tr("量化", "Quantize"), "grid", false, 30) {
          var a = n
          a.start = snap(n.start, nearest: true)
          a.duration = min(clock.length - a.start, max(step, (n.duration / step).rounded() * step))
          commit(a)
        }
      }
    }.scrollIndicators(.hidden, axes: .horizontal)
  }
  private func pair(_ label: String, _ action: @escaping (Int) -> Void) -> some View {
    HStack(spacing: 3) {
      pad("", "minus", false, 28) { action(-1) }
      Text(label).font(.system(size: 11, design: .monospaced)).foregroundStyle(skin.accent)
      pad("", "plus", false, 28) { action(1) }
    }
  }
  private func snap(_ beat: Double, nearest: Bool = false) -> Double {
    let offset = clock.start(of: clock.bar(beat))
    let relative = max(0, (beat - offset) / step)
    let ticks = nearest ? relative.rounded() : floor(relative + 0.0000001)
    return clip(offset + ticks * step, 0, max(0, clock.length - min(step, clock.length - offset)))
  }
  private func gesture(_ g: DragGesture.Value, _ width: Double, _ finish: Bool) {
    guard width > left else { return }
    let unit = (width - left) / span
    func beat(_ p: CGPoint) -> Double { clip(start + (p.x - left) / unit, 0, clock.length) }
    func key(_ p: CGPoint) -> Int { geometry.pitch(y: p.y, top: top) }
    if drag == nil {
      let p = g.startLocation
      let position = beat(p)
      let n = key(p)
      guard p.y >= ruler else { return }
      if p.x < left {
        drag = .key(n)
      } else if let old = part.notes.last(where: {
        $0.pitch == n && position >= $0.start && position < $0.start + max($0.duration, 4 / unit)
      }) {
        chosen = old.id
        let edge = (old.start + old.duration - position) * unit
        if eraser {
          drag = .delete(old.id)
        } else if edge < min(9, old.duration * unit * 0.28) {
          drag = .resize(old)
        } else {
          drag = .move(old)
        }
      } else if !eraser {
        let q = snap(position)
        drag = .draw(
          Tone3(pitch: n, start: q, duration: min(clock.length - q, step * Double(drawLength))))
      }
    }
    guard let drag else { return }
    let dx = g.translation.width
    let dy = g.translation.height
    let moved = abs(dx) > 3 || abs(dy) > 3
    switch drag {
    case .key(let n):
      if finish { sound(Tone3(pitch: n, start: 0, duration: 0.6)) }
    case .delete(let id):
      if finish { remove(id) }
    case .draw(var n):
      if abs(dx) > 3 {
        let target = snap(beat(g.location))
        let right = max(target, n.start) + step
        n.start = min(target, n.start)
        n.duration = min(clock.length, right) - n.start
      }
      ghost = n
    case .move(var n):
      if moved {
        let delta = (dx / unit / step).rounded() * step
        n.start = clip(n.start + delta, 0, max(0, clock.length - n.duration))
        n.pitch = clip(n.pitch - Int((dy / row).rounded()), low[t], high[t])
      }
      ghost = n
    case .resize(var n):
      if moved {
        n.duration = min(
          clock.length - n.start, max(step, n.duration + (dx / unit / step).rounded() * step))
      }
      ghost = n
    }
    if finish {
      if let ghost { commit(ghost, true) }
      self.drag = nil
      ghost = nil
    }
  }

  private var piano: some View {
    let style = skin
    let beatLabel = tr("拍", "Beat")
    let accent = style.accent
    let classic = style == .classic
    let candy = style.isCandy
    let keys = (0..<12).map(CandyScale.color)
    let lightTheme = style.isLight
    let gridColor = style.grid
    let labelColor = style.text
    let selectedLabel = style.onAccent
    let darkKey = classic ? rgb(0x292622) : (lightTheme ? style.text : style.base)
    let lightKey = classic ? rgb(0xeee6d6) : (lightTheme ? Color.white : style.muted)
    let darkRow = classic ? rgb(0x1d2023) : (lightTheme ? style.surface : style.panel)
    let lightRow = classic ? rgb(0x2a2e31) : (lightTheme ? Color.white : style.surface)
    let noteColor = classic ? rgb(0x76d4be) : style.track(3)
    return GeometryReader { geo in
      Canvas { c, size in
        guard size.width > left else { return }
        let px = (size.width - left) / span
        func pos(_ q: Double) -> Double { left + (q - start) * px }
        func rect(_ x: Double, _ y: Double, _ w: Double, _ h: Double, _ color: Color) {
          c.fill(Path(CGRect(x: x, y: y, width: w, height: h)), with: .color(color))
        }
        func caption(_ text: String, _ x: Double, _ y: Double, _ color: Color) {
          c.draw(
            Text(text).font(.system(size: 10, weight: .medium, design: .monospaced))
              .foregroundStyle(color), at: CGPoint(x: x, y: y))
        }
        for k in first...top {
          let y = ruler + Double(top - k) * row
          let dark = drum ? k % 2 == 0 : black(k)
          let light = candy ? keys[k % 12] : lightKey
          rect(0, y, left - 1, row - 0.7, dark ? darkKey : light)
          if candy && dark { rect(0, y, 4, row - 0.7, light) }
          rect(left, y, size.width - left, row - 0.7, dark ? darkRow : lightRow)
          caption(label(k), left / 2, y + row / 2, dark ? .white : ink)
        }
        caption(beatLabel, left / 2, ruler / 2, accent)
        var previous = -100.0
        for j in clock.bar(start)...clock.bar(end) {
          let base = clock.start(of: j)
          let bar = clock.bars[j]
          let lo = max(0, Int(floor((start - base) / step)))
          let hi = Int(ceil((min(end, base + bar.beats) - base) / step))
          guard hi >= lo else { continue }
          for k in lo...hi {
            let beat = base + Double(k) * step
            guard beat >= start, beat < end, beat < base + bar.beats else { continue }
            let x = pos(beat)
            let strong = k % grid == 0
            let tint: Color =
              k == 0 ? accent.opacity(0.85) : gridColor.opacity(strong ? 0.30 : 0.10)
            rect(x, ruler, strong ? 1.2 : 0.6, size.height - ruler, tint)
            if strong && x - previous >= 26 {
              caption("\(j+1).\(k/grid+1)", x + 13, ruler / 2, k == 0 ? accent : labelColor)
              previous = x
            }
          }
        }
        func draw(_ n: Tone3, _ on: Bool) {
          guard n.start < end, n.start + n.duration > start, (first...top).contains(n.pitch) else {
            return
          }
          let x = max(left, pos(n.start))
          let r = min(size.width, pos(n.start + n.duration))
          let w = max(3, r - x - 1)
          let y = ruler + Double(top - n.pitch) * row + 1
          let rect = CGRect(x: x, y: y, width: w, height: row - 2)
          let shape = Path(roundedRect: rect, cornerRadius: candy ? 6 : 2)
          let baseTint = candy ? keys[n.pitch % 12] : noteColor
          let opacity =
            candy
            ? 0.68 + Double(n.velocity) * 0.0025 : 0.40 + Double(n.velocity) * 0.0046
          let strength = lightTheme ? 0.16 + Double(n.velocity) * 0.0014 : opacity
          let color = on ? accent : baseTint.opacity(strength)
          let lettering = lightTheme ? (on ? selectedLabel : labelColor) : ink
          c.fill(shape, with: .color(color))
          if on {
            c.stroke(shape, with: .color(labelColor), lineWidth: candy ? 2 : 1)
          } else if lightTheme {
            c.stroke(shape, with: .color(baseTint), lineWidth: 0.85)
          }
          if w > 29 { caption(label(n.pitch), x + 15, y + row / 2 - 1, lettering) }
          if w >= 12 {
            c.fill(
              Path(CGRect(x: x + w - 4, y: y + 2, width: 1.6, height: row - 6)),
              with: .color(lettering.opacity(0.56)))
          }
        }
        for n in part.notes where n.id != chosen && n.id != ghost?.id { draw(n, false) }
        if let n = active, n.id != ghost?.id { draw(n, true) }
        if let n = ghost { draw(n, true) }
        if at >= start && at <= end {
          rect(pos(at), 0, 1.6, size.height, lightTheme ? rgb(0xac4316) : rgb(0xff956b))
        }
      }.background(style.base).contentShape(Rectangle()).clipped()
        .gesture(
          DragGesture(minimumDistance: 0).onChanged { gesture($0, geo.size.width, false) }.onEnded {
            gesture($0, geo.size.width, true)
          })
    }.frame(height: pianoHeight)
  }
}
private struct BarSelection3: Identifiable {
  let id: UUID
  let score: Opus
  let bar: Int, track: Int, grid: Int
}

private struct BarEditor3: View {
  private enum Mode { case quantize, repeatBars, key }
  private struct Proposal {
    let score: Opus
    let summary: String
  }
  @Environment(\.dismiss) private var dismiss
  @ObservedObject var desk: Desk3
  let selection: BarSelection3
  @State private var mode = Mode.quantize
  @State private var first = 0
  @State private var requested = 1
  @State private var destination = 0
  @State private var copies = 1
  @State private var grid = 4
  @State private var tracks = Set<Int>()
  @State private var declare = false
  @State private var minor = false
  @State private var fifths = 0
  @State private var proposal: Proposal?
  @State private var warning = ""
  private var score: Opus { selection.score }
  private var count: Int { min(requested, score.bars.count - first) }
  private var instruments: [Int] {
    score.parts.indices.filter { score.parts[$0].instrument != 4 }
  }
  private var stale: Bool { selection.id != desk.revision }

  var body: some View {
    VStack(spacing: 12) {
      Text(tr("小节编辑", "Bar edits")).font(.headline)
      Picker(tr("操作", "Operation"), selection: $mode) {
        Text(tr("量化起音", "Quantize")).tag(Mode.quantize)
        Text(tr("重复乐句", "Repeat")).tag(Mode.repeatBars)
        Text(tr("调号", "Key")).tag(Mode.key)
      }.labelsHidden().pickerStyle(.segmented)
      Form {
        Section {
          Stepper(tr("起始小节  \(first+1)", "Start bar  \(first+1)"), value: $first,
            in: 0...(score.bars.count - 1))
          if mode == .key { keyControls } else { phraseControls }
        }
        if mode != .key {
          Section {
            Button(tr("全选乐器轨", "Select all instrument tracks")) { tracks = Set(instruments) }
            ForEach(instruments, id: \.self) { i in
              Toggle("\(i+1)  " + tr(score.parts[i].name), isOn: Binding(
                get: { tracks.contains(i) },
                set: { active in
                  if active { tracks.insert(i) } else { tracks.remove(i) }
                }))
            }
          }
        }
      }.formStyle(.grouped)
      if stale {
        Text(tr("工程已更新，请重新打开小节编辑。", "The project changed. Reopen Bar edits."))
      } else if !warning.isEmpty {
        Text(warning).font(.callout).foregroundStyle(.orange)
      }
      HStack {
        Button(tr("取消", "Cancel")) { dismiss() }.keyboardShortcut(.cancelAction)
        Spacer()
        Button(tr("检查改动", "Review changes")) { review() }
          .disabled(stale || (mode != .key && tracks.isEmpty)).buttonStyle(.borderedProminent)
      }
    }.padding()
    #if os(macOS)
      .frame(width: 440, height: 540)
    #endif
    .onAppear {
      first = selection.bar
      grid = selection.grid
      tracks = [selection.track]
      loadKey()
      suggestDestination()
    }
    .onChange(of: first) { _, _ in
      loadKey()
      suggestDestination()
    }
    .onChange(of: requested) { _, _ in suggestDestination() }
    .onChange(of: mode) { _, _ in warning = "" }
    .alert(
      tr("确认改动", "Review changes"),
      isPresented: Binding(get: { proposal != nil }, set: { if !$0 { proposal = nil } }),
      presenting: proposal
    ) { draft in
      Button(tr("应用", "Apply")) {
        guard !stale else { return }
        desk.install(draft.score)
        dismiss()
      }
      Button(tr("返回", "Back"), role: .cancel) {}
    } message: { draft in
      Text(draft.summary)
    }
  }
  private func suggestDestination() {
    destination = first + count <= score.bars.count - count ? first + count : max(0, first - count)
  }
  @ViewBuilder private var phraseControls: some View {
    Stepper(tr("小节数  \(count)", "Bar count  \(count)"),
      value: Binding(get: { count }, set: { requested = $0 }), in: 1...(score.bars.count - first))
    if mode == .quantize {
      Picker(tr("网格", "Grid"), selection: $grid) {
        ForEach(NoteEdit3.grids, id: \.0) { pair in Text(pair.1).tag(pair.0) }
      }
      Text(tr("仅移动起音，保留时值、力度和演奏延迟。",
        "Move note starts only. Keep length, velocity and timing offsets.")).font(.caption)
    } else {
      Stepper(tr("目标小节  \(destination+1)", "Destination bar  \(destination+1)"),
        value: $destination, in: 0...(score.bars.count - 1))
      Stepper(tr("副本数  \(copies)", "Copies  \(copies)"), value: $copies, in: 1...score.bars.count)
      Text(tr("每段须与原段等长，不覆盖已有音符。",
        "Each copy must fit an equal beat span. Existing notes stay in place.")).font(.caption)
    }
    Text(tr("跳过跨选区边界的长音。录音、自动化与效果场景保持原样。",
      "Skip notes that cross the selection edges. Keep audio, automation and effect scenes."))
      .font(.caption).foregroundStyle(.secondary)
  }
  private func loadKey() {
    let key = score.bars[first].keySignature
    declare = key != nil
    fifths = key?.fifths ?? 0
    minor = key?.mode == "minor"
  }
  private func tonic(_ fifths: Int) -> String {
    let major = ["C♭","G♭","D♭","A♭","E♭","B♭","F","C","G","D","A","E","B","F♯","C♯"]
    let minors = ["A♭","E♭","B♭","F","C","G","D","A","E","B","F♯","C♯","G♯","D♯","A♯"]
    return (minor ? minors : major)[fifths + 7]
  }
  @ViewBuilder private var keyControls: some View {
    Toggle(tr("在本小节声明调号", "Declare a key at this bar"), isOn: $declare)
    if declare {
      Picker(tr("调式", "Mode"), selection: $minor) {
        Text(tr("大调", "Major")).tag(false)
        Text(tr("小调", "Minor")).tag(true)
      }
      Picker(tr("主音", "Tonic"), selection: $fifths) {
        ForEach(-7...7, id: \.self) { i in
          Text(tonic(i) + (i == 0 ? "" : "  \(abs(i))" + (i < 0 ? "♭" : "♯"))).tag(i)
        }
      }
    }
    Text(tr("调号适用于全曲所有声部，直到下一次转调。关闭会沿用前一调号。不会改变音高。",
      "Applies to all parts until the next key change. Turn off to inherit the previous key. Pitches stay unchanged."))
      .font(.caption).foregroundStyle(.secondary)
  }
  private func review() {
    warning = ""
    var draft = score
    let summary: String
    if mode == .key {
      draft.bars[first].keySignature = declare
        ? KeySignature3(fifths: fifths, mode: minor ? "minor" : "major") : nil
      let value = declare
        ? tonic(fifths) + (minor ? tr(" 小调", " minor") : tr(" 大调", " major"))
        : tr("沿用前一调号", "Inherit previous key")
      summary = tr("第 \(first+1) 小节 · \(value)", "Bar \(first+1) · \(value)")
    } else {
      let action: PhraseEdit3 = mode == .quantize
        ? .quantize(grid: grid) : .repeatBars(destination: destination, copies: copies)
      do {
        let n = try draft.editBars(tracks: tracks.sorted(), firstBar: first, count: count, edit: action)
        summary = mode == .quantize
          ? tr("第 \(first+1)–\(first+count) 小节，移动 \(n) 个起音。",
            "Move \(n) starts in bars \(first+1)–\(first+count).")
          : tr("在第 \(destination+1)–\(destination+copies*count) 小节新增 \(n) 个音符。",
            "Add \(n) notes in bars \(destination+1)–\(destination+copies*count).")
      } catch PhraseError3.collision(let track, let key, let beat) {
        let bar = score.clock.bar(beat) + 1
        warning = tr("轨道 \(track+1) 第 \(bar) 小节的同音 \(key) 会重叠。",
          "Overlapping pitch \(key) on track \(track+1) in bar \(bar).")
        return
      } catch PhraseError3.outside {
        warning = tr("量化将超出选区，请调整网格或范围。", "A note would leave the selection. Adjust the grid or range.")
        return
      } catch PhraseError3.length {
        warning = tr("目标区间与原段拍数不同。", "The target has a different beat count.")
        return
      } catch PhraseError3.limit {
        warning = tr("已达音符上限。", "Note limit reached.")
        return
      } catch {
        warning = tr("请在工程内选择与原段分开的目标区间。", "Choose a separate destination within the project.")
        return
      }
    }
    guard draft != score else {
      warning = tr("没有需要改动的内容。", "No changes to apply.")
      return
    }
    proposal = Proposal(score: draft, summary: summary)
  }
}

private struct NoteFader3: View {
  @Environment(\.studioSkin) private var skin
  let title: String, value: Double, range: ClosedRange<Double>, step: Double,
    commit: (Double) -> Void
  @State private var next: Double?
  var body: some View {
    HStack(spacing: 4) {
      Text(title + " " + String(format: step == 1 ? "%.0f" : "%.1f", next ?? value))
        .font(.system(size: 11, design: .monospaced)).foregroundStyle(skin.accent)
      Slider(
        value: Binding(get: { next ?? value }, set: { next = $0 }), in: range, step: step,
        onEditingChanged: { editing in
          if !editing, let v = next {
            next = nil
            commit(v)
          }
        }
      ).tint(skin.accent).frame(width: 130)
    }
  }
}
