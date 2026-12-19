import SwiftUI

let icons = ["pianokeys", "guitars", "waveform", "music.note.list", "mic.fill"]
struct Timeline: View {
  @ObservedObject var s: Studio
  @Environment(\.studioSkin) private var skin
  let width: CGFloat, small: Bool, rows: Int
  var h: CGFloat { small ? 39 : (s.showBoard && s.mode == 0 && s.track == 1) ? 34 : 41 }
  var classical: Bool { s.song.genre == .classical }
  var left: CGFloat { small ? 125 : 222 }
  var w: CGFloat {
    clip(max(58, (width - left - 8) / CGFloat(min(16, s.song.bars))) * s.zoom, 44, 176)
  }
  var tracks: [Int] {
    Array(s.song.tracks.dropFirst(min(s.page, max(0, s.song.tracks.count - rows))).prefix(rows))
  }
  var body: some View {
    VStack(spacing: 6) {
      HStack(spacing: 6) {
        VStack(spacing: 0) {
          if s.song.tracks.count > rows {
            HStack {
              pad("", "chevron.up", false, 25) { s.page = max(0, s.page - 1) }
              Text("\(min(s.page,s.song.tracks.count-rows)+1) / \(s.song.tracks.count)")
              pad("", "chevron.down", false, 25) {
                s.page = min(s.song.tracks.count - rows, s.page + 1)
              }
            }
          } else {
            Text(s.l("段落 · 点击循环", "Section · Loop")).frame(height: 26)
          }
          Text(s.l("音轨    静音 / 独奏", "Track    Mute / Solo")).frame(height: 28)
          ForEach(tracks, id: \.self) { t in head(t) }
        }.font(.caption).foregroundStyle(.secondary).frame(width: left)
        ScrollViewReader { proxy in
          ScrollView(.horizontal) {
            VStack(alignment: .leading, spacing: 0) {
              HStack(spacing: 0) {
                ForEach(s.song.markers.indices, id: \.self) { i in
                  let a = s.song.markers[i]
                  let b = (s.song.markers + [s.song.bars])[i + 1]
                  Button {
                    s.stop()
                    s.setStageLoop(true, range: a...(b - 1))
                    s.select(s.track, a)
                  } label: {
                    HStack {
                      Text(String(format: "%02d", i + 1)).foregroundStyle(.secondary)
                      Text(s.sectionName(i))
                      Spacer(minLength: 0)
                      Image(systemName: "repeat")
                    }.lineLimit(1).padding(.horizontal, 6).frame(
                      width: w * CGFloat(b - a) - 2, height: 26
                    ).background(
                      skin == .classic ? rgb(classical ? 0x274238 : 0x512620) : skin.selected,
                      in: RoundedRectangle(cornerRadius: skin.isCandy ? 11 : 5))
                  }.frame(width: w * CGFloat(b - a))
                }
              }
              HStack(spacing: 0) {
                ForEach(0..<s.song.bars, id: \.self) { b in
                  Button {
                    s.select(s.track, b)
                  } label: {
                    Text("\(b+1) " + s.song.chords[b]).lineLimit(1).frame(width: w, height: 28)
                      .background(b == s.bar ? skin.accent.opacity(0.2) : .clear)
                  }.id(b)
                }
              }
              ForEach(tracks, id: \.self) { t in lane(t) }
            }.padding(.vertical, 2)
          }.scrollIndicators(.hidden, axes: .horizontal)
            .background(skin.base, in: RoundedRectangle(cornerRadius: 6))
            .onChange(of: s.bar) { _, b in if s.follow { proxy.scrollTo(b) } }
        }
      }
      if small {
        HStack {
          Text(s.name(s.track))
          fader(s.track)
          Text("\(Int(s.song.volume[s.track]*100))%")
        }
      }
      controls.strip()
    }
  }
  func fader(_ t: Int) -> some View {
    Fader(
      value: Binding(
        get: { s.song.volume.indices.contains(t) ? s.song.volume[t] : 0 },
        set: {
          guard s.song.volume.indices.contains(t) else { return }
          s.song.volume[t] = $0
        }), begin: { s.snapshot(.mix) })
  }
  func head(_ t: Int) -> some View {
    HStack(spacing: 3) {
      Button {
        s.select(t, s.bar)
      } label: {
        HStack {
          if !small {
            if skin.isCandy {
              CandyBuddy(kind: t % 3).frame(width: 23, height: 23)
            } else {
              Image(systemName: t < 5 ? icons[t] : "music.note")
            }
          }
          Text(s.name(t)).lineLimit(1).minimumScaleFactor(0.65)
        }
        .font(
          .system(
            size: 13, weight: .bold,
            design: skin == .classic && !classical ? .default : skin.heading)
        ).frame(
          maxWidth: .infinity
        ).frame(height: h - 5)
        .foregroundStyle(skin.track(t)).background(
          s.track == t ? skin.track(t).opacity(0.15) : .clear, in: RoundedRectangle(cornerRadius: 6)
        )
      }
      pad("M", "", s.song.mute[t], 29) {
        s.snapshot(.mix)
        s.song.mute[t].toggle()
      }
      pad("S", "", s.song.solo[t], 29) {
        s.snapshot(.mix)
        s.song.solo[t].toggle()
      }
      if !small { fader(t).frame(width: 64) }
    }.frame(height: h)
  }
  func lane(_ t: Int) -> some View {
    let notes = s.song.events.filter { $0.t == t }
    let mn = notes.map(\.n).min() ?? 0
    let mx = notes.map(\.n).max() ?? 1
    return LazyHStack(spacing: 0) {
      ForEach(0..<((s.song.bars + 5) / 6), id: \.self) { index in
        let first = index * 6
        let last = min(first + 6, s.song.bars)
        Canvas { c, size in
          for b in first..<last {
            let x = CGFloat(b - first) * w
            let rect = CGRect(x: x + 1, y: 1, width: w - 3, height: h - 3)
            let box = Path(roundedRect: rect, cornerRadius: skin.isCandy ? 10 : 5)
            c.fill(
              box,
              with: .color(skin == .classic ? rgb(classical ? 0x1d2923 : 0x271f1d) : skin.panel))
            if notes.contains(where: { $0.s < (b + 1) * 16 && $0.end > b * 16 }) {
              c.fill(box, with: .color(skin.track(t).opacity(0.11)))
            }
            if s.bar == b {
              c.stroke(
                box, with: .color(skin.track(t).opacity(s.track == t ? 1 : 0.38)),
                lineWidth: s.track == t ? 2 : 1)
            }
            for e in notes where e.s < (b + 1) * 16 && e.end > b * 16 {
              let u = CGFloat(max(e.s - b * 16, 0)) * w / 16
              let v = CGFloat(min(e.end - b * 16, 16)) * w / 16
              let y = h - 10 - CGFloat(e.n - mn) / CGFloat(max(1, mx - mn)) * (h - 18)
              let r = CGRect(x: x + u + 2, y: y, width: max(1.5, v - u - 4), height: 3.4)
              c.fill(
                Path(roundedRect: r, cornerRadius: 1.5),
                with: .color(skin.track(t).opacity(s.song.audible(t) ? 0.9 : 0.3)))
            }
          }
          if s.running {
            let x = (s.pos / 16 - Double(first)) * w
            c.fill(Path(CGRect(x: x, y: 0, width: 2, height: h)), with: .color(skin.text))
          }
        }.frame(width: CGFloat(last - first) * w, height: h).contentShape(Rectangle()).onTapGesture
        { p in s.select(t, min(last - 1, first + Int(p.x / w))) }
      }
    }.frame(height: h)
  }
  var controls: some View {
    HStack(spacing: 5) {
      pad("\(s.song.bars) " + s.l("小节", "Bars"), "slider.horizontal.3", true) { s.sheet = "bars" }
      pad("", "chevron.left") { s.select(s.track, max(0, s.bar - 1)) }
      Text("\(s.bar+1)/\(s.song.bars)").font(.caption)
      pad("", "chevron.right") { s.select(s.track, min(s.song.bars - 1, s.bar + 1)) }
      pad("", "location.fill", s.follow) { s.follow.toggle() }
      Image(systemName: "minus.magnifyingglass")
      Fader(value: Binding(get: { (s.zoom - 0.7) / 2.05 }, set: { s.zoom = 0.7 + $0 * 2.05 }))
        .frame(width: 90)
      Image(systemName: "plus.magnifyingglass")
      let i = s.song.section(s.bar)
      pad(s.song.markers[i] == s.bar && i > 0 ? s.l("合并前段", "Merge") : s.l("分段", "Split")) {
        s.snapshot()
        if s.song.markers[i] == s.bar {
          if i > 0 {
            s.song.markers.remove(at: i)
            s.song.sections.remove(at: i)
          }
        } else {
          s.song.markers.insert(s.bar, at: i + 1)
          s.song.sections.insert("Part \(i+2)", at: i + 1)
        }
      }.disabled(s.bar == 0)
      pad(s.l("段落命名", "Section")) {
        s.draft = s.song.sections[i]
        s.sheet = "section"
      }
      pad(s.l("和弦标记", "Chord")) {
        s.draft = s.song.chords[s.bar]
        s.sheet = "chord"
      }
      pad(s.l("复制小节", "Duplicate")) { s.splice(s.bar + 1, 0, 1, copy: true) }.disabled(
        s.song.bars == 128)
      pad(s.l("清空选中格", "Clear cell")) {
        s.stop()
        let b = s.bar * 16
        let kept = s.song.events.flatMap {
          $0.t == s.track ? s.song.cut($0, b, b + 16, 0) : [$0]
        }
        guard kept.count <= 16384 else {
          s.alert = s.l("分割后将超过音符上限", "Splitting would exceed the event limit")
          return
        }
        s.snapshot()
        s.song.events = kept
      }
      Text(s.l("十六分音符", "1/16")).foregroundStyle(.secondary).font(.caption)
    }
  }
}
