import SwiftUI

private struct Jack: Equatable {
  var id: String
  var send: Bool
}

struct Blueprint: View {
  @Environment(\.studioSkin) private var skin
  @ObservedObject var s: Studio
  @State private var zoom: CGFloat = 1
  @State private var pan = CGPoint.zero
  @State private var panStart: CGPoint?
  @State private var zoomStart: CGFloat?
  @State private var moving: String?
  @State private var shift = CGSize.zero
  @State private var picked: Jack?
  @State private var lineEnd: CGPoint?
  @State private var edge: Cable?
  @State private var notice = ""
  @State private var viewport = CGSize.zero
  @State private var redo = [GuitarRig]()
  @State private var history = [GuitarRig]()
  private var rig: GuitarRig { s.song.rig }
  private var ids: [String] { ["in"] + rig.pedals.map { $0.id.uuidString } + ["out"] }
  private var mint: Color { skin == .classic ? rgb(0x68ddce) : skin.track(2) }
  private var receive: Color {
    skin == .classic ? rgb(0x83b6ff) : skin.track(skin.isCandy ? 1 : 3)
  }
  private func finish(_ original: [Int], _ colors: [Color]) -> LinearGradient {
    skin == .classic
      ? gradient(original)
      : LinearGradient(colors: colors, startPoint: .top, endPoint: .bottom)
  }
  private let space = "BandroomPatchCanvas"
  private func l(_ zh: String, _ en: String) -> String { s.l(zh, en) }
  private func radius(_ id: String) -> CGFloat { id == "in" || id == "out" ? 54 : 94 }
  private func world(_ id: String) -> CGPoint {
    if let p = rig.positions[id] { return CGPoint(x: p.x, y: p.y) }
    if id == "in" { return .zero }
    if id == "out" { return CGPoint(x: max(210, CGFloat(rig.pedals.count) * 245 + 160), y: 0) }
    let i = rig.pedals.firstIndex { $0.id.uuidString == id } ?? 0
    return CGPoint(x: 205 + 245 * Double(i), y: rig.pedals.count < 3 ? 0 : i % 2 == 0 ? -90 : 90)
  }
  private func screen(_ id: String) -> CGPoint {
    let p = world(id)
    let delta = moving == id ? shift : .zero
    return CGPoint(x: p.x * zoom + pan.x + delta.width, y: p.y * zoom + pan.y + delta.height)
  }
  private func port(_ jack: Jack) -> CGPoint {
    let p = screen(jack.id)
    return CGPoint(x: p.x + radius(jack.id) * zoom * (jack.send ? 1 : -1), y: p.y)
  }
  private func fit(_ width: CGSize, first: Bool = false) {
    guard width.width > 0, width.height > 0 else { return }
    let pts = ids.map(world)
    let xs = pts.map { $0.x }
    let ys = pts.map { $0.y }
    let x1 = (xs.min() ?? 0) - 119
    let x2 = (xs.max() ?? 0) + 119
    let y1 = (ys.min() ?? 0) - 96
    let y2 = (ys.max() ?? 0) + 96
    let scale = min(width.width / (x2 - x1), width.height / (y2 - y1), 1.22)
    zoom = max(first ? 0.68 : 0.07, scale)
    let x = width.width / 2 - (x1 + x2) * zoom / 2
    pan = CGPoint(x: first ? max(x, -x1 * zoom) : x, y: width.height / 2 - (y1 + y2) * zoom / 2)
  }
  private func magnify(_ value: CGFloat) {
    let z = clip(value, 0.07, 2.2)
    let cx = viewport.width / 2
    let cy = viewport.height / 2
    pan = CGPoint(x: cx - (cx - pan.x) * z / zoom, y: cy - (cy - pan.y) * z / zoom)
    zoom = z
  }

  var body: some View {
    VStack(spacing: 8) {
      HStack {
        Image(systemName: "point.3.connected.trianglepath.dotted").foregroundStyle(mint)
        Text(l("吉他效果器蓝图", "Guitar blueprint")).font(.headline).lineLimit(1)
        Spacer()
        pad("", "arrow.uturn.backward", false, 30) { step(false) }.disabled(history.isEmpty)
        pad("", "arrow.uturn.forward", false, 30) { step(true) }.disabled(redo.isEmpty)
        pad(l("完成", "Done"), "", true, 30) { s.sheet = "" }
      }
      controls.strip().frame(height: 38)
      GeometryReader { g in
        ZStack(alignment: .topLeading) {
          background
          ForEach(rig.pedals) { p in
            pedal(p).scaleEffect(zoom).position(screen(p.id.uuidString))
              .zIndex(moving == p.id.uuidString ? 3 : 1)
          }
          terminal(true)
          terminal(false)
          ForEach(ids, id: \.self) { id in
            if id != "in" { jack(Jack(id: id, send: false)) }
            if id != "out" { jack(Jack(id: id, send: true)) }
          }
        }.frame(width: g.size.width, height: g.size.height)
          .coordinateSpace(name: space)
          .contentShape(Rectangle())
          .clipShape(RoundedRectangle(cornerRadius: 9))
          .overlay(
            RoundedRectangle(cornerRadius: 9).stroke(skin.grid.opacity(0.18)).allowsHitTesting(
              false)
          )
          .onAppear {
            viewport = g.size
            fit(g.size, first: true)
          }
          .onChange(of: g.size) { _, sz in
            viewport = sz
            fit(sz, first: true)
          }
          .simultaneousGesture(
            MagnificationGesture().onChanged { factor in
              if zoomStart == nil { zoomStart = zoom }
              magnify((zoomStart ?? zoom) * factor)
            }.onEnded { _ in zoomStart = nil })
      }
      footer
    }.padding(12).frame(
      idealWidth: 1100, maxWidth: 1320, minHeight: 285, idealHeight: 700, maxHeight: 900
    )
    .background(finish([0x282a2e, 0x141517], [skin.surface, skin.panel]))
    .preferredColorScheme(skin.scheme).buttonStyle(.plain)
  }

  private var controls: some View {
    HStack(spacing: 6) {
      pad(l("试听", "Test"), "play.fill", true, 30) { s.auditionRig() }
      Menu {
        ForEach(EffectKind.allCases, id: \.rawValue) { kind in
          Button(kind.title(s.enMode)) { add(kind) }
        }
      } label: {
        face(l("添加节点", "Add node"), "plus", false, 30)
      }.fixedSize().disabled(rig.pedals.count >= 12)
      pad(l("总旁通", "Bypass"), "power", rig.bypass, 30) {
        var next = rig
        next.bypass.toggle()
        commit(next)
      }
      pad(l("并联示范", "Parallel demo"), "arrow.triangle.branch", false, 30) {
        commit(.parallel)
        refit()
      }
      pad(l("恢复串联", "Serial"), "link", false, 30) {
        var next = rig
        next.serial()
        commit(next)
        refit()
      }
      pad(l("整理布局", "Arrange"), "square.grid.2x2", false, 30) { arrange() }
      Divider().frame(height: 22)
      pad("", "minus.magnifyingglass", false, 30) { magnify(zoom / 1.2) }
      Button("\(Int((zoom*100).rounded()))%") { magnify(1) }.frame(width: 42).monospacedDigit()
      pad("", "plus.magnifyingglass", false, 30) { magnify(zoom * 1.2) }
      pad(l("全览", "Fit"), "viewfinder", false, 30) { fit(viewport) }
    }
  }
  private var footer: some View {
    HStack(spacing: 8) {
      if let wire = edge {
        pad(l("断开", "Cut"), "scissors", true, 30) {
          var next = rig
          next.disconnect(wire)
          commit(next)
        }
        Text(title(wire.from) + " → " + title(wire.to)).foregroundStyle(skin.accent)
      } else if let picked {
        pad(l("取消", "Cancel"), "xmark", false, 30) { clear() }
        Text(
          picked.send
            ? l("点按目标输入端口", "Tap the destination input") : l("点按上游输出端口", "Tap a source output")
        ).foregroundStyle(mint)
      } else if !notice.isEmpty {
        Text(notice).foregroundStyle(skin.accent)
      } else if !connected {
        Text(l("信号尚未接通，请连接输入与输出。", "No signal path. Connect the input to the output."))
          .foregroundStyle(skin.accent)
      } else {
        Text(
          l(
            "拖动标题移动节点 · 拖线或依次点两端连接 · 点线断开 · 拖动空白平移",
            "Drag a title to move. Drag or tap ports to patch. Select a cable to cut. Drag the grid to pan."
          )
        ).foregroundStyle(skin.isLight ? skin.muted : Color.secondary)
      }
      Spacer(minLength: 0)
      Text("\(rig.pedals.count)/12").foregroundStyle(skin.isLight ? skin.muted : Color.secondary)
        .monospacedDigit()
    }.font(.caption).lineLimit(2).frame(height: 34)
  }
  private var connected: Bool {
    var seen: Set<String> = ["in"]
    for _ in ids { for wire in rig.edges where seen.contains(wire.from) { seen.insert(wire.to) } }
    return seen.contains("out")
  }
  private func title(_ id: String) -> String {
    if id == "in" { return l("输入", "Input") }
    if id == "out" { return l("输出", "Output") }
    return rig.pedals.first { $0.id.uuidString == id }?.kind.title(s.enMode) ?? ""
  }
  private func clear() {
    picked = nil
    lineEnd = nil
    edge = nil
    notice = ""
  }
  private func remember() {
    history.append(rig)
    if history.count > 40 { history.removeFirst() }
    redo.removeAll()
    s.snapshot()
  }
  private func commit(_ next: GuitarRig) {
    clear()
    guard next.valid, next != rig else { return }
    remember()
    s.song.rig = next
  }
  private func step(_ forward: Bool) {
    let next = forward ? redo.popLast() : history.popLast()
    guard let next else { return }
    if forward { history.append(rig) } else { redo.append(rig) }
    clear()
    s.snapshot()
    s.song.rig = next
    refit()
  }
  private func refit() { DispatchQueue.main.async { fit(viewport, first: true) } }
  private func add(_ kind: EffectKind) {
    guard rig.pedals.count < 12 else { return }
    var next = rig
    let p = Pedal(kind: kind)
    next.addPedal(p)
    if !rig.positions.isEmpty {
      var pos = CGPoint(
        x: (viewport.width / 2 - pan.x) / zoom, y: (viewport.height / 2 - pan.y) / zoom)
      while ids.contains(where: { abs(world($0).x - pos.x) < 212 && abs(world($0).y - pos.y) < 148 }
      ) { pos.y += 165 }
      next.positions[p.id.uuidString] = NodePoint(x: pos.x, y: pos.y)
    }
    commit(next)
    DispatchQueue.main.async {
      let p = world(p.id.uuidString)
      pan = CGPoint(x: viewport.width / 2 - p.x * zoom, y: viewport.height / 2 - p.y * zoom)
    }
  }
  private func arrange() {
    var next = rig
    var ranks = ["in": 0]
    for _ in ids {
      for e in rig.edges { ranks[e.to] = max(ranks[e.to] ?? 1, (ranks[e.from] ?? 1) + 1) }
    }
    ranks["out"] = max(
      ranks["out"] ?? 1, 1 + (rig.pedals.map { ranks[$0.id.uuidString] ?? 1 }.max() ?? 0))
    for id in ids {
      let level = ranks[id] ?? 1
      let col = ids.filter { (ranks[$0] ?? 1) == level }
      let row = Double(col.firstIndex(of: id) ?? 0) - Double(col.count - 1) / 2
      next.positions[id] = NodePoint(x: Double(level) * 246, y: row * 176)
    }
    commit(next)
    refit()
  }

  private func cable(_ a: CGPoint, _ b: CGPoint) -> Path {
    let d = max(42, min(150, abs(b.x - a.x) * 0.54))
    var path = Path()
    path.move(to: a)
    path.addCurve(
      to: b, control1: CGPoint(x: a.x + d, y: a.y), control2: CGPoint(x: b.x - d, y: b.y))
    return path
  }
  private func ends(_ wire: Cable) -> (CGPoint, CGPoint) {
    (port(Jack(id: wire.from, send: true)), port(Jack(id: wire.to, send: false)))
  }
  private var background: some View {
    let canvas = skin == .classic ? rgb(0x10161d) : skin.base
    let accent = skin.accent
    let cableColors = [mint, receive]
    let gridColor = skin.grid
    let tile = skin.isLight ? 0.08 : 0.04
    let wireShade = Color.black.opacity(skin.isLight ? 0.08 : 0.75)
    let highlight = skin.text
    return Canvas { c, sz in
      c.fill(Path(CGRect(origin: .zero, size: sz)), with: .color(canvas))
      let step = max(8, zoom * 22)
      for i in [1, 5] {
        var path = Path()
        let gap = step * CGFloat(i)
        for x in stride(from: pan.x.truncatingRemainder(dividingBy: gap), to: sz.width, by: gap) {
          path.move(to: CGPoint(x: x, y: 0))
          path.addLine(to: CGPoint(x: x, y: sz.height))
        }
        for y in stride(from: pan.y.truncatingRemainder(dividingBy: gap), to: sz.height, by: gap) {
          path.move(to: CGPoint(x: 0, y: y))
          path.addLine(to: CGPoint(x: sz.width, y: y))
        }
        c.stroke(path, with: .color(gridColor.opacity(i == 1 ? tile : tile * 1.65)), lineWidth: 1)
      }
      for wire in rig.edges {
        let (a, b) = ends(wire)
        let path = cable(a, b)
        c.stroke(
          path, with: .color(edge == wire ? accent.opacity(0.36) : wireShade),
          lineWidth: edge == wire ? 10 : 6)
        let gradient = Gradient(
          colors: edge == wire ? [accent, highlight, accent] : cableColors)
        c.stroke(
          path, with: .linearGradient(gradient, startPoint: a, endPoint: b),
          lineWidth: edge == wire ? 4 : 2.5)
      }
      if let jack = picked, let p = lineEnd {
        let start = port(jack)
        let path = jack.send ? cable(start, p) : cable(p, start)
        c.stroke(path, with: .color(accent), style: StrokeStyle(lineWidth: 3, dash: [7, 4]))
      }
    }.contentShape(Rectangle()).gesture(
      DragGesture(minimumDistance: 0, coordinateSpace: .named(space))
        .onChanged { v in
          if panStart == nil { panStart = pan }
          let start = panStart ?? pan
          pan = CGPoint(x: start.x + v.translation.width, y: start.y + v.translation.height)
        }.onEnded { v in
          panStart = nil
          if hypot(v.translation.width, v.translation.height) < 4 {
            clear()
            edge = rig.edges.last(where: { wire in
              let (a, b) = ends(wire)
              return cable(a, b).strokedPath(StrokeStyle(lineWidth: 21)).contains(v.location)
            })
          }
        })
  }
  private func jack(_ pin: Jack) -> some View {
    let color = picked == pin ? skin.accent : pin.send ? mint : receive
    let hit = rig.edges.contains { pin.send ? $0.from == pin.id : $0.to == pin.id }
    let backing = skin.isLight ? Color.white : ink
    return Circle().fill(hit || picked == pin ? color : backing)
      .overlay(Circle().stroke(color, lineWidth: 2))
      .frame(width: 13, height: 13).padding(4).background(backing, in: Circle())
      .shadow(color: color.opacity(0.4), radius: 4)
      .frame(width: 36, height: 36).contentShape(Rectangle())
      .gesture(
        DragGesture(minimumDistance: 0, coordinateSpace: .named(space))
          .onChanged { v in
            if hypot(v.translation.width, v.translation.height) > 4 {
              edge = nil
              picked = pin
              lineEnd = v.location
            }
          }.onEnded { v in
            if lineEnd != nil {
              lineEnd = nil
              let other = ids.filter { $0 != pin.id && $0 != (pin.send ? "in" : "out") }
                .map { Jack(id: $0, send: !pin.send) }
                .first {
                  let q = port($0)
                  return hypot(q.x - v.location.x, q.y - v.location.y) < 28
                }
              if let other { join(pin, other) } else { clear() }
            } else if let old = picked, old.send != pin.send {
              join(old, pin)
            } else {
              edge = nil
              picked = picked == pin ? nil : pin
            }
          }
      )
      .position(port(pin)).zIndex(8)
  }
  private func join(_ a: Jack, _ b: Jack) {
    var next = rig
    if next.connect(a.send ? a.id : b.id, a.send ? b.id : a.id) {
      commit(next)
    } else {
      clear()
      notice = l("无法连接，请检查重复线或反馈回路。", "Check for duplicate cables or feedback loops.")
    }
  }
  private func drag(_ id: String) -> some Gesture {
    DragGesture(minimumDistance: 2, coordinateSpace: .named(space))
      .onChanged { v in
        moving = id
        shift = v.translation
      }
      .onEnded { v in
        let origin = world(id)
        var next = rig
        next.positions[id] = NodePoint(
          x: origin.x + v.translation.width / zoom, y: origin.y + v.translation.height / zoom)
        moving = nil
        shift = .zero
        commit(next)
      }
  }
  private func terminal(_ source: Bool) -> some View {
    let id = source ? "in" : "out"
    let color = source ? mint : receive
    return VStack(spacing: 6) {
      Image(systemName: source ? "guitars" : "speaker.wave.2.fill").font(.title2)
      Text(title(id)).font(.headline)
      Text(
        source ? rig.source.title(s.enMode) : String(format: "%+.1f dB", (rig.output - 0.5) * 24)
      ).font(.caption2)
    }.foregroundStyle(color).frame(width: 108, height: 92)
      .background(
        finish([0x2d3842, 0x181f26], [skin.surface, skin.panel]),
        in: RoundedRectangle(cornerRadius: 11)
      )
      .overlay(RoundedRectangle(cornerRadius: 11).stroke(color.opacity(0.8)))
      .shadow(color: .black.opacity(skin.isLight ? 0.15 : 1), radius: 5, y: 4).contentShape(
        Rectangle()
      ).gesture(drag(id))
      .scaleEffect(zoom).position(screen(id)).zIndex(1)
  }
  private func pedal(_ p: Pedal) -> some View {
    let id = p.id.uuidString
    let index = rig.pedals.firstIndex(where: { $0.id == p.id }) ?? 0
    let paint = skin == .classic ? rgb(p.kind.color) : skin.track(index)
    let frame = RoundedRectangle(cornerRadius: skin.isCandy ? 18 : 9)
    return VStack(spacing: 0) {
      HStack(spacing: 4) {
        Button {
          var next = rig
          guard let i = next.pedals.firstIndex(where: { $0.id == p.id }) else { return }
          next.pedals[i].on.toggle()
          commit(next)
        } label: {
          Image(systemName: "power").font(.system(size: 14, weight: .bold))
            .foregroundStyle(p.on ? mint : .gray).frame(width: 29, height: 29)
            .background(
              skin.isLight ? Color.white : .black.opacity(skin == .classic ? 0.4 : 0.75),
              in: Circle())
        }
        HStack(spacing: 4) {
          Text(String(format: "%02d", index + 1)).font(.caption2.monospacedDigit()).opacity(0.7)
          Text(p.kind.title(s.enMode)).font(.system(size: 14, weight: .bold)).lineLimit(1)
          Spacer(minLength: 0)
        }.frame(height: 35).contentShape(Rectangle()).gesture(drag(id))
        Button {
          var next = rig
          next.removePedal(p.id)
          commit(next)
        } label: {
          Image(systemName: "xmark").font(.caption.bold()).frame(width: 26, height: 32)
            .contentShape(Rectangle())
        }
      }.padding(.horizontal, 7).foregroundStyle(
        skin == .classic ? Color.primary : (skin.isLight ? skin.onAccent : skin.base)
      )
      .background(paint)
      HStack(spacing: 2) {
        ForEach(0..<3, id: \.self) { i in
          PatchDial(pedal: p, index: i, english: s.enMode, begin: remember) { value in
            guard let n = rig.pedals.firstIndex(where: { $0.id == p.id }) else { return }
            s.song.rig.pedals[n].values[i] = value
          }
        }
      }.frame(height: 76)
      HStack {
        Text("IN")
        Spacer()
        Capsule().fill(paint).frame(width: 52, height: 4)
        Spacer()
        Text("OUT")
      }.font(.system(size: 9, weight: .bold, design: .monospaced)).foregroundStyle(
        skin.isLight ? skin.muted : Color.secondary
      )
      .padding(.horizontal, 14).frame(height: 19).contentShape(Rectangle()).gesture(drag(id))
    }.frame(width: 188, height: 130)
      .background(finish([0x46494d, 0x202327, 0x181a1e], [skin.surface, skin.panel]))
      .clipShape(frame)
      .overlay(frame.stroke(moving == id ? skin.accent : paint, lineWidth: 1.3))
      .shadow(color: .black.opacity(skin.isLight ? 0.12 : 0.7), radius: 5, y: 3)
      .opacity(p.on && !rig.bypass ? 1 : 0.66)
  }
}

private struct PatchDial: View {
  @Environment(\.studioSkin) private var skin
  let pedal: Pedal
  let index: Int
  let english: Bool
  let begin: () -> Void
  let set: (Double) -> Void
  @State private var start: Double?
  var body: some View {
    let x = pedal.values[index]
    let dial =
      skin == .classic
      ? gradient([0x858588, 0x303035, 0x141415])
      : LinearGradient(colors: [skin.selected, skin.base], startPoint: .top, endPoint: .bottom)
    return VStack(spacing: 3) {
      Text(pedal.kind.labels(english)[index]).font(.system(size: 11, weight: .medium))
      ZStack {
        Circle().fill(skin.isLight ? skin.outline : Color.black)
        Circle().trim(from: 0, to: 0.75 * x).stroke(skin.accent, lineWidth: 2).rotationEffect(
          .degrees(135)
        ).padding(2)
        Circle().fill(dial).padding(5)
        Capsule().fill(skin.text).frame(width: 2, height: 10).offset(y: -9).rotationEffect(
          .degrees(270 * x - 135))
      }.frame(width: 40, height: 40)
      Text(pedal.kind.display(index, x)).font(.system(size: 10, weight: .bold, design: .monospaced))
        .foregroundStyle(skin.accent)
    }.frame(width: 54).lineLimit(1).minimumScaleFactor(0.7).contentShape(Rectangle())
      .gesture(
        DragGesture(minimumDistance: 2, coordinateSpace: .global).onChanged { v in
          if start == nil {
            begin()
            start = x
          }
          set(clip((start ?? x) - v.translation.height / 132, 0, 1))
        }.onEnded { _ in start = nil }
      )
      .onTapGesture(count: 2) {
        begin()
        set(pedal.kind.defaults[index])
      }
  }
}
