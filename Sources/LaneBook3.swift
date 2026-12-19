import SwiftUI

enum Ruler3 {
  static func bar(_ text: String, count: Int) -> Int? {
    guard let number = Int(text.trimmingCharacters(in: .whitespacesAndNewlines)),
          number > 0, number <= count else { return nil }
    return number - 1
  }
  // Leave room for up to three digits. Spacing is measured in points, even in mixed meters.
  static func labelFits(x: CGFloat, previous: CGFloat, width: CGFloat) -> Bool {
    x - previous >= 35 && x + 30 <= width
  }
}

/// Only the playhead and selection chrome change between notes. Keep the
/// drawing inputs here so a transport tick never rescans every note on screen.
struct LaneInk3: View, Equatable {
  let revision: UUID
  let track: UUID
  let page: Range<Int>
  let size: CGSize
  let skin: StudioSkin
  let english: Bool
  let draw: (inout GraphicsContext, CGSize) -> Void

  static func == (a: Self, b: Self) -> Bool {
    a.revision == b.revision && a.track == b.track && a.page == b.page
      && a.size == b.size && a.skin == b.skin && a.english == b.english
  }
  var body: some View { Canvas(renderer: draw) }
}

struct LaneBook3: View {
  @Environment(\.studioSkin) private var skin
  @ObservedObject var d: Desk3
  @Binding var zoom: Int
  @State private var destination = ""
  @State private var jumping = false
  let rename: () -> Void
  var landscape = false
  var compactRows = false
  var body: some View {
    let style = skin
    let accent = style.accent
    let candy = style.isCandy
    let radius = style.radius
    let textColor = style.text
    let gridColor = style.grid
    let noteOpacity = style.isLight ? 0.57 : (candy ? 0.53 : 0.46)
    let tempo = style == .classic ? rgb(0x87c5ad) : style.track(2)
    GeometryReader { g in
      let narrow = g.size.width < 600 || (landscape && g.size.width < 900)
      #if os(iOS)
        let touch = true
        let row: CGFloat = 44
      #else
        let touch = false
        let row: CGFloat = compactRows ? 32 : 39
      #endif
      let header = StudioLayout3.laneHead(width: g.size.width, touch: touch, landscape: landscape)
      let pinned = touch && narrow
      let width = max(20, g.size.width - header)
      let clock = d.score.clock
      let range = max(1, (clock.bars.count + zoom - 1) / zoom)
      let first = min((d.bar / range) * range, max(0, clock.bars.count - range))
      let start = clock.start(of: first)
      let span = clock.start(of: first + range) - start
      let scale = width / max(0.001, span)
      VStack(spacing: 0) {
        if pinned {
          HStack(spacing: 6) {
            Text(tr(d.part.name)).font(.headline).lineLimit(1).foregroundStyle(style.accent)
            Spacer(minLength: 0)
            flag("M", d.part.mute, style.isLight ? rgb(0xad3140) : rgb(0xea9372)) {
              d.change { $0.mute.toggle() }
            }
            flag("S", d.part.solo, style.accent) { d.change { $0.solo.toggle() } }
          }.padding(.horizontal, 6).frame(height: 44).background(style.panel)
        }
        HStack(spacing: 0) {
          HStack(spacing: 3) {
            if !pinned {
              pad("", "chevron.left", false, 26) { d.seek(clock.start(of: max(0, first - range))) }
              .disabled(first == 0).accessibilityLabel(tr("上一页", "Previous page"))
            }
            Spacer(minLength: 0)
            Button {
              destination = String(d.bar + 1)
              jumping = true
            } label: {
              HStack(spacing: 3) {
                // Keep all digits even when Dynamic Type leaves no room for the word "Bar".
                ViewThatFits(in: .horizontal) {
                  Text(tr("第 \(d.bar+1)", "Bar \(d.bar+1)")).fixedSize()
                  Text(String(d.bar + 1)).lineLimit(1).minimumScaleFactor(0.45)
                }.font(.caption.bold()).monospacedDigit()
                Image(systemName: "chevron.down").font(.system(size: 10, weight: .semibold))
              }.foregroundStyle(accent).frame(minWidth: pinned ? 92 : 0, minHeight: pinned ? 44 : 30).contentShape(Rectangle())
            }.buttonStyle(.plain)
              .help(tr("跳至小节和缩放", "Go to bar and zoom"))
              .accessibilityLabel(tr("跳至小节和缩放", "Go to bar and zoom"))
              .accessibilityValue("\(d.bar + 1)")
              .accessibilityIdentifier("studio.bar")
              .popover(isPresented: $jumping) { navigation(clock) }
            Spacer(minLength: 0)
            if !pinned {
              pad("", "chevron.right", false, 26) {
              d.seek(clock.start(of: min(first + range, clock.bars.count - 1)))
            }.disabled(first + range >= clock.bars.count).accessibilityLabel(tr("下一页", "Next page"))
            }
          }.padding(.horizontal, 5).frame(width: header)
          Canvas { ctx, size in
            var previous: CGFloat = -36
            for i in first..<(first + range) {
              let b = clock.bars[i]
              let x = (clock.beats[i] - start) * scale
              let end = (clock.beats[i + 1] - start) * scale
              if i == d.bar {
                ctx.fill(
                  Path(CGRect(x: x, y: 0, width: end - x, height: size.height)),
                  with: .color(accent.opacity(0.18)))
              }
              if Ruler3.labelFits(x: x, previous: previous, width: size.width) {
                previous = x
                ctx.draw(
                  Text("\(i+1)").font(.system(size: 11, weight: .bold, design: .monospaced))
                    .foregroundStyle(accent), at: CGPoint(x: x + 4, y: 10), anchor: .leading)
                if end - x > 96, !b.label.isEmpty {
                  ctx.draw(
                    Text(String(tr(b.label).prefix(4))).font(.caption2).foregroundStyle(
                      textColor.opacity(0.7)), at: CGPoint(x: x + 30, y: 10), anchor: .leading)
                }
              }
              let y: (Double) -> Double = { 27 - clip(($0 - 74) / 14, -4, 5) }
              var ramp = Path()
              ramp.move(to: CGPoint(x: x, y: y(b.bpm)))
              ramp.addLine(to: CGPoint(x: end, y: y(b.endBPM)))
              ctx.stroke(ramp, with: .color(tempo), lineWidth: 1.6)
            }
          }.frame(width: width).contentShape(Rectangle()).gesture(
            DragGesture(minimumDistance: 0).onChanged { v in d.seek(start + v.location.x / scale) })
        }.frame(height: pinned ? 44 : StudioLayout3.ruler).background(style == .classic ? rgb(0x302b23) : style.surface)
        ScrollViewReader { proxy in
          ScrollView {
            LazyVStack(spacing: 1) {
              ForEach(Array(d.score.parts.enumerated()), id: \.element.id) { i, p in
                let selected = p.id == d.focus
                let color = style.track(p.instrument)
                HStack(spacing: 0) {
                  trackHeader(p, i, narrow: narrow, pinned: pinned, style: style)
                    .frame(width: header, height: row)
                  LaneInk3(revision: d.revision, track: p.id, page: first..<(first + range),
                    size: CGSize(width: width, height: row), skin: style,
                    english: StudioLanguage.shared.english) { ctx, size in
                    var grid = Path()
                    for i in first...(first + range) {
                      let x = (clock.beats[i] - start) * scale
                      grid.move(to: CGPoint(x: x, y: 0))
                      grid.addLine(to: CGPoint(x: x, y: row))
                    }
                    ctx.stroke(
                      grid, with: .color(gridColor.opacity(style.isLight ? 0.17 : 0.105)),
                      lineWidth: 0.65)
                    var lo = p.notes.first?.pitch ?? 0, hi = lo
                    for note in p.notes {
                      lo = min(lo, note.pitch)
                      hi = max(hi, note.pitch)
                    }
                    for note in p.notes
                    where note.start + note.duration >= start && note.start < start + span {
                      let x = (note.start - start) * scale
                      let y = row - 8 - Double(note.pitch - lo) / Double(max(1, hi - lo)) * (row - 14)
                      let w = max(1.6, note.duration * scale - 0.45)
                      ctx.fill(
                        Path(
                          roundedRect: CGRect(x: x, y: y, width: w, height: candy ? 4.6 : 3.4),
                          cornerRadius: candy ? 2.3 : 0.8),
                        with: .color(
                          color.opacity(min(1, noteOpacity + Double(note.velocity) / 235))))
                    }
                    for c in p.clips where c.enabled {
                      let end = clock.beat(clock.seconds(c.start) + c.duration)
                      let rect = CGRect(
                        x: (c.start - start) * scale, y: 4, width: (end - c.start) * scale,
                        height: row - 8)
                      ctx.fill(
                        Path(roundedRect: rect, cornerRadius: 3),
                        with: .color(color.opacity(style.isLight ? 0.18 : 0.35)))
                      ctx.draw(
                        Text(String(tr(c.name).prefix(16))).font(.caption2).foregroundStyle(
                          textColor),
                        at: CGPoint(x: rect.minX + 3, y: row / 2), anchor: .leading)
                    }
                    for cue in p.rigCues {
                      ctx.fill(
                        Path(CGRect(x: (cue.beat - start) * scale, y: 0, width: 3, height: 7)),
                        with: .color(accent))
                    }
                  }.equatable().frame(width: width, height: row).clipped().opacity(p.mute ? 0.25 : 1)
                    .background(
                      selected
                        ? color.opacity(candy ? 0.19 : 0.115)
                        : gridColor.opacity(i % 2 == 0 ? 0.032 : 0.013)
                    )
                    .contentShape(Rectangle()).onTapGesture { point in
                      d.focus = p.id
                      d.seek(start + point.x / scale)
                    }
                }.id(p.id)
              }
            }
          }.onChange(of: d.focus, initial: true) { _, id in proxy.scrollTo(id) }
        }
      }.overlay(alignment: .topLeading) {
        Rectangle().fill(accent.opacity(0.92)).frame(width: 1.3).padding(.top, pinned ? 44 : 0).offset(
          x: header + (d.at - start) * scale
        ).allowsHitTesting(false)
      }
    }.foregroundStyle(style.text)
      .background(style == .classic ? rgb(0x131614) : style.base)
      .clipShape(RoundedRectangle(cornerRadius: radius))
      .overlay {
        RoundedRectangle(cornerRadius: radius).strokeBorder(
          style == .classic ? accent.opacity(0.28) : style.outline, lineWidth: candy ? 1.6 : 1)
      }
  }
  private func navigation(_ clock: BeatClock3) -> some View {
    let count = clock.bars.count
    let target = Ruler3.bar(destination, count: count)
    return VStack(alignment: .leading, spacing: 12) {
      Text(tr("跳至小节", "Go to bar")).font(.headline)
      HStack {
        TextField("1–\(count)", text: $destination).studioTextField()
          #if os(iOS)
            .keyboardType(.numberPad)
          #endif
          .onSubmit { jump(clock) }
        Text("/ \(count)").monospacedDigit()
        Button(tr("跳转", "Go")) { jump(clock) }
          .buttonStyle(.borderedProminent).disabled(target == nil)
      }
      if target == nil {
        Text(tr("请输入 1 到 \(count) 的整数", "Enter a bar from 1 to \(count)")).font(.caption)
      }
      HStack {
        let page = max(1, (count + zoom - 1) / zoom)
        Button(tr("上一页", "Previous page")) {
          d.seek(clock.start(of: max(0, (d.bar / page - 1) * page)))
          jumping = false
        }.disabled(d.bar < page)
        Button(tr("下一页", "Next page")) {
          d.seek(clock.start(of: min(count - 1, (d.bar / page + 1) * page)))
          jumping = false
        }.disabled((d.bar / page + 1) * page >= count)
      }.buttonStyle(.bordered)
      Divider()
      HStack {
        Button(tr("全曲", "Fit song")) { zoom = 1 }.disabled(zoom == 1)
        Spacer()
        Stepper("×\(zoom)", onIncrement: zoom < min(64, count) ? { zoom *= 2 } : nil,
          onDecrement: zoom > 1 ? { zoom /= 2 } : nil)
          .accessibilityLabel(tr("时间轴缩放", "Timeline zoom"))
      }.buttonStyle(.bordered)
    }.frame(width: 221).padding().presentationCompactAdaptation(.popover)
  }

  private func jump(_ clock: BeatClock3) {
    guard let index = Ruler3.bar(destination, count: clock.bars.count) else { return }
    d.seek(clock.start(of: index))
    jumping = false
  }

  private func trackHeader(_ p: Part3, _ i: Int, narrow: Bool, pinned: Bool, style: StudioSkin) -> some View {
    let selected = p.id == d.focus
    let color = style.track(p.instrument)
    let candy = style.isCandy
    let fill =
      style == .classic
      ? (selected ? rgb(0x455244) : rgb(0x2c2925))
      : (selected ? style.selected : style.panel)
    return HStack(spacing: narrow ? 3 : (candy ? 4 : 6)) {
      RoundedRectangle(cornerRadius: candy ? 2 : 0).fill(color).frame(width: 4)
      if !narrow {
        if candy {
          CandyBuddy(kind: i % 3).frame(width: 28, height: 28)
            .accessibilityHidden(true).onTapGesture { d.focus = p.id }
        } else {
          Text(String(format: "%02d", i + 1)).font(.caption.monospacedDigit())
            .foregroundStyle(color)
        }
      }
      VStack(alignment: .leading, spacing: 1) {
        Text(tr(p.name)).font(
          .system(size: 13, weight: .semibold, design: candy ? .rounded : .default)
        )
        .lineLimit(1).accessibilityLabel(tr("第 \(i+1) 轨，\(p.name)", "Track \(i+1), \(tr(p.name))"))
        if !narrow && !compactRows {
          Text(subtitle(p)).font(.system(size: 10))
            .foregroundStyle(style == .classic ? Color.secondary : style.muted)
            .lineLimit(1)
        }
      }.frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
        .onTapGesture(count: 2) {
          d.focus = p.id
          rename()
        }
        .onTapGesture { d.focus = p.id }
        .help(tr(p.name) + " · " + subtitle(p))
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { d.focus = p.id }
      if pinned {
        if p.mute || p.solo {
          Text((p.mute ? "M" : "") + (p.solo ? "S" : "")).font(.caption2.bold())
            .foregroundStyle(style.accent)
        }
      } else {
        flag("M", p.mute, style.isLight ? rgb(0xad3140) : rgb(0xea9372)) {
        var v = p
        v.mute.toggle()
        d.apply(v)
      }
      flag("S", p.solo, style.accent) {
        var v = p
        v.solo.toggle()
        d.apply(v)
      }
      }
    }.padding(.trailing, 5).frame(maxHeight: .infinity)
      .background { RoundedRectangle(cornerRadius: candy ? 8 : 0).fill(fill).motion3(selected) }
  }
  func subtitle(_ p: Part3) -> String {
    let text =
      p.instrument == 4
      ? tr("音频", "Audio")
      : p.instrument == 0
        ? tr(p.piano.title(false), p.piano.title(true))
        : (cn[p.instrument] == p.name
          ? tr(family(p.instrument, false), family(p.instrument, true))
          : tr(cn[p.instrument], en[p.instrument]))
    return text + (p.zones.isEmpty ? "" : tr(" · 实录", " · Sampled"))
      + (p.rig.pedals.isEmpty ? "" : " · FX")
      + (p.au == nil && p.auInstrument == nil ? "" : " · AU")
  }
  func flag(_ label: String, _ on: Bool, _ color: Color, action: @escaping () -> Void) -> some View
  {
    Button(action: action) {
      Text(label).bold().font(.caption).lineLimit(1).minimumScaleFactor(0.45)
        .frame(width: 19, height: 19).padding(2).foregroundStyle(
        on ? skin.onAccent : skin.text.opacity(0.82)
      ).background(
        on ? color : (skin.isLight ? skin.grid.opacity(0.095) : .black.opacity(0.38)),
        in: RoundedRectangle(cornerRadius: skin.isCandy ? 12 : 4))
        #if os(iOS)
          .frame(width: 44, height: 44).contentShape(Rectangle())
        #endif
    }.buttonStyle(StudioPress3()).motion3(on)
      .accessibilityLabel(label == "M" ? tr("静音", "Mute") : tr("独奏", "Solo")).accessibilityValue(
        on ? tr("开", "On") : tr("关", "Off"))
  }
}
