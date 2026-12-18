import Foundation

/// Mono send, stereo wet return at 44.1 kHz. Configure and render on the same
/// serial path (or under the mixer lock). Keep this instance across blocks.
final class HallDSP {
  // Two input histories, four diffusers and eight feedback delays. Their heads
  // all advance together. Storage is allocated once, outside the audio callback.
  private let pool: UnsafeMutablePointer<Float>
  private static let capacity = 14 * 8192
  private var head = 0
  private var configured = false
  private var level: Float = 0, targetLevel: Float = 0
  private var damping: Float = 0, targetDamping: Float = 0
  private var gain = SIMD8<Float>(repeating: 0)
  private var targetGain = SIMD8<Float>(repeating: 0)
  private var dark = SIMD8<Float>(repeating: 0)
  private var dc: Float = 0
  private var previousDelay = 0, nextDelay = 0, requestedDelay = 0
  private var crossfade: Float = 1
  private var phase1: Float = 0, phase2: Float = 0.38
  private var dir1: Float = 0.0000205, dir2: Float = -0.000028
  private var enabled = false
  private var tail = 0

  init() {
    pool = .allocate(capacity: Self.capacity)
    pool.initialize(repeating: 0, count: Self.capacity)
  }
  deinit {
    pool.deinitialize(count: Self.capacity)
    pool.deallocate()
  }

  func configure(_ hall: Hall) {
    func unit(_ x: Double) -> Double { x.isFinite ? max(0,min(1,x)) : 0 }
    enabled = hall.enabled
    targetLevel = enabled ? Float(unit(hall.mix)) : 0
    requestedDelay = Int((5292 * unit(hall.predelay)).rounded())
    targetDamping = Float(0.08 + 0.85 * unit(hall.damping))
    // Scale each loop by its own round-trip time, so the low-frequency RT60
    // remains consistent across unequal delays. A typical 0.4 gives 2.64 s.
    let rt60 = 0.4 + 5.6 * unit(hall.decay)
    let times = [1213, 1499, 1723, 1999, 2281, 2593, 2837, 3253]
    for i in 0..<8 {
      targetGain[i] = Float(pow(0.001,Double(times[i]) / (44100 * rt60)))
    }
    if !configured {
      configured = true
      level = targetLevel
      gain = targetGain
      damping = targetDamping
      previousDelay = requestedDelay
      nextDelay = requestedDelay
    }
  }

  @inline(__always) private func tap(_ line: Int, _ delay: Int) -> Float {
    pool[(line << 13) + ((head - delay) & 8191)]
  }
  @inline(__always) private func put(_ line: Int, _ value: Float) {
    pool[(line << 13) + head] = value
  }
  @inline(__always) private func diffuse(_ x: Float, _ line: Int, _ delay: Int, _ k: Float) -> Float {
    let y = tap(line,delay) - k*x
    put(line,x + k*y)
    return y
  }
  @inline(__always) private func interpolated(_ line: Int, _ samples: Float) -> Float {
    let offset = Int(samples)
    let a = tap(line,offset)
    return a + (tap(line,offset+1)-a)*(samples-Float(offset))
  }
  @inline(__always) private func limit(_ x: Float) -> Float {
    // Unity in the normal operating range, a smooth knee above 0.8.
    if abs(x) <= 0.8 { return x }
    let over = abs(x)-0.8
    let magnitude = 0.8 + over/(1+5*over)
    return x < 0 ? -magnitude : magnitude
  }

  func run(_ input: Float) -> (Float,Float) {
    let x = enabled && input.isFinite ? max(-8,min(8,input)) : 0
    if x != 0 {
      tail = 9 * 44100
    } else if tail == 0 {
      // No prior energy. No need to slew controls through a silent gap.
      level = targetLevel
      gain = targetGain
      damping = targetDamping
      nextDelay = requestedDelay
      previousDelay = requestedDelay
      crossfade = 1
      return (0,0)
    } else {
      tail -= 1
    }

    level += 0.0018 * (targetLevel-level)
    damping += 0.00075 * (targetDamping-damping)
    gain += (targetGain-gain) * 0.00075
    dc += 0.0031 * (x-dc)
    put(0,x-dc)
    // Crossfade fixed read heads for 23 ms instead of changing delay-line
    // speed. Fast scrubbing coalesces onto the latest requested setting.
    if crossfade >= 1 && nextDelay != requestedDelay {
      previousDelay = nextDelay
      nextDelay = requestedDelay
      crossfade = 0
    }
    var pre = tap(0,nextDelay)
    if crossfade < 1 {
      let old = tap(0,previousDelay)
      pre = old + crossfade*(pre-old)
      crossfade += 1.0/1024
    }
    put(1,pre)
    let center = 0.16*tap(1,733) - 0.11*tap(1,1649)
    let left = center + 0.23*tap(1,313) + 0.18*tap(1,953) - 0.16*tap(1,1319)
      + 0.12*tap(1,1961) - 0.09*tap(1,2477)
    let right = center + 0.22*tap(1,419) + 0.19*tap(1,811) - 0.15*tap(1,1469)
      + 0.13*tap(1,1823) - 0.10*tap(1,2621)

    var spread = diffuse(pre,2,113,0.64)
    spread = diffuse(spread,3,251,-0.61)
    spread = diffuse(spread,4,433,0.59)
    spread = diffuse(spread,5,719,0.57)
    // Less than 0.1 cent of pitch movement on two of the eight lines.
    // This breaks up static combs without a perceptible chorus on held notes.
    phase1 += dir1
    phase2 += dir2
    if abs(phase1) >= 1 { dir1 = -dir1 }
    if abs(phase2) >= 1 { dir2 = -dir2 }
    let v = SIMD8<Float>(
      tap(6,1213),tap(7,1499),interpolated(8,1723+1.5*phase1),tap(9,1999),
      tap(10,2281),tap(11,2593),interpolated(12,2837+1.5*phase2),tap(13,3253))
    // A lossy high shelf models absorption at each reflection.
    dark += (v-dark)*0.31
    let a = (v + (dark-v)*damping)*gain
    let b0 = a[0]+a[1], b1 = a[0]-a[1], b2 = a[2]+a[3], b3 = a[2]-a[3]
    let b4 = a[4]+a[5], b5 = a[4]-a[5], b6 = a[6]+a[7], b7 = a[6]-a[7]
    let c0 = b0+b2, c1 = b1+b3, c2 = b0-b2, c3 = b1-b3
    let c4 = b4+b6, c5 = b5+b7, c6 = b4-b6, c7 = b5-b7
    // Normalized Hadamard feedback is energy preserving before attenuation.
    let k: Float = 0.35355339
    put(6,(c0+c4+spread)*k)
    put(7,(c1+c5-spread)*k)
    put(8,(c2+c6+spread)*k)
    put(9,(c3+c7+spread)*k)
    put(10,(c0-c4-spread)*k)
    put(11,(c1-c5+spread)*k)
    put(12,(c2-c6+spread)*k)
    put(13,(c3-c7-spread)*k)
    head = (head+1) & 8191
    let l = (v[0]-v[1]+v[2]-v[3]) + (v[4]-v[5]+v[6]-v[7])
    let r = (v[0]+v[1]-v[2]-v[3]) + (v[4]+v[5]-v[6]-v[7])
    return (limit(level*(left + 0.40*l)), limit(level*(right + 0.40*r)))
  }
}
