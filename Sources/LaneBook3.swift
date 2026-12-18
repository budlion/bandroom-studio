import SwiftUI

struct LaneBook3: View {
  @Environment(\.studioSkin) private var skin
  @ObservedObject var d: Desk3
  let zoom: Int
  let rename: () -> Void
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
      let narrow = g.size.width < 600
      let header: CGFloat = narrow ? 132 : 212
      let width = max(20, g.size.width - header)
      let clock = d.score.clock
      let range = max(1, (clock.bars.count + zoom - 1) / zoom)
      let first = min((d.bar / range) * range, max(0, clock.bars.count - range))
      let start = clock.start(of: first)
      let span = clock.start(of: first + range) - start
      let scale = width / max(0.001, span)
      VStack(spacing: 0) {
        HStack(spacing: 0) {
          HStack {
            pad("", "chevron.left", false, 24) { d.seek(clock.start(of: first - range)) }
            Spacer()
            Text("\(first+1) – \(first+range)").monospacedDigit().font(.caption.bold())
            Spacer()
            pad("", "chevron.right", false, 24) {
              d.seek(clock.start(of: min(first + range, clock.bars.count - 1)))
            }
          }.padding(.horizontal, 6).frame(width: header)
          Canvas { ctx, size in
            let stride = max(1, Int(ceil(Double(range) * 37 / max(1, size.width))))
            for i in first..<(first + range) {
              let b = clock.bars[i]
              let x = (clock.beats[i] - start) * scale
              let end = (clock.beats[i + 1] - start) * scale
              if i == d.bar {
                ctx.fill(
                  Path(CGRect(x: x, y: 0, width: end - x, height: size.height)),
                  with: .color(accent.opacity(0.18)))
              }
              if (i - first) % stride == 0 {
                ctx.draw(
                  Text("\(i+1)").font(.system(size: 11, weight: .bold, design: .monospaced))
                    .foregroundColor(accent), at: CGPoint(x: x + 4, y: 10), anchor: .leading)
                if end - x > 64, !b.label.isEmpty {
                  ctx.draw(
                    Text(String(tr(b.label).prefix(4))).font(.caption2).foregroundColor(
                      textColor.opacity(0.7)), at: CGPoint(x: x + 23, y: 10), anchor: .leading)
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
        }.frame(height: 36).background(style == .classic ? rgb(0x302b23) : style.surface)
        ScrollViewReader { proxy in
          ScrollView {
            LazyVStack(spacing: 1) {
              ForEach(Array(d.score.parts.enumerated()), id: \.element.id) { i, p in
                let selected = p.id == d.focus
                let color = style.track(p.instrument)
                HStack(spacing: 0) {
                  trackHeader(p, i, narrow: narrow, style: style)
                    .frame(width: header, height: 39)
                  Canvas { ctx, size in
                    var grid = Path()
                    for i in first...(first + range) {
                      let x = (clock.beats[i] - start) * scale
                      grid.move(to: CGPoint(x: x, y: 0))
                      grid.addLine(to: CGPoint(x: x, y: 39))
                    }
                    ctx.stroke(
                      grid, with: .color(gridColor.opacity(style.isLight ? 0.17 : 0.105)),
                      lineWidth: 0.65)
                    let lo = p.notes.map(\.pitch).min() ?? 0
                    let hi = p.notes.map(\.pitch).max() ?? 0
                    for note in p.notes
                    where note.start + note.duration >= start && note.start < start + span {
                      let x = (note.start - start) * scale
                      let y = 31 - Double(note.pitch - lo) / Double(max(1, hi - lo)) * 25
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
                        height: 31)
                      ctx.fill(
                        Path(roundedRect: rect, cornerRadius: 3),
                        with: .color(color.opacity(style.isLight ? 0.18 : 0.35)))
                      ctx.draw(
                        Text(String(tr(c.name).prefix(16))).font(.caption2).foregroundColor(
                          textColor),
                        at: CGPoint(x: rect.minX + 3, y: 19), anchor: .leading)
                    }
                    for cue in p.rigCues {
                      ctx.fill(
                        Path(CGRect(x: (cue.beat - start) * scale, y: 0, width: 3, height: 7)),
                        with: .color(accent))
                    }
                  }.frame(width: width, height: 39).clipped().opacity(p.mute ? 0.25 : 1)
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
          }.onChange(of: d.focus) { _, id in proxy.scrollTo(id) }
        }
      }.overlay(alignment: .topLeading) {
        Rectangle().fill(accent.opacity(0.92)).frame(width: 1.3).offset(
          x: header + (d.at - start) * scale
        ).allowsHitTesting(false)
      }
    }.foregroundStyle(style.text)
      .background(style == .classic ? rgb(0x131614) : style.base)
      .clipShape(RoundedRectangle(cornerRadius: radius))
      .overlay(
        RoundedRectangle(cornerRadius: radius).strokeBorder(
          style == .classic ? accent.opacity(0.28) : style.outline, lineWidth: candy ? 1.6 : 1))
  }
  private func trackHeader(_ p: Part3, _ i: Int, narrow: Bool, style: StudioSkin) -> some View {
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
        if !narrow {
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
    }.padding(.trailing, 7).frame(height: 39)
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
      Text(label).bold().font(.caption).frame(width: 23, height: 23).foregroundStyle(
        on ? skin.onAccent : skin.text.opacity(0.82)
      ).background(
        on ? color : (skin.isLight ? skin.grid.opacity(0.095) : .black.opacity(0.38)),
        in: RoundedRectangle(cornerRadius: skin.isCandy ? 12 : 4))
    }.buttonStyle(StudioPress3()).motion3(on)
      .accessibilityLabel(label == "M" ? tr("静音", "Mute") : tr("独奏", "Solo")).accessibilityValue(
        on ? tr("开", "On") : tr("关", "Off"))
  }
}
