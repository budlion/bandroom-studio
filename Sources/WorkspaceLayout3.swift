import Foundation

/// Geometry in usable points. No view, project, device service or persisted state dependencies.
struct StudioLayout3 {
  let size: CGSize
  static let strip: CGFloat = 108
  static let stripGap: CGFloat = 7
  static let ruler: CGFloat = 36
  var panoramic: Bool {
    size.width >= 1500 && size.height >= 640 && size.width >= 2.05 * size.height
  }
  var landscape: Bool { size.width >= 540 && size.height < 560 }
  var narrow: Bool { size.width < 600 }
  var combinedToolbar: Bool { panoramic && size.width >= 2380 }
  var defaultEditor: CGFloat { combinedToolbar ? 224 : 244 }

  func editorWidth(tracks: Int, strip: CGFloat = 166) -> CGFloat {
    let available = size.width - 34
    let stride = strip + Self.stripGap
    let gutter = 26 - Self.stripGap
    let count = min(CGFloat(tracks), ((available - 820 - gutter) / stride).rounded(.down))
    return max(740, available - max(1, count) * stride - gutter)
  }

  // A zero preference means automatic. Leave enough room for navigation and tracks.
  func editorHeight(preferred: Double, tracks: Int, minimum: CGFloat, small: Bool) -> CGFloat {
    let reserved: CGFloat = small ? 286 : (combinedToolbar ? 152 : 188)
    let spare = size.height - reserved - CGFloat(tracks * 40)
    let automatic = tracks <= 6 ? max(defaultEditor, min(size.height * 0.45, spare)) : defaultEditor
    let maximum = max(minimum, size.height - reserved - (small ? 88 : 120))
    let desired = preferred.isFinite && preferred > 0 ? preferred : automatic
    return min(maximum, max(minimum, desired.rounded()))
  }

  static func laneHead(width: CGFloat, touch: Bool, landscape: Bool) -> CGFloat {
    let narrow = width < 600 || (landscape && width < 900)
    if touch { return narrow ? 112 : (width >= 1476 ? 270 : 224) }
    return narrow ? 140 : (width >= 1476 ? 208 : 176)
  }
}

/// Piano-roll drawing and drag hit testing must use the same vertical transform.
struct PitchGrid3 {
  let height: Double
  let rows: Int
  let ruler = 19.0
  var row: Double { max(1, (height - ruler) / Double(max(1, rows))) }
  func pitch(y: Double, top: Int) -> Int {
    let index = Int(floor((y - ruler) / row))
    return top - min(max(0, index), max(0, rows - 1))
  }
}
