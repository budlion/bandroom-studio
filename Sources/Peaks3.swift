import AVFoundation
import Accelerate

/// Decoding happens off the UI thread. Retain at most 65,536 min/max pairs, even
/// for long stereo recordings. Bucket width is constant for the entire source.
struct Peaks3: Sendable {
  var lo = [Float](), hi = [Float]()
  var duration = 0.0
  static func read(_ data: Data) throws -> Peaks3 {
    guard !data.isEmpty, data.count <= 180 * 1024 * 1024 else { throw OpusError("录音大小超限") }
    let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try data.write(to: url)
    defer { try? FileManager.default.removeItem(at: url) }
    let file = try AVAudioFile(forReading: url)
    let format = file.processingFormat
    let hz = format.sampleRate
    let length = file.length
    guard (1000...384000).contains(hz), length > 0, Double(length) / hz <= 900.001,
      (1...2).contains(format.channelCount), format.commonFormat == .pcmFormatFloat32,
      !format.isInterleaved,
      let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 32768)
    else { throw OpusError("请使用 15 分钟内的单声道或立体声音频") }
    let stride = max(1, (Int(length) + 65535) / 65536)
    let size = (Int(length) + stride - 1) / stride
    var result = Peaks3(
      lo: Array(repeating: 0, count: size), hi: Array(repeating: 0, count: size),
      duration: Double(length) / hz)
    var current = 0
    while current < Int(length) {
      try Task.checkCancellation()
      try file.read(into: buffer, frameCount: AVAudioFrameCount(min(32768, Int(length) - current)))
      let count = Int(buffer.frameLength)
      guard count > 0, let pcm = buffer.floatChannelData else { break }
      var offset = 0
      while offset < count {
        let absolute = current + offset
        let i = absolute / stride
        let n = min(count - offset, stride - absolute % stride)
        guard i < size else { throw OpusError("录音帧数不一致") }
        for ch in 0..<Int(format.channelCount) {
          var minValue: Float = 0
          var maxValue: Float = 0
          vDSP_minv(pcm[ch] + offset, 1, &minValue, vDSP_Length(n))
          vDSP_maxv(pcm[ch] + offset, 1, &maxValue, vDSP_Length(n))
          guard minValue.isFinite, maxValue.isFinite else { throw OpusError("录音含无效采样") }
          result.lo[i] = min(result.lo[i], minValue)
          result.hi[i] = max(result.hi[i], maxValue)
        }
        offset += n
      }
      current += count
    }
    guard current > 0 else { throw OpusError("没有可用的采样") }
    return result
  }
}
