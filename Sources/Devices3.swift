import AVFoundation
import Combine
import CoreMIDI

extension AudioPort3 {
  // Change this engine only. Never change the system's default device.
  static func route(_ engine: AVAudioEngine, to uid: String) throws {
    #if os(macOS)
      guard !uid.isEmpty else { return }
      let id = try resolve(uid, outputs: true)
      try withUnit(engine.outputNode) { unit in
        if unit.deviceID != id { try unit.setDeviceID(id) }
        guard unit.deviceID == id else { throw OpusError("所选设备不可用，请在母带面板重新选择") }
      }
    #endif
  }
}

#if os(macOS)
  import CoreAudio
#endif

struct Port3: Identifiable, Equatable {
  let id: UInt32
  let name: String
  static func midi() -> [Port3] {
    (0..<MIDIGetNumberOfSources()).compactMap { i in
      let ref = MIDIGetSource(i)
      guard ref != 0 else { return nil }
      var offline: Int32 = 0
      if MIDIObjectGetIntegerProperty(ref, kMIDIPropertyOffline, &offline) == noErr, offline != 0 {
        return nil
      }
      var text: Unmanaged<CFString>?
      MIDIObjectGetStringProperty(ref, kMIDIPropertyDisplayName, &text)
      return Port3(id: ref, name: (text?.takeRetainedValue() as String?) ?? "MIDI \(i+1)")
    }
  }
}

struct AudioPort3: Identifiable {
  let id: String
  let name: String
  let channels: Int
  var labels = [String]()
  var sampleRate: Double = 0
  var description: String {
    let speed = sampleRate > 0 ? " · \(Int(sampleRate.rounded())) Hz" : ""
    return "\(name) · \(channels) ch" + speed
  }
  // Physical inputs are zero-based here and one-based on the recording panel.
  static func stereoPairs(_ count: Int) -> [[Int]] {
    guard count >= 2 else { return [] }
    return stride(from: 0, to: count - 1, by: 2).map { [$0, $0 + 1] }
  }
  static func supports(_ channels: [Int], stereo: Bool, available: Int) -> Bool {
    guard (1...96).contains(channels.count), channels.allSatisfy({ $0 >= 0 && $0 < available }),
      Set(channels).count == channels.count
    else { return false }
    return !stereo
      || (channels.count == 2 && channels[0].isMultiple(of: 2) && channels[1] == channels[0] + 1)
  }
  #if os(macOS)
    // Core Audio object IDs can be reassigned on reconnect. Only the device UID
    // belongs in a picker. Resolve it against a fresh directional list for I/O.
    var objectID: AudioDeviceID = kAudioObjectUnknown
    static func resolve(_ uid: String, outputs: Bool) throws -> AudioDeviceID {
      guard !uid.isEmpty, let port = list(outputs: outputs).first(where: { $0.id == uid }) else {
        throw OpusError(
          outputs ? "所选设备不可用，请在母带面板重新选择" : "输入通道不可用，请刷新声卡或减少通道数")
      }
      return port.objectID
    }
    static func withUnit<T>(_ node: AVAudioIONode, _ body: (AUAudioUnit) throws -> T) rethrows -> T
    {
      #if compiler(>=6.4)
        if #available(macOS 27, *) {
          return try node.withAUAudioUnit { try body($0) }
        } else {
          return try body(node.auAudioUnit)
        }
      #else
        return try body(node.auAudioUnit)
      #endif
    }
    static func unitIdentity(_ node: AVAudioIONode) -> UInt {
      withUnit(node) { unit in
        if let bridge = unit as? AUAudioUnitV2Bridge { return UInt(bitPattern: bridge.audioUnit) }
        return UInt(bitPattern: ObjectIdentifier(unit))
      }
    }
  #endif
  static func list(outputs: Bool = false) -> [AudioPort3] {
    #if os(macOS)
      var address = AudioObjectPropertyAddress(
        mSelector: kAudioHardwarePropertyDevices, mScope: kAudioObjectPropertyScopeGlobal,
        mElement: kAudioObjectPropertyElementMain)
      let root = AudioObjectID(kAudioObjectSystemObject)
      var size: UInt32 = 0
      guard AudioObjectGetPropertyDataSize(root, &address, 0, nil, &size) == 0, size > 0 else {
        return []
      }
      var ids = [AudioDeviceID](repeating: 0, count: Int(size) / 4)
      guard AudioObjectGetPropertyData(root, &address, 0, nil, &size, &ids) == 0 else { return [] }
      var primary: UInt32 = 0
      address.mSelector =
        outputs
        ? kAudioHardwarePropertyDefaultOutputDevice : kAudioHardwarePropertyDefaultInputDevice
      size = 4
      AudioObjectGetPropertyData(root, &address, 0, nil, &size, &primary)
      return ids.compactMap { id -> AudioPort3? in
        guard id != kAudioObjectUnknown else { return nil }
        address.mSelector = kAudioDevicePropertyDeviceIsAlive
        var alive: UInt32 = 0
        size = 4
        guard AudioObjectGetPropertyData(id, &address, 0, nil, &size, &alive) == noErr, alive != 0
        else { return nil }
        var inputs = AudioObjectPropertyAddress(
          mSelector: kAudioDevicePropertyStreamConfiguration,
          mScope: outputs ? kAudioDevicePropertyScopeOutput : kAudioDevicePropertyScopeInput,
          mElement: kAudioObjectPropertyElementMain)
        var bytes: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(id, &inputs, 0, nil, &bytes) == 0, bytes > 0 else {
          return nil
        }
        let memory = UnsafeMutableRawPointer.allocate(
          byteCount: Int(bytes), alignment: MemoryLayout<AudioBufferList>.alignment)
        defer { memory.deallocate() }
        guard AudioObjectGetPropertyData(id, &inputs, 0, nil, &bytes, memory) == 0 else {
          return nil
        }
        let buffers = UnsafeMutableAudioBufferListPointer(
          memory.assumingMemoryBound(to: AudioBufferList.self))
        let n = buffers.reduce(0) { $0 + Int($1.mNumberChannels) }
        guard n > 0 else { return nil }
        func text(_ selector: AudioObjectPropertySelector, channel: Int? = nil) -> String? {
          var value: Unmanaged<CFString>?
          var property = AudioObjectPropertyAddress(
            mSelector: selector,
            mScope: channel == nil ? kAudioObjectPropertyScopeGlobal : inputs.mScope,
            mElement: UInt32(channel ?? 0))
          size = UInt32(MemoryLayout<CFString>.size)
          guard AudioObjectHasProperty(id, &property),
            AudioObjectGetPropertyData(id, &property, 0, nil, &size, &value) == noErr
          else {
            return nil
          }
          return value?.takeRetainedValue() as String?
        }
        guard let uid = text(kAudioDevicePropertyDeviceUID), !uid.isEmpty else { return nil }
        address.mSelector = kAudioDevicePropertyNominalSampleRate
        var rate = Float64(0)
        size = UInt32(MemoryLayout<Float64>.size)
        if AudioObjectGetPropertyData(id, &address, 0, nil, &size, &rate) != noErr
          || !rate.isFinite || !(1...1_000_000).contains(rate) { rate = 0 }
        let labels = (1...min(n, 96)).map { text(kAudioObjectPropertyElementName, channel: $0) ?? "" }
        return AudioPort3(
          id: uid, name: text(kAudioObjectPropertyName) ?? "Audio \(id)", channels: n,
          labels: labels, sampleRate: rate, objectID: id)
      }.sorted { $0.objectID == primary && $1.objectID != primary }
    #else
      let session = AVAudioSession.sharedInstance()
      let inputs = session.availableInputs ?? session.currentRoute.inputs
      return inputs.map {
        AudioPort3(
          id: $0.uid, name: $0.portName,
          channels: max(1, $0.channels?.count ?? session.inputNumberOfChannels))
      }
    #endif
  }
}

typealias MIDIReceive3 = (UInt64, Int, Int, Int, Int) -> Void

// Keep CoreMIDI setup and disposal off the UI thread, in order. A connection's
// lifetime is its input port. The client must outlive any individual connection.
private let midiSetupQueue = DispatchQueue(label: "bandroom.midi.setup", qos: .userInitiated)
protocol MIDIInput3 {
  var changes: AnyPublisher<Void, Never> { get }
  func sources() throws -> [Port3]
  func open(_ source: UInt32, receive: @escaping MIDIReceive3) throws -> AnyObject
}

private final class SystemMIDI3: MIDIInput3 {
  static let shared = SystemMIDI3()
  private var client: MIDIClientRef = 0
  private let updates = PassthroughSubject<Void, Never>()
  var changes: AnyPublisher<Void, Never> { updates.eraseToAnyPublisher() }

  func sources() throws -> [Port3] {
    if client == 0 {
      let status = MIDIClientCreateWithBlock("Bandroom" as CFString, &client) { [weak self] _ in
        self?.updates.send(())
      }
      guard status == noErr else { throw OpusError("MIDI 连接失败（\(status)）") }
    }
    return Port3.midi()
  }

  func open(_ source: UInt32, receive: @escaping MIDIReceive3) throws -> AnyObject {
    guard try sources().contains(where: { $0.id == source }) else {
      throw OpusError("MIDI 设备已断开，请重新连接")
    }
    return try MIDIConnection3(client, source, receive: receive)
  }
}

final class MIDIReceiver3 {
  private let receive: MIDIReceive3
  init(_ receive: @escaping MIDIReceive3) { self.receive = receive }
  func read(_ events: UnsafePointer<MIDIEventList>) {
    MIDIEventListForEachEvent(
      events,
      { context, stamp, message in
        guard message.type.rawValue == 2, let context else { return }
        let owner = Unmanaged<MIDIReceiver3>.fromOpaque(context).takeUnretainedValue()
        let v = message.channelVoice1
        let kind = Int(v.status.rawValue)
        guard kind == 8 || kind == 9 || kind == 11 || kind == 14 else { return }
        let a =
          kind == 11
          ? Int(v.controlChange.index) : kind == 14 ? Int(v.pitchBend) : Int(v.note.number)
        let b = kind == 11 ? Int(v.controlChange.data) : kind == 14 ? 0 : Int(v.note.velocity)
        owner.receive(stamp == 0 ? mach_absolute_time() : stamp, kind, Int(v.channel), a, b)
      }, Unmanaged.passUnretained(self).toOpaque())
  }
}

private final class MIDIConnection3 {
  private var port: MIDIPortRef = 0
  private var endpoint: MIDIEndpointRef = 0
  init(_ client: MIDIClientRef, _ source: UInt32, receive: @escaping MIDIReceive3) throws {
    let receiver = MIDIReceiver3(receive)
    var status = MIDIInputPortCreateWithProtocol(client, "Bandroom In" as CFString, ._1_0, &port) {
      events, _ in receiver.read(events)
    }
    if status == 0 { status = MIDIPortConnectSource(port, source, nil) }
    guard status == 0 else { throw OpusError("MIDI 连接失败（\(status)）") }
    endpoint = source
  }
  deinit {
    midiSetupQueue.async { [port, endpoint] in
      if endpoint != 0 { MIDIPortDisconnectSource(port, endpoint) }
      if port != 0 { MIDIPortDispose(port) }
    }
  }
}

final class Keyboard3: ObservableObject {
  @Published var ports = [Port3]()
  @Published var connected = false
  @Published private(set) var connecting = false
  @Published var running = false
  @Published var label = "等待 MIDI 输入"
  @Published var monitor = true
  @Published var count = 0
  @Published var pedal = false
  @Published var elapsed = 0.0
  // Stage supplies its own synth. Recording uses the built-in monitor below.
  var onPerformance: ((Int, Int, Int, Int) -> Void)?
  // A scheduled performance needs the original packet time, including queued events.
  var onTimedPerformance: MIDIReceive3?
  private var forwarding: Bool { onPerformance != nil || onTimedPerformance != nil }
  var onDisconnect: (() -> Void)?
  var outputUID = ""
  private var audio: Audio?
  private var patch = Song()
  private let input: MIDIInput3
  private var changes: AnyCancellable?
  private var scanID = UUID()
  private var source: UInt32 = 0
  private var link: AnyObject?
  private var opening: DispatchWorkItem?
  private var token = UUID()
  private var ignoreBefore: UInt64 = 0
  private var target = Part3(name: "", instrument: 0)
  private var clock = BeatClock3([])
  private var offset = 0.0
  private var origin: UInt64 = 0
  private var pressed = [Int: Tone3]()
  private var physicallyDown = Set<Int>()
  private var maximumNotes = 100000
  private var held = [Int: UUID]()
  private var notes = [Tone3]()
  private var points = [String: [Knot3]]()
  private var channel = 0
  private var timer: Timer?
  private var complete: ((Part3) -> Void)?
  private var pedalChannels = Set<Int>()
  init(input: MIDIInput3 = SystemMIDI3.shared) { self.input = input }

  func scan() {
    if changes == nil {
      changes = input.changes
        .throttle(for: .milliseconds(80), scheduler: DispatchQueue.main, latest: true)
        .sink { [weak self] _ in self?.refresh() }
    }
    refresh()
  }
  private func refresh() {
    let id = UUID()
    scanID = id
    midiSetupQueue.async { [weak self, input] in
      let result = Result { try input.sources() }
      DispatchQueue.main.async { [weak self] in
        guard let self, self.scanID == id else { return }
        do {
          let ports = try result.get()
          if self.source != 0 && !ports.contains(where: { $0.id == self.source }) {
            self.disconnect()
            self.label = "MIDI 设备已断开，请重新连接"
          }
          if self.ports != ports { self.ports = ports }
        } catch { self.label = error.localizedDescription }
      }
    }
  }
  func connect(_ source: UInt32, _ track: Part3, _ channel: Int) {
    disconnect()
    guard source != 0, (0...16).contains(channel), cn.indices.contains(track.instrument) else {
      label = "请选择有效的 MIDI 输入和通道"
      return
    }
    scan()
    self.source = source
    self.channel = channel
    target = track
    patch = Song()
    patch.piano = track.piano
    patch.rig = track.rig
    patch.tones[track.instrument] = track.tone
    let key = token
    connecting = true
    label = "正在连接…"
    let work = DispatchWorkItem { [weak self, input] in
      do {
        let link = try input.open(source) { [weak self] stamp, kind, ch, a, b in
          DispatchQueue.main.async { [weak self] in
            guard let self, self.token == key else { return }
            self.event(stamp, kind, ch, a, b)
          }
        }
        DispatchQueue.main.async { [weak self] in
          guard let self, self.token == key else { return }
          self.opening = nil
          self.link = link
          self.connecting = false
          self.connected = true
          self.label = "已连接 · 可试奏"
          if self.monitor && !self.forwarding { self.listen() }
        }
      } catch {
        let message = error.localizedDescription
        DispatchQueue.main.async { [weak self] in
          guard let self, self.token == key else { return }
          self.disconnect()
          self.label = message
        }
      }
    }
    opening = work
    midiSetupQueue.async(execute: work)
    DispatchQueue.main.asyncAfter(deadline: .now() + 6) { [weak self] in
      guard let self, self.token == key, !self.connected else { return }
      self.disconnect()
      self.label = "连接超时，请检查 MIDI 设备"
    }
  }
  func listen() {
    if !monitor {
      held.removeAll()
      audio?.mix.clear()
      audio?.shutdown()
      audio = nil
      return
    }
    guard audio == nil, connected, !forwarding else { return }
    let output = Audio(output: { [uid = outputUID] engine in try AudioPort3.route(engine, to: uid) })
    audio = output
    output.mix.setGuitar(patch)
    output.onOutputChanged = { [weak self, weak output] silent in
      guard let self, let output, self.connected, self.audio === output, silent else { return }
      self.label = "监听输出未就绪，MIDI 仍可录入"
    }
    do { try output.start() } catch { label = "监听输出未就绪，MIDI 仍可录入" }
    DispatchQueue.main.asyncAfter(deadline: .now() + 3) { [weak self, weak output] in
      guard let self, let output, self.audio === output, self.connected, self.monitor,
        output.silent else { return }
      self.label = "监听输出未就绪，MIDI 仍可录入"
    }
  }
  func disconnect() {
    let active = connected || connecting
    token = UUID()
    opening?.cancel()
    opening = nil
    source = 0
    connecting = false
    if running { stop() }
    connected = false
    label = "等待 MIDI 输入"
    panic()
    link = nil
    let output = audio
    audio = nil
    output?.shutdown()
    if active { onDisconnect?() }
  }
  func shutdown() {
    changes = nil
    scanID = UUID()
    disconnect()
  }
  func panic() {
    ignoreBefore = mach_absolute_time()
    if running {
      let beat = clock.beat(offset + time(ignoreBefore))
      for key in Array(pressed.keys) { release(key, beat) }
      if pedal { point("sustain", 0, beat) }
    }
    pedalChannels.removeAll()
    pedal = false
    physicallyDown.removeAll()
    held.removeAll()
    audio?.mix.clear()
    if connected { label = "已释放全部音符" }
  }
  func begin(
    _ map: BeatClock3, _ beat: Double, capacity: Int = 100000, done: @escaping (Part3) -> Void
  ) {
    guard !running, !forwarding, capacity > 0 else { return }
    maximumNotes = capacity
    clock = map
    offset = map.seconds(beat)
    count = 0
    elapsed = 0
    origin = mach_absolute_time()
    notes = []
    points = [:]
    pressed = [:]
    complete = done
    running = true
    if pedal { point("sustain", 1, beat) }
    timer = Timer.scheduledTimer(withTimeInterval: 0.05, repeats: true) { [weak self] _ in
      guard let self else { return }
      self.elapsed = self.time(mach_absolute_time())
      if self.offset + self.elapsed >= self.clock.duration { self.stop() }
    }
  }
  private func time(_ stamp: UInt64) -> Double {
    AVAudioTime.seconds(forHostTime: max(stamp, origin) - origin)
  }
  private func point(_ name: String, _ value: Double, _ beat: Double) {
    guard running else { return }
    let base = target.value(name, at: clock.beat(offset))
    let oldCount = target.curves[name]?.count ?? 0
    guard oldCount < 8190 else { return }
    if points[name] == nil {
      points[name] = [Knot3(beat: clock.beat(offset), value: base, shape: "hold")]
    }
    guard (points[name]?.count ?? 0) + oldCount < (name == "sustain" && value == 1 ? 8191 : 8192)
    else { return }
    if let last = points[name]?.last, beat - last.beat < 0.000001 { points[name]?.removeLast() }
    points[name]?.append(Knot3(beat: beat, value: value, shape: "hold"))
  }
  private func release(_ key: Int, _ beat: Double) {
    guard var n = pressed.removeValue(forKey: key), n.start <= clock.length - 1.0 / 3840 else {
      return
    }
    n.duration = min(clock.length - n.start, max(1.0 / 3840, beat - n.start))
    notes.append(n)
  }
  private func silence(_ channel: Int) {
    for k in Array(held.keys) where k / 128 == channel && !physicallyDown.contains(k) {
      if let id = held.removeValue(forKey: k) { audio?.mix.off(id) }
    }
  }
  func event(_ stamp: UInt64, _ kind: Int, _ ch: Int, _ a: Int, _ b: Int) {
    guard stamp >= ignoreBefore, (0..<16).contains(ch), channel == 0 || channel == ch + 1,
      kind == 8 || kind == 9 || kind == 11 || kind == 14,
      (0...(kind == 14 ? 16383 : 127)).contains(a), (0...127).contains(b)
    else { return }
    if let onTimedPerformance {
      onTimedPerformance(stamp, kind, ch, a, b)
      return
    }
    if let onPerformance {
      onPerformance(kind, ch, a, b)
      return
    }
    // Events queued before Record may still release monitored voices. They
    // must not add notes or controller points at the beginning of the take.
    let stale = running && stamp < origin
    if stale && !((kind == 8 || (kind == 9 && b == 0)) || (kind == 11 && a == 64 && b < 64)) {
      return
    }
    let beat = clock.beat(offset + time(stamp))
    if kind == 11 {
      if a == 64 || a == 121 || a == 123 || a == 120 {
        let previous = pedal
        if a == 64, b >= 64 { pedalChannels.insert(ch) } else { pedalChannels.remove(ch) }
        pedal = !pedalChannels.isEmpty
        if previous != pedal { point("sustain", pedal ? 1 : 0, beat) }
        if a == 123 || a == 120 {
          physicallyDown = physicallyDown.filter { $0 / 128 != ch }
          for k in Array(pressed.keys) where k / 128 == ch { release(k, beat) }
        }
        if !pedalChannels.contains(ch) { silence(ch) }
        label = pedal ? "延音踏板按下" : "延音踏板松开"
      } else if a == 11 {
        point("expression", Double(b) / 127, beat)
      }
      return
    }
    if kind == 14 {
      point("pitch", Double(a - 8192) / 4096, beat)
      return
    }
    let t = target.instrument
    let key = 128 * ch + a
    if stale && pressed[key] != nil { return }
    let n = t == 3 ? drums.firstIndex(of: a) ?? -1 : a
    guard (low[t]...high[t]).contains(n), t != 4 else {
      label = "\(pitch(a)) 超出所选音色范围"
      return
    }
    release(key, beat)
    if kind == 8 || b == 0 {
      physicallyDown.remove(key)
      if !pedalChannels.contains(ch), let id = held.removeValue(forKey: key) { audio?.mix.off(id) }
      return
    }
    if let id = held.removeValue(forKey: key) { audio?.mix.off(id) }
    physicallyDown.insert(key)
    if monitor, let mix = audio?.mix {
      let note = Note(t: t, n: n, s: -1, d: 1, v: b)
      held[key] = note.id
      mix.add(note, mix.now, rate * 180, patch, [])
    }
    label = "\(pitch(a))  ·  力度 \(b)  ·  CH \(ch+1)"
    if running, count < maximumNotes, stamp >= origin {
      pressed[key] = Tone3(pitch: n, start: beat, duration: 1, velocity: b)
      count += 1
      if count >= maximumNotes {
        stop()
        label = "已达工程音符上限"
      }
    }
  }
  func stop() {
    guard running else { return }
    timer?.invalidate()
    timer = nil
    let now = mach_absolute_time()
    elapsed = min(clock.duration - offset, time(now))
    let beat = clock.beat(offset + elapsed)
    for key in Array(pressed.keys) { release(key, beat) }
    if points["sustain"] != nil { point("sustain", 0, beat) }
    running = false
    target.notes.append(contentsOf: notes)
    target.notes.sort { $0.start < $1.start }
    for (key, values) in points {
      var previous = target.curves[key] ?? []
      previous.removeAll { $0.beat >= clock.beat(offset) - 1e-6 && $0.beat <= beat + 1e-6 }
      target.curves[key] = (previous + values).sorted { $0.beat < $1.beat }
    }
    complete?(target)
    complete = nil
  }
}

/// Planar PCM capture. The sink has priority over cue playback. No disk or UI work under the lock.
/// Use the device rate for the dry take, resample only the cue signal for the 44.1 kHz pedalboard.
final class Tape3 {
  private let lock = NSLock()
  let channels: [Int]
  let hz: Double
  let capacity: Int
  private let stereo: Bool
  private let inputChannels: Int?
  private var tracks: [[Int16]]
  private var levels: [Float]
  private var frames = 0
  private var cursor: Double?
  private var finished = false
  private var invalidated = false
  private let bus = GuitarBus()
  init(
    channels: [Int], hz: Double, duration: Double, bytes: Int, rig: GuitarRig?,
    stereo: Bool = false, inputChannels: Int? = nil
  ) throws {
    guard AudioPort3.supports(channels, stereo: stereo, available: inputChannels ?? Int.max),
      (8000...384000).contains(hz), duration > 0, duration <= 900, bytes > 0
    else { throw OpusError("输入格式或录音范围无效") }
    self.channels = channels
    self.hz = hz
    self.stereo = stereo
    self.inputChannels = inputChannels
    capacity = min(Int(hz * duration), bytes / channels.count / 2 - 32)
    guard capacity > 0 else { throw OpusError("工程音频空间不足") }
    tracks = channels.map { _ in [] }
    for i in tracks.indices { tracks[i] = Array(repeating: 0, count: capacity) }
    levels = channels.map { _ in 0 }
    if let rig { bus.configure(rig) }
  }
  var interrupted: Bool { lock.withLock { invalidated } }
  func interrupt() {
    lock.withLock { invalidated = true }
  }
  func push(_ list: UnsafePointer<AudioBufferList>, _ n: Int) -> OSStatus {
    lock.lock()
    defer { lock.unlock() }
    guard !finished else { return noErr }
    guard !invalidated else { return kAudio_ParamError }
    let input = UnsafeMutableAudioBufferListPointer(UnsafeMutablePointer(mutating: list))
    let count = min(n, capacity - frames)
    guard count > 0 else { return noErr }
    // Validate the entire block before touching any track or meter. If a device
    // changes shape, retain the good prefix and never resume on another input.
    guard inputChannels == nil || inputChannels == input.count,
      channels.allSatisfy({ c in
        c < input.count && input[c].mNumberChannels == 1
          && Int(input[c].mDataByteSize) >= count * 4 && input[c].mData != nil
      })
    else {
      invalidated = true
      return kAudio_ParamError
    }
    for i in channels.indices {
      let c = channels[i]
      let samples = input[c].mData!.assumingMemoryBound(to: Float.self)
      var peak = levels[i] * 0.94
      for j in 0..<count {
        let x = samples[j].isFinite ? clip(samples[j], -1, 1) : 0
        tracks[i][frames + j] = Int16(x * 32767)
        peak = max(peak, abs(x))
      }
      levels[i] = peak
    }
    frames += count
    return noErr
  }
  func listen(_ output: UnsafeMutableBufferPointer<Float>) {
    output.initialize(repeating: 0)
    guard lock.try() else { return }
    if invalidated || finished {
      lock.unlock()
      return
    }
    let step = hz / 44100
    let ahead = max(Double(output.count) * step + 2, hz * 0.012)
    if cursor == nil || Double(frames) - (cursor ?? 0) > max(ahead * 3, hz * 0.08) {
      if Double(frames) >= ahead { cursor = Double(frames) - ahead }
    }
    if var pos = cursor {
      let scale = Float(0.5 / 32768) / Float(tracks.count)
      for j in output.indices {
        let i = Int(pos)
        if i + 1 >= frames { break }
        let f = Float(pos - Double(i))
        for t in tracks.indices {
          output[j] += (Float(tracks[t][i]) * (1 - f) + Float(tracks[t][i + 1]) * f) * scale
        }
        pos += step
      }
      cursor = pos
    }
    lock.unlock()
    bus.run(output, active: true)
    for i in output.indices { output[i] = tanhf(output[i]) * 0.75 }
  }
  func status() -> (Double, [Float], Bool) {
    lock.lock()
    defer { lock.unlock() }
    return (Double(frames) / hz, levels.map { $0 }, frames == capacity)
  }
  func close() -> [Data] {
    lock.lock()
    finished = true
    let n = frames
    lock.unlock()
    guard n > 0 else { return [] }
    let width = stereo ? 2 : 1
    let strideBytes = width * 2
    let pcmBytes = n * strideBytes
    return (0..<(tracks.count / width)).map { index in
      var data = Data(capacity: pcmBytes + 44)
      func write(_ number: Int, _ width: Int = 4) {
        for i in 0..<width { data.append(UInt8(truncatingIfNeeded: number >> (8 * i))) }
      }
      data.append(contentsOf: "RIFF".utf8)
      write(pcmBytes + 36)
      data.append(contentsOf: "WAVEfmt ".utf8)
      write(16)
      write(1, 2)
      write(width, 2)
      write(Int(hz.rounded()))
      write(Int(hz.rounded()) * strideBytes)
      write(strideBytes, 2)
      write(16, 2)
      data.append(contentsOf: "data".utf8)
      write(pcmBytes)
      if stereo {
        // Interleave only the chosen pair on the writer thread. Keep scratch
        // storage bounded even for a 15-minute take.
        var block = [Int16](repeating: 0, count: 4096)
        for base in stride(from: 0, to: n, by: 2048) {
          let count = min(n - base, 2048)
          for frame in 0..<count {
            block[2 * frame] = tracks[0][base + frame].littleEndian
            block[2 * frame + 1] = tracks[1][base + frame].littleEndian
          }
          block.withUnsafeBytes { data.append(contentsOf: $0.prefix(count * strideBytes)) }
        }
      } else {
        tracks[index].withUnsafeBytes { data.append(contentsOf: $0.prefix(pcmBytes)) }
      }
      return data
    }
  }
}

private final class Session3 {
  let queue = DispatchQueue(label: "studio.bandroom.capture", qos: .userInitiated)
  var engine: AVAudioEngine?
  var tape: Tape3?
  private var routeObserver: NSObjectProtocol?
  private let guardLock = NSLock()
  private var cancelled = false
  private var stopped: Bool {
    guardLock.lock()
    defer { guardLock.unlock() }
    return cancelled
  }
  func start(
    _ uid: String, _ channels: [Int], _ length: Double, _ bytes: Int, _ monitor: Bool,
    _ rig: GuitarRig?, _ stereo: Bool, _ output: String
  ) throws -> Tape3 {
    let unavailable = OpusError("输入通道不可用，请刷新声卡或减少通道数")
    #if os(iOS)
      let session = AVAudioSession.sharedInstance()
      try session.setCategory(.playAndRecord, options: [.defaultToSpeaker, .allowBluetoothA2DP])
      try session.setActive(true)
      if !uid.isEmpty {
        guard let port = session.availableInputs?.first(where: { $0.uid == uid }) else {
          throw unavailable
        }
        try session.setPreferredInput(port)
      }
      if let highest = channels.max(), highest >= session.inputNumberOfChannels,
        highest < session.maximumInputNumberOfChannels
      {
        try session.setPreferredInputNumberOfChannels(highest + 1)
      }
    #endif
    let engine = AVAudioEngine()
    self.engine = engine
    let input = engine.inputNode
    #if os(macOS)
      let selected = try uid.isEmpty ? nil : AudioPort3.resolve(uid, outputs: false)
      let expected = selected ?? AudioPort3.withUnit(input) { $0.deviceID }
      guard expected != kAudioObjectUnknown else { throw unavailable }
      try AudioPort3.withUnit(input) { unit in
        if unit.deviceID != expected { try unit.setDeviceID(expected) }
      }
      if monitor, !output.isEmpty,
        AudioPort3.unitIdentity(engine.outputNode) == AudioPort3.unitIdentity(input),
        try AudioPort3.resolve(output, outputs: true) != expected
      {
        // A shared HAL unit cannot route two independent devices. Never
        // sacrifice the selected input just to enable software monitoring.
        throw OpusError("输入与监听设备冲突，请选择同一声卡或关闭监听")
      }
    #endif
    if monitor { try AudioPort3.route(engine, to: output) }
    #if os(macOS)
      guard AudioPort3.withUnit(input, { $0.deviceID }) == expected else { throw unavailable }
    #endif
    let f = input.outputFormat(forBus: 0)
    let actual = input.inputFormat(forBus: 0)
    guard !f.isInterleaved, f.commonFormat == .pcmFormatFloat32, f.sampleRate > 0,
      f.channelCount == actual.channelCount, f.sampleRate == actual.sampleRate,
      AudioPort3.supports(channels, stereo: stereo, available: Int(f.channelCount))
    else { throw unavailable }
    guard !stopped else { throw CancellationError() }
    let tape = try Tape3(
      channels: channels, hz: f.sampleRate, duration: length, bytes: bytes, rig: rig,
      stereo: stereo, inputChannels: Int(f.channelCount))
    self.tape = tape
    let sink = AVAudioSinkNode { _, n, abl in tape.push(abl, Int(n)) }
    engine.attach(sink)
    try connect(engine, input, sink, f)
    if monitor {
      let mono = AVAudioFormat(standardFormatWithSampleRate: 44100, channels: 1)!
      let cue = AVAudioSourceNode(format: mono) { _, _, n, list in
        let buffers = UnsafeMutableAudioBufferListPointer(list)
        guard !buffers.isEmpty, let p = buffers[0].mData,
          Int(buffers[0].mDataByteSize) >= Int(n) * 4
        else { return kAudio_ParamError }
        tape.listen(
          UnsafeMutableBufferPointer(start: p.assumingMemoryBound(to: Float.self), count: Int(n)))
        return noErr
      }
      engine.attach(cue)
      try connect(engine, cue, engine.mainMixerNode, mono)
    }
    guard !stopped else { throw CancellationError() }
    try engine.start()
    routeObserver = NotificationCenter.default.addObserver(
      forName: .AVAudioEngineConfigurationChange, object: engine, queue: nil
    ) { [weak tape] _ in tape?.interrupt() }
    #if os(macOS)
      guard AudioPort3.withUnit(input, { $0.deviceID }) == expected else { throw unavailable }
    #endif
    return tape
  }
  private func connect(
    _ engine: AVAudioEngine, _ source: AVAudioNode, _ dest: AVAudioNode, _ format: AVAudioFormat
  ) throws {
    #if compiler(>=6.4)
      if #available(macOS 27, iOS 27, *) {
        try engine.connectNode(source, to: dest, format: format)
      } else {
        engine.connect(source, to: dest, format: format)
      }
    #else
      engine.connect(source, to: dest, format: format)
    #endif
  }
  func end() {
    guardLock.lock()
    cancelled = true
    guardLock.unlock()
    queue.async { [self] in
      if let routeObserver { NotificationCenter.default.removeObserver(routeObserver) }
      routeObserver = nil
      engine?.stop()
      engine = nil
      tape = nil
    }
  }
}

final class Recorder3: ObservableObject {
  @Published var inputs = [AudioPort3]()
  @Published var status = "选择输入后开始录音"
  @Published var busy = false
  @Published var recording = false
  @Published var elapsed = 0.0
  @Published var levels = [Float]()
  private var session: Session3?
  private var tape: Tape3?
  private var timer: Timer?
  private var completion: (([Data], Double) -> Void)?
  private var lastChange = Date()
  private var scanID = UUID()
  func scan() {
    let request = UUID()
    scanID = request
    DispatchQueue.global().async { [weak self] in
      let list = AudioPort3.list()
      DispatchQueue.main.async { [weak self] in
        guard let self, request == self.scanID, !self.busy else { return }
        self.inputs = list
      }
    }
  }
  func begin(
    input: String, channels: [Int], duration: Double, bytes: Int, monitor: Bool, rig: GuitarRig?,
    stereo: Bool = false, output: String = "",
    done: @escaping ([Data], Double) -> Void
  ) {
    guard !busy else { return }
    guard AudioPort3.supports(channels, stereo: stereo, available: Int.max) else {
      status = "输入通道不可用，请刷新声卡或减少通道数"
      return
    }
    busy = true
    elapsed = 0
    levels = []
    let take = Session3()
    session = take
    completion = done
    status = "等待麦克风权限…"
    AVCaptureDevice.requestAccess(for: .audio) { [weak self] granted in
      DispatchQueue.main.async { [weak self] in
        guard let self, self.session === take else { return }
        guard granted else {
          self.stop("麦克风权限未开启，请在系统隐私设置中允许访问")
          return
        }
        self.status = "正在连接输入设备…"
        DispatchQueue.main.asyncAfter(deadline: .now() + 7) { [weak self] in
          guard let self, self.session === take, !self.recording else { return }
          self.stop("设备连接超时，请检查声卡")
        }
        take.queue.async { [weak self] in
          do {
            let tape = try take.start(
              input, channels, duration, bytes, monitor, rig, stereo, output)
            DispatchQueue.main.async { [weak self] in
              guard let self, self.session === take else { return }
              self.tape = tape
              self.recording = true
              self.lastChange = Date()
              self.status = "录制中 · \(Int(tape.hz)) Hz · \(channels.count) 通道"
              self.timer = Timer.scheduledTimer(withTimeInterval: 0.08, repeats: true) {
                [weak self] _ in self?.tick()
              }
            }
          } catch {
            let message = error.localizedDescription
            DispatchQueue.main.async { [weak self] in
              if self?.session === take { self?.stop(message) }
            }
          }
        }
      }
    }
  }
  private func tick() {
    guard let tape else { return }
    let (position, values, full) = tape.status()
    if elapsed != position { lastChange = Date() }
    elapsed = position
    levels = values
    if tape.interrupted {
      stop("输入中断，请检查声卡")
    } else if full {
      stop("已到录音区间或容量上限")
    } else if Date().timeIntervalSince(lastChange) > 3 {
      stop("输入中断，请检查声卡")
    }
  }
  func stop(_ reason: String = "") {
    guard busy, let current = session else { return }
    timer?.invalidate()
    timer = nil
    let finish = completion
    completion = nil
    session = nil
    current.end()
    recording = false
    guard let tape else {
      busy = false
      status = reason.isEmpty ? "已取消" : reason
      return
    }
    self.tape = nil
    status = "正在写入录音…"
    DispatchQueue.global().async { [weak self] in
      let files = tape.close()
      let seconds = tape.status().0
      DispatchQueue.main.async { [weak self] in
        guard let self else { return }
        self.busy = false
        self.elapsed = seconds
        self.status = reason.isEmpty ? (files.isEmpty ? "未收到音频" : "已保留本次录音") : reason
        if !files.isEmpty { finish?(files, seconds) }
      }
    }
  }
}
