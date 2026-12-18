import AVFoundation
import Accelerate

struct Master3: Codable, Equatable {
  var gainDB: Double = 0, threshold: Double = -12, ratio: Double = 2, ceiling: Double = -1
  var lowDB: Double = 0, midDB: Double = 0, highDB: Double = 0
  var valid: Bool {
    (-60...24).contains(gainDB) && (-80...0).contains(threshold)
      && (1...40).contains(ratio) && (-30...0).contains(ceiling)
      && [lowDB, midDB, highDB].allSatisfy { (-24...24).contains($0) }
  }

  func finish(_ left: inout [Float], _ right: inout [Float], _ progress: ((Double) -> Void)?) throws
    -> (lufs: Double, peakDB: Double)
  {
    guard valid, left.count == right.count, !left.isEmpty else { throw Failure.invalid }
    let n = left.count
    var eq = Equalizer3(lowDB, midDB, highDB)
    let makeup = pow(10, gainDB / 20)
    let knee = pow(10, threshold / 20)
    let slope = 1.0 / ratio - 1
    var envelope = 0.0
    for i in 0..<n {
      if i & 65535 == 0 { try Task.checkCancellation() }
      let x = eq.run(Double(left[i]), Double(right[i]))
      let detector = max(abs(x.x), abs(x.y))
      envelope += (detector - envelope) * (detector > envelope ? 0.00283 : 0.000189)
      let gain = envelope > knee && slope < 0 ? makeup * pow(envelope / knee, slope) : makeup
      let fade = min(1.0, Double(n - 1 - i) / 220)
      left[i] = Float(x.x * gain * fade)
      right[i] = Float(x.y * gain * fade)
      guard left[i].isFinite && right[i].isFinite else { throw Failure.invalid }
    }
    progress?(0.91)
    // Stereo-linked 5 ms lookahead. A monotonic queue holds the smallest
    // permitted gain. Smoothing it over the lookahead avoids a gain step.
    let ceilingGain = Float(pow(10, ceiling / 20))
    let window = 220
    var indices = [Int](repeating: 0, count: window + 1)
    var limits = [Double](repeating: 1, count: window + 1)
    var history = [Double](repeating: 1, count: window)
    var start = 0
    var end = 0
    var level = 1.0
    var sum = Double(window)
    for i in 0..<(n + window - 1) {
      let peak = i < n ? max(abs(left[i]), abs(right[i])) : 0
      let limit = peak > ceilingGain ? Double(ceilingGain / peak) : 1
      let size = indices.count
      if end > start && indices[start % size] <= i - window { start += 1 }
      while end > start && limits[(end - 1) % size] >= limit { end -= 1 }
      limits[end % size] = limit
      indices[end % size] = i
      end += 1
      level = min(limits[start % size], level + (1 - level) * 0.00028)
      sum += level - history[i % window]
      history[i % window] = level
      if i >= window - 1 {
        let gain = Float(sum / Double(window))
        left[i - window + 1] *= gain
        right[i - window + 1] *= gain
      }
    }
    progress?(0.94)
    let truePeak = try max(Meter3.truePeak(left), Meter3.truePeak(right))
    // Account for intersample overshoot after limiting, with a constant
    // correction to preserve the shape of the attack.
    if truePeak > ceilingGain {
      var trim = ceilingGain / truePeak
      left.withUnsafeMutableBufferPointer { p in
        vDSP_vsmul(p.baseAddress!, 1, &trim, p.baseAddress!, 1, vDSP_Length(n))
      }
      right.withUnsafeMutableBufferPointer { p in
        vDSP_vsmul(p.baseAddress!, 1, &trim, p.baseAddress!, 1, vDSP_Length(n))
      }
    }
    progress?(0.97)
    return (
      try Meter3.integrated(left, right), 20 * log10(max(1e-8, Double(min(truePeak, ceilingGain))))
    )
  }
}

// Stereo transposed direct form II. The same coefficients are applied to
// each channel, with independent double precision delay elements.
private struct Biquad3 {
  let b0, b1, b2, a1, a2: Double
  private var d1 = SIMD2<Double>.zero, d2 = SIMD2<Double>.zero
  init(_ b0: Double, _ b1: Double, _ b2: Double, _ a0: Double, _ a1: Double, _ a2: Double) {
    self.b0 = b0 / a0
    self.b1 = b1 / a0
    self.b2 = b2 / a0
    self.a1 = a1 / a0
    self.a2 = a2 / a0
  }
  @inline(__always) mutating func run(_ x: SIMD2<Double>) -> SIMD2<Double> {
    let y = x * b0 + d1
    d1 = x * b1 - y * a1 + d2
    d2 = x * b2 - y * a2
    return y
  }
  static func shelf(_ hz: Double, _ db: Double, _ high: Bool) -> Biquad3 {
    let a = pow(10, db / 40)
    let w = 2 * Double.pi * hz / 44100
    let c = cos(w) * (high ? 1 : -1)
    let s = sqrt(2 * a) * sin(w)
    let m = a + 1
    let p = a - 1
    let sign = high ? -2.0 : 2.0
    return Biquad3(
      a * (m + p * c + s), sign * a * (p + m * c), a * (m + p * c - s),
      m - p * c + s, -sign * (p - m * c), m - p * c - s)
  }
  static func bell(_ hz: Double, _ db: Double) -> Biquad3 {
    let a = pow(10, db / 40)
    let w = 2 * Double.pi * hz / 44100
    let k = sin(w) / 1.6
    return Biquad3(1 + k * a, -2 * cos(w), 1 - k * a, 1 + k / a, -2 * cos(w), 1 - k / a)
  }
}

struct Equalizer3 {
  private var low, mid, high: Biquad3
  let enabled: Bool
  init(_ l: Double, _ m: Double, _ h: Double) {
    low = .shelf(160, l, false)
    mid = .bell(1200, m)
    high = .shelf(6000, h, true)
    enabled = l != 0 || m != 0 || h != 0
  }
  @inline(__always) mutating func run(_ l: Double, _ r: Double) -> SIMD2<Double> {
    let x = SIMD2(l, r)
    if !enabled { return x }
    return high.run(mid.run(low.run(x)))
  }
}

enum Meter3 {
  // 4x polyphase interpolation, 32-tap windowed sinc per fractional phase.
  // Keep one block and its neighboring taps in memory, even on long mixes.
  private static let phases: [[Float]] = (1...3).map { index in
    let offset = Double(index) / 4
    let taps = (0..<32).map { i -> Double in
      let x = (Double(i - 15) - offset) * Double.pi
      let window = 0.42 + 0.5 * cos(x / 16) + 0.08 * cos(x / 8)
      return sin(x) / x * window
    }
    let norm = taps.reduce(0, +)
    return taps.map { Float($0 / norm) }
  }
  static func truePeak(_ data: [Float]) throws -> Float {
    let block = 8192
    var input = [Float](repeating: 0, count: block + 40)
    var temp = [Float](repeating: 0, count: block)
    var peak: Float = 0
    for i in stride(from: 0, to: data.count, by: block) {
      try Task.checkCancellation()
      let size = min(block, data.count - i)
      let lower = max(0, i - 15)
      let upper = min(data.count, i + size + 16)
      input.withUnsafeMutableBufferPointer { p in
        if upper == data.count { p.update(repeating: 0) }
        let base = p.baseAddress!
        data.withUnsafeBufferPointer { src in
          base.advanced(by: lower + 15 - i).update(
            from: src.baseAddress! + lower, count: upper - lower)
        }
        let length = vDSP_Length(size)
        var top: Float = 0
        vDSP_maxmgv(base + 15, 1, &top, length)
        peak = max(peak, top)
        for phase in phases {
          vDSP_conv(base, 1, phase, 1, &temp, 1, length, 32)
          vDSP_maxmgv(temp, 1, &top, length)
          peak = max(peak, top)
        }
      }
    }
    return peak
  }

  // ITU-R BS.1770-style K weighting at 44.1 kHz. Measure 400 ms blocks at
  // 100 ms intervals, apply the absolute gate, then the relative gate.
  static func integrated(_ l: [Float], _ r: [Float]) throws -> Double {
    let q = 0.7071752369554196
    let k = tan(Double.pi * 1681.974450955533 / 44100)
    let h = pow(10, 3.999843853973347 / 20)
    let b = pow(h, 0.4996667741545416)
    var shelf = Biquad3(
      h + b * k / q + k * k, 2 * (k * k - h), h - b * k / q + k * k,
      1 + k / q + k * k, 2 * (k * k - 1), 1 - k / q + k * k)
    let j = tan(Double.pi * 38.13547087602444 / 44100)
    let a = j / 0.5003270373238773
    let d = 1 + a + j * j
    var highpass = Biquad3(1, -2, 1, 1, 2 * (j * j - 1) / d, (1 - a + j * j) / d)
    var chunks = [Double]()
    var gates = [Double]()
    var energy = 0.0
    for i in l.indices {
      if i & 65535 == 0 { try Task.checkCancellation() }
      let y = highpass.run(shelf.run(SIMD2(Double(l[i]), Double(r[i]))))
      energy += y.x * y.x + y.y * y.y
      if (i + 1) % 4410 == 0 {
        chunks.append(energy)
        energy = 0
        if chunks.count >= 4 { gates.append(chunks.suffix(4).reduce(0, +) / 17640) }
      }
    }
    if gates.isEmpty { gates.append((chunks.reduce(0, +) + energy) / Double(max(1, l.count))) }
    let gate = pow(10, (-70 + 0.691) / 10)
    let absolute = gates.filter { $0 > gate }
    guard !absolute.isEmpty else { return -160 }
    let threshold = absolute.reduce(0, +) / Double(absolute.count) * 0.1
    let valid = absolute.filter { $0 > threshold }
    return -0.691 + 10 * log10(valid.reduce(0, +) / Double(valid.count))
  }
}

struct Bounce3 {
  let left, right: [Float]
  let lufs, peakDB: Double

  static func wavFrames(_ nativeFrames: Int, rate: Int) -> Int {
    Int((Double(nativeFrames) * Double(rate) / 44100).rounded())
  }

  // Shared by in-memory bounces and block-streamed remix tracks.
  static func wavHeader(frames: Int, rate: Int, bits: Int) -> Data {
    let floating = bits == 32
    let stride = bits / 4
    var data = Data(capacity: 58)
    func word(_ value: Int, _ bytes: Int = 4) {
      for i in 0..<bytes { data.append(UInt8(truncatingIfNeeded: value >> (8 * i))) }
    }
    data.append(contentsOf: "RIFF".utf8)
    word(frames * stride + (floating ? 50 : 36))
    data.append(contentsOf: "WAVEfmt ".utf8)
    word(floating ? 18 : 16)
    word(floating ? 3 : 1, 2)
    word(2, 2)
    word(rate)
    word(stride * rate)
    word(stride, 2)
    word(bits, 2)
    if floating {
      word(0, 2)
      data.append(contentsOf: "fact".utf8)
      word(4)
      word(frames)
    }
    data.append(contentsOf: "data".utf8)
    word(frames * stride)
    return data
  }

  /// Little-endian stereo PCM16/24 or IEEE float32. Convert in bounded
  /// blocks so 96 kHz export needs no intermediate full-length sample arrays.
  func wav(rate: Int, bits: Int) throws -> Data {
    guard [44100, 48000, 96000].contains(rate), [16, 24, 32].contains(bits),
      left.count == right.count, left.count > 0, left.count <= 44100 * 900
    else { throw Failure.invalid }
    let frames = Self.wavFrames(left.count, rate: rate)
    let floating = bits == 32
    let stride = bits / 4
    let header = Self.wavHeader(frames: frames, rate: rate, bits: bits)
    var file = Data(count: header.count + frames * stride)
    try file.withUnsafeMutableBytes { raw in
      raw.copyBytes(from: header)
      let p = raw.bindMemory(to: UInt8.self)
      var at = header.count
      func word(_ number: Int, _ bytes: Int = 4) {
        for i in 0..<bytes { p[at + i] = UInt8(truncatingIfNeeded: number >> (8 * i)) }
        at += bytes
      }
      // Seeded triangular dither makes repeated bounces bit-reproducible.
      var seed: UInt32 = 0x5f1c_3d7a
      @inline(__always) func random() -> Double {
        seed ^= seed << 13
        seed ^= seed >> 17
        seed ^= seed << 5
        return Double(seed) / 4_294_967_296
      }
      let scale = 1 << (bits - 1)
      @inline(__always) func emit(_ value: Float) {
        if floating {
          word(Int(value.bitPattern))
          return
        }
        let dither = value == 0 ? 0 : random() - random()
        let scaled = Double(clip(value, -1, 1)) * Double(scale)
        word(clip(Int((scaled + dither).rounded()), -scale, scale - 1), bits / 8)
      }
      if rate == 44100 {
        for i in left.indices {
          if i & 65535 == 0 { try Task.checkCancellation() }
          emit(left[i])
          emit(right[i])
        }
        return
      }
      guard let src = AVAudioFormat(standardFormatWithSampleRate: 44100, channels: 2),
        let dest = AVAudioFormat(standardFormatWithSampleRate: Double(rate), channels: 2),
        let input = AVAudioPCMBuffer(pcmFormat: src, frameCapacity: 8192),
        let output = AVAudioPCMBuffer(pcmFormat: dest, frameCapacity: 8192),
        let converter = AVAudioConverter(from: src, to: dest)
      else { throw Failure.invalid }
      converter.sampleRateConverterQuality = AVAudioQuality.max.rawValue
      var sourceFrame = 0
      var written = 0
      while written < frames {
        try Task.checkCancellation()
        var error: NSError?
        let status = converter.convert(to: output, error: &error) { count, state in
          let n = min(Int(count), 8192, left.count - sourceFrame)
          guard n > 0 else {
            state.pointee = .endOfStream
            return nil
          }
          left.withUnsafeBufferPointer {
            input.floatChannelData![0].update(from: $0.baseAddress! + sourceFrame, count: n)
          }
          right.withUnsafeBufferPointer {
            input.floatChannelData![1].update(from: $0.baseAddress! + sourceFrame, count: n)
          }
          sourceFrame += n
          input.frameLength = AVAudioFrameCount(n)
          state.pointee = .haveData
          return input
        }
        if let error { throw error }
        let n = min(frames - written, Int(output.frameLength))
        for i in 0..<n {
          emit(output.floatChannelData![0][i])
          emit(output.floatChannelData![1][i])
        }
        written += n
        if status == .endOfStream || n == 0 { break }
      }
      guard written >= frames - 1 else { throw Failure.invalid }
    }
    return file
  }
}
