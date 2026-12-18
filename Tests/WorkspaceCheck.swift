import Foundation

@main enum WorkspaceCheck {
  static func main() {
    for (w, h, rows, folded) in [(1280, 800, 9, 15), (1410, 975, 13, 19),
                                (2520, 1080, 17, 23), (3200, 900, 13, 18)] {
      let layout = StudioLayout3(size: CGSize(width: CGFloat(w), height: CGFloat(h)))
      let panel = layout.editorHeight(preferred: 0, tracks: 96, minimum: 224, small: false)
      let room = h + 1 - (layout.combinedToolbar ? 152 : 188)
      precondition((room - Int(panel)) / 40 == rows && room / 40 == folded)
      let enlarged = layout.editorHeight(preferred: 0, tracks: 3, minimum: 224, small: false)
      precondition(enlarged > panel)
      for height in [-1.0, Double.nan, .infinity, 1e6, 299] {
        let actual = layout.editorHeight(preferred: height, tracks: 13, minimum: 224, small: false)
        precondition(actual >= 224 && actual <= Double(room - 120))
      }
      if layout.panoramic {
        for count in [3, 13, 96] {
          let width = layout.editorWidth(tracks: count, strip: StudioLayout3.strip)
          let space = CGFloat(w) - width - 60
          precondition(width >= 740 && space >= 108 && (space + 7).truncatingRemainder(dividingBy: 115) == 0)
        }
      }
    }
    for (width, notes) in [(320, 196), (390, 266), (420, 296)] {
      let usable = CGFloat(width - 12)
      precondition(usable - StudioLayout3.laneHead(width: usable, touch: true, landscape: false) == CGFloat(notes))
    }
    for height in [126.0, 142, 164, 360] {
      for rows in [1, 9, 11] {
        let grid = PitchGrid3(height: height, rows: rows)
        for i in 0..<rows {
          let y = grid.ruler + (Double(i) + 0.5) * grid.row
          precondition(grid.pitch(y: y, top: 74) == 74 - i)
        }
        precondition(grid.pitch(y: 0, top: 74) == 74 && grid.pitch(y: height, top: 74) == 75 - rows)
      }
    }
    print("Workspace geometry, mixer allocation and pitch hit tests passed")
  }
}
