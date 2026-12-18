import AVFoundation
import SwiftUI

/// The view edits one draft during a pointer gesture and commits once on release.
struct NoteEdit3: View {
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
  private static let grids = [
    (1, "1/4"), (2, "1/8"), (3, "1/8 三连"), (4, "1/16"), (6, "1/16 三连"), (8, "1/32"),
    (12, "1/32 三连"), (16, "1/64"),
  ]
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
  private let ruler = 19.0
  private var row: Double { (164 - ruler) / Double(max(1, rows)) }
  private func label(_ n: Int) -> String {
    drum ? ["底鼓", "军鼓", "闭镲", "中嗵鼓", "碎镲", "开镲", "高嗵鼓", "地嗵鼓", "叮叮镲", "鼓边", "踏镲"][n] : pitch(n)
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
        info = "已达音符上限"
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
        Label("录音轨请在波形编辑器里剪辑。", systemImage: "waveform").foregroundStyle(gold).frame(
          maxWidth: .infinity, minHeight: 140)
      } else {
        VStack(alignment: .leading, spacing: 5) {
          toolbar
          piano
          if let n = active {
            inspector(n)
          } else {
            ScrollView(.horizontal, showsIndicators: false) {
              Text("点空格写音 · 横拖定长 · 拖音符移调 · 拖右端改时值 · 点左侧琴键试听").font(.caption).foregroundStyle(gold)
            }.frame(height: 32)
          }
        }
      }
    }.onAppear { reset() }.onChange(of: part.id) { _, _ in reset() }
      .onChange(of: start) { _, _ in if page == nil { focus() } }
      .onDisappear { stop() }
      .alert("音符编辑", isPresented: Binding(get: { !info.isEmpty }, set: { if !$0 { info = "" } })) {
        Button("知道了") { info = "" }
      } message: {
        Text(info)
      }
  }
  private var toolbar: some View {
    ScrollView(.horizontal, showsIndicators: false) {
      HStack(spacing: 5) {
        pad("", "chevron.left", false, 30) {
          page = max(0, start - span)
          focus()
        }.disabled(start == 0)
        pad("第 \(clock.bar(start)+1) 小节", "scope", page == nil, 30) {
          page = nil
          focus()
        }
        pad("", "chevron.right", false, 30) {
          page = min(end, clock.length - span)
          focus()
        }.disabled(end >= clock.length)
        Menu {
          ForEach(Self.grids.indices, id: \.self) { i in
            Button(Self.grids[i].1) { grid = Self.grids[i].0 }
          }
        } label: {
          face(Self.grids.first { $0.0 == grid }?.1 ?? "网格", "grid", true, 30)
        }.menuStyle(.borderlessButton).fixedSize()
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
          ForEach([1, 2, 3, 4, 6, 8, 12, 16], id: \.self) { k in Button("\(k) 格") { drawLength = k }
          }
        } label: {
          face("写入 \(drawLength) 格", "pencil", false, 30)
        }.menuStyle(.borderlessButton).fixedSize()
        pad("擦除", "eraser", eraser, 30) { eraser.toggle() }
        pad("试听", "speaker.wave.2", audition, 30) {
          audition.toggle()
          if !audition { stop() }
        }
      }
    }
  }
  private func inspector(_ n: Tone3) -> some View {
    ScrollView(.horizontal, showsIndicators: false) {
      HStack(spacing: 6) {
        pad("", "trash", false, 30) { remove(n.id) }
        pad(label(n.pitch), "speaker.wave.2", true, 30) { sound(n) }
        pair("移调") { j in
          var a = n
          a.pitch = clip(n.pitch + j, low[t], high[t])
          commit(a, true)
        }
        pair(String(format: "位置 %.3f", n.start)) { j in
          var a = n
          a.start = clip(n.start + Double(j) * step, 0, max(0, clock.length - n.duration))
          commit(a)
        }
        pair(String(format: "时长 %.3f", n.duration)) { j in
          var a = n
          a.duration = min(
            clock.length - n.start,
            max(1.0 / 3840, min(step, n.duration), n.duration + Double(j) * step))
          commit(a)
        }
        NoteFader3(title: "力度", value: Double(n.velocity), range: 1...127, step: 1) { v in
          var a = n
          a.velocity = Int(v.rounded())
          commit(a, true)
        }
        Menu {
          ForEach(Tone3.styles.indices, id: \.self) { i in
            Button(Tone3.names[i]) {
              var a = n
              a.style = Tone3.styles[i]
              commit(a, true)
            }
          }
        } label: {
          face(Tone3.names[Tone3.styles.firstIndex(of: n.style) ?? 0], "music.note", false, 30)
        }.menuStyle(.borderlessButton).fixedSize()
        NoteFader3(title: "弯音", value: n.bend, range: (-24)...24, step: 0.1) { v in
          var a = n
          a.bend = v
          if abs(v) > 0.001 && a.style == "normal" { a.style = "bend" }
          commit(a, true)
        }
        NoteFader3(title: "延迟 ms", value: n.lag * 1000, range: 0...300, step: 1) { v in
          var a = n
          a.lag = v / 1000
          commit(a)
        }
        pad("复制", "plus.square.on.square", false, 30) {
          var a = n
          a.id = UUID()
          a.start = n.start + n.duration
          guard a.start + 1.0 / 3840 <= clock.length else {
            info = "工程末端没有空间"
            return
          }
          a.duration = min(n.duration, clock.length - a.start)
          commit(a, true)
        }
        pad("量化", "grid", false, 30) {
          var a = n
          a.start = snap(n.start, nearest: true)
          a.duration = min(clock.length - a.start, max(step, (n.duration / step).rounded() * step))
          commit(a)
        }
      }
    }
  }
  private func pair(_ label: String, _ action: @escaping (Int) -> Void) -> some View {
    HStack(spacing: 3) {
      pad("", "minus", false, 28) { action(-1) }
      Text(label).font(.system(size: 11, design: .monospaced)).foregroundStyle(gold)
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
    func key(_ p: CGPoint) -> Int { clip(top - Int(floor((p.y - ruler) / row)), first, top) }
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
    GeometryReader { geo in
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
              .foregroundColor(color), at: CGPoint(x: x, y: y))
        }
        for k in first...top {
          let y = ruler + Double(top - k) * row
          let dark = drum ? k % 2 == 0 : black(k)
          rect(0, y, left - 1, row - 0.7, dark ? rgb(0x292622) : rgb(0xeee6d6))
          rect(left, y, size.width - left, row - 0.7, dark ? rgb(0x1d2023) : rgb(0x2a2e31))
          caption(label(k), left / 2, y + row / 2, dark ? .white : ink)
        }
        caption("拍", left / 2, ruler / 2, gold)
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
              k == 0 ? gold.opacity(0.85) : Color.white.opacity(strong ? 0.30 : 0.10)
            rect(x, ruler, strong ? 1.2 : 0.6, size.height - ruler, tint)
            if strong && x - previous >= 26 {
              caption("\(j+1).\(k/grid+1)", x + 13, ruler / 2, k == 0 ? gold : .white)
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
          let shape = Path(roundedRect: rect, cornerRadius: 2)
          let color = on ? gold : rgb(0x76d4be).opacity(0.40 + Double(n.velocity) * 0.0046)
          c.fill(shape, with: .color(color))
          if on { c.stroke(shape, with: .color(.white), lineWidth: 1) }
          if w > 29 { caption(label(n.pitch), x + 15, y + row / 2 - 1, ink) }
          if w >= 12 {
            c.fill(
              Path(CGRect(x: x + w - 4, y: y + 2, width: 1.6, height: row - 6)),
              with: .color(ink.opacity(0.56)))
          }
        }
        for n in part.notes where n.id != chosen && n.id != ghost?.id { draw(n, false) }
        if let n = active, n.id != ghost?.id { draw(n, true) }
        if let n = ghost { draw(n, true) }
        if at >= start && at <= end { rect(pos(at), 0, 1.6, size.height, rgb(0xff956b)) }
      }.background(ink).contentShape(Rectangle()).clipped()
        .gesture(
          DragGesture(minimumDistance: 0).onChanged { gesture($0, geo.size.width, false) }.onEnded {
            gesture($0, geo.size.width, true)
          })
    }.frame(height: 164)
  }
}
private struct NoteFader3: View {
  let title: String, value: Double, range: ClosedRange<Double>, step: Double,
    commit: (Double) -> Void
  @State private var next: Double?
  var body: some View {
    HStack(spacing: 4) {
      Text(title + " " + String(format: step == 1 ? "%.0f" : "%.1f", next ?? value))
        .font(.system(size: 11, design: .monospaced)).foregroundStyle(gold)
      Slider(
        value: Binding(get: { next ?? value }, set: { next = $0 }), in: range, step: step,
        onEditingChanged: { editing in
          if !editing, let v = next {
            next = nil
            commit(v)
          }
        }
      ).tint(gold).frame(width: 130)
    }
  }
}
