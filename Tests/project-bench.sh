#!/bin/bash
# Run from the repository root. CSV on stdout. macOS only.
# Uses no physical devices, network, user preferences or existing recordings.
set -euo pipefail
d=$(mktemp -d "${TMPDIR:-/tmp}/bandroom-profile.XXXXXXXX")
printf 'Temporary fixture directory %s\n' "$d" >&2
trap 'rm -rf -- "$d"' EXIT
export HOME="$d/home" TMPDIR="$d/tmp/" CFFIXED_USER_HOME="$d/home" MACOSX_DEPLOYMENT_TARGET=14.0
mkdir -p "$HOME/Library/Preferences" "$TMPDIR"
python3 - "$d" <<'PY'
import sys, math, wave, struct
from pathlib import Path
folder=Path(sys.argv[1])
def lines(name,a,b):
 s=Path("Sources/"+name+".swift").read_text()
 left=s.index(a)
 return s[left:s.index(b,left)]
# Use unchanged implementation bodies, including the private peak reader.
body = 'import Foundation\nimport AVFoundation\nimport CryptoKit\nimport Accelerate\n'
body += lines('WaveEdit3','private struct Peaks3:', '/// Clip-local')
body += lines('Desk3','final class Vault3', 'struct BarLoop3')
body += 'extension Opus {\n' + lines('Production3','  func data3(', '  func differences(') + '}\n'
body += lines('Production3','enum Files3 {','  static func deliver(') + '}\n'
(folder/'Profile.swift').write_text(body)
with wave.open(str(folder/'Tone.wav'),'wb') as w:
 w.setparams((1,2,44100,0,'NONE','none'))
 s=b''.join(struct.pack('<h',int(9500*math.sin(math.tau*294*n/44100))) for n in range(44100))
 for _ in range(180):w.writeframesraw(s)
PY
cat >> "$d/Profile.swift" <<'SWIFT'
@main struct Profile {
  static func measured<T>(_ run: () throws -> T) rethrows -> (Double, T) {
    let a = DispatchTime.now().uptimeNanoseconds
    let out = try run()
    return (Double(DispatchTime.now().uptimeNanoseconds - a) / 1_000_000, out)
  }
  static func main() throws {
    let path = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
    let data = try Data(contentsOf: path.appendingPathComponent("Tone.wav"))
    print("fixture,trial,media_bytes,json_bytes,encode_ms,atomic_write_ms,validated_open_ms,save_and_rotate_ms,wave_read_ms,render_and_wav_ms")
    for count in [0, 1, 4] {
      let vault = Vault3(path.appendingPathComponent("project-\(count)"))
      var song = Opus()
      song.bars = Array(repeating: Bar3(), count: count == 0 ? 8 : 72)
      song.parts[0].notes = [Tone3(pitch: 62, start: 0, duration: 1)]
      for i in 0..<count {
        let clip = Clip3(name: "Test", audio: data, start: 0, duration: 180, gain: 0.15)
        song.parts.append(Part3(name: "Audio \(i)", instrument: 4, clips: [clip]))
      }
      try vault.store(song)
      for trial in 0...5 {
        try autoreleasepool {
          let prior = song.title
          song.title = "Take \(trial)"
          let (encode, bytes) = try measured { try song.data3() }
          let (write, _) = try measured {
            try bytes.write(to: path.appendingPathComponent("write.json"), options: .atomic)
          }
          let (load, saved) = measured { vault.load() }
          precondition(saved?.0.title == prior)
          let (save, _) = try measured { try vault.store(song) }
          let previous = try Opus.read(Files3.read(vault.backup))
          precondition(previous.title == prior && vault.load()?.0 == song)
          var wave = "", render = ""
          if count == 1 {
            let (readTime, peaks) = try measured { try Peaks3.read(data) }
            precondition(peaks.lo.count == 65066 && peaks.lo.min()! < -0.28 && peaks.hi.max()! > 0.28)
            wave = String(readTime)
          }
          if trial <= 3 {
            let (elapsed, pcm) = try measured { try Render3.render(song).wav(rate: 44100, bits: 16) }
            precondition(pcm.count == Int(song.duration * 44100) * 4 + 44)
            render = String(elapsed)
          }
          print(["clips-\(count)", String(trial), String(data.count * count), String(bytes.count),
            String(encode), String(write), String(load), String(save), wave, render].joined(separator: ","))
          fflush(stdout)
        }
      }
    }
  }
}
SWIFT
cp Art/Ensemble.{dat,json} Art/Jade.json Art/{Erhu,Zheng}*.wav "$d/"
engine=(Sources/{Song,Routing,Guitar,Hall,Catalog,Arrangements,Audio,HallDSP,Ensemble,Opus,Master3,Render3,Library3,Plugins3,AUSource3}.swift)
xcrun swiftc -swift-version 5 -O -whole-module-optimization -module-cache-path "$d/cache" "${engine[@]}" "$d/Profile.swift" -o "$d/profile"
cd "$d"
./profile
