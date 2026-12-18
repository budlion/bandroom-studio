import SwiftUI

typealias Finger = (Int, CGPoint?) -> Void
#if os(macOS)
  struct Surface: NSViewRepresentable {
    let action: Finger
    func makeNSView(context: Context) -> InputView { InputView() }
    func updateNSView(_ v: InputView, context: Context) { v.action = action }
    final class InputView: NSView {
      var action: Finger?
      override var isFlipped: Bool { true }
      override func mouseDown(with e: NSEvent) {
        action?(1, convert(e.locationInWindow, from: nil))
      }
      override func mouseDragged(with e: NSEvent) { mouseDown(with: e) }
      override func mouseUp(with e: NSEvent) { action?(1, nil) }
    }
  }
#else
  struct Surface: UIViewRepresentable {
    let action: Finger
    func makeUIView(context: Context) -> InputView {
      let v = InputView()
      v.isMultipleTouchEnabled = true
      return v
    }
    func updateUIView(_ v: InputView, context: Context) { v.action = action }
    final class InputView: UIView {
      var action: Finger?
      override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        for t in touches { action?(ObjectIdentifier(t).hashValue, t.location(in: self)) }
      }
      override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        touchesBegan(touches, with: event)
      }
      override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        for t in touches { action?(ObjectIdentifier(t).hashValue, nil) }
      }
      override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        touchesEnded(touches, with: event)
      }
    }
  }
#endif
struct Zone {
  let rect: CGRect, n: Int
  var string: Int? = nil, fret: Int? = nil
}
let kit: [[Double]] = [
  [0, 0.494, 0.664, 0.247, 0.656], [4, 0.222, 0.100, 0.219, 0.200],
  [8, 0.854, 0.165, 0.290, 0.312], [6, 0.401, 0.201, 0.134, 0.250],
  [3, 0.598, 0.190, 0.160, 0.280], [7, 0.762, 0.565, 0.228, 0.424],
  [1, 0.255, 0.493, 0.219, 0.216], [9, 0.255, 0.650, 0.202, 0.104],
  [2, 0.056, 0.309, 0.108, 0.153], [5, 0.147, 0.309, 0.085, 0.153],
  [10, 0.112, 0.841, 0.095, 0.270],
]
func keys(_ notes: [Int], _ w: CGFloat, _ h: CGFloat, _ split: Bool) -> [Zone] {
  var zones = [Zone]()
  let cut = notes.count / 2
  // Two one-octave manuals share the middle pitch, like the physical K/Q aliases.
  let rows = split ? [Array(notes.dropFirst(cut)), Array(notes.prefix(notes.count - cut))] : [notes]
  for (j, row) in rows.enumerated() {
    let whites = row.filter { !black($0) }
    guard !whites.isEmpty else { continue }
    let a = w / Double(whites.count)
    let b = h / Double(rows.count)
    let y = b * Double(j)
    for (i, n) in whites.enumerated() {
      zones.append(Zone(rect: CGRect(x: a * Double(i), y: y, width: a, height: b), n: n))
    }
    for n in row where black(n) {
      let x = Double(whites.filter { $0 < n }.count) * a
      zones.append(
        Zone(
          rect: CGRect(
            x: clip(x - a * 0.29, 0, w - a * 0.58), y: y, width: a * 0.58, height: b * 0.61), n: n))
    }
  }
  return zones
}
struct PlaySurface: View {
  @ObservedObject var s: Studio
  let zones: [Zone]
  @State var previous = [Int: CGPoint]()
  var body: some View {
    Surface { key, p in
      guard let p else {
        previous[key] = nil
        s.release(key)
        return
      }
      let a = previous[key] ?? p
      previous[key] = p
      let dx = p.x - a.x
      let dy = p.y - a.y
      let count = clip(Int(ceil(max(abs(dx), abs(dy)) / 12)), 1, 128)
      for i in 1...count {
        let f = Double(i) / Double(count)
        let q = CGPoint(x: a.x + dx * f, y: a.y + dy * f)
        if let z = zones.last(where: { $0.rect.contains(q) }) {
          if z.n < 0 {
            s.release(key)
            continue
          }
          s.hit(key, z.n, (q.y - z.rect.minY) / z.rect.height, z.string, z.fret)
        } else {
          s.release(key)
        }
      }
    }
  }
}
