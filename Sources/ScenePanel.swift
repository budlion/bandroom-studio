import SwiftUI

/// Edit the cue's position/name separately from its sound. A selected cue never
/// follows changes to the live pedalboard until the user explicitly replaces it.
struct ScenePanel: View {
  @Environment(\.studioSkin) private var skin
  @ObservedObject var s: Studio
  @State private var selected: UUID?
  @State private var cursor = 0
  @State private var name = ""
  @State private var pending: Action?
  @State private var notice = ""
  @State private var reveal: UUID?
  @State private var focusEditor = false
  @State private var auditioned = false

  private enum Action {
    case replace(UUID)
    case remove(UUID)
    var removing: Bool {
      if case .remove = self { return true }
      return false
    }
    var id: UUID {
      switch self {
      case .replace(let id), .remove(let id): return id
      }
    }
  }

  private var cues: [RigScene] { s.song.scenes }
  private var lastStep: Int { max(0, s.song.bars * 16 - 1) }
  private var step: Int { min(lastStep, max(0, cursor)) }
  private var bar: Int { step / 16 }
  private var choice: RigScene? { cues.first { $0.id == selected } }
  private var occupied: RigScene? { cues.first { $0.step == step } }
  private var maximum: Int { min(128, lastStep + 1) }
  private var trimmed: String {
    String(name.trimmingCharacters(in: .whitespacesAndNewlines).prefix(32))
  }
  private var collision: Bool { occupied != nil && occupied?.id != selected }
  private var atLimit: Bool { cues.count >= maximum }
  private func location(_ n: Int) -> String {
    String(format: "%02d.%d.%d", n / 16 + 1, n % 16 / 4 + 1, n % 4 + 1)
  }

  private func choose(_ scene: RigScene, scroll: Bool = true) {
    selected = scene.id
    name = scene.name
    cursor = scene.step
    notice = ""
    if scroll { reveal = scene.id }
  }
  private func newCue() {
    let end = lastStep + 1
    let taken = Set(cues.map(\.step))
    let available = (0..<end).map { (step + $0) % end }.filter { !taken.contains($0) }
    guard !atLimit, let free = available.first(where: { $0 % 16 == 0 }) ?? available.first else {
      return
    }
    focusEditor = true
    cursor = free
    name = ""
    selected = nil
    notice = ""
  }
  private func activate(_ target: Int) {
    cursor = min(lastStep, max(0, target))
    notice = ""
    if selected == nil, let scene = occupied { choose(scene, scroll: false) }
  }
  private func change(_ scenes: [RigScene]) -> Bool {
    guard scenes.count <= 128, Set(scenes.map(\.step)).count == scenes.count,
      scenes.allSatisfy({ (0...lastStep).contains($0.step) && $0.rig.valid })
    else {
      notice = s.l("请检查小节位置和蓝图。", "Check the cue positions and rigs.")
      return false
    }
    s.stop()
    s.snapshot()
    s.song.scenes = scenes.sorted { $0.step < $1.step }
    return true
  }
  private func save() {
    guard !collision else { return }
    var entries = cues
    if let scene = choice, let i = entries.firstIndex(where: { $0.id == scene.id }) {
      entries[i].step = step
      entries[i].name = trimmed.isEmpty ? scene.name : trimmed
      guard change(entries) else { return }
      choose(entries[i])
      notice = s.l("已更新位置与名称", "Position and name updated")
    } else if !atLimit {
      let title = trimmed.isEmpty ? s.l("快照 ", "Cue ") + location(step) : trimmed
      let scene = RigScene(step: step, name: title, rig: s.song.rig)
      guard change(entries + [scene]) else { return }
      choose(scene)
      notice = s.l("已保存当前蓝图", "Current rig captured")
    }
  }
  private func confirm(_ task: Action) {
    var entries = cues
    guard let i = entries.firstIndex(where: { $0.id == task.id }) else { return }
    switch task {
    case .replace:
      entries[i].rig = s.song.rig
      guard change(entries) else { return }
      choose(entries[i])
      notice = s.l("已替换快照音色", "Cue sound replaced")
    case .remove:
      entries.remove(at: i)
      guard change(entries) else { return }
      if selected == task.id {
        selected = nil
        name = ""
      }
      notice = s.l("已删除快照", "Cue deleted")
    }
  }
  private func load(_ id: UUID) {
    guard let scene = cues.first(where: { $0.id == id }) else { return }
    s.stop()
    if scene.rig != s.song.rig {
      s.snapshot()
      s.song.rig = scene.rig
    }
    s.select(1, min(s.song.bars - 1, scene.step / 16))
    s.page = 0
    s.mode = 0
    s.showBoard = true
    s.sheet = ""
  }
  private var automation: Binding<Bool> {
    Binding(
      get: { s.song.automation },
      set: { on in
        guard on != s.song.automation else { return }
        s.stop()
        s.snapshot()
        s.song.automation = on
      })
  }
  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      HStack(spacing: 8) {
        Text(s.l("吉他效果编排", "Guitar cues")).font(.title3.bold()).foregroundStyle(skin.accent)
        Spacer()
        Toggle(s.l("启用", "On"), isOn: automation).toggleStyle(.switch).fixedSize()
        pad("", "xmark", false, 30) { s.sheet = "" }.accessibilityLabel(s.l("关闭", "Close"))
      }
      ScrollViewReader { proxy in
        ScrollView {
          VStack(alignment: .leading, spacing: 12) {
            liveRig
            editor.id("editor")
            HStack {
              Text(s.l("时间顺序", "Timeline")).font(.headline)
              Text("\(cues.count) / \(maximum)").monospacedDigit().foregroundStyle(
                skin.isLight ? skin.muted : Color.secondary)
              Spacer()
              pad(s.l("新快照", "New"), "plus", false, 28) { newCue() }.disabled(atLimit).opacity(
                atLimit ? 0.4 : 1)
            }
            if cues.isEmpty {
              Text(
                s.l(
                  "选好位置后保存当前蓝图。播放到该格时，吉他会切换到快照里的效果。",
                  "Capture a rig at a position. Playback switches to it at that step.")
              )
              .foregroundStyle(skin.isLight ? skin.muted : Color.secondary).fixedSize(
                horizontal: false, vertical: true)
            }
            LazyVStack(spacing: 6) {
              ForEach(cues) { scene in row(scene).id(scene.id) }
            }
          }.padding(3)
        }
        .onChange(of: focusEditor) { _, wantsEditor in
          if wantsEditor {
            proxy.scrollTo("editor", anchor: .top)
            focusEditor = false
          }
        }
        .onChange(of: reveal) { _, id in
          if let id {
            proxy.scrollTo(id, anchor: .center)
            reveal = nil
          }
        }
      }
    }
    .font(.system(size: 13)).padding(16)
    .frame(idealWidth: 670, maxWidth: 760, idealHeight: 616, maxHeight: 790)
    .background {
      if skin == .classic { gradient([0x302721, 0x191615, 0x141110]) } else { skin.base }
    }
    .preferredColorScheme(skin.scheme)
    .onAppear {
      cursor = min(lastStep, max(0, s.bar * 16))
      if let scene = occupied { choose(scene, scroll: false) }
    }
    .onDisappear { if auditioned && !s.running { s.stop() } }
    .onChange(of: s.song.bars) { _, _ in cursor = step }
    .onChange(of: cues.map(\.id)) { _, ids in
      if let id = selected, !ids.contains(id) {
        selected = nil
        name = ""
      }
    }
    .alert(
      pending?.removing == true ? s.l("删除快照？", "Delete cue?")
        : s.l("用当前蓝图替换音色？", "Replace this sound with the current rig?"),
      isPresented: Binding(get: { pending != nil }, set: { if !$0 { pending = nil } }),
      presenting: pending
    ) { task in
      Button(task.removing ? s.l("删除", "Delete") : s.l("替换", "Replace"), role: .destructive) {
        confirm(task)
      }
      Button(s.l("取消", "Cancel"), role: .cancel) {}
    } message: { task in
      let item = cues.first(where: { $0.id == task.id })
      Text(item.map { location($0.step) + "   " + $0.name } ?? "")
    }
  }
  private var liveRig: some View {
    VStack(alignment: .leading, spacing: 8) {
      HStack {
        Text(s.l("当前蓝图", "Current rig")).font(.headline)
        Text(s.song.rig.source.title(s.enMode)).foregroundStyle(skin.accent).lineLimit(1)
        Spacer()
        pad(s.l("试听", "Test"), "play.fill", false, 28) {
          s.stop()
          auditioned = true
          s.auditionRig()
        }
      }
      chain(s.song.rig)
      if !s.song.automation {
        Text(s.l("编排已关闭，播放时仅使用当前蓝图。", "Cues are off. Playback uses the current rig."))
          .foregroundStyle(skin.accent).font(.caption)
      }
    }.padding(10).background(
      skin == .classic ? .black.opacity(0.3) : skin.panel,
      in: RoundedRectangle(cornerRadius: skin.radius))
  }
  private func chain(_ rig: GuitarRig) -> some View {
    HStack(spacing: 5) {
      if rig.bypass || rig.pedals.isEmpty {
        Text(rig.bypass ? s.l("总旁通", "Bypass") : s.l("直通", "Dry")).foregroundStyle(
          skin.isLight ? skin.muted : Color.secondary)
      } else {
        ForEach(rig.pedals) { p in
          Text(p.kind.title(s.enMode)).font(.system(size: 11, weight: .bold)).padding(
            .horizontal, 7
          ).frame(height: 22)
            .foregroundStyle(Color.white)
            .background(rgb(p.kind.color), in: RoundedRectangle(cornerRadius: 4))
            .opacity(p.on ? 1 : 0.42)
        }
      }
    }.fixedSize().strip().frame(height: 26)
  }
  private var editor: some View {
    VStack(alignment: .leading, spacing: 9) {
      HStack {
        pad("", "chevron.left", false, 27) { activate(step - 16) }.disabled(bar == 0)
        Menu {
          ForEach(0..<s.song.bars, id: \.self) { i in
            Button("\(i+1)  " + s.song.chords[i]) { activate(i * 16 + step % 16) }
          }
        } label: {
          Text(s.l("小节 ", "Bar ") + "\(bar+1)").bold()
        }.fixedSize()
        pad("", "chevron.right", false, 27) { activate(step + 16) }.disabled(bar + 1 >= s.song.bars)
        Spacer()
        Text(location(step)).lcd(14)
      }
      HStack(spacing: 6) {
        ForEach(0..<4, id: \.self) { beat in beatCells(beat) }
      }
      Text(s.l("小节 · 拍 · 十六分格    金点表示已有快照", "Bar · Beat · Sixteenth     Gold dots mark cues"))
        .foregroundStyle(skin.isLight ? skin.muted : Color.secondary).font(.caption)
      TextField(s.l("快照名称", "Cue name"), text: $name).textFieldStyle(.roundedBorder)
        .onChange(of: name) { _, v in if v.count > 32 { name = String(v.prefix(32)) } }
      HStack(spacing: 7) {
        pad(
          choice == nil ? s.l("保存当前蓝图", "Capture rig") : s.l("更新位置与名称", "Update cue"), "checkmark",
          true, 31
        ) { save() }
        .disabled(collision || (choice == nil && atLimit))
        .opacity(collision || (choice == nil && atLimit) ? 0.4 : 1)
        if let scene = choice {
          pad(s.l("替换音色", "Replace sound"), "arrow.triangle.2.circlepath", false, 31) {
            pending = .replace(scene.id)
          }
        }
      }
      if collision {
        Text(s.l("此处已有快照，请选择空位或点击下方快照。", "Occupied. Pick an empty step or select its cue below."))
          .foregroundStyle(skin.accent)
      } else if !notice.isEmpty {
        Text(notice).font(.caption).foregroundStyle(skin.accent)
      }
    }
  }
  private func beatCells(_ beat: Int) -> some View {
    VStack(spacing: 3) {
      Text(s.l("第 \(beat+1) 拍", "Beat \(beat+1)")).font(.caption).foregroundStyle(
        skin.isLight ? skin.muted : Color.secondary)
      HStack(spacing: 2) {
        ForEach(0..<4, id: \.self) { sixteenth in
          let pos = bar * 16 + beat * 4 + sixteenth
          let current = step == pos
          let marked = cues.contains { $0.step == pos }
          Button {
            activate(pos)
          } label: {
            VStack(spacing: 2) {
              Text("\(sixteenth+1)").font(.system(size: 12, weight: .semibold, design: .monospaced))
              Circle().fill(marked ? (current ? skin.onAccent : skin.accent) : Color.clear).frame(
                width: 4, height: 4)
            }.frame(maxWidth: .infinity, minHeight: 32)
              .foregroundStyle(current ? skin.onAccent : skin.text)
              .background(
                current ? skin.accent : (skin == .classic ? rgb(0x453c34) : skin.surface),
                in: RoundedRectangle(cornerRadius: 3))
          }.buttonStyle(.plain).accessibilityLabel(location(pos))
        }
      }
    }
  }
  private func row(_ scene: RigScene) -> some View {
    let current = selected == scene.id
    return VStack(alignment: .leading, spacing: 5) {
      HStack(spacing: 6) {
        Button {
          choose(scene, scroll: false)
          focusEditor = true
        } label: {
          HStack(spacing: 7) {
            Text(location(scene.step)).monospacedDigit().foregroundStyle(skin.accent)
            Text(tr(scene.name)).font(.headline).lineLimit(1)
            Spacer(minLength: 0)
          }.frame(minHeight: 28).contentShape(Rectangle())
        }.buttonStyle(.plain)
        pad("", "play.fill", false, 28) {
          s.stop()
          auditioned = true
          s.auditionRig(scene.rig)
        }.accessibilityLabel(s.l("试听快照", "Preview"))
        pad(s.l("载入", "Load"), "", false, 28) { load(scene.id) }
        pad("", "trash", false, 28) { pending = .remove(scene.id) }.accessibilityLabel(
          s.l("删除快照", "Delete cue"))
      }
      HStack(spacing: 8) {
        Text(scene.rig.source.title(s.enMode)).font(.caption).foregroundStyle(
          skin.isLight ? skin.muted : Color.secondary)
        chain(scene.rig)
      }
    }.padding(8).background(
      current ? skin.accent.opacity(0.14) : (skin.isLight ? skin.panel : .black.opacity(0.25)),
      in: RoundedRectangle(cornerRadius: 6)
    )
    .overlay {
      RoundedRectangle(cornerRadius: 6).strokeBorder(
        current ? skin.accent : skin.outline.opacity(0.36))
    }
  }
}
