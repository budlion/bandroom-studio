import CoreGraphics
// Run from the repository root on macOS using swift scripts/art.swift
// All coordinates are original vector constructions. No input bitmaps or fonts required.
import Foundation
import ImageIO

typealias D = CGFloat
func p(_ x: D, _ y: D) -> CGPoint { CGPoint(x: x, y: y) }
func color(_ rgb: Int, _ alpha: D = 1) -> CGColor {
  CGColor(
    red: D(rgb >> 16) / 255, green: D((rgb >> 8) & 255) / 255, blue: D(rgb & 255) / 255,
    alpha: alpha)
}
var c: CGContext!
let space = CGColorSpace(name: CGColorSpace.sRGB)!
func render(
  _ path: String, _ width: Int, _ height: Int, _ scale: Int = 1, opaque: Bool = false,
  _ drawing: () -> Void
) throws {
  let alpha: CGImageAlphaInfo = opaque ? .noneSkipLast : .premultipliedLast
  c = CGContext(
    data: nil, width: width * scale, height: height * scale, bitsPerComponent: 8, bytesPerRow: 0,
    space: space, bitmapInfo: CGBitmapInfo(rawValue: alpha.rawValue))!
  c.translateBy(x: 0, y: D(height * scale))
  c.scaleBy(x: D(scale), y: -D(scale))
  c.setLineJoin(.round)
  drawing()
  let url = URL(filePath: path)
  try FileManager.default.createDirectory(
    at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
  let output = CGImageDestinationCreateWithURL(
    url as CFURL, (path.hasSuffix(".jpeg") ? "public.jpeg" : "public.png") as CFString, 1, nil)!
  CGImageDestinationAddImage(
    output, c.makeImage()!, [kCGImageDestinationLossyCompressionQuality: 0.95] as CFDictionary)
  precondition(CGImageDestinationFinalize(output))
}
func box(_ x: D, _ y: D, _ w: D, _ h: D, _ r: D = 0) -> CGPath {
  CGPath(
    roundedRect: CGRect(x: x, y: y, width: w, height: h), cornerWidth: r, cornerHeight: r,
    transform: nil)
}
func oval(_ x: D, _ y: D, _ rx: D, _ ry: D? = nil) -> CGPath {
  let b = ry ?? rx
  return CGPath(
    ellipseIn: CGRect(x: x - rx, y: y - b, width: 2 * rx, height: 2 * b), transform: nil)
}
func draw(_ path: CGPath, _ rgb: Int, _ width: D = 0, _ alpha: D = 1) {
  c.addPath(path)
  if width > 0 {
    c.setStrokeColor(color(rgb, alpha))
    c.setLineWidth(width)
    c.strokePath()
  } else {
    c.setFillColor(color(rgb, alpha))
    c.fillPath()
  }
}
func group(_ f: () -> Void) {
  c.saveGState()
  f()
  c.restoreGState()
}
func shade(_ path: CGPath, _ colors: [Int], _ a: CGPoint, _ b: CGPoint, _ radius: D = 0) {
  group {
    c.addPath(path)
    c.clip(using: .evenOdd)
    let g = CGGradient(
      colorsSpace: space, colors: colors.map { color($0) } as CFArray, locations: nil)!
    let opts: CGGradientDrawingOptions = [.drawsBeforeStartLocation, .drawsAfterEndLocation]
    if radius > 0 {
      c.drawRadialGradient(
        g, startCenter: a, startRadius: 0, endCenter: b, endRadius: radius, options: opts)
    } else {
      c.drawLinearGradient(g, start: a, end: b, options: opts)
    }
  }
}
let brass = [0x885123, 0xffedb2, 0xeaaa58, 0x91451e, 0xfac679]
// Names match StudioSkin raw values. The purple app icon is the system default.
let purple = [0x9684df, 0x625292, 0x393565, 0x232044]
let backgrounds: [(String, [Int])] = [
  ("classic", [0x267879, 0x064448, 0x082b2f, 0x02161a]),
  ("celadon", [0x94d6c1, 0x418785, 0x1e424c, 0x0b202a]),
  ("candyPink", [0xf790bf, 0xad4b7d, 0x823959, 0x431d36]),
  ("candyBlue", [0x85c4fc, 0x386faa, 0x2a5382, 0x122a4c]),
  ("candyGreen", [0x7bd6b5, 0x298369, 0x205e4e, 0x0d322d]),
  ("rose", [0xfffbfc, 0xffe7f1, 0xffc6df, 0xd686a7]),
  ("sky", [0xf6faff, 0xdfefff, 0xb7dcff, 0x75a5cf]),
  ("mint", [0xf5fcf8, 0xdcf8e9, 0xa6ebca, 0x6aaa91]),
]
func icon(_ size: Int, mac: Bool, badge: Bool = false, colors: [Int] = purple) {
  c.scaleBy(x: D(size) / 1024, y: D(size) / 1024)
  if mac {
    c.translateBy(x: 100, y: 100)
    c.scaleBy(x: 824 / 1024, y: 824 / 1024)
  }
  let bg = box(0, 0, 1024, 1024, mac || badge ? 225 : 0)
  let unit = D(size) / 1024
  if mac {
    group {
      c.setShadow(offset: CGSize(width: 0, height: -17 * unit), blur: 34 * unit, color: color(0, 0.46))
      draw(bg, 0x062427)
    }
  }
  shade(bg, colors, p(225, 40), p(340, 330), 820)
  if mac || badge { draw(box(7, 7, 1010, 1010, 218), 0xcaffeb, 12, 0.18) }
  // Match the headphone rabbit on the Candy desk. Everything is drawn in the
  // same 1024-point space. Simplify the silhouette at menu and small Dock sizes.
  let compact = size <= 64
  let ink = 0x352440, cream = 0xfffbef
  let stroke: D = compact ? 37 : 26
  c.setLineCap(.round)
  func mirror(_ body: () -> Void) {
    body()
    group {
      c.translateBy(x: 1024, y: 0)
      c.scaleBy(x: -1, y: 1)
      body()
    }
  }
  func glint(_ x: D, _ y: D, _ r: D, _ tint: Int) {
    let star = CGMutablePath()
    star.move(to: p(x, y - r))
    for (dx, dy): (D, D) in [(0.78, 0), (0, 1), (-0.78, 0), (0, -1)] {
      star.addQuadCurve(to: p(x + dx*r, y + dy*r), control: p(x, y))
    }
    draw(star, tint, r * 0.13)
    draw(star, tint)
  }
  if !compact {
    let light = (colors[0] >> 16) >= 0xf5 && (colors[0] >> 8 & 255) > 0xef
    let gold = light ? 0xd67a21 : 0xffde78
    glint(122, 326, 50, gold)
    glint(930, 403, 31, light ? 0x9470b6 : 0xfffaf1)
    group {
      c.translateBy(x: 913, y: 227)
      c.rotate(by: 0.22)
      let flag = CGMutablePath()
      flag.move(to: p(0, 39))
      flag.addLine(to: p(0, -43))
      flag.addQuadCurve(to: p(32, -12), control: p(5, -29))
      draw(flag, gold, 18)
      draw(oval(-17, 37, 27, 21), gold)
    }
  }
  let head = CGMutablePath()
  head.move(to: p(512, 327))
  head.addCurve(to: p(181, 641), control1: p(306, 327), control2: p(181, 481))
  head.addCurve(to: p(512, 882), control1: p(181, 804), control2: p(347, 882))
  head.addCurve(to: p(843, 641), control1: p(677, 882), control2: p(843, 804))
  head.addCurve(to: p(512, 327), control1: p(843, 481), control2: p(718, 327))
  head.closeSubpath()
  let band = CGMutablePath()
  band.move(to: p(150, 627))
  band.addCurve(to: p(512, 305), control1: p(150, 441), control2: p(300, 305))
  band.addCurve(to: p(874, 627), control1: p(724, 305), control2: p(874, 441))
  func ears(_ body: (CGPath) -> Void) {
    mirror {
      group {
        c.translateBy(x: 323, y: 287)
        c.rotate(by: -0.37)
        body(oval(0, 0, 100, 194))
      }
    }
  }
  let cup = box(91, 530, 151, 241, 69)
  if !compact {
    // One continuous sticker edge, including the tips of both ears.
    group {
      c.setShadow(offset: CGSize(width: 0, height: -22 * unit), blur: 24 * unit, color: color(ink, 0.32))
      c.beginTransparencyLayer(auxiliaryInfo: nil)
      draw(head, cream, 64)
      ears { draw($0, cream, 64) }
      draw(band, cream, 150)
      mirror { draw(cup, cream, 64) }
      c.endTransparencyLayer()
    }
  }
  ears { path in
    shade(path, [cream, 0xffead6], p(0, -125), p(0, 130))
    draw(path, ink, stroke)
    shade(oval(0, 12, 48, 135), [0xff829d, 0xffbfbd], p(0, -117), p(0, 100))
  }
  shade(head, [cream, cream, 0xffead7], p(512, 393), p(512, 842))
  group {
    c.addPath(head)
    c.clip()
    draw(oval(512, 563, 344, 277), cream)
  }
  draw(head, ink, stroke)
  draw(band, ink, 69 + stroke * 1.7)
  draw(band, 0x41c4ba, 67)
  draw(band, 0x8bf8de, 40)
  if !compact {
    group {
      c.translateBy(x: 0, y: -17)
      draw(band, 0xdcfff1, 11)
    }
  }
  mirror {
    draw(oval(315, 698, 52, 29), 0xff92a5)
    draw(oval(374, 615, compact ? 49 : 39, compact ? 62 : 54), ink)
    if !compact {
      draw(oval(362, 595, 13), 0xffffff)
      draw(oval(386, 639, 7), 0xad85b7)
    }
    let smile = CGMutablePath()
    smile.move(to: p(512, 677))
    smile.addCurve(to: p(447, 696), control1: p(510, 717), control2: p(462, 718))
    draw(smile, ink, compact ? 28 : 18)
    shade(cup, [0xb5fff0, 0x68ead6, 0x25b7b4], p(142, 536), p(208, 755))
    draw(cup, ink, stroke)
    if !compact {
      draw(box(130, 570, 68, 162, 34), 0x197889)
      draw(box(131, 575, 65, 140, 32), 0x32979c)
      draw(box(146, 594, 30, 96, 15), 0x9affdf)
    }
  }
  draw(oval(512, 665, compact ? 29 : 23, compact ? 21 : 16), ink)
}
let folder = "Icons.xcassets/AppIcon.appiconset/"
var entries = [[String: String]]()
for pt in [16, 32, 128, 256, 512] {
  for factor in 1...2 {
    let size = pt * factor
    let name = "icon_\(pt)x\(pt)" + (factor == 2 ? "@2x" : "") + ".png"
    try render(folder + name, size, size) { icon(size, mac: true) }
    entries.append(["idiom": "mac", "size": "\(pt)x\(pt)", "scale": "\(factor)x", "filename": name])
  }
}
try render(folder + "Mobile.png", 1024, 1024, opaque: true) { icon(1024, mac: false) }
entries.append([
  "idiom": "universal", "platform": "ios", "size": "1024x1024", "filename": "Mobile.png",
])
// Match the Classic desk badge to its Dock icon.
try render("Art/Badge.png", 256, 256) {
  icon(256, mac: false, badge: true, colors: backgrounds[0].1)
}
var catalog: [String: Any] = ["info": ["author": "xcode", "version": 1]]
for name in ["Icons.xcassets/Contents.json", folder + "Contents.json"] {
  try JSONSerialization.data(withJSONObject: catalog, options: [.prettyPrinted, .sortedKeys]).write(
    to: URL(filePath: name))
  catalog["images"] = entries
}
for (theme, colors) in backgrounds {
  let ios = "Icons.xcassets/Theme-\(theme).appiconset/"
  let mac = "Icons.xcassets/Dock-\(theme).imageset/"
  try render(ios + "Icon.png", 1024, 1024, opaque: true) { icon(1024, mac: false, colors: colors) }
  try render(mac + "Icon.png", 512, 512) { icon(512, mac: true, colors: colors) }
  for directory in [ios, mac] {
    let entry = directory == ios
      ? ["idiom": "universal", "platform": "ios", "size": "1024x1024", "filename": "Icon.png"]
      : ["idiom": "mac", "scale": "1x", "filename": "Icon.png"]
    catalog["images"] = [entry]
    try JSONSerialization.data(withJSONObject: catalog, options: [.prettyPrinted, .sortedKeys]).write(
      to: URL(filePath: directory + "Contents.json"))
  }
}
if CommandLine.arguments.contains("--icons-only") { exit(0) }

let steel = [0x231c17, 0xbbb3a5, 0xfff8ec, 0x79716b, 0x383432, 0xbfb7aa, 0x433831]
let ebony = [0x100d0d, 0x423332, 0x241918, 0x080806]
func line(_ a: D, _ b: D, _ x: D, _ y: D, _ rgb: Int, _ w: D = 1, _ alpha: D = 1) {
  let l = CGMutablePath()
  l.move(to: p(a, b))
  l.addLine(to: p(x, y))
  draw(l, rgb, w, alpha)
}
func rail(_ x: D, _ y: D, _ w: D, _ h: D, _ colors: [Int], _ r: D = 0) {
  let q = box(x, y, w, h, r)
  shade(q, colors, p(x, y), w > h ? p(x, y + h) : p(x + w, y))
  draw(q, 0x090300, 0.8, 0.75)
}
func stud(_ x: D, _ y: D, _ r: D) {
  shade(oval(x, y, r), steel, p(x - r, y - r), p(x + r, y + r))
  draw(oval(x, y, r), 0x110800, 1)
  line(x - r * 0.68, y + 1, x + r * 0.68, y - 1, 0x240f04, 1.2)
}
func grain(_ h: Int) {
  for i in 0..<h * 2 {
    let y = D(i) / 2
    let path = CGMutablePath()
    path.move(to: p(0, y))
    path.addCurve(
      to: p(1200, y + 3 * cos(y / 14)), control1: p(320, y + 6 * sin(y / 10)),
      control2: p(840, y + 5 * cos(y / 5)))
    draw(
      path, i % 3 == 0 ? 0xffefba : 0x210500, 0.8 + 0.5 * cos(y * 8), 0.052 + 0.039 * sin(y * 147))
  }
}
func diamond(_ x: D, _ y: D, _ r: D, _ v: D, _ col: Int) {
  let q = CGMutablePath()
  q.addLines(between: [p(x - r, y), p(x, y - v), p(x + r, y), p(x, y + v)])
  q.closeSubpath()
  draw(q, col)
}
func strings(_ n: Int, _ end: D, _ h: D) {
  for j in 0..<n {
    let y = h * (D(j) + 0.5) / D(n)
    let w = (n == 4 ? 3.5 : 1.5) + 0.55 * D(j)
    line(0, y + 3, end, y + 3, 0x080300, w + 1, 0.6)
    rail(-2, y - w / 2, end + 2, w, j < 3 || n == 4 ? steel : brass)
    line(0, y - w / 4, end, y - w / 4, 0xfffae9, 0.9)
    if j >= 3 || n == 4 {
      for x in stride(from: D(0), to: end, by: 2.3) {
        line(x, y - w / 2, x + 1, y + w / 2, 0x221107, 0.55, 0.53)
      }
    }
  }
}
// Piano fallboard, brass lyre inlay and felt. The keyboard itself is drawn live.
try render("Art/0.png", 1200, 88, 2, opaque: true) {
  rail(-3, -4, 1206, 92, [0x050709, 0x343636, 0x1a1a19, 0x100f10, 0x090809])
  grain(88)
  rail(0, 3, 1200, 5, brass)
  rail(0, 73, 1200, 4, brass)
  rail(0, 78, 1200, 10, [0x3e0005, 0xa01d20, 0x290006])
  for side in [-1, 1] {
    group {
      c.translateBy(x: 600, y: 40)
      c.scaleBy(x: D(side), y: 1)
      let arc = CGMutablePath()
      arc.move(to: p(0, 18))
      arc.addCurve(to: p(19, -17), control1: p(34, 17), control2: p(6, -11))
      draw(arc, 0xf8cd81, 4)
      draw(oval(19, -17, 3.4), 0xffdf9a)
      for j in 1...3 { line(D(j) * 4, -10, D(j) * 4, 13, 0xefbd68, 1.6) }
      for i in 0..<3 { diamond(40 + 18 * D(i), 0, 8, 6 - D(i), 0xf8d488) }
      line(90, 0, 526, 0, 0xd3a961, 1.3)
      diamond(535, 0, 9, 4, 0xe3bd77)
      rail(561, -14, 16, 28, brass, 3)
      stud(569, 0, 5)
    }
  }
  rail(585, 27, 30, 4, brass)
  rail(588, 60, 24, 4, brass)
}
// The strum lanes occupy the full image. Place each string halfway through its lane.
for n in [6, 4] {
  let bass = n == 4
  try render(bass ? "Art/2.png" : "Art/1.png", 1200, 144, 2, opaque: true) {
    let palette =
      bass ? [0x29867a, 0x105753, 0x032426, 0x090e10] : [0xf4ba6d, 0xc87327, 0x752908, 0x2f0e06]
    shade(box(0, 0, 1200, 144), palette, p(730, 35), p(720, 76), 570)
    grain(144)
    if bass {
      for x in [D(575), 822] {
        rail(x - 55, -5, 110, 154, ebony, 7)
        for dx in [-23, 23] { for j in 0..<4 { stud(x + D(dx), D(j) * 36 + 18, 9) } }
      }
      rail(967, -5, 145, 154, steel, 9)
      for j in 0..<4 {
        let y = D(j) * 36 + 18
        rail(991, y - 14, 75, 28, steel, 4)
        rail(1002, y - 15, 24, 30, brass, 4)
        stud(1090, y, 9)
      }
    } else {
      for (i, r) in [170, 165, 155, 150, 133, 129, 117, 110].enumerated() {
        draw(oval(643, 72, D(r)), i % 2 == 0 ? 0x321808 : 0xefca84)
      }
      for i in 0..<80 {
        let a = D(i) * D.pi / 40
        diamond(643 + 141 * cos(a), 72 + 141 * sin(a), 4, 6, 0xcc9545)
      }
      shade(oval(643, 72, 109), [0x020100, 0x281005], p(593, 0), p(720, 142))
      rail(934, -8, 127, 158, ebony, 12)
      rail(962, -4, 12, 152, [0x9f875d, 0xfff4d3, 0xbc976a], 3)
    }
    rail(-8, -6, 433, 156, [0x20120e, 0x522c19, 0x2b1813], 3)
    for i in 0..<7 {
      let x = 410 - D(i) * 47 - D(i * i) * 3
      rail(x, -4, 5, 154, steel)
      if i % 2 == 1 { diamond(x - 28, 72, 10, 18, 0xe8d5ad) }
    }
    strings(n, bass ? 1090 : 1014, 144)
    if !bass {
      for j in 0..<6 {
        let y = 12 + D(j) * 24
        draw(oval(1014, y, 9), 0xf2dca8)
        draw(oval(1014, y, 5), 0x1a1611)
      }
    }
  }
}
// Matches kit in Sources/Touch.swift. The snare and its lower rim are separate targets.
let kit: [[D]] = [
  [0, 0.494, 0.664, 0.247, 0.656], [4, 0.222, 0.100, 0.219, 0.200],
  [8, 0.854, 0.165, 0.290, 0.312], [6, 0.401, 0.201, 0.134, 0.250],
  [3, 0.598, 0.190, 0.160, 0.280], [7, 0.762, 0.565, 0.228, 0.424],
  [1, 0.255, 0.493, 0.219, 0.216], [9, 0.255, 0.650, 0.202, 0.104],
  [2, 0.056, 0.309, 0.108, 0.153], [5, 0.147, 0.309, 0.085, 0.153],
  [10, 0.112, 0.841, 0.095, 0.270],
]
func cymbal(_ r: D, _ h: D, _ bright: Bool) {
  draw(oval(0, 4, r, h), 0x71380f)
  let disk = oval(0, 0, r, h)
  shade(
    disk, bright ? [0xe09c3b, 0xf3b959, 0xbf6f20] : [0xb57834, 0xdea359, 0xae6528], p(0, 0),
    p(0, 0), r)
  group {
    c.addPath(disk)
    c.clip()
    for i in 0..<960 {
      let a = D(i) * D.pi / 480
      let glow = sin(4 * a + 0.5) * 0.25 + cos(6 * a - 1) * 0.12 + sin(a * 145) * 0.05
      line(0, 0, cos(a) * r, sin(a) * h, glow > 0 ? 0xfff7de : 0x3a1503, 1.3, abs(glow))
    }
    for i in stride(from: D(0.28), to: 1, by: 2.25 / r) {
      draw(oval(0, 0, r * i, h * i), 0x3f1c00, 0.8, 0.38)
      draw(oval(0, 0, r * i + 1, h * i + h / r), 0xfff4bf, 0.6, 0.41)
    }
  }
  draw(disk, 0xffdb82, 2)
  shade(oval(0, 0, r * 0.26, h * 0.3), brass, p(-r * 0.2, -h * 0.3), p(r * 0.2, h * 0.3))
  draw(oval(0, 0, 11, 8), 0x271805)
  rail(-4, -14, 8, 16, steel)
  stud(0, -14, 6)
}
func drumhead(_ r: D, _ h: D, _ kick: Bool, _ snare: Bool) {
  let colors = [0x061115, 0x174a4a, 0x368981, 0x0a383b, 0x052629, 0x183a38, 0x061011]
  let depth: D = snare ? 31 : 44
  if !kick {
    shade(oval(0, depth, r, h), steel, p(-r, 0), p(r, 0))
    shade(oval(0, depth - 5, r, h), colors, p(-r, 0), p(r, 0))
    for k in -3...3 {
      let x = D(k) * r * 0.29
      let y = h * sqrt(1 - x * x / (r * r))
      rail(x - 6, y, 12, depth, steel, 3)
      stud(x, y + depth * 0.55, 4)
    }
  }
  shade(oval(0, 4, r, h), steel, p(-r, 0), p(r, 0))
  let skin = oval(0, 0, r - 10, h - 10)
  let surface = kick ? [0x263538, 0x111a1e, 0x060a0d] : [0xffefd5, 0xe4dbc7, 0xb4a699]
  shade(skin, surface, p(-r / 3, -h / 3), p(0, 0), r)
  draw(skin, 0x25180f, 4)
  draw(oval(0, 0, r - 17, h - 17), kick ? 0xa47741 : 0xfff7dc, 2, 0.65)
  if kick {
    for i in -4...4 {
      let x = D(i) * 17
      rail(x - 4, -40 + abs(x) * 0.5, 8, 112 - abs(x) * 1.23, brass, 3)
    }
    shade(oval(58, 105, 32), steel, p(30, 84), p(68, 136))
    draw(oval(58, 105, 27), 0x030608)
  }
  for i in 0..<10 {
    let a = D(i) * D.pi / 5
    stud((r - 5) * cos(a), (h - 5) * sin(a), 6.1)
  }
}
try render("Art/3.jpeg", 1200, 600, 2, opaque: true) {
  shade(box(0, 0, 1200, 600), [0x264343, 0x101f21, 0x020608], p(584, 148), p(604, 242), 589)
  for i in 0..<90 { line(D(i) * 16 - 180, 0, D(i) * 16 + 30, 600, 0x58605c, 3, 0.075) }
  rail(0, 493, 1200, 110, [0x160e0b, 0x251b15, 0x140e0a])
  rail(61, 188, 12, 88, steel)
  rail(62, 270, 116, 10, steel)
  rail(582, 115, 24, 133, steel)
  rail(465, 120, 270, 12, steel)
  for x in [D(397), 793] {
    line(594, 329, x, 560, 0x3c3935, 16)
    line(594, 329, x, 560, 0xe0dbcb, 6)
    rail(x - 17, 550, 34, 17, ebony, 5)
  }
  for v in kit where [1, 4, 5, 7, 8].contains(v[0]) {
    let x = v[1] * 1200
    let y = v[2] * 600
    let b: D = v[0] == 7 ? 586 : 540
    rail(x - 6, y, 12, b - y, steel)
    for j in [-1, 1] {
      let z = x + D(j) * 92
      line(x, b - 101, z, b, 0x565455, 9)
      line(x, b - 103, z, b - 2, 0xdcd6c6, 3)
      rail(z - 15, b - 5, 30, 12, ebony, 5)
    }
    for a in [y + 55, b - 96] {
      rail(x - 11, a, 22, 17, steel)
      stud(x, a + 8, 5)
    }
  }
  for v in kit {
    let id = Int(v[0])
    let r = v[3] * 600
    let h = v[4] * 300
    group {
      c.translateBy(x: v[1] * 1200, y: v[2] * 600)
      switch id {
      case 2, 4, 5, 8:
        if id == 5 || id == 2 {
          group {
            c.translateBy(x: 0, y: id == 5 ? 16 : 5)
            cymbal(r - 2, h - 5, false)
          }
        }
        cymbal(r - 2, h - 3, id == 4 || id == 5)
      case 9:
        shade(oval(0, 1, r, h - 2), steel, p(-r, 0), p(r, 0))
        draw(oval(0, 0, r - 8, h - 8), 0x271d18)
        rail(-88, -4, 176, 8, brass, 3)
        for i in -1...1 { stud(D(i) * 88, 0, 6) }
      case 10:
        rail(-r * 0.62, -h, r * 1.24, h * 2, steel, 23)
        rail(-r * 0.54, -h + 6, r * 1.08, h * 2 - 12, ebony, 22)
        for i in -4...4 { rail(-17, D(i) * 13 - 2, 34, 4, steel, 1) }
      default: drumhead(r - 4, h - 4, id == 0, id == 1)
      }
    }
  }
}
// Pipe ranks in an oak case.
try render("Art/5.png", 1200, 164, 2, opaque: true) {
  rail(-2, -3, 1204, 170, [0x0f0906, 0x573020, 0x180f09])
  for k in 0..<5 {
    let x = D(k) * 240
    let count = k % 2 == 0 ? 7 : 11
    let step = 210 / D(count)
    for i in 0..<count {
      let u = (D(i) + 0.5) / D(count)
      let mid = x + 15 + step * (D(i) + 0.5)
      let y = 70 + (k % 2 == 0 ? 57 : 35) * sin(u * D.pi)
      let w = step * 0.94
      let palette = k % 2 == 0 ? steel : brass
      rail(mid - w / 2, -10, w, y + 9, palette)
      let foot = CGMutablePath()
      foot.addLines(between: [
        p(mid - w / 2, y - 2), p(mid + w / 2, y - 2), p(mid + 1.5, y + 25), p(mid - 1.5, y + 25),
      ])
      foot.closeSubpath()
      shade(foot, palette, p(mid - w / 2, y), p(mid + w / 2, y))
      rail(mid - 1.5, y + 22, 3, 57, steel)
      let lip = w * 0.58
      rail(mid - lip * 0.5, y - 17, lip, 14, palette, 1)
      draw(box(mid - lip * 0.5, y - 9, lip, 5), 0x0c0905)
      line(mid - lip * 0.5, y - 3, mid + lip * 0.5, y - 3, 0xfff6c6, 1.3)
      for y0 in [y - 23, y] { line(mid - w * 0.48, y0, mid + w * 0.48, y0, 0x20130a, 1) }
    }
  }
  for k in 0...5 {
    let x = D(k) * 240
    rail(x - 15, -4, 30, 172, [0x20100b, 0x834623, 0x512311, 0x220f08])
    rail(x - 6, -3, 12, 170, brass)
    for y in [D(12), 143] {
      rail(x - 18, y - 9, 36, 18, brass, 2)
      stud(x, y, 5)
    }
  }
  rail(0, 149, 1200, 15, [0x825537, 0x38190e, 0x23130c])
  rail(0, 151, 1200, 3, brass)
}
// Each peg lines up with the matching playable string in Instrument.keyboard.
for harp in [true, false] {
  let pitches =
    harp
    ? (24...103).filter { [0, 2, 4, 5, 7, 9, 11].contains($0 % 12) }
    : (38...86).filter { [2, 4, 6, 9, 11].contains($0 % 12) }
  try render(harp ? "Art/6.png" : "Art/7.png", 1200, 168, 2, opaque: true) {
    let palette = harp ? [0x1b302c, 0x0f2425, 0x1c120d] : [0x2e1209, 0x9a4721, 0x76341b, 0x34190c]
    rail(-4, -4, 1208, 176, palette)
    grain(168)
    func arch(_ x: D) -> D { 55 + 21 * sin(x * 0.008 - 1.5) + 14 * sin(x * 0.014) + 0.015 * x }
    if harp {
      let sweep = CGMutablePath()
      sweep.move(to: p(-1, 0))
      for i in -1...601 {
        let x = D(i) * 2
        sweep.addLine(to: p(x, arch(x) + 22))
      }
      sweep.addLine(to: p(1202, 0))
      sweep.closeSubpath()
      shade(sweep, [0x512411, 0xca7130, 0x7f3819, 0x3b190a], p(0, 0), p(0, 120))
      for i in [0, 8, 40] {
        let q = CGMutablePath()
        for j in -1...601 {
          let x = D(j) * 2
          let y = arch(x) + 22 - D(i)
          if j == -1 { q.move(to: p(x, y)) } else { q.addLine(to: p(x, y)) }
        }
        draw(q, 0x2e1304, 6)
        draw(q, 0xefbd63, i == 8 ? 1.5 : 3)
      }
    } else {
      rail(0, 0, 1200, 17, ebony)
      rail(0, 15, 1200, 4, brass)
      for j in 0..<26 { diamond(D(j) * 48, 8, 13, 4, 0xf3d39a) }
    }
    for (j, n) in pitches.enumerated() {
      let x = 1200 * (D(j) + 0.5) / D(pitches.count)
      let y = harp ? arch(x) : 32 + 94 * (1 - D(j) / D(pitches.count))
      if harp {
        draw(oval(x, y, 9), 0x271407)
        shade(oval(x, y, 8), brass, p(x - 8, y - 5), p(x + 6, y + 8))
        stud(x, y, 5)
      } else {
        line(x - 1, 0, x - 1, y, 0x17100b, 4, 0.6)
        line(x, 0, x, y, 0xf3d8b6, 2)
        let foot = CGMutablePath()
        foot.addLines(between: [
          p(x - 19, y + 23), p(x - 7, y - 5), p(x + 7, y - 5), p(x + 19, y + 23),
        ])
        foot.addQuadCurve(to: p(x - 19, y + 23), control: p(x, y + 2))
        foot.closeSubpath()
        shade(foot, ebony, p(x - 16, y), p(x + 16, y))
        draw(foot, 0x2c1008, 1.6)
        rail(x - 7, y - 5, 14, 6, [0xfffae7, 0xe9c891], 1)
      }
      line(x + 1, y, x + 1, 168, 0x000000, 4, 0.68)
      line(x, y, x, 168, n % 12 == 0 ? 0xd73923 : 0xefca86, 2.2)
      line(x - 0.6, y, x - 0.6, 168, 0xffefcb, 0.6, 0.72)
    }
  }
}
// Violin viewed along the length of the top plate. The bridge sits between the two notches.
try render("Art/9.png", 1200, 184, 2, opaque: true) {
  shade(
    box(0, 0, 1200, 184), [0xffc552, 0xd67b24, 0x883310, 0x3d1006], p(600, 65), p(624, 80), 520)
  grain(184)
  for k in 0..<82 {
    let x = D(k) * 15 + cos(D(k) * 18) * 5
    let brush = CGMutablePath()
    brush.move(to: p(x, -2))
    brush.addCurve(to: p(x + 3, 194), control1: p(x + 13, 47), control2: p(x - 12, 135))
    draw(brush, 0x531400, 10, 0.043)
  }
  for flip in [false, true] {
    group {
      if flip {
        c.translateBy(x: 0, y: 184)
        c.scaleBy(x: 1, y: -1)
      }
      let opening = CGMutablePath()
      opening.move(to: p(484, 30))
      opening.addCurve(to: p(774, 9), control1: p(528, -24), control2: p(699, 57))
      opening.addCurve(to: p(484, 30), control1: p(692, 78), control2: p(527, 9))
      draw(opening, 0xf5af49, 4)
      draw(opening, 0x190b06)
      draw(oval(489, 26, 11), 0x130803)
      draw(oval(769, 12, 11), 0x130803)
      diamond(641, 29, 6, 13, 0x180904)
    }
  }
  let neck = CGMutablePath()
  neck.addLines(between: [p(-1, 56), p(437, 38), p(437, 146), p(-1, 128)])
  neck.closeSubpath()
  draw(neck, 0x2d1108, 7)
  shade(neck, [0x100e0a, 0x453b2e, 0x1c1815, 0x080608], p(0, 38), p(0, 145))
  let tail = CGMutablePath()
  tail.move(to: p(810, 35))
  tail.addCurve(to: p(1205, 59), control1: p(993, 84), control2: p(1044, 70))
  tail.addLine(to: p(1205, 125))
  tail.addCurve(to: p(810, 149), control1: p(1044, 114), control2: p(993, 100))
  tail.closeSubpath()
  draw(tail, 0x3c1405, 6)
  shade(tail, ebony, p(0, 50), p(0, 122))
  rail(630, 39, 28, 106, [0x753811, 0xe7ad62, 0xffedb6, 0xcd8940], 6)
  rail(811, 42, 5, 100, brass)
  for i in 0..<4 {
    let y = 56 + D(i) * 24
    let z = 92 + (y - 92) * 0.6
    line(-2, z + 3, 640, y + 3, 0x140702, 4, 0.68)
    line(640, y + 3, 852, y + 3, 0x140702, 4, 0.68)
    line(-2, z, 640, y, 0xe7d9bf, 2.3)
    line(640, y, 852, y, 0xf3d6a1, 2.3)
    rail(781, y - 2, 42, 4, brass)
    stud(852, y, 7)
  }
}
