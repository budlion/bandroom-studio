import SwiftUI

/// Only discrete UI events use these timings. Audio, gestures and transport clocks stay synchronous.
enum StudioMotion3: CaseIterable {
  case press, selection, panel, navigation, camera, palette

  func seconds(reduced: Bool) -> Double {
    if reduced { return 0 }
    switch self {
    case .press: return 0.08
    case .selection: return 0.12
    case .panel: return 0.16
    case .navigation: return 0.18
    case .camera: return 0.20
    case .palette: return 0.22
    }
  }
  func curve(reduced: Bool) -> Animation? {
    guard !reduced else { return nil }
    let duration = seconds(reduced: false)
    return self == .palette || self == .navigation
      ? .easeInOut(duration: duration) : .easeOut(duration: duration)
  }
}

/// A press changes only the button face. The gesture and its layout keep their original bounds.
struct StudioPress3: ButtonStyle {
  @Environment(\.accessibilityReduceMotion) private var reduced
  func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .scaleEffect(configuration.isPressed && !reduced ? 0.966 : 1)
      .brightness(configuration.isPressed ? 0.065 : 0)
      .animation(StudioMotion3.press.curve(reduced: reduced), value: configuration.isPressed)
      .contentShape(Rectangle())
  }
}

private struct Settle3<Key: Equatable>: ViewModifier {
  @Environment(\.accessibilityReduceMotion) private var reduced
  let key: Key
  let kind: StudioMotion3
  let travel: CGFloat

  func body(content: Content) -> some View {
    // A triggered effect keeps a single live view, including focus, scroll positions and draft edits.
    let skip = reduced
    let distance = travel
    let duration = kind.seconds(reduced: skip)
    return content.keyframeAnimator(initialValue: 1.0, trigger: key) { view, progress in
      let remaining = skip ? 0 : (1 - progress)
      view.opacity(1 - 0.35 * remaining).offset(y: distance * remaining)
    } keyframes: { _ in
      MoveKeyframe(skip ? 1.0 : 0.0)
      CubicKeyframe(1.0, duration: max(0.001, duration))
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

extension View {
  func settle3<Key: Equatable>(_ key: Key, _ kind: StudioMotion3 = .panel, travel: CGFloat = 4) -> some View {
    modifier(Settle3(key: key, kind: kind, travel: travel))
  }
  func motion3<Key: Equatable>(_ key: Key, _ kind: StudioMotion3 = .selection) -> some View {
    modifier(Discrete3(key: key, kind: kind))
  }
}

/// The Canvas and SwiftUI nodes must receive the same camera for every intermediate frame.
extension BlueprintViewport3 {
  func interpolated(to target: Self, fraction: CGFloat) -> Self {
    if fraction <= 0 { return self }
    if fraction >= 1 { return target }
    let value = 1 - pow(1 - fraction, 3)
    return Self(
      zoom: zoom + (target.zoom - zoom) * value,
      pan: CGPoint(x: pan.x + (target.pan.x - pan.x) * value,
                   y: pan.y + (target.pan.y - pan.y) * value))
  }
}
