import Foundation

/// Offline score, composed of vector systems rather than raster screenshots.
/// Only the selector and print button need JavaScript. All voices print without it.
enum Notation3 {
  private typealias Group = Exchange3.Group
  private typealias Value = Exchange3.Value
  private static func htmlText(_ raw: String) -> String { Exchange3.escaped(raw) }
  static func html(_ score: Opus, mode: String) throws -> Data {
    let modes = ["staff": "五线谱", "number": "简谱", "tab": "吉他六线谱"]
    guard let name = modes[mode] else { throw ExchangeError3("请选择五线谱、简谱或吉他六线谱") }
    let starts = try Exchange3.starts(score)
    let title = htmlText(score.title)
    var page = """
      <!doctype html><html lang="zh-CN"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
      <title>\(title) · \(name)</title>
      <style>
      *{box-sizing:border-box}body{color:#182935;background:#eeefeb;margin:0;font-family:-apple-system,"PingFang SC",sans-serif}
      main{max-width:980px;margin:auto;padding:32px 5%;background:white}
      nav{background:#183144;color:#fff;position:sticky;top:0;z-index:1;display:flex;align-items:center;justify-content:center;gap:12px;padding:12px}
      button,select{font:inherit;border:1px solid #aab5ba;background:white;color:#183144;border-radius:7px;padding:6px 10px;max-width:50%}
      button{cursor:pointer;background:#d9f7ed;border-color:#d9f7ed}
      h1{font:600 34px/1.3 Georgia,"Songti SC",serif;margin:12px 0;overflow-wrap:anywhere}
      small{letter-spacing:.12em;color:#397366;font-weight:700}p{font-size:13px;color:#44555d;line-height:1.6}
      h2{font-size:14px;display:flex;gap:14px;align-items:baseline;background:#f1f5f2;border-top:2px solid #305d57;padding:6px 10px;margin:18px 0 6px;overflow-wrap:anywhere;break-after:avoid}
      h2 span{margin-left:auto;font-weight:400}
      section{break-inside:avoid}figure{margin:0;break-inside:avoid;overflow-x:auto}
      figcaption{font:600 12px/1.5 -apple-system,sans-serif;color:#334f5e;overflow-wrap:anywhere;break-after:avoid}
      svg{display:block;width:100%;height:auto;overflow:visible;fill:#182935;font-family:Georgia,"PingFang SC",serif}
      .rule{fill:none;stroke:#192d3b;stroke-width:1.25;stroke-linecap:round;stroke-linejoin:round}
      .thin{stroke:#56656b;stroke-width:.75}.light{fill:#fff;stroke:#172c38;stroke-width:1.65}
      .label{font-family:-apple-system,sans-serif;fill:#27695c;font-size:11px;font-weight:600}
      .paper{paint-order:stroke;stroke:white;stroke-width:4;stroke-linejoin:round;font-weight:bold;font-family:Arial,sans-serif}
      @page{size:A4;margin:14mm}
      @media print{nav{display:none}main,body{margin:0;background:white;padding:0}svg{min-width:0!important}h1{font-size:25px}h2{background:none}figure{overflow:visible}section{orphans:2}}
      </style></head><body><nav><select id="which" aria-label="选择声部"><option value="all">总谱</option>
      """
    for (i, p) in score.parts.enumerated() {
      page += "<option value=\"\(i)\">\(i+1) · \(htmlText(p.name))</option>"
    }
    page +=
      "</select><button id=\"print\">打印 / 存为 PDF</button></nav><main><small>BANDROOM　/　\(name)</small><h1>\(title)</h1><p><strong id=\"part\">总谱</strong>　·　\(score.bars.count) 小节　·　\(score.parts.count) 声部　·　实音记谱</p>"
    var guide = "上方的 3 表示三连音，弧线连接跨小节延音。"
    if mode == "number" { guide = "1 = C4。圆点标示八度，横线标示延长，0 表示休止。" + guide }
    if mode == "tab" {
      guide = "标准定弦，自上至下 E4 / B3 / G3 / D3 / A2 / E2。品位 0–24，× 后列出无法分配到琴弦的实音。" + guide
    }
    if score.parts.contains(where: { $0.instrument == 3 }) { guide += " 鼓组使用打击乐谱。" }
    if score.parts.contains(where: { !$0.clips.isEmpty }) { guide += " 录音片段不转写为音符。" }
    page += "<p>\(guide)</p>"
    var budget = 120000
    let all = try score.parts.map { try Exchange3.partition($0, starts, &budget) }
    for (j, b) in score.bars.enumerated() {
      let mark = htmlText(b.label)
      let tempo = rate(b.bpm) + (b.bpm == b.endBPM ? "" : " → " + rate(b.endBPM))
      page += "<section><h2>\(j+1)　\(mark)<span>\(b.n)/\(b.d)　 ♩ = \(tempo)</span></h2>"
      let width = starts[j + 1] - starts[j]
      var onsets: Set<Int> = [0, width]
      for measures in all {
        for f in measures[j] {
          onsets.insert(f.start)
          onsets.insert(f.end)
        }
      }
      let times = onsets.sorted()
      let w = max(660, min(4000, 110 + times.count * 24))
      var positions = [Int: Int]()
      for (i, t) in times.enumerated() {
        // Blend proportional spacing and a minimum distance between neighboring events.
        let span = w - 96
        let proportion = Double(t) / Double(width)
        let uniform = Double(i) / Double(times.count - 1)
        positions[t] = 66 + Int(Double(span) * (uniform * 0.68 + proportion * 0.32))
      }
      for (i, p) in score.parts.enumerated() {
        let drum = p.instrument == 3
        let style = drum ? "staff" : mode
        let rows = try Exchange3.voices(all[i][j])
        for (voice, row) in rows.enumerated() {
          let suffix = rows.count == 1 ? "" : " · 声部 \(voice+1)"
          let label = "\(i+1)　\(htmlText(p.name))\(suffix)"
          let layout = System(
            mode: style, drum: drum, bass: Exchange3.bass(p), width: w, x: positions)
          let svg = layout.render(row, width)
          page += "<figure data-part=\"\(i)\"><figcaption>\(label)</figcaption>\(svg)</figure>"
          guard page.utf8.count < 48_000_000 else { throw ExchangeError3("谱面过长，请分轨或分段导出") }
        }
      }
      page += "</section>"
    }
    page += """
      </main><script>
      const list=document.getElementById('which');
      list.onchange=()=>{document.getElementById('part').textContent=list.selectedOptions[0].textContent;
        for(const f of document.querySelectorAll('figure'))f.hidden=list.value!=='all'&&f.dataset.part!==list.value;};
      document.getElementById('print').onclick=()=>window.print();
      </script></body></html>
      """
    return Data(page.utf8)
  }
  private static func rate(_ d: Double) -> String {
    d.rounded() == d ? String(Int(d)) : String(format: "%.1f", d)
  }

  private struct System {
    let mode: String, drum: Bool, bass: Bool, width: Int, x: [Int: Int]
    let bottom = 85
    func text(_ x: Int, _ y: Int, _ s: String, _ size: Int = 14, _ style: String = "") -> String {
      "<text x=\"\(x)\" y=\"\(y)\" text-anchor=\"middle\" font-size=\"\(size)\" class=\"\(style)\">\(s)</text>"
    }
    func path(_ d: String, _ style: String = "") -> String {
      "<path d=\"\(d)\" class=\"rule \(style)\"/>"
    }
    func dot(_ x: Int, _ y: Int, _ r: Int = 2) -> String {
      "<circle cx=\"\(x)\" cy=\"\(y)\" r=\"\(r)\"/>"
    }
    func line(_ x: Int, _ y: Int, _ a: Int, _ b: Int, _ thin: Bool = false) -> String {
      path("M\(x) \(y)L\(a) \(b)", thin ? "thin" : "")
    }
    func staffY(_ p: Int) -> Int {
      let diatonic = [0, 0, 1, 1, 2, 3, 3, 4, 4, 5, 5, 6][p % 12] + 7 * (p / 12)
      return bottom - 5 * (diatonic - (bass ? 25 : 37))
    }
    func frame() -> String {
      let count = mode == "number" ? 0 : mode == "tab" ? 6 : 5
      let top = mode == "number" ? 41 : bottom - 10 * (count - 1)
      var s = line(4, top, 4, bottom) + line(width - 4, top, width - 4, bottom)
      for n in 0..<count { s += line(4, bottom - n * 10, width - 4, bottom - n * 10, true) }
      if mode == "tab" {
        for (i, c) in ["T", "A", "B"].enumerated() { s += text(26, 50 + 16 * i, c, 16, "paper") }
      } else if mode == "number" {
        s += text(28, 66, "1=C", 12, "label")
      } else if drum {
        s += "<path d=\"M21 55h4v20h-4zM29 55h4v20h-4z\"/>"
      } else if bass {
        s += path("M22 55C15 48 30 38 35 51C40 63 27 74 17 78")
        s += dot(21, 55, 4) + dot(41, 50) + dot(41, 60)
      } else {
        // Treble clef curls around the second line (G4).
        s +=
          "<path d=\"M25 82C3 70 52 42 32 29C20 36 28 55 33 79C40 104 18 104 22 94M22 81C40 92 49 63 32 65C19 65 17 78 29 78\" fill=\"none\" stroke=\"#172c38\" stroke-width=\"2.6\"/>"
          + dot(23, 94, 3)
      }
      return s
    }
    func render(_ groups: [Group], _ length: Int) -> String {
      var content = frame()
      var cursor = 0
      var top = 7
      var base = 118
      for g in groups {
        if cursor < g.start { content += rest(cursor, g.start) }
        let left = x[g.start]!
        let right = x[g.end]!
        let ticks = g.end - g.start
        let v = Exchange3.value(ticks)
        var low = 85
        var high = 45
        if mode == "staff" {
          let keys = g.notes.map { drum ? Exchange3.drumDisplay[$0.note.pitch] : $0.note.pitch }
          let ys = keys.map(staffY)
          high = ys.min()!
          low = ys.max()!
          content += staff(g, left, keys, ys, v)
        } else if mode == "number" {
          high = 60 - (g.notes.count - 1) * 40
          low = 64
          content += numbers(g, left, right, v)
        } else {
          high = 28
          low = 94
          content += tab(g, left, v)
        }
        let up = high + low >= 130
        let tag = mode == "staff" ? high - (up ? 41 : 18) : high - 18
        var labels = [String]()
        if v.triplet { labels.append("3") }
        if let note = g.notes.first?.note {
          let map = [
            "pizzicato": "pizz.", "tremolo": "trem.", "staccato": "•", "legato": "leg.",
            "vibrato": "~", "roll": "roll", "slide": "↗", "bend": "↗",
          ]
          if note.bend != 0 {
            labels.append("↗" + Notation3.rate(note.bend))
          } else if let mark = map[note.style] {
            labels.append(mark)
          }
        }
        if !labels.isEmpty {
          content += text(left, tag, labels.joined(separator: " "), 11, "label")
        }
        top = min(top, tag - 12)
        base = max(base, low + (up ? 25 : 44))
        let y = low + (up ? 12 : 16)
        if g.notes.contains(where: { $0.inTie }) { content += path("M\(left-19) \(y)q8 7 16 0") }
        if g.notes.contains(where: { $0.outTie }) {
          content += path("M\(left+4) \(y)Q\((left+right)/2) \(y+12) \(right) \(y)")
        }
        cursor = g.end
      }
      if cursor < length { content += rest(cursor, length, cursor == 0) }
      return
        "<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 \(top) \(width) \(base-top)\" style=\"min-width:\(width*4/5)px\">\(content)</svg>"
    }
    func rest(_ start: Int, _ end: Int, _ full: Bool = false) -> String {
      let left = x[start]!
      let right = x[end]!
      let xx = full ? (left + right) / 2 : left
      let v = Exchange3.value(end - start)
      if mode == "number" { return text(xx, 66, "0", 19) + (full ? "" : rhythm(xx, right, 66, v)) }
      let y = mode == "tab" ? 55 : 65
      if full || v.type == "whole" {
        return "<rect x=\"\(xx-5)\" y=\"\(y-10)\" width=\"10\" height=\"5\"/>"
      }
      if v.type == "half" { return "<rect x=\"\(xx-5)\" y=\"\(y-5)\" width=\"10\" height=\"5\"/>" }
      var s = ""
      if v.flags == 0 {
        s += "<path d=\"M\(xx-3) \(y-14)l8 9 -5 6 5 8q-11 -5 -6 5q-9 -11 1 -8l-6 -6 6 -6z\"/>"
      } else {
        s += path("M\(xx+4) \(y-9)l-7 21")
        for i in 0..<v.flags {
          s += dot(xx - 2 - i * 2, y - 7 + i * 6) + path("M\(xx-2-i*2) \(y-7+i*6)q3 3 6 -2")
        }
      }
      if v.dot { s += dot(xx + 8, y - 5) }
      if v.triplet { s += text(xx, y - 23, "3", 11, "label") }
      return s
    }
    func staff(_ g: Group, _ xx: Int, _ keys: [Int], _ ys: [Int], _ v: Value) -> String {
      let top = ys.min()!
      let base = ys.max()!
      let up = top + base >= 130
      var s = ""
      if top <= 35 {
        for y in stride(from: 35, through: top, by: -10) { s += line(xx - 9, y, xx + 9, y) }
      }
      if base >= 95 {
        for y in stride(from: 95, through: base, by: 10) { s += line(xx - 9, y, xx + 9, y) }
      }
      var previous = 1000
      var shift = false
      for (i, key) in keys.enumerated() {
        let y = ys[i]
        shift = abs(previous - y) < 9 && !shift
        previous = y
        let x1 = xx + (shift ? (up ? 10 : -10) : 0)
        if !drum && black(key) { s += text(x1 - 12, y + 5, "♯", 16) }
        if drum && [2, 4, 5, 8, 10].contains(g.notes[i].note.pitch) {
          s += path("M\(x1-4) \(y-4)l8 8m0 -8l-8 8")
        } else {
          let outline = v.type == "whole" || v.type == "half" ? "light" : ""
          s +=
            "<ellipse cx=\"\(x1)\" cy=\"\(y)\" rx=\"5.6\" ry=\"3.9\" transform=\"rotate(-21 \(x1) \(y))\" class=\"\(outline)\"/>"
        }
        if v.dot { s += dot(x1 + 10, y % 10 == 5 ? y - 5 : y) }
      }
      if v.type != "whole" {
        let sx = xx + (up ? 5 : -5)
        let sy = up ? top - 30 : base + 30
        s += line(sx, up ? base : top, sx, sy)
        for i in 0..<v.flags {
          let sign = up ? 1 : -1
          s += path("M\(sx) \(sy+sign*i*6)q11 \(sign*8) 6 \(sign*16)")
        }
      }
      return s
    }
    func rhythm(_ xx: Int, _ right: Int, _ y: Int, _ v: Value) -> String {
      var s = ""
      for k in 0..<v.flags { s += line(xx - 6, y + 4 + k * 3, xx + 6, y + 4 + k * 3) }
      if v.dot { s += dot(xx + 10, y - 4) }
      let beats = v.ticks / Exchange3.ppq
      if beats > 1 {
        for k in 1..<beats {
          let a = xx + (right - xx) * k / beats
          s += line(a - 5, y - 5, a + 5, y - 5)
        }
      }
      return s
    }
    func numbers(_ g: Group, _ xx: Int, _ right: Int, _ v: Value) -> String {
      var s = ""
      for (i, f) in g.notes.enumerated() {
        let key = f.note.pitch
        let y = 66 - i * 40
        let oct = key / 12 - 5
        let digit = ["1", "♯1", "2", "♯2", "3", "4", "♯4", "5", "♯5", "6", "♯6", "7"][key % 12]
        s += text(xx, y, digit, 19) + rhythm(xx, right, y, v)
        for j in 0..<abs(oct) {
          s += dot(xx, oct > 0 ? y - 19 - j * 5 : y + 6 + v.flags * 3 + j * 5)
        }
      }
      return s
    }
    func tab(_ g: Group, _ xx: Int, _ v: Value) -> String {
      let open = [64, 59, 55, 50, 45, 40]
      var s = ""
      var used = Set<Int>()
      var missing = [String]()
      for f in g.notes.reversed() {
        let n = f.note.pitch
        if let index = open.indices.first(where: {
          !used.contains($0) && (0...24).contains(n - open[$0])
        }) {
          used.insert(index)
          s += text(xx, 39 + index * 10, String(n - open[index]), 12, "paper")
        } else {
          missing.append(pitch(n))
        }
      }
      if !missing.isEmpty { s += text(xx, 26, "×" + missing.joined(separator: "/"), 10) }
      let label =
        [
          "whole": "全", "half": "二分", "quarter": "四分", "eighth": "八分", "16th": "16", "32nd": "32",
          "64th": "64",
        ][v.type] ?? ""
      s += text(xx, 105, label + (v.dot ? "·" : ""), 10, "label")
      return s
    }
  }
}
