import SwiftUI

/// Temporarily stages the drag so one stroke becomes exactly one edit in project history.
private struct Dial3: View {
  @Environment(\.studioSkin) private var skin
  var title: String
  var amount: Double
  var limits: ClosedRange<Double>
  var color: Color
  var reset: Double = 0
  var automated = false
  var isPan = false
  var update: (Double) -> Void
  @State private var preview: Double?
  private var span: Double { limits.upperBound - limits.lowerBound }
  private var value: Double { preview ?? amount }
  private var fraction: Double { (value - limits.lowerBound) / span }
  private var number: String {
    if isPan {
      if abs(value) < 0.005 { return "C" }
      return (value < 0 ? "L" : "R") + String(Int((abs(value) * 100).rounded()))
    }
    return limits.lowerBound == 0
      ? "\(Int((value*100).rounded()))%" : String(format: "%+.1f", value)
  }
  var body: some View {
    let dial =
      skin == .classic
      ? [rgb(0x585858), rgb(0x272727)] : [skin.selected, skin.panel]
    VStack(spacing: 2) {
      ZStack {
        Circle().trim(from: 0, to: 0.75)
          .stroke(skin.isLight ? skin.outline : Color.black, lineWidth: 3)
        Circle().trim(
          from: limits.lowerBound < 0 ? min(0.375, 0.75 * fraction) : 0,
          to: limits.lowerBound < 0 ? max(0.375, 0.75 * fraction) : 0.75 * fraction
        )
        .stroke(color, style: StrokeStyle(lineWidth: 2.7, lineCap: .round))
      }.rotationEffect(.degrees(135)).overlay {
        Circle().fill(
          LinearGradient(
            colors: dial, startPoint: .top, endPoint: .bottom)
        )
        .padding(3).shadow(radius: 1, y: 1)
        Capsule().fill(color).frame(width: 2, height: 8).offset(y: -7).rotationEffect(
          .degrees(-135 + 270 * fraction))
      }.frame(width: 30, height: 30)
      HStack(spacing: 2) {
        Text(title).foregroundStyle(
          automated ? skin.accent : (skin.isLight ? skin.muted : Color.secondary))
        Text(number).monospacedDigit()
      }.font(.system(size: 9, weight: .medium)).lineLimit(1).minimumScaleFactor(0.8)
    }.frame(width: 49, height: 47).contentShape(Rectangle())
      .gesture(
        DragGesture(minimumDistance: 3).onChanged { drag in
          let raw = amount - Double(drag.translation.height) / 130 * span
          preview = clip(abs(raw) < span / 160 ? 0 : raw, limits.lowerBound, limits.upperBound)
        }.onEnded { _ in
          if let preview, preview != amount { update(preview) }
          preview = nil
        }
      )
      .onTapGesture(count: 2) { if amount != reset { update(reset) } }
      .help(
        title + "  " + number
          + (automated ? tr(" · 同步偏移自动化曲线", " · Offsets the automation curve") : "")
          + tr(" · 上下拖动调节，双击复位", " · Drag vertically to adjust, double-click to reset")
      )
      .accessibilityElement(children: .ignore).accessibilityLabel(title).accessibilityValue(number)
      .accessibilityAdjustableAction { direction in
        update(
          clip(
            amount + (direction == .increment ? 1 : -1) * span / 100, limits.lowerBound,
            limits.upperBound))
      }
  }
}

private struct Volume3: View {
  @Environment(\.studioSkin) private var skin
  var value: Double
  var automated: Bool
  var update: (Double) -> Void
  @State private var preview: Double?
  private var current: Double { preview ?? value }
  private var level: Double { sqrt(current / 1.5) }
  private var db: String { current <= 0 ? "−∞" : String(format: "%+.1f", 20 * log10(current)) }
  var body: some View {
    let rulerColor = skin.grid
    let grip =
      skin == .classic
      ? [rgb(0xc0bbb3), rgb(0x7e7870), rgb(0x3a3937), rgb(0x76726a)]
      : [skin.track(3), skin.track(1)]
    VStack(spacing: 2) {
      Text(automated ? tr("音量 •", "Vol •") : tr("音量", "Volume")).font(.system(size: 9))
        .foregroundStyle(
          automated ? skin.accent : (skin.isLight ? skin.muted : Color.secondary))
      ZStack {
        Canvas { ctx, s in
          for tick in 0...20 {
            let long = tick % 5 == 0
            let y = 10 + (s.height - 20) * CGFloat(tick) / 20
            let w: CGFloat = long ? 34 : 22
            ctx.fill(
              Path(CGRect(x: (s.width - w) / 2, y: y, width: w, height: 1)),
              with: .color(rulerColor.opacity(long ? 0.36 : 0.16)))
          }
          let y = 10 + (s.height - 20) * (1 - sqrt(1 / 1.5))
          ctx.fill(
            Path(CGRect(x: 1, y: y, width: s.width - 2, height: 1)), with: .color(skin.accent))
        }
        Capsule().fill(skin.isLight ? skin.outline : Color.black).frame(width: 6).padding(
          .vertical, 6)
        VStack(spacing: 0) {
          Spacer(minLength: 0)
          Capsule().fill(skin.accent.opacity(0.8)).frame(width: 2, height: level * 100)
        }.padding(.vertical, 10)
        RoundedRectangle(cornerRadius: skin.isCandy ? 9 : 3)
          .fill(
            LinearGradient(
              colors: grip,
              startPoint: .top, endPoint: .bottom)
          )
          .overlay {
            Rectangle().fill(skin == .classic ? Color.white : skin.base)
              .frame(height: 1.5)
          }.shadow(
            color: .black.opacity(skin.isLight ? 0.18 : 0.8), radius: 2, y: 2
          )
          .frame(width: 27, height: 18).offset(y: (0.5 - level) * 100)
      }.frame(width: 40, height: 120).contentShape(Rectangle())
        .gesture(
          DragGesture(minimumDistance: 2).onChanged { d in
            let f = clip(sqrt(value / 1.5) - Double(d.translation.height) / 100, 0, 1)
            preview = abs(f * f * 1.5 - 1) < 0.018 ? 1 : f * f * 1.5
          }.onEnded { _ in
            if let preview, preview != value { update(preview) }
            preview = nil
          }
        )
        .onTapGesture(count: 2) { if value != 1 { update(1) } }
      Text(db).font(.system(size: 10, weight: .semibold, design: .monospaced)).foregroundStyle(
        skin.accent)
    }.help(
      tr("音量 ", "Volume ") + db + tr(" dB  · 双击归零 dB", " dB · Double-click for unity gain")
        + (automated ? tr(" · 同步偏移自动化曲线", " · Offsets the automation curve") : "")
    )
    .accessibilityElement(children: .ignore).accessibilityLabel(tr("音量", "Volume"))
    .accessibilityValue(
      db + " dB"
    )
    .accessibilityAdjustableAction { direction in
      update(clip(value + (direction == .increment ? 0.02 : -0.02), 0, 1.5))
    }
  }
}

private struct Strip3: View {
  @Environment(\.studioSkin) private var skin
  let part: Part3
  let index: Int
  let current: Bool
  let sources: [Part3]
  let narrow: Bool
  @State private var expanded = false
  let focus: () -> Void
  let apply: (Part3) -> Void
  @State private var duck: Double?
  private var shade: Color { skin.track(part.instrument) }
  private var mixSea3: Color { skin == .classic ? rgb(0x6bd1bb) : skin.track(2) }
  private var mixBlue3: Color { skin == .classic ? rgb(0x88c2e0) : skin.track(3) }
  private var keyName: String {
    sources.first(where: { $0.id == part.sidechain })?.name ?? tr("关闭", "Off")
  }
  private func edit(_ action: (inout Part3) -> Void) {
    var p = part
    action(&p)
    apply(p)
  }
  private func curve(_ key: String) -> Bool { part.curves[key]?.isEmpty == false }
  // With automation enabled the renderer reads curve values instead of the static knob.
  // Trim the lane by the same amount, preserving point timing and interpolation.
  private func set(_ key: String, _ path: WritableKeyPath<Part3, Double>, _ value: Double) {
    edit { p in
      let delta = value - p[keyPath: path]
      p[keyPath: path] = value
      if let lane = p.curves[key], !lane.isEmpty {
        let bounds = Part3.range(key)
        p.curves[key] = lane.map { k in
          var next = k
          next.value = clip(k.value + delta, bounds.lowerBound, bounds.upperBound)
          return next
        }
      }
    }
  }
  private func toggle(
    _ title: String, _ selected: Bool, _ color: Color, _ action: @escaping () -> Void
  ) -> some View {
    Button(action: action) {
      Text(title).font(.system(size: 11, weight: .bold)).frame(width: 24, height: 22)
        .foregroundStyle(selected ? skin.onAccent : skin.text.opacity(0.86))
        .background(
          selected ? color : skin.grid.opacity(0.1),
          in: RoundedRectangle(cornerRadius: skin.isCandy ? 12 : 4))
        #if os(iOS)
          .frame(width: 44, height: 44).contentShape(Rectangle())
        #endif
    }.buttonStyle(StudioPress3()).motion3(selected).accessibilityLabel(title == "M" ? tr("静音", "Mute") : tr("独奏", "Solo"))
      .accessibilityValue(
        selected ? tr("开", "On") : tr("关", "Off")
      )
      .help(title == "M" ? tr("静音", "Mute") : tr("独奏", "Solo"))
  }
  private var header: some View {
    HStack(spacing: 4) {
      Button(action: focus) {
        HStack(spacing: 4) {
          Text(String(format: "%02d", index + 1)).font(
            .system(size: 10, weight: .bold, design: .monospaced)
          ).foregroundStyle(shade)
          Text(tr(part.name)).font(.system(size: 12, weight: .semibold)).lineLimit(1)
            .foregroundStyle(current ? skin.accent : skin.text)
          Spacer(minLength: 0)
        }.frame(height: 26).contentShape(Rectangle())
      }.buttonStyle(.plain).help(tr(part.name))
      toggle("M", part.mute, skin.isLight ? rgb(0xad3140) : rgb(0xff907b)) {
        edit { $0.mute.toggle() }
      }
      toggle("S", part.solo, skin.accent) { edit { $0.solo.toggle() } }
    }
  }
  private var narrowStrip: some View {
    VStack(spacing: 3) {
      Button(action: focus) {
        Text(tr(part.name)).lineLimit(1).frame(maxWidth: .infinity)
          .font(.system(size: 12, weight: .semibold)).foregroundStyle(current ? skin.accent : skin.text)
      }.buttonStyle(.plain).help(tr(part.name))
      HStack(spacing: 4) {
        Volume3(value: part.volume, automated: curve("volume")) { set("volume", \.volume, $0) }
        VStack(spacing: 7) {
          Dial3(title: tr("声像", "Pan"), amount: part.pan, limits: -1...1, color: shade,
            automated: curve("pan"), isPan: true) { set("pan", \.pan, $0) }
          toggle("M", part.mute, mixSea3) { edit { $0.mute.toggle() } }
          toggle("S", part.solo, skin.accent) { edit { $0.solo.toggle() } }
        }
      }
      Button {
        expanded = true
      } label: {
        Label(tr("详情", "Details"), systemImage: "slider.horizontal.3").font(.caption)
      }.buttonStyle(.plain).foregroundStyle(shade)
        .popover(isPresented: $expanded) {
          VStack(spacing: 8) {
            Text(tr(part.name)).font(.headline)
            controls
            key
          }.frame(width: 170).padding().background(skin.panel)
            .presentationCompactAdaptation(.popover)
        }
    }
  }
  private var controls: some View {
    HStack(spacing: 4) {
      Volume3(value: part.volume, automated: curve("volume")) { set("volume", \.volume, $0) }
      VStack(spacing: 2) {
        Dial3(
          title: tr("声像", "Pan"), amount: part.pan, limits: -1...1, color: shade,
          automated: curve("pan"), isPan: true
        ) { set("pan", \.pan, $0) }
        Dial3(
          title: "A", amount: part.sendA, limits: 0...1, color: mixSea3, automated: curve("sendA")
        ) { set("sendA", \.sendA, $0) }
        Dial3(
          title: "B", amount: part.sendB, limits: 0...1, color: mixBlue3, automated: curve("sendB")
        ) { set("sendB", \.sendB, $0) }
      }
      VStack(spacing: 2) {
        Dial3(title: tr("高", "Hi"), amount: part.highDB, limits: -18...18, color: skin.accent) {
          v in
          edit { $0.highDB = v }
        }
        Dial3(title: tr("中", "Mid"), amount: part.midDB, limits: -18...18, color: skin.accent) {
          v in
          edit { $0.midDB = v }
        }
        Dial3(title: tr("低", "Lo"), amount: part.lowDB, limits: -18...18, color: skin.accent) { v in
          edit { $0.lowDB = v }
        }
      }
    }
  }
  private var key: some View {
    VStack(spacing: 3) {
      Menu {
        Button(tr("关闭侧链", "Disable sidechain")) { edit { $0.sidechain = nil } }
        ForEach(sources.filter { $0.id != part.id }) { other in
          Button {
            edit { p in
              p.sidechain = other.id
              if p.ducking == 0 { p.ducking = 0.4 }
            }
          } label: {
            if other.id == part.sidechain {
              Label(tr(other.name), systemImage: "checkmark")
            } else {
              Text(tr(other.name))
            }
          }
        }
      } label: {
        HStack(spacing: 4) {
          Text(tr("侧链", "Sidechain")).foregroundStyle(skin.isLight ? skin.muted : Color.secondary)
          Text(tr(keyName)).lineLimit(1).foregroundStyle(
            part.sidechain == nil ? (skin.isLight ? skin.muted : Color.secondary) : mixSea3)
          Spacer(minLength: 0)
          Image(systemName: "chevron.down").font(.system(size: 9))
        }.padding(.horizontal, 6).frame(height: 22).background(
          skin.isLight ? skin.grid.opacity(0.06) : .black.opacity(0.4),
          in: RoundedRectangle(cornerRadius: 4))
      }.menuStyle(StudioMenuStyle3()).menuIndicator(.hidden).help(
        tr("选择触发闪避的来源轨道", "Select a sidechain source"))
      HStack(spacing: 4) {
        Text(String(format: "%.0f%%", (duck ?? part.ducking) * 100)).monospacedDigit().frame(
          width: 31)
        Slider(value: Binding(get: { duck ?? part.ducking }, set: { duck = $0 }), in: 0...1) {
          Text(tr("侧链深度", "Ducking depth"))
        } onEditingChanged: { active in
          if !active, let v = duck {
            edit { $0.ducking = v }
            duck = nil
          }
        }.labelsHidden().tint(mixSea3).controlSize(.small)
      }.disabled(part.sidechain == nil).opacity(part.sidechain == nil ? 0.45 : 1).frame(height: 20)
    }.font(.system(size: 10, weight: .medium))
  }
  var body: some View {
    let colors =
      skin == .classic
      ? [current ? rgb(0x39342e) : rgb(0x303031), rgb(0x1e1e1e)]
      : [current ? skin.selected : skin.surface, skin.panel]
    let corners = RoundedRectangle(cornerRadius: skin.isCandy ? 16 : 8)
    VStack(spacing: 6) {
      if narrow { narrowStrip } else {
        header
        controls
        key
      }
    }.padding(.horizontal, 7).padding(.vertical, 7)
      .frame(width: narrow ? StudioLayout3.strip : Mixer3.stripWidth)
      .background(
        LinearGradient(
          colors: colors, startPoint: .top, endPoint: .bottom), in: corners
      )
      .overlay(alignment: .top) {
        Capsule().fill(shade).frame(width: 52, height: skin.isCandy ? 4 : 2)
      }
      .overlay {
        corners.strokeBorder(
          current ? skin.accent : (skin.isLight ? skin.outline : Color.white.opacity(0.09)),
          lineWidth: current ? 1.4 : 1).motion3(current)
      }
  }
}

struct Mixer3: View, Equatable {
  #if os(iOS)
    static let stripWidth: CGFloat = 206
  #else
    static let stripWidth: CGFloat = 166
  #endif
  static let spacing = StudioLayout3.stripGap
  var narrow = false
  @Environment(\.accessibilityReduceMotion) private var reduced
  @Environment(\.studioSkin) private var skin
  let score: Opus
  let selected: UUID
  private let desk: Desk3
  private let revision: UUID
  private let english: Bool

  init(narrow: Bool = false, desk: Desk3) {
    self.narrow = narrow
    self.desk = desk
    score = desk.score
    selected = desk.focus
    revision = desk.revision
    english = StudioLanguage.shared.english
  }

  // The owner observes the desk. Scrubbing and temporary tools leave the
  // mixer snapshot unchanged. Send fader writes to the current document.
  static func == (a: Self, b: Self) -> Bool {
    a.desk === b.desk && a.revision == b.revision && a.selected == b.selected
      && a.narrow == b.narrow && a.english == b.english
  }

  var body: some View {
    ScrollViewReader { proxy in
      ScrollView(.horizontal) {
        LazyHStack(spacing: Self.spacing) {
          ForEach(Array(score.parts.enumerated()), id: \.element.id) { index, p in
            Strip3(
              part: p, index: index, current: p.id == selected,
              sources: score.parts, narrow: narrow
            ) {
              desk.focus = p.id
            } apply: { updated in
              desk.apply(updated)
            }.id(p.id)
          }
        }.scrollTargetLayout().padding(.horizontal, 5).padding(.vertical, 5)
      }
      .scrollTargetBehavior(.viewAligned)
      .onAppear { proxy.scrollTo(selected, anchor: .center) }
      .onChange(of: selected) { _, id in
        withAnimation(StudioMotion3.navigation.curve(reduced: reduced)) { proxy.scrollTo(id, anchor: .center) }
      }
    }.frame(minHeight: narrow ? 212 : 260, idealHeight: narrow ? 214 : 268, maxHeight: 286)
      .background(skin == .classic ? rgb(0x151515) : skin.base)
  }
}
