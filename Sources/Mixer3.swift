import SwiftUI

private let mixSea3 = rgb(0x6bd1bb)
private let mixBlue3 = rgb(0x88c2e0)

/// Temporarily stages the drag so one stroke becomes exactly one edit in project history.
private struct Dial3: View {
  var title: String
  var amount: Double
  var limits: ClosedRange<Double>
  var color: Color
  var reset: Double = 0
  var automated = false
  var update: (Double) -> Void
  @State private var preview: Double?
  private var span: Double { limits.upperBound - limits.lowerBound }
  private var value: Double { preview ?? amount }
  private var fraction: Double { (value - limits.lowerBound) / span }
  private var number: String {
    if title == "声像" {
      if abs(value) < 0.005 { return "C" }
      return (value < 0 ? "L" : "R") + String(Int((abs(value) * 100).rounded()))
    }
    return limits.lowerBound == 0
      ? "\(Int((value*100).rounded()))%" : String(format: "%+.1f", value)
  }
  var body: some View {
    VStack(spacing: 2) {
      ZStack {
        Circle().trim(from: 0, to: 0.75).stroke(.black, lineWidth: 3)
        Circle().trim(
          from: limits.lowerBound < 0 ? min(0.375, 0.75 * fraction) : 0,
          to: limits.lowerBound < 0 ? max(0.375, 0.75 * fraction) : 0.75 * fraction
        )
        .stroke(color, style: StrokeStyle(lineWidth: 2.7, lineCap: .round))
      }.rotationEffect(.degrees(135)).overlay {
        Circle().fill(
          LinearGradient(
            colors: [rgb(0x585858), rgb(0x272727)], startPoint: .top, endPoint: .bottom)
        )
        .padding(3).shadow(radius: 1, y: 1)
        Capsule().fill(color).frame(width: 2, height: 8).offset(y: -7).rotationEffect(
          .degrees(-135 + 270 * fraction))
      }.frame(width: 30, height: 30)
      HStack(spacing: 2) {
        Text(title).foregroundStyle(automated ? gold : Color.secondary)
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
      .help(title + "  " + number + (automated ? " · 同步偏移自动化曲线" : "") + " · 上下拖动调节，双击复位")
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
  var value: Double
  var automated: Bool
  var update: (Double) -> Void
  @State private var preview: Double?
  private var current: Double { preview ?? value }
  private var level: Double { sqrt(current / 1.5) }
  private var db: String { current <= 0 ? "−∞" : String(format: "%+.1f", 20 * log10(current)) }
  var body: some View {
    VStack(spacing: 2) {
      Text(automated ? "音量 •" : "音量").font(.system(size: 9)).foregroundStyle(
        automated ? gold : Color.secondary)
      ZStack {
        Canvas { ctx, s in
          for tick in 0...20 {
            let long = tick % 5 == 0
            let y = 10 + (s.height - 20) * CGFloat(tick) / 20
            let w: CGFloat = long ? 34 : 22
            ctx.fill(
              Path(CGRect(x: (s.width - w) / 2, y: y, width: w, height: 1)),
              with: .color(.white.opacity(long ? 0.36 : 0.16)))
          }
          let y = 10 + (s.height - 20) * (1 - sqrt(1 / 1.5))
          ctx.fill(Path(CGRect(x: 1, y: y, width: s.width - 2, height: 1)), with: .color(gold))
        }
        Capsule().fill(.black).frame(width: 6).padding(.vertical, 6)
        VStack(spacing: 0) {
          Spacer(minLength: 0)
          Capsule().fill(gold.opacity(0.8)).frame(width: 2, height: level * 100)
        }.padding(.vertical, 10)
        RoundedRectangle(cornerRadius: 3)
          .fill(
            LinearGradient(
              colors: [rgb(0xc0bbb3), rgb(0x7e7870), rgb(0x3a3937), rgb(0x76726a)],
              startPoint: .top, endPoint: .bottom)
          )
          .overlay(Rectangle().fill(.white).frame(height: 1.5)).shadow(
            color: .black.opacity(0.8), radius: 2, y: 2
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
      Text(db).font(.system(size: 10, weight: .semibold, design: .monospaced)).foregroundStyle(gold)
    }.help("音量 " + db + " dB  · 双击归零 dB" + (automated ? " · 同步偏移自动化曲线" : ""))
      .accessibilityElement(children: .ignore).accessibilityLabel("音量").accessibilityValue(
        db + " dB"
      )
      .accessibilityAdjustableAction { direction in
        update(clip(value + (direction == .increment ? 0.02 : -0.02), 0, 1.5))
      }
  }
}

private struct Strip3: View {
  let part: Part3
  let index: Int
  let current: Bool
  let others: [Part3]
  let focus: () -> Void
  let apply: (Part3) -> Void
  @State private var duck: Double?
  private var shade: Color { trackColor(part.instrument) }
  private var keyName: String { others.first(where: { $0.id == part.sidechain })?.name ?? "关闭" }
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
        .foregroundStyle(selected ? ink : Color.white.opacity(0.86))
        .background(
          selected ? color : Color.white.opacity(0.1), in: RoundedRectangle(cornerRadius: 4))
    }.buttonStyle(.plain).accessibilityLabel(title == "M" ? "静音" : "独奏").accessibilityValue(
      selected ? "开" : "关"
    )
    .help(title == "M" ? "静音" : "独奏")
  }
  private var header: some View {
    HStack(spacing: 4) {
      Button(action: focus) {
        HStack(spacing: 4) {
          Text(String(format: "%02d", index + 1)).font(
            .system(size: 10, weight: .bold, design: .monospaced)
          ).foregroundStyle(shade)
          Text(part.name).font(.system(size: 12, weight: .semibold)).lineLimit(1)
            .foregroundStyle(current ? gold : .white)
          Spacer(minLength: 0)
        }.frame(height: 26).contentShape(Rectangle())
      }.buttonStyle(.plain).help(part.name)
      toggle("M", part.mute, rgb(0xff907b)) { edit { $0.mute.toggle() } }
      toggle("S", part.solo, gold) { edit { $0.solo.toggle() } }
    }
  }
  private var controls: some View {
    HStack(spacing: 4) {
      Volume3(value: part.volume, automated: curve("volume")) { set("volume", \.volume, $0) }
      VStack(spacing: 2) {
        Dial3(title: "声像", amount: part.pan, limits: -1...1, color: shade, automated: curve("pan"))
        { set("pan", \.pan, $0) }
        Dial3(
          title: "A", amount: part.sendA, limits: 0...1, color: mixSea3, automated: curve("sendA")
        ) { set("sendA", \.sendA, $0) }
        Dial3(
          title: "B", amount: part.sendB, limits: 0...1, color: mixBlue3, automated: curve("sendB")
        ) { set("sendB", \.sendB, $0) }
      }
      VStack(spacing: 2) {
        Dial3(title: "高", amount: part.highDB, limits: -18...18, color: gold) { v in
          edit { $0.highDB = v }
        }
        Dial3(title: "中", amount: part.midDB, limits: -18...18, color: gold) { v in
          edit { $0.midDB = v }
        }
        Dial3(title: "低", amount: part.lowDB, limits: -18...18, color: gold) { v in
          edit { $0.lowDB = v }
        }
      }
    }
  }
  private var key: some View {
    VStack(spacing: 3) {
      Menu {
        Button("关闭侧链") { edit { $0.sidechain = nil } }
        ForEach(others) { other in
          Button {
            edit { p in
              p.sidechain = other.id
              if p.ducking == 0 { p.ducking = 0.4 }
            }
          } label: {
            if other.id == part.sidechain {
              Label(other.name, systemImage: "checkmark")
            } else {
              Text(other.name)
            }
          }
        }
      } label: {
        HStack(spacing: 4) {
          Text("侧链").foregroundStyle(.secondary)
          Text(keyName).lineLimit(1).foregroundStyle(
            part.sidechain == nil ? Color.secondary : mixSea3)
          Spacer(minLength: 0)
          Image(systemName: "chevron.down").font(.system(size: 9))
        }.padding(.horizontal, 6).frame(height: 22).background(
          .black.opacity(0.4), in: RoundedRectangle(cornerRadius: 4))
      }.menuStyle(.borderlessButton).menuIndicator(.hidden).help("选择触发闪避的来源轨道")
      HStack(spacing: 4) {
        Text(String(format: "%.0f%%", (duck ?? part.ducking) * 100)).monospacedDigit().frame(
          width: 31)
        Slider(value: Binding(get: { duck ?? part.ducking }, set: { duck = $0 }), in: 0...1) {
          Text("侧链深度")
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
    VStack(spacing: 6) {
      header
      controls
      key
    }.padding(.horizontal, 7).padding(.vertical, 7).frame(width: 166)
      .background(
        LinearGradient(
          colors: [current ? rgb(0x39342e) : rgb(0x303031), rgb(0x1e1e1e)], startPoint: .top,
          endPoint: .bottom), in: RoundedRectangle(cornerRadius: 8)
      )
      .overlay(alignment: .top) { Capsule().fill(shade).frame(width: 52, height: 2) }
      .overlay(
        RoundedRectangle(cornerRadius: 8).strokeBorder(
          current ? gold : Color.white.opacity(0.09), lineWidth: current ? 1.4 : 1))
  }
}

struct Mixer3: View {
  let score: Opus
  let selected: UUID
  let focus: (UUID) -> Void
  let apply: (Opus) -> Void
  var body: some View {
    ScrollViewReader { proxy in
      ScrollView(.horizontal) {
        LazyHStack(spacing: 7) {
          ForEach(Array(score.parts.enumerated()), id: \.element.id) { index, p in
            Strip3(
              part: p, index: index, current: p.id == selected,
              others: score.parts.filter { $0.id != p.id }
            ) {
              focus(p.id)
            } apply: { updated in
              guard let i = score.parts.firstIndex(where: { $0.id == updated.id }) else { return }
              var changed = score
              changed.parts[i] = updated
              apply(changed)
            }.id(p.id)
          }
        }.padding(.horizontal, 5).padding(.vertical, 5)
      }
      .onAppear { proxy.scrollTo(selected, anchor: .center) }
      .onChange(of: selected) { _, id in
        withAnimation(.easeOut(duration: 0.18)) { proxy.scrollTo(id, anchor: .center) }
      }
    }.frame(minHeight: 260, idealHeight: 268, maxHeight: 286).background(rgb(0x151515))
  }
}
