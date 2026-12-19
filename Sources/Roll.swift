import SwiftUI

func labelNote(_ t: Int, _ n: Int) -> String {
  t == 3
    ? ["Kick", "Snare", "Hi-hat", "Tom", "Crash", "Open", "High", "Floor", "Ride", "Rim", "Pedal"][
      n] : pitch(n)
}
struct Roll: View {
  @ObservedObject var s: Studio
  @Environment(\.studioSkin) private var skin
  @State var zoom = 1.0
  var t: Int { s.track }
  var body: some View {
    VStack {
      HStack {
        pad("", "chevron.left") { s.select(t, max(0, s.bar - 1)) }
        Text("\(s.bar+1) / \(s.song.bars)").lcd()
        pad("", "chevron.right") { s.select(t, min(s.song.bars - 1, s.bar + 1)) }
        Spacer()
        pad("", "minus.magnifyingglass") { zoom = max(1, zoom - 0.25) }
        pad("", "plus.magnifyingglass") { zoom = min(2, zoom + 0.25) }
      }
      if t == 4 {
        Text(s.l("人声使用原声片段，可切换至扒曲识别音符", "Use Transcribe for voice"))
        Spacer()
      } else {
        GeometryReader { g in
          let w = max(30, (g.size.width - 65) / 16) * zoom
          ScrollViewReader { v in
            ScrollView(.vertical) {
              HStack(alignment: .top, spacing: 0) {
                VStack(spacing: 0) {
                  Text(s.l("小节 · 格", "Bar")).frame(height: 32)
                  ForEach((low[t]...high[t]).reversed(), id: \.self) { n in
                    Button {
                      s.hit(999, n)
                      s.release(999)
                    } label: {
                      Text(labelNote(t, n)).foregroundStyle(black(n) ? .white : .black).frame(
                        width: 63, height: 39
                      ).background(black(n) ? rgb(0x141414) : keyColor(n))
                    }.frame(height: 40).id(n)
                  }
                }.frame(width: 65)
                ScrollView(.horizontal) {
                  LazyHStack(spacing: 0) {
                    ForEach(0..<s.song.bars, id: \.self) { b in grid(b, w).id(1000 + b) }
                  }
                }.onAppear { v.scrollTo(1000 + s.bar, anchor: .leading) }.onChange(of: s.bar) {
                  _, b in v.scrollTo(1000 + b, anchor: .leading)
                }
              }
            }.onAppear {
              v.scrollTo(
                s.song.events.first { $0.t == t && $0.s / 16 == s.bar }?.n
                  ?? clip(60, low[t], high[t]), anchor: .center)
            }
          }.id(t)
        }
      }
    }
  }
  private func keyColor(_ n: Int) -> Color {
    if skin.isCandy && t != 3 { return CandyScale.color(n) }
    return skin == .classic ? rgb(0xefe8da) : .white
  }
  func grid(_ b: Int, _ w: CGFloat) -> some View {
    let start = b * 16
    let list = s.song.events.filter { $0.t == t && $0.s < start + 16 && $0.end > start }
    return Canvas { c, g in
      for n in low[t]...high[t] {
        let y = Double(high[t] - n) * 40 + 32
        c.fill(
          Path(CGRect(x: 0, y: y, width: g.width, height: 39)),
          with: .color(
            skin == .classic
              ? rgb(black(n) ? 0x212121 : 0x333333)
              : black(n) ? skin.surface : skin.panel))
      }
      for i in 0..<16 {
        let x = w * Double(i)
        c.fill(
          Path(CGRect(x: x, y: 32, width: i % 4 == 0 ? 2 : 1, height: g.height - 32)),
          with: .color(skin == .classic ? Color.black.opacity(0.66) : skin.outline.opacity(0.55)))
        c.draw(
          Text("\(b+1).\(i+1)").font(.caption2).foregroundStyle(
            i % 4 == 0 ? skin.accent : skin.text),
          at: CGPoint(x: x + w / 2, y: 16))
      }
      for e in list {
        let x = Double(max(0, e.s - start)) * w
        let y = Double(high[t] - e.n) * 40 + 33
        let r = CGRect(x: x, y: y, width: Double(min(16, e.end - start)) * w - x - 1, height: 37)
        let tone = skin.isCandy && t != 3 ? CandyScale.color(e.n) : skin.accent
        c.fill(Path(roundedRect: r, cornerRadius: skin.isCandy ? 9 : 3), with: .color(tone))
        c.draw(
          Text(labelNote(t, e.n)).font(.caption.bold()).foregroundStyle(
            skin.isLight ? Color.white : Color.black),
          at: CGPoint(x: r.midX, y: r.midY))
      }
      if s.running {
        c.fill(
          Path(CGRect(x: (s.pos - Double(start)) * w, y: 0, width: 2, height: g.height)),
          with: .color(skin.text))
      }
    }.frame(width: w * 16, height: 32 + CGFloat(high[t] - low[t] + 1) * 40).contentShape(
      Rectangle()
    ).onTapGesture { p in
      if p.y < 32 {
        s.select(t, b)
        return
      }
      let n = max(low[t], high[t] - Int((p.y - 32) / 40))
      let x = start + min(15, Int(p.x / w))
      s.stop()
      s.edit =
        list.first { $0.n == n && $0.s <= x && $0.end > x }
        ?? Note(t: t, n: n, s: x, d: t == 3 ? 1 : min(4, s.song.bars * 16 - x), v: s.velocity)
      s.sheet = "note"
    }
  }
}
struct Panel: View {
  @ObservedObject var s: Studio
  @Environment(\.studioSkin) private var skin
  @State var amount = 4
  @State var from = 1
  @State var to = 4
  @State var warning = ""
  var body: some View {
    if s.sheet == "script" {
      ScriptPanel(s: s)
    } else if s.sheet == "reverb" {
      ReverbPanel(s: s)
    } else if s.sheet == "scenes" {
      ScenePanel(s: s)
    } else if s.sheet == "library" {
      InstrumentLibrary(s: s)
    } else {
      editor
    }
  }
  private var editor: some View {
    VStack(spacing: 18) {
      HStack {
        Text("BANDROOM").font(.system(size: 18, weight: .black, design: .rounded)).italic()
          .foregroundStyle(skin.titleInk).motion3(skin, .palette)
        Spacer()
        pad("", "xmark") { s.sheet = "" }
      }
      switch s.sheet {
      case "tone": Dials(s: s).frame(height: 280)
      case "note": note
      case "loop":
        step(s.l("首节", "Start"), $from, 1...max(1, to))
        step(s.l("末节", "End"), $to, from...max(from, s.song.bars))
        done {
          s.stop()
          s.snapshot()
          s.song.lo = from - 1
          s.song.hi = to - 1
          s.song.loop = true
          s.select(s.track, from - 1)
        }
      case "bars":
        step(s.l("小节数", "Bars"), $amount, 1...128)
        HStack {
          pad(s.l("插入空节", "Insert")) {
            s.splice(s.bar, 0, 1)
            s.sheet = ""
          }.disabled(s.song.bars >= 128)
          pad(s.l("删除当前节", "Delete bar")) {
            s.splice(s.bar, 1, 0)
            s.sheet = ""
          }.disabled(s.song.bars == 1)
        }
        done {
          let n = s.song.bars
          s.splice(min(n, amount), max(0, n - amount), max(0, amount - n))
        }
      case "title", "section", "chord", "bpm":
        Text(
          [
            "title": s.l("作品名", "Title"), "section": s.l("段落命名", "Section"),
            "chord": s.l("和弦标记", "Chord"), "bpm": "BPM  50 – 210",
          ][s.sheet] ?? "")
        TextField("", text: $s.draft).studioTextField().font(.title3)
        done {
          s.stop()
          s.snapshot()
          switch s.sheet {
          case "title": s.song.title = s.draft
          case "section": s.song.sections[s.song.section(s.bar)] = s.draft
          case "chord": s.song.chords[s.bar] = s.draft
          default: s.song.bpm = clip(Int(s.draft) ?? s.song.bpm, 50, 210)
          }
        }
      default:
        VStack(spacing: 10) {
          Text(loadAction).font(.title3.bold()).foregroundStyle(skin.accent).multilineTextAlignment(
            .center)
          Text(s.l("当前作品《" + s.song.title + "》", "Current project · " + tr(s.song.title)))
            .font(.headline).lineLimit(2)
          Text(
            s.l(
              "载入后会替换目标风格的工程。请先保存需要保留的修改。",
              "Loading replaces the project in the target style. Save any changes you want to keep first."
            )
          )
          .multilineTextAlignment(.center).foregroundStyle(.secondary)
        }
        done {
          if s.sheet == "open" {
            s.inputMode = false
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { s.opening = true }
          } else {
            switch s.sheet {
            case "new": try? s.replacePerformance(.blank(s.song.genre))
            case "classical": try? s.replacePerformance(.classical())
            case "jade":
              do { try s.replacePerformance(Song.jade()) } catch { s.alert = error.localizedDescription }
            case "canon": try? s.replacePerformance(.canon())
            default: try? s.replacePerformance(.demo(s.sheet == "stars"))
            }
          }
        }
      }
      if !warning.isEmpty { Text(warning).foregroundStyle(skin.accent) }
    }.padding(24).frame(idealWidth: 430, maxWidth: 480).onAppear {
      amount = s.song.bars
      from = s.song.lo + 1
      to = s.song.hi + 1
    }
  }
  func done(_ apply: @escaping () -> Void) -> some View {
    pad(s.l("确认", "Confirm"), "checkmark", true) {
      apply()
      s.sheet = ""
    }
  }
  func step(_ title: String, _ x: Binding<Int>, _ range: ClosedRange<Int>) -> some View {
    HStack {
      Text(title)
      Spacer()
      Text("\(x.wrappedValue)").lcd()
      Stepper("", value: x, in: range).labelsHidden()
    }
  }
  private var loadAction: String {
    switch s.sheet {
    case "new": return s.l("新建空白工程？", "Create a blank project?")
    case "open": return s.l("打开本地工程文件？", "Open a project file?")
    case "jade": return s.l("载入《玉阶听泉 · D 大调卡农》？", "Load Jade Steps · Canon in D?")
    case "canon": return s.l("载入《摇滚卡农》？", "Load Canon in D · Rock?")
    case "classical": return s.l("载入《庭院小夜曲》？", "Load Courtyard Serenade?")
    case "stars": return s.l("载入《星河》？", "Load Starlight?")
    default: return s.l("载入《破晓公路》？", "Load Dawn Highway?")
    }
  }
  var note: some View {
    let e = s.edit
    let total = s.song.bars * 16
    return VStack(spacing: 13) {
      Text(s.name(e.t) + "  ·  " + labelNote(e.t, e.n)).font(.title2)
      step(s.l("音高", "Pitch"), $s.edit.n, low[e.t]...high[e.t])
      step(s.l("起点（格）", "Start"), $s.edit.s, 0...(total - 1))
      step(s.l("时值（格）", "Duration"), $s.edit.d, 1...max(e.d, total - e.s))
      step(s.l("力度", "Velocity"), $s.edit.v, 1...127)
      HStack {
        if s.song.events.contains(where: { $0.id == e.id }) {
          pad(s.l("删除", "Delete"), "trash") {
            s.snapshot()
            s.song.events.removeAll { $0.id == e.id }
            s.sheet = ""
          }
        }
        pad(s.l("试听", "Listen")) {
          try? s.audio.start()
          s.audio.mix.add(e, s.audio.mix.now, sampleFrame(Double(e.d) * s.song.step), s.song, [])
        }
        pad(s.l("写入", "Apply"), "", true) {
          var a = s.song.events.filter { $0.id != e.id }
          if e.end > total || a.count >= 16384
            || a.contains(where: { $0.t == e.t && $0.n == e.n && $0.s < e.end && $0.end > e.s })
          {
            warning = s.l("音符重叠或超出范围，请缩短或移动", "Overlap or limit exceeded")
            return
          }
          s.snapshot()
          a.append(e)
          s.song.events = a
          s.sheet = ""
        }
      }
    }
  }
}
