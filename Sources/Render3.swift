import AVFoundation
import Accelerate

private let block3 = 2048

private struct PCM3 {
  let l, r: [Float]
  let channels: Int
}

// Hold one copy of each source regardless of how many regions reference it.
// Check both input metadata and the actual expanded size of compressed files.
private final class Bank3 {
  private var cache = [Data: PCM3]()
  #if os(iOS)
    private var remaining = 320 * 1024 * 1024
  #else
    private var remaining = 1024 * 1024 * 1024
  #endif
  func load(_ data: Data, seconds: Int = 900) throws -> PCM3 {
    let limit = seconds * 44100
    if let known = cache[data] {
      guard known.l.count <= limit else { throw OpusError("脉冲响应请限制在 12 秒内") }
      return known
    }
    let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try data.write(to: url)
    defer { try? FileManager.default.removeItem(at: url) }
    let file = try AVAudioFile(forReading: url)
    let src = file.processingFormat
    let channels = Int(src.channelCount)
    guard file.length > 0, (1...2).contains(channels), (1000...384000).contains(src.sampleRate)
    else { throw OpusError("请使用有效的单声道或立体声音频") }
    let length = Double(file.length) / src.sampleRate
    guard length <= Double(seconds) + 0.001 else { throw OpusError("音频时长超出 \(seconds) 秒") }
    let frames = Int((length * 44100).rounded())
    guard frames * channels * 4 <= remaining else { throw OpusError("音频解码内存不足，请缩短素材") }
    guard let fmt = AVAudioFormat(standardFormatWithSampleRate: 44100, channels: src.channelCount),
      let converter = AVAudioConverter(from: src, to: fmt),
      let input = AVAudioPCMBuffer(pcmFormat: src, frameCapacity: 8192),
      let output = AVAudioPCMBuffer(pcmFormat: fmt, frameCapacity: 8192)
    else { throw Failure.invalid }
    converter.sampleRateConverterQuality = AVAudioQuality.max.rawValue
    var l = [Float]()
    var r = [Float]()
    l.reserveCapacity(frames)
    if channels == 2 { r.reserveCapacity(frames) }
    while true {
      try Task.checkCancellation()
      var err: NSError?
      var readFailure: Error?
      let status = converter.convert(to: output, error: &err) { count, state in
        let remaining = file.length - file.framePosition
        guard remaining > 0 else {
          state.pointee = .endOfStream
          return nil
        }
        do { try file.read(into: input, frameCount: min(count, 8192, UInt32(remaining))) } catch {
          if (error as NSError).code != -39 { readFailure = error }
          state.pointee = .endOfStream
          return nil
        }
        guard input.frameLength > 0 else {
          state.pointee = .endOfStream
          return nil
        }
        state.pointee = .haveData
        return input
      }
      if let error = readFailure ?? err { throw error }
      let n = Int(output.frameLength)
      guard l.count + n <= limit + 64, (l.count + n) * channels * 4 <= remaining else {
        throw OpusError("解码后的音频超出工程限制")
      }
      for ch in 0..<channels {
        let samples = UnsafeBufferPointer(start: output.floatChannelData![ch], count: n)
        guard samples.allSatisfy({ $0.isFinite && abs($0) <= 64 }) else { throw Failure.invalid }
        if ch == 0 { l.append(contentsOf: samples) } else { r.append(contentsOf: samples) }
      }
      if status == .endOfStream || n == 0 { break }
    }
    guard !l.isEmpty else { throw Failure.invalid }
    remaining -= l.count * channels * 4
    let pcm = PCM3(l: l, r: channels == 1 ? l : r, channels: channels)
    cache[data] = pcm
    return pcm
  }
}

// Uniform partitioned FFT convolution. The input is real, so the left and
// right impulse responses share one complex transform and one overlap-add.
private final class Spectrum3 {
  static let n = 2 * block3
  let data: DSPSplitComplex
  init() {
    let real = UnsafeMutablePointer<Float>.allocate(capacity: Self.n)
    let imag = UnsafeMutablePointer<Float>.allocate(capacity: Self.n)
    real.initialize(repeating: 0, count: Self.n)
    imag.initialize(repeating: 0, count: Self.n)
    data = DSPSplitComplex(realp: real, imagp: imag)
  }
  deinit {
    data.realp.deallocate()
    data.imagp.deallocate()
  }
  func clear() {
    data.realp.update(repeating: 0, count: Self.n)
    data.imagp.update(repeating: 0, count: Self.n)
  }
  func transform(_ setup: FFTSetup, _ direction: Int32) {
    var z = data
    vDSP_fft_zip(setup, &z, 1, vDSP_Length(Self.n.trailingZeroBitCount), direction)
  }
}

private final class Impulse3 {
  let plan: FFTSetup
  var filters = [Spectrum3](), history = [Spectrum3]()
  let sum = Spectrum3(), tail = Spectrum3()
  var head = 0
  init(_ pcm: PCM3) throws {
    guard
      let p = vDSP_create_fftsetup(
        vDSP_Length(Spectrum3.n.trailingZeroBitCount), FFTRadix(kFFTRadix2))
    else { throw Failure.invalid }
    plan = p
    let energy = zip(pcm.l, pcm.r).reduce(0.0) { $0 + Double($1.0 * $1.0 + $1.1 * $1.1) * 0.5 }
    let scale = 1 / Float(max(1, sqrt(energy)) * Double(Spectrum3.n))
    for i in stride(from: 0, to: pcm.l.count, by: block3) {
      let h = Spectrum3()
      for j in 0..<min(block3, pcm.l.count - i) {
        h.data.realp[j] = pcm.l[i + j] * scale
        h.data.imagp[j] = pcm.r[i + j] * scale
      }
      h.transform(plan, FFTDirection(kFFTDirection_Forward))
      filters.append(h)
      history.append(Spectrum3())
    }
  }
  deinit { vDSP_destroy_fftsetup(plan) }
  func process(_ input: [Float], _ left: inout [Float], _ right: inout [Float]) {
    let current = history[head]
    current.clear()
    input.withUnsafeBufferPointer {
      current.data.realp.update(from: $0.baseAddress!, count: $0.count)
    }
    current.transform(plan, FFTDirection(kFFTDirection_Forward))
    sum.clear()
    var dest = sum.data
    for i in filters.indices {
      var x = history[(head - i + filters.count) % filters.count].data
      var h = filters[i].data
      var accumulated = dest
      vDSP_zvma(&x, 1, &h, 1, &accumulated, 1, &dest, 1, vDSP_Length(Spectrum3.n))
    }
    sum.transform(plan, FFTDirection(kFFTDirection_Inverse))
    for i in input.indices {
      left[i] = sum.data.realp[i] + tail.data.realp[i]
      right[i] = sum.data.imagp[i] + tail.data.imagp[i]
      tail.data.realp[i] = sum.data.realp[i + block3]
      tail.data.imagp[i] = sum.data.imagp[i + block3]
    }
    head = (head + 1) % filters.count
  }
}

private final class Return3 {
  var send = [Float](repeating: 0, count: block3)
  private var l = [Float](repeating: 0, count: block3), r = [Float](repeating: 0, count: block3)
  private var delay = [Float](repeating: 0, count: 8192)
  private let impulse: Impulse3?
  private let algo = HallDSP()
  private var hall: Hall
  private let cues: [(Int, Hall)]
  private var next = 0, pending = 0
  init(_ hall: Hall, _ data: Data, _ cues: [RoomCue3], _ clock: BeatClock3, _ bank: Bank3) throws {
    self.hall = hall
    self.cues = cues.map { (sampleFrame(clock.seconds($0.beat)), $0.hall) }
    impulse = data.isEmpty ? nil : try Impulse3(bank.load(data, seconds: 12))
    algo.configure(hall)
  }
  func add(_ first: Int, _ count: Int, _ left: inout [Float], _ right: inout [Float]) {
    for i in 0..<count {
      while next < cues.count && cues[next].0 <= first + i {
        hall = cues[next].1
        algo.configure(hall)
        next += 1
      }
      if impulse != nil {
        let t = first + i
        let input = hall.enabled ? send[i] * Float(hall.mix) : 0
        delay[t & 8191] = input
        send[i] = delay[(t - Int((hall.predelay * 5292).rounded())) & 8191]
        if input != 0 { pending = 13 * 44100 }
      } else {
        let wet = algo.run(send[i])
        left[first + i] += wet.0
        right[first + i] += wet.1
      }
    }
    if let impulse, pending > 0 {
      impulse.process(send, &l, &r)
      for i in 0..<count {
        left[first + i] += l[i]
        right[first + i] += r[i]
      }
      pending -= count
    }
    send.withUnsafeMutableBufferPointer { $0.update(repeating: 0) }
  }
}

private struct Attack3 {
  let note: Tone3
  let start, stop: Int
  let source: GuitarSource
  static func list(_ p: Part3, _ clock: BeatClock3, _ budget: inout Int, until endFrame: Int)
    throws -> [Attack3]
  {
    var result = [Attack3]()
    // Resolve the sustain pedal's downward crossings once. A held note
    // remains active until the first such crossing following its key-up.
    let pedal = p.curves["sustain"] ?? []
    var releases = [Double]()
    for (a, b) in zip(pedal, pedal.dropFirst()) where a.value >= 0.5 && b.value < 0.5 {
      var l = a.beat
      var h = b.beat
      for _ in 0..<25 {
        let q = (l + h) * 0.5
        if p.value("sustain", at: q) >= 0.5 { l = q } else { h = q }
      }
      releases.append(h)
    }
    for n in p.notes {
      let time = clock.seconds(n.start) + n.lag
      let start = sampleFrame(time)
      let end = n.start + n.duration
      var gate = max(1, sampleFrame(clock.seconds(end) + n.lag) - start)
      let source = p.rigCues.last(where: { $0.beat <= n.start })?.rig.source ?? p.rig.source
      let drum = p.instrument == 3 || p.instrument == 21
      let repeatRate = n.style == "roll" ? 15 : 10
      let repeating = n.style == "roll" || n.style == "tremolo"
      let period = 44100 / repeatRate
      let attacks = repeating ? max(1, (gate + period / 2) / period) : 1
      budget -= attacks
      guard budget >= 0 else { throw OpusError("轮指和震奏展开后音符过多") }
      if !repeating {
        if drum { gate = 4 * 44100 }
        switch n.style {
        case "staccato": gate = min(7800, gate * 2 / 5)
        case "pizzicato": gate = min(6300, gate)
        case "legato": gate += 1800
        default: break
        }
        if !drum && p.value("sustain", at: end) >= 0.5 {
          var low = 0
          var high = releases.count
          while low < high {
            let mid = (low + high) / 2
            if releases[mid] <= end { low = mid + 1 } else { high = mid }
          }
          let release = low < releases.count ? releases[low] : clock.length
          gate = max(gate, sampleFrame(clock.seconds(release)) - start)
        }
      }
      for k in 0..<attacks {
        var note = n
        let onset = start + k * period
        guard onset < endFrame else { break }
        let length = repeating ? min(gate - k * period, period + 500) : gate
        if repeating {
          let pattern = [1.0, 0.77, 0.88, 0.80, 0.94]
          note.velocity = max(1, Int(Double(n.velocity) * pattern[k % pattern.count]))
        }
        let stop = min(endFrame, onset + max(1, length))
        result.append(Attack3(note: note, start: onset, stop: stop, source: source))
      }
    }
    return result.sorted { $0.start < $1.start }
  }
}

private struct Layer3 {
  let root, velocity: Int
  let pcm: PCM3
}

private final class Player3 {
  let event: Attack3
  let synth: SampleVoice?
  let pcm: PCM3?
  let gain: Float, tuning: Double
  let release: Int
  var stop: Int
  var phase = 0.0
  let moving: Bool

  init(_ e: Attack3, _ part: Part3, _ layers: [Layer3], _ variation: Int) throws {
    event = e
    stop = e.stop
    let n = e.note
    moving =
      part.curves["pitch"]?.isEmpty == false || n.bend != 0
      || ["slide", "vibrato", "bend"].contains(n.style)
    let short = ["staccato", "pizzicato", "tremolo", "roll"].contains(n.style)
    if !layers.isEmpty {
      let velocity = layers.first { $0.velocity >= n.velocity }?.velocity ?? layers.last!.velocity
      let zone = layers.lazy.filter { $0.velocity == velocity }.min {
        abs($0.root - n.pitch) < abs($1.root - n.pitch)
      }!
      pcm = zone.pcm
      tuning = exp2(Double(n.pitch - zone.root) / 12)
      gain = Float(part.tone[0] * pow(Double(n.velocity) / 127, 1.2))
      release = short ? 1150 : Int(1000 + part.tone[2] * 7500)
      synth = nil
    } else {
      var t = part.instrument
      if n.style == "pizzicato", (9...12).contains(t), (36...91).contains(n.pitch),
        let i = extras.firstIndex(where: { $0.program == 45 })
      {
        t = i + 22
      }
      let note = Note(t: t, n: n.pitch, s: 0, d: 1, v: n.velocity)
      guard let voice = SampleVoice(note, part.tone, variation, e.source, part.piano)
      else { throw OpusError("内置音色缺少采样：\(part.name) · \(n.pitch)") }
      if short { voice.release = min(voice.release, n.style == "roll" ? 700 : 1500) }
      synth = voice
      release = voice.release
      tuning = 1
      pcm = nil
      gain = 1
    }
  }
  func ratio(_ frame: Int, _ p: Part3, _ clock: BeatClock3) -> Double {
    let note = event.note
    var pitch = p.value("pitch", at: clock.beat(Double(frame) / 44100))
    let seconds = Double(max(0, frame - event.start)) / 44100
    let position = min(1, Double(frame - event.start) / Double(max(1, event.stop - event.start)))
    switch note.style {
    case "slide":
      let distance = note.bend == 0 ? 3 : note.bend
      let f = max(0, 1 - max(position * 1.4, seconds / 0.24))
      pitch -= distance * f * f
    case "vibrato":
      let width = note.bend == 0 ? 0.25 : note.bend
      pitch += width * min(1, seconds * 5) * sin(seconds * 34.56)
    default:
      let amount = note.style == "bend" && note.bend == 0 ? 2 : note.bend
      let f = clip((position - 0.10) * 2, 0, 1)
      pitch += amount * f * f * (3 - 2 * f)
    }
    return exp2(pitch / 12)
  }
  func render(
    _ l: UnsafeMutableBufferPointer<Float>, _ r: UnsafeMutableBufferPointer<Float>,
    _ scratch: UnsafeMutableBufferPointer<Float>, _ first: Int,
    _ p: Part3, _ clock: BeatClock3
  ) -> Bool {
    var i = max(0, event.start - first)
    let z = min(l.count, stop + release - first)
    while i < z {
      let next = moving ? min(i + 64, z) : z
      let scale = moving ? ratio(first + i, p, clock) : 1
      let step = moving ? (ratio(first + next, p, clock) - scale) / Double(next - i) : 0
      if let synth {
        let out = UnsafeMutableBufferPointer(rebasing: l[i..<next])
        let side = UnsafeMutableBufferPointer(rebasing: r[i..<next])
        if !synth.render(
          out, send: scratch, from: first + i, start: event.start, stop: stop, space: 0,
          right: side, speedScale: scale, speedStep: step)
        {
          return false
        }
      } else if let pcm {
        for j in i..<next {
          let k = Int(phase)
          guard k < pcm.l.count - 1 else { return false }
          let f = Float(phase - Double(k))
          let off = min(1, Float(stop + release - first - j) / Float(release))
          let amp = gain * off * off * min(1, Float(first + j - event.start) / 32)
          l[j] += (pcm.l[k] + f * (pcm.l[k + 1] - pcm.l[k])) * amp
          r[j] += (pcm.r[k] + f * (pcm.r[k + 1] - pcm.r[k])) * amp
          phase += tuning * (scale + Double(j - i) * step)
        }
      }
      i = next
    }
    return first + l.count < stop + release
  }
}

private struct Region3 {
  let pcm: PCM3
  let start, offset, count, end, fadeIn, fadeOut: Int
  let gain: Float
  init(_ clip: Clip3, _ bank: Bank3, _ clock: BeatClock3, until endFrame: Int) throws {
    pcm = try bank.load(clip.audio)
    start = sampleFrame(clock.seconds(clip.start))
    offset = sampleFrame(clip.offset)
    count = min(sampleFrame(clip.duration), pcm.l.count - offset)
    guard count > 0 else { throw OpusError("音频片段「\(clip.name)」超出素材时长") }
    // Stop reading at the score boundary without moving the clip's original fade.
    end = min(endFrame, start + count)
    fadeIn = sampleFrame(clip.fadeIn)
    fadeOut = sampleFrame(clip.fadeOut)
    gain = Float(clip.gain)
  }
  func mix(_ first: Int, _ l: inout [Float], _ r: inout [Float]) {
    let a = max(0, start - first)
    let b = min(l.count, end - first)
    guard a < b else { return }
    for i in a..<b {
      let age = first + i - start
      var level = gain
      if age < fadeIn { level *= Float(age) / Float(fadeIn) }
      if count - age - 1 < fadeOut { level *= Float(count - age - 1) / Float(fadeOut) }
      l[i] += level * pcm.l[offset + age]
      r[i] += level * pcm.r[offset + age]
    }
  }
}

private final class Channel3 {
  let p: Part3
  let clock: BeatClock3
  let audible: Bool
  let events: [Attack3], layers: [Layer3], clips: [Region3], cues: [(Int, GuitarRig)]
  let instrument: AUSource3?
  let unit: Plugins3.Insert?
  let leftBus = GuitarBus(), rightBus = GuitarBus()
  var eq: Equalizer3
  var l = [Float](repeating: 0, count: block3), r = [Float](repeating: 0, count: block3)
  private var scratch = [Float](repeating: 0, count: block3)
  private var next = 0, cue = 0, origin = 0, region = 0
  private var active = [Player3](), playing = [Region3]()
  private var detector: Float = 0
  private var hasRig = false

  init(
    _ p: Part3, _ clock: BeatClock3, _ bank: Bank3, _ audible: Bool, _ budget: inout Int,
    until endFrame: Int
  ) throws {
    self.p = p
    self.clock = clock
    self.audible = audible
    eq = Equalizer3(p.lowDB, p.midDB, p.highDB)
    clips = try p.clips.filter(\.enabled).map { try Region3($0, bank, clock, until: endFrame) }
      .sorted {
        $0.start < $1.start
      }
    // The AU owns this track's MIDI scheduler and voice state. Keep the
    // other sources in the project but do not decode them while it is active.
    instrument = p.auInstrument == nil ? nil : try AUSource3(part: p, clock: clock, until: endFrame)
    if instrument != nil {
      layers = []
    } else if !p.zones.isEmpty {
      layers = try p.zones.map {
        Layer3(root: $0.root, velocity: $0.maxVelocity, pcm: try bank.load($0.audio))
      }
      .sorted { $0.velocity < $1.velocity }
    } else if let data = p.sample {
      layers = [Layer3(root: p.root, velocity: 127, pcm: try bank.load(data))]
    } else {
      layers = []
    }
    events = instrument == nil ? try Attack3.list(p, clock, &budget, until: endFrame) : []
    cues = p.rigCues.map { (sampleFrame(clock.seconds($0.beat)), $0.rig) }
    unit = try p.au.map { try Plugins3.Insert(id: $0) }
    configure(p.rig)
    // Discard only this plug-in's leading latency. The next rendered
    // block starts at project time zero even when other tracks are dry.
    if let unit {
      while origin < unit.latencyFrames { try fill(min(block3, unit.latencyFrames - origin)) }
    }
  }
  private func configure(_ rig: GuitarRig) {
    hasRig = !rig.bypass && (!rig.pedals.isEmpty || rig.links != nil || rig.output != 0.5)
    leftBus.configure(rig)
    rightBus.configure(rig)
  }
  func fill(_ count: Int) throws {
    let first = origin
    let end = first + count
    origin = end
    if l.count != count {
      l = [Float](repeating: 0, count: count)
      r = [Float](repeating: 0, count: count)
    } else {
      l.withUnsafeMutableBufferPointer { $0.update(repeating: 0) }
      r.withUnsafeMutableBufferPointer { $0.update(repeating: 0) }
    }
    while next < events.count && events[next].start < end {
      let event = events[next]
      if p.instrument == 3 && (event.note.pitch == 2 || event.note.pitch == 10) {
        for voice in active where voice.event.note.pitch == 5 {
          voice.stop = min(voice.stop, event.start - voice.release + 500)
        }
      }
      guard active.count < 512 else { throw OpusError("「\(p.name)」同时发声音符过多") }
      active.append(try Player3(event, p, layers, next))
      next += 1
    }
    while region < clips.count && clips[region].start < end {
      playing.append(clips[region])
      region += 1
    }
    let sound = instrument != nil || !active.isEmpty || !playing.isEmpty
    // The instrument stream is upstream of clips, pedals, EQ and the
    // optional effect AU, including during effect latency compensation.
    try instrument?.run(&l, &r)
    if !active.isEmpty {
      l.withUnsafeMutableBufferPointer { left in
        r.withUnsafeMutableBufferPointer { right in
          scratch.withUnsafeMutableBufferPointer { tmp in
            active.removeAll { !$0.render(left, right, tmp, first, p, clock) }
          }
        }
      }
    }
    for c in playing { c.mix(first, &l, &r) }
    playing.removeAll { $0.end <= end }
    var a = first
    while a < end {
      while cue < cues.count && cues[cue].0 <= a {
        configure(cues[cue].1)
        cue += 1
      }
      let z = cue < cues.count ? min(end, cues[cue].0) : end
      if hasRig {
        let range = (a - first)..<(z - first)
        l.withUnsafeMutableBufferPointer {
          leftBus.run(UnsafeMutableBufferPointer(rebasing: $0[range]), active: sound)
        }
        r.withUnsafeMutableBufferPointer {
          rightBus.run(UnsafeMutableBufferPointer(rebasing: $0[range]), active: sound)
        }
      }
      a = z
    }
    if eq.enabled {
      for i in 0..<count {
        let v = eq.run(Double(l[i]), Double(r[i]))
        l[i] = Float(v.x)
        r[i] = Float(v.y)
      }
    }
    try unit?.run(&l, &r)
  }
  private func values(_ frame: Int) -> SIMD4<Float> {
    let beat = clock.beat(Double(frame) / 44100)
    let volume = p.value("volume", at: beat) * p.value("expression", at: beat)
    let pan = p.value("pan", at: beat)
    return SIMD4(
      Float(volume * sqrt(1 - pan)), Float(volume * sqrt(1 + pan)),
      Float(volume * p.value("sendA", at: beat)), Float(volume * p.value("sendB", at: beat)))
  }
  func mix(
    _ first: Int, key: Channel3?, _ left: inout [Float], _ right: inout [Float],
    _ a: inout [Float], _ b: inout [Float]
  ) {
    let amount = Float(p.ducking)
    var v = values(first)
    let step = p.curves.isEmpty ? block3 : 64
    for base in stride(from: 0, to: l.count, by: step) {
      let end = min(base + step, l.count)
      let goal = p.curves.isEmpty ? v : values(first + end)
      let slope = (goal - v) / Float(end - base)
      for i in base..<end {
        var duck: Float = 1
        if let key, amount > 0 {
          let x = max(abs(key.l[i]), abs(key.r[i]))
          detector += (x - detector) * (x > detector ? 0.009 : 0.00015)
          duck = 1 / (1 + amount * min(9, detector * 18))
        }
        let x = l[i] * duck
        let y = r[i] * duck
        left[first + i] += v.x * x
        right[first + i] += v.y * y
        let send = (x + y) * 0.5
        a[i] += send * v.z
        b[i] += send * v.w
        v += slope
      }
      v = goal
    }
  }
}

// Each dry channel and each shared return gets the same time window. In remix
// mode the current mix slice temporarily holds just one contribution. Keep its
// running sum in a single scratch block, independent of song or track count.
private final class RemixPackage3 {
  private struct Manifest: Encodable {
    struct Track: Encodable {
      let index: Int
      let id: UUID
      let name: String
      let file: String
    }
    let version = 1
    let rate = 44100
    let bits = 32
    let format = "float32"
    let channels = 2
    let frames: Int
    let tailSeconds: Double
    let dry: [Track]
    let returns = ["return-A.wav", "return-B.wav"]
    let reference = "premaster.wav"
  }

  private let files: [FileHandle]
  private var block = [Float](repeating: 0, count: block3 * 2)
  private var sum = [Float](repeating: 0, count: block3 * 2)

  init(_ directory: URL, score: Opus, mix: [Channel3], frames: Int, tail: Double) throws {
    let dry: [Manifest.Track] = try mix.map { track in
      guard let i = score.parts.firstIndex(where: { $0.id == track.p.id }) else {
        throw Failure.invalid
      }
      return Manifest.Track(
        index: i, id: track.p.id, name: track.p.name, file: String(format: "dry-%02d.wav", i))
    }
    let manifest = Manifest(frames: frames, tailSeconds: tail, dry: dry)
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.sortedKeys, .prettyPrinted]
    try encoder.encode(manifest).write(to: directory.appendingPathComponent("manifest.json"))
    let header = Bounce3.wavHeader(frames: frames, rate: manifest.rate, bits: manifest.bits)
    let names = dry.map(\.file) + manifest.returns + [manifest.reference]
    files = try names.map { name in
      let url = directory.appendingPathComponent(name)
      try header.write(to: url, options: .withoutOverwriting)
      let handle = try FileHandle(forWritingTo: url)
      try handle.seekToEnd()
      return handle
    }
  }

  private func write(_ slot: Int, _ data: [Float], _ frames: Int) throws {
    try data.withUnsafeBytes { raw in
      try files[slot].write(contentsOf: Data(raw.prefix(frames * 8)))
    }
  }
  func collect(_ slot: Int, _ first: Int, _ frames: Int, _ l: inout [Float], _ r: inout [Float])
    throws
  {
    for i in 0..<frames {
      let x = l[first + i]
      let y = r[first + i]
      guard x.isFinite && y.isFinite else { throw Failure.invalid }
      block[2 * i] = x
      block[2 * i + 1] = y
      sum[2 * i] += x
      sum[2 * i + 1] += y
      l[first + i] = 0
      r[first + i] = 0
    }
    try write(slot, block, frames)
  }
  func restore(_ first: Int, _ frames: Int, _ l: inout [Float], _ r: inout [Float]) throws {
    try write(files.count - 1, sum, frames)
    for i in 0..<frames {
      l[first + i] = sum[2 * i]
      r[first + i] = sum[2 * i + 1]
    }
    sum.withUnsafeMutableBufferPointer { $0.update(repeating: 0) }
  }
  func close() throws {
    for file in files { try file.close() }
  }
}

enum Render3 {
  static let maxTailSeconds = 12

  static func frameCount(duration: Double, tail: Double) throws -> Int {
    guard tail.isFinite, (0...Double(maxTailSeconds)).contains(tail)
    else { throw OpusError("尾音需在 0–12 秒内") }
    guard duration > 0, duration + tail <= 900 else { throw OpusError("含尾音的总时长需在 15 分钟内") }
    // Round the two spans independently so tempo ramps never shift the tail's
    // frame count. At exactly 15 minutes two half-frame ties can round up twice.
    return min(44100 * 900, sampleFrame(duration) + sampleFrame(tail))
  }

  static func render(
    _ score: Opus, solo: UUID? = nil, tail: Double = 0, progress: ((Double) -> Void)? = nil
  ) throws -> Bounce3 {
    try bounce(score, solo: solo, tail: tail, directory: nil, progress: progress)
  }

  /// Export native 44.1 kHz, float32 premaster components and return the usual
  /// mastered bounce from the same pass, including any stateful plug-ins.
  static func remix(_ score: Opus, to directory: URL, tail: Double = 0) throws -> Bounce3 {
    let fm = FileManager.default
    guard !fm.fileExists(atPath: directory.path) else {
      throw OpusError("输出目录已存在，请指定新目录")
    }
    let stage = directory.deletingLastPathComponent().appendingPathComponent(
      "Bandroom-Remixing-" + UUID().uuidString, isDirectory: true)
    try fm.createDirectory(at: stage, withIntermediateDirectories: false)
    defer { try? fm.removeItem(at: stage) }
    let result = try bounce(score, solo: nil, tail: tail, directory: stage, progress: nil)
    try Task.checkCancellation()
    try fm.moveItem(at: stage, to: directory)
    return result
  }

  private static func bounce(
    _ score: Opus, solo: UUID?, tail: Double, directory: URL?, progress: ((Double) -> Void)?
  ) throws -> Bounce3 {
    _ = try score.checked()
    let clock = score.clock
    let count = try frameCount(duration: clock.duration, tail: tail)
    // A tail extends the existing signal chain, never the source timeline.
    // Preserve the original scheduling (including AU lookahead) without a tail.
    let sourceEnd = count > sampleFrame(clock.duration) ? sampleFrame(clock.duration) : Int.max
    guard count > 0, solo == nil || score.parts.contains(where: { $0.id == solo }) else {
      throw OpusError("分轨不存在，或工程长度无效")
    }
    try Task.checkCancellation()
    progress?(0)
    let bank = Bank3()
    let a = try Return3(score.halls[0], score.impulses[0], score.rooms, clock, bank)
    let b = try Return3(score.halls[1], score.impulses[1], [], clock, bank)
    let anySolo = score.parts.contains(where: \.solo)
    let audible = score.parts.filter {
      if let solo { return $0.id == solo }
      return !$0.mute && (!anySolo || $0.solo)
    }
    let ids = Set(audible.map(\.id))
    // A muted or non-soloed key still drives its pre-fader detector.
    let keys = Set(audible.filter { $0.ducking > 0 }.compactMap(\.sidechain))
    var budget = 500000
    var tracks = [Channel3]()
    for p in score.parts where ids.contains(p.id) || keys.contains(p.id) {
      try Task.checkCancellation()
      if p.notes.isEmpty && !p.clips.contains(where: \.enabled) && p.au == nil { continue }
      tracks.append(try Channel3(p, clock, bank, ids.contains(p.id), &budget, until: sourceEnd))
    }
    let index = Dictionary(uniqueKeysWithValues: tracks.map { ($0.p.id, $0) })
    let mix = tracks.filter(\.audible)
    let package = try directory.map {
      try RemixPackage3($0, score: score, mix: mix, frames: count, tail: tail)
    }
    var left = [Float](repeating: 0, count: count)
    var right = [Float](repeating: 0, count: count)
    progress?(0.04)
    var last = 0.04
    for first in stride(from: 0, to: count, by: block3) {
      try Task.checkCancellation()
      let frames = min(block3, count - first)
      for channel in tracks { try channel.fill(frames) }
      for (i, channel) in mix.enumerated() {
        let key = channel.p.sidechain.flatMap { index[$0] }
        channel.mix(first, key: key, &left, &right, &a.send, &b.send)
        try package?.collect(i, first, frames, &left, &right)
      }
      a.add(first, frames, &left, &right)
      try package?.collect(mix.count, first, frames, &left, &right)
      b.add(first, frames, &left, &right)
      try package?.collect(mix.count + 1, first, frames, &left, &right)
      try package?.restore(first, frames, &left, &right)
      let done = 0.04 + 0.84 * Double(first + frames) / Double(count)
      if done - last >= 0.01 {
        progress?(done)
        last = done
      }
    }
    try package?.close()
    let meter = try score.master.finish(&left, &right, progress)
    progress?(1)
    return Bounce3(left: left, right: right, lufs: meter.lufs, peakDB: meter.peakDB)
  }
}
