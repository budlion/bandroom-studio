import AVFoundation

private func wav(_ l: [Float], _ r: [Float]) throws -> Data {
  try Bounce3(left: l, right: r, lufs: 0, peakDB: 0).wav(rate: 44100, bits: 32)
}
private func rms(_ a: ArraySlice<Float>) -> Float {
  sqrt(a.reduce(0) { $0 + $1 * $1 } / Float(a.count))
}
private func check(_ v: Bool, _ msg: String) throws {
  if !v { throw OpusError("FAIL \(msg)") }
}
@main struct RenderCheck {
  private static func checkCables() throws {
    let old = Data(#"{"from":"in","to":"out"}"#.utf8)
    let direct = try JSONDecoder().decode(Cable.self, from: old)
    let encoder = JSONEncoder()
    encoder.outputFormatting = .sortedKeys
    let copied = try encoder.encode(direct)
    try check(copied == old && direct.gainDB == 0 && !direct.mute, "legacy cable round trip")
    var rig = GuitarRig(pedals: [Pedal(kind: .eq, on: false)])
    rig.links = rig.linear + [Cable(from: "in", to: "out", gainDB: 20 * log10(0.5))]
    try check(!rig.connect("in", "out"), "duplicate endpoints with different gains")
    var invalid = rig
    for bad in [-60.01, 12.01, Double.nan, Double.infinity] {
      invalid.links?[0].gainDB = bad
      try check(!invalid.valid, "invalid cable gain")
    }
    var muted = rig
    muted.links?[2].mute = true
    var silent = muted
    silent.links?[0].mute = true
    var score = Opus()
    score.bars = [Bar3(bpm: 120, endBPM: 120)]
    score.master.ratio = 1
    var track = Part3(name: "Parallel", instrument: 4)
    track.volume = 1
    track.sendA = 0
    track.rig = rig
    track.rigCues = [RigCue3(beat: 1, rig: muted), RigCue3(beat: 2, rig: silent)]
    let constant = [Float](repeating: 0.25, count: 88200)
    track.clips = [
      Clip3(name: "Test", audio: try wav(constant, constant), start: 0, duration: 2, fadeIn: 0)
    ]
    score.parts = [track]
    let restored = try Opus.read(encoder.encode(score))
    try check(restored.parts[0].rigCues == track.rigCues, "saved cable gain and mute")
    let mix = try Render3.render(restored)
    let one = Float(0.25) / sqrtf(2)
    try check(
      abs(mix.left[22049] - one * 1.5) < 1e-6 && abs(mix.left[22050] - one) < 1e-6
        && mix.left[44100...].allSatisfy { $0 == 0 },
      "sample-exact cable changes preserve the gain of unmuted paths")
    var rewired = GuitarRig(links: [Cable(from: "in", to: "out", gainDB: -3, mute: true)])
    let pedal = Pedal(kind: .eq)
    let original = rewired
    rewired.addPedal(pedal)
    rewired.removePedal(pedal.id)
    try check(rewired == original, "inserting and removing pedals keeps cable settings")
    print("Cable gain, mute, routing and scenes passed")
  }

  private static func checkRemix() throws {
    var score = Opus()
    score.bars = [Bar3(bpm: 120, endBPM: 120)]
    let end = sampleFrame(score.duration)
    func part(_ name: String, _ pcm: [Float]) throws -> Part3 {
      var p = Part3(name: name, instrument: 4)
      p.volume = 1
      p.sendA = 0
      p.clips = [
        Clip3(
          name: name, audio: try wav(pcm, pcm), start: 0, duration: 2, fadeIn: 0, fadeOut: 0)
      ]
      return p
    }
    var key = try part("Muted detector", [Float](repeating: 0.5, count: end))
    key.mute = true
    var first = try part("Ducked", [Float](repeating: 0.2, count: end))
    first.solo = true
    first.ducking = 1
    first.sidechain = key.id
    first.sendA = 1
    first.pan = -0.5
    var pcm = [Float](repeating: 0, count: end)
    pcm[end - 1] = 1.5
    var second = try part("Pulse", pcm)
    second.solo = true
    second.sendB = 1
    let excluded = try part("Not soloed", pcm)
    score.parts = [key, first, second, excluded]
    var ir = [Float](repeating: 0, count: 5000)
    ir[4096] = 0.5
    for i in 0...1 {
      score.impulses[i] = try wav(ir, ir)
      score.halls[i].mix = 1
      score.halls[i].predelay = 0
    }
    let fm = FileManager.default
    let root = fm.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
    try fm.createDirectory(at: root, withIntermediateDirectories: false)
    defer { try? fm.removeItem(at: root) }
    let dir = root.appending(path: "remix", directoryHint: .isDirectory)
    try check((try? Render3.remix(score, to: dir, tail: -1)) == nil, "invalid remix fails")
    let leftovers = try fm.contentsOfDirectory(atPath: root.path(percentEncoded: false))
    try check(leftovers.isEmpty, "failed remix leaves no files")
    let master = try Render3.remix(score, to: dir, tail: 0.25)
    let reference = try Render3.render(score, tail: 0.25)
    try check(master.left == reference.left && master.right == reference.right, "unchanged master")
    try check((try? Render3.remix(score, to: dir)) == nil, "refuse overwriting a remix")
    let files = try fm.contentsOfDirectory(atPath: dir.path(percentEncoded: false))
    let names = ["dry-01.wav", "dry-02.wav", "return-A.wav", "return-B.wav"]
    try check(
      Set(files) == Set(names + ["premaster.wav", "manifest.json"]),
      "only the audible parts, shared returns and reference are printed")
    let frames = end + 11025
    let json = try Data(contentsOf: dir.appending(path: "manifest.json"))
    let manifest = try JSONSerialization.jsonObject(with: json) as? [String: Any]
    let rows = manifest?["dry"] as? [[String: Any]]
    try check(
      manifest?["frames"] as? Int == frames && manifest?["rate"] as? Int == 44100
        && rows?.compactMap { $0["id"] as? String } == [first.id.uuidString, second.id.uuidString]
        && rows?.compactMap { $0["file"] as? String } == Array(names.prefix(2)),
      "manifest maps active UUIDs to their original indices")
    func samples(_ name: String) throws -> [Float] {
      let file = try Data(contentsOf: dir.appending(path: name))
      try check(
        file.count == 58 + frames * 8 && file[20] == 3 && file[22] == 2 && file[34] == 32,
        "aligned float stereo remix file")
      return file.withUnsafeBytes { raw in
        (0..<(frames * 2)).map { raw.loadUnaligned(fromByteOffset: 58 + $0 * 4, as: Float.self) }
      }
    }
    let stems = try names.map(samples)
    try check(
      stems[0][2000] < 0.04 && stems[0][2000] > stems[0][2001] && stems[1][(end - 1) * 2] == 1.5,
      "dry taps preserve sidechain, pan and floating-point headroom")
    try check(
      stems[2][end * 2] > 0 && abs(stems[3][(end + 4095) * 2] - 0.75) < 1e-6,
      "both wet returns preserve the tail")
    let pre = try samples("premaster.wav")
    var residual: Float = 0
    for i in pre.indices {
      residual = max(residual, abs(pre[i] - stems.reduce(Float(0)) { $0 + $1[i] }))
    }
    try check(residual < 0.00003, "stem sum below -90 dBFS residual")
    print("Remix passed", frames, "frames, peak residual", residual)
  }

  #if os(macOS)
    // This opt-in case loads only Apple's DLS synth and delay. It does not
    // enumerate or instantiate any third-party Audio Units.
    private static func appleInstrument() throws {
      var score = Opus()
      score.bars = [Bar3(bpm: 120, endBPM: 120)]
      score.master.ratio = 1
      var part = Part3(name: "Apple DLS", instrument: 0)
      part.auInstrument = AUSource3.dlsID
      part.volume = 1
      part.sendA = 0
      part.notes = [Tone3(pitch: 60, start: 0.5, duration: 1, velocity: 110)]
      // The inactive sample bank is deliberately undecodable. The selected
      // AU, not a second sampler in parallel, must supply this track's notes.
      part.zones = [Zone3(root: 60, maxVelocity: 127, audio: Data([0]))]
      var impulse = [Float](repeating: 0, count: 2205)
      impulse[713] = 0.12
      part.clips = [
        Clip3(
          name: "sync", audio: try wav(impulse, impulse), start: 0, duration: 0.05, fadeIn: 0,
          fadeOut: 0)
      ]
      score.parts = [part]
      let copy = try Opus.read(JSONEncoder().encode(score))
      try check(copy.parts[0].auInstrument == AUSource3.dlsID, "AU instrument project round trip")
      let direct = try Render3.render(copy)
      try check(abs(direct.left[713] - 0.12) < 0.0001, "clips retained on an AU instrument track")
      try check(
        rms(direct.left[2048...10500]) < 0.00001 && rms(direct.left[13000...22000]) > 0.0001,
        "AU instrument note scheduling")
      part.clips = []
      part.au = Plugins3.configuration(Plugins3.delayID, values: [0: 100, 1: 0.25, 2: 0, 3: 18000])
      part.pan = -1
      score.parts = [part]
      let delayed = try Render3.render(score)
      try check(
        rms(delayed.left[11025...20500]) < 0.00001 && rms(delayed.left[24000...34000]) > 0.0001
          && delayed.right.allSatisfy { $0 == 0 }, "AU source through effect and pan")
      score.parts[0].au = nil
      score.parts[0].notes = [Tone3(pitch: 60, start: 3.95, duration: 0.05, lag: 0.1)]
      let late = try Render3.render(score, tail: 0.25)
      try check(rms(late.left[88200...]) < 0.00001, "no new AU note in the tail")
      print("Apple DLS, synced clip, AU delay and pan passed", direct.lufs, delayed.lufs)
    }
  #endif

  private static func checkTail() throws {
    var score = Opus()
    score.bars = [Bar3(n: 3, bpm: 80, endBPM: 156)]
    score.master.ratio = 1
    let end = sampleFrame(score.duration)
    let count = end + 11025
    var audio = [Float](repeating: 0, count: count)
    audio[2048] = 0.1
    audio[end - 1] = 0.25
    audio[end] = 0.4
    audio[end + 2205] = 0.4
    var part = Part3(name: "Boundary", instrument: 4)
    part.volume = 1
    part.sendA = 0
    part.clips = [
      Clip3(
        name: "Long clip", audio: try wav(audio, audio), start: 0,
        duration: Double(count) / 44100, fadeIn: 0, fadeOut: 0.125)
    ]
    score.parts = [part]
    let dry = try Render3.render(score, tail: 0.25)
    try check(
      dry.left.count == count && dry.left[end - 1] == 0.25
        && dry.left[end...].allSatisfy { $0 == 0 },
      "tempo ramp, unchanged clip fade and no source beyond the score")
    var ir = [Float](repeating: 0, count: 5000)
    ir[4096] = 0.5
    score.impulses[0] = try wav(ir, ir)
    score.parts[0].sendA = 1
    score.halls[0].mix = 1
    score.halls[0].predelay = 0
    let normal = try Render3.render(score)
    let zero = try Render3.render(score, tail: 0)
    let originalWAV = try normal.wav(rate: 44100, bits: 24)
    let zeroWAV = try zero.wav(rate: 44100, bits: 24)
    try check(normal.left.count == end && originalWAV == zeroWAV, "zero tail compatibility")
    let wet = try Render3.render(score, tail: 0.25)
    let stem = try Render3.render(score, solo: part.id, tail: 0.25)
    try check(
      wet.left.count == count && wet.left == stem.left && wet.right == stem.right
        && abs(wet.left[end + 4095] - 0.125) < 1e-6 && abs(wet.right[end + 4096]) < 1e-6,
      "last-frame impulse rings through IR in mix and stem")
    for rate in [44100, 48000, 96000] {
      let data = try wet.wav(rate: rate, bits: 24)
      let frames = Int((Double(count) * Double(rate) / 44100).rounded())
      try check(data.count == 44 + frames * 6, "resampled tail length")
    }
    score.parts[0].sendA = 0
    score.parts[0].sendB = 1
    score.halls[1] = score.halls[0]
    let room = try Render3.render(score, tail: 0.25)
    try check(rms(room.left[end...]) > 0.0001, "algorithmic reverb B in the tail")
    var voice = Part3(name: "Release", instrument: 0)
    voice.sendA = 0
    let sample = [Float](repeating: 0.1, count: 44100)
    voice.sample = try wav(sample, sample)
    voice.notes = [
      Tone3(pitch: 60, start: 2.9, duration: 0.1),
      Tone3(pitch: 60, start: 2.95, duration: 0.05, lag: 0.25),
    ]
    score.parts = [voice]
    let release = try Render3.render(score, tail: 0.5)
    try check(
      release.left[end + 100] > 0 && release.left[(end + 9000)...].allSatisfy { $0 == 0 },
      "release active notes without starting delayed notes")
    for value in [-0.01, 12.01, Double.nan, Double.infinity] {
      try check((try? Render3.render(score, tail: value)) == nil, "invalid tail")
    }
    let maxFrames = try Render3.frameCount(duration: 888, tail: 12)
    try check(maxFrames == 44100 * 900, "inclusive tail and length limits")
    try check((try? Render3.frameCount(duration: 889, tail: 12)) == nil, "total length limit")
    print("Tail checks passed", end, count)
  }

  static func main() throws {
    #if os(macOS)
      if CommandLine.arguments.contains("--apple-au") { try appleInstrument() }
    #endif
    try checkCables()
    try checkRemix()
    try checkTail()
    var o = Opus()
    o.bars = [Bar3(bpm: 120, endBPM: 120)]
    var p = Part3(name: "one", instrument: 0)
    p.notes = [Tone3(pitch: 60, start: 0, duration: 1.0)]
    p.sendA = 0
    p.volume = 1
    o.parts = [p]
    o.master.ratio = 1
    let piano = try Render3.render(o)
    print("Piano", piano.lufs, piano.peakDB)
    try check(piano.lufs > -60 && piano.left.count == 88200 && piano.left == piano.right, "piano")
    for style in Tone3.styles {
      var scene = o
      scene.parts[0].instrument = 9
      scene.parts[0].notes[0].style = style
      scene.parts[0].notes[0].duration = 2
      let b = try Render3.render(scene)
      print("Articulation", style, b.lufs, b.peakDB, rms(b.left[25000...31000]))
      try check(b.lufs > -70, "style")
    }
    var sustained = o
    sustained.parts[0].point("sustain", Knot3(beat: 0, value: 1, shape: "hold"))
    sustained.parts[0].point("sustain", Knot3(beat: 2, value: 0))
    let sus = try Render3.render(sustained)
    try check(
      rms(sus.left[31000...37000]) > 0.001 && rms(piano.left[31000...37000]) == 0, "sustain")
    var bus = Part3(name: "audio", instrument: 4)
    bus.volume = 1
    var dry = [Float](repeating: 0, count: 88200)
    dry[0] = 0.25
    dry[2012] = 0.4
    bus.clips = [
      Clip3(name: "clip", audio: try wav(dry, dry), start: 0, duration: 2, fadeIn: 0, fadeOut: 0)
    ]
    bus.sendA = 1
    o.parts = [bus]
    o.halls[0].mix = 1
    o.halls[0].predelay = 0
    var l = [Float](repeating: 0, count: 12000)
    var r = l
    l[135] = 0.5
    r[4027] = 0.25
    l[10320] = -0.25
    o.impulses[0] = try wav(l, r)
    let wet = try Render3.render(o)
    print(
      "IR", wet.left[0], wet.left[135], wet.left[2147], wet.right[4027], wet.left[12332],
      wet.left[4027])
    try check(
      abs(wet.left[135] - 0.125) < 1e-6 && abs(wet.left[2147] - 0.2) < 1e-6
        && abs(wet.right[4027] - 0.0625) < 1e-6 && abs(wet.left[12332] + 0.1) < 1e-6
        && abs(wet.left[4027]) < 1e-6, "IR")
    o.impulses[0] = Data()
    o.parts[0].sendA = 0
    let direct = try Render3.render(o)
    try check(direct.left == dry, "direct")
    o.parts = [p]
    let tone = (0..<44100).map { Float(sin(2 * Double.pi * 1000 * Double($0) / 44100)) * 0.1 }
    let signal = Bounce3(left: tone, right: tone, lufs: -20, peakDB: -20)
    let loudness = try Meter3.integrated(tone, tone)
    let peak = try Meter3.truePeak(tone)
    try check(abs(loudness + 20) < 0.02 && abs(peak - 0.1) < 0.0001, "1 kHz meter")
    for rate in [44100, 48000, 96000] {
      for bits in [16, 24, 32] {
        let data = try signal.wav(rate: rate, bits: bits)
        try check(data.count == (bits == 32 ? 58 : 44) + rate * bits / 4, "WAV file size")
        let url = FileManager.default.temporaryDirectory.appending(
          path: UUID().uuidString + ".wav")
        try data.write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }
        let file = try AVAudioFile(forReading: url)
        let desc = file.fileFormat.streamDescription.pointee
        try check(
          file.length == rate && desc.mSampleRate == Double(rate) && desc.mChannelsPerFrame == 2
            && desc.mBitsPerChannel == bits, "WAV format")
        let samples = try decode(data)
        try check(abs(rms(samples[100...40000]) - 0.0707) < 0.002, "WAV audio")
      }
    }
    let softSample = try signal.wav(rate: 48000, bits: 16)
    let neg = [Float](repeating: -0.10, count: 44100)
    o.parts[0].zones = [
      Zone3(root: 60, maxVelocity: 80, audio: softSample),
      Zone3(root: 60, maxVelocity: 110, audio: try wav(neg, neg)),
    ]
    let hi = try Render3.render(o)
    try check(hi.left[100] < 0, "high layer")
    o.parts[0].notes[0].velocity = 62
    let lo = try Render3.render(o)
    try check(lo.left[100] > 0 && lo.left[120] < 0, "low layer")
    o.parts[0].point("pan", Knot3(beat: 0, value: -1))
    o.parts[0].point("pan", Knot3(beat: 1, value: 1))
    let pan = try Render3.render(o)
    try check(
      rms(pan.left[20...1000]) > rms(pan.right[20...1000])
        && rms(pan.left[21000...22000]) < rms(pan.right[21000...22000]), "pan")
    var key = bus
    key.mute = true
    key.clips[0].audio = try wav(neg, neg)
    o.parts = [p, key]
    o.parts[0].sidechain = key.id
    o.parts[0].ducking = 1
    let duck = try Render3.render(o, solo: p.id)
    try check(duck.lufs < piano.lufs - 5, "sidechain")
    print("Duck", duck.lufs)
    var eq = o
    eq.master.lowDB = 6
    eq.master.highDB = -8
    eq.master.midDB = 5
    eq.master.gainDB = 24
    eq.master.ceiling = -8
    let sat = try Render3.render(eq)
    try check(sat.peakDB <= -7.999 && sat.peakDB > -8.1, "limit")
    print("EQ limit", sat.lufs, sat.peakDB)
    for song in [Song.rock(), try Song.jade()] {
      let ref = Opus.from(song)
      let t = Date()
      let mix = try Render3.render(ref)
      print("Mix", song.title, mix.lufs, mix.peakDB, ref.duration, Date().timeIntervalSince(t))
      try check(mix.lufs > -50, "mix")
    }
    var band = Opus()
    band.bars = Array(repeating: Bar3(bpm: 100, endBPM: 100), count: 30)
    band.parts = []
    for t in [7, 8] {
      var recording = Part3(name: cn[t], instrument: t)
      recording.zones = Library3.zones(t)
      let notes = recording.zones.map(\.root)
      try check(notes.count == (t == 7 ? 16 : 9), "bank count")
      for i in notes.indices {
        recording.notes.append(
          Tone3(
            pitch: notes[i], start: Double(i) * (t == 7 ? 1.0 : 10.0) + (t == 7 ? 0 : 18),
            duration: t == 7 ? 0.85 : 9.0, velocity: 98))
      }
      recording.sendA = 0
      band.parts.append(recording)
    }
    let actual = try Render3.render(band)
    print("Recordings", actual.lufs, actual.peakDB)
    for i in 0..<9 {
      let pos = sampleFrame(Double(18 + 10 * i) * 0.6)
      for j in 1..<52 {
        let checkFrom = pos + j * 4410
        try check(rms(actual.left[checkFrom..<(checkFrom + 4410)]) > 0.009, "sustain dropped")
      }
    }
    try check(Library3.zones(1).isEmpty, "unsupported zone")
    try check((try? signal.wav(rate: 22050, bits: 16)) == nil, "invalid rate")
    try check((try? signal.wav(rate: 44100, bits: 8)) == nil, "invalid depth")
    print("Render and recording tests passed")
  }
}
