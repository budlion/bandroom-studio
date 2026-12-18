import Foundation

// PCM16 mono bank indexed by instrument and key. Pitches share immutable regions.
struct SampleZone: Decodable {
  let start: Int, count: Int, loopStart: Int, loopEnd: Int, speed: Double, gain: Float
}
final class Ensemble {
  static let shared = Ensemble()
  let zones: [Int: SampleZone]
  let data: Data
  init() {
    guard let pcm = Bundle.main.url(forResource: "Ensemble", withExtension: "dat"),
      let index = Bundle.main.url(forResource: "Ensemble", withExtension: "json"),
      let bytes = try? Data(contentsOf: pcm, options: .mappedIfSafe),
      let keys = try? JSONDecoder().decode([Int: SampleZone].self, from: Data(contentsOf: index))
    else {
      zones = [:]
      data = Data()
      return
    }
    data = bytes
    zones = keys.filter { _, z in
      z.start >= 0 && z.count > 2 && z.start + z.count <= bytes.count / 2 && z.loopEnd <= z.count
        && (z.loopEnd == 0 || z.loopEnd - z.loopStart > 4)
    }
  }
}
final class SampleVoice {
  let region: SampleZone
  let speed: Double, scale: Float, filter: Float, attack: Float, decay: Float
  var release: Int
  let vibrato: Double, buzz: Float, body: Float
  var state1: Float = 0, state2: Float = 0
  var phase = 0.0, lp: Float = 0, envelope: Float = 1
  init?(
    _ note: Note, _ tone: [Double], _ variation: Int, _ source: GuitarSource, _ piano: PianoVoice
  ) {
    let t = note.t
    let n = note.n
    let key =
      t == 1
      ? source.bank : t == 0 ? (piano == .concert ? 0 : 128 + piano.index) : t >= 22 ? t + 10 : t
    guard let z = Ensemble.shared.zones[key * 128 + n] else { return nil }
    region = z
    speed = z.speed * (t == 3 ? [1.0, 1.004, 0.996, 1.009][variation % 4] : 1)
    let base: Float
    switch t {
    case 0: base = 0.27
    case 1: base = 0.31
    case 2: base = 0.43
    case 3: base = [0.79, 0.72, 0.29, 0.63, 0.44, 0.31, 0.63, 0.65, 0.31, 0.48, 0.3][n]
    case 9, 10, 11, 12: base = 0.29
    default: base = 0.25
    }
    scale = base * z.gain * Float(tone[0] / 0.75) * powf(Float(note.v) / 96, 1.25) / 32768
    let vel = Double(note.v) / 127
    let model = modeled(t)
    let character = Float(
      t == 0
        ? (piano == .felt ? 0.25 : piano == .bright ? 1.85 : piano == .upright ? 0.8 : 1)
        : model ? 0.65 + Double(t % 7) * 0.12 : 1)
    let freq =
      Double(character)
      * min(20000.0, (t == 3 ? 2600.0 : 1000.0) * pow(2, 4.2 * tone[1]) * (0.64 + vel))
    filter = Float(1 - exp(-2 * Double.pi * freq / 44100))
    let program = t >= 22 ? extras[t - 22].program : 0
    let long =
      t == 5 || (8...20).contains(t) || (16...23).contains(program) || (40...44).contains(program)
      || (48...79).contains(program) || [109, 110, 111].contains(program)
    vibrato = model && long ? (0.002 + Double(t % 6) * 0.0014) : 0
    buzz = model && !long ? Float(0.06 + Double(t % 5) * 0.047) : 0
    body = Float(2 * Double.pi * (265 + Double((t * 71) % 1030)) / 44100)
    attack = 1 / Float(long ? 530 : t == 3 ? 9 : 36)
    let time = pow(2, (tone[2] - 0.5) * 2.6)
    release = Int((long ? 10500 : t == 1 ? 2100 : t == 2 ? 1700 : 5700) * time)
    let seconds =
      t == 0 && piano == .felt
      ? 1.45
      : t == 0 && piano == .upright
        ? 2.1
        : model && !long
          ? 0.8 + Double(t % 6) * 0.3
          : long ? 60.0 : t == 3 ? 4.0 : t == 0 ? 3.8 : t == 1 ? 4.3 : 2.7
    decay = Float(exp(-1 / (44100 * seconds * time)))
  }
  func render(
    _ out: UnsafeMutableBufferPointer<Float>, send: UnsafeMutableBufferPointer<Float>,
    from first: Int, start: Int, stop: Int, space: Float,
    right: UnsafeMutableBufferPointer<Float>? = nil, pan: Float = 0,
    speedScale: Double = 1, speedStep: Double = 0
  ) -> Bool {
    let a = max(0, start - first)
    let z = min(out.count, stop + release - first)
    if a >= z { return first < stop + release }
    let leftGain = right == nil ? 1 : sqrtf(1 - pan)
    let rightGain = sqrtf(1 + pan)
    let zone = region
    return Ensemble.shared.data.withUnsafeBytes { raw in
      let p = raw.bindMemory(to: Int16.self).baseAddress!.advanced(by: zone.start)
      for i in a..<z {
        while zone.loopEnd > 0 && phase >= Double(zone.loopEnd) {
          phase -= Double(zone.loopEnd - zone.loopStart)
        }
        let j = Int(phase)
        if j >= zone.count - 1 { return false }
        let k = j + 1 == zone.loopEnd ? zone.loopStart : j + 1
        let sample = Float(p[j]) + (Float(p[k]) - Float(p[j])) * Float(phase - Double(j))
        let increment = speed * (speedScale + Double(i - a) * speedStep)
        if vibrato > 0 {
          let age = Double(first + i - start)
          phase +=
            increment
            * (1 + vibrato * min(1, age / 13000) * sin(age * 0.00076) - 0.014
              * max(0, 1 - age / 2800))
        } else {
          phase += increment
        }
        lp += filter * (sample - lp)
        let r = min(1, Float(stop + release - first - i) / Float(release))
        var signal = lp
        if buzz > 0 || vibrato > 0 {
          state1 += body * state2
          state2 += body * (lp - state1 - 0.32 * state2)
          signal += state2 * (buzz + 0.1)
        }
        let x = signal * scale * envelope * r * r * min(1, Float(first + i - start) * attack)
        envelope *= decay
        out[i] += x * leftGain
        right?[i] += x * rightGain
        send[i] += x * space
      }
      return z + first < stop + release && envelope > 0.00001
    }
  }
}
