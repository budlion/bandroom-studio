import SwiftUI
import UniformTypeIdentifiers

private extension View {
  @ViewBuilder
  func pedalDrop(enabled: Bool, move: @escaping (String) -> Void) -> some View {
    #if compiler(>=6.2)
      if #available(macOS 26, iOS 26, *) {
        dropDestination(for: String.self, isEnabled: enabled) { ids, _ in
          if let id = ids.first { move(id) }
        }
      } else {
        earlierPedalDrop(enabled: enabled, move: move)
      }
    #else
      earlierPedalDrop(enabled: enabled, move: move)
    #endif
  }

  private func earlierPedalDrop(enabled: Bool, move: @escaping (String) -> Void) -> some View {
    onDrop(of: [.plainText], isTargeted: nil) { providers in
      guard enabled, let provider = providers.first, provider.canLoadObject(ofClass: NSString.self)
      else { return false }
      _ = provider.loadTransferable(type: String.self) { result in
        guard case let .success(id) = result else { return }
        DispatchQueue.main.async { move(id) }
      }
      return true
    }
  }
}

/// Keep presets local. Projects carry a full copy of their chain, independent of this library.
struct Pedalboard: View {
  @Environment(\.accessibilityReduceMotion) private var reduced
  @Environment(\.studioSkin) private var skin
  @ObservedObject var s: Studio
  @AppStorage("Bandroom.GuitarPresets.v1") private var library = Data()
  @State private var naming = false
  @State private var entry = ""
  @State private var deletion: String?
  @State private var destination: UUID?
  @State private var outputDrag = false

  private var rig: GuitarRig { s.song.rig }
  private var saved: [String: GuitarRig] {
    let decoded = try? JSONDecoder().decode([String: GuitarRig].self, from: library)
    return (decoded ?? [:]).filter { $0.value.valid }
  }
  private var names: [String] { saved.keys.sorted() }
  private var trimmed: String { entry.trimmingCharacters(in: .whitespacesAndNewlines) }
  private var presetTitle: String {
    let current = rig
    if current.links != nil { return s.l("自定义蓝图", "Blueprint") }
    if let entry = saved.first(where: { $0.value == current }) { return entry.key }
    if let p = GuitarRig.presets.first(where: {
      let ref = $0.2
      return current.links == nil && ref.source == current.source && ref.output == current.output
        && ref.pedals.count == current.pedals.count
        && zip(ref.pedals, current.pedals).allSatisfy { pair in
          pair.0.kind == pair.1.kind && pair.0.on == pair.1.on && pair.0.values == pair.1.values
        }
    }) {
      return s.l(p.0, p.1)
    }
    return s.l("自定义", "Custom")
  }
  private func store(_ name: String, _ rig: GuitarRig?) {
    var all = saved
    all[name] = rig
    if let data = try? JSONEncoder().encode(all) { library = data }
  }
  private func set(_ next: GuitarRig) {
    guard next.valid, next != rig else { return }
    s.snapshot(.rig)
    s.song.rig = next
    destination = next.pedals.first?.id
  }
  private func add(_ kind: EffectKind) {
    guard rig.pedals.count < 12 else { return }
    let p = Pedal(kind: kind)
    s.snapshot(.rig)
    s.song.rig.addPedal(p)
    destination = p.id
  }
  private func update(_ id: UUID, _ edit: (inout Pedal) -> Void) {
    guard let i = rig.pedals.firstIndex(where: { $0.id == id }) else { return }
    edit(&s.song.rig.pedals[i])
  }
  private func move(_ id: UUID, _ delta: Int) {
    guard rig.links == nil, let i = rig.pedals.firstIndex(where: { $0.id == id }),
      rig.pedals.indices.contains(i + delta)
    else { return }
    s.snapshot(.rig)
    s.song.rig.pedals.swapAt(i, i + delta)
    destination = id
  }
  var body: some View {
    VStack(spacing: 3) {
      controls.strip().frame(height: 35)
      ScrollViewReader { proxy in
        ScrollView(.horizontal) {
          HStack(spacing: 9) {
            ForEach(rig.pedals) { pedal in
              module(pedal).id(pedal.id).draggable(pedal.id.uuidString)
                .pedalDrop(enabled: rig.links == nil) { id in
                  guard rig.links == nil,
                    let from = rig.pedals.firstIndex(where: { $0.id.uuidString == id }),
                    let to = rig.pedals.firstIndex(where: { $0.id == pedal.id }), from != to
                  else { return }
                  s.snapshot(.rig)
                  var r = rig
                  let moving = r.pedals.remove(at: from)
                  r.pedals.insert(moving, at: to)
                  s.song.rig = r
                }
            }
            if rig.pedals.count < 12 {
              addMenu(large: true)
            }
          }.padding(.horizontal, 5).padding(.vertical, 3)
            .motion3(rig.pedals.map(\.id), .panel)
        }.scrollIndicators(.hidden, axes: .horizontal)
        .onChange(of: destination) { _, id in
          guard let id else { return }
          withAnimation(StudioMotion3.navigation.curve(reduced: reduced)) { proxy.scrollTo(id, anchor: .center) }
          destination = nil
        }
      }.frame(height: 144)
    }.frame(height: 182)
      .background(
        skin == .classic ? rgb(0x121110) : skin.panel,
        in: RoundedRectangle(cornerRadius: skin.radius)
      )
      .sheet(isPresented: $naming) { namePanel }
      .alert(
        s.l("删除预设？", "Delete preset?"),
        isPresented: Binding(
          get: { deletion != nil }, set: { if !$0 { deletion = nil } }
        ), presenting: deletion
      ) { name in
        Button(s.l("删除", "Delete"), role: .destructive) { store(name, nil) }
        Button(s.l("取消", "Cancel"), role: .cancel) {}
      } message: { name in
        Text(name)
      }
  }
  private var namePanel: some View {
    VStack(alignment: .leading, spacing: 15) {
      Text(s.l("保存吉他预设", "Save guitar preset")).font(.headline)
      TextField(s.l("预设名称", "Preset name"), text: $entry).studioTextField()
        .onChange(of: entry) { _, text in entry = String(text.prefix(28)) }
      HStack {
        Button(s.l("取消", "Cancel")) { naming = false }.keyboardShortcut(.cancelAction)
        Spacer()
        Button(saved[trimmed] == nil ? s.l("保存", "Save") : s.l("覆盖同名预设", "Replace existing")) {
          store(trimmed, rig)
          naming = false
        }.keyboardShortcut(.defaultAction).disabled(trimmed.isEmpty)
      }
    }.padding(22).frame(idealWidth: 355).preferredColorScheme(skin.scheme)
  }
  private var controls: some View {
    HStack(spacing: 6) {
      pad(s.l("蓝图", "Blueprint"), "point.3.connected.trianglepath.dotted", true, 28) {
        s.stop()
        s.sheet = "blueprint"
      }
      pad(
        s.l("编排", "Scenes") + (s.song.scenes.isEmpty ? "" : " · " + String(s.song.scenes.count)),
        "timeline.selection", !s.song.scenes.isEmpty && s.song.automation, 28
      ) {
        s.stop()
        s.sheet = "scenes"
      }
      pad(s.l("试听", "Test"), "play.fill", true, 28) { s.auditionRig() }
      pad(s.l("总旁通", "Bypass"), "power", rig.bypass, 28) {
        s.snapshot(.rig)
        s.song.rig.bypass.toggle()
      }
      addMenu(large: false)
      Menu {
        ForEach(GuitarSource.allCases, id: \.rawValue) { source in
          Button {
            guard source != rig.source else { return }
            s.snapshot(.rig)
            s.song.rig.source = source
          } label: {
            if source == rig.source {
              Label(source.title(s.enMode), systemImage: "checkmark")
            } else {
              Text(source.title(s.enMode))
            }
          }
        }
      } label: {
        face(rig.source.title(s.enMode), "guitars", false, 28)
      }.fixedSize()
      presetMenu
      pad(s.l("存预设", "Save preset"), "square.and.arrow.down", false, 28) {
        entry = ""
        naming = true
      }
      Text(s.l("输出", "Output")).font(.caption).foregroundStyle(skin.text)
      Slider(
        value: Binding(
          get: { rig.output },
          set: { value in
            if !outputDrag {
              s.snapshot(.rig)
              outputDrag = true
            }
            s.song.rig.output = value
          }), in: 0...1,
        onEditingChanged: { active in
          if !active { outputDrag = false }
        }
      ).frame(width: 95).tint(skin.accent)
      Text(String(format: "%+.1f dB", (rig.output - 0.5) * 24)).monospacedDigit()
        .foregroundStyle(skin.accent).font(.caption).frame(width: 65)
      Text(s.l("上下拖动旋钮 · 双击复位", "Drag vertically · Double-click to reset"))
        .foregroundStyle(skin.isLight ? skin.muted : Color.secondary).font(.caption)
    }
  }
  private var presetMenu: some View {
    Menu {
      Section(s.l("出厂预设", "Factory")) {
        ForEach(GuitarRig.presets.indices, id: \.self) { i in
          let p = GuitarRig.presets[i]
          Button(s.l(p.0, p.1)) { set(p.2) }
        }
      }
      if !names.isEmpty {
        Section(s.l("我的预设", "My presets")) {
          ForEach(names, id: \.self) { name in
            Button(name) { if let p = saved[name] { set(p) } }
          }
        }
        Menu(s.l("删除预设", "Delete preset")) {
          ForEach(names, id: \.self) { name in Button(name) { deletion = name } }
        }
      }
    } label: {
      face(
        s.l("预设 · ", "Preset · ") + String(presetTitle.prefix(18)), "slider.horizontal.3", false, 28
      )
    }.fixedSize()
  }
  private func addMenu(large: Bool) -> some View {
    Menu {
      ForEach(EffectKind.allCases, id: \.rawValue) { kind in
        Button(kind.title(s.enMode)) { add(kind) }
      }
    } label: {
      if large {
        VStack(spacing: 7) {
          Image(systemName: "plus.circle").font(.title2)
          Text(s.l("添加效果器", "Add pedal")).font(.caption)
        }.frame(width: 105, height: 131).foregroundStyle(
          skin.isLight ? skin.muted : Color.secondary
        )
        .overlay {
          RoundedRectangle(cornerRadius: 8).stroke(
            skin.outline.opacity(0.65), style: StrokeStyle(lineWidth: 1, dash: [5, 4]))
        }
      } else {
        face(s.l("添加", "Add") + "  \(rig.pedals.count)/12", "plus", false, 28)
      }
    }.fixedSize().disabled(rig.pedals.count >= 12)
  }
  private func module(_ pedal: Pedal) -> some View {
    let pos = rig.pedals.firstIndex(where: { $0.id == pedal.id }) ?? 0
    let on = pedal.on && !rig.bypass
    let paint = rgb(pedal.kind.color)
    return VStack(spacing: 0) {
      HStack(spacing: 3) {
        Text(String(format: "%02d", pos + 1)).font(
          .system(size: 11, weight: .bold, design: .monospaced)
        )
        .frame(width: 24).foregroundStyle(.white.opacity(0.75))
        Text(pedal.kind.title(s.enMode)).font(.system(size: 13, weight: .heavy))
          .lineLimit(1).minimumScaleFactor(0.8).frame(maxWidth: .infinity)
        Button {
          s.snapshot(.rig)
          s.song.rig.removePedal(pedal.id)
        } label: {
          Image(systemName: "xmark").font(.caption.bold()).frame(width: 26, height: 26)
            .contentShape(Rectangle())
        }
        .help(s.l("移除效果器", "Remove pedal"))
      }.frame(height: 27).background(.black.opacity(0.29))
      HStack(spacing: 4) {
        ForEach(0..<3, id: \.self) { i in
          let x = pedal.values[i]
          PedalDial(
            title: pedal.kind.labels(s.enMode)[i], value: x,
            readout: pedal.kind.display(i, x), reset: pedal.kind.defaults[i],
            begin: { s.snapshot(.rig) },
            change: { value in
              update(pedal.id) { $0.values[i] = value }
            })
        }
      }.frame(height: 76)
      HStack(spacing: 4) {
        Button {
          move(pedal.id, -1)
        } label: {
          Image(systemName: "chevron.left").frame(width: 35, height: 31).contentShape(Rectangle())
        }.disabled(rig.links != nil || pos == 0).opacity(pos == 0 ? 0.28 : 1).help(
          s.l("向前移", "Move earlier"))
        Button {
          s.snapshot(.rig)
          update(pedal.id) { $0.on.toggle() }
        } label: {
          HStack(spacing: 6) {
            Circle().fill(on ? rgb(0xa7ff92) : rgb(0x141612)).frame(width: 8, height: 8)
              .shadow(color: on ? .green : .clear, radius: 3)
            Circle().fill(gradient([0xe1ded9, 0x605d59, 0xe1ded9])).frame(width: 20, height: 20)
              .overlay { Circle().fill(gradient([0x858584, 0xe5e0da])).padding(4) }
              .shadow(color: .black, radius: 1, y: 1)
            Text(pedal.on ? "ON" : "OFF").font(.system(size: 10, weight: .heavy)).frame(width: 24)
          }.frame(width: 85, height: 30).contentShape(Rectangle())
        }.help(s.l("开关效果器", "Toggle pedal"))
        Button {
          move(pedal.id, 1)
        } label: {
          Image(systemName: "chevron.right").frame(width: 35, height: 31).contentShape(Rectangle())
        }.disabled(rig.links != nil || pos + 1 >= rig.pedals.count).opacity(
          pos + 1 >= rig.pedals.count ? 0.28 : 1
        )
        .help(s.l("向后移", "Move later"))
      }.font(.system(size: 12, weight: .bold)).frame(height: 33)
        .background(.black.opacity(0.2), in: Capsule())
    }
    .buttonStyle(.plain).foregroundStyle(.white)
    .frame(width: 190, height: 136).padding(.bottom, 2)
    .background { paint.overlay { gradient([0x969696, 0x383838, 0x080808]).opacity(0.42) } }
    .overlay {
      Canvas { ctx, size in
        for y in stride(from: 0.0, to: size.height, by: 3) {
          ctx.fill(
            Path(CGRect(x: 0, y: y, width: size.width, height: 0.5)),
            with: .color(.white.opacity(0.06)))
        }
      }.allowsHitTesting(false)
    }.clipShape(RoundedRectangle(cornerRadius: 8))
    .overlay { RoundedRectangle(cornerRadius: 8).stroke(.white.opacity(0.25)) }
    .saturation(on ? 1 : 0.28).opacity(on ? 1 : 0.78)
    .shadow(color: .black, radius: 1.5, y: 2)
  }
}
private struct PedalDial: View {
  let title: String
  let value: Double
  let readout: String
  let reset: Double
  let begin: () -> Void
  let change: (Double) -> Void
  @State private var initial: Double?

  var body: some View {
    VStack(spacing: 2) {
      Text(title).font(.system(size: 11, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.7)
      ZStack {
        Circle().fill(.black.opacity(0.7))
        Circle().trim(from: 0, to: 0.75).stroke(.white.opacity(0.28), lineWidth: 1.5)
          .rotationEffect(.degrees(135)).padding(2)
        Circle().trim(from: 0, to: 0.75 * value).stroke(.white, lineWidth: 1.5)
          .rotationEffect(.degrees(135)).padding(2)
        Circle().fill(gradient([0x60605e, 0x1b1b19, 0x090908])).padding(5)
          .shadow(color: .black, radius: 1, y: 1)
        Capsule().fill(.white).frame(width: 2, height: 11).offset(y: -9)
          .rotationEffect(.degrees(270 * value - 135))
      }.frame(width: 41, height: 41)
      Text(readout).lineLimit(1).minimumScaleFactor(0.68).font(
        .system(size: 10, weight: .bold, design: .monospaced)
      )
      .foregroundStyle(initial == nil ? Color.white : gold)
    }.frame(width: 56).contentShape(Rectangle())
      .gesture(
        DragGesture(minimumDistance: 3, coordinateSpace: .global)
          .onChanged { v in
            if initial == nil {
              guard abs(v.translation.height) > abs(v.translation.width) else { return }
              begin()
              initial = value
            }
            change(clip((initial ?? value) - v.translation.height / 125, 0, 1))
          }.onEnded { _ in initial = nil }
      )
      .onTapGesture(count: 2) {
        begin()
        change(reset)
      }
      .accessibilityElement(children: .ignore).accessibilityLabel(title).accessibilityValue(readout)
      .accessibilityAdjustableAction { direction in
        begin()
        change(clip(value + (direction == .increment ? 0.02 : -0.02), 0, 1))
      }
  }
}
