import AVFoundation
import Combine

/// The sheet owns the session. Rendering, monitoring, retrying and discarding
/// have no access to Desk3.install. Only insert() can change the project.
final class PhraseSession3: ObservableObject {
  @Published private(set) var recording: PhraseRecording3?
  @Published private(set) var take: PhraseTake3?
  @Published private(set) var auditioned: UUID?
  @Published private(set) var active = false
  @Published private(set) var reviewing = false
  @Published private(set) var pressed = Set<Int>()
  @Published var message = ""

  private let makePlayer: () -> PhraseTransport3
  private var player: PhraseTransport3?
  private var render: Task<Void, Never>?
  private var backing: (revision: UUID, first: Int, audio: AVAudioPCMBuffer)?
  private var expectedEnd: UInt64?
  private var timeout: DispatchWorkItem?
  private var token = UUID()

  init(makePlayer: @escaping () -> PhraseTransport3 = { PhrasePlayer3() }) {
    self.makePlayer = makePlayer
  }

  func start(_ selection: PhraseSelection3, desk: Desk3, instrument: Int, preview: Bool = false) {
    guard !active else { return }
    do {
      try selection.validate(desk)
      let timing = try selection.timing()
      let candidate = preview ? take : nil
      guard !preview || candidate != nil else { return }
      let score = candidate?.score ?? selection.score
      let output = desk.device
      active = true
      message = tr("正在准备伴奏…", "Preparing backing…")
      let id = token
      let cached = !preview && backing?.revision == selection.revision && backing?.first == timing.first
        ? backing?.audio : nil
      render = Task.detached(priority: .userInitiated) { [weak self] in
        let result = Result {
          try cached ?? PhrasePlayer3.render(score, timing: timing, countIn: !preview)
        }
        DispatchQueue.main.async { [weak self] in
          guard let self, self.token == id else { return }
          do {
            try self.play(result.get(), selection: selection, instrument: instrument,
              output: output, candidate: candidate)
          } catch { self.fail(error) }
        }
      }
    } catch { message = displayStatus(error.localizedDescription) }
  }

  private func play(_ buffer: AVAudioPCMBuffer, selection: PhraseSelection3, instrument: Int,
    output: String, candidate: PhraseTake3?) {
    let id = token
    let live = candidate == nil
    if live { backing = (selection.revision, selection.first, buffer) }
    let player = makePlayer()
    self.player = player
    watchdog(8)
    player.play(buffer, device: output, live: live) { [weak self, weak player] result in
      guard let self, self.token == id else { return }
      do {
        let start = try result.get()
        let seconds = Double(buffer.frameLength) / 44100
        self.watchdog(seconds + 3)
        self.expectedEnd = start + AVAudioTime.hostTime(forSeconds: seconds)
        self.reviewing = !live
        self.message = ""
        if live {
          self.recording = try PhraseRecording3(selection: selection, instrument: instrument,
            playbackStart: start) { [weak player] in player?.monitor($0) }
        }
      } catch { self.fail(error) }
    } finished: { [weak self] in
      guard let self, self.token == id else { return }
      guard let end = self.expectedEnd, mach_absolute_time() >= end else {
        self.fail(OpusError(tr("播放中断，请重试。", "Playback interrupted. Try again.")))
        return
      }
      if let candidate { self.auditioned = candidate.id }
      self.stop(at: self.recording?.end ?? end)
    }
  }

  private func watchdog(_ seconds: Double) {
    timeout?.cancel()
    let id = token
    let item = DispatchWorkItem { [weak self] in
      if self?.token == id {
        self?.fail(OpusError(tr("音频输出无响应，请检查输出设备。", "Audio output stalled. Check the device.")))
      }
    }
    timeout = item
    DispatchQueue.main.asyncAfter(deadline: .now() + seconds, execute: item)
  }

  private func fail(_ error: Error) {
    cancel()
    message = displayStatus(error.localizedDescription)
  }

  func midi(_ stamp: UInt64, _ kind: Int, _ channel: Int, _ a: Int, _ b: Int) {
    guard let recording else { return }
    recording.midi(stamp, kind, channel, a, b)
    pressed = recording.pressed
  }

  func touch(_ finger: Int, _ pitch: Int?) {
    guard let recording else { return }
    recording.touch(finger, pitch: pitch, at: mach_absolute_time())
    if pressed != recording.pressed { pressed = recording.pressed }
  }

  func stop(at stamp: UInt64 = mach_absolute_time()) {
    let pass = recording
    cancel()
    guard let pass, stamp >= pass.origin else { return }
    do {
      take = try pass.finish(at: stamp)
      auditioned = nil
    } catch { message = displayStatus(error.localizedDescription) }
  }

  func cancel() {
    token = UUID()
    timeout?.cancel()
    timeout = nil
    render?.cancel()
    render = nil
    player?.stop()
    player = nil
    expectedEnd = nil
    active = false
    recording = nil
    reviewing = false
    pressed = []
    message = ""
  }

  func discard() {
    cancel()
    take = nil
    auditioned = nil
  }

  func insert(into desk: Desk3) -> Bool {
    guard !active, let take else { return false }
    do {
      try desk.insertPhrase(take, auditioned: auditioned)
      discard()
      return true
    } catch {
      message = displayStatus(error.localizedDescription)
      return false
    }
  }
}
