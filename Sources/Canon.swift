import Foundation

extension Song {
  /// Pachelbel's ground, with a four-bar delay between the bowed voices.
  /// Each eight-step cell spans two beats. The two-bar coda leaves room for the hall.
  static func canon() -> Song {
    var score = Song()
    score.title = "摇滚卡农"
    score.bpm = 96
    score.genre = .rock
    score.rig = .crunch
    for part in [9, 10, 11] { score.toggle(part) }
    let cycle = ["D · A", "Bm · F♯m", "G · D", "G · A"]
    score.chords = Array(repeating: cycle, count: 10).flatMap { $0 } + ["Dadd9", "D"]
    score.markers = [0, 4, 12, 16, 24, 28, 36, 40]
    score.sections = ["低音序奏", "弦乐轮奏", "流动", "乐队入场", "间奏", "华彩", "再现", "尾声"]
    score.hi = 3
    for (part, level) in [
      (0, 0.82), (1, 0.72), (2, 0.74), (3, 0.84), (9, 0.76), (10, 0.65), (11, 0.72),
    ] {
      score.volume[part] = level
    }
    score.tones = [
      0: [0.76, 0.48, 0.58, 0.43], 1: [0.74, 0.55, 0.59, 0.11],
      2: [0.74, 0.41, 0.43, 0.05], 3: [0.75, 0.51, 0.48, 0.21],
      9: [0.73, 0.42, 0.56, 0.46], 10: [0.73, 0.43, 0.52, 0.41], 11: [0.75, 0.43, 0.55, 0.34],
    ]

    let ground = [50, 45, 47, 42, 43, 38, 43, 45]
    let upper = [
      [57, 62, 66, 69], [57, 61, 64, 69], [59, 62, 66, 71], [57, 61, 66, 69],
      [55, 59, 62, 67], [54, 57, 62, 66], [55, 59, 62, 67], [57, 61, 64, 69],
    ]
    let first = [78, 76, 74, 73, 71, 69, 71, 73]
    let answer = [74, 73, 71, 69, 67, 66, 67, 64]
    let walk = [62, 66, 69, 67, 66, 62, 66, 64, 62, 59, 62, 69, 67, 71, 69, 67]
    let climb = [66, 62, 64, 73, 74, 78, 81, 69, 71, 67, 69, 66, 62, 74, 74, 73]
    let line = [
      78, 76, 78, 74, 78, 81, 79, 78, 76, 78, 76, 74, 73, 69, 71, 73,
      74, 73, 74, 78, 81, 83, 79, 78, 76, 79, 78, 76, 74, 73, 71, 69,
      67, 66, 67, 69, 71, 74, 73, 71, 69, 71, 69, 67, 66, 62, 64, 66,
      67, 66, 67, 71, 69, 67, 66, 64, 64, 66, 67, 69, 71, 73, 74, 76,
    ]
    let cascade = [
      74, 69, 78, 76, 74, 69, 78, 76, 73, 69, 76, 74, 73, 69, 76, 73,
      71, 66, 74, 73, 71, 66, 74, 71, 69, 66, 73, 71, 69, 66, 73, 69,
      67, 62, 71, 69, 67, 62, 71, 67, 66, 62, 69, 67, 66, 62, 69, 66,
      67, 71, 74, 79, 78, 76, 74, 71, 73, 76, 81, 79, 78, 76, 74, 73,
    ]
    let bass = [38, 33, 35, 30, 31, 38, 31, 33]
    let dynamic = [66, 71, 75, 81, 86, 92, 70, 102, 110, 70]

    // Deliberately repeatable bow and pick offsets, so MIDI and audio track one another.
    func play(_ t: Int, _ n: Int, _ s: Int, _ d: Int, _ v: Int, _ ms: Int = 0) {
      let touch = (s * 5 + n * 3 + t * 5) % 7
      score.events.append(
        Note(t: t, n: n, s: s, d: d, v: v + touch - 3, lag: Double(ms + touch) / 1000))
    }
    func phrase(_ t: Int, _ notes: [Int], _ start: Int, _ strength: Int, _ transpose: Int = 0) {
      let step = 64 / notes.count
      for (index, n) in notes.enumerated() {
        let i = index * step
        let accent = [6, -4, 0, -6, 1, -5, 0, -3][i % 8]
        let length = step >= 4 && (i == 56 || i == 24) ? step - 1 : step
        play(t, n + transpose, start + i, length, strength + accent, t == 1 ? 3 : (t == 9 ? 9 : 15))
      }
    }

    for r in 0..<10 {
      let base = r * 64
      let drive = [4, 5, 7, 8].contains(r)
      for j in 0..<8 {
        let s = base + j * 8
        let p = upper[j]
        let emph = j % 2 == 0 ? 4 : -3
        let cadence = r == 9 && j >= 6
        let dyn = dynamic[r] + emph - (cadence ? 13 : 0)
        // The cello steps forward in the exposed passages, bows shorter under the band.
        play(11, ground[j], s, drive ? 5 : 7, drive ? 59 : dyn + 2, 6)
        if r < 4 || r == 6 || r == 9 {
          let pattern =
            r == 0 ? [0, 1, 2, 3] : r == 1 ? [0, 2, 1, 2] : r == 6 ? [3, 2, 1, 0] : [0, 1, 2]
          for (k, index) in pattern.enumerated() {
            let loudness = r == 0 ? 6 : r == 2 || r == 3 ? -23 : -9
            let length = k == 0 ? 6 : k == 1 ? 4 : 2
            play(
              0, p[index], s + k * 2, length, dyn + loudness + [2, -6, 2, -7][k],
              4 + k * 2 + (cadence ? k * 18 : 0))
          }
        } else if r == 4 || r == 7 {
          for k in 0..<3 { play(0, p[k], s, 5, 58 + emph, 9 + k * 5) }
        }
        if drive {
          let sync = r == 5 || r == 8
          play(2, bass[j], s, sync ? 3 : 5, dyn - 1, 5)
          if sync { play(2, bass[j] + 7, s + 4, 2, dyn - 16, 7) }
          if j < 7 || r == 4 || r == 7 { play(2, bass[j], s + 6, 2, dyn - 13, 6) }
          // Two-note fifths leave the thirds to the bowed instruments.
          if r == 5 || r == 8 {
            let root = bass[j] + 12
            let strokes = r == 8 && j < 7 ? [0, 6] : [0]
            for at in strokes {
              let len = at == 6 ? 1 : j == 7 ? 5 : r == 8 ? 4 : 6
              let v = dyn - (at == 6 ? 18 : 0)
              play(1, root, s + at, len, v, 1)
              play(1, root + 7, s + at, len, v - 10, 8)
            }
          }
        }
      }

      switch r {
      case 1: phrase(9, first, base, 77)
      case 2:
        phrase(9, answer, base, 77)
        phrase(10, first, base, 66, -12)
      case 3:
        phrase(9, walk, base, 88)
        phrase(10, answer, base, 71)
      case 4:
        phrase(9, climb, base, 73)
        phrase(10, walk.map { $0 == 59 ? 62 : $0 }, base, 59, -12)
        phrase(1, first, base, 96, -12)
      case 5:
        phrase(9, line, base, 104)
        phrase(10, climb, base, 64, -12)
      case 6:
        phrase(10, first, base, 78, -12)
        // The last two bars answer the viola up an octave, then lead the band back in.
        for k in 0..<8 {
          play(9, [71, 74, 69, 78, 79, 78, 76, 73][k], base + 32 + k * 4, 4, 65 + k * 4, 10)
        }
      case 7:
        phrase(1, line, base, 106)
        phrase(9, answer, base, 72)
        phrase(10, first, base, 59, -12)
      case 8:
        phrase(9, cascade, base, 111)
        phrase(10, answer, base, 76)
      case 9:
        phrase(9, first, base, 71)
        phrase(10, answer, base, 62, -12)
      default: break
      }
      // Kick and snare release the downbeat of each cadence to a short tom fill.
      for b in 0..<4 {
        let down = base + 16 * b
        func hit(_ pos: Int, _ n: Int, _ v: Int) {
          play(3, n, down + pos, 1, v, n == 1 ? 12 : n == 0 ? 0 : 4)
        }
        if (r == 3 || r == 6) && b == 3 {
          hit(8, 7, 68)
          hit(11, 6, 73)
          hit(12, 1, 84)
          hit(14, 3, 89)
          hit(15, 7, 100)
        }
        guard drive else { continue }
        let level = dynamic[r]
        let fill = b == 3
        let crash = b == 0 || (r == 8 && b == 2)
        if crash { hit(0, 4, level - 10) }
        let kicks = [[0, 6, 8, 11], [0, 3, 8, 10], [0, 6, 8, 14], [0, 6, 8]][b]
        for k in kicks where r != 4 || k != 11 { hit(k, 0, level + (k % 8 == 0 ? 7 : -5)) }
        hit(4, 1, level + 2)
        if !fill { hit(12, 1, level + 5) }
        if b == 1 { hit(10, 1, 38) }
        for j in stride(from: 0, to: fill ? 12 : 16, by: 2) where !(j == 0 && crash) {
          let cymbal = j == 14 && b == 2 ? 5 : r >= 7 ? 8 : 2
          hit(j, cymbal, level - (j % 4 == 0 ? 26 : 44))
        }
        if fill {
          hit(12, 1, level)
          if r == 5 || r == 8 {
            hit(14, 7, level - 14)
          } else {
            hit(13, 6, level - 9)
            hit(14, 3, level - 3)
            hit(15, 7, level + 4)
          }
        }
      }
    }
    play(11, 38, 640, 24, 60, 15)
    play(10, 57, 640, 21, 54, 20)
    play(9, 74, 640, 20, 66, 17)
    for (i, n) in [38, 45, 54, 57, 62, 64, 69, 74].enumerated() {
      play(0, n, 640 + i, 16 - i, 60 - i, 6 + i * 8)
    }
    play(0, 66, 656, 10, 47, 33)
    play(0, 74, 658, 8, 42, 72)
    var solo = GuitarRig.crunch
    solo.pedals[3] = Pedal(kind: .delay, [0.226, 0.29, 0.105])
    solo.pedals[2] = Pedal(kind: .eq, [0.42, 0.59, 0.51])
    score.scenes = [
      RigScene(step: 0, name: "室内乐 · 清音", rig: GuitarRig.presets[4].2),
      RigScene(step: 256, name: "主题 · 英式过载", rig: .crunch),
      RigScene(step: 448, name: "华彩 · 短延迟", rig: solo),
      RigScene(step: 512, name: "合奏 · 过载", rig: .crunch),
      RigScene(step: 576, name: "尾声 · 清音", rig: GuitarRig.presets[4].2),
    ]
    return score
  }
}
