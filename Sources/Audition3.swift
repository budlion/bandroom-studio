import Foundation

struct Audition3 {
  struct Clip {
    let wav: Data
    let gain: Float
    let lufs, peak: Double
    let seconds: Double
    let blocked: String?
  }

  static func preflight(_ s: Opus, _ scope: Selection3) throws {
    guard s.parts.allSatisfy({ $0.au == nil && $0.auInstrument == nil }) else {
      throw OpusError(
        tr(
          "工程含 Audio Units。请在副本中移除插件再试听。",
          "This project uses Audio Units. Remove the plug-ins in a copy before auditioning."))
    }
    guard scope.auditionEnd - Double(scope.auditionStart) / 44100 <= 90 else {
      throw OpusError(
        tr(
          "含前后文的试听超过 90 秒，请缩短选区至 85 秒以内。",
          "The preview exceeds 90 seconds with context. Shorten the phrase to under 85 seconds."))
    }
    let solo = s.parts.contains(where: \.solo)
    for p in s.parts where scope.tracks.contains(p.id) {
      if p.mute || (solo && !p.solo) || (p.volume == 0 && (p.curves["volume"] ?? []).isEmpty) {
        let name = tr(p.name)
        throw OpusError(
          tr(
            "「\(name)」听不到。请取消勾选，或检查静音、独奏和音量。",
            "“\(name)” is inaudible. Deselect it or check mute, solo and volume."))
      }
    }
  }

  // Render all upstream history, then retain only a short context around the selected bars.
  static func render(_ source: Opus, _ ideas: [Candidate3], matchFiles: Bool = false) throws -> [Clip] {
    guard let scope = ideas.first?.selection, ideas.count <= 3,
      ideas.allSatisfy({ $0.selection == scope })
    else { throw Failure.invalid }
    try preflight(source, scope)
    return try compare([source] + ideas.map(\.score), from: Double(scope.auditionStart) / 44100,
      to: scope.auditionEnd, matchFiles: matchFiles)
  }

  /// Each version goes through the entire bus graph once. A shared time window preserves
  /// upstream effects, sidechain and automation even if playback starts mid-phrase.
  static func compare(_ scores: [Opus], from start: Double, to end: Double, matchFiles: Bool = false)
    throws -> [Clip]
  {
    guard (2...4).contains(scores.count), start.isFinite, end.isFinite, start >= 0,
      end <= 900, end > start, end - start <= 90, let source = scores.first,
      scores.allSatisfy({ $0.bars == source.bars && $0.parts.allSatisfy { $0.au == nil && $0.auInstrument == nil } })
    else {
      throw OpusError(tr("请选择节拍相同且不含 Audio Units 的工程，试听限 90 秒。",
        "Use the same timeline without Audio Units. Comparisons are limited to 90 seconds."))
    }
    let from = sampleFrame(start)
    let stop = sampleFrame(end)
    guard from < stop, end <= source.clock.duration + 3.00001 else { throw Failure.invalid }
    var clips = [Clip]()
    var windows = [Bounce3]()
    for s in scores {
      try Task.checkCancellation()
      let clock = s.clock
      let tail = min(3, max(0, end - clock.duration))
      let mix = try Render3.render(s, tail: tail)
      guard mix.left.count > from else { throw Failure.invalid }
      let range = from..<min(mix.left.count, stop)
      let l = Array(mix.left[range])
      let r = Array(mix.right[range])
      let lufs = try Meter3.integrated(l, r)
      let peak = 20 * log10(max(1e-8, Double(try max(Meter3.truePeak(l), Meter3.truePeak(r)))))
      let window = Bounce3(left: l, right: r, lufs: lufs, peakDB: peak)
      if matchFiles { windows.append(window) }
      let wav = try window.wav(rate: 44100, bits: 24)
      // Compare the actual PCM delivered to the user. The encoder uses deterministic dither.
      let blocked: String?
      if peak <= -100 {
        blocked = tr(
          "此版近乎无声，请检查音量和自动化。", "This take is silent or nearly silent. Check levels and automation.")
      } else if clips.first?.wav == wav {
        blocked = tr(
          "此版声音与原稿完全相同，请换一段或一个方向。",
          "This take sounds identical to the original. Try another phrase or direction.")
      } else {
        blocked = nil
      }
      clips.append(
        Clip(
          wav: wav, gain: 1, lufs: lufs, peak: peak,
          seconds: Double(range.count) / 44100, blocked: blocked))
    }
    let quietest = clips.map(\.lufs).filter { $0 > -70 }.min() ?? -160
    return try clips.enumerated().map { index, clip in
      let gain = Float(clip.lufs <= -70 ? 1 : pow(10.0, (quietest - clip.lufs) / 20))
      var wav = clip.wav
      if matchFiles && gain != 1 {
        let source = windows[index]
        let matched = Bounce3(
          left: source.left.map { $0 * gain }, right: source.right.map { $0 * gain },
          lufs: quietest, peakDB: source.peakDB + 20 * log10(Double(gain)))
        wav = try matched.wav(rate: 44100, bits: 24)
      }
      return Clip(
        wav: wav, gain: gain, lufs: clip.lufs, peak: clip.peak, seconds: clip.seconds,
        blocked: clip.blocked)
    }
  }
}
