import Foundation

/// Use the actual editor viewport, including split windows and software keyboards.
struct StrudelLayout3 {
  let size: CGSize
  var projectRail: Bool { size.width >= 1230 && size.height >= 490 }
  var inspector: Bool { size.width >= 930 && size.height >= 445 }
  var compact: Bool { size.width < 720 || size.height < 425 }
  var short: Bool { size.height < 360 }
  var railWidth: CGFloat { min(244, max(190, size.width * 0.16)) }
  var inspectorWidth: CGFloat { min(344, max(268, size.width * 0.235)) }
}

#if os(macOS)
  import SwiftUI

  /// Offer room for the code and inspector when entering from a small floating window.
  /// A manual resize or move always wins over restoring the previous frame.
  struct StrudelWindow3: NSViewRepresentable {
    static func expanded(_ frame: CGRect, visible: CGRect) -> CGRect {
      guard frame.width < 1000 || frame.height < 640 else { return frame }
      let width = max(frame.width, min(1300, visible.width))
      let height = max(frame.height, min(840, visible.height))
      return CGRect(
        x: max(visible.minX, min(frame.midX - width / 2, visible.maxX - width)),
        y: max(visible.minY, min(frame.midY - height / 2, visible.maxY - height)),
        width: width, height: height).integral
    }

    final class Mount: NSView {
      weak var owner: NSWindow?
      var frames: (original: CGRect, enlarged: CGRect)?

      override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        DispatchQueue.main.async { [weak self] in
          guard let self, let window = self.window, self.owner == nil, let screen = window.screen,
            window.styleMask.contains(.resizable), !window.styleMask.contains(.fullScreen),
            !window.inLiveResize, !window.isZoomed else { return }
          let before = window.frame
          let after = StrudelWindow3.expanded(before, visible: screen.visibleFrame)
          guard before != after else { return }
          self.owner = window
          // Let AppKit coalesce the size change with the next display pass.
          window.setFrame(after, display: false)
          self.frames = (before, window.frame)
        }
      }
    }
    func makeNSView(context: Context) -> Mount { Mount() }
    func updateNSView(_ view: Mount, context: Context) {}
    static func dismantleNSView(_ view: Mount, coordinator: ()) {
      guard let window = view.owner, let frames = view.frames,
        window.frame == frames.enlarged, !window.styleMask.contains(.fullScreen),
        let screen = window.screen, screen.visibleFrame.intersects(frames.original) else { return }
      window.setFrame(frames.original, display: false)
    }
  }
#endif
