import Foundation

// Deliberately no CoreMIDI client. Decode the subset sent by this test on channel one.
private struct Receiver {
  var playing = false, pedal = false
  var down = Set<UInt8>(), ringing = Set<UInt8>()
  var clocks = 0, packets = 0
  var lastTime: Int64 = -1, lastClock: Int64 = -1
  var transport = [UInt8]()

  mutating func receive(_ bytes: [UInt8], at ns: Int64) {
    precondition(ns >= lastTime)
    lastTime = ns
    packets += 1
    switch bytes[0] {
    case 0xfa:
      transport.append(0xfa)
      playing = true
    case 0xfc:
      transport.append(0xfc)
      playing = false
    case 0xf8:
      precondition(playing && bytes.count == 1 && ns > lastClock)
      lastClock = ns
      clocks += 1
    case 0x90:
      precondition(playing && bytes.count == 3 && bytes[2] > 0)
      down.insert(bytes[1])
      ringing.insert(bytes[1])
    case 0x80:
      down.remove(bytes[1])
      if !pedal { ringing.remove(bytes[1]) }
    case 0xb0:
      switch bytes[1] {
      case 64:
        pedal = bytes[2] >= 64
        if !pedal { ringing = down }
      case 123:
        down.removeAll()
        if !pedal { ringing.removeAll() }
      case 120: ringing.removeAll()
      default: preconditionFailure("unexpected controller")
      }
    default: preconditionFailure("unexpected status")
    }
  }
}

private struct Sender {
  private(set) var receiver = Receiver()
  private(set) var generation = 0
  private var connected = true, running = false

  mutating func start(_ ns: Int64) {
    guard connected && !running else { return }
    running = true
    receiver.receive([0xfa], at: ns)
  }
  mutating func submit(_ bytes: [UInt8], at ns: Int64, generation token: Int) {
    guard connected && running && token == generation else { return }
    receiver.receive(bytes, at: ns)
  }
  mutating func stop(_ ns: Int64) {
    generation += 1
    running = false
    guard connected else { return }
    receiver.receive([0xfc], at: ns)
    receiver.receive([0xb0, 64, 0], at: ns)
    receiver.receive([0xb0, 123, 0], at: ns)
    receiver.receive([0xb0, 120, 0], at: ns)
  }
  mutating func disconnect() {
    generation += 1
    running = false
    connected = false
  }
  mutating func reconnect(_ ns: Int64) {
    connected = true
    stop(ns)  // Clear stale state without automatically restarting.
  }
}

@main struct MIDIClockBench {
  static func checkTransport() {
    var sender = Sender()
    sender.start(0)
    let old = sender.generation
    sender.submit([0xf8], at: 1, generation: old)
    sender.submit([0x90, 60, 100], at: 2, generation: old)
    sender.submit([0xb0, 64, 64], at: 3, generation: old)
    sender.submit([0x80, 60, 0], at: 4, generation: old)
    precondition(sender.receiver.down.isEmpty && sender.receiver.ringing == [60])
    sender.submit([0xb0, 64, 63], at: 5, generation: old)
    precondition(sender.receiver.ringing.isEmpty)
    sender.submit([0xb0, 64, 127], at: 6, generation: old)
    sender.submit([0x90, 62, 100], at: 7, generation: old)
    sender.submit([0x80, 62, 0], at: 8, generation: old)
    sender.disconnect()
    let sent = sender.receiver.packets
    sender.stop(9)
    sender.start(10)
    sender.submit([0xf8], at: 11, generation: old)
    precondition(sender.receiver.packets == sent && sender.receiver.ringing == [62])
    sender.reconnect(12)
    precondition(!sender.receiver.playing && !sender.receiver.pedal && sender.receiver.ringing.isEmpty)
    let fresh = sender.generation
    sender.submit([0xf8], at: 13, generation: fresh)
    sender.start(14)
    sender.submit([0xf8], at: 15, generation: old)
    sender.submit([0x90, 64, 100], at: 16, generation: old)
    precondition(sender.receiver.clocks == 1 && sender.receiver.down.isEmpty)
    sender.submit([0xf8], at: 17, generation: fresh)
    sender.submit([0xb0, 64, 127], at: 18, generation: fresh)
    sender.submit([0x90, 65, 100], at: 19, generation: fresh)
    sender.stop(20)
    sender.submit([0xf8], at: 21, generation: fresh)
    precondition(sender.receiver.clocks == 2 && !sender.receiver.playing && !sender.receiver.pedal)
    precondition(sender.receiver.down.isEmpty && sender.receiver.ringing.isEmpty)
    precondition(sender.receiver.transport == [0xfa, 0xfc, 0xfa, 0xfc])
  }

  static func main() throws {
    checkTransport()
    var project = Opus()
    project.bars = [
      Bar3(n: 1, d: 4, bpm: 120, endBPM: 120),  // pickup outside the loop
      Bar3(n: 3, d: 4), Bar3(n: 7, d: 8), Bar3(n: 5, d: 16), Bar3(n: 6, d: 8),
      Bar3(n: 4, d: 4),
    ]
    try project.tempoRamp(firstBar: 1, count: 2, bpm: 73, endBPM: 177)
    try project.tempoRamp(firstBar: 3, count: 2, bpm: 177, endBPM: 73)
    let clock = project.clock
    let loop = BarLoop3(first: 1, count: 4)
    let first = clock.start(of: loop.first), origin = clock.seconds(first)
    let end = clock.start(of: loop.first + loop.count)
    let duration = clock.seconds(end) - origin
    let ticks = Int((end - first) * 24)
    precondition(origin == 0.5 && ticks == 72 + 84 + 30 + 72)
    // Independent closed form for the two complete ramps, irrespective of barlines.
    let ideal = 60.0 * (6.5 + 4.25) * log(177.0 / 73.0) / (177.0 - 73.0)
    precondition(abs(duration - ideal) < 1e-12)

    let frames = sampleFrame(clock.duration)
    var cache = Bounce3.wavHeader(frames: frames, rate: 44100, bits: 16)
    cache.append(Data(count: 4 * frames))
    let sliced = try loop.slice(cache, clock: clock)
    let audioDuration = Double((sliced.count - 44) / 4) / 44100
    precondition(abs(audioDuration - duration) <= 1.0 / 44100)

    // Anchor every deadline to the original epoch. Retain the half-open interval at wraps.
    let passes = 1000
    let billion = 1_000_000_000.0
    var output = Sender()
    output.start(0)
    var maxBoundaryError = 0.0, maxBeatError = 0.0
    for pass in 0..<passes {
      for i in 0..<ticks {
        let beat = first + Double(i) / 24
        let local = clock.seconds(beat) - origin
        // Lock the wrap to the exact number of frames used by the audio cache.
        let target = (Double(pass) + local / duration) * audioDuration
        let ns = Int64((target * billion).rounded())
        output.submit([0xf8], at: ns, generation: output.generation)
        let received = Double(output.receiver.lastClock) / billion
        let offset = received - Double(pass) * audioDuration
        if i == 0 { maxBoundaryError = max(maxBoundaryError, abs(offset) * billion) }
        let position = clock.beat(origin + offset * duration / audioDuration)
        maxBeatError = max(maxBeatError, abs(position - beat))
      }
      precondition(output.receiver.clocks == (pass + 1) * ticks)
    }
    let stop = Int64((Double(passes) * audioDuration * billion).rounded())
    output.stop(stop)
    precondition(output.receiver.lastClock < stop && !output.receiver.playing)
    precondition(maxBoundaryError <= 0.501 && maxBeatError < 2e-9)
    let result: [String: Any] = [
      "sink": "memory", "rate": 44100, "ppqn": 24, "passes": passes,
      "pulses": output.receiver.clocks, "pulsesPerPass": ticks, "scheduledSeconds": Double(stop) / billion,
      "maxAudioBoundaryErrorNS": maxBoundaryError, "maxQuarterNoteError": maxBeatError,
      "unlockedDriftMS": (ideal - audioDuration) * Double(passes) * 1000,
      "stopSustainDisconnectReconnect": "pass", "physicalMIDI": false,
    ]
    let data = try JSONSerialization.data(withJSONObject: result, options: [.prettyPrinted, .sortedKeys])
    print(String(decoding: data, as: UTF8.self))
  }
}
