import Foundation

enum Genre: String, Codable { case rock, classical }
enum GuitarSource: String, Codable, CaseIterable {
  case electric, muted, steel, nylon
  var bank: Int {
    switch self {
    case .electric: return 1
    case .muted: return 25
    case .steel: return 24
    case .nylon: return 23
    }
  }
  var midi: UInt8 {
    switch self {
    case .electric: return 27
    case .muted: return 28
    case .steel: return 25
    case .nylon: return 24
    }
  }
  func title(_ english: Bool) -> String {
    switch self {
    case .electric: return english ? "Electric" : "电吉他"
    case .muted: return english ? "Palm mute" : "电吉他闷音"
    case .steel: return english ? "Steel" : "钢弦木吉他"
    case .nylon: return english ? "Nylon" : "古典吉他"
    }
  }
}
enum EffectKind: String, Codable, CaseIterable {
  case gate, compressor, wah, overdrive, distortion, fuzz, amp, eq, chorus, flanger, tremolo, delay,
    reverb
  private var info: (String, String, Int, String, String, [Double]) {
    switch self {
    case .gate:
      return ("噪声门", "Gate", 0x565e62, "阈值 保持 释放", "Thresh Hold Release", [0.35, 0.15, 0.38])
    case .compressor:
      return ("压缩", "Comp", 0x285978, "压缩 起音 补偿", "Comp Attack Gain", [0.46, 0.23, 0.36])
    case .wah: return ("自动哇音", "Auto Wah", 0x996426, "频率 扫幅 共鸣", "Rate Depth Q", [0.3, 0.8, 0.42])
    case .overdrive:
      return ("过载", "Drive", 0x246144, "驱动 音色 电平", "Drive Tone Level", [0.42, 0.56, 0.52])
    case .distortion:
      return ("失真", "Distortion", 0xb64c1a, "增益 音色 电平", "Gain Tone Level", [0.58, 0.53, 0.46])
    case .fuzz: return ("法兹", "Fuzz", 0x8b2931, "绒度 偏置 电平", "Fuzz Bias Level", [0.54, 0.58, 0.43])
    case .amp: return ("音箱", "Amp", 0x744b34, "前级 箱体 主音量", "Gain Cab Master", [0.36, 0.55, 0.55])
    case .eq: return ("均衡", "EQ", 0x426354, "低频 中频 高频", "Bass Mid High", [0.5, 0.5, 0.5])
    case .chorus:
      return ("合唱", "Chorus", 0x186785, "速率 深度 混合", "Rate Depth Mix", [0.23, 0.53, 0.32])
    case .flanger:
      return ("镶边", "Flanger", 0x5d4c85, "速率 反馈 混合", "Rate Regen Mix", [0.1, 0.42, 0.42])
    case .tremolo:
      return ("颤音", "Tremolo", 0x8c4d21, "速率 深度 波形", "Rate Depth Shape", [0.32, 0.54, 0.2])
    case .delay:
      return ("延迟", "Delay", 0x445779, "时间 反馈 混合", "Time Repeat Mix", [0.32, 0.34, 0.21])
    case .reverb:
      return ("混响", "Reverb", 0x26616a, "时长 明暗 混合", "Decay Tone Mix", [0.52, 0.6, 0.25])
    }
  }
  var defaults: [Double] { info.5 }
  var color: Int { info.2 }
  func title(_ english: Bool) -> String { english ? info.1 : info.0 }
  func labels(_ english: Bool) -> [String] {
    (english ? info.4 : info.3).components(separatedBy: " ")
  }
  func display(_ index: Int, _ value: Double) -> String {
    let v = value
    switch (self, index) {
    case (.gate, 0): return String(format: "%.0f dB", -72 + 54 * v)
    case (.gate, 1): return "\(Int(v*150)) ms"
    case (.gate, 2): return "\(Int(20+v*550)) ms"
    case (.compressor, 1): return "\(Int(1+v*59)) ms"
    case (.compressor, 2): return String(format: "+%.1f dB", v * 15)
    case (.eq, _): return String(format: "%+.1f dB", 24 * (v - 0.5))
    case (.delay, 0): return "\(Int((40+v*860).rounded())) ms"
    case (.wah, 0), (.flanger, 0), (.chorus, 0): return String(format: "%.2f Hz", 0.08 + 4 * v * v)
    case (.tremolo, 0): return String(format: "%.1f Hz", 0.5 + 11 * v)
    default: return String(Int((v * 100).rounded()))
    }
  }
}
struct Pedal: Identifiable, Codable, Equatable {
  let id: UUID
  var kind: EffectKind
  var on: Bool
  var values: [Double]
  init(kind: EffectKind, _ settings: [Double]? = nil, on: Bool = true) {
    self.kind = kind
    id = UUID()
    self.on = on
    values = settings ?? kind.defaults
  }
}
struct GuitarRig: Codable, Equatable {
  var source: GuitarSource = .electric
  var bypass = false
  var output = 0.5
  var pedals: [Pedal] = []
  var links: [Cable]?
  var positions: [String: NodePoint] = [:]
  enum CodingKeys: String, CodingKey { case source, bypass, output, pedals, links, positions }
  var valid: Bool {
    (0...1).contains(output) && pedals.count <= 12 && ordered() != nil
      && Set(pedals.map(\.id)).count == pedals.count
      && pedals.allSatisfy { $0.values.count == 3 && $0.values.allSatisfy { (0...1).contains($0) } }
  }
  var program: UInt8 {
    if !bypass && source == .electric {
      if pedals.contains(where: { $0.on && [.distortion, .fuzz].contains($0.kind) }) { return 30 }
      if pedals.contains(where: { $0.on && $0.kind == .overdrive }) { return 29 }
    }
    return source.midi
  }
  static let crunch = GuitarRig(pedals: [
    Pedal(kind: .overdrive, [0.33, 0.58, 0.61]), Pedal(kind: .amp, [0.42, 0.6, 0.63]),
    Pedal(kind: .eq, [0.46, 0.56, 0.52]), Pedal(kind: .delay, [0.27, 0.26, 0.14], on: false),
    Pedal(kind: .reverb, [0.24, 0.62, 0.14]),
  ])
  static let nylon = GuitarRig(
    source: .nylon,
    pedals: [Pedal(kind: .eq, [0.56, 0.48, 0.46]), Pedal(kind: .reverb, [0.6, 0.51, 0.26])])
  static let presets: [(String, String, GuitarRig)] = [
    ("英式摇滚", "British Crunch", crunch),
    (
      "重型节奏", "Heavy Rhythm",
      GuitarRig(pedals: [
        Pedal(kind: .gate), Pedal(kind: .distortion), Pedal(kind: .amp, [0.42, 0.45, 0.6]),
        Pedal(kind: .eq, [0.61, 0.35, 0.62]),
      ])
    ),
    (
      "布鲁斯主音", "Blues Lead",
      GuitarRig(pedals: [
        Pedal(kind: .compressor), Pedal(kind: .overdrive, [0.24, 0.46, 0.46]), Pedal(kind: .amp),
        Pedal(kind: .delay, [0.34, 0.42, 0.25]), Pedal(kind: .reverb),
      ])
    ),
    (
      "车库法兹", "Garage Fuzz",
      GuitarRig(pedals: [
        Pedal(kind: .fuzz), Pedal(kind: .amp, [0.2, 0.6, 0.62]),
        Pedal(kind: .tremolo, [0.38, 0.25, 0.3]),
      ])
    ),
    (
      "清音合唱", "Clean Chorus",
      GuitarRig(pedals: [Pedal(kind: .compressor), Pedal(kind: .chorus), Pedal(kind: .reverb)])
    ),
    (
      "闷音律动", "Muted Funk",
      GuitarRig(
        source: .muted,
        pedals: [
          Pedal(kind: .compressor), Pedal(kind: .wah), Pedal(kind: .amp, [0.1, 0.75, 0.55]),
        ])
    ),
    (
      "原声钢弦", "Acoustic",
      GuitarRig(
        source: .steel,
        pedals: [
          Pedal(kind: .compressor, [0.2, 0.34, 0.13]), Pedal(kind: .reverb, [0.38, 0.5, 0.2]),
        ])
    ),
    ("古典琴房", "Recital", nylon), ("直通清音", "Direct", GuitarRig()),
  ]
}

// A compact four-line feedback network. The orthogonal matrix keeps decay stable.
final class Room {
  private var taps = [[Float]]()
  private var heads = [0, 0, 0, 0]
  private var filtered: [Float] = [0, 0, 0, 0]
  init() { taps = [1297, 1543, 1789, 2063].map { [Float](repeating: 0, count: $0) } }
  func run(_ x: Float, _ decay: Float, _ damping: Float) -> Float {
    for k in 0..<4 {
      let y = taps[k][heads[k]]
      filtered[k] += damping * (y - filtered[k])
    }
    let sum = (filtered[0] + filtered[1] + filtered[2] + filtered[3]) * 0.5
    for k in 0..<4 {
      taps[k][heads[k]] = x + (sum - filtered[k]) * decay
      heads[k] += 1
      if heads[k] == taps[k].count { heads[k] = 0 }
    }
    return sum * 0.47
  }
}

private final class Stage {
  var pedal: Pedal
  var low: Float = 0, high: Float = 0, env: Float = 0, filter: Float = 0, prev: Float = 0,
    phase: Float = 0
  var pos = 0, hold = 0
  var ring: [Float]
  var room: Room?
  init(_ p: Pedal) {
    pedal = p
    ring = Array(
      repeating: 0,
      count: p.kind == .delay ? 44102 : ([.chorus, .flanger].contains(p.kind) ? 2048 : 0))
    if p.kind == .reverb { room = Room() }
  }
  func process(_ buf: UnsafeMutableBufferPointer<Float>) {
    let a = Float(pedal.values[0])
    let b = Float(pedal.values[1])
    let c = Float(pedal.values[2])
    let kind = pedal.kind
    let tau = Float.pi * 2
    func coef(_ hz: Float) -> Float { 1 - expf(-tau * hz / 44100) }
    let hz: Float = kind == .tremolo ? 0.5 + 11 * a : 0.08 + 4 * a * a
    let delta = tau * hz / 44100
    switch kind {
    case .gate:
      let threshold = powf(10, (-72 + 54 * a) / 20)
      let down = 1 / ((0.020 + c * 0.55) * 44100)
      for i in buf.indices {
        if abs(buf[i]) > threshold { hold = Int(b * 6615) + 1 }
        if hold > 0 {
          hold -= 1
          env = min(1, env + 0.018)
        } else {
          env = max(0, env - down)
        }
        buf[i] *= env
      }
    case .compressor:
      let up = 1 / ((0.001 + b * 0.059) * 44100)
      let threshold = 0.38 * powf(0.06, a)
      let makeup = powf(10, c * 0.75)
      for i in buf.indices {
        let x = abs(buf[i])
        env += (x - env) * (x > env ? up : 0.00024)
        buf[i] *= makeup * powf(threshold / max(threshold, env), a * 0.96)
      }
    case .eq:
      let l = powf(10, (a - 0.5) * 1.2)
      let m = powf(10, (b - 0.5) * 1.2)
      let h = powf(10, (c - 0.5) * 1.2)
      let lc = coef(240)
      let hc = coef(2350)
      for i in buf.indices {
        let x = buf[i]
        low += lc * (x - low)
        high += hc * (x - high)
        buf[i] = low * l + (high - low) * m + (x - high) * h
      }
    case .overdrive, .distortion, .fuzz, .amp:
      let cab = kind == .amp
      let drive: Float =
        cab
        ? 1.3 + 13 * a * a
        : kind == .overdrive ? 2 + 34 * a * a : kind == .fuzz ? 12 + 160 * a * a : 5 + 84 * a * a
      let trim = coef(cab ? 74 : kind == .overdrive ? 225 : 116)
      let tone = coef(cab ? 1800 + b * 4100 : kind == .fuzz ? 3200 : 700 + 6600 * b * b)
      let level: Float = (0.06 + 0.66 * c * c) * (cab ? 1.22 : 1)
      let bias: Float = kind == .fuzz ? 1.4 * (b - 0.5) : kind == .overdrive ? 0.15 : 0
      let zero = tanhf(bias)
      for i in buf.indices {
        let input = buf[i]
        low += trim * (input - low)
        let x = (input - low * (kind == .overdrive ? 0.74 : 1)) * drive
        let y: Float
        if kind == .distortion {
          y = clip(x, -0.94, 0.94)
        } else if kind == .fuzz {
          y = clip(x + bias, -1, 1) - bias
        } else {
          y = tanhf(x + bias) - zero
        }
        high += tone * (y - high)
        filter += tone * (high - filter)
        let out = cab ? filter : high
        prev += 0.004 * (out - prev)
        buf[i] = (out - prev) * level
      }
    case .wah, .tremolo:
      for i in buf.indices {
        let v = sinf(phase)
        phase += delta
        if phase > tau { phase -= tau }
        if kind == .tremolo {
          buf[i] *= 1 - b * 0.5 * (1 + clip(v * (1 + 8 * c), -1, 1))
        } else {
          let f = 0.036 + 0.3 * (0.5 + 0.5 * b * v)
          low += f * high
          high += f * (buf[i] - low - (1.15 - 0.88 * c) * high)
          buf[i] = buf[i] * 0.25 + high * 0.78
        }
      }
    case .delay, .chorus, .flanger:
      let fixed = kind == .delay
      let chorus = kind == .chorus
      let time = (0.04 + 0.86 * a) * 44100
      if fixed && filter == 0 { filter = time }
      for i in buf.indices {
        let lag: Float
        if fixed {
          filter += 0.001 * (time - filter)
          lag = filter
        } else {
          phase += delta
          if phase > tau { phase -= tau }
          lag = chorus ? 750 + b * 335 * sinf(phase) : 115 + 106 * sinf(phase)
        }
        let point = Float(pos + ring.count) - lag
        let j = Int(point)
        let fraction = point - Float(j)
        let delayed = ring[j % ring.count] * (1 - fraction) + ring[(j + 1) % ring.count] * fraction
        let feedback = chorus ? 0 : b * 0.88
        high += 0.58 * (delayed - high)
        ring[pos] = buf[i] + high * feedback
        pos = (pos + 1) % ring.count
        buf[i] = buf[i] * (1 - c * (fixed ? 0.35 : 0.6)) + delayed * c
      }
    case .reverb:
      guard let room else { return }
      for i in buf.indices {
        buf[i] = buf[i] * (1 - c * 0.5) + room.run(buf[i], 0.4 + 0.54 * a, 0.12 + 0.83 * b) * c
      }
    }
  }
}

extension GuitarRig {
  init(from decoder: Decoder) throws {
    let c = try decoder.container(keyedBy: CodingKeys.self)
    source = try c.decode(GuitarSource.self, forKey: .source)
    bypass = try c.decode(Bool.self, forKey: .bypass)
    output = try c.decode(Double.self, forKey: .output)
    pedals = try c.decode([Pedal].self, forKey: .pedals)
    links = try c.decodeIfPresent([Cable].self, forKey: .links)
    positions = try c.decodeIfPresent([String: NodePoint].self, forKey: .positions) ?? [:]
  }
}
final class GuitarBus {
  private struct PathNode {
    let inputs: [(offset: Int, gain: Float)]
    let stage: Stage?
  }
  private var graph = [PathNode]()
  private var audio = [Float]()
  private func compile(_ rig: GuitarRig) {
    graph.removeAll(keepingCapacity: true)
    guard !rig.bypass, let links = rig.links, let order = rig.ordered() else { return }
    for name in order.dropFirst() {
      let parents = links.filter { $0.to == name }
      // Keep the original fan-in normalization even when muting a branch.
      // Bake the gains once so the audio callback only multiplies and sums.
      let factor = 1 / sqrtf(Float(max(1, parents.count)))
      var inputs: [(Int, Float)] = []
      for wire in parents where !wire.mute {
        guard let i = order.firstIndex(of: wire.from) else { continue }
        inputs.append((i * 512, factor * Float(pow(10, wire.gainDB / 20))))
      }
      let stage = stages.first { $0.pedal.id.uuidString == name }
      graph.append(PathNode(inputs: inputs, stage: stage))
    }
    let size = order.count * 512
    if audio.count < size { audio = [Float](repeating: 0, count: size) }
  }
  private func route(_ buf: UnsafeMutableBufferPointer<Float>) {
    audio.withUnsafeMutableBufferPointer { pool in
      var pos = 0
      while pos < buf.count {
        let n = min(512, buf.count - pos)
        for j in 0..<n { pool[j] = buf[pos + j] }
        var dest = 0
        for node in graph {
          dest += 512
          let channel = UnsafeMutableBufferPointer(rebasing: pool[dest..<(dest + n)])
          channel.initialize(repeating: 0)
          for parent in node.inputs {
            for j in 0..<n { channel[j] += pool[parent.offset + j] * parent.gain }
          }
          node.stage?.process(channel)
        }
        for j in 0..<n { buf[pos + j] = pool[dest + j] }
        pos += n
      }
    }
  }

  private var stages = [Stage]()
  private var config = GuitarRig()
  private var level: Float = 1
  private var tail = 0
  func configure(_ rig: GuitarRig) {
    guard rig != config else { return }
    let old = stages
    stages =
      rig.bypass
      ? []
      : rig.pedals.filter(\.on).map { p in
        if let node = old.first(where: { $0.pedal.id == p.id && $0.pedal.kind == p.kind }) {
          node.pedal = p
          return node
        }
        return Stage(p)
      }
    compile(rig)
    config = rig
    level = rig.bypass ? 1 : powf(10, Float(rig.output - 0.5) * 1.2)
  }
  func reset() {
    let saved = config
    config = GuitarRig()
    stages = []
    graph = []
    tail = 0
    level = 1
    configure(saved)
  }
  func run(_ buf: UnsafeMutableBufferPointer<Float>, active: Bool) {
    if active { tail = rate * 9 }
    guard tail > 0 else { return }
    tail -= buf.count
    if graph.isEmpty { for stage in stages { stage.process(buf) } } else { route(buf) }
    if level != 1 { for i in buf.indices { buf[i] *= level } }
  }
}
