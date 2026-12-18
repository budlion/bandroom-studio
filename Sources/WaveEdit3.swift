import AVFoundation
import Accelerate
import SwiftUI

/// Decoding happens off the UI thread. Retain at most 65,536 min/max pairs, even
/// for long stereo recordings. Bucket width is constant for the entire source.
private struct Peaks3: Sendable {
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

/// Clip-local time is seconds. Preserve real-time offsets across a tempo ramp.
enum Splice3 {
  static func slice(_ c: Clip3, from: Double, to: Double, at seconds: Double, clock: BeatClock3)
    throws -> Clip3
  {
    guard from >= 0, to <= c.duration + 1e-8, to - from >= 1.0 / 44100, c.offset + from < 900 else {
      throw OpusError("请先拖选一段有效波形")
    }
    guard seconds >= 0, seconds < clock.duration - 1.0 / 44100 else {
      throw OpusError("片段起点已超出工程，请增加小节")
    }
    var a = c
    a.id = UUID()
    a.offset += from
    a.duration = to - from
    a.start = clock.beat(seconds)
    a.fadeIn = min(a.duration / 2, from == 0 ? c.fadeIn : 0.003)
    a.fadeOut = min(a.duration / 2, to == c.duration ? c.fadeOut : 0.003)
    return a
  }
  static func remove(_ c: Clip3, _ a: Double, _ b: Double, _ clock: BeatClock3) throws -> [Clip3] {
    guard a >= 0, b >= a, b <= c.duration else { throw OpusError("选区超出片段") }
    let base = clock.seconds(c.start)
    var parts = [Clip3]()
    if a > 0 { parts.append(try slice(c, from: 0, to: a, at: base, clock: clock)) }
    if b < c.duration {
      parts.append(try slice(c, from: b, to: c.duration, at: base + a, clock: clock))
    }
    return parts
  }
}

struct WaveEdit3: View {
  let part: Part3, clock: BeatClock3, at: Double
  let apply: (Part3) -> Void
  @State private var selected: UUID?
  @State private var clipboard: Clip3?
  @State private var a = 0.0
  @State private var b = 1.0
  @State private var viewStart = 0.0
  @State private var viewEnd = 1.0
  @State private var peaks: Peaks3?
  @State private var message = ""
  @State private var player: Preview3?
  @State private var stopTask: Task<Void, Never>?
  @State private var errorText = ""
  private var current: Clip3? { part.clips.first { $0.id == selected } ?? part.clips.first }
  private var cursor: Double { clock.seconds(at) }
  private func sec(_ s: Double) -> String { String(format: "%.3f", s) }
  private func reset() {
    a = 0
    b = 1
    viewStart = 0
    viewEnd = 1
  }
  private func stop() {
    stopTask?.cancel()
    stopTask = nil
    player?.stop()
    player = nil
  }
  private func attempt(_ block: () throws -> Void) {
    stop()
    do { try block() } catch { errorText = error.localizedDescription }
  }
  private func replace(_ target: Clip3?, with clips: [Clip3]) throws {
    var p = part
    if let c = target {
      guard let i = p.clips.firstIndex(where: { $0.id == c.id }) else { throw OpusError("片段已变更") }
      p.clips.replaceSubrange(i...i, with: clips)
    } else {
      p.clips += clips
    }
    guard p.clips.count <= 512 else { throw OpusError("每轨最多 512 个片段") }
    selected = clips.first?.id
    reset()
    apply(p)
  }
  private func update(_ c: Clip3, _ change: (inout Clip3) -> Void) {
    guard let i = part.clips.firstIndex(where: { $0.id == c.id }) else { return }
    var p = part
    change(&p.clips[i])
    apply(p)
  }
  private func paste(_ end: Bool) {
    guard let copy = clipboard else { return }
    attempt {
      let pos = end ? (part.clips.map { clock.seconds($0.start) + $0.duration }.max() ?? 0) : cursor
      guard pos + copy.duration <= clock.duration + 1e-6 else { throw OpusError("片段超过工程末端，请先增加小节") }
      let c = try Splice3.slice(copy, from: 0, to: copy.duration, at: pos, clock: clock)
      try replace(nil, with: [c])
    }
  }
  private func preview(_ c: Clip3) {
    if player != nil {
      stop()
      return
    }
    attempt {
      let p = Preview3()
      let duration = (b - a) * c.duration
      player = p
      p.run(
        c.audio, from: c.offset + a * c.duration, length: duration, level: Float(min(1, c.gain))
      ) { err in
        if let err {
          errorText = err
          stop()
          return
        }
        stopTask = Task { @MainActor in
          try? await Task.sleep(nanoseconds: UInt64(min(duration, 900) * 1e9))
          if !Task.isCancelled { stop() }
        }
      }
    }
  }
  private func load(_ source: Clip3?) async {
    stop()
    reset()
    peaks = nil
    message = ""
    guard let c = source else { return }
    message = "正在读取波形…"
    let task = Task.detached(priority: .userInitiated) { try Peaks3.read(c.audio) }
    do {
      let result = try await withTaskCancellationHandler(
        operation: { try await task.value }, onCancel: { task.cancel() })
      guard !Task.isCancelled else { return }
      peaks = result
      message = c.offset + c.duration > result.duration + 0.002 ? "片段尾部超过素材长度" : ""
    } catch { if !Task.isCancelled { message = error.localizedDescription } }
  }
  var body: some View {
    VStack(alignment: .leading, spacing: 6) {
      ScrollView(.horizontal, showsIndicators: false) {
        HStack(spacing: 5) {
          ForEach(Array(part.clips.enumerated()), id: \.element.id) { i, c in
            pad(
              "\(i+1) · \(String(c.name.prefix(20)))　\(sec(c.start)) 拍",
              c.enabled ? "waveform" : "speaker.slash", current?.id == c.id, 29
            ) { selected = c.id }
          }
          if clipboard != nil {
            pad("贴至光标", "doc.on.clipboard", false, 29) { paste(false) }
            pad("接到轨尾", "plus", false, 29) { paste(true) }
          }
        }
      }
      if let c = current {
        HStack {
          Text(
            "\(sec(c.offset+a*c.duration)) – \(sec(c.offset+b*c.duration)) s　·　已选 \(sec((b-a)*c.duration)) s"
          )
          Spacer()
          Text(message.isEmpty ? "拖选波形 · 点按定位切口" : message).lineLimit(1)
        }.font(.system(size: 11, design: .monospaced)).foregroundStyle(gold)
        waveform(c)
        tools(c)
        controls(c)
      } else {
        Label("导入或录制音频后，可在此拖选、剪辑和拼接。", systemImage: "waveform.badge.plus")
          .font(.callout).foregroundStyle(gold).frame(maxWidth: .infinity, minHeight: 110)
      }
    }
    .padding(.vertical, 3)
    .task(id: current?.id) { await load(current) }
    .onDisappear { stop() }
    .alert(
      "片段编辑", isPresented: Binding(get: { !errorText.isEmpty }, set: { if !$0 { errorText = "" } })
    ) {
      Button("知道了") { errorText = "" }
    } message: {
      Text(errorText)
    }
  }
  private func tools(_ c: Clip3) -> some View {
    let left = a * c.duration
    let right = b * c.duration
    let base = clock.seconds(c.start)
    return ScrollView(.horizontal, showsIndicators: false) {
      HStack(spacing: 5) {
        pad(player == nil ? "试听选区" : "停止", player == nil ? "play.fill" : "stop.fill", player != nil)
        { preview(c) }
        pad("全选", "selection.pin.in.out") { reset() }
        pad("放大", "plus.magnifyingglass") {
          if b - a > 0.00005 {
            viewStart = a
            viewEnd = b
          }
        }
        pad("仅留选区", "crop") {
          attempt {
            let cut = try Splice3.slice(c, from: left, to: right, at: base + left, clock: clock)
            try replace(c, with: [cut])
          }
        }
        pad("切开", "scissors") {
          attempt {
            let split = a > 0 && a < 1 ? left : cursor - base
            guard split > 0, split < c.duration else { throw OpusError("点按波形内部或将光标移到片段中间") }
            try replace(c, with: Splice3.remove(c, split, split, clock))
          }
        }
        pad("剪去并合拢", "arrow.left.and.right") {
          attempt {
            guard right > left, right - left < c.duration else { throw OpusError("请拖选要剪掉的局部区间") }
            try replace(c, with: Splice3.remove(c, left, right, clock))
          }
        }
        pad("复制选区", "doc.on.doc") {
          attempt { clipboard = try Splice3.slice(c, from: left, to: right, at: 0, clock: clock) }
        }
        if clipboard != nil {
          pad("贴至光标", "doc.on.clipboard") { paste(false) }
          pad("接到轨尾", "plus") { paste(true) }
        }
        pad("移至光标", "arrow.right.to.line") {
          attempt {
            guard at >= 0, at < clock.length else { throw OpusError("光标已在工程末端") }
            update(c) { $0.start = at }
          }
        }
        pad(c.enabled ? "静音" : "启用", "speaker.slash", !c.enabled) {
          update(c) { $0.enabled.toggle() }
        }
        pad("移除片段", "trash") { attempt { try replace(c, with: []) } }
      }
    }
  }
  private func controls(_ c: Clip3) -> some View {
    ScrollView(.horizontal, showsIndicators: false) {
      HStack(spacing: 8) {
        forControl("增益", c, \.gain, 0...4)
        forControl("淡入 s", c, \.fadeIn, 0...max(0.01, c.fadeIn, c.duration))
        forControl("淡出 s", c, \.fadeOut, 0...max(0.01, c.fadeOut, c.duration))
      }
    }
  }
  private func forControl(
    _ title: String, _ c: Clip3, _ key: WritableKeyPath<Clip3, Double>, _ range: ClosedRange<Double>
  ) -> some View {
    WaveControl3(title: title, value: c[keyPath: key], range: range) { v in
      update(c) { $0[keyPath: key] = v }
    }
  }
  private func waveform(_ c: Clip3) -> some View {
    GeometryReader { geo in
      Canvas { context, size in
        let w = size.width
        let h = size.height
        let mid = h * 0.5
        guard w > 0, h > 0 else { return }
        func x(_ ratio: Double) -> Double { w * (ratio - viewStart) / (viewEnd - viewStart) }
        var grid = Path()
        grid.move(to: CGPoint(x: 0, y: mid))
        grid.addLine(to: CGPoint(x: w, y: mid))
        for k in 1..<10 {
          let xx = w * Double(k) / 10
          grid.move(to: CGPoint(x: xx, y: 0))
          grid.addLine(to: CGPoint(x: xx, y: h))
        }
        context.stroke(grid, with: .color(.white.opacity(0.12)), lineWidth: 0.8)
        if let data = peaks, data.duration > 0, !data.lo.isEmpty {
          var wave = Path()
          let columns = min(4096, max(1, Int(w)))
          func index(_ k: Int) -> Int {
            let t = viewStart + Double(k) / Double(columns) * (viewEnd - viewStart)
            return clip(
              Int((c.offset + c.duration * t) / data.duration * Double(data.lo.count)), 0,
              data.lo.count)
          }
          for k in 0..<columns {
            let l = index(k)
            let r = min(data.lo.count, max(l + 1, index(k + 1)))
            if l >= r { continue }
            let low = Double(data.lo[l..<r].min() ?? 0)
            let high = Double(data.hi[l..<r].max() ?? 0)
            let xx = w * Double(k) / Double(columns)
            wave.move(to: CGPoint(x: xx, y: mid - max(0.5, mid * high)))
            wave.addLine(to: CGPoint(x: xx, y: mid - min(-0.5, mid * low)))
          }
          context.stroke(wave, with: .color(c.enabled ? rgb(0x83cbb8) : .gray), lineWidth: 1)
        }
        let region = CGRect(x: x(a), y: 0, width: max(1, x(b) - x(a)), height: h)
        context.fill(Path(region), with: .color(gold.opacity(0.20)))
        context.stroke(Path(region), with: .color(gold), lineWidth: 1.6)
        var fade = Path()
        for i in 0...100 {
          let xx = w * Double(i) / 100
          let t = (viewStart + Double(i) / 100 * (viewEnd - viewStart)) * c.duration
          let level = min(
            1, c.fadeIn > 0 ? t / c.fadeIn : 1, c.fadeOut > 0 ? (c.duration - t) / c.fadeOut : 1)
          let point = CGPoint(x: xx, y: mid - (mid - 3) * level)
          if i == 0 { fade.move(to: point) } else { fade.addLine(to: point) }
        }
        context.stroke(fade, with: .color(.white.opacity(0.6)), lineWidth: 1)
        let playhead = x((cursor - clock.seconds(c.start)) / c.duration)
        context.fill(Path(CGRect(x: playhead, y: 0, width: 2, height: h)), with: .color(.orange))
      }
      .background(ink).contentShape(Rectangle()).clipped()
      .gesture(
        DragGesture(minimumDistance: 0).onChanged { g in
          let scale = (viewEnd - viewStart) / max(1, geo.size.width)
          let s = clip(viewStart + g.startLocation.x * scale, viewStart, viewEnd)
          let e = clip(viewStart + g.location.x * scale, viewStart, viewEnd)
          a = min(s, e)
          b = max(s, e)
        })
    }.frame(height: 104)
  }
}

/// Commit once at the end of a gesture, so dragging a gain fader is one undo step.
private struct WaveControl3: View {
  let title: String, value: Double, range: ClosedRange<Double>
  let commit: (Double) -> Void
  @State private var proposed: Double?
  var body: some View {
    HStack(spacing: 4) {
      Text("\(title) \(String(format:"%.3f",proposed ?? value))")
        .font(.system(size: 11, design: .monospaced)).foregroundStyle(gold)
      Slider(
        value: Binding(get: { proposed ?? value }, set: { proposed = $0 }), in: range,
        onEditingChanged: { moving in
          if !moving, let next = proposed {
            proposed = nil
            commit(next)
          }
        }
      ).frame(width: 128).tint(gold)
    }
  }
}
