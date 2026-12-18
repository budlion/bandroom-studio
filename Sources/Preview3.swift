import AVFoundation

/// The driver may stall while opening a device. Never run it on the editor thread.
final class Preview3: @unchecked Sendable {
  private let io = DispatchQueue(label: "studio.bandroom.audition", qos: .userInitiated)
  private var player: AVAudioPlayer?
  private let lock = NSLock()
  private var cancelled = false
  private var live: Bool { lock.withLock { !cancelled } }
  func stop() {
    lock.withLock { cancelled = true }
    io.async {
      self.player?.stop()
      self.player = nil
    }
  }
  func run(
    _ data: Data, from start: Double = 0, length: Double = 1, level: Float = 0.7,
    ready: @escaping (String?) -> Void
  ) {
    io.async {
      do {
        let p = try AVAudioPlayer(data: data)
        guard length >= 0.001, start >= 0, start < p.duration else { throw OpusError("请重新选择试听区间") }
        p.currentTime = start
        p.volume = level
        guard self.live else { return }
        guard p.play() else { throw OpusError("音频输出未就绪") }
        self.player = p
        self.io.asyncAfter(deadline: .now() + length) {
          self.player?.stop()
          self.player = nil
        }
        DispatchQueue.main.async { if self.live { ready(nil) } }
      } catch { DispatchQueue.main.async { if self.live { ready(error.localizedDescription) } } }
    }
  }
}
