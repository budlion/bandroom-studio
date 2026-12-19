import AVFoundation

/// The newer throwing APIs require both a current SDK and a 27+ runtime.
/// Keep the minimum OS path here so playback, recording and monitoring agree.
enum AudioEngineAPI3 {
  static func connect(
    _ engine: AVAudioEngine, _ source: AVAudioNode, to destination: AVAudioNode, format: AVAudioFormat
  ) throws {
    #if compiler(>=6.4)
      if #available(macOS 27, iOS 27, *) {
        try engine.connectNode(source, to: destination, format: format)
      } else {
        Earlier.connect(engine, source, destination, format)
      }
    #else
      Earlier.connect(engine, source, destination, format)
    #endif
  }

  static func play(_ node: AVAudioPlayerNode, at time: AVAudioTime) throws {
    #if compiler(>=6.4)
      if #available(macOS 27, iOS 27, *) {
        try node.playAudio(at: time)
      } else {
        Earlier.play(node, time)
      }
    #else
      Earlier.play(node, time)
    #endif
  }

  #if os(macOS)
    static func withUnit<T>(_ node: AVAudioIONode, _ body: (AUAudioUnit) throws -> T) rethrows -> T {
      #if compiler(>=6.4)
        if #available(macOS 27, *) {
          return try node.withAUAudioUnit { try body($0) }
        } else {
          return try Earlier.withUnit(node, body)
        }
      #else
        return try Earlier.withUnit(node, body)
      #endif
    }
  #endif

  // An SDK predating connectNode still requires these methods on every OS.
  // Mirror the framework's availability only where its replacement exists.
  #if compiler(>=6.4)
    @available(macOS, deprecated: 27.0)
    @available(iOS, deprecated: 27.0)
  #endif
  private enum Earlier {
    static func connect(
      _ engine: AVAudioEngine, _ source: AVAudioNode, _ destination: AVAudioNode, _ format: AVAudioFormat
    ) {
      engine.connect(source, to: destination, format: format)
    }

    static func play(_ node: AVAudioPlayerNode, _ time: AVAudioTime) {
      node.play(at: time)
    }

    #if os(macOS)
      static func withUnit<T>(_ node: AVAudioIONode, _ body: (AUAudioUnit) throws -> T) rethrows -> T {
        try body(node.auAudioUnit)
      }
    #endif
  }
}

let rate = 44100
func sampleFrame(_ seconds: Double) -> Int { Int((seconds * 44100).rounded()) }
func decode(_ data: Data, hz: Double = 44100) throws -> [Float] {
  let url = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
  try data.write(to: url)
  defer { try? FileManager.default.removeItem(at: url) }
  let file = try AVAudioFile(forReading: url)
  let src = file.processingFormat
  guard file.length > 0, Double(file.length) / src.sampleRate <= 616.1 else {
    throw Failure.invalid
  }
  let fmt = AVAudioFormat(standardFormatWithSampleRate: hz, channels: 1)!
  guard let converter = AVAudioConverter(from: src, to: fmt),
    let input = AVAudioPCMBuffer(pcmFormat: src, frameCapacity: 8192),
    let output = AVAudioPCMBuffer(pcmFormat: fmt, frameCapacity: 8192)
  else { throw Failure.invalid }
  var samples = [Float]()
  var err: NSError?
  while true {
    let status = converter.convert(to: output, error: &err) { count, state in
      do { try file.read(into: input, frameCount: min(count, 8192)) } catch {
        state.pointee = .endOfStream
        return nil
      }
      if input.frameLength == 0 {
        state.pointee = .endOfStream
        return nil
      }
      state.pointee = .haveData
      return input
    }
    if let err { throw err }
    samples.append(
      contentsOf: UnsafeBufferPointer(
        start: output.floatChannelData![0], count: Int(output.frameLength)))
    if status == .endOfStream || output.frameLength == 0 { break }
  }
  guard !samples.isEmpty, samples.allSatisfy({ $0.isFinite && abs($0) <= 64 }) else {
    throw Failure.invalid
  }
  return samples
}
private let sine = (0..<2048).map { Float(sin(Double($0) * Double.pi / 1024)) }
private func wave(_ phase: Double) -> Float { sine[Int(phase) & 2047] }
// A voice normally streams a multisample. Voice takes and the metronome use a direct path.
final class Sound {
  let sampleVoice: SampleVoice?
  let t: Int, n: Int, id: UUID, start: Int, space: Float, offset: Int, table: [Float], gain: Float
  var stop: Int, finished = false
  init(
    _ e: Note, _ sample: Int, _ length: Int, _ tone: [Double], _ mic: [Float], _ variation: Int,
    _ song: Song
  ) {
    t = e.t
    n = e.n
    id = e.id
    start = sample
    stop = sample + length
    if e.t == 3 || e.t == 21 { stop = sample + sampleFrame(4) }
    offset = sampleFrame(e.sourceOffset ?? 0)
    space = Float(tone[3]) / 3
    gain = Float(Double(e.v) / 96 * tone[0] / 0.75) * (e.t == 4 ? 0.85 : 0.105)
    table = e.t == 4 ? mic : []
    sampleVoice =
      e.t < 0 || e.t == 4 ? nil : SampleVoice(e, tone, variation, song.rig.source, song.piano)
  }
  func mix(
    _ buffer: UnsafeMutableBufferPointer<Float>, _ first: Int, _ volume: Float,
    _ send: UnsafeMutableBufferPointer<Float>, _ wet: Float,
    right: UnsafeMutableBufferPointer<Float>?, pan: Float
  ) {
    let a = max(0, start - first)
    let z = min(buffer.count, stop + 4000 - first)
    let leftGain = right == nil ? 1 : sqrtf(1 - pan)
    let rightGain = sqrtf(1 + pan)
    if a >= z { return }
    for i in a..<z {
      let age = first + i - start
      if t == 4 {
        guard offset + age < table.count else {
          finished = true
          return
        }
        let r = min(1, Float(stop - first - i + 4000) / 4000)
        let voice = table[offset + age] * gain * r
        buffer[i] += voice * leftGain
        right?[i] += voice * rightGain
        send[i] += voice * wet
      } else {
        let hz: Double = t < 0 ? (n == 1 ? 1700 : 1120) : 440 * pow(2, Double(n - 69) / 12)
        let click =
          wave(Double(age) * hz * 2048 / 44100) * expf(-Float(age) / (t < 0 ? 795 : 15360)) * gain
        buffer[i] += click
        right?[i] += click
      }
    }
  }
}
final class Mixer {
  private let lock = NSLock()
  private var bus = GuitarBus()
  private var pending = [(frame: Int, rig: GuitarRig)]()
  private var changes = [(frame: Int, bus: GuitarBus, space: Float)]()
  private var baseSpace: Float = 0
  private var pans = Array(repeating: Float(0), count: cn.count)
  private var hall = Hall.original
  private var hallDSP = HallDSP()
  private var volumes = Array(repeating: Float(0.15), count: cn.count)
  private var cues = [HallCue]()
  private var nextCue = 0
  private func applyRoom(_ cue: HallCue) {
    hall = cue.hall
    volumes = cue.sends
    if !hall.legacy { hallDSP.configure(hall) }
  }
  func setRoom(_ song: Song, origin: Int = 0, first: Int = 0, sequence: Bool = false) {
    let list = sequence && song.reverbAutomation ? song.halls : []
    let current = song.hallCue(list.last { $0.bar * 16 <= first }, frame: 0)
    let changes = list.filter { $0.bar * 16 > first }.map {
      song.hallCue($0, frame: origin + sampleFrame(Double($0.bar * 16) * song.step))
    }
    let balance = cn.indices.map { Float(song.pan[$0] ?? 0) }
    lock.lock()
    pans = balance
    applyRoom(current)
    cues = changes
    nextCue = 0
    lock.unlock()
  }
  // Prepare processors off the audio callback, only for the short look-ahead window.
  func sequence(_ song: Song, origin: Int, first: Int, stem: Bool = false) {
    var patch = song
    patch.rig = song.rigAt(first)
    setGuitar(patch, stem: stem)
    setRoom(song, origin: origin, first: first, sequence: true)
    pending =
      song.automation
      ? song.scenes.filter { $0.step > first }.map {
        (origin + sampleFrame(Double($0.step) * song.step), $0.rig)
      } : []
    prime()
  }
  func prime() {
    guard !pending.isEmpty else { return }
    let until = now + 11200
    while let change = pending.first, change.frame <= until {
      let next = GuitarBus()
      next.configure(change.rig)
      lock.lock()
      changes.append((change.frame, next, change.rig.bypass ? 0 : baseSpace))
      lock.unlock()
      pending.removeFirst()
    }
  }
  private var room = Room()
  private var guitarVolume: Float = 1
  private var guitarSpace: Float = 0
  private var guitar = [Float](repeating: 0, count: 8192)
  private var sends = [Float](repeating: 0, count: 8192)
  private var roomTail = 0
  // Guitar effects are downstream of summed strings and upstream of the channel fader.
  func setGuitar(_ song: Song, stem: Bool = false) {
    lock.lock()
    defer { lock.unlock() }
    bus.configure(song.rig)
    guitarVolume = stem ? 1 : song.audible(1) ? Float(song.volume[1]) : 0
    baseSpace = Float((song.tones[1] ?? standard)[3])
    guitarSpace = song.rig.bypass ? 0 : baseSpace
  }
  private var sounds = [Sound](), counter = 0, index = 0
  var now: Int {
    lock.lock()
    defer { lock.unlock() }
    return counter
  }
  func add(_ e: Note, _ start: Int, _ len: Int, _ song: Song, _ voice: [Float], _ volume: Float = 1)
  {
    var tone = song.tones[e.t] ?? standard
    if e.t != 1 { tone[0] *= Double(volume) }
    var patch = song
    if e.t == 1 && e.s >= 0 && !song.scenes.isEmpty { patch.rig = song.rigAt(e.s) }
    let s = Sound(e, start, len, tone, voice, index, patch)
    index += 1
    lock.lock()
    defer { lock.unlock() }
    if e.t == 3 && [2, 10].contains(e.n) {
      for x in sounds where x.t == 3 && x.n == 5 {
        x.stop = min(x.stop, start - (x.sampleVoice?.release ?? 4000) + 500)
      }
    }
    if sounds.count >= 64 { sounds.removeFirst() }
    sounds.append(s)
  }
  func off(_ id: UUID, delay: Int = 0) {
    lock.lock()
    defer { lock.unlock() }
    for s in sounds where s.id == id && s.t != 3 && s.t != 21 {
      s.stop = min(s.stop, counter + delay)
    }
  }
  func advance(to sample: Int) {
    lock.lock()
    counter = max(counter, sample)
    sounds.removeAll { $0.stop + 4000 <= counter }
    lock.unlock()
  }
  func clear() {
    lock.lock()
    changes = []
    pending = []
    sounds.removeAll()
    bus.reset()
    room = Room()
    hallDSP = HallDSP()
    cues = []
    nextCue = 0
    roomTail = 0
    index = 0
    lock.unlock()
  }
  func fill(
    _ buf: UnsafeMutableBufferPointer<Float>, right: UnsafeMutableBufferPointer<Float>? = nil
  ) {
    lock.lock()
    defer { lock.unlock() }
    buf.initialize(repeating: 0)
    right?.initialize(repeating: 0)
    var offset = 0
    while offset < buf.count {
      while let first = changes.first, first.frame <= counter {
        bus = first.bus
        guitarSpace = first.space
        changes.removeFirst()
      }
      while nextCue < cues.count, cues[nextCue].frame <= counter {
        applyRoom(cues[nextCue])
        nextCue += 1
      }
      let boundary = nextCue < cues.count ? cues[nextCue].frame : counter + 8192
      let end = min(
        buf.count, offset + 8192,
        offset + min(boundary, changes.first?.frame ?? counter + 8192) - counter)
      let output = UnsafeMutableBufferPointer(rebasing: buf[offset..<end])
      let side = right.map { UnsafeMutableBufferPointer(rebasing: $0[offset..<end]) }
      guitar.withUnsafeMutableBufferPointer { str in
        sends.withUnsafeMutableBufferPointer { snd in
          let g = UnsafeMutableBufferPointer(rebasing: str[..<output.count])
          let wet = UnsafeMutableBufferPointer(rebasing: snd[..<output.count])
          g.initialize(repeating: 0)
          wet.initialize(repeating: 0)
          var active = false
          for s in sounds {
            let isGuitar = s.t == 1
            if isGuitar { active = true }
            if let layer = s.sampleVoice {
              s.finished = !layer.render(
                isGuitar ? g : output, send: wet, from: counter, start: s.start, stop: s.stop,
                space: isGuitar ? 0 : hall.legacy ? s.space * 3 : volumes[s.t],
                right: isGuitar ? nil : side, pan: pans[s.t])
            } else {
              s.mix(
                isGuitar ? g : output, counter, 1, wet, (s.t < 0 || hall.legacy) ? 0 : volumes[s.t],
                right: isGuitar ? nil : side, pan: s.t < 0 ? 0 : pans[s.t])
            }
          }
          bus.run(g, active: active)
          let guitarL = sqrtf(1 - pans[1])
          let guitarR = sqrtf(1 + pans[1])
          for i in output.indices {
            let dry = g[i] * guitarVolume
            let send = wet[i] + dry * (hall.legacy ? guitarSpace : volumes[1])
            if abs(send) > 0.00001 { roomTail = rate * (hall.legacy ? 3 : 8) }
            var l: Float = 0
            var r: Float = 0
            if roomTail > 0 {
              if hall.legacy {
                l = hall.enabled ? room.run(send, 0.819, 0.49) * 0.58 : 0
                r = l
              } else {
                (l, r) = hallDSP.run(send)
              }
              roomTail -= 1
            }
            if let side {
              output[i] = tanhf(output[i] + dry * guitarL + l)
              side[i] = tanhf(side[i] + dry * guitarR + r)
            } else {
              output[i] = tanhf(output[i] + dry + (l + r) * 0.5)
            }
          }
        }
      }
      counter += output.count
      offset = end
      sounds.removeAll { $0.finished || $0.stop + ($0.sampleVoice?.release ?? 4000) <= counter }
    }
  }
}
final class Audio {
  private var engine = AVAudioEngine()
  let mix = Mixer()
  private var route: (AVAudioEngine) throws -> Void
  private var outputUID = ""
  private var routeGeneration = 0

  // The audio server may stall during device discovery or start. Only the worker
  // touches AVAudioEngine. A bounded wait on the first press preserves fast starts.
  private let worker = DispatchQueue(label: "bandroom.device", qos: .userInitiated)
  private var attached = false
  private var starting = false
  private var online = false
  private var heartbeat: DispatchSourceTimer?
  var onOutputChanged: ((Bool) -> Void)?
  private var fallback: DispatchSourceTimer?
  private var silentTime = 0.0
  var silent: Bool { fallback != nil }
  private func useSilentClock() {
    guard fallback == nil else { return }
    let timer = DispatchSource.makeTimerSource(queue: .main)
    silentTime = ProcessInfo.processInfo.systemUptime - Double(mix.now) / 44100
    timer.schedule(deadline: .now(), repeating: 0.01)
    timer.setEventHandler { [weak self] in
      guard let self else { return }
      self.mix.advance(to: sampleFrame(ProcessInfo.processInfo.systemUptime - self.silentTime))
    }
    fallback = timer
    timer.resume()
  }
  init(output: @escaping (AVAudioEngine) throws -> Void = { _ in }) {
    route = output
    worker.async { [self] in prepare() }
  }
  // Called between performance sessions. Discard callbacks for a previous output.
  func chooseOutput(_ uid: String, configure: @escaping (AVAudioEngine) throws -> Void) {
    guard uid != outputUID else { return }
    outputUID = uid
    shutdown()
    worker.async { [self] in
      engine = AVAudioEngine()
      attached = false
      route = configure
      prepare()
    }
  }
  func shutdown() {
    routeGeneration &+= 1
    heartbeat?.cancel()
    heartbeat = nil
    fallback?.cancel()
    fallback = nil
    starting = false
    online = false
    worker.async { [self] in engine.stop() }
  }
  private func prepare() {
    guard !attached else { return }
    do {
      try route(engine)
      try Self.attachSource(engine, mix)
      attached = true
    } catch { attached = false }
  }
  static func attachSource(_ engine: AVAudioEngine, _ mix: Mixer) throws {
    #if os(macOS)
      var description = AudioComponentDescription(
        componentType: kAudioUnitType_Output,
        componentSubType: kAudioUnitSubType_DefaultOutput,
        componentManufacturer: kAudioUnitManufacturer_Apple,
        componentFlags: 0, componentFlagsMask: 0)
      guard AudioComponentFindNext(nil, &description) != nil else { throw Failure.invalid }
    #endif
    let format = AVAudioFormat(standardFormatWithSampleRate: 44100, channels: 2)!
    let node = AVAudioSourceNode(format: format) { [mix] _, _, count, list in
      let buffers = UnsafeMutableAudioBufferListPointer(list)
      let bytes = Int(count) * MemoryLayout<Float>.stride
      guard count > 0, buffers.count >= 2, let data = buffers[0].mData,
        let right = buffers[1].mData,
        Int(buffers[0].mDataByteSize) >= bytes, Int(buffers[1].mDataByteSize) >= bytes
      else { return kAudio_ParamError }
      mix.fill(
        UnsafeMutableBufferPointer(
          start: data.assumingMemoryBound(to: Float.self), count: Int(count)),
        right: UnsafeMutableBufferPointer(
          start: right.assumingMemoryBound(to: Float.self), count: Int(count)))
      return noErr
    }
    engine.attach(node)
    do {
      try AudioEngineAPI3.connect(engine, node, to: engine.mainMixerNode, format: format)
    } catch {
      engine.detach(node)
      throw error
    }
  }
  private func didStart(_ ok: Bool) {
    starting = false
    online = ok
    heartbeat?.cancel()
    heartbeat = nil
    if ok {
      fallback?.cancel()
      fallback = nil
      var last = mix.now
      let timer = DispatchSource.makeTimerSource(queue: .main)
      timer.schedule(deadline: .now() + 0.65, repeating: 0.5)
      timer.setEventHandler { [weak self] in
        guard let self else { return }
        let sample = self.mix.now
        if sample == last { self.didStart(false) }
        last = sample
      }
      heartbeat = timer
      timer.resume()
    } else {
      useSilentClock()
    }
    onOutputChanged?(!ok)
  }
  func start() throws {
    guard !online, !starting else { return }
    starting = true
    let generation = routeGeneration
    let ready = DispatchSemaphore(value: 0)
    worker.async { [self] in
      var ok = false
      do {
        #if os(iOS)
          let session = AVAudioSession.sharedInstance()
          if session.category != .playAndRecord {
            try session.setCategory(
              .playAndRecord, options: [.defaultToSpeaker, .allowBluetoothA2DP])
          }
          try session.setActive(true)
        #endif
        prepare()
        if attached {
          if !engine.isRunning { try engine.start() }
          ok = engine.isRunning
        }
      } catch { ok = false }
      let result = ok
      DispatchQueue.main.async { [weak self] in
        guard let self, self.routeGeneration == generation else { return }
        self.didStart(result)
      }
      if result { ready.signal() }
    }
    if ready.wait(timeout: .now() + .milliseconds(30)) != .success { useSilentClock() }
  }
}
extension Song {
  func wav(_ track: Int? = nil) throws -> Data {
    let count = sampleFrame(Double(bars * 16) * step)
    let mic = try voice.map { try decode($0) } ?? []
    let mix = Mixer()
    mix.sequence(self, origin: 0, first: 0, stem: track == 1)
    var data = Data()
    func write(_ number: Int, _ len: Int = 4) {
      for j in 0..<len { data.append(UInt8(truncatingIfNeeded: number >> (8 * j))) }
    }
    data.append(contentsOf: "RIFF".utf8)
    let channels = stereo ? 2 : 1
    write(36 + count * 2 * channels)
    data.append(contentsOf: "WAVEfmt ".utf8)
    write(16)
    write(1, 2)
    write(channels, 2)
    write(rate)
    write(rate * 2 * channels)
    write(2 * channels, 2)
    write(16, 2)
    data.append(contentsOf: "data".utf8)
    write(count * 2 * channels)
    func onset(_ e: Note) -> Int { sampleFrame(Double(e.s) * step + e.lag) }
    let list = events.filter { track == nil ? audible($0.t) : track == $0.t }.sorted {
      onset($0) < onset($1)
    }
    var p = 0
    while mix.now < count {
      mix.prime()
      let start = mix.now
      let size = min(2048, count - start)
      while p < list.count && onset(list[p]) < start + size {
        let e = list[p]
        mix.add(
          e, onset(e), sampleFrame(Double(e.d) * step), self, mic,
          track == nil ? Float(volume[e.t]) : 1)
        p += 1
      }
      var block = Array(repeating: Float(0), count: size)
      var right = Array(repeating: Float(0), count: channels == 2 ? size : 0)
      right.withUnsafeMutableBufferPointer { r in
        block.withUnsafeMutableBufferPointer { mix.fill($0, right: channels == 2 ? r : nil) }
      }
      for i in block.indices {
        let fade = min(1, Float(count - start - i) / 441)
        write(Int(block[i] * 32767 * fade), 2)
        if channels == 2 { write(Int(right[i] * 32767 * fade), 2) }
      }
    }
    return data
  }
  func midi() -> Data {
    var data = Data("MThd".utf8)
    let parts = tracks.filter { $0 != 4 }
    data.append(contentsOf: [0, 0, 0, 6, 0, 1, 0, UInt8(parts.count + 1), 3, 192])
    func vl(_ n: Int) -> [UInt8] {
      var a = [UInt8(n & 127)]
      var k = n >> 7
      while k > 0 {
        a.insert(UInt8(128 + k % 128), at: 0)
        k >>= 7
      }
      return a
    }
    typealias Event = (Int, [UInt8])
    func track(_ events: [Event]) {
      var bytes = [UInt8]()
      var prev = 0
      for (time, msg) in events.sorted(by: { $0.0 < $1.0 }) {
        bytes += vl(time - prev) + msg
        prev = time
      }
      bytes += vl(max(0, bars * 3840 - prev)) + [255, 47, 0]
      data.append(contentsOf: "MTrk".utf8)
      for i in (0...3).reversed() { data.append(UInt8(truncatingIfNeeded: bytes.count >> (8 * i))) }
      data.append(contentsOf: bytes)
    }
    func label(_ s: String, _ type: UInt8 = 6) -> [UInt8] {
      [255, type] + vl(s.utf8.count) + Array(s.utf8)
    }
    let m = 60_000_000 / bpm
    var conductor: [Event] = [
      (0, [255, 81, 3, UInt8(m >> 16), UInt8((m >> 8) & 255), UInt8(m & 255)]),
      (0, [255, 88, 4, 4, 2, 24, 8]),
    ]
    for i in markers.indices { conductor.append((markers[i] * 3840, label(sections[i]))) }
    for i in chords.indices where !chords[i].isEmpty {
      conductor.append((i * 3840, label(chords[i])))
    }
    track(conductor)
    var channel = 0
    for t in parts {
      if channel % 16 == 9 { channel += 1 }
      let c = UInt8(t == 3 ? 9 : channel % 16)
      var seq: [Event] = [(0, [255, 33, 1, UInt8(channel / 16)]), (0, label(en[t], 3))]
      if t != 3 {
        let programs: [UInt8] = [
          0, 24, 33, 0, 0, 19, 46, 107, 110, 40, 41, 42, 43, 73, 68, 71, 70, 60, 56, 57, 58, 47,
        ]
        seq.append(
          (
            0,
            [
              192 + c,
              t == 1
                ? rig.program
                : t == 0 ? piano.program : t >= 22 ? UInt8(extras[t - 22].program) : programs[t],
            ]
          ))
        channel += 1
      }
      for e in events where e.t == t {
        let s = e.s * 240 + Int((e.lag * Double(bpm * 16)).rounded())
        let n = UInt8(t == 3 ? drums[e.n] : e.n)
        seq.append((s, [144 + c, n, UInt8(e.v)]))
        seq.append((s + e.d * 240, [128 + c, n, 0]))
      }
      track(seq)
    }
    return data
  }
}
