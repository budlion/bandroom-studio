import AVFoundation

/// One independent, offline AU instrument per track. A nil Part3.auInstrument keeps the
/// original bank, piano, guitar and imported sample settings intact.
final class AUSource3 {
  static let dlsID = "6170706c-61756d75-646c7320"
  static let gmKey = UInt64.max - 1
  static let gmNames = [
    "大钢琴 亮音钢琴 电子大钢琴 酒吧钢琴 电钢琴1 电钢琴2 羽管键琴 击弦古钢琴",
    "钢片琴 钟琴 八音盒 颤音琴 马林巴 木琴 管钟 扬琴",
    "拉杆风琴 打击风琴 摇滚风琴 管风琴 簧风琴 手风琴 口琴 探戈手风琴",
    "尼龙吉他 钢弦吉他 爵士吉他 清音吉他 闷音吉他 过载吉他 失真吉他 吉他泛音",
    "原声贝斯 指弹贝斯 拨片贝斯 无品贝斯 击弦贝斯1 击弦贝斯2 合成贝斯1 合成贝斯2",
    "小提琴 中提琴 大提琴 低音提琴 震弓弦乐 拨弦 竖琴 定音鼓",
    "弦乐合奏1 弦乐合奏2 合成弦乐1 合成弦乐2 合唱啊声 合唱呜声 合成人声 管弦齐奏",
    "小号 长号 大号 弱音小号 圆号 铜管合奏 合成铜管1 合成铜管2",
    "高音萨克斯 中音萨克斯 次中音萨克斯 上低音萨克斯 双簧管 英国管 巴松 单簧管",
    "短笛 长笛 竖笛 排箫 吹瓶 尺八 口哨 陶笛",
    "方波 锯齿波 汽笛 吹管 失真主音 人声主音 五度音 贝斯主音",
    "幻想 暖音 复音合成 合唱垫底 弓弦垫底 金属音 光环 扫频",
    "雨声 电影 水晶 氛围 亮音 精灵 回声 科幻",
    "西塔琴 班卓琴 三味线 筝 卡林巴 风笛 民间提琴 唢呐",
    "铃铛 阿果果鼓 钢鼓 木鱼 太鼓 筒鼓 合成鼓 反向镲",
    "吉他杂音 呼吸 海浪 鸟鸣 电话 直升机 掌声 枪声",
  ].flatMap { $0.components(separatedBy: " ") }
  struct Preset: Identifiable {
    let id: Int
    let name: String
  }
  static func inspect(_ id: String) throws -> ([Plugins3.Knob], [Preset]) {
    let au = try Plugins3.open(id, instrument: true)
    defer { au.deallocateRenderResources() }
    let presets = (au.factoryPresets ?? []).map { Preset(id: $0.number, name: $0.name) }
    return (Plugins3.knobs(au), presets)
  }
  static func audition(_ id: String) throws -> Float {
    var track = Part3(name: "AU", instrument: 0)
    track.auInstrument = id
    track.notes = [
      Tone3(pitch: 60, start: 0, duration: 1, velocity: 95),
      Tone3(pitch: 67, start: 1, duration: 1, velocity: 91),
    ]
    let clock = BeatClock3([Bar3()])
    let unit = try AUSource3(part: track, clock: clock)
    var peak: Float = 0
    var frames = sampleFrame(clock.duration)
    while frames > 0 {
      var left = [Float](repeating: 0, count: min(2048, frames))
      var right = left
      try unit.run(&left, &right)
      for i in left.indices { peak = max(peak, abs(left[i]), abs(right[i])) }
      frames -= left.count
    }
    return peak
  }
  private struct Event {
    let frame: Int, priority: Int
    let data: [UInt8]
  }
  private let au: AUAudioUnit
  private let legacy: AudioUnit?
  private let block: AURenderBlock
  private let schedule: AUScheduleMIDIEventBlock?
  private let buffer: AVAudioPCMBuffer
  private let stereo: Bool
  private let label: String
  private var arrived = false
  private var events = [Event]()
  private var next = 0, position = 0, end = 0
  init(part: Part3, clock: BeatClock3, until endFrame: Int = .max) throws {
    guard let id = part.auInstrument else { throw OpusError("未选择 AU 乐器") }
    label = part.name
    au = try Plugins3.open(id, instrument: true)
    legacy = (au as? AUAudioUnitV2Bridge)?.audioUnit
    block = au.renderBlock
    schedule = au.scheduleMIDIEventBlock
    let f = au.outputBusses[0].format
    let latency = au.latency
    stereo = f.channelCount == 2
    guard latency.isFinite, (0...30).contains(latency), legacy != nil || schedule != nil,
      f.sampleRate == 44100, !f.isInterleaved, f.commonFormat == .pcmFormatFloat32,
      f.channelCount == 1 || f.channelCount == 2,
      let pcm = AVAudioPCMBuffer(pcmFormat: f, frameCapacity: 512)
    else { throw OpusError("AU 乐器不支持 MIDI 或 44.1 kHz 浮点输出") }
    buffer = pcm
    let skip = sampleFrame(latency)
    end = sampleFrame(clock.duration) + skip
    let channel: UInt8 = part.instrument == 3 ? 9 : 0
    if Plugins3.base(id) == Self.dlsID, channel == 0, let program = Plugins3.stored(id)[Self.gmKey]
    {
      events.append(Event(frame: 0, priority: 0, data: [0xc0, UInt8(clip(program, 0, 127)), 0]))
    }
    for n in part.notes {
      let from = sampleFrame(clock.seconds(n.start) + n.lag)
      guard from < endFrame else { continue }
      let to = min(
        endFrame, max(from + 1, sampleFrame(clock.seconds(n.start + n.duration) + n.lag)))
      let key = UInt8(
        clamping: part.instrument == 3 && drums.indices.contains(n.pitch) ? drums[n.pitch] : n.pitch
      )
      events.append(
        Event(frame: from, priority: 2, data: [0x90 | channel, key, UInt8(clamping: n.velocity)]))
      events.append(Event(frame: to, priority: 1, data: [0x80 | channel, key, 0]))
    }
    // A held pedal changes only at a point. For interpolated lanes, find the threshold crossing.
    let pedals = part.curves["sustain"] ?? []
    if let first = pedals.first {
      func pedal(_ beat: Double, _ down: Bool) {
        let frame = sampleFrame(clock.seconds(beat))
        guard frame < endFrame else { return }
        events.append(
          Event(
            frame: frame, priority: 0,
            data: [0xb0 | channel, 64, down ? 127 : 0]))
      }
      pedal(0, first.value >= 0.5)
      for (a, b) in zip(pedals, pedals.dropFirst()) where (a.value >= 0.5) != (b.value >= 0.5) {
        var low = a.beat
        var high = b.beat
        if a.shape != "hold" {
          for _ in 0..<28 {
            let mid = (low + high) * 0.5
            if (part.value("sustain", at: mid) >= 0.5) == (a.value >= 0.5) {
              low = mid
            } else {
              high = mid
            }
          }
        }
        pedal(high, b.value >= 0.5)
      }
      // Release sustained voices at the score boundary and keep rendering
      // their natural decay through the same offline AU.
      if endFrame != .max {
        events.append(Event(frame: endFrame, priority: 0, data: [0xb0 | channel, 64, 0]))
      }
    }
    let pitch = part.curves["pitch"] ?? []
    if let first = pitch.first {
      let span = clip(ceil(pitch.map { abs($0.value) }.max() ?? 2), 2, 24)
      // MIDI pitch-bend sensitivity, in semitones. Some instruments override RPN 0.
      let rpn: [(UInt8, UInt8)] = [
        (101, 0), (100, 0), (6, UInt8(span)), (38, 0), (101, 127), (100, 127),
      ]
      for (cc, v) in rpn {
        events.append(Event(frame: 0, priority: 0, data: [0xb0 | channel, cc, v]))
      }
      func wheel(_ frame: Int, _ value: Double) {
        let bend = clip(Int((8192 + value * 8192 / span).rounded()), 0, 16383)
        events.append(
          Event(
            frame: frame, priority: 0, data: [0xe0 | channel, UInt8(bend & 127), UInt8(bend >> 7)]))
      }
      wheel(0, first.value)
      for (a, b) in zip(pitch, pitch.dropFirst()) {
        let from = sampleFrame(clock.seconds(a.beat))
        let to = sampleFrame(clock.seconds(b.beat))
        if a.shape != "hold", a.value != b.value {
          for t in stride(from: from + 441, to: to, by: 441) {
            wheel(t, part.value("pitch", at: clock.beat(Double(t) / 44100)))
          }
        }
        wheel(to, b.value)
      }
    }
    events.sort { ($0.frame, $0.priority) < ($1.frame, $1.priority) }
    var remaining = skip
    while remaining > 0 {
      let size = min(512, remaining)
      try pull(size)
      remaining -= size
    }
  }
  deinit { au.deallocateRenderResources() }
  private func pull(_ count: Int) throws {
    while next < events.count, events[next].frame < position + count {
      let event = events[next]
      let offset = max(0, event.frame - position)
      let d = event.data
      if let legacy {
        let result = MusicDeviceMIDIEvent(
          legacy, UInt32(d[0]), UInt32(d[1]), UInt32(d[2]), UInt32(offset))
        guard result == noErr else { throw OpusError("AU 乐器拒绝 MIDI 消息（\(result)）") }
      } else if let schedule {
        d.withUnsafeBufferPointer {
          schedule(AUEventSampleTimeImmediate + Int64(offset), 0, 3, $0.baseAddress!)
        }
      }
      next += 1
    }
    buffer.frameLength = UInt32(count)
    if let data = buffer.floatChannelData {
      for c in 0..<(stereo ? 2 : 1) { data[c].update(repeating: 0, count: count) }
    }
    var flags = AudioUnitRenderActionFlags()
    var stamp = AudioTimeStamp()
    stamp.mSampleTime = Double(position)
    stamp.mFlags = .sampleTimeValid
    let status: OSStatus
    if let legacy {
      status = AudioUnitRender(
        legacy, &flags, &stamp, 0, UInt32(count), buffer.mutableAudioBufferList)
    } else {
      status = block(&flags, &stamp, UInt32(count), 0, buffer.mutableAudioBufferList, nil)
    }
    guard status == noErr else { throw OpusError("「\(label)」AU 音源渲染失败（\(status)），请检查音色库") }
    position += count
  }
  func run(_ left: inout [Float], _ right: inout [Float]) throws {
    guard left.count == right.count else { throw OpusError("AU 乐器左右声道长度不一致") }
    var i = 0
    while i < left.count {
      try Task.checkCancellation()
      let count = min(512, left.count - i)
      try pull(count)
      guard let channels = buffer.floatChannelData else { throw OpusError("AU 乐器未返回音频") }
      for j in 0..<count {
        let l = channels[0][j]
        let r = channels[stereo ? 1 : 0][j]
        guard l.isFinite, r.isFinite, abs(l) <= 128, abs(r) <= 128 else {
          throw OpusError("AU 乐器输出异常")
        }
        if abs(l) > 1e-8 || abs(r) > 1e-8 { arrived = true }
        left[i + j] += l
        right[i + j] += r
      }
      i += count
    }
    if position >= end, !arrived, events.contains(where: { $0.priority == 2 }) {
      throw OpusError("「\(label)」AU 乐器没有声音，请配置音色库或切回内置音源")
    }
  }
}
