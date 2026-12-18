import Darwin
import Foundation

private typealias Report = [String: Any]
private func now() -> UInt64 { DispatchTime.now().uptimeNanoseconds }
private func ms(_ ns: UInt64) -> Double { Double(ns) * 1e-6 }
private func rssMiB() -> Double {
  var usage = rusage()
  getrusage(RUSAGE_SELF, &usage)
  return Double(usage.ru_maxrss) / (1024 * 1024)  // Bytes on macOS.
}
private struct CheckError: Error, CustomStringConvertible {
  let description: String
  init(_ text: String) { description = text }
}
private func require(_ ok: Bool, _ label: String) throws {
  if !ok { throw CheckError(label) }
}
private func summary(_ times: [UInt64], frames: Int) -> Report {
  let values = times.sorted()
  let budget = Double(frames) * 1000 / Double(rate)
  func pct(_ percentile: Double) -> Double {
    ms(values[max(0, Int(ceil(percentile * Double(values.count))) - 1)])
  }
  return [
    "p50_ms": pct(0.50), "p95_ms": pct(0.95), "p99_ms": pct(0.99), "max_ms": pct(1),
    "over_budget": values.filter { ms($0) > budget }.count,
    "realtime_x": budget * Double(values.count) / ms(values.reduce(0, +)),
  ]
}

// Use full-sized callback blocks. The last block can include a few frames of tail.
// Scheduling and rendering are reported separately. Neither includes meter checks,
// buffer validation, initial sample loading, song creation, or UI/device latency.
private func blocks(_ song: Song, _ frames: Int, _ name: String) throws -> Report {
  let mix = Mixer()
  mix.sequence(song, origin: 0, first: 0)
  let length = sampleFrame(Double(song.bars * 16) * song.step)
  let starts = song.events.map { e in (sampleFrame(Double(e.s) * song.step + e.lag), e) }
    .sorted { $0.0 < $1.0 }
  var out = [Float](repeating: 0, count: frames)
  var right = [Float](repeating: 0, count: frames)
  var next = 0
  var peak: Float = 0
  var fills = [UInt64]()
  var totals = [UInt64]()
  fills.reserveCapacity(length / frames + 1)
  totals.reserveCapacity(length / frames + 1)
  while mix.now < length {
    let before = now()
    mix.prime()
    let end = mix.now + frames
    while next < starts.count && starts[next].0 < end {
      let (start, e) = starts[next]
      if song.audible(e.t) {
        mix.add(e, start, sampleFrame(Double(e.d) * song.step), song, [], Float(song.volume[e.t]))
      }
      next += 1
    }
    let scheduled = now()
    right.withUnsafeMutableBufferPointer { r in
      out.withUnsafeMutableBufferPointer { mix.fill($0, right: r) }
    }
    let after = now()
    totals.append(after - before)
    fills.append(after - scheduled)
    try require(right.allSatisfy { $0.isFinite && abs($0) <= 1 }, "right channel")
    for value in out {
      guard value.isFinite else { throw CheckError("nonfinite output in " + name) }
      peak = max(peak, abs(value))
    }
  }
  try require(next == starts.count && peak > 0 && peak <= 1, "unexpected mix " + name)
  return [
    "case": name, "frames": frames, "blocks": fills.count, "events": starts.count,
    "scenes": song.scenes.count, "rooms": song.halls.count,
    "duration_s": Double(length) / Double(rate), "peak": Double(peak),
    "budget_ms": Double(frames) * 1000 / Double(rate),
    "fill": summary(fills, frames: frames), "schedule_and_fill": summary(totals, frames: frames),
  ]
}

private func polyphony(_ count: Int) throws -> Song {
  var song = Song()
  song.bpm = 120
  song.chords = Array(repeating: "Em", count: 12)
  // All effects except the gate, so distortion, modulation and tails are exercised.
  song.rig.pedals = EffectKind.allCases.filter { $0 != .gate }.prefix(12).map { Pedal(kind: $0) }
  try require(song.rig.pedals.count == 12 && song.rig.valid, "pedal chain")
  let tracks = [9, 10, 11, 12, 13, 15, 17, 18, 90, 91, 92, 93]
  for t in tracks { song.toggle(t) }
  for i in 0..<count {
    let t = i < 6 ? 1 : tracks[(i - 6) % tracks.count]
    let n = i < 6 ? [40, 47, 52, 55, 59, 64][i] : low[t] + (i - 6) / tracks.count
    let e = Note(t: t, n: n, s: 0, d: song.bars * 16, v: 65)
    let sample = SampleVoice(e, standard, i, song.rig.source, song.piano)
    try require((sample?.region.loopEnd ?? 0) > 0, "sustained sample missing at \(t)/\(n)")
    song.events.append(e)
  }
  return song
}

// Exercise every supported key, including all piano and guitar variants, through
// SampleVoice directly. Mixer sine fallback cannot hide missing sample zones.
private func sampleCoverage() throws -> Report {
  let started = now()
  var tests = 0
  var extrasChecked = 0
  var variants = 0
  var failures = [String]()
  var signal = [Float](repeating: 0, count: 8192)
  var send = signal
  for t in cn.indices where t != 4 {
    let pianos: [PianoVoice] = t == 0 ? PianoVoice.allCases : [.concert]
    let guitars: [GuitarSource] = t == 1 ? GuitarSource.allCases : [.electric]
    for piano in pianos {
      for guitar in guitars {
        variants += 1
        for n in low[t]...high[t] {
          tests += 1
          if t >= 22 { extrasChecked += 1 }
          let key = "\(t)/\(n)/\(piano.rawValue)/\(guitar.rawValue)"
          let e = Note(t: t, n: n, s: 0, d: 4, v: 101)
          guard let voice = SampleVoice(e, standard, tests, guitar, piano) else {
            failures.append("missing " + key)
            continue
          }
          signal.withUnsafeMutableBufferPointer { buf in
            send.withUnsafeMutableBufferPointer { wet in
              buf.initialize(repeating: 0)
              wet.initialize(repeating: 0)
              _ = voice.render(buf, send: wet, from: 0, start: 0, stop: rate, space: 0.35)
            }
          }
          if !signal.allSatisfy({ $0.isFinite }) || !send.allSatisfy({ $0.isFinite }) {
            failures.append("nonfinite " + key)
          } else if !signal.contains(where: { abs($0) > 0.0000001 }) {
            failures.append("silent " + key)
          }
        }
      }
    }
  }
  try require(failures.isEmpty, "\(failures.count) sample issues: \(failures.prefix(8))")
  return [
    "keys_checked": tests, "extra_keys": extrasChecked, "instrument_variants": variants,
    "frames_per_key": signal.count, "ms": ms(now() - started), "faults": failures.count,
  ]
}

private func switchingScenes() throws -> Song {
  var a = Song.rock()
  let chain = try polyphony(32).rig
  let split = GuitarRig.parallel
  a.scenes = (0..<128).map { index in
    RigScene(
      step: index * 2, name: "Scene " + String(index), rig: index.isMultiple(of: 2) ? split : chain)
  }
  let b = try Song.read(JSONEncoder().encode(a))
  try require(
    b.scenes.count == 128 && b.rigAt(0).links != nil && b.rigAt(2).pedals.count == 12,
    "parallel scene round trip")
  return b
}

private func maximumSong() -> Song {
  var song = Song()
  song.bpm = 210
  song.chords = Array(repeating: "D", count: 128)
  for t in 5..<cn.count { song.toggle(t) }
  let tracks = song.tracks.filter { $0 != 4 }
  for i in 0..<16384 {
    let t = tracks[i % tracks.count]
    let n = low[t] + (i / tracks.count) % (high[t] - low[t] + 1)
    let at = i / 8
    song.events.append(Note(t: t, n: n, s: at, d: min(2048 - at, 6), v: 60 + i % 41))
  }
  return song
}

private func projectBenchmark(_ song: Song) throws -> Report {
  try require(song.tracks.count == cn.count && cn.count >= 107, "catalog coverage")
  var enc = [Double]()
  var dec = [Double]()
  var size = 0
  for _ in 0..<3 {
    try autoreleasepool {
      let start = now()
      let data = try JSONEncoder().encode(song)
      let encoded = now()
      let result = try Song.read(data)
      let decoded = now()
      try require(
        result.events.count == 16384 && result.bars == 128 && result.tracks == song.tracks
          && result.volume.count == cn.count && result.events.map(\.id) == song.events.map(\.id),
        "large project round trip")
      enc.append(ms(encoded - start))
      dec.append(ms(decoded - encoded))
      size = data.count
    }
  }
  let start = now()
  let midi = song.midi()
  let midiTime = ms(now() - start)
  try require(
    midi.count > 14 && Int(midi[10]) * 256 + Int(midi[11]) == song.tracks.count, "MIDI track count")
  let export = now()
  let wav = try song.wav()
  let seconds = Double(song.bars * 16) * song.step
  let elapsed = ms(now() - export)
  try require(
    wav.count == 44 + sampleFrame(seconds) * 2 && wav.dropFirst(44).contains(where: { $0 != 0 }),
    "full WAV")
  return [
    "bars": song.bars, "events": song.events.count, "tracks": song.tracks.count,
    "bpm": song.bpm, "json_bytes": size, "encode_ms": enc, "read_validate_ms": dec,
    "midi_ms": midiTime, "wav_ms": elapsed, "wav_bytes": wav.count,
    "wav_realtime_x": seconds * 1000 / elapsed,
  ]
}

private func stability() throws -> Report {
  let start = now()
  var seed: UInt64 = 0x43821
  func random(_ bound: Int) -> Int {
    seed = seed &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
    return Int((seed >> 32) % UInt64(bound))
  }
  var song = Song.classical()
  var operations = [Int](repeating: 0, count: 6)
  for i in 1...1000 {
    let b = random(song.bars)
    var op = random(6)
    if song.bars == 1 && op == 0 { op = 1 }
    if song.bars == 128 && (op == 1 || op == 2) { op = 0 }
    operations[op] += 1
    switch op {
    case 0: song.splice(b, 1, 0)
    case 1: song.splice(b, 0, 1)
    case 2: song.splice(b + 1, 0, 1, copy: true)
    case 3: song.toggle(5 + random(cn.count - 5))
    case 4:
      let t = song.tracks[random(song.tracks.count)]
      song.volume[t] = Double(random(101)) / 100
      song.mute[t].toggle()
    default:
      let n = 21 + random(88)
      let at = random(song.bars * 16)
      song.events.append(Note(t: 0, n: n, s: at, d: min(1 + random(33), song.bars * 16 - at)))
    }
    try require(
      (1...128).contains(song.bars) && (0..<song.bars).contains(song.lo)
        && (song.lo..<song.bars).contains(song.hi) && song.sections.count == song.markers.count
        && song.events.allSatisfy({ $0.s >= 0 && $0.d > 0 && $0.end <= song.bars * 16 }),
      "edit \(i)")
    if i % 50 == 0 { song = try Song.read(JSONEncoder().encode(song)) }
  }
  let editTime = ms(now() - start)
  var short = Song()
  short.splice(1, 3, 0)
  short.events = [Note(t: 0, n: 60, s: 0, d: 4), Note(t: 1, n: 47, s: 12, d: 4)]
  let bpmStart = now()
  for tempo in 50...210 {
    short.bpm = tempo
    let wav = try short.wav()
    try require(
      wav.count == 44 + 2 * sampleFrame(240 / Double(tempo)), "WAV length at \(tempo) BPM")
  }
  let bpmTime = ms(now() - bpmStart)
  var invalid = 0
  func reject(_ mutate: (inout Song) -> Void) throws {
    var a = short
    mutate(&a)
    let data = try JSONEncoder().encode(a)
    let accepted = try? Song.read(data)
    try require(accepted == nil, "invalid project was accepted at index \(invalid)")
    invalid += 1
  }
  try reject { $0.bpm = 49 }
  try reject { $0.bpm = 211 }
  try reject { $0.chords = [] }
  try reject { $0.chords = Array(repeating: "", count: 129) }
  try reject { $0.events.append($0.events[0]) }
  try reject { $0.events[0].n = 109 }
  try reject { $0.events[0].t = cn.count }
  try reject { $0.events[0].t = 9 }
  try reject { $0.events[0].d = 0 }
  try reject { $0.events[1].d = 5 }
  try reject { $0.events[0].v = 128 }
  try reject { $0.events[0].lag = 0.31 }
  try reject { $0.events[0].sourceOffset = 1 }
  try reject { $0.volume[0] = 1.1 }
  try reject { $0.solo = [] }
  try reject { $0.tones[0] = [1, 2, 3, 4] }
  try reject { $0.hi = 1 }
  try reject {
    $0.markers = [0, 0]
    $0.sections = ["A", "B"]
  }
  try reject { $0.rig.pedals = (0..<13).map { _ in Pedal(kind: .delay) } }
  try reject { $0.rig.pedals[0].values = [1] }
  try reject { $0.rig.links = [Cable(from: "in", to: "unknown")] }
  try reject { a in
    let x = a.rig.pedals[0].id.uuidString
    let y = a.rig.pedals[1].id.uuidString
    a.rig.links = [Cable(from: x, to: y), Cable(from: y, to: x)]
  }
  try reject { $0.scenes = [RigScene(step: 16, name: "Out of bounds", rig: .parallel)] }
  try reject {
    $0.scenes = [
      RigScene(step: 0, name: "A", rig: .parallel), RigScene(step: 0, name: "B", rig: .nylon),
    ]
  }
  try reject { $0.events = (0...16384).map { _ in Note(t: 0, n: 60, s: 0, d: 1) } }
  return [
    "edits": 1000, "edit_seed": 0x43821, "edits_ms": editTime, "operation_counts": operations,
    "bpm_wav_checks": 161, "bpm_sweep_ms": bpmTime, "invalid_rejected": invalid,
  ]
}

@main struct Stress {
  static func main() {
    let start = now()
    var output: Report = [
      "build": "swiftc -O -whole-module-optimization",
      "os": ProcessInfo.processInfo.operatingSystemVersionString,
      "rate_hz": rate, "device_io": false, "baseline_peak_rss_mib": rssMiB(),
    ]
    do {
      output["samples"] = try sampleCoverage()
      var metrics = [Report]()
      let maximum = maximumSong()
      var wet = try polyphony(64)
      wet.reverb = Hall.presets[4].2
      wet.pan = [1: -0.4, 11: 0.35]
      for (name, score) in [
        ("jade", try Song.jade()), ("poly64_fx12_hall", wet),
        ("canon", Song.canon()), ("poly32_fx12", try polyphony(32)),
        ("poly64_fx12", try polyphony(64)), ("switch_128", try switchingScenes()),
        ("maximum", maximum),
      ] {
        for size in [256, 512] {
          metrics.append(try blocks(score, size, name))
          output["render"] = metrics
        }
      }
      let blocksChecked = metrics.compactMap { $0["blocks"] as? Int }.reduce(0, +)
      let misses = metrics.compactMap {
        ($0["schedule_and_fill"] as? Report)?["over_budget"] as? Int
      }.reduce(0, +)
      output["timing"] = ["blocks": blocksChecked, "over_budget": misses]
      output["project"] = try projectBenchmark(maximum)
      output["stability"] = try stability()
      output["correctness"] = "pass"
    } catch {
      output["error"] = String(describing: error)
      output["correctness"] = "fail"
    }
    output["peak_rss_mib"] = rssMiB()
    output["elapsed_s"] = ms(now() - start) / 1000
    let data = try! JSONSerialization.data(
      withJSONObject: output, options: [.prettyPrinted, .sortedKeys])
    print(String(decoding: data, as: UTF8.self))
    if output["error"] != nil { exit(1) }
  }
}
