import SwiftUI
import QuartzCore

/// Durations describe the perceived response. No command waits on an animation.
enum StudioMotion3: CaseIterable {
  case press, release, selection, panel, navigation, camera, palette

  func seconds(reduced: Bool) -> Double {
    if reduced { return 0 }
    switch self {
    case .press: return 0.09
    case .release: return 0.18
    case .selection: return 0.17
    case .panel: return 0.21
    case .navigation: return 0.25
    case .camera: return 0.24
    case .palette: return 0.22
    }
  }
  func curve(reduced: Bool) -> Animation? {
    guard !reduced else { return nil }
    let duration = seconds(reduced: false)
    switch self {
    case .palette: return .easeInOut(duration: duration)
    case .release: return .snappy(duration: duration, extraBounce: -0.1)
    default: return .smooth(duration: duration)
    }
  }
}

/// Animate only the face. Keep the hit target, gesture and label layout stationary.
struct StudioPress3: ButtonStyle {
  @Environment(\.accessibilityReduceMotion) private var reduced
  func makeBody(configuration: Configuration) -> some View {
    let down = configuration.isPressed
    let motion: StudioMotion3 = down ? .press : .release
    configuration.label
      .animation(motion.curve(reduced: reduced)) { face in
        face.scaleEffect(down && !reduced ? 0.978 : 1).brightness(down ? 0.064 : 0)
      }
      .contentShape(Rectangle())
  }
}

/// Keep the mounted editor, selection and first responder. A second change
/// retargets the current value instead of jumping back to a dim initial frame.
private struct Settle3<Key: Equatable>: ViewModifier {
  @Environment(\.accessibilityReduceMotion) private var reduced
  let key: Key
  let kind: StudioMotion3
  let travel: CGFloat

  func body(content: Content) -> some View {
    let duration = kind.seconds(reduced: false)
    let distance = reduced ? 0 : travel
    let peak = reduced ? 0.0 : 1.0
    return content.keyframeAnimator(initialValue: 0.0, trigger: reduced ? nil : key) { view, progress in
      view.opacity(1 - 0.075 * progress * peak).offset(y: distance * progress * 0.5)
    } keyframes: { _ in
      CubicKeyframe(peak, duration: duration * 0.22, endVelocity: 0)
      CubicKeyframe(0.0, duration: duration * 0.78, endVelocity: 0)
    }
  }
}

private struct Discrete3<Key: Equatable>: ViewModifier {
  @Environment(\.accessibilityReduceMotion) private var reduced
  let key: Key
  let kind: StudioMotion3
  func body(content: Content) -> some View {
    content.animation(kind.curve(reduced: reduced), value: key)
  }
}

/// Scope the animation to inserted and removed surfaces. Keep internal text,
/// recording, faders and gestures outside the container transition.
struct StudioLayers3<Key: Equatable, Content: View>: View {
  @Environment(\.accessibilityReduceMotion) private var reduced
  let key: Key
  var kind: StudioMotion3 = .panel
  @ViewBuilder let content: () -> Content

  var body: some View {
    ZStack { content() }.animation(kind.curve(reduced: reduced), value: key)
  }
}

extension View {
  /// Do not hold a disappearing editor alive. It may own the menu, a text
  /// selection, a recording session or the previous window size.
  func workspaceTransition3() -> some View {
    transaction { $0.animation = nil }
      .transition(.asymmetric(insertion: .opacity, removal: .identity))
  }

  func settle3<Key: Equatable>(_ key: Key, _ kind: StudioMotion3 = .panel, travel: CGFloat = 4) -> some View {
    modifier(Settle3(key: key, kind: kind, travel: travel))
  }
  func motion3<Key: Equatable>(_ key: Key, _ kind: StudioMotion3 = .selection) -> some View {
    modifier(Discrete3(key: key, kind: kind))
  }
}

/// A finite camera movement measured in the same time base as the display link.
struct BlueprintFlight3 {
  let start: BlueprintViewport3
  let end: BlueprintViewport3
  let began: CFTimeInterval
  let duration: CFTimeInterval

  func sample(at timestamp: CFTimeInterval) -> (camera: BlueprintViewport3, finished: Bool) {
    guard duration > 0, timestamp < began + duration else { return (end, true) }
    return (start.interpolated(to: end, fraction: (timestamp - began) / duration), false)
  }
}

extension BlueprintViewport3 {
  func interpolated(to target: Self, fraction: CGFloat) -> Self {
    if fraction <= 0 { return self }
    if fraction >= 1 { return target }
    // Critically damped response normalized to land exactly at the end time.
    let t = 8 * Double(fraction)
    let value = CGFloat((1 - (1 + t) * exp(-t)) / (1 - 9 * exp(-8.0)))
    return Self(
      zoom: zoom + (target.zoom - zoom) * value,
      pan: CGPoint(x: pan.x + (target.pan.x - pan.x) * value,
                   y: pan.y + (target.pan.y - pan.y) * value))
  }
}

/// Only mounted while a camera move is active. On Mac the view follows its
/// window between displays. The same tick drives the nodes and cable Canvas.
@MainActor final class BlueprintTicks3: NSObject {
  var update: ((CFTimeInterval) -> Void)?
  private var link: CADisplayLink?

  #if os(macOS)
  func start(in view: NSView) {
    attach(view.displayLink(target: self, selector: #selector(tick)))
  }
  #else
  func start() {
    attach(CADisplayLink(target: self, selector: #selector(tick)))
  }
  #endif

  private func attach(_ next: CADisplayLink) {
    link?.invalidate()
    link = next
    next.add(to: .main, forMode: .common)
  }
  @objc private func tick(_ sender: CADisplayLink) { update?(sender.targetTimestamp) }
  func stop() {
    link?.invalidate()
    link = nil
    update = nil
  }
}

#if os(macOS)
struct BlueprintDisplay3: NSViewRepresentable {
  let tick: (CFTimeInterval) -> Void
  func makeCoordinator() -> BlueprintTicks3 { BlueprintTicks3() }
  func makeNSView(context: Context) -> NSView {
    let view = NSView()
    context.coordinator.start(in: view)
    return view
  }
  func updateNSView(_ view: NSView, context: Context) { context.coordinator.update = tick }
  static func dismantleNSView(_ view: NSView, coordinator: BlueprintTicks3) { coordinator.stop() }
}
#else
struct BlueprintDisplay3: UIViewRepresentable {
  let tick: (CFTimeInterval) -> Void
  func makeCoordinator() -> BlueprintTicks3 { BlueprintTicks3() }
  func makeUIView(context: Context) -> UIView {
    context.coordinator.start()
    return UIView()
  }
  func updateUIView(_ view: UIView, context: Context) { context.coordinator.update = tick }
  static func dismantleUIView(_ view: UIView, coordinator: BlueprintTicks3) { coordinator.stop() }
}
#endif
