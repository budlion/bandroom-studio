import SwiftUI

private struct Fader3: View {
  let name: String
  let value: Double
  let bounds: ClosedRange<Double>
  let send: (Double) -> Void
  @State private var draft: Double?
  init(
    _ name: String, _ value: Double, _ bounds: ClosedRange<Double> = 0...1,
    _ send: @escaping (Double) -> Void
  ) {
    self.name = name
    self.value = value
    self.bounds = bounds
    self.send = send
  }
  var body: some View {
    HStack {
      Text(name).frame(width: 68, alignment: .leading)
      Slider(value: Binding(get: { draft ?? value }, set: { draft = $0 }), in: bounds) { active in
        if !active, let v = draft {
          send(v)
          draft = nil
        }
      }.frame(minWidth: 116)
      Text(String(format: "%.2f", draft ?? value)).monospacedDigit().foregroundStyle(gold).frame(
        width: 55, alignment: .trailing)
    }.font(.system(size: 13))
  }
}
struct TempoPanel3: View {
  @ObservedObject var d: Desk3
  @State private var draft = Bar3()
  @State private var all = false
  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 12) {
        HStack {
          pad("", "chevron.left") { d.seek(d.score.clock.start(of: d.bar - 1)) }
          Text("第 \(d.bar+1) 小节").font(.headline).foregroundStyle(gold)
          pad("", "chevron.right") {
            d.seek(d.score.clock.start(of: min(d.score.bars.count - 1, d.bar + 1)))
          }
          TextField("段落标记", text: $draft.label).textFieldStyle(.roundedBorder).frame(maxWidth: 225)
        }
        HStack {
          Stepper("拍号   \(draft.n)", value: $draft.n, in: 1...32).fixedSize()
          Text("/")
          Picker("", selection: $draft.d) {
            ForEach([1, 2, 4, 8, 16], id: \.self) { n in Text("\(n)").tag(n) }
          }.labelsHidden().frame(width: 74)
          ForEach([3, 4, 6], id: \.self) { n in
            pad(n == 6 ? "6/8" : "\(n)/4", "", draft.n == n && draft.d == (n == 6 ? 8 : 4), 26) {
              draft.n = n
              draft.d = n == 6 ? 8 : 4
            }
          }
        }.strip().frame(height: 35)
        bpm("起始速度", $draft.bpm)
        bpm("结束速度", $draft.endBPM)
        HStack {
          Toggle("全曲", isOn: $all).fixedSize()
          pad("恒速") { draft.endBPM = draft.bpm }
          pad("应用", "checkmark", true) { commit() }
          pad("追加一小节", "plus") { d.update { $0.bars.append(draft) } }
          pad("移除末小节", "minus") { d.update { _ = $0.bars.popLast() } }.disabled(
            d.score.bars.count <= 1)
        }.strip().frame(height: 38)
        Text("BPM 以四分音符计。变拍后按原小节比例移动音符和曲线，录音保持原速。").font(.caption).foregroundStyle(.secondary)
      }.padding(8).frame(maxWidth: 940, alignment: .leading)
    }.onAppear { draft = d.score.bars[d.bar] }.onChange(of: d.bar) { _, _ in
      draft = d.score.bars[d.bar]
    }
    .onChange(of: d.revision) { _, _ in draft = d.score.bars[d.bar] }
  }
  func bpm(_ name: String, _ value: Binding<Double>) -> some View {
    HStack {
      Text(name).font(.subheadline)
      Slider(value: value, in: 20...320, step: 0.5)
      TextField("BPM", value: value, format: .number).textFieldStyle(.roundedBorder).frame(
        width: 68)
      Stepper("", value: value, in: 20...320).labelsHidden()
    }
  }
  func commit() {
    guard (20...320).contains(draft.bpm), (20...320).contains(draft.endBPM) else {
      d.error = "速度范围为 20 到 320"
      return
    }
    var s = d.score
    let from = s.clock
    for i in s.bars.indices where all || i == d.bar {
      let label = s.bars[i].label
      s.bars[i] = draft
      if i != d.bar { s.bars[i].label = label }
    }
    let to = s.clock
    func map(_ q: Double) -> Double {
      let i = from.bar(q)
      return to.beats[i] + (q - from.beats[i]) * to.bars[i].beats / from.bars[i].beats
    }
    for i in s.parts.indices {
      var p = s.parts[i]
      p.notes = p.notes.map { n in
        var v = n
        v.start = map(n.start)
        v.duration = map(n.start + n.duration) - v.start
        return v
      }
      p.curves = p.curves.mapValues {
        $0.map { Knot3(beat: min(to.length, map($0.beat)), value: $0.value, shape: $0.shape) }
      }
      for k in p.clips.indices { p.clips[k].start = map(p.clips[k].start) }
      p.rigCues = p.rigCues.map { RigCue3(beat: map($0.beat), rig: $0.rig) }
      s.parts[i] = p
    }
    s.rooms = s.rooms.map { RoomCue3(beat: map($0.beat), hall: $0.hall) }
    let q = map(d.at)
    d.install(s)
    if d.score == s { d.seek(q) }
  }
}

struct MasterPanel3: View {
  @State private var devices = [AudioPort3]()
  @ObservedObject var d: Desk3
  var body: some View {
    ScrollView([.horizontal, .vertical]) {
      HStack(alignment: .top, spacing: 28) {
        VStack(alignment: .leading, spacing: 13) {
          Text("母带  /  OUTPUT").font(.headline).foregroundStyle(gold)
          field("低频 dB", \.lowDB, -24...24)
          field("中频 dB", \.midDB, -24...24)
          field("高频 dB", \.highDB, -24...24)
          field("增益 dB", \.gainDB, -60...24)
        }.frame(width: 310)
        VStack(alignment: .leading, spacing: 13) {
          Text("动态与限幅").font(.headline).foregroundStyle(gold)
          field("阈值 dB", \.threshold, -80...0)
          field("压缩比", \.ratio, 1...40)
          field("上限 dB", \.ceiling, -30...0)
          pad("复位母带", "arrow.uturn.backward") { d.update { $0.master = Master3() } }
        }.frame(width: 310)
        VStack(alignment: .leading, spacing: 13) {
          Text(d.meters).lcd()
          #if os(macOS)
            HStack {
              Picker(
                "混音回放",
                selection: Binding(
                  get: { d.device },
                  set: { id in
                    d.stop()
                    d.device = id
                  })
              ) {
                Text("系统默认").tag("")
                ForEach(devices) { p in Text(p.name).tag(p.id) }
              }
              Button {
                refresh()
              } label: {
                Image(systemName: "arrow.clockwise")
              }
            }.onAppear { refresh() }
          #endif
          Picker("WAV 采样率", selection: $d.rate) {
            ForEach([44100, 48000, 96000], id: \.self) { v in Text("\(String(v)) Hz") }
          }
          Picker("位深", selection: $d.bits) {
            Text("16 bit").tag(16)
            Text("24 bit").tag(24)
            Text("32 float").tag(32)
          }
          HStack {
            pad("测量", "chart.bar.xaxis") { d.bounce("meter") }
            pad("导出混音", "arrow.up.doc", true) { d.bounce("wav") }
          }
          Text("内部引擎 44.1 kHz，导出时按需重采样。").font(.caption).foregroundStyle(.secondary)
        }.frame(width: 282)
      }.padding(16)
    }
  }
  private func refresh() {
    DispatchQueue.global(qos: .utility).async {
      let list = AudioPort3.list(outputs: true)
      DispatchQueue.main.async { devices = list }
    }
  }
  private func field(
    _ name: String, _ key: WritableKeyPath<Master3, Double>, _ r: ClosedRange<Double>
  ) -> some View {
    Fader3(name, d.score.master[keyPath: key], r) { v in d.update { $0.master[keyPath: key] = v } }
  }
}
struct RoomPanel3: View {
  @ObservedObject var d: Desk3
  var body: some View {
    ScrollView([.horizontal, .vertical]) {
      HStack(alignment: .top, spacing: 26) {
        panel(0)
        panel(1)
        VStack(alignment: .leading, spacing: 9) {
          Text("A · 场景编排").font(.headline).foregroundStyle(gold)
          Text("场景随时间轴切换。使用混音台调节各轨发送量。").font(.caption).foregroundStyle(.secondary).fixedSize(
            horizontal: false, vertical: true)
          pad("在光标写入 A", "plus") {
            d.update { s in
              s.rooms.removeAll { abs($0.beat - d.at) < 0.00001 }
              s.rooms.append(RoomCue3(beat: d.at, hall: s.halls[0]))
              s.rooms.sort { $0.beat < $1.beat }
            }
          }
          ForEach(d.score.rooms, id: \.beat) { r in
            HStack {
              Button("第 \(d.score.clock.bar(r.beat)+1) 小节  ·  \(Int(r.hall.mix*100))%") {
                d.seek(r.beat)
                d.update { $0.halls[0] = r.hall }
              }
              Spacer()
              Button("移除") { d.update { $0.rooms.removeAll { $0.beat == r.beat } } }
            }
          }
        }.frame(width: 215)
      }.padding(10)
    }
  }
  func panel(_ i: Int) -> some View {
    let id = i == 0 ? "A" : "B"
    let hasIR = !d.score.impulses[i].isEmpty
    return VStack(alignment: .leading, spacing: 8) {
      HStack {
        Text(id + "  ·  " + (hasIR ? "卷积空间" : "算法混响")).font(.headline).foregroundStyle(gold)
        Spacer()
        Toggle(
          "启用",
          isOn: Binding(
            get: { d.score.halls[i].enabled }, set: { v in d.update { $0.halls[i].enabled = v } })
        ).fixedSize()
      }
      HStack {
        Menu("房间预设") {
          ForEach(Hall.presets.indices, id: \.self) { k in
            Button(Hall.presets[k].0) {
              d.update {
                $0.halls[i] = Hall.presets[k].2
                $0.impulses[i] = Data()
              }
            }
          }
        }.frame(width: 106)
        Button("导入 IR") { d.request(id) }
        if hasIR {
          Button("清除 IR") { d.update { $0.impulses[i] = Data() } }
        } else if let url = Bundle.main.url(forResource: "SpaceIR", withExtension: "wav") {
          Button("实测 IR") {
            d.attempt {
              let ir = try Data(contentsOf: url)
              d.update { $0.impulses[i] = ir }
            }
          }
        }
      }
      fader(i, "返回量", \.mix)
      Group {
        fader(i, "衰减", \.decay)
        fader(i, "阻尼", \.damping)
      }.disabled(hasIR)
      fader(i, "预延迟", \.predelay)
      Text(hasIR ? "卷积采用导入的 IR。内置实测来自德特莫尔德音乐厅。" : "支持 12 秒内的单声道、立体声 IR").font(.caption)
        .foregroundStyle(
          .secondary)
    }.frame(width: 333)
  }
  private func fader(_ i: Int, _ name: String, _ key: WritableKeyPath<Hall, Double>) -> some View {
    Fader3(name, d.score.halls[i][keyPath: key]) { v in d.update { $0.halls[i][keyPath: key] = v } }
  }
}

struct TonePanel3: View {
  @ObservedObject var d: Desk3
  var body: some View {
    let p = d.part
    return ScrollView([.horizontal, .vertical]) {
      HStack(alignment: .top, spacing: 30) {
        VStack(alignment: .leading, spacing: 11) {
          Text(p.name + "   /   " + cn[p.instrument]).font(.headline).foregroundStyle(gold)
          if p.instrument == 0 {
            Picker(
              "钢琴音色", selection: Binding(get: { p.piano }, set: { v in d.change { $0.piano = v } })
            ) {
              ForEach(PianoVoice.allCases, id: \.self) { item in Text(item.title(false)).tag(item) }
            }
          }
          ForEach(0..<3, id: \.self) { i in
            Fader3(["力度", "亮度", "延音"][i], p.tone[i]) { v in d.change { $0.tone[i] = v } }
          }
          HStack {
            pad("AU 乐器与效果", "puzzlepiece.extension", p.au != nil || p.auInstrument != nil) {
              d.sheet = .insert
            }
            pad("效果蓝图", "arrow.triangle.branch", true) { d.sheet = .rig }
          }
        }.frame(width: 302)
        VStack(alignment: .leading, spacing: 11) {
          Text("多重采样   ·   \(p.zones.count) 层").font(.headline).foregroundStyle(gold)
          HStack {
            if [7, 8].contains(p.instrument) {
              pad("载入实录") { d.change { $0.zones = Library3.zones(p.instrument) } }
            }
            pad("恢复默认音库") {
              d.change {
                $0.zones = []
                $0.sample = nil
              }
            }
          }
          Stepper("样本根音  " + pitch(d.assetRoot), value: $d.assetRoot, in: 0...127)
          Stepper("力度上限  \(d.assetVelocity)", value: $d.assetVelocity, in: 1...127)
          pad("导入采样层", "waveform.badge.plus") { d.request("zone") }
          Text("同根音、同力度上限的样本将被替换。").font(.caption).foregroundStyle(.secondary)
        }.frame(width: 256)
        VStack(alignment: .leading, spacing: 9) {
          Text("轨道效果场景").font(.headline).foregroundStyle(gold)
          Menu("载入效果器预设") {
            ForEach(GuitarRig.presets.indices, id: \.self) { i in
              Button(GuitarRig.presets[i].0) { d.change { $0.rig = GuitarRig.presets[i].2 } }
            }
          }
          pad("在光标写入蓝图", "plus") {
            d.change { p in
              p.rigCues.removeAll { abs($0.beat - d.at) < 0.00001 }
              p.rigCues.append(RigCue3(beat: d.at, rig: p.rig))
              p.rigCues.sort { $0.beat < $1.beat }
            }
          }
          ForEach(p.rigCues, id: \.beat) { cue in
            HStack {
              Button(String(format: "%.2f 拍 · %d 个效果器", cue.beat, cue.rig.pedals.count)) {
                d.seek(cue.beat)
                d.change { $0.rig = cue.rig }
              }
              Spacer()
              Button("移除") { d.change { $0.rigCues.removeAll { $0.beat == cue.beat } } }
            }
          }
        }.frame(width: 220)
      }.padding(13)
    }
  }
}
