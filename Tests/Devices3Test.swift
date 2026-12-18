import AVFoundation
import CoreMIDI

// No microphone, MIDI connection or output device is opened. Pass --hardware for a read-only scan
// and --apple-au for an offline system Audio Unit test on a machine with registered components.
@main struct Devices3Test {
  static func main() throws {
    let format = AVAudioFormat(standardFormatWithSampleRate: 48000, channels: 2)!
    let tape = try Tape3(
      channels: [1, 0], hz: 48000, duration: 0.1, bytes: 1_800_000, rig: GuitarRig.parallel)
    let input = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 4800)!
    input.frameLength = 4800
    for i in 0..<4800 {
      input.floatChannelData![0][i] = Float(sin(Double(i) * 0.1) * 0.25)
      input.floatChannelData![1][i] = Float(sin(Double(i) * 0.2) * 0.5)
    }
    let status = tape.push(input.audioBufferList, 4800)
    precondition(status == 0)
    var cue = [Float](repeating: 0, count: 256)
    cue.withUnsafeMutableBufferPointer { tape.listen($0) }
    precondition(cue.max()! > 0)
    let files = tape.close()
    precondition(files.count == 2)
    for (i, data) in files.enumerated() {
      precondition(data.count == 9644)
      let peak = data.dropFirst(44).withUnsafeBytes { $0.bindMemory(to: Int16.self).max()! }
      precondition(peak == (i == 0 ? 16383 : 8191))
      print("WAVE", i, data.count, "Peak", peak)
    }
    print("Monitor", cue.max()!, tape.status())
    let keys = Keyboard3()
    keys.monitor = false
    var part = Part3(name: "test", instrument: 0)
    let map = BeatClock3([Bar3(n: 4, d: 4, bpm: 120, endBPM: 120)])
    keys.begin(map, 0.5) { part = $0 }
    keys.event(mach_absolute_time(), 9, 0, 64, 98)
    usleep(3000)
    keys.event(mach_absolute_time(), 11, 0, 64, 127)
    keys.event(mach_absolute_time(), 8, 0, 64, 0)
    usleep(3000)
    keys.event(mach_absolute_time(), 11, 0, 64, 0)
    keys.event(mach_absolute_time(), 9, 0, 72, 120)
    keys.stop()
    precondition(
      part.notes.count == 2 && part.notes[0].velocity == 98 && part.notes[0].start >= 0.5)
    precondition(part.curves["sustain"]?.contains(where: { $0.value == 1 }) == true)
    var score = Opus()
    score.parts = [part]
    _ = try score.checked()
    print("MIDI input, velocity, pedal and final note validated")
    if CommandLine.arguments.contains("--hardware") {
      print("MIDI sources", Port3.midi().count, "audio inputs", AudioPort3.list().map(\.channels))
    }
    if CommandLine.arguments.contains("--apple-au") {
      let list = Plugins3.list()
      precondition(list.contains(where: { $0.id == Plugins3.delayID }))
      var left = [Float](repeating: 0, count: 44101)
      var right = left
      left[50] = 0.8
      right[650] = 0.5
      let id = Plugins3.configuration(Plugins3.delayID, values: [0: 100, 1: 0.25, 2: 0, 3: 18000])
      let delayed = try Plugins3.processStereo(left, right, id: id)
      let room = try Plugins3.process(left, id: Plugins3.reverbID)
      let i = delayed.0.firstIndex(of: delayed.0.max()!)!
      let j = delayed.1.firstIndex(of: delayed.1.max()!)!
      precondition(abs(i - 11075) < 10 && j - i == 600)
      precondition(
        room.count == left.count && room.dropFirst(1000).contains(where: { abs($0) > 0.000001 }))
      print("AU count", list.count, "stereo delay peaks", i, j, "reverb tail validated")
    }
  }
}
