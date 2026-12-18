import AVFoundation

/// Track insert. No hardware, AVAudioEngine or shared audio session participates in a bounce.
/// The stable identity is manufacturer/type/subtype, never the localized name or catalog index.
enum Plugins3 {
  struct Item: Identifiable {
    let id: String
    let name: String
    let maker: String
  }
  struct Knob: Identifiable {
    let id: UInt64
    let name: String
    let low, high, initial: Float
    let unit: String
  }
  struct Problem: LocalizedError {
    let errorDescription: String?
    init(_ message: String) { errorDescription = message }
  }
  private static func identity(_ d: AudioComponentDescription) -> String {
    String(format: "%08x-%08x-%08x", d.componentManufacturer, d.componentType, d.componentSubType)
  }
  private static func effect(
    _ subtype: UInt32, _ maker: UInt32 = kAudioUnitManufacturer_Apple,
    _ type: UInt32 = kAudioUnitType_Effect
  ) -> AudioComponentDescription {
    AudioComponentDescription(
      componentType: type, componentSubType: subtype,
      componentManufacturer: maker, componentFlags: 0, componentFlagsMask: 0)
  }
  static let delayID = identity(effect(kAudioUnitSubType_Delay))
  static let reverbID = identity(effect(kAudioUnitSubType_Reverb2))
  static func list(instrument: Bool = false) -> [Item] {
    var seen = Set<String>()
    var result = [Item]()
    for type in instrument
      ? [kAudioUnitType_MusicDevice] : [kAudioUnitType_Effect, kAudioUnitType_MusicEffect]
    {
      for component in AVAudioUnitComponentManager.shared().components(matching: effect(0, 0, type))
      {
        let d = component.audioComponentDescription
        let key = identity(d)
        // AUNetSend is network I/O and does not belong in the offline insert menu.
        guard d.componentSubType != 0x6e73_6e64, seen.insert(key).inserted else { continue }
        result.append(Item(id: key, name: component.name, maker: component.manufacturerName))
      }
    }
    return result.sorted { ($0.maker, $0.name) < ($1.maker, $1.name) }
  }
  static func base(_ id: String) -> String { String(id.prefix(while: { $0 != "?" })) }
  static func configuration(_ id: String, values: [UInt64: Float]) -> String {
    let params = values.keys.sorted().compactMap { address -> String? in
      guard let v = values[address], v.isFinite else { return nil }
      return "\(address)=\(v)"
    }
    return base(id) + (params.isEmpty ? "" : "?" + params.joined(separator: "&"))
  }
  static func stored(_ id: String) -> [UInt64: Float] { (try? decode(id).1) ?? [:] }
  private static func decode(_ id: String) throws -> (AudioComponentDescription, [UInt64: Float]) {
    guard id.utf8.count < 65536 else { throw Problem("Audio Unit 参数过长") }
    let name = base(id)
    let codes = name.split(separator: "-").compactMap { UInt32($0, radix: 16) }
    guard codes.count == 3,
      codes[1] == kAudioUnitType_Effect || codes[1] == kAudioUnitType_MusicEffect
        || codes[1] == kAudioUnitType_MusicDevice,
      codes[2] != 0x6e73_6e64, !codes.contains(0)
    else { throw Problem("无效的 Audio Unit 标识") }
    let d = effect(codes[2], codes[0], codes[1])
    guard name == identity(d) else { throw Problem("无效的 Audio Unit 标识") }
    var values = [UInt64: Float]()
    for pair in id.dropFirst(name.count + 1).split(separator: "&") {
      let parts = pair.split(separator: "=")
      guard parts.count == 2, let key = UInt64(parts[0]), let value = Float(parts[1]),
        value.isFinite
      else { throw Problem("无效的 Audio Unit 参数") }
      values[key] = value
    }
    return (d, values)
  }
  // AUv3 requires asynchronous instantiation. Wait only on the bounce worker, with a deadline.
  private final class Load {
    var unit: AUAudioUnit?
    var failure: Error?
    let ready = DispatchSemaphore(value: 0)
  }
  static func open(_ id: String, instrument: Bool = false) throws -> AUAudioUnit {
    let (d, values) = try decode(id)
    guard (d.componentType == kAudioUnitType_MusicDevice) == instrument else {
      throw Problem("Audio Unit 类型与插槽不符")
    }
    let au: AUAudioUnit
    if d.componentManufacturer == kAudioUnitManufacturer_Apple {
      au = try AUAudioUnit(componentDescription: d, options: [])
    } else {
      guard !Thread.isMainThread else { throw Problem("请在后台渲染第三方 Audio Unit") }
      let loader = Load()
      AUAudioUnit.instantiate(with: d, options: []) { unit, error in
        loader.unit = unit
        loader.failure = error
        loader.ready.signal()
      }
      guard loader.ready.wait(timeout: .now() + 10) == .success else {
        throw Problem("Audio Unit 载入超时")
      }
      guard let unit = loader.unit else { throw loader.failure ?? Problem("找不到此 Audio Unit") }
      au = unit
    }
    guard instrument || au.inputBusses.count > 0, au.outputBusses.count > 0 else {
      throw Problem("此插件没有音频输入或输出")
    }
    au.isRenderingOffline = true
    au.maximumFramesToRender = 512
    let stereo = AVAudioFormat(standardFormatWithSampleRate: 44100, channels: 2)!
    do {
      try au.outputBusses[0].setFormat(stereo)
      if !instrument { try au.inputBusses[0].setFormat(stereo) }
    } catch {
      let mono = AVAudioFormat(standardFormatWithSampleRate: 44100, channels: 1)!
      try au.outputBusses[0].setFormat(mono)
      if !instrument { try au.inputBusses[0].setFormat(mono) }
    }
    if instrument, let number = values[UInt64.max] {
      guard let preset = au.factoryPresets?.first(where: { Float($0.number) == number }) else {
        throw Problem("音源没有该原厂预设")
      }
      au.currentPreset = preset
    }
    try au.allocateRenderResources()
    for p in au.parameterTree?.allParameters ?? [] where p.flags.contains(.flag_IsWritable) {
      if p.address != UInt64.max, let v = values[p.address] {
        p.value = min(p.maxValue, max(p.minValue, v))
      }
    }
    return au
  }
  static func parameters(_ id: String) throws -> [Knob] {
    let au = try open(id)
    defer { au.deallocateRenderResources() }
    return knobs(au)
  }
  static func knobs(_ au: AUAudioUnit) -> [Knob] {
    return (au.parameterTree?.allParameters ?? []).compactMap { p in
      guard p.flags.contains(.flag_IsWritable), p.minValue < p.maxValue,
        p.minValue.isFinite, p.maxValue.isFinite, p.value.isFinite
      else { return nil }
      let unit: String
      switch p.unit {
      case .seconds: unit = "s"
      case .milliseconds: unit = "ms"
      case .hertz: unit = "Hz"
      case .decibels: unit = "dB"
      case .percent: unit = "%"
      default: unit = p.unitName ?? ""
      }
      return Knob(
        id: p.address, name: p.displayName, low: p.minValue, high: p.maxValue,
        initial: p.value, unit: unit)
    }
  }
  static func process(_ samples: [Float], id: String) throws -> [Float] {
    try render(samples, nil, id).0
  }
  static func processStereo(_ left: [Float], _ right: [Float], id: String) throws -> (
    [Float], [Float]
  ) {
    guard left.count == right.count else { throw Problem("左右声道长度不一致") }
    return try render(left, right, id)
  }

  private static func render(_ left: [Float], _ right: [Float]?, _ id: String) throws -> (
    [Float], [Float]
  ) {
    guard !left.isEmpty else { return ([], []) }
    let unit = try Insert(id: id)
    let skip = unit.latencyFrames
    var l = [Float](repeating: 0, count: left.count)
    var r = [Float](repeating: 0, count: right?.count ?? 0)
    var pos = 0
    while pos < left.count + skip {
      let n = min(2048, left.count + skip - pos)
      var a = [Float](repeating: 0, count: n)
      var b = a
      for i in 0..<n where pos + i < left.count {
        a[i] = left[pos + i]
        b[i] = right?[pos + i] ?? a[i]
      }
      try unit.run(&a, &b)
      for i in 0..<n where pos + i >= skip {
        let j = pos + i - skip
        l[j] = right == nil ? 0.5 * (a[i] + b[i]) : a[i]
        if right != nil { r[j] = b[i] }
      }
      pos += n
    }
    return (l, r)
  }
  private final class Source {
    var left = [Float](), right = [Float]()
    var origin = 0
    var stereo = false
    func pull(
      _ timestamp: UnsafePointer<AudioTimeStamp>, _ count: UInt32, _ bus: Int,
      _ data: UnsafeMutablePointer<AudioBufferList>
    ) -> OSStatus {
      let buffers = UnsafeMutableAudioBufferListPointer(data)
      let time = timestamp.pointee.mSampleTime
      guard time.isFinite, abs(time) < 1e12 else { return kAudio_ParamError }
      let start = Int(time) - origin
      for c in buffers.indices {
        let bytes = Int(count) * MemoryLayout<Float>.size
        guard let memory = buffers[c].mData, Int(buffers[c].mDataByteSize) >= bytes else {
          return kAudio_ParamError
        }
        let dest = memory.assumingMemoryBound(to: Float.self)
        let src = (c == 0 ? left : right)
        for i in 0..<Int(count) {
          let j = start + i
          if bus != 0 || !src.indices.contains(j) {
            dest[i] = 0
          } else if !stereo {
            dest[i] = 0.5 * (src[j] + right[j])
          } else {
            dest[i] = src[j]
          }
        }
        buffers[c].mDataByteSize = UInt32(bytes)
      }
      return noErr
    }
  }
  /// Stateful streaming insert for a single bounce. Call serially in increasing sample order.
  final class Insert {
    private let source = Source()
    private let au: AUAudioUnit
    private let output: AVAudioPCMBuffer
    private let legacy: AudioUnit?
    private let block: AURenderBlock
    let latencyFrames: Int
    init(id: String) throws {
      au = try Plugins3.open(id)
      let format = au.outputBusses[0].format
      source.stereo = format.channelCount == 2
      guard !format.isInterleaved, format.commonFormat == .pcmFormatFloat32,
        format.channelCount == 1 || format.channelCount == 2, format.sampleRate == 44100,
        let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 512)
      else { throw Problem("此 Audio Unit 不支持 44.1 kHz 浮点音频") }
      output = buffer
      block = au.renderBlock
      let latency = au.latency
      guard latency.isFinite, (0...30).contains(latency) else { throw Problem("Audio Unit 延迟无效") }
      latencyFrames = Int((latency * 44100).rounded())
      legacy = (au as? AUAudioUnitV2Bridge)?.audioUnit
      if let legacy {
        var connection = AURenderCallbackStruct(
          inputProc: { opaque, _, stamp, bus, n, dest in
            guard let dest else { return kAudio_ParamError }
            return Unmanaged<Source>.fromOpaque(opaque).takeUnretainedValue().pull(
              stamp, n, Int(bus), dest)
          }, inputProcRefCon: Unmanaged.passUnretained(source).toOpaque())
        let status = AudioUnitSetProperty(
          legacy, kAudioUnitProperty_SetRenderCallback, kAudioUnitScope_Input, 0,
          &connection, UInt32(MemoryLayout.size(ofValue: connection)))
        guard status == noErr else { throw Problem("无法连接 AU 输入（\(status)）") }
      }
    }
    deinit { au.deallocateRenderResources() }
    func run(_ left: inout [Float], _ right: inout [Float]) throws {
      guard left.count == right.count else { throw Problem("左右声道长度不一致") }
      source.left = left
      source.right = right
      defer {
        source.left = []
        source.right = []
      }
      var stamp = AudioTimeStamp()
      stamp.mFlags = .sampleTimeValid
      var pos = 0
      let pull: AURenderPullInputBlock = { [source] _, ts, n, bus, dest in
        source.pull(ts, n, bus, dest)
      }
      while pos < left.count {
        if Task.isCancelled { throw CancellationError() }
        let n = min(512, left.count - pos)
        output.frameLength = AVAudioFrameCount(n)
        var flags = AudioUnitRenderActionFlags()
        stamp.mSampleTime = Double(source.origin + pos)
        let status: OSStatus
        if let legacy {
          status = AudioUnitRender(
            legacy, &flags, &stamp, 0, UInt32(n), output.mutableAudioBufferList)
        } else {
          status = block(&flags, &stamp, UInt32(n), 0, output.mutableAudioBufferList, pull)
        }
        guard status == noErr, let data = output.floatChannelData else {
          throw Problem("Audio Unit 渲染失败（\(status)）")
        }
        for i in 0..<n {
          let a = data[0][i]
          let b = data[source.stereo ? 1 : 0][i]
          guard a.isFinite, b.isFinite, abs(a) <= 128, abs(b) <= 128 else {
            throw Problem("Audio Unit 输出异常")
          }
          left[pos + i] = a
          right[pos + i] = b
        }
        pos += n
      }
      source.origin += pos
    }
  }
}
