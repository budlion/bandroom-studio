// Optional macOS benchmark. This file is never linked into either app.
// xcrun swiftc -O Tests/WavePeakBench.swift -o /tmp/peak-test && /tmp/peak-test
import Accelerate
import Foundation
import Metal

guard let gpu = MTLCreateSystemDefaultDevice(), let queue = gpu.makeCommandQueue() else {
  print("SKIP: no Metal compute device available")
  exit(0)
}
let library = try gpu.makeLibrary(
  source: """
    #include <metal_stdlib>
    using namespace metal;
    kernel void peaks(device const float *source [[buffer(0)]],
                      device float2 *out [[buffer(1)]],
                      constant uint2 &dims [[buffer(2)]],
                      uint i [[thread_position_in_grid]]) {
        const uint first = i * dims.y;
        if (first >= dims.x) return;
        const uint stop = min(first + dims.y, dims.x);
        float lo = 0, hi = 0;
        for (uint n = first; n < stop; n++) {
            lo = min(lo, source[n]);
            hi = max(hi, source[n]);
        }
        out[i] = float2(lo, hi);
    }
    """, options: nil)
let pipeline = try gpu.makeComputePipelineState(function: library.makeFunction(name: "peaks")!)
typealias Pair = SIMD2<Float>
func time(_ f: () -> Void) -> Double {
  let start = DispatchTime.now().uptimeNanoseconds
  f()
  return Double(DispatchTime.now().uptimeNanoseconds - start) / 1e6
}

func compare(_ count: Int) {
  let step = max(1, (count + 65535) / 65536)
  let buckets = (count + step - 1) / step
  let bytes = count * MemoryLayout<Float>.stride
  let samples = UnsafeMutablePointer<Float>.allocate(capacity: count)
  let reference = UnsafeMutablePointer<Pair>.allocate(capacity: buckets)
  let cpu = UnsafeMutablePointer<Pair>.allocate(capacity: buckets)
  defer {
    samples.deallocate()
    reference.deallocate()
    cpu.deallocate()
  }
  var seed: UInt32 = 23
  for i in 0..<count {
    seed = seed &* 1_664_525 &+ 1_013_904_223
    samples[i] = Float(Int32(bitPattern: seed)) / 2_147_483_648
  }
  guard let input = gpu.makeBuffer(length: bytes, options: .storageModeShared),
    let output = gpu.makeBuffer(
      length: buckets * MemoryLayout<Pair>.stride, options: .storageModeShared)
  else { fatalError("Cannot allocate shared buffers") }
  let deviceResult = output.contents().bindMemory(to: Pair.self, capacity: buckets)
  let scalar = {
    for i in 0..<buckets {
      let start = i * step
      var low: Float = 0
      var high: Float = 0
      for j in start..<min(start + step, count) {
        low = min(low, samples[j])
        high = max(high, samples[j])
      }
      reference[i] = Pair(low, high)
    }
  }
  let vector = {
    for i in 0..<buckets {
      let start = i * step
      let n = vDSP_Length(min(step, count - start))
      var low: Float = 0
      var high: Float = 0
      vDSP_minv(samples + start, 1, &low, n)
      vDSP_maxv(samples + start, 1, &high, n)
      cpu[i] = Pair(min(low, 0), max(high, 0))
    }
  }
  func metal(copy: Bool) {
    if copy { memcpy(input.contents(), samples, bytes) }
    var dims = SIMD2<UInt32>(UInt32(count), UInt32(step))
    let command = queue.makeCommandBuffer()!
    let encoder = command.makeComputeCommandEncoder()!
    encoder.setComputePipelineState(pipeline)
    encoder.setBuffer(input, offset: 0, index: 0)
    encoder.setBuffer(output, offset: 0, index: 1)
    encoder.setBytes(&dims, length: MemoryLayout.size(ofValue: dims), index: 2)
    let threads = min(128, pipeline.maxTotalThreadsPerThreadgroup)
    encoder.dispatchThreadgroups(
      MTLSize(width: (buckets + threads - 1) / threads, height: 1, depth: 1),
      threadsPerThreadgroup: MTLSize(width: threads, height: 1, depth: 1))
    encoder.endEncoding()
    command.commit()
    command.waitUntilCompleted()
    precondition(command.status == .completed)
  }
  let methods: [() -> Void] = [scalar, vector, { metal(copy: true) }, { metal(copy: false) }]
  var times = methods.map { _ in [Double]() }
  for round in 0...9 {
    for j in methods.indices {
      let k = (j + round) % methods.count
      let elapsed = time(methods[k])
      if round > 0 { times[k].append(elapsed) }
      if k >= 2 {
        for i in 0..<buckets { precondition(deviceResult[i] == reference[i]) }
      } else if k == 1 {
        for i in 0..<buckets { precondition(cpu[i] == reference[i]) }
      }
    }
  }
  let measurements = times.map { String(format: "%.5f", $0.sorted()[4]) }
  print(([String(count), String(buckets)] + measurements).joined(separator: ","))
}
print(
  "#", gpu.name, "median of nine warm runs, milliseconds, finite mono samples, exact output checked"
)
print("samples,buckets,scalar_ms,vdsp_ms,metal_copy_ms,metal_resident_ms")
for count in [256, 1024, 44100, 2_646_000, 7_938_000] { compare(count) }
