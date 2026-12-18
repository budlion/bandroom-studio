import AVFoundation
import SwiftUI

@main struct Check {
  // PLAY-01: a compact two-row piano and a landscape guzheng, in either UI language.
  @MainActor private static func checkPlaySurface() {
    let phone = StageLayout3(width: 667, height: 318)
    precondition(phone.shortStage && PianoWindow3.autoSplit(width: 940, short: true))
    precondition(!PianoWindow3.autoSplit(width: 940, short: false))
    let notes = PianoWindow3.notes(octave: 5, window: 2, large: true)
    let surface = PlayingArea3(height: 206, split: true, compact: true)
    let zones = keys(notes, 633, surface.playable, true)
    let whites = zones.filter { !black($0.n) }
    let blacks = zones.filter { black($0.n) }
    precondition(whites.count == 16 && whites.filter { $0.n == 72 }.count == 2)
    for key in whites {
      precondition(key.rect.width >= 44)
      for hints in [false, true] {
        let band = PlayingArea3.labelBand(key.rect, hints: hints)
        precondition(band.name.height > 12 && key.rect.contains(band.name))
        precondition(band.name.maxY + band.hint < key.rect.maxY)
        precondition(!blacks.contains { $0.rect.intersects(band.name) })
        let point = CGPoint(x: band.name.midX, y: band.name.midY)
        precondition(zones.last(where: { $0.rect.contains(point) })?.n == key.n)
      }
    }
    precondition(PlayingArea3(height: 244, split: false, compact: true).playable == 244)
    precondition(PlayingArea3(height: 359, split: true, compact: false).art == 0)
    precondition(PlayingArea3(height: 400, split: true, compact: false).art == 32)
    precondition(PlayingArea3(height: 400, split: false, compact: false).art == 56)
    for width: CGFloat in [1715, 1716, 1800, 1913, 1914, 2520] {
      let dials = PianoWindow3.fitsDials(width: width, large: false, pinned: false)
      let remaining = width - (dials ? 198 : 0)
      let manual = PianoWindow3.notes(octave: 5, window: 2, large: false, width: remaining)
      precondition(manual.count == (width >= 1716 ? 88 : 48))
      precondition(PianoWindow3.fitsDials(width: width, large: false, pinned: true))
    }
    var contacts = SurfaceContacts3()
    let center = CGPoint(x: 100, y: 30)
    let stage = Studio(restore: false)
    for id in [1, 2, 3, -1, -4096] { stage.held[id] = Note(t: 0, n: 72, s: -1, d: 1) }
    for id in 1...3 { precondition(contacts.move(id, to: center, began: true) == center) }
    precondition(contacts.end(1))
    stage.release(1)
    precondition(stage.held[2]?.n == 72 && stage.held[3]?.n == 72)
    for id in contacts.cancel() { stage.release(id) }
    precondition(Set(stage.held.keys) == [-1, -4096], "rotation must preserve keyboard and MIDI")
    precondition(contacts.move(2, to: .zero, began: false) == nil && !contacts.end(2))
    precondition(contacts.move(2, to: .zero, began: true) == .zero)
    stage.releaseAll()
    print("PLAY-01 layout, shared notes, finger cancellation and MIDI isolation passed")
  }

  // Optional window-server check. Measure the native input view, not just the drawing canvas.
  @MainActor private static func checkStageFrames() throws {
    _ = NSApplication.shared
    let domain = "studio.play." + UUID().uuidString
    guard let prefs = UserDefaults(suiteName: domain) else { throw Failure.invalid }
    defer { prefs.removePersistentDomain(forName: domain) }
    let stage = Studio(restore: false)
    stage.full = true
    stage.producing = false
    func surface(_ view: NSView) -> CGSize? {
      if view is Surface.InputView { return view.bounds.size }
      for child in view.subviews {
        if let size = surface(child) { return size }
      }
      return nil
    }
    let cases = [(0, 320, 570, false), (0, 667, 318, false), (7, 844, 390, false),
      (7, 667, 318, true), (0, 1800, 900, false), (0, 1800, 900, true)]
    for (track, width, height, option) in cases {
      stage.select(track, 0)
      prefs.set(option, forKey: "bandroom.strings.focus")
      prefs.set(option, forKey: "bandroom.piano.pinDials")
      let size = CGSize(width: width, height: height)
      let root = Rack(s: stage).frame(width: size.width, height: size.height).defaultAppStorage(prefs)
      let view = NSHostingView(rootView: root)
      let window = NSWindow(contentRect: CGRect(origin: .zero, size: size), styleMask: .borderless,
        backing: .buffered, defer: false)
      window.contentView = view
      view.layoutSubtreeIfNeeded()
      RunLoop.current.run(until: Date().addingTimeInterval(0.2))
      view.layoutSubtreeIfNeeded()
      guard let actual = surface(view) else { throw Failure.invalid }
      precondition(actual.height >= (track == 7 ? 220 : 200))
      if width == 1800 { precondition((actual.width >= PianoWindow3.manualWidth) != option) }
      print("PLAY-01", track, size, "focus / pinned", option, "surface", actual)
      guard let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { throw Failure.invalid }
      view.cacheDisplay(in: view.bounds, to: bitmap)
      guard let png = bitmap.representation(using: .png, properties: [:]) else { throw Failure.invalid }
      try png.write(to: URL(fileURLWithPath: "Play-\(track)-\(width)-\(option).png"))
    }
  }

  @MainActor static func main() throws {
    if CommandLine.arguments.contains("--test-server") {
      guard let socketDir = ProcessInfo.processInfo.environment["BANDROOM_SOCKET_DIR"] else {
        throw Failure.invalid
      }
      _ = NSApplication.shared
      let s = Studio(restore: false)
      try LiveControl.shared.start(s)
      defer { LiveControl.shared.stop() }
      let end = Date().addingTimeInterval(20)
      while Date() < end && !FileManager.default.fileExists(atPath: socketDir + "/stop") {
        RunLoop.current.run(until: Date().addingTimeInterval(0.05))
      }
      return
    }
    checkPlaySurface()
    if CommandLine.arguments.contains("--play-layout") { try checkStageFrames(); return }
    try checkStrudelMix()
    if CommandLine.arguments.contains("--strudel-audition") { return }
    let a = Song.demo(true)
    let score = try String(contentsOfFile: "Stars.csv", encoding: .utf8)
    let rows = score.split(whereSeparator: \.isNewline).map(String.init)
    let events = a.events.map { "\($0.t),\($0.n),\($0.s),\($0.d)" }
    precondition(!events.isEmpty && events == rows && Set(a.events.map(\.t)).count == 10)
    let json = try JSONEncoder().encode(a)
    let b = try Song.read(json)
    let wav = try b.wav()
    let mid = b.midi()
    precondition(wav.count == 2_646_044 && mid[11] == 14)
    let seq = AVAudioSequencer()
    try seq.load(from: mid, options: [])
    print("MIDI", seq.tracks.count, "WAV", wav.count)
    for (ext, d) in [("wav", wav), ("mid", mid), ("json", json)] {
      try d.write(to: URL(fileURLWithPath: "Starlight." + ext))
    }
    var song = Song()
    song.toggle(21)
    song.volume[21] = 0.5
    precondition(song.volume.count == cn.count)
    song.toggle(21)
    precondition(song.volume.count == 5)
    song.events = [Note(t: 4, n: 0, s: 0, d: 64)]
    song.splice(1, 1, 0)
    precondition(song.events.last?.sourceOffset == 5)
    song = Song()
    for i in 0..<500 {
      song.splice(0, i % 2, 1 - i % 2)
      precondition(song.bars == 4 + 1 - i % 2)
    }
    song.events = [
      Note(t: 0, n: 60, s: 0, d: 4), Note(t: 0, n: 64, s: 8, d: 4), Note(t: 0, n: 67, s: 16, d: 8),
    ]
    let audio = try song.wav()
    var voice = Song()
    voice.voice = audio
    voice.events = [Note(t: 4, n: 0, s: 0, d: 64)]
    let roundTrip = try Song.read(JSONEncoder().encode(voice))
    let recording = try roundTrip.wav()
    precondition(roundTrip.voice == audio && recording.dropFirst(44).contains { $0 != 0 })
    for length in [1, 7, 128] {
      var project = Song()
      project.splice(0, 4, length)
      project.events = [Note(t: 0, n: 60, s: length * 16 - 1, d: 1)]
      let read = try Song.read(JSONEncoder().encode(project))
      precondition(read.bars == length)
      project.events[0].d = 2
      precondition((try? Song.read(JSONEncoder().encode(project))) == nil)
    }
    let samples = try decode(audio, hz: 16000)
    let notes = melody(samples, 0, song.step, 64)
    print("YIN", notes.map { $0.n })
    precondition(notes.map { $0.n } == [60, 64, 67])
    song.mute[0] = true
    let mute = try song.wav()
    let stem = try song.wav(0)
    precondition(mute.dropFirst(44).allSatisfy { $0 == 0 } && stem != mute)
    for start in [21, 24, 36, 48, 60, 61] {
      for split in [true, false] {
        for width in [350, 540, 750, 1024] {
          let k = keys(Array(start..<start + 48), CGFloat(width), 300, split)
          precondition(Set(k.map(\.n)).count == 48)
        }
      }
    }
    for t in 5...21 {
      song.toggle(t)
      song.events.append(Note(t: t, n: low[t], s: t, d: 4))
    }
    let all = try Song.read(JSONEncoder().encode(song))
    _ = try all.wav()
    print("PASS", all.tracks.count)
    for track in cn.indices where track != 4 {
      let keyboard = PerformanceKeys(track: track)
      var available = Set<Int>()
      for octave in keyboard.lower...keyboard.upper {
        for index in PerformanceKeys.letters.indices {
          for shift in [true, false] {
            if let note = keyboard.note(index: index, shift: shift, octave: octave) {
              available.insert(note)
            }
          }
        }
      }
      precondition(
        available == Set(low[track]...high[track]),
        "Keyboard range mismatch for track " + String(track))
    }
    print("All keyboard ranges passed", cn.count - 1)
    let rig = GuitarRig.parallel
    var invalid = rig
    precondition(!invalid.connect(rig.pedals[1].id.uuidString, rig.pedals[0].id.uuidString))
    var patch = Song.rock()
    patch.rig = rig
    patch.splice(2, 14, 0)
    let parallel = try patch.wav(1)
    patch.rig.serial()
    let series = try patch.wav(1)
    precondition(parallel != series)
    patch.scenes = [RigScene(step: 16, name: "Mix", rig: rig)]
    let switched = try patch.wav(1)
    precondition(
      switched.prefix(44 + rate * 4) == series.prefix(44 + rate * 4) && switched != series)
    patch.automation = false
    let single = try patch.wav(1)
    precondition(single == series)
    print("Serial, parallel, cycle rejection, exact sample boundary and bypass passed")
    let js = try String(contentsOfFile: "example.js", encoding: .utf8)
    let scripted = try ScoreScript.run(js, on: Song(), abc: false)
    precondition(scripted.events.count == 114 && scripted.bars == 4)
    let abc = try ScoreScript.run(
      "X:1\nT:Test\nL:1/8\nM:4/4\nK:D\nD2 F2 A2 d2|c2 B2 A4|", on: scripted, abc: true)
    precondition(abc.title == "Test" && abc.events.count == 7 && abc.bars == 2)
    for bad in [
      "throw Error('stop')", "band.note(0,150,0,4)", "band.routing([[0,1],[1,0]])",
      "song.events[0].d=0", "band.bars(129)",
    ] {
      precondition((try? ScoreScript.run(bad, on: scripted, abc: false)) == nil)
    }
    let graph = try ScoreScript.run(
      "band.rig(8).pedal('amp',[0.2,0.7,0.6]).pedal('chorus',[0.1,0.3,0.2]).routing([['in',0],['in',1],[1,'out'],[0,'out']]).scene(2,3,'Parallel')",
      on: scripted, abc: false)
    precondition(graph.scenes.first?.step == 19 && graph.rig.valid)
    let blend = try ScoreScript.run(
      "band.routing([['in','out',-7.5,true]]).scene(1,0,'Quiet')", on: scripted, abc: false)
    let wire = Cable(from: "in", to: "out", gainDB: -7.5, mute: true)
    precondition(blend.rig.links == [wire] && blend.scenes.first?.rig.links == [wire])
    precondition((try? ScoreScript.run("while (true) {}", on: scripted, abc: false)) == nil)
    print("Script, timeout and graph tests passed")
    let jade = try Song.jade()
    precondition(jade.events.count == 1049 && jade.halls.count == 8 && jade.stereo)
    let hallSong = try ScoreScript.run(
      """
      band.bars(2).note(0,60,0,16).note(0,64,16,12)
          .room(1).send(0,0.54).pan(0,-0.2).space(1,"A")
          .room(4,{mix:0.76}).space(2,"B")
      """, on: Song(), abc: false)
    var fixed = hallSong
    fixed.halls.removeLast()
    let wet = try hallSong.wav()
    let same = try fixed.wav()
    precondition(
      wet[22] == 2 && wet != same && wet.prefix(44 + 44100 * 10) == same.prefix(44 + 44100 * 10))
    fixed.reverb.enabled = false
    let dry = try fixed.wav()
    precondition(dry != same)
    fixed.halls = []
    let bypassed = try fixed.wav()
    precondition(dry == bypassed)
    fixed = hallSong
    fixed.splice(1, 0, 1, copy: true)
    precondition(fixed.halls.map(\.bar) == [0, 1, 2])
    fixed.splice(1, 1, 0)
    precondition(fixed.halls == hallSong.halls)
    for bad in [
      "band.send(0,1.1)", "band.pan(0,-2)", "band.space(3,'X')", "song.halls[0].hall.decay=2",
      "song.halls[1].bar=0",
    ] {
      precondition((try? ScoreScript.run(bad, on: hallSong, abc: false)) == nil)
    }
    print("Stereo, master bypass, room transition boundary, splice and validation passed")
    if CommandLine.arguments.contains("--callback") || CommandLine.arguments.contains("--preview") {
      // Exercise the production node and mixer through the system audio graph without using a speaker.
      for score in [Song.canon(), jade] {
        let engine = AVAudioEngine()
        let format = AVAudioFormat(standardFormatWithSampleRate: 44100, channels: 2)!
        try engine.enableManualRenderingMode(.offline, format: format, maximumFrameCount: 512)
        let mix = Mixer()
        try Audio.attachSource(engine, mix)
        try engine.start()
        let output = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 512)!
        var sidePeak: Float = 0
        let frames = sampleFrame(Double(score.bars * 16) * score.step)
        let events = score.events.map { (sampleFrame(Double($0.s) * score.step + $0.lag), $0) }
          .sorted { $0.0 < $1.0 }
        mix.sequence(score, origin: 0, first: 0)
        var next = 0
        var callbacks = 0
        var active = 0
        var peak: Float = 0
        while mix.now < frames {
          mix.prime()
          let previous = mix.now
          let size = min(512, frames - previous)
          while next < events.count && events[next].0 < previous + size {
            let (at, e) = events[next]
            mix.add(
              e, at, sampleFrame(Double(e.d) * score.step), score, [], Float(score.volume[e.t]))
            next += 1
          }
          let status = try engine.renderOffline(AVAudioFrameCount(size), to: output)
          precondition(
            status == .success && output.frameLength == size && mix.now == previous + size)
          let samples = UnsafeBufferPointer(start: output.floatChannelData![0], count: size)
          precondition(samples.allSatisfy { $0.isFinite && abs($0) <= 1.0 })
          let other = UnsafeBufferPointer(start: output.floatChannelData![1], count: size)
          for i in 0..<size {
            precondition(other[i].isFinite && abs(other[i]) <= 1)
            sidePeak = max(sidePeak, abs(samples[i] - other[i]))
          }
          let top = samples.reduce(Float(0)) { max($0, abs($1)) }
          if top > 0.00001 { active += 1 }
          peak = max(peak, top)
          callbacks += 1
        }
        engine.stop()
        precondition(next == score.events.count && active > 8900 && peak > 0.2)
        precondition(score.stereo ? sidePeak > 0.01 : sidePeak < 0.0001)
        print("AVAudioEngine manual render OK", mix.now, callbacks, active, peak, sidePeak)
      }
    }
    if CommandLine.arguments.contains("--preview") {
      _ = NSApplication.shared
      let studio = Studio(restore: false)
      try studio.install(.demo())
      studio.snapshot()
      studio.song.bpm = 127
      studio.select(2, 8)
      try studio.install(.classical())
      studio.snapshot()
      studio.song.bpm = 93
      studio.switchGenre(.rock)
      precondition(studio.track == 2 && studio.bar == 8 && studio.song.bpm == 127 && studio.dirty)
      studio.undo()
      precondition(studio.song.bpm == 120)
      studio.switchGenre(.classical)
      precondition(studio.song.bpm == 93 && studio.dirty)
      studio.undo()
      precondition(studio.song.bpm == 88)
      print("Rock and classical workspace and undo isolation passed")
      try studio.install(.demo())
      Thread.sleep(forTimeInterval: 0.6)
      do {
        try studio.audio.start()
        print(studio.audio.silent ? "Silent fallback" : "Core Audio OK")
      } catch { print(error.localizedDescription) }
      try studio.install(Song())
      studio.song.bpm = 210
      studio.start(true)
      RunLoop.current.run(until: Date().addingTimeInterval(1.4))
      studio.hit(1, 60)
      RunLoop.current.run(until: Date().addingTimeInterval(0.2))
      studio.release(1)
      studio.stop()
      precondition(studio.song.events.count == 1 && studio.song.events[0].d > 1)
      studio.undo()
      precondition(studio.song.events.isEmpty)
      print("Transport and note capture passed")
      try studio.install(.demo())
      studio.silent = false
      let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
      func capture<V: View>(_ v: V, _ size: NSSize, _ file: String) throws {
        let view = NSHostingView(
          rootView: v.frame(width: size.width, height: size.height).preferredColorScheme(.dark))
        let win = NSWindow(
          contentRect: NSRect(origin: .zero, size: size), styleMask: [.borderless],
          backing: .buffered, defer: false)
        win.contentView = view
        view.layoutSubtreeIfNeeded()
        RunLoop.current.run(until: Date().addingTimeInterval(0.45))
        let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds)!
        view.cacheDisplay(in: view.bounds, to: bitmap)
        try bitmap.representation(using: .png, properties: [:])!.write(
          to: root.appendingPathComponent(file + ".png"))
      }
      try studio.install(jade)
      try capture(ReverbPanel(s: studio), NSSize(width: 825, height: 930), "Reverb")
      studio.select(7, 0)
      try capture(Rack(s: studio), NSSize(width: 1440, height: 1010), "Jade")
      try studio.install(.rock())
      studio.song.rig = .parallel
      try capture(Blueprint(s: studio), NSSize(width: 1150, height: 690), "Blueprint")
      try studio.install(.canon())
      try capture(ScenePanel(s: studio), NSSize(width: 840, height: 680), "Scenes")
      try capture(InstrumentLibrary(s: studio), NSSize(width: 530, height: 665), "Library")
      try capture(ScriptPanel(s: studio), NSSize(width: 770, height: 640), "Script")
      for i in 0...6 {
        try studio.install(i == 1 ? .classical() : i == 2 ? .canon() : .rock())
        studio.track = [1, 0, 9, 1, 1, 3, 0][i]
        if i == 2 {
          studio.page = 1
          studio.select(9, 0)
          studio.zoom = 1.13
        }
        studio.full = i == 3
        studio.fold = i == 4
        studio.mode = i == 6 ? 1 : 0
        let size = NSSize(
          width: [1380, 1380, 1440, 1280, 410, 1220, 1220][i],
          height: [1040, 1040, 1080, 720, 915, 915, 915][i])
        let view = NSHostingView(
          rootView: Rack(s: studio).frame(width: size.width, height: size.height))
        let win = NSWindow(
          contentRect: NSRect(origin: .zero, size: size), styleMask: [.borderless],
          backing: .buffered, defer: false)
        win.contentView = view
        view.layoutSubtreeIfNeeded()
        RunLoop.current.run(until: Date().addingTimeInterval(0.3))
        if i == 2 {
          studio.select(9, 28)
          RunLoop.current.run(until: Date().addingTimeInterval(0.4))
        }
        let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds)!
        view.cacheDisplay(in: view.bounds, to: bitmap)
        try bitmap.representation(using: .png, properties: [:])!.write(
          to: URL(fileURLWithPath: "preview\(i).png"))
      }
    }
  }

  // AUD-01: compare a cross-bar import against a direct render, including the lead-in.
  @MainActor private static func checkStrudelMix() throws {
    var song = Opus()
    song.bars = Array(repeating: Bar3(n: 3, bpm: 220, endBPM: 220), count: 3)
    try song.tempoRamp(firstBar: 1, count: 2, bpm: 180, endBPM: 260)
    song.parts[0].notes = [Tone3(pitch: 56, start: 2.5, duration: 2)]
    song.parts[0].point("sendA", Knot3(beat: 3, value: 0.7))
    let desk = Desk3(vault: nil)
    desk.install(song)
    let rev = desk.revision, depth = desk.undo.count
    let code = Strudel3.example
    let take = try StrudelTake3.build(code, in: song, revision: rev, bar: 1, cycles: 1)
    let solo = take.audio
    let pair = try take.compare()
    let start = sampleFrame(song.clock.seconds(3)), end = sampleFrame(song.clock.seconds(7))
    let bounce = try Render3.render(take.project)
    let expected = try Bounce3(left: Array(bounce.left[start..<end]), right: Array(bounce.right[start..<end]),
      lufs: bounce.lufs, peakDB: bounce.peakDB).wav(rate: 44100, bits: 24)
    precondition(pair.original.blocked == nil && pair.mix.blocked == nil)
    precondition(pair.clip(.original)?.wav != expected && pair.clip(.mix)?.wav == expected)
    precondition(pair.clip(.newTracks) == nil && take.audio == solo && solo != expected)
    precondition(pair.original.seconds == Double(end - start) / 44100 && pair.mix.seconds == pair.original.seconds)
    let matched = [pair.original, pair.mix].map { $0.lufs + 20 * log10(Double($0.gain)) }
    precondition(abs(matched[0] - matched[1]) < 0.01)
    precondition(desk.revision == rev && desk.score == song && desk.undo.count == depth)
    for (text, bar, cycles) in [(code + " ", 1, 1), (code, 0, 1), (code, 1, 2)] {
      precondition((try? take.install(on: desk, text: text, bar: bar, cycles: cycles)) == nil)
    }
    try take.install(on: desk, text: code, bar: 1, cycles: 1)
    precondition(desk.score == take.project && desk.focus == take.project.parts[take.firstPart].id)
    desk.history(false)
    precondition(desk.score == song && desk.undo.count == depth && desk.revision != rev)
    precondition((try? take.install(on: desk, text: code, bar: 1, cycles: 1)) == nil)
    precondition(desk.score == song && desk.undo.count == depth)
    song.parts[0].mute = true
    let quiet = try StrudelTake3.build(code, in: song, revision: UUID(), bar: 1, cycles: 1)
    let silent = try quiet.compare()
    precondition(silent.original.blocked != nil && silent.mix.blocked == nil && quiet.audio == solo)
    song.parts[0].auInstrument = "unavailable"
    let plugin = try StrudelTake3.build(code, in: song, revision: UUID(), bar: 1, cycles: 1)
    precondition(plugin.audio == solo && (try? plugin.compare()) == nil)
    print("AUD-01 Strudel solo, mix, matched range, stale import, undo, silence and AU isolation passed")
  }
}
