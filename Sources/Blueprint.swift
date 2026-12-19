import SwiftUI

/// One transform for drawing, hit testing and dragging. Node coordinates are
/// world points, while the grid, pointer and cable ports use screen points.
struct BlueprintViewport3: Codable {
  var zoom: CGFloat = 1
  var pan = CGPoint.zero
  static let maximum: CGFloat = 3
  // Below this scale the pedal switches are too small and neighboring jack targets
  // can overlap. Tapping a pedal in the overview opens it at an editing scale.
  var overview: Bool { zoom < 1 }
  static let jackSize: CGFloat = 44
  static let pedalSize = CGSize(width: 188, height: 140)
  static let switchSize: CGFloat = 44
  static let dialWidth: CGFloat = 44
  static let dialSpacing: CGFloat = 2

  // A phone in landscape has space for a single row of tools. Use the real
  // available size after safe area insets, not the device's screen bounds.
  static func shortToolbar(in size: CGSize) -> Bool {
    size.height <= 480 && size.width >= 530 && size.width > size.height
  }

  func resized(from old: CGSize, to new: CGSize) -> Self {
    Self(zoom: zoom, pan: CGPoint(x: pan.x + (new.width - old.width) / 2,
                                 y: pan.y + (new.height - old.height) / 2))
  }

  static func focused(on point: CGPoint, in size: CGSize, scale: CGFloat = 1.5) -> Self {
    let pedal = box("pedal", at: .zero)
    let z = max(1, min(maximum, max(1, scale),
      (size.width - jackSize - 4) / pedal.width, (size.height - 16) / pedal.height))
    return Self(zoom: z, pan: CGPoint(x: size.width / 2 - point.x * z,
                                    y: size.height / 2 - point.y * z))
  }

  func screen(_ point: CGPoint) -> CGPoint {
    CGPoint(x: point.x * zoom + pan.x, y: point.y * zoom + pan.y)
  }
  func world(_ point: CGPoint) -> CGPoint {
    CGPoint(x: (point.x - pan.x) / zoom, y: (point.y - pan.y) / zoom)
  }
  func zoomed(to scale: CGFloat, around anchor: CGPoint) -> Self {
    let p = world(anchor)
    let z = min(Self.maximum, max(0.001, scale))
    return Self(zoom: z, pan: CGPoint(x: anchor.x - p.x * z, y: anchor.y - p.y * z))
  }
  static func fit(_ boxes: [CGRect], in size: CGSize) -> Self {
    let bounds = boxes.reduce(CGRect.null) { $0.union($1) }
    guard bounds.width > 0, bounds.height > 0, size.width > 0, size.height > 0 else {
      return Self()
    }
    // Jacks and their hit areas stay a constant size at every zoom level.
    // Give the dials extra room on panoramic displays without changing saved positions.
    let ceiling = min(1.8, max(1.2, size.width / 1320))
    let z = min(
      ceiling, max(1, size.width - 48) / bounds.width, max(1, size.height - 48) / bounds.height)
    return Self(
      zoom: z,
      pan: CGPoint(x: size.width / 2 - bounds.midX * z, y: size.height / 2 - bounds.midY * z))
  }
  static func box(_ id: String, at p: CGPoint) -> CGRect {
    let terminal = id == "in" || id == "out"
    let w: CGFloat = terminal ? 108 : pedalSize.width
    let h: CGFloat = terminal ? 92 : pedalSize.height
    return CGRect(x: p.x - w / 2, y: p.y - h / 2, width: w, height: h)
  }
  static func layout(_ rig: GuitarRig, in size: CGSize) -> [String: CGPoint] {
    let ids = ["in"] + rig.pedals.map { $0.id.uuidString } + ["out"]
    if !rig.positions.isEmpty {
      // Older projects may store only the nodes that were moved. Keep the
      // original default positions of the other nodes in those projects.
      var points = rig.positions.mapValues { CGPoint(x: $0.x, y: $0.y) }
      for (i, id) in ids.enumerated() where points[id] == nil {
        if id == "in" {
          points[id] = .zero
        } else if id == "out" {
          points[id] = CGPoint(x: max(210, rig.pedals.count * 245 + 160), y: 0)
        } else {
          points[id] = CGPoint(x: 205 + 245 * (i - 1), y: ids.count < 5 ? 0 : i % 2 == 1 ? -90 : 90)
        }
      }
      return points
    }
    // Wrap long chains across rows instead of shrinking their controls into
    // a single line. Prefer fewer rows when both arrangements fit equally well.
    var best = [String: CGPoint]()
    var scale: CGFloat = 0
    for columns in (1...ids.count).reversed() {
      var points = [String: CGPoint]()
      for start in stride(from: 0, to: ids.count, by: columns) {
        let row = ids[start..<min(start + columns, ids.count)]
        let width = row.reduce(CGFloat(0)) { $0 + box($1, at: .zero).width + 66 } - 66
        var left = -width / 2
        for id in row {
          let w = box(id, at: .zero).width
          points[id] = CGPoint(x: left + w / 2, y: CGFloat(start / columns) * 204)
          left += w + 66
        }
      }
      let candidate = fit(points.map { box($0.key, at: $0.value) }, in: size)
      if candidate.zoom > scale {
        best = points
        scale = candidate.zoom
      }
    }
    return best
  }
}

/// Keep the most recent manually framed chain in the window, outside the song.
/// Match node identity and saved positions before restoring a camera. Automatic
/// layouts depend on the previous viewport, so restore their coordinate space too.
struct BlueprintBookmark3: Codable {
  let pedals: [UUID]
  let placed: [String: NodePoint]
  let layout: [String: CGPoint]
  let size: CGSize
  let camera: BlueprintViewport3
  let selected: String?
  let focused: String?

  func matches(_ rig: GuitarRig) -> Bool {
    pedals == rig.pedals.map(\.id) && placed == rig.positions
  }
}

/// The same pedal type can appear twelve times. Use the visible node numbers
/// for keyboard navigation and spoken controls instead of exposing UUIDs.
struct BlueprintLabels3 {
  let rig: GuitarRig
  let english: Bool

  func node(_ id: String) -> String {
    if id == "in" { return english ? "Input" : "输入" }
    if id == "out" { return english ? "Output" : "输出" }
    guard let index = rig.pedals.firstIndex(where: { $0.id.uuidString == id }) else { return "" }
    return "\(index + 1) · " + rig.pedals[index].kind.title(english)
  }

  func cable(_ wire: Cable) -> String {
    node(wire.from) + (english ? " to " : " 到 ") + node(wire.to)
  }
}

private struct Jack: Equatable {
  var id: String
  var send: Bool
}

struct Blueprint: View {
  @Environment(\.studioSkin) private var skin
  @ObservedObject var s: Studio
  @State private var camera = BlueprintViewport3()
  @State private var flight: Task<Void, Never>?
  @State private var destination: BlueprintViewport3?
  @Environment(\.accessibilityReduceMotion) private var reduced
  @State private var positions = [String: CGPoint]()
  @State private var panStart: CGPoint?
  @State private var zoomStart: BlueprintViewport3?
  @State private var moving: String?
  @State private var shift = CGSize.zero
  @State private var picked: Jack?
  @State private var lineEnd: CGPoint?
  @State private var edge: Cable?
  @State private var notice = ""
  @State private var viewport = CGSize.zero
  @State private var manualView = false
  @State private var focusedNode: String?
  @State private var selectedNode: String?
  @SceneStorage("blueprint.manualView3") private var bookmark: Data?
  @State private var session: RigSession3
  @State private var failure = ""
  @State private var auditioned = false
  private let desk: Desk3?
  private let close: () -> Void

  init(s: Studio, desk: Desk3? = nil, close: (() -> Void)? = nil) {
    self.s = s
    self.desk = desk
    self.close = close ?? { s.sheet = "" }
    _session = State(initialValue: desk.map { RigSession3(desk: $0) } ?? RigSession3(stage: s))
  }
  private var zoom: CGFloat { camera.zoom }
  private var pan: CGPoint { camera.pan }
  private var rig: GuitarRig { session.rig }
  private var labels: BlueprintLabels3 { BlueprintLabels3(rig: rig, english: s.enMode) }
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
  private func world(_ id: String) -> CGPoint {
    if let p = rig.positions[id] { return CGPoint(x: p.x, y: p.y) }
    return positions[id] ?? .zero
  }
  private func screen(_ id: String) -> CGPoint {
    let p = camera.screen(world(id))
    let delta = moving == id ? shift : .zero
    return CGPoint(x: p.x + delta.width, y: p.y + delta.height)
  }
  private func port(_ jack: Jack) -> CGPoint {
    let p = screen(jack.id)
    let radius = BlueprintViewport3.box(jack.id, at: .zero).width / 2
    return CGPoint(x: p.x + radius * zoom * (jack.send ? 1 : -1), y: p.y)
  }
  private func interrupt() {
    guard let flight else { return }
    flight.cancel()
    self.flight = nil
    destination = nil
  }
  private func moveCamera(to target: BlueprintViewport3, animated: Bool) {
    interrupt()
    let seconds = StudioMotion3.camera.seconds(reduced: reduced)
    guard animated, seconds > 0, target.zoom != camera.zoom || target.pan != camera.pan else {
      camera = target
      return
    }
    let initial = camera
    destination = target
    // One short-lived clock updates both the Canvas cables and the interactive controls.
    // A busy run loop skips frames instead of stretching the animation or queuing input.
    let start = ProcessInfo.processInfo.systemUptime
    flight = Task { @MainActor in
      while !Task.isCancelled {
        let t = (ProcessInfo.processInfo.systemUptime - start) / seconds
        camera = initial.interpolated(to: target, fraction: t)
        if t >= 1 {
          destination = nil
          flight = nil
          return
        }
        do { try await Task.sleep(for: .milliseconds(16)) } catch { return }
      }
    }
  }
  private func fit(_ size: CGSize, animated: Bool = false) {
    guard size.width > 0, size.height > 0 else { return }
    let points = BlueprintViewport3.layout(rig, in: size)
    manualView = false
    focusedNode = nil
    positions = points
    moveCamera(to: .fit(points.map { BlueprintViewport3.box($0.key, at: $0.value) }, in: size), animated: animated)
  }
  private func resize(_ size: CGSize) {
    guard size.width > 0, size.height > 0 else { return }
    var old = viewport
    if old == .zero, let bookmark,
      let saved = try? JSONDecoder().decode(BlueprintBookmark3.self, from: bookmark),
      saved.matches(rig)
    {
      old = saved.size
      positions = saved.layout
      camera = saved.camera
      selectedNode = saved.selected
      focusedNode = saved.focused
      manualView = true
    }
    viewport = size
    if let id = focusedNode, ids.contains(id) {
      moveCamera(to: .focused(on: world(id), in: size), animated: false)
    } else if manualView && old.width > 0 && old.height > 0 {
      moveCamera(to: (destination ?? camera).resized(from: old, to: size), animated: false)
    } else {
      fit(size)
    }
  }
  private func saveView() {
    guard manualView, viewport != .zero else { bookmark = nil; return }
    let saved = BlueprintBookmark3(
      pedals: rig.pedals.map(\.id), placed: rig.positions, layout: positions, size: viewport,
      camera: destination ?? camera, selected: selectedNode, focused: focusedNode)
    bookmark = try? JSONEncoder().encode(saved)
  }
  private func refreshLayout() {
    focusedNode = nil
    guard manualView else { fit(viewport); return }
    // Keep the nearest surviving pedal at its current screen point after a reflow.
    let center = camera.world(CGPoint(x: viewport.width / 2, y: viewport.height / 2))
    let next = BlueprintViewport3.layout(rig, in: viewport)
    let common = positions.filter { next[$0.key] != nil }
    let nearest = common.min {
      hypot($0.value.x - center.x, $0.value.y - center.y)
        < hypot($1.value.x - center.x, $1.value.y - center.y)
    }
    if let (id, old) = nearest, let value = next[id] {
      let scale = camera.zoom
      interrupt()
      camera.pan.x += (old.x - value.x) * scale
      camera.pan.y += (old.y - value.y) * scale
    }
    positions = next
  }
  private func focus(_ id: String) {
    // A connection can span nodes that do not fit in one editing viewport.
    // Preserve the first port while the user zooms to the other one.
    edge = nil
    notice = ""
    manualView = true
    focusedNode = id
    selectedNode = id
    moveCamera(to: .focused(on: world(id), in: viewport), animated: true)
  }
  private func magnify(_ value: CGFloat) {
    manualView = true
    focusedNode = nil
    let target = camera.zoomed(to: value, around: CGPoint(x: viewport.width / 2, y: viewport.height / 2))
    moveCamera(to: target, animated: true)
  }

  private var buttonSize: CGFloat {
    #if os(iOS)
      44
    #else
      32
    #endif
  }

  private var undo: some View {
    pad("", "arrow.uturn.backward", false, 44) { step(false) }.disabled(!session.canUndo)
      .accessibilityLabel(l("撤销", "Undo")).help(l("撤销", "Undo"))
  }

  private var done: some View {
    pad(l("完成", "Done"), "", true, 44) {
      do {
        if let desk { try session.apply(to: desk) }
        else { try session.apply(to: s) }
        close()
      } catch { failure = error.localizedDescription }
    }
  }

  private enum Tools { case full, compact, icons, minimal }

  private func toolbar(_ style: Tools) -> some View {
    HStack(spacing: 4) {
      if style == .full {
        Label(l("吉他效果器蓝图", "Guitar blueprint"),
              systemImage: "point.3.connected.trianglepath.dotted")
          .foregroundStyle(mint).font(.headline).fixedSize().padding(.trailing, 8)
      }
      controls(style)
      Spacer(minLength: 0)
      if style != .minimal {
        zoomControls(icons: style == .icons)
        Spacer(minLength: 0)
        #if os(macOS)
          WindowZoom3()
        #endif
      }
      undo
      if style != .minimal {
        pad("", "arrow.uturn.forward", false, 44) { step(true) }.disabled(!session.canRedo)
          .accessibilityLabel(l("重做", "Redo")).help(l("重做", "Redo"))
      }
      done
    }
  }

  private var graph: some View {
    GeometryReader { g in
      ZStack(alignment: .topLeading) {
        background
        if camera.overview {
          ForEach(ids, id: \.self) { id in overviewNode(id) }
        } else {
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
        }
      }.frame(width: g.size.width, height: g.size.height)
        .coordinateSpace(.named(space))
        .contentShape(Rectangle())
        .clipShape(RoundedRectangle(cornerRadius: 9))
        .overlay {
          RoundedRectangle(cornerRadius: 9).stroke(skin.grid.opacity(0.18)).allowsHitTesting(
            false)
        }
        .onChange(of: g.size, initial: true) { _, sz in resize(sz) }
        .onChange(of: ids) { _, _ in refreshLayout() }
        .simultaneousGesture(
          MagnifyGesture().onChanged { value in
            guard moving == nil, lineEnd == nil else { return }
            interrupt()
            manualView = true
            focusedNode = nil
            let start = zoomStart ?? camera
            zoomStart = start
            panStart = nil
            let anchor = CGPoint(
              x: value.startAnchor.x * g.size.width, y: value.startAnchor.y * g.size.height)
            camera = start.zoomed(to: start.zoom * value.magnification, around: anchor)
          }.onEnded { _ in zoomStart = nil })
    }
  }

  var body: some View {
    GeometryReader { bounds in
      let short = BlueprintViewport3.shortToolbar(in: bounds.size)
      VStack(spacing: 4) {
        ViewThatFits(in: .horizontal) {
          toolbar(.full)
          toolbar(.compact)
          toolbar(.icons)
          toolbar(.minimal)
        }.frame(height: 44)
        graph
        footer.settle3(edge?.endpoints, .selection, travel: 2)
      }.padding(.horizontal, short ? 6 : 8).padding(.vertical, 6)
    }.frame(idealWidth: 1180, maxWidth: .infinity, idealHeight: 740, maxHeight: .infinity)
    .background(finish([0x282a2e, 0x141517], [skin.surface, skin.panel]))
    .preferredColorScheme(skin.scheme).buttonStyle(.plain)
    .focusedSceneValue(\.graphEdits3, EditTarget3(
      undoTitle: l("撤销蓝图编辑", "Undo blueprint edit"), redoTitle: l("重做蓝图编辑", "Redo blueprint edit"),
      canUndo: session.canUndo, canRedo: session.canRedo, step: step))
    .alert(l("蓝图未应用", "Blueprint not applied"), isPresented: Binding(
      get: { !failure.isEmpty }, set: { if !$0 { failure = "" } }
    )) {
      Button(l("保留草稿", "Keep editing"), role: .cancel) {}
      Button(l("放弃草稿", "Discard draft"), role: .destructive) { close() }
    } message: { Text(failure) }
    .onDisappear {
      saveView()
      interrupt()
      if auditioned && !s.running {
        s.audio.mix.clear()
        s.audio.mix.setGuitar(s.song)
        s.audio.mix.setRoom(s.song)
      }
    }
    .onChange(of: reduced) { _, value in
      if value, let destination { moveCamera(to: destination, animated: false) }
    }
  }

  private func overviewNode(_ id: String) -> some View {
    let box = BlueprintViewport3.box(id, at: .zero)
    let index = ids.firstIndex(of: id) ?? 0
    let item = rig.pedals.first { $0.id.uuidString == id }
    let tint = item == nil ? skin.accent : skin.track(max(0, index - 1))
    let label = title(id)
    let short = item == nil && s.enMode && box.width * zoom < 46
    let numbered = item != nil && box.height * zoom <= 51
      && rig.pedals.filter { $0.kind == item?.kind }.count > 1
    let caption = short ? (id == "in" ? "IN" : "OUT") : (numbered ? "\(index) " : "") + label
    return Button {
      focus(id)
    } label: {
      VStack(spacing: 3) {
        if item != nil && box.height * zoom > 51 {
          Text(String(format: "%02d", index)).font(.caption2.monospacedDigit())
        }
        Text(caption).font(.system(size: 13, weight: .bold)).lineLimit(1).minimumScaleFactor(0.65)
        if item?.on == false && box.height * zoom > 73 {
          Text(l("旁通", "Bypassed")).font(.caption2)
        }
      }.foregroundStyle(tint).padding(.horizontal, 2)
        .frame(width: max(1, box.width * zoom), height: max(1, box.height * zoom))
        .background(skin.panel, in: RoundedRectangle(cornerRadius: 8))
        .overlay { RoundedRectangle(cornerRadius: 8).strokeBorder(tint, lineWidth: 1.4) }
        .frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
    }.buttonStyle(StudioPress3()).position(screen(id)).zIndex(1)
      .accessibilityLabel(l("放大编辑", "Zoom to edit") + " " + labels.node(id))
  }

  private func controls(_ style: Tools) -> some View {
    let symbolsOnly = style == .icons || style == .minimal
    let compact = style != .full
    let menuBypass = style == .minimal
    let height: CGFloat = 44
    return HStack(spacing: 4) {
      pad(symbolsOnly ? "" : l("试听", "Test"), "play.fill", true, height) {
        auditioned = true
        s.auditionRig(rig)
      }
        .accessibilityLabel(l("试听", "Test")).help(l("试听", "Test"))
      Menu {
        ForEach(EffectKind.allCases, id: \.rawValue) { kind in
          Button(kind.title(s.enMode)) { add(kind) }
        }
      } label: {
        face(symbolsOnly ? "" : l("添加节点", "Add node"), "plus", false, height)
      }.menuIndicator(.hidden).accessibilityLabel(l("添加节点", "Add node"))
        .help(l("添加节点", "Add node")).fixedSize().disabled(rig.pedals.count >= 12)
      if !menuBypass {
        pad(compact ? "" : l("总旁通", "Bypass"), "power", rig.bypass, height) { toggleBypass() }
          .help(l("总旁通", "Bypass")).accessibilityLabel(l("总旁通", "Bypass"))
      }
      if compact {
        Menu {
          if menuBypass {
            Button(l("重做", "Redo")) { step(true) }.disabled(!session.canRedo)
            Button(l("全图适配", "Fit all")) { fit(viewport, animated: true) }
            Button(l("放大", "Zoom in")) { magnify(max(0.1, (destination?.zoom ?? zoom) * 1.25)) }
            Button(l("缩小", "Zoom out")) { magnify((destination?.zoom ?? zoom) / 1.25) }
              .disabled(zoom <= 0.1)
            Button(l("恢复到 100%", "Reset zoom to 100%")) { magnify(1) }
            #if os(macOS)
              Button(l("切换全屏", "Toggle full screen")) { NSApp.keyWindow?.toggleFullScreen(nil) }
            #endif
            Divider()
            Button(rig.bypass ? l("启用效果器", "Enable effects") : l("总旁通", "Bypass")) { toggleBypass() }
            Divider()
          }
          Button(l("整理布局", "Arrange")) { arrange() }
          Button(l("并联示范", "Parallel demo")) { parallel() }
          Button(l("恢复串联", "Serial")) { serial() }
        } label: {
          face("", "ellipsis", menuBypass && rig.bypass, height)
        }.menuIndicator(.hidden).fixedSize().accessibilityLabel(l("布局和连线", "Layout and routing"))
      } else {
        pad(l("并联示范", "Parallel demo"), "arrow.triangle.branch", false, height) { parallel() }
        pad(l("恢复串联", "Serial"), "link", false, height) { serial() }
        pad(l("整理布局", "Arrange"), "square.grid.2x2", false, height) { arrange() }
      }
    }
  }
  private func toggleBypass() {
    var next = rig
    next.bypass.toggle()
    commit(next)
  }
  private func parallel() {
    commit(.parallel)
    refit()
  }
  private func serial() {
    var next = rig
    // Rewire without discarding hand-placed nodes. Arrange resets the layout.
    next.links = nil
    commit(next)
  }
  private func zoomControls(icons symbolsOnly: Bool) -> some View {
    let height: CGFloat = 44
    return HStack(spacing: 4) {
      pad("", "minus.magnifyingglass", false, height) { magnify((destination?.zoom ?? zoom) / 1.25) }
        .disabled(zoom <= 0.1)
        .help(l("缩小", "Zoom out")).accessibilityLabel(l("缩小", "Zoom out"))
      Button(zoom < 0.01 ? "<1%" : "\(Int((zoom*100).rounded()))%") { magnify(1) }
        .frame(width: 48, height: height).font(.subheadline).minimumScaleFactor(0.6).lineLimit(1).monospacedDigit().contentShape(Rectangle())
        .help(l("恢复到 100%", "Reset zoom to 100%"))
      pad("", "plus.magnifyingglass", false, height) { magnify(max(0.1, (destination?.zoom ?? zoom) * 1.25)) }
        .disabled(zoom >= BlueprintViewport3.maximum)
        .help(l("放大", "Zoom in")).accessibilityLabel(l("放大", "Zoom in"))
      pad(symbolsOnly ? "" : l("全图适配", "Fit all"), "viewfinder", false, height) {
        fit(viewport, animated: true)
      }.help(l("全图适配", "Fit all")).accessibilityLabel(l("全图适配", "Fit all"))
    }
  }
  private var footer: some View {
    HStack(spacing: 8) {
      if let wire = edge {
        cableControls(wire)
      } else if let picked {
        pad(l("取消", "Cancel"), "xmark", false, buttonSize) { clear() }
        Text(
          picked.send
            ? l("点按目标输入端口", "Tap the destination input") : l("点按上游输出端口", "Tap a source output")
        ).foregroundStyle(mint)
      } else if !notice.isEmpty {
        Text(notice).foregroundStyle(skin.accent)
      } else if camera.overview {
        Text(l("全图 · 点按节点放大编辑", "Overview · Tap a node to zoom in and edit"))
          .foregroundStyle(skin.accent)
      } else if !connected {
        Text(l("信号尚未接通，请连接输入与输出。", "No signal path. Connect the input to the output."))
          .foregroundStyle(skin.accent)
      } else {
        Text(
          l(
            "拖动标题移动节点 · 拖线或依次点两端连接 · 点线设置增益、静音或断开 · 拖动空白平移",
            "Drag a title to move. Drag or tap ports to patch. Select a cable for gain, mute or cut."
          )
        ).foregroundStyle(skin.isLight ? skin.muted : Color.secondary)
      }
      Spacer(minLength: 0)
      Menu {
        // Canvas strokes have no accessible hit targets. Expose the same
        // selection and editor for keyboard, VoiceOver and precise touch.
        if !rig.edges.isEmpty {
          Menu(l("选择连线", "Select cable")) {
            ForEach(rig.edges, id: \.endpoints) { wire in
              Button {
                clear()
                edge = rig.edges.first { $0.endpoints == wire.endpoints }
              } label: {
                let name = labels.cable(wire)
                Text(wire.mute ? name + l(" · 已静音", " · Muted") : name)
              }
            }
          }
          Divider()
        }
        ForEach(ids, id: \.self) { id in
          Button(labels.node(id)) { focus(id) }
        }
      } label: {
        Label("\(rig.pedals.count)/12", systemImage: "scope").monospacedDigit()
          .foregroundStyle(skin.accent).frame(minHeight: buttonSize)
      }.fixedSize().accessibilityLabel(l("定位节点或选择连线", "Focus a node or select a cable"))
        .help(l("定位节点或选择连线", "Focus a node or select a cable"))
    }.font(.caption).lineLimit(2).frame(height: buttonSize)
  }
  private func cableControls(_ wire: Cable) -> some View {
    let narrow = viewport.width < 720
    return HStack(spacing: 6) {
      if !narrow {
        Text(labels.node(wire.from) + " → " + labels.node(wire.to))
          .foregroundStyle(skin.accent).accessibilityLabel(labels.cable(wire))
      }
      Slider(
        value: Binding(
          get: { edge?.gainDB ?? wire.gainDB },
          set: { value in changeCable(wire) { $0.gainDB = value } }),
        in: Cable.range, step: 0.5
      ) { editing in
        session.adjusting(editing)
      }
      .tint(skin.accent).frame(minWidth: 72, maxWidth: 180, minHeight: buttonSize)
        .accessibilityLabel(labels.cable(wire) + " " + l("连线增益", "Cable gain"))
        .accessibilityValue(String(format: "%+.1f dB", wire.gainDB))
      Text(String(format: "%+.1f dB", wire.gainDB)).monospacedDigit()
        .frame(width: 67, alignment: .trailing)
      if narrow {
        Menu {
          Text(labels.cable(wire))
          Button(wire.mute ? l("取消静音", "Unmute") : l("静音", "Mute")) {
            changeCable(wire) { $0.mute.toggle() }
          }
          Button("0 dB") { changeCable(wire) { $0.gainDB = 0 } }.disabled(wire.gainDB == 0)
          Button(l("断开", "Cut")) { cut(wire) }
        } label: {
          face("", wire.mute ? "speaker.slash.fill" : "ellipsis", wire.mute, buttonSize)
        }.menuIndicator(.hidden).fixedSize().accessibilityLabel(l("连线工具", "Cable tools"))
      } else {
        pad(
          wire.mute ? l("取消静音", "Unmute") : l("静音", "Mute"),
          wire.mute ? "speaker.slash.fill" : "speaker.wave.2", wire.mute, buttonSize
        ) { changeCable(wire) { $0.mute.toggle() } }
        pad("0 dB", "arrow.counterclockwise", false, buttonSize) {
          changeCable(wire) { $0.gainDB = 0 }
        }.disabled(wire.gainDB == 0)
        pad(l("断开", "Cut"), "scissors", false, buttonSize) { cut(wire) }
      }
    }
  }
  private func cut(_ wire: Cable) {
    var next = rig
    next.disconnect(wire)
    commit(next)
  }
  private func changeCable(_ wire: Cable, update: (inout Cable) -> Void) {
    var links = rig.edges
    guard let i = links.firstIndex(where: { $0.endpoints == wire.endpoints }) else { return }
    update(&links[i])
    guard links != rig.edges else { return }
    var next = rig
    next.links = links
    session.edit(next)
    edge = links[i]
  }
  private var connected: Bool {
    var seen: Set<String> = ["in"]
    for _ in ids {
      for wire in rig.edges where !wire.mute && seen.contains(wire.from) { seen.insert(wire.to) }
    }
    return seen.contains("out")
  }
  private func title(_ id: String) -> String {
    if id == "in" { return l("输入", "Input") }
    if id == "out" { return l("输出", "Output") }
    return rig.pedals.first { $0.id.uuidString == id }?.kind.title(s.enMode) ?? ""
  }
  private func clear() {
    selectedNode = nil
    picked = nil
    lineEnd = nil
    edge = nil
    session.adjusting(false)
    notice = ""
  }
  private func commit(_ next: GuitarRig) {
    clear()
    session.edit(next)
  }
  private func step(_ forward: Bool) {
    let previous = rig
    clear()
    session.step(forward)
    if manualView && previous.positions != rig.positions && previous.pedals.map(\.id) == rig.pedals.map(\.id) {
      // Undoing the first drag restores an empty saved map. Refresh the fallback
      // positions too, otherwise the node remains at the last dragged location.
      positions = BlueprintViewport3.layout(rig, in: viewport)
    }
    if !manualView { refit() }
  }
  private func refit() { DispatchQueue.main.async { fit(viewport) } }
  private func add(_ kind: EffectKind) {
    guard rig.pedals.count < 12 else { return }
    var next = rig
    let p = Pedal(kind: kind)
    next.addPedal(p)
    if !rig.positions.isEmpty {
      var pos = camera.world(CGPoint(x: viewport.width / 2, y: viewport.height / 2))
      while ids.contains(where: { abs(world($0).x - pos.x) < 212 && abs(world($0).y - pos.y) < 148 }
      ) { pos.y += 165 }
      next.positions[p.id.uuidString] = NodePoint(x: pos.x, y: pos.y)
    }
    commit(next)
  }
  private func arrange() {
    var next = rig
    if rig.edges.map(\.endpoints) == rig.linear.map(\.endpoints) {
      next.positions = [:]
      commit(next)
      refit()
      return
    }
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
    if b.x < a.x && abs(b.y - a.y) > 130 * zoom {
      // A wrap connects the right edge of one row to the left edge of
      // the next. Keep its return run in the clear gap between rows.
      let mid = (a.y + b.y) / 2
      let bend = min(25, abs(b.y - a.y) / 4)
      path.addCurve(
        to: CGPoint(x: a.x, y: mid), control1: CGPoint(x: a.x + bend, y: a.y),
        control2: CGPoint(x: a.x + bend, y: mid))
      path.addLine(to: CGPoint(x: b.x, y: mid))
      path.addCurve(
        to: b, control1: CGPoint(x: b.x - bend, y: mid),
        control2: CGPoint(x: b.x - bend, y: b.y))
      return path
    }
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
          style: StrokeStyle(lineWidth: edge == wire ? 4 : 2.5, dash: wire.mute ? [5, 6] : []))
      }
      if let jack = picked, let p = lineEnd {
        let start = port(jack)
        let path = jack.send ? cable(start, p) : cable(p, start)
        c.stroke(path, with: .color(accent), style: StrokeStyle(lineWidth: 3, dash: [7, 4]))
      }
    }.contentShape(Rectangle()).gesture(
      DragGesture(minimumDistance: 0, coordinateSpace: .named(space))
        .onChanged { v in
          guard zoomStart == nil else { return }
          interrupt()
          if panStart == nil { panStart = pan }
          if hypot(v.translation.width, v.translation.height) >= 4 {
            focusedNode = nil
            manualView = true
          }
          let start = panStart ?? pan
          camera.pan = CGPoint(x: start.x + v.translation.width, y: start.y + v.translation.height)
        }.onEnded { v in
          panStart = nil
          guard zoomStart == nil else { return }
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
      .overlay { Circle().stroke(color, lineWidth: 2) }
      .frame(width: 13, height: 13).padding(4).background(backing, in: Circle())
      .shadow(color: color.opacity(0.4), radius: 4)
      .frame(width: BlueprintViewport3.jackSize, height: BlueprintViewport3.jackSize)
      .contentShape(Circle())
      .gesture(
        DragGesture(minimumDistance: 0, coordinateSpace: .named(space))
          .onChanged { v in
            interrupt()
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
                .compactMap { jack -> (Jack, CGFloat)? in
                  let q = port(jack)
                  let distance = hypot(q.x - v.location.x, q.y - v.location.y)
                  return distance < 28 ? (jack, distance) : nil
                }.min { $0.1 < $1.1 }?.0
              if let other { join(pin, other) } else { clear() }
            } else if let old = picked, old.send != pin.send {
              join(old, pin)
            } else {
              edge = nil
              picked = picked == pin ? nil : pin
            }
          }
      )
      .accessibilityElement(children: .ignore)
      .accessibilityLabel(labels.node(pin.id) + " " + (pin.send ? l("输出", "Output") : l("输入", "Input")))
      .accessibilityValue(picked == pin ? l("已选择", "Selected")
        : hit ? l("已连接", "Connected") : l("未连接", "Unconnected"))
      .accessibilityAddTraits(.isButton)
      .accessibilityAction {
        if let old = picked, old.send != pin.send { join(old, pin) }
        else {
          edge = nil
          picked = picked == pin ? nil : pin
        }
      }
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
        interrupt()
        focusedNode = nil
        moving = id
        shift = v.translation
      }
      .onEnded { v in
        manualView = true
        let start = camera.screen(world(id))
        let end = camera.world(
          CGPoint(x: start.x + v.translation.width, y: start.y + v.translation.height))
        var next = rig
        // Pin the automatic layout on the first drag. Resizing must not move
        // other nodes relative to the one that was just placed by hand.
        if next.positions.isEmpty {
          next.positions = positions.mapValues { NodePoint(x: $0.x, y: $0.y) }
        }
        next.positions[id] = NodePoint(x: end.x, y: end.y)
        positions[id] = end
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
      .overlay { RoundedRectangle(cornerRadius: 11).stroke(color.opacity(0.8)) }
      .shadow(color: .black.opacity(skin.isLight ? 0.15 : 1), radius: 5, y: 4).contentShape(
        Rectangle()
      ).gesture(drag(id))
      .scaleEffect(zoom).position(screen(id)).zIndex(1)
  }
  private func selectPedal(_ id: String) {
    clear()
    selectedNode = id
  }
  private func pedal(_ p: Pedal) -> some View {
    let id = p.id.uuidString
    let index = rig.pedals.firstIndex(where: { $0.id == p.id }) ?? 0
    let paint = skin == .classic ? rgb(p.kind.color) : skin.track(index)
    let frame = RoundedRectangle(cornerRadius: skin.isCandy ? 18 : 9)
    let size = BlueprintViewport3.pedalSize
    let button = BlueprintViewport3.switchSize
    let selected = id == selectedNode && edge == nil
    return VStack(spacing: 0) {
      HStack(spacing: 4) {
        Button {
          var next = rig
          guard let i = next.pedals.firstIndex(where: { $0.id == p.id }) else { return }
          next.pedals[i].on.toggle()
          commit(next)
          selectedNode = id
        } label: {
          Image(systemName: "power").font(.system(size: 14, weight: .bold))
            .foregroundStyle(p.on ? mint : .gray).frame(width: 29, height: 29)
            .background(
              skin.isLight ? Color.white : .black.opacity(skin == .classic ? 0.4 : 0.75),
              in: Circle())
            .frame(width: button, height: button).contentShape(Rectangle())
        }
        .accessibilityLabel(labels.node(id) + " " + l("电源", "Power"))
        .accessibilityValue(p.on ? l("开", "On") : l("关", "Off"))
        HStack(spacing: 4) {
          Text(String(format: "%02d", index + 1)).font(.caption2.monospacedDigit()).opacity(0.7)
          Text(p.kind.title(s.enMode)).font(.system(size: 14, weight: .bold)).lineLimit(1).minimumScaleFactor(0.7)
          Spacer(minLength: 0)
        }.frame(height: button).contentShape(Rectangle()).gesture(drag(id))
          .onTapGesture { selectPedal(id) }
        Button {
          var next = rig
          next.removePedal(p.id)
          commit(next)
        } label: {
          Image(systemName: "xmark").font(.caption.bold()).frame(width: button, height: button)
            .contentShape(Rectangle())
        }.accessibilityLabel(l("移除", "Remove") + " " + labels.node(id))
      }.foregroundStyle(
        skin == .classic ? Color.primary : (skin.isLight ? skin.onAccent : skin.base)
      )
      .background(paint)
      if selected {
        HStack(spacing: BlueprintViewport3.dialSpacing) {
          ForEach(0..<3, id: \.self) { i in
            PatchDial(pedal: p, index: i, english: s.enMode, node: labels.node(id),
              adjusting: { session.adjusting($0) }) { value in
              guard let n = rig.pedals.firstIndex(where: { $0.id == p.id }) else { return }
              var next = rig
              next.pedals[n].values[i] = value
              session.edit(next)
            }
          }
        }.frame(height: 76)
      } else {
        Button {
          selectPedal(id)
        } label: {
          VStack(spacing: 5) {
            Image(systemName: "slider.horizontal.3").font(.title2).foregroundStyle(paint)
            Text(l("调节参数", "Parameters")).font(.caption).foregroundStyle(skin.text)
          }.frame(width: size.width - BlueprintViewport3.jackSize - 4, height: 76)
            .contentShape(Rectangle())
        }.accessibilityLabel(labels.node(id) + " " + l("调节参数", "Parameters"))
      }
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
    }.frame(width: size.width, height: size.height)
      .background(finish([0x46494d, 0x202327, 0x181a1e], [skin.surface, skin.panel]))
      .clipShape(frame)
      .overlay { frame.stroke(moving == id || selected ? skin.accent : paint, lineWidth: selected ? 2 : 1.3) }
      .shadow(color: .black.opacity(skin.isLight ? 0.12 : 0.7), radius: 5, y: 3)
      .opacity(p.on && !rig.bypass ? 1 : 0.66)
  }
}

private struct PatchDial: View {
  @Environment(\.studioSkin) private var skin
  let pedal: Pedal
  let index: Int
  let english: Bool
  let node: String
  let adjusting: (Bool) -> Void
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
    }.frame(width: BlueprintViewport3.dialWidth).lineLimit(1).minimumScaleFactor(0.7).contentShape(Rectangle())
      .gesture(
        DragGesture(minimumDistance: 2, coordinateSpace: .global).onChanged { v in
          if start == nil {
            adjusting(true)
            start = x
          }
          set(clip((start ?? x) - v.translation.height / 132, 0, 1))
        }.onEnded { _ in start = nil; adjusting(false) }
      )
      .onTapGesture(count: 2) {
        set(pedal.kind.defaults[index])
      }
      .accessibilityElement(children: .ignore)
      .accessibilityLabel(node + " " + pedal.kind.labels(english)[index])
      .accessibilityValue(pedal.kind.display(index, x))
      .accessibilityAdjustableAction { direction in
        let next = clip(x + (direction == .increment ? 0.01 : -0.01), 0, 1)
        if next != x { set(next) }
      }
  }
}
