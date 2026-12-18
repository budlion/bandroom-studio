import CryptoKit
import Darwin
import Foundation

@main struct Loop3 {
  static func resident() -> Double {
    var info=mach_task_basic_info()
    let count=MemoryLayout<mach_task_basic_info>.size/MemoryLayout<integer_t>.size
    var size=mach_msg_type_number_t(count)
    let status=withUnsafeMutablePointer(to:&info) { value in
      value.withMemoryRebound(to:integer_t.self,capacity:count) { p in
        task_info(mach_task_self_,task_flavor_t(MACH_TASK_BASIC_INFO),p,&size)
      }
    }
    return status==KERN_SUCCESS ? Double(info.resident_size)/1048576 : -1
  }
  static func main() throws {
    let path=URL(fileURLWithPath:CommandLine.arguments[1])
    let bytes=try Data(contentsOf:path)
    var first=""
    for i in 1...16{
      let start=ProcessInfo.processInfo.systemUptime
      let hash=try autoreleasepool{()->String in
        let score=try Opus.read(bytes)
        let output=try Render3.render(score).wav(rate:48000,bits:24)
        return SHA256.hash(data:output).map{String(format:"%02x",$0)}.joined()
      }
      if i==1 {first=hash;print("SHA256",hash)}
      guard hash==first else{throw Failure.invalid}
      print(String(format:"Round %02d   time %.3f s   RSS after release %.2f MiB",i,ProcessInfo.processInfo.systemUptime-start,resident()))
      fflush(stdout)
    }
  }
}
