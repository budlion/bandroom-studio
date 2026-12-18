import AVFoundation
import SwiftUI

func melody(_ samples: [Float], _ start: Int, _ step: Double, _ length: Int) -> [Note] {
  func detect(_ i: Int) -> Int? {
    let m = min(600, (samples.count - i) / 2)
    if m < 320 { return nil }
    var energy: Float = 0
    for j in i..<i + m { energy += samples[j] * samples[j] }
    if energy < Float(m) * 0.000016 { return nil }
    var diff = Array(repeating: Float(1), count: m)
    var sum: Float = 0
    for lag in 1..<m {
      var val: Float = 0
      for j in i..<i + m {
        let d = samples[j] - samples[j + lag]
        val += d * d
      }
      sum += val
      diff[lag] = val * Float(lag) / max(0.000001, sum)
      if lag >= 5 && diff[lag - 1] < 0.21 && diff[lag] > diff[lag - 1] {
        let a = diff[lag - 2]
        let b = diff[lag - 1]
        let c = diff[lag]
        let p = Double(lag - 1) + Double(0.5 * (a - c) / max(0.000001, a + c - 2 * b))
        let n = Int((69 + 12 * log2(16000 / p / 440)).rounded())
        return (21...108).contains(n) ? n : nil
      }
    }
    return nil
  }
  var notes = [Note]()
  var last: Float = 0
  for i in 0..<length {
    let a = Int(Double(i) * step * 16000)
    let b = min(samples.count, Int(Double(i + 1) * step * 16000))
    if a >= b { break }
    var votes = [Int: Int]()
    var count = 0
    for j in stride(from: a, to: b, by: 240) {
      count += 1
      if let n = detect(j) { votes[n, default: 0] += 1 }
    }
    let peak = samples[a..<b].reduce(Float(0)) { max($0, abs($1)) }
    if let (n, v) = votes.max(by: { $0.value < $1.value }), v * 2 >= count {
      if let e = notes.last, e.n == n, e.end == start + i, peak < last * 2.5 {
        notes[notes.count - 1].d += 1
      } else {
        notes.append(Note(t: 0, n: n, s: start + i, d: 1))
      }
    }
    last = peak
  }
  return notes
}
struct Transcribe: View {
  @ObservedObject var s: Studio
  @State var target = 0
  var body: some View {
    ScrollView {
      VStack(spacing: 16) {
        Text(s.l("单旋律扒曲", "Melody transcription")).font(.title2.bold()).foregroundStyle(gold)
        Text(
          s.l(
            "选择清唱或独奏录音，先匹配工程速度。识别结果写入钢琴轨。",
            "Match the tempo first. Use a solo performance or vocal.")
        ).foregroundStyle(.secondary)
        HStack {
          pad(s.l("选择音频", "Audio file"), "folder") {
            s.inputMode = true
            s.opening = true
          }
          pad(s.l("使用人声", "Use voice"), "mic") {
            s.input = s.song.voice
            s.analysis = []
          }.disabled(s.song.voice == nil)
        }
        if s.input != nil {
          HStack {
            Text(s.l("源起点（秒）", "Offset (s)"))
            TextField("0", value: $s.offset, format: .number).frame(width: 70).textFieldStyle(
              .roundedBorder)
            pad(s.l("分析", "Analyze"), "waveform", true) { analyze() }
          }
          HStack {
            pad(s.l("试听原声", "Source")) {
              s.stop()
              s.preview = try? AVAudioPlayer(data: s.input!)
              s.preview?.currentTime = s.offset
              s.preview?.play()
            }
            pad(s.l("停止", "Stop")) { s.stop() }
          }
          if !s.analysis.isEmpty {
            Text("\(s.analysis.count)   " + s.l("个音符 · 起始小节 ", "notes · bar ") + "\(target/16+1)")
            HStack {
              pad(s.l("试听", "Preview")) {
                s.stop()
                let a = s.analysis
                try? s.audio.start()
                let now = s.audio.mix.now
                for e in a.prefix(60) {
                  s.audio.mix.add(
                    e, now + sampleFrame(Double(e.s - target) * s.song.step),
                    sampleFrame(Double(e.d) * s.song.step), s.song, [])
                }
              }
              pad(s.l("合并", "Merge")) { apply(false) }
              pad(s.l("替换", "Replace"), "", true) { apply(true) }
            }
          }
        }
      }.padding().frame(maxWidth: .infinity)
    }.onDisappear {
      s.preview?.stop()
      s.analysis = []
    }
  }
  func analyze() {
    guard let data = s.input else { return }
    s.stop()
    s.busy = true
    s.analysis = []
    target = s.bar * 16
    let step = s.song.step
    let offset = clip(s.offset, 0, 616)
    let start = target
    let length = s.song.bars * 16 - start
    DispatchQueue.global(qos: .userInitiated).async {
      let x = (try? decode(data, hz: 16000)) ?? []
      let part = Array(x.dropFirst(Int(offset * 16000)))
      let notes = melody(part, start, step, length)
      DispatchQueue.main.async {
        s.busy = false
        s.analysis = notes
        s.span = min(length, Int(ceil(Double(part.count) / 16000 / step)))
        if notes.isEmpty { s.alert = s.l("未识别到稳定单音", "No stable notes detected") }
      }
    }
  }
  func apply(_ replace: Bool) {
    s.stop()
    var a = s.song.events
    if replace { a = a.flatMap { $0.t == 0 ? s.song.cut($0, target, target + s.span, 0) : [$0] } }
    for e in s.analysis
    where e.end <= s.song.bars * 16
      && !a.contains(where: { $0.t == 0 && $0.n == e.n && $0.s == e.s })
    { a.append(e) }
    guard a.count <= 16384 else { return }
    s.snapshot()
    s.song.events = a
    s.select(0, min(target / 16, s.song.bars - 1))
    s.page = 0
    s.mode = 1
  }
}
