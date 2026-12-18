import Foundation

@main struct ExchangeCheck {
  static func phrases() throws {
    var source = Opus()
    source.bars = [
      Bar3(n: 7, d: 8), Bar3(n: 3), Bar3(n: 3), Bar3(n: 3), Bar3(n: 7, d: 8),
    ]
    source.parts.append(Part3(name: "Strings", instrument: 9))
    source.parts[0].notes = [
      Tone3(pitch: 62, start: 3, duration: 1),
      Tone3(pitch: 61, start: 3.66, duration: 0.2, velocity: 71, style: "bend", bend: 1, lag: 0.1),
      Tone3(pitch: 62, start: 6, duration: 1),
      Tone3(pitch: 64, start: 6.5, duration: 1),
    ]
    source.parts[1].notes = [Tone3(pitch: 72, start: 4.10, duration: 1.1)]
    source.parts[0].point("expression", Knot3(beat: 4.5, value: 0.5))
    source.parts[0].clips = [Clip3(name: "Cue", audio: Data([1]), start: 8, duration: 2)]
    var score = source
    let changed = try score.editBars(tracks: [0, 1], firstBar: 1, count: 1, edit: .quantize(grid: 3))
    var expected = source
    expected.parts[0].notes[1].start = 3.5
    expected.parts[1].notes[0].start = 3.5 + 2.0 / 3
    precondition(changed == 2 && score == expected)
    let added = try score.editBars(tracks: [0, 1], firstBar: 1, count: 1,
      edit: .repeatBars(destination: 2, copies: 2))
    precondition(added == 4 && Set(score.parts.flatMap { $0.notes.map(\.id) }).count == 9)
    for i in [0, 1] {
      let original = expected.parts[i].notes[i == 0 ? 1 : 0]
      for (j, note) in score.parts[i].notes.suffix(2).enumerated() {
        var copy = original
        copy.id = note.id
        copy.start += Double(j + 1) * 3
        expected.parts[i].notes.append(copy)
      }
    }
    precondition(score == expected)
    _ = try score.checked()
    func reject(_ input: Opus, _ edit: PhraseEdit3) {
      var draft = input
      let result = try? draft.editBars(tracks: [0, 1], firstBar: 1, count: 1, edit: edit)
      precondition(result == nil && draft == input)
    }
    reject(source, .repeatBars(destination: 1, copies: 1))
    reject(source, .repeatBars(destination: 4, copies: 1))
    reject(source, .repeatBars(destination: 2, copies: Int.max))
    reject(source, .quantize(grid: 0))
    var collision = source
    collision.parts[1].notes.append(Tone3(pitch: 72, start: 4.04, duration: 0.04))
    reject(collision, .quantize(grid: 4))
    var occupied = source
    occupied.parts[1].notes.append(Tone3(pitch: 72, start: 10, duration: 1))
    reject(occupied, .repeatBars(destination: 2, copies: 2))
    var edge = source
    edge.parts[1].notes.append(Tone3(pitch: 70, start: 6.49, duration: 0.01))
    reject(edge, .quantize(grid: 4))
    print("OK · bar edits · mixed meters, boundaries, collisions and atomic repeats")
  }
  static func keys() throws {
    var score = Opus()
    score.bars = [Bar3(), Bar3(), Bar3(n: 7, d: 8), Bar3(n: 7, d: 8)]
    score.parts[0].notes = [Tone3(pitch: 61, start: 2, duration: 9)]
    let old = try JSONEncoder().encode(score)
    precondition(!String(decoding: old, as: UTF8.self).contains("keySignature"))
    let legacy = try Opus.read(old)
    precondition(legacy == score)
    score.bars[0].keySignature = KeySignature3(fifths: 2, mode: "major")
    score.bars[1].keySignature = KeySignature3(fifths: -5, mode: "minor")
    score.bars[3].keySignature = KeySignature3(fifths: 0, mode: "major")
    let midi = try Exchange3.midi(score)
    let xml = try Exchange3.xml(score)
    precondition(midi.range(of: Data([255, 89, 2, 251, 1])) != nil)
    precondition(String(decoding: xml, as: UTF8.self).contains("<fifths>-5</fifths><mode>minor</mode>"))
    for copy in try [Exchange3.readMIDI(midi), Exchange3.readXML(xml)] {
      precondition(copy.bars.map(\.keySignature) == score.bars.map(\.keySignature))
      precondition(copy.noteCount == 1 && copy.parts[0].notes[0].pitch == 61)
    }
    var invalid = midi
    let field = invalid.range(of: Data([255, 89, 2, 251, 1]))!.lowerBound
    invalid[field + 3] = 8
    precondition((try? Exchange3.readMIDI(invalid)) == nil)
    let bad = String(decoding: xml, as: UTF8.self)
      .replacingOccurrences(of: "<fifths>-5", with: "<fifths>-8")
    precondition((try? Exchange3.readXML(Data(bad.utf8))) == nil)
    score.bars[1].keySignature?.mode = "bad"
    precondition((try? score.checked()) == nil)
    print("OK · optional key signatures · old projects, MIDI FF 59, MusicXML and concert pitch")
  }
  static func tempoRamp() throws {
    var source = Opus()
    source.bars = [
      Bar3(), Bar3(n: 3, d: 4, label: "A"), Bar3(n: 5, d: 4, label: "B"), Bar3(n: 7, d: 8),
    ]
    source.parts[0].notes = [Tone3(pitch: 60, start: 6, duration: 2, lag: 0.02)]
    source.parts[0].point("expression", Knot3(beat: 7, value: 0.5))
    source.parts[0].clips = [Clip3(name: "Cue", audio: Data([1]), start: 8, duration: 2)]
    source.parts[0].rigCues = [RigCue3(beat: 9, rig: GuitarRig())]
    source.rooms = [RoomCue3(beat: 10, hall: source.halls[1])]
    var score = source
    try score.tempoRamp(firstBar: 1, count: 2, bpm: 120, endBPM: 80)
    var expected = source
    expected.bars[1].bpm = 120
    expected.bars[1].endBPM = 105
    expected.bars[2].bpm = 105
    expected.bars[2].endBPM = 80
    precondition(score == expected)
    _ = try score.checked()
    let clock = score.clock
    // The two bars must have the same elapsed time as a single 8-beat ramp.
    let reference = BeatClock3([Bar3(n: 8, bpm: 120, endBPM: 80)])
    for beat in stride(from: 0.0, through: 8, by: 0.125) {
      let seconds = clock.seconds(4 + beat)
      precondition(abs(seconds - clock.seconds(4) - reference.seconds(beat)) < 1e-9)
      precondition(abs(clock.beat(seconds) - (4 + beat)) < 1e-9)
    }
    for (start, count, a, b) in [
      (-1, 1, 120.0, 80.0), (0, 0, 120, 80), (3, 2, 120, 80), (1, Int.max, 120, 80),
      (0, 4, 19, 80), (0, 4, 120, 321), (0, 1, .nan, 80), (0, 1, 120, .infinity),
    ] {
      let result: Void? = try? score.tempoRamp(firstBar: start, count: count, bpm: a, endBPM: b)
      precondition(result == nil && score == expected)
    }
    // Exchange formats carry the tempo map, not the audio or FX graph.
    score.parts[0].clips = []
    for copy in try [
      Exchange3.readMIDI(Exchange3.midi(score)), Exchange3.readXML(Exchange3.xml(score)),
    ] {
      precondition(abs(copy.bars[1].endBPM - 105) < 0.01 && abs(copy.bars[2].bpm - 105) < 0.01)
      precondition(abs(copy.duration - score.duration) < 0.001)
    }
    try score.tempoRamp(firstBar: 2, count: 2, bpm: 20, endBPM: 320)
    precondition(abs(score.bars[2].endBPM - (20 + 300 * 5 / 8.5)) < 1e-9)
    precondition(score.bars[3].bpm == score.bars[2].endBPM && score.bars[3].endBPM == 320)
    try score.tempoRamp(firstBar: 3, count: 1, bpm: 72, endBPM: 72)
    precondition(score.bars[3].bpm == 72 && score.bars[3].endBPM == 72)
    print("OK · continuous tempo ramps · mixed meters, range checks and exchange")
  }
  static func main() throws {
    try phrases()
    try keys()
    try tempoRamp()
    var score = Opus()
    score.title = "清波 · <&'>"
    score.bars = [
      Bar3(n: 3, d: 4, bpm: 90, endBPM: 120, label: "A&B"), Bar3(n: 7, d: 8, bpm: 132, endBPM: 130),
    ]
    var guitar = Part3(name: "弦 <1>", instrument: 1)
    guitar.notes = (0...2).map { Tone3(pitch: 60 + $0, start: Double($0) / 3, duration: 1.0 / 3) }
    guitar.notes.append(Tone3(pitch: 48, start: 2, duration: 2, velocity: 66))
    guitar.notes.append(Tone3(pitch: 55, start: 2, duration: 2, velocity: 66))
    guitar.notes.append(Tone3(pitch: 58, start: 2, duration: 1, velocity: 66))
    guitar.curves["sustain"] = [
      Knot3(beat: 0, value: 0, shape: "hold"), Knot3(beat: 1, value: 1, shape: "hold"),
      Knot3(beat: 2, value: 0, shape: "hold"),
    ]
    var kit = Part3(name: "Drums", instrument: 3)
    kit.notes = drums.indices.map { Tone3(pitch: $0, start: Double($0) / 2, duration: 0.25) }
    // At the barline, a chord splits into voices of different lengths.
    guitar.notes.append(Tone3(pitch: 65, start: 2, duration: 2.5))
    score.parts = [guitar, kit]
    let mid = try Exchange3.midi(score)
    let xml = try Exchange3.xml(score)
    let a = try Exchange3.readMIDI(mid)
    let b = try Exchange3.readXML(xml)
    for input in [a, b] {
      precondition(input.title == score.title)
      precondition(input.parts.map(\.instrument) == [1, 3])
      precondition(input.parts.map(\.name) == score.parts.map(\.name))
      precondition(input.noteCount == score.noteCount)
      precondition(input.parts[1].notes.map(\.pitch) == Array(drums.indices))
      precondition(
        input.parts[0].notes.contains {
          $0.pitch == 48 && abs($0.duration - 2) < 1e-6 && $0.velocity == 66
        })
      precondition(abs(input.parts[0].notes[1].start - 1.0 / 3) < 1e-6)
      precondition(input.bars.count == 2 && input.bars[0].label == "A&B")
      precondition(input.bars[1].n == 7 && input.bars[1].d == 8)
      precondition(abs(input.bars[0].endBPM - 120) < 0.01 && abs(input.bars[1].bpm - 132) < 0.01)
    }
    precondition(a.parts[0].curves["sustain"] == guitar.curves["sustain"])
    precondition(String(decoding: xml, as: UTF8.self).contains("time-modification"))
    for i in 0..<mid.count { precondition((try? Exchange3.readMIDI(mid.prefix(i))) == nil) }
    let bad = "<!DOCTYPE score-partwise [<!ENTITY t 'abc'>]><score-partwise/>"
    precondition((try? Exchange3.readXML(Data(bad.utf8))) == nil)
    for mode in ["staff", "number", "tab"] {
      let page = try Notation3.html(score, mode: mode)
      let s = String(decoding: page, as: UTF8.self)
      precondition(s.contains("window.print()") && s.contains("&lt;&amp;") && s.contains("<svg"))
      precondition(!s.contains(score.title))
    }
    // Format 0, 96 PPQ, running status, channel 10 and a velocity-zero release.
    var type0 = Data("MThd".utf8)
    type0.append(contentsOf: [0, 0, 0, 6, 0, 0, 0, 1, 0, 96])
    type0.append(contentsOf: "MTrk".utf8)
    let chunk: [UInt8] = [
      0, 144, 60, 100, 0, 64, 90, 96, 60, 0, 0, 64, 0, 0, 153, 38, 110, 96, 38, 0, 0, 255, 47, 0,
    ]
    type0.append(contentsOf: [0, 0, 0, UInt8(chunk.count)] + chunk)
    let smf0 = try Exchange3.readMIDI(type0)
    precondition(
      smf0.parts.count == 2 && smf0.noteCount == 3 && smf0.parts[1].notes.first?.pitch == 1)
    print("OK · MIDI / MusicXML · \(score.noteCount) notes")
  }
}
