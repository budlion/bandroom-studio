import SwiftUI

/// Edit a copy of a lane while dragging. The host receives exactly one
/// completed edit, so its undo history is independent of gesture frequency.
struct Automation3: View {
  @Environment(\.studioSkin) private var skin
  let part: Part3
  let clock: BeatClock3
  let at: Double
  let apply: (Part3) -> Void

  @State private var lane = 0
  @State private var zoom = 0
  @State private var shape = "linear"
  @State private var selected: Double?
  @State private var drawing = false
  @State private var snap = false
  @State private var edit: Stroke?
  @State private var confirmClear = false

  init(part: Part3, clock: BeatClock3, at: Double, apply: @escaping (Part3) -> Void) {
    self.part = part
    self.clock = clock
    self.at = at
    self.apply = apply
  }

  private struct Stroke {
    var points: [Knot3]
    var index: Int?
    var window: ClosedRange<Double>
    var last: Double?
  }

  private var key: String { Part3.channels[lane] }
  private var points: [Knot3] { edit?.points ?? part.curves[key] ?? [] }
  private var range: ClosedRange<Double> { Part3.range(key) }
  private var active: Knot3? {
    guard let selected else { return nil }
    return points.first { $0.beat == selected }
  }
  private var style: String { active?.shape ?? shape }
  private var window: ClosedRange<Double> {
    if let edit { return edit.window }
    guard zoom > 0, zoom < clock.bars.count else { return 0...max(0.001, clock.length) }
    let start = clip(clock.bar(at) - (zoom - 1) / 2, 0, clock.bars.count - zoom)
    return clock.beats[start]...clock.beats[start + zoom]
  }
  private var zoomName: String {
    zoom == 0 ? tr("全曲", "All") : tr("\(zoom) 小节", zoom == 1 ? "1 bar" : "\(zoom) bars")
  }
  private let shapes = ["linear", "smooth", "hold"]
  private var shapeNames: [String] { [tr("线性", "Linear"), tr("平滑", "Smooth"), tr("保持", "Hold")] }
  private var readout: String {
    let q = active?.beat ?? at
    let v = active?.value ?? part.value(key, at: q)
    let bar = clock.bar(q)
    let pos = String(format: "%d·%.2f", bar + 1, 1 + q - clock.start(of: bar))
    return pos + "  " + label(v)
  }
  private func label(_ v: Double) -> String {
    if key == "pan" {
      if abs(v) < 0.005 { return "C" }
      return (v < 0 ? "L" : "R") + String(Int((abs(v) * 100).rounded()))
    }
    if key == "pitch" { return String(format: "%+.1f", v) }
    return String(format: "%.0f%%", v * 100)
  }

  var body: some View {
    GeometryReader { geometry in
      let compact = geometry.size.width < 680
      VStack(spacing: 7) {
        header(compact)
        GeometryReader { graph in
          let plot = Plot(graph.size, window, range)
          Canvas { context, _ in paint(&context, plot) }
            .background(skin.base)
            .clipShape(RoundedRectangle(cornerRadius: 6))
            .contentShape(Rectangle())
            .gesture(gesture(plot))
            .accessibilityLabel(Text(tr(Part3.channelNames[lane]) + tr("自动化", " automation")))
            .accessibilityValue(Text(readout))
            .settle3(lane, travel: 0)
        }
        footer(compact)
      }
      .padding(9)
      .frame(width: geometry.size.width, height: 275)
      .background(
        skin == .classic ? rgb(0x25211f) : skin.surface,
        in: RoundedRectangle(cornerRadius: skin.isCandy ? 15 : 9)
      )
      .overlay {
        RoundedRectangle(cornerRadius: skin.isCandy ? 15 : 9)
          .strokeBorder(skin.accent.opacity(0.18))
      }
    }
    .frame(height: 275)
    .onChange(of: part.id) { _, _ in
      selected = nil
      edit = nil
    }
    .onChange(of: lane) { _, _ in
      selected = nil
      edit = nil
      shape = key == "sustain" ? "hold" : "linear"
    }
    .onChange(of: zoom) { _, _ in
      selected = nil
      edit = nil
    }
    .confirmationDialog(
      tr("清空整轨的", "Clear all ") + tr(Part3.channelNames[lane])
        + tr("自动化？", " automation on this track?"), isPresented: $confirmClear,
      titleVisibility: .visible
    ) {
      Button(tr("清空曲线", "Clear curve"), role: .destructive) {
        commit([])
        selected = nil
      }
      Button(tr("取消", "Cancel"), role: .cancel) {}
    }
  }
  @ViewBuilder private func header(_ compact: Bool) -> some View {
    HStack(spacing: 5) {
      Menu {
        ForEach(Part3.channels.indices, id: \.self) { i in
          let count = part.curves[Part3.channels[i]]?.count ?? 0
          Button {
            lane = i
          } label: {
            let title = tr(Part3.channelNames[i]) + (count == 0 ? "" : " · \(count)")
            if i == lane { Label(title, systemImage: "checkmark") } else { Text(title) }
          }
        }
      } label: {
        face(tr(Part3.channelNames[lane]), "chevron.down", true, 30)
      }
      .menuStyle(StudioMenuStyle3()).menuIndicator(.hidden).fixedSize()
      Text(readout).font(.system(size: compact ? 11 : 13, weight: .semibold, design: .monospaced))
        .lineLimit(1).minimumScaleFactor(0.7).foregroundStyle(skin.accent)
      Spacer(minLength: 0)
      if !compact {
        Text(drawing ? tr("拖动画线", "Drag to draw") : tr("点按添加 · 拖动调整", "Tap to add · Drag to move"))
          .font(.caption).foregroundStyle(skin.isLight ? skin.muted : Color.white.opacity(0.64))
          .lineLimit(1)
      }
      Menu {
        Button(tr("全曲", "All")) { zoom = 0 }
        ForEach([8, 4, 2, 1], id: \.self) { length in
          Button(
            tr("跟随光标 · \(length) 小节", length == 1 ? "Follow · 1 bar" : "Follow · \(length) bars")
          ) { zoom = length }
        }
      } label: {
        face(zoomName, "scope", zoom != 0, 30)
      }
      .menuStyle(StudioMenuStyle3()).menuIndicator(.hidden).fixedSize()
    }
  }
  @ViewBuilder private func footer(_ compact: Bool) -> some View {
    HStack(spacing: 5) {
      pad(compact ? "" : tr("画笔", "Draw"), "pencil", drawing, 30) {
        drawing.toggle()
        selected = nil
      }
      .accessibilityLabel(tr("自由绘制", "Freehand drawing"))
      pad(compact ? "" : tr("十六分", "1/16"), "square.grid.3x3", snap, 30) { snap.toggle() }
        .accessibilityLabel(tr("吸附十六分音符", "Snap to sixteenth notes"))
      if compact {
        Menu {
          ForEach(shapes.indices, id: \.self) { i in Button(shapeNames[i]) { setShape(shapes[i]) } }
        } label: {
          face(shapeNames[shapes.firstIndex(of: style) ?? 0], "chevron.down", false, 30)
        }
        .menuStyle(StudioMenuStyle3()).menuIndicator(.hidden).fixedSize()
      } else {
        ForEach(shapes.indices, id: \.self) { i in
          pad(shapeNames[i], "", style == shapes[i], 30) { setShape(shapes[i]) }
        }
      }
      Spacer(minLength: 0)
      Menu {
        Section(
          zoom == 0 ? tr("替换全曲", "Replace entire song") : tr("替换可见区间", "Replace visible range")
        ) {
          Button(tr("渐强", "Crescendo")) { ramp(true) }
          Button(tr("渐弱", "Diminuendo")) { ramp(false) }
          Button(tr("恢复默认值", "Restore default")) { ramp(nil) }
        }
        Button(tr("清空整条曲线", "Clear entire curve"), role: .destructive) { confirmClear = true }
          .disabled(points.isEmpty)
      } label: {
        face(tr("预设", "Presets"), "chevron.down", false, 30)
      }
      .menuStyle(StudioMenuStyle3()).menuIndicator(.hidden).fixedSize()
      pad(compact ? "" : tr("移除", "Remove"), "trash", false, 30) {
        commit(points.filter { $0.beat != selected })
        selected = nil
      }.disabled(active == nil).opacity(active == nil ? 0.45 : 1)
        .accessibilityLabel(tr("移除所选控制点", "Remove selected point"))
    }
  }

  private func commit(_ list: [Knot3]) {
    guard list.count <= 8192, list != (part.curves[key] ?? []) else { return }
    var copy = part
    copy.curves[key] = list.isEmpty ? nil : list
    apply(copy)
  }
  private func setShape(_ value: String) {
    shape = value
    var list = points
    if let i = list.firstIndex(where: { $0.beat == selected }) {
      list[i].shape = value
      commit(list)
    }
  }
  private func ramp(_ rise: Bool?) {
    let w = window
    var list = points.filter { !w.contains($0.beat) }
    let base = part.base(key)
    let peak = key == "volume" ? max(0.8, base) : range.upperBound
    let start = rise == nil ? base : rise == true ? range.lowerBound : peak
    let end = rise == nil ? base : rise == true ? peak : range.lowerBound
    // Guard points preserve automation outside a zoomed-in preset.
    let a = w.lowerBound - 1 / 960.0
    let b = w.upperBound + 1 / 960.0
    for pos in [a, b] where (0...clock.length).contains(pos) {
      if !list.contains(where: { abs($0.beat - pos) < 0.000001 }) {
        let old = points.last(where: { $0.beat <= pos })?.shape ?? "linear"
        list.append(Knot3(beat: pos, value: part.value(key, at: pos), shape: old))
      }
    }
    list.append(Knot3(beat: w.lowerBound, value: start, shape: "smooth"))
    list.append(Knot3(beat: w.upperBound, value: end, shape: "linear"))
    commit(list.sorted { $0.beat < $1.beat })
    selected = w.lowerBound
  }

  private struct Plot {
    let rect: CGRect
    let time: ClosedRange<Double>
    let values: ClosedRange<Double>
    var span: Double { time.upperBound - time.lowerBound }
    var scale: Double { values.upperBound - values.lowerBound }
    init(_ size: CGSize, _ t: ClosedRange<Double>, _ v: ClosedRange<Double>) {
      rect = CGRect(x: 42, y: 24, width: max(1, size.width - 55), height: max(1, size.height - 39))
      time = t
      values = v
    }
    func x(_ q: Double) -> Double { rect.minX + (q - time.lowerBound) / span * rect.width }
    func y(_ v: Double) -> Double { rect.maxY - (v - values.lowerBound) / scale * rect.height }
    func point(_ p: Knot3) -> CGPoint { CGPoint(x: x(p.beat), y: y(p.value)) }
    func beat(_ x: Double, _ snap: Bool) -> Double {
      let q = time.lowerBound + (x - rect.minX) * span / rect.width
      return clip(snap ? (q * 4).rounded() / 4 : q, time.lowerBound, time.upperBound)
    }
    func value(_ y: Double) -> Double {
      clip(
        values.lowerBound + (rect.maxY - y) * scale / rect.height, values.lowerBound,
        values.upperBound)
    }
  }
  private func gesture(_ plot: Plot) -> some Gesture {
    DragGesture(minimumDistance: 0, coordinateSpace: .local).onChanged { drag in
      guard plot.rect.insetBy(dx: -10, dy: -10).contains(drag.startLocation) else { return }
      let q = plot.beat(drag.location.x, snap)
      let v = plot.value(drag.location.y)
      var stroke: Stroke
      if let edit {
        stroke = edit
      } else {
        var closest: Int?
        var distance = 15.0
        let list = points
        for i in list.indices where plot.time.contains(list[i].beat) {
          let p = plot.point(list[i])
          let d = hypot(drag.startLocation.x - p.x, drag.startLocation.y - p.y)
          if d < distance {
            distance = d
            closest = i
          }
        }
        stroke = Stroke(points: list, index: drawing ? nil : closest, window: plot.time)
      }
      if drawing {
        let last = stroke.last ?? q
        let margin = snap ? 0.000001 : 3 * plot.span / plot.rect.width
        // Retain the previous point as the start of the new segment. Ignore
        // subpixel motion and erase only points swept through by the pencil.
        if stroke.last != nil && abs(q - last) < margin && q != last { return }
        stroke.points.removeAll { knot in
          if abs(knot.beat - q) < 0.000001 { return true }
          return knot.beat > min(q, last) && knot.beat < max(q, last)
        }
        guard stroke.points.count < 8192 else { return }
        stroke.points.append(Knot3(beat: q, value: v, shape: shape))
        stroke.points.sort { $0.beat < $1.beat }
        stroke.last = q
        selected = q
      } else if let i = stroke.index {
        if hypot(drag.translation.width, drag.translation.height) > 2 || stroke.last != nil {
          let lo =
            i == 0
            ? plot.time.lowerBound : max(plot.time.lowerBound, stroke.points[i - 1].beat + 0.000001)
          let hi =
            i + 1 == stroke.points.count
            ? plot.time.upperBound : min(plot.time.upperBound, stroke.points[i + 1].beat - 0.000001)
          if hi >= lo { stroke.points[i].beat = clip(q, lo, hi) }
          stroke.points[i].value = v
          stroke.last = q
        }
        selected = stroke.points[i].beat
      } else {
        stroke.points.removeAll { abs($0.beat - q) < 0.000001 }
        guard stroke.points.count < 8192 else { return }
        let i = stroke.points.firstIndex(where: { $0.beat > q }) ?? stroke.points.count
        stroke.points.insert(Knot3(beat: q, value: v, shape: shape), at: i)
        stroke.index = i
        selected = q
      }
      edit = stroke
    }.onEnded { _ in
      if let edit { commit(edit.points) }
      edit = nil
    }
  }

  private func paint(_ context: inout GraphicsContext, _ p: Plot) {
    let box = p.rect
    let data = points
    let accent =
      skin == .classic
      ? rgb([0xf4c376, 0x89c7db, 0xa6d8be, 0xbfa0ea, 0xf4a27c, 0xe798b6, 0xd0d77b][lane])
      : skin.track(lane)
    let fg = skin == .classic ? rgb(0xc8bbb0) : skin.muted
    let dotColor = skin.base
    let cursorColor = skin.text
    let font = Font.system(size: 10, weight: .medium, design: .monospaced)
    func line(_ a: CGPoint, _ b: CGPoint) -> Path {
      var path = Path()
      path.move(to: a)
      path.addLine(to: b)
      return path
    }
    let base = key == "volume" ? 1.0 : range.lowerBound < 0 ? 0 : 0.5
    for value in [range.lowerBound, base, range.upperBound] {
      let y = p.y(value)
      context.stroke(
        line(CGPoint(x: box.minX, y: y), CGPoint(x: box.maxX, y: y)),
        with: .color(fg.opacity(0.20)),
        style: StrokeStyle(lineWidth: 0.7, dash: value == base ? [4, 3] : []))
      context.draw(
        Text(label(value)).font(font).foregroundStyle(fg), at: CGPoint(x: box.minX - 6, y: y),
        anchor: .trailing)
    }
    var last = box.minX - 60
    for (i, q) in clock.beats.enumerated() where p.time.contains(q) {
      let x = p.x(q)
      if i < clock.bars.count {
        let bar = clock.bars[i]
        let beat = 4 / Double(bar.d)
        if beat * box.width / p.span > 12 {
          for j in 1..<bar.n {
            let tick = p.x(q + Double(j) * beat)
            context.stroke(
              line(CGPoint(x: tick, y: box.minY), CGPoint(x: tick, y: box.maxY)),
              with: .color(fg.opacity(0.09)), lineWidth: 0.7)
          }
        }
        if x > last + 47 && x < box.maxX - 18 {
          context.draw(
            Text("\(i+1)").font(font).foregroundStyle(fg), at: CGPoint(x: x, y: 10),
            anchor: .leading)
          last = x
        }
      }
      if x >= last - 0.1 && (i == clock.bars.count || x == last || box.width / p.span > 2) {
        context.stroke(
          line(CGPoint(x: x, y: box.minY), CGPoint(x: x, y: box.maxY)),
          with: .color(fg.opacity(0.23)), lineWidth: 0.8)
      }
    }
    let startLevel = data.first?.value ?? part.base(key)
    var path = Path()
    path.move(to: CGPoint(x: p.x(0), y: p.y(startLevel)))
    if let first = data.first { path.addLine(to: p.point(first)) }
    for (a, b) in zip(data, data.dropFirst()) {
      let first = p.point(a)
      let end = p.point(b)
      switch a.shape {
      case "smooth":
        let dx = (end.x - first.x) / 3
        path.addCurve(
          to: end, control1: CGPoint(x: first.x + dx, y: first.y),
          control2: CGPoint(x: end.x - dx, y: end.y))
      case "hold":
        path.addLine(to: CGPoint(x: end.x, y: first.y))
        path.addLine(to: end)
      default: path.addLine(to: end)
      }
    }
    path.addLine(to: CGPoint(x: p.x(clock.length), y: p.y(data.last?.value ?? startLevel)))
    context.drawLayer { layer in
      layer.clip(to: Path(box.insetBy(dx: 0, dy: -2)))
      var area = path
      let zero = p.y(0)
      area.addLine(to: CGPoint(x: p.x(clock.length), y: zero))
      area.addLine(to: CGPoint(x: p.x(0), y: zero))
      area.closeSubpath()
      layer.fill(
        area,
        with: .linearGradient(
          Gradient(colors: [accent.opacity(0.25), accent.opacity(0.04)]),
          startPoint: CGPoint(x: box.midX, y: box.minY), endPoint: CGPoint(x: box.midX, y: box.maxY)
        ))
      layer.stroke(path, with: .color(accent), style: StrokeStyle(lineWidth: 2, lineJoin: .round))
    }
    if p.time.contains(at) {
      let x = p.x(at)
      context.stroke(
        line(CGPoint(x: x, y: box.minY - 4), CGPoint(x: x, y: box.maxY + 4)),
        with: .color(cursorColor.opacity(0.72)), lineWidth: 1)
      var cap = Path()
      cap.move(to: CGPoint(x: x - 4, y: 16))
      cap.addLine(to: CGPoint(x: x + 4, y: 16))
      cap.addLine(to: CGPoint(x: x, y: 21))
      cap.closeSubpath()
      context.fill(cap, with: .color(cursorColor))
    }
    for point in data where p.time.contains(point.beat) {
      let xy = p.point(point)
      let on = point.beat == selected
      let circle = Path(ellipseIn: CGRect(x: xy.x - 4, y: xy.y - 4, width: 8, height: 8))
      if on {
        let halo = Path(ellipseIn: CGRect(x: xy.x - 9, y: xy.y - 9, width: 18, height: 18))
        context.fill(halo, with: .color(accent.opacity(0.32)))
        context.stroke(halo, with: .color(accent))
      }
      context.fill(circle, with: .color(on ? cursorColor : dotColor))
      context.stroke(circle, with: .color(accent), lineWidth: 1.8)
    }
  }
}
