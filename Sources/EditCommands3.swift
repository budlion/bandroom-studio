import SwiftUI

/// Only an active document or editor can supply the menu's two inverse actions.
/// When no document owns the command, SwiftUI retains the platform's text actions.
struct EditTarget3 {
  let undoTitle: String
  let redoTitle: String
  let canUndo: Bool
  let canRedo: Bool
  let step: (Bool) -> Void

  static func score(_ desk: Desk3) -> Self {
    Self(undoTitle: desk.undoTitle, redoTitle: desk.redoTitle, canUndo: desk.canUndo, canRedo: desk.canRedo,
      step: { forward in
        guard !desk.modal && desk.error.isEmpty else { return }
        desk.history(forward)
      })
  }
  static func stage(_ studio: Studio) -> Self {
    Self(undoTitle: studio.undoTitle, redoTitle: studio.redoTitle,
      canUndo: studio.canUndo, canRedo: studio.canRedo,
      step: { forward in
        guard !studio.producing && studio.stageHistoryAvailable else { return }
        if forward { studio.redo() } else { studio.undo() }
      })
  }
}

private struct NativeTextKey3: FocusedValueKey { typealias Value = Bool }
private struct MusicCommandKey3: FocusedValueKey { typealias Value = EditTarget3 }
private struct GraphCommandKey3: FocusedValueKey { typealias Value = EditTarget3 }
private struct DraftCommandKey3: FocusedValueKey { typealias Value = EditTarget3 }

extension FocusedValues {
  var nativeText3: Bool? {
    get { self[NativeTextKey3.self] }
    set { self[NativeTextKey3.self] = newValue }
  }
  var musicEdits3: EditTarget3? {
    get { self[MusicCommandKey3.self] }
    set { self[MusicCommandKey3.self] = newValue }
  }
  var graphEdits3: EditTarget3? {
    get { self[GraphCommandKey3.self] }
    set { self[GraphCommandKey3.self] = newValue }
  }
  var draftEdits3: EditTarget3? {
    get { self[DraftCommandKey3.self] }
    set { self[DraftCommandKey3.self] = newValue }
  }
}

struct EditCommands3: SwiftUI.Commands {
  @FocusedValue(\.nativeText3) private var nativeText
  @FocusedValue(\.musicEdits3) private var document
  @FocusedValue(\.graphEdits3) private var graph
  @FocusedValue(\.draftEdits3) private var drafts

  var body: some SwiftUI.Commands {
    if nativeText != true, let target = graph ?? document {
      CommandGroup(replacing: .undoRedo) {
        Button(target.undoTitle) { target.step(false) }
          .keyboardShortcut("z", modifiers: .command).disabled(!target.canUndo)
        Button(target.redoTitle) { target.step(true) }
          .keyboardShortcut("z", modifiers: [.command, .shift]).disabled(!target.canRedo)
      }
    }
    // Keep ⌘Z for text. Draft operations have their own menu and touch controls.
    if let drafts {
      CommandGroup(after: .undoRedo) {
        Button(drafts.undoTitle) { drafts.step(false) }.disabled(!drafts.canUndo)
        Button(drafts.redoTitle) { drafts.step(true) }.disabled(!drafts.canRedo)
      }
    }
  }
}

/// Each entry owns one writable setting. Rewinding a theme change must leave
/// a sample rate chosen in another window untouched.
final class PreferenceHistory3: ObservableObject {
  private struct Value {
    let restore: () -> Void
    let read: () -> Self

    init<T>(_ binding: Binding<T>) {
      let value = binding.wrappedValue
      restore = { binding.wrappedValue = value }
      read = { Self(binding) }
    }
  }

  @Published private var commands = CommandHistory3<Value, Bool>(equivalent: { _, _ in false })

  func track<T: Equatable>(_ binding: Binding<T>) -> Binding<T> {
    Binding(get: { binding.wrappedValue }, set: { [weak self] value in
      guard binding.wrappedValue != value else { return }
      self?.commands.capture(Value(binding), label: true)
      binding.wrappedValue = value
    })
  }

  var target: EditTarget3 {
    EditTarget3(undoTitle: tr("撤销设置", "Undo setting"), redoTitle: tr("重做设置", "Redo setting"),
      canUndo: commands.undoAction != nil, canRedo: commands.redoAction != nil,
      step: { [weak self] in self?.step($0) })
  }

  private func step(_ forward: Bool) {
    guard let value = commands.next(forward: forward) else { return }
    commands.step(forward: forward, current: value.read(), validate: { _ in })?.restore()
  }
}
