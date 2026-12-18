import Foundation

@main struct ExchangeCheck {
  static func main() throws {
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
