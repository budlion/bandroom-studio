import AVFoundation

/// The driver may stall while opening a device. Never run it on the editor thread.
final class Preview3: NSObject, AVAudioPlayerDelegate, @unchecked Sendable {
  private let io = DispatchQueue(label: "studio.bandroom.audition", qos: .userInitiated)
  private var player: AVAudioPlayer?
  private let lock = NSLock()
  private var cancelled = false
  private var completion: ((Bool) -> Void)?
  private var live: Bool { lock.withLock { !cancelled } }
  func stop() {
    lock.withLock {
      cancelled = true
      completion = nil
    }
    io.async {
      self.player?.stop()
      self.player = nil
    }
  }
  func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
    DispatchQueue.main.async {
      let handler = self.lock.withLock { self.completion }
      handler?(flag)
    }
  }
  func run(
    _ data: Data, from start: Double = 0, length: Double = 1, level: Float = 0.7,
    device: String = "", finished: ((Bool) -> Void)? = nil, ready: @escaping (String?) -> Void
  ) {
    lock.withLock { if !cancelled { completion = finished } }
    io.async {
      do {
        let p = try AVAudioPlayer(data: data)
        #if os(macOS)
          if !device.isEmpty {
            p.currentDevice = device
            guard p.currentDevice == device else { throw OpusError("所选设备不可用，请在母带面板重新选择") }
          }
        #endif
        guard length >= 0.001, start >= 0, start < p.duration else { throw OpusError("请重新选择试听区间") }
        p.currentTime = start
        p.volume = level
        if finished != nil { p.delegate = self }
        guard self.live else { return }
        guard p.play() else { throw OpusError("音频输出未就绪") }
        self.player = p
        if finished == nil {
          self.io.asyncAfter(deadline: .now() + length) {
            self.player?.stop()
            self.player = nil
          }
        }
        DispatchQueue.main.async { if self.live { ready(nil) } }
      } catch { DispatchQueue.main.async { if self.live { ready(error.localizedDescription) } } }
    }
  }
}
