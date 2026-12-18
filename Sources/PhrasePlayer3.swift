import AVFoundation

protocol PhraseTransport3: AnyObject {
  func monitor(_ event: PhraseRecording3.Monitor)
  func play(_ buffer: AVAudioPCMBuffer, device: String, live: Bool,
    ready: @escaping (Result<UInt64, Error>) -> Void, finished: @escaping () -> Void)
  func stop()
}

/// One immutable buffer per pass. The count-in, backing and live monitor all
/// run on one engine. No AVAudioSession microphone category is required.
final class PhrasePlayer3: PhraseTransport3, @unchecked Sendable {
  private let queue = DispatchQueue(label: "studio.bandroom.phrase", qos: .userInitiated)
  private let lock = NSLock()
  private var cancelled = false
  private var engine: AVAudioEngine?
  private let mix = Mixer()
  private let patch = Song(rig: GuitarRig())
  private var stopped: Bool { lock.withLock { cancelled } }

  /// Render in context so earlier notes, sends, sidechains and master processing
  /// are heard once. Keep just the selected frames for playback and retries.
  static func render(_ score: Opus, timing: PhraseTiming3, countIn: Bool) throws -> AVAudioPCMBuffer {
    let bounce = try Render3.render(score)
    let span = timing.frames
    let lead = countIn ? timing.countFrames : 0
    let length = lead + span.count
    guard span.lowerBound >= 0, span.upperBound <= bounce.left.count,
      let format = AVAudioFormat(standardFormatWithSampleRate: 44100, channels: 2),
      let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(length)),
      let channels = buffer.floatChannelData else { throw Failure.invalid }
    buffer.frameLength = buffer.frameCapacity
    for (index, source) in [bounce.left, bounce.right].enumerated() {
      let target = channels[index]
      target.initialize(repeating: 0, count: lead)
      source.withUnsafeBufferPointer { samples in
        target.advanced(by: lead).update(from: samples.baseAddress!.advanced(by: span.lowerBound),
          count: span.count)
      }
    }
    if countIn {
      for pulse in 0..<timing.bar.n {
        let start = sampleFrame(Double(pulse) * timing.pulse)
        let frequency = pulse == 0 ? 1320.0 : 880.0
        for i in 0..<min(1600, lead - start) {
          let sample = Float(0.32 * exp(-Double(i) / 240) * sin(Double(i) * 2 * .pi * frequency / 44100))
          channels[0][start + i] = sample
          channels[1][start + i] = sample
        }
      }
    }
    return buffer
  }

  func monitor(_ event: PhraseRecording3.Monitor) {
    switch event {
    case .down(let note): mix.add(note, mix.now, rate * 900, patch, [])
    case .up(let id): mix.off(id)
    }
  }

  func play(_ buffer: AVAudioPCMBuffer, device: String, live: Bool,
    ready: @escaping (Result<UInt64, Error>) -> Void, finished: @escaping () -> Void) {
    queue.async { [self] in
      guard !self.stopped else { return }
      do {
        #if os(iOS)
          let session = AVAudioSession.sharedInstance()
          try session.setCategory(.playback)
          try session.setActive(true)
        #endif
        let engine = AVAudioEngine()
        self.engine = engine
        try AudioPort3.route(engine, to: device)
        if live {
          self.mix.setGuitar(self.patch)
          try Audio.attachSource(engine, self.mix)
        }
        let node = AVAudioPlayerNode()
        engine.attach(node)
        #if compiler(>=6.4)
          if #available(macOS 27, iOS 27, *) {
            try engine.connectNode(node, to: engine.mainMixerNode, format: buffer.format)
          } else {
            engine.connect(node, to: engine.mainMixerNode, format: buffer.format)
          }
        #else
          engine.connect(node, to: engine.mainMixerNode, format: buffer.format)
        #endif
        try engine.start()
        guard !self.stopped else { return }
        node.scheduleBuffer(buffer, completionCallbackType: .dataPlayedBack) { [weak self] _ in
          DispatchQueue.main.async {
            guard let self, !self.stopped else { return }
            finished()
          }
        }
        let start = mach_absolute_time() + AVAudioTime.hostTime(forSeconds: 0.15)
        let time = AVAudioTime(hostTime: start)
        #if compiler(>=6.4)
          if #available(macOS 27, iOS 27, *) {
            try node.playAudio(at: time)
          } else {
            node.play(at: time)
          }
        #else
          node.play(at: time)
        #endif
        DispatchQueue.main.async { if !self.stopped { ready(.success(start)) } }
      } catch {
        DispatchQueue.main.async { if !self.stopped { ready(.failure(error)) } }
      }
    }
  }

  func stop() {
    lock.withLock { cancelled = true }
    queue.async {
      self.engine?.stop()
      self.engine = nil
    }
  }
}
