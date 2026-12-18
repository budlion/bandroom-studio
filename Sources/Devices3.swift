import AVFoundation
import Combine
import CoreMIDI

#if os(macOS)
  import CoreAudio
#endif

struct Port3: Identifiable {
  let id: UInt32
  let name: String
  static func midi() -> [Port3] {
    (0..<MIDIGetNumberOfSources()).compactMap { i in
      let ref = MIDIGetSource(i)
      guard ref != 0 else { return nil }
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
        var title: Unmanaged<CFString>?
        address.mSelector = kAudioObjectPropertyName
        size = UInt32(MemoryLayout<CFString>.size)
        AudioObjectGetPropertyData(id, &address, 0, nil, &size, &title)
        var device = String(id)
        if outputs {
          var identifier: Unmanaged<CFString>?
          address.mSelector = kAudioDevicePropertyDeviceUID
          size = UInt32(MemoryLayout<CFString>.size)
          guard AudioObjectGetPropertyData(id, &address, 0, nil, &size, &identifier) == noErr,
            let uid = identifier?.takeRetainedValue() as String?
          else {
            _ = title?.takeRetainedValue()
            return nil
          }
          device = uid
        }
        return AudioPort3(
          id: device, name: (title?.takeRetainedValue() as String?) ?? "Input \(id)",
          channels: n)
      }.sorted { $0.id == String(primary) && $1.id != String(primary) }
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

private final class MIDIConnection3 {
  var client: MIDIClientRef = 0
  var port: MIDIPortRef = 0
  var endpoint: MIDIEndpointRef = 0
  var receive: (UInt64, Int, Int, Int, Int) -> Void
  init(_ source: UInt32, receive: @escaping (UInt64, Int, Int, Int, Int) -> Void) throws {
    self.receive = receive
    var status = MIDIClientCreateWithBlock("Bandroom" as CFString, &client, nil)
    if status == 0 {
      status = MIDIInputPortCreateWithProtocol(client, "Bandroom In" as CFString, ._1_0, &port) {
        [weak self] events, _ in
        guard let self else { return }
        MIDIEventListForEachEvent(
          events,
          { context, stamp, message in
            guard message.type.rawValue == 2, let context else { return }
            let owner = Unmanaged<MIDIConnection3>.fromOpaque(context).takeUnretainedValue()
            let v = message.channelVoice1
            let kind = Int(v.status.rawValue)
            guard [8, 9, 11, 14].contains(kind) else { return }
            let a =
              kind == 11
              ? Int(v.controlChange.index) : kind == 14 ? Int(v.pitchBend) : Int(v.note.number)
            let b = kind == 11 ? Int(v.controlChange.data) : kind == 14 ? 0 : Int(v.note.velocity)
            owner.receive(stamp == 0 ? mach_absolute_time() : stamp, kind, Int(v.channel), a, b)
          }, Unmanaged.passUnretained(self).toOpaque())
      }
    }
    if status == 0 { status = MIDIPortConnectSource(port, source, nil) }
    guard status == 0 else { throw OpusError("MIDI 连接失败（\(status)）") }
    endpoint = source
  }
  deinit {
    if endpoint != 0 { MIDIPortDisconnectSource(port, endpoint) }
    if port != 0 { MIDIPortDispose(port) }
    if client != 0 { MIDIClientDispose(client) }
  }
}

final class Keyboard3: ObservableObject {
  @Published var ports = [Port3]()
  @Published var connected = false
  @Published var running = false
  @Published var label = "等待 MIDI 输入"
  @Published var monitor = true
  @Published var count = 0
  @Published var pedal = false
  @Published var elapsed = 0.0
  private var audio: Audio?
  private var patch = Song()
  private var link: MIDIConnection3?
  private var token = UUID()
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
  func scan() {
    DispatchQueue.global().async { [weak self] in
      let ports = Port3.midi()
      DispatchQueue.main.async { [weak self] in self?.ports = ports }
    }
  }
  func connect(_ source: UInt32, _ track: Part3, _ channel: Int) {
    disconnect()
    self.channel = channel
    target = track
    patch = Song()
    patch.piano = track.piano
    patch.rig = track.rig
    patch.tones[track.instrument] = track.tone
    let key = token
    label = "正在连接…"
    DispatchQueue.global().async { [weak self] in
      do {
        let link = try MIDIConnection3(source) { [weak self] stamp, kind, ch, a, b in
          DispatchQueue.main.async { [weak self] in
            guard let self, self.token == key else { return }
            self.event(stamp, kind, ch, a, b)
          }
        }
        DispatchQueue.main.async { [weak self] in
          guard let self, self.token == key else { return }
          self.link = link
          self.connected = true
          self.label = "已连接 · 可试奏"
          if self.monitor { self.listen() }
        }
      } catch {
        let message = error.localizedDescription
        DispatchQueue.main.async { [weak self] in if self?.token == key { self?.label = message } }
      }
    }
    DispatchQueue.main.asyncAfter(deadline: .now() + 6) { [weak self] in
      guard let self, self.token == key, !self.connected else { return }
      self.token = UUID()
      self.label = "连接超时，请检查 MIDI 设备"
    }
  }
  func listen() {
    if !monitor {
      audio?.mix.clear()
      return
    }
    guard audio == nil, connected else { return }
    let output = Audio()
    audio = output
    output.mix.setGuitar(patch)
    output.onOutputChanged = { [weak self] silent in
      guard let self, self.connected, silent else { return }
      self.label = "监听输出未就绪，MIDI 仍可录入"
    }
    try? output.start()
  }
  func disconnect() {
    token = UUID()
    if running { stop() }
    connected = false
    label = "等待 MIDI 输入"
    pedalChannels.removeAll()
    pedal = false
    physicallyDown.removeAll()
    held = [:]
    audio?.mix.clear()
    let previous = link
    link = nil
    let output = audio
    audio = nil
    DispatchQueue.global().async {
      withExtendedLifetime(previous) {}
      output?.engine.stop()
    }
  }
  func begin(
    _ map: BeatClock3, _ beat: Double, capacity: Int = 100000, done: @escaping (Part3) -> Void
  ) {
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
    guard channel == 0 || channel == ch + 1 else { return }
    let beat = clock.beat(offset + time(stamp))
    if kind == 11 {
      if a == 64 || a == 121 || a == 123 || a == 120 {
        if a == 64, b >= 64 { pedalChannels.insert(ch) } else { pedalChannels.remove(ch) }
        pedal = !pedalChannels.isEmpty
        point("sustain", pedal ? 1 : 0, beat)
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
  private var tracks: [[Int16]]
  private var levels: [Float]
  private var frames = 0
  private var cursor: Double?
  private var finished = false
  private let bus = GuitarBus()
  init(channels: [Int], hz: Double, duration: Double, bytes: Int, rig: GuitarRig?) throws {
    guard !channels.isEmpty, channels.allSatisfy({ $0 >= 0 }), (8000...384000).contains(hz),
      duration > 0, duration <= 900
    else { throw OpusError("输入格式或录音范围无效") }
    self.channels = channels
    self.hz = hz
    capacity = min(Int(hz * duration), bytes / channels.count / 2 - 32)
    guard capacity > 0 else { throw OpusError("工程音频空间不足") }
    tracks = channels.map { _ in [] }
    for i in tracks.indices { tracks[i] = Array(repeating: 0, count: capacity) }
    levels = channels.map { _ in 0 }
    if let rig { bus.configure(rig) }
  }
  func push(_ list: UnsafePointer<AudioBufferList>, _ n: Int) -> OSStatus {
    lock.lock()
    defer { lock.unlock() }
    guard !finished else { return noErr }
    let input = UnsafeMutableAudioBufferListPointer(UnsafeMutablePointer(mutating: list))
    let count = min(n, capacity - frames)
    guard count > 0 else { return noErr }
    for i in channels.indices {
      let c = channels[i]
      guard c < input.count, input[c].mNumberChannels == 1,
        Int(input[c].mDataByteSize) >= count * 4,
        let samples = input[c].mData?.assumingMemoryBound(to: Float.self)
      else { return kAudio_ParamError }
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
    return tracks.map { track in
      var data = Data(capacity: n * 2 + 44)
      func write(_ number: Int, _ width: Int = 4) {
        for i in 0..<width { data.append(UInt8(truncatingIfNeeded: number >> (8 * i))) }
      }
      data.append(contentsOf: "RIFF".utf8)
      write(n * 2 + 36)
      data.append(contentsOf: "WAVEfmt ".utf8)
      write(16)
      write(1, 2)
      write(1, 2)
      write(Int(hz.rounded()))
      write(Int(hz.rounded()) * 2)
      write(2, 2)
      write(16, 2)
      data.append(contentsOf: "data".utf8)
      write(n * 2)
      track.withUnsafeBytes { data.append(contentsOf: $0.prefix(n * 2)) }
      return data
    }
  }
}

private final class Session3 {
  let queue = DispatchQueue(label: "studio.bandroom.capture", qos: .userInitiated)
  var engine: AVAudioEngine?
  var tape: Tape3?
  private let guardLock = NSLock()
  private var cancelled = false
  private var stopped: Bool {
    guardLock.lock()
    defer { guardLock.unlock() }
    return cancelled
  }
  func start(
    _ uid: String, _ channels: [Int], _ length: Double, _ bytes: Int, _ monitor: Bool,
    _ rig: GuitarRig?
  ) throws -> Tape3 {
    #if os(iOS)
      let session = AVAudioSession.sharedInstance()
      try session.setCategory(.playAndRecord, options: [.defaultToSpeaker, .allowBluetoothA2DP])
      try session.setActive(true)
      if !uid.isEmpty, let port = session.availableInputs?.first(where: { $0.uid == uid }) {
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
      if var device = AudioDeviceID(uid), let unit = input.audioUnit {
        let status = AudioUnitSetProperty(
          unit, kAudioOutputUnitProperty_CurrentDevice, kAudioUnitScope_Global, 0, &device, 4)
        guard status == 0 else { throw OpusError("声卡无法连接（\(status)）") }
      }
    #endif
    let f = input.outputFormat(forBus: 0)
    guard !f.isInterleaved, f.commonFormat == .pcmFormatFloat32, f.sampleRate > 0,
      channels.allSatisfy({ $0 < Int(f.channelCount) })
    else {
      throw OpusError("输入通道不可用，请刷新声卡或减少通道数")
    }
    guard !stopped else { throw CancellationError() }
    let tape = try Tape3(
      channels: channels, hz: f.sampleRate, duration: length, bytes: bytes, rig: rig)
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
    return tape
  }
  private func connect(
    _ engine: AVAudioEngine, _ source: AVAudioNode, _ dest: AVAudioNode, _ format: AVAudioFormat
  ) throws {
    #if compiler(>=6.4)
      if #available(macOS 27, iOS 27, *) {
        try engine.connectNode(source, to: dest, format: format)
        return
      }
    #endif
    engine.connect(source, to: dest, format: format)
  }
  func end() {
    guardLock.lock()
    cancelled = true
    guardLock.unlock()
    queue.async { [self] in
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
  func scan() {
    DispatchQueue.global().async { [weak self] in
      let list = AudioPort3.list()
      DispatchQueue.main.async { [weak self] in self?.inputs = list }
    }
  }
  func begin(
    input: String, channels: [Int], duration: Double, bytes: Int, monitor: Bool, rig: GuitarRig?,
    done: @escaping ([Data], Double) -> Void
  ) {
    guard !busy else { return }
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
            let tape = try take.start(input, channels, duration, bytes, monitor, rig)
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
    if full {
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
