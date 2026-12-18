import AVFoundation

struct BarLoop3: Equatable {
  let first, count: Int
  // Playback caches are stereo 16-bit PCM at the engine rate, with a 44-byte header.
  func slice(_ data: Data, clock: BeatClock3) throws -> Data {
    guard first >= 0, count > 0, first < clock.bars.count,
      count <= clock.bars.count - first, data.count >= 44,
      data.prefix(4) == Data("RIFF".utf8), data[36..<40] == Data("data".utf8)
    else { throw Failure.invalid }
    let lo = sampleFrame(clock.times[first]) * 4
    let hi = sampleFrame(clock.times[first + count]) * 4
    guard hi > lo, hi + 44 <= data.count else { throw Failure.invalid }
    var file = Data(data.prefix(44))
    for (offset, length) in [(4, hi - lo + 36), (40, hi - lo)] {
      var size = UInt32(length).littleEndian
      withUnsafeBytes(of: &size) { file.replaceSubrange(offset..<(offset + 4), with: $0) }
    }
    file.append(data[(44 + lo)..<(44 + hi)])
    return file
  }
}

final class Playback3: @unchecked Sendable {
  private let queue = DispatchQueue(label: "studio.bandroom.player", qos: .userInitiated)
  private var player: AVAudioPlayer?
  func stop() {
    queue.async {
      self.player?.stop()
      self.player = nil
    }
  }
  func play(
    _ data: Data, from start: Double, clock: BeatClock3, device: String, loop: BarLoop3?,
    callback: @escaping (Double?, String?) -> Void
  ) {
    queue.async {
      do {
        #if os(iOS)
          let a = AVAudioSession.sharedInstance()
          try a.setCategory(.playback, mode: .default)
          try a.setActive(true)
        #endif
        let audio = try loop?.slice(data, clock: clock) ?? data
        let p = try AVAudioPlayer(data: audio)
        #if os(macOS)
          if !device.isEmpty {
            _ = try AudioPort3.resolve(device, outputs: true)
            p.currentDevice = device
            guard p.currentDevice == device else { throw OpusError("所选设备不可用，请在母带面板重新选择") }
          }
        #endif
        let origin = loop.map { clock.times[$0.first] } ?? 0
        if loop != nil { p.numberOfLoops = -1 }
        else { p.currentTime = clock.seconds(start) }
        self.player = p
        guard p.play() else { throw OpusError("系统音频输出不可用，可导出 WAV 试听") }
        self.check(p, clock, origin, callback)
      } catch { DispatchQueue.main.async { callback(nil, error.localizedDescription) } }
    }
  }
  private func check(
    _ p: AVAudioPlayer, _ clock: BeatClock3, _ origin: Double, _ callback: @escaping (Double?, String?) -> Void
  ) {
    queue.asyncAfter(deadline: .now() + 0.075) {
      guard self.player === p else { return }
      if p.isPlaying {
        let q = clock.beat(origin + p.currentTime)
        DispatchQueue.main.async { callback(q, nil) }
        self.check(p, clock, origin, callback)
      } else {
        self.player = nil
        DispatchQueue.main.async { callback(nil, nil) }
      }
    }
  }
}
