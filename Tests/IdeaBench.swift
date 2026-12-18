import Darwin
import Foundation

/// Optional local measurements for the four-way Jade audition. No device, network or UI.
@main struct IdeaBench {
  static let fixtureHash = "dac203e67ad46515fe09c602184c9540dc83508586ddb7efba9118796344cb1b"
  static let names = ["original", "A-space", "B-reply", "combined"]
  static func now() -> UInt64 { DispatchTime.now().uptimeNanoseconds }
  static func milliseconds(_ start: UInt64) -> Double { Double(now() - start) / 1_000_000 }

  static func fixture() throws -> (Opus, Selection3) {
    guard let file = Bundle.main.url(forResource: "Jade", withExtension: "json"),
      try Files3.hash(Data(contentsOf: file)) == fixtureHash
    else { throw OpusError("The frozen Jade.json fixture changed. Review the baseline first.") }
    var score = Opus.from(try Song.jade())
    // Opus.from creates fresh UUIDs. Give the fixture stable IDs for comparable proposal hashes.
    var serial = 0
    func stableID() -> UUID {
      serial += 1
      return UUID(uuidString: String(format: "00000000-0000-4000-8000-%012x", serial))!
    }
    score.id = stableID()
    for i in score.parts.indices {
      score.parts[i].id = stableID()
      for j in score.parts[i].notes.indices { score.parts[i].notes[j].id = stableID() }
    }
    let tracks = score.parts.filter { [7, 8].contains($0.instrument) }
    let selection = try Selection3(try score.checked(), base: fixtureHash, first: 48, count: 4,
      tracks: Set(tracks.map(\.id)))
    guard tracks.count == 2, selection.start == 192, selection.end == 208,
      score.noteCount == 1049, tracks.flatMap(\.notes).filter(selection.contains).count == 17
    else { throw OpusError("Unexpected Jade selection") }
    return (score, selection)
  }

  // Scale the signed PCM24 integers directly. A second WAV encode would add fresh dither.
  static func attenuate(_ wav: Data, gain: Float) throws -> Data {
    guard (0...1).contains(gain), wav.count > 44, (wav.count - 44) % 6 == 0,
      wav.prefix(44) == Bounce3.wavHeader(frames: (wav.count - 44) / 6, rate: 44100, bits: 24)
    else { throw OpusError("Expected 44.1 kHz stereo PCM24 with attenuation only") }
    var result = wav
    result.withUnsafeMutableBytes { raw in
      let p = raw.bindMemory(to: UInt8.self)
      for i in stride(from: 44, to: p.count, by: 3) {
        let scaled = Int((Double(sample(p[i], p[i+1], p[i+2])) * Double(gain)).rounded())
        p[i] = UInt8(truncatingIfNeeded: scaled)
        p[i+1] = UInt8(truncatingIfNeeded: scaled >> 8)
        p[i+2] = UInt8(truncatingIfNeeded: scaled >> 16)
      }
    }
    return result
  }

  static func sample(_ a: UInt8, _ b: UInt8, _ c: UInt8) -> Int {
    Int(a) | (Int(b) << 8) | (Int(Int8(bitPattern: c)) << 16)
  }

  // Measure the delivered integers, including rounding and any dither in the original.
  static func measure(_ bytes: Data) throws -> (lufs: Double, peak: Double) {
    var l = [Float](repeating: 0, count: (bytes.count - 44) / 6)
    var r = l
    bytes.withUnsafeBytes { raw in
      let p = raw.bindMemory(to: UInt8.self)
      for frame in l.indices {
        let i = 44 + frame * 6
        l[frame] = Float(sample(p[i], p[i+1], p[i+2])) / 8388608
        r[frame] = Float(sample(p[i+3], p[i+4], p[i+5])) / 8388608
      }
    }
    let peak = try max(Meter3.truePeak(l), Meter3.truePeak(r))
    return (try Meter3.integrated(l, r), 20 * log10(max(1e-8, Double(peak))))
  }

  static func export(_ clips: [Audition3.Clip], to directory: URL) throws -> [[String: Any]] {
    var files = [[String: Any]]()
    for (name, clip) in zip(names, clips) {
      let matched = try attenuate(clip.wav, gain: clip.gain)
      for (suffix, bytes) in [("raw", clip.wav), ("matched", matched)] {
        let file = name + "-" + suffix + ".wav"
        let metrics = try measure(bytes)
        try bytes.write(to: directory.appendingPathComponent(file), options: .atomic)
        files.append([
          "filename": file, "variant": name, "level": suffix,
          "gain": suffix == "raw" ? 1.0 : Double(clip.gain), "frames": (bytes.count - 44) / 6,
          "integratedLUFS": metrics.lufs, "truePeakDBTP": metrics.peak,
          "sha256": Files3.hash(bytes),
        ])
      }
    }
    return files
  }

  static func cancelProbe(_ score: Opus, _ ideas: [Candidate3]) async throws -> Double {
    let (entered, signal) = AsyncStream<UInt64>.makeStream()
    let work = Task.detached(priority: .userInitiated) {
      signal.yield(now())
      signal.finish()
      return try Audition3.render(score, ideas).count
    }
    for await began in entered {
      let elapsed = now() - began
      if elapsed < 100_000_000 { try await Task.sleep(nanoseconds: 100_000_000 - elapsed) }
    }
    let request = now()
    work.cancel()
    do {
      _ = try await work.value
      throw OpusError("Audition completed without observing cancellation")
    } catch is CancellationError {
      return milliseconds(request)
    }
  }

  static func main() async throws {
    guard CommandLine.arguments.count == 3, let iterations = Int(CommandLine.arguments[2]),
      (1...100).contains(iterations)
    else { throw Failure.invalid }
    let directory = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
    let load = now()
    let (score, scope) = try fixture()
    let loadMS = milliseconds(load)
    var timings = [[String: Double]]()
    var ideas = [Candidate3]()
    var last = [Audition3.Clip]()
    var hashes = [String]()
    for run in 0...iterations {
      let begin = now()
      let a = try Idea3.space.plan(score, in: scope)
      let b = try Idea3.reply.plan(score, in: scope)
      let combined = try a.merged(b, from: score)
      let ruleMS = milliseconds(begin)
      ideas = [a, b, combined]
      let start = now()
      let clips = try Audition3.render(score, ideas)
      let renderMS = milliseconds(start)
      let elapsed = milliseconds(begin)
      let fingerprint = clips.map { Files3.hash($0.wav) }
      guard clips.count == 4, Set(clips.map(\.seconds)).count == 1, Set(fingerprint).count == 4,
        run == 0 || fingerprint == hashes else { throw OpusError("Unexpected or unstable audition audio") }
      hashes = fingerprint
      if run == iterations { last = clips }
      timings.append(["rulesMS": ruleMS, "renderMS": renderMS, "totalMS": elapsed])
      print(run == 0 ? "Cold" : "Warm \(run)/\(iterations)", "rules \(ruleMS) ms, audition \(renderMS) ms")
      fflush(stdout)
    }
    let cancelMS = try await cancelProbe(score, ideas)
    let files = try export(last, to: directory)
    let levels = files.filter { $0["level"] as? String == "matched" }.compactMap {
      $0["integratedLUFS"] as? Double
    }
    guard levels.count == 4, let highest = levels.max(), let lowest = levels.min(), lowest > -70
    else { throw OpusError("Expected four measurable clips") }
    var usage = rusage()
    guard getrusage(RUSAGE_SELF, &usage) == 0 else { throw Failure.invalid }
    let warm = Array(timings.dropFirst())
    func percentile(_ p: Double) -> [String: Double] {
      let rank = Int(ceil(p * Double(warm.count))) - 1
      return Dictionary(uniqueKeysWithValues: timings[0].keys.map { key in
        (key, warm.compactMap { $0[key] }.sorted()[rank])
      })
    }
    let report: [String: Any] = [
      "schema": 1, "fixture": "Art/Jade.json", "fixtureSHA256": fixtureHash,
      "planner": "local rules", "warmIterations": iterations, "rawAudioStableAcrossTrials": true,
      "firstBarZeroBased": scope.first, "bars": scope.count, "instruments": ["Guzheng", "Erhu"],
      "proposalIDs": ideas.map(\.id), "changeCounts": ideas.map { $0.changes.count },
      "format": "PCM24 stereo 44100 Hz", "files": files, "matchedSpreadLU": highest - lowest,
      "cold": timings[0], "warm": warm, "warmP50": percentile(0.50), "warmP95": percentile(0.95),
      "fixtureLoadMS": loadMS, "processPeakRSSBytes": usage.ru_maxrss, "cancellationMS": cancelMS,
      "os": ProcessInfo.processInfo.operatingSystemVersionString,
      "method": "First audition in this process, then nearest-rank warm percentiles. Each trial plans two rules and their merge, then renders four context clips. Disk export and remeasurement are excluded. Cancellation is requested 100 ms into a separate audition. RSS covers the entire benchmark process.",
    ]
    let bytes = try JSONSerialization.data(withJSONObject: report, options: [.prettyPrinted, .sortedKeys])
    try bytes.write(to: directory.appendingPathComponent("benchmark.json"), options: .atomic)
    print("Matched spread \(highest - lowest) LU, cancellation \(cancelMS) ms, peak RSS \(usage.ru_maxrss) B")
    guard highest - lowest <= 0.5 else { throw OpusError("Matched spread exceeds 0.5 LU") }
  }
}
