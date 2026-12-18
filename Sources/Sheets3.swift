import SwiftUI

struct RigSheet3: View {
  let part: Part3
  let apply: (Part3) -> Void
  let close: () -> Void
  @StateObject private var local = Studio(restore: false)
  @State private var ready = false
  var body: some View {
    Group {
      if ready { Blueprint(s: local) }
      else { Color.clear }
    }.onAppear {
      local.song.rig = part.rig
      local.song.automation = false
      local.sheet = "blueprint"
      ready = true
    }.onChange(of: local.sheet) { _, value in
      if value.isEmpty {
        var p = part
        p.rig = local.song.rig
        apply(p)
        close()
      }
    }.onDisappear { local.stop() }
  }
}
struct Script3: View {
  @ObservedObject var d: Desk3
  @Environment(\.studioSkin) private var skin
  @Environment(\.dismiss) var dismiss
  @State private var strudel = false
  @State private var pattern = Strudel3.example
  @State private var code = """
    // \(tr("第 1 轨，8 拍渐强", "Track 1, crescendo over 8 beats"))
    const p = studio.part(0)
    const end = studio.at(score.bars.length)
    studio.curve(0, "expression",
        [[0,0.45],[Math.min(end,8),1]], "smooth")
    """
  @State private var proposal: Opus?
  @State private var from: UUID?
  @State private var message = tr(
    "先预览修改，再作为一次编辑应用。只运行自己审阅过的脚本。",
    "Preview changes and apply them as a single edit. Only run scripts you have reviewed.")
  @State private var busy = false
  var body: some View {
    VStack(alignment: .leading, spacing: 13) {
      HStack {
        Picker(tr("脚本", "Script"), selection: $strudel) {
          Text("JavaScript").tag(false)
          Text("Strudel").tag(true)
        }.labelsHidden().pickerStyle(.segmented).frame(maxWidth: 290).disabled(busy)
        Spacer()
        Button(tr("关闭", "Close")) { dismiss() }
      }
      if strudel { StrudelPanel3(d: d, code: $pattern) } else {
      Text(tr("音轨与小节从 0 开始，时间以四分拍计。", "Tracks and bars start at 0. One beat is a quarter note."))
        .font(.caption).foregroundStyle(.secondary)
      TextEditor(text: $code).font(.system(size: 14, design: .monospaced)).autocorrectionDisabled()
        .scrollContentBackground(.hidden)
        .padding(8).background(skin.base, in: RoundedRectangle(cornerRadius: 6)).disabled(busy)
        .onChange(of: code) { _, _ in
          proposal = nil
          message = tr("脚本已修改，请重新预览", "Script changed. Preview again.")
        }
      ScrollView {
        Text(message).frame(maxWidth: .infinity, alignment: .leading).textSelection(.enabled)
      }.frame(height: 104)
      HStack {
        pad(tr("预览变更", "Preview changes"), "eye") { preview() }.disabled(busy)
        Spacer()
        pad(tr("应用", "Apply"), "checkmark", true) {
          guard let proposal, d.revision == from else {
            message = tr("版本冲突，请重新预览", "The project changed. Preview again.")
            return
          }
          d.install(proposal)
          dismiss()
        }.disabled(proposal == nil || busy)
      }
      }
    }.padding(16).frame(idealWidth: 750, idealHeight: 570).background(
      skin == .classic ? rgb(0x1d2521) : skin.panel)
  }
  func preview() {
    busy = true
    let saved = d.score
    let source = code
    from = d.revision
    DispatchQueue.global(qos: .userInitiated).async {
      let result = Result { try saved.scripted(source) }
      DispatchQueue.main.async {
        busy = false
        switch result {
        case .success(let next):
          proposal = next
          let diff = next.differences(saved, english: StudioLanguage.shared.english)
          message = diff.isEmpty ? tr("无变化", "No changes") : diff.joined(separator: "\n")
        case .failure(let e):
          proposal = nil
          message = tr(e.localizedDescription)
        }
      }
    }
  }
}
struct Versions3: View {
  @ObservedObject var d: Desk3
  @Environment(\.studioSkin) private var skin
  @Environment(\.dismiss) var dismiss
  @State private var proposal: Opus?
  @State private var note = tr(
    "选择一个版本，查看相对于当前工程的改动。", "Select a version to compare it with the current project.")
  @State private var item: URL?
  private func sizeText(_ bytes: Int64) -> String {
    ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
  }
  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      HStack {
        Text(tr("工程版本库", "Project versions")).font(.title2.bold()).foregroundStyle(skin.accent)
        Spacer()
        pad(tr("保存快照", "Save snapshot"), "plus") { d.save(version: true) }
        Button(tr("关闭", "Close")) { dismiss() }
      }
      let bytes = d.storage.values.reduce(0, +)
      let saved = d.storage["current.json"] ?? 0
      Text(tr("当前工程 ", "Current project ") + sizeText(saved) + "  ·  "
        + tr("含所有备份 ", "Including all backups ") + sizeText(bytes))
        .font(.caption.monospacedDigit()).onAppear { d.updateStorage() }
      List(d.versions, id: \.self) { file in
        Button {
          item = file
          do {
            let next = try Opus.read(Files3.read(file))
            proposal = next
            let counts = tr(
              "\(next.parts.count) 轨 / \(next.noteCount) 音符",
              "Tracks \(next.parts.count) / Notes \(next.noteCount)")
            let changes = next.differences(d.score, english: StudioLanguage.shared.english)
            note = ([tr(next.title) + " · " + counts] + changes).joined(separator: "\n")
          } catch {
            proposal = nil
            note = tr(error.localizedDescription)
          }
        } label: {
          HStack {
            Label(
            file.lastPathComponent == "previous.json"
              ? tr("上次自动备份", "Previous autosave") : file.deletingPathExtension().lastPathComponent,
            systemImage: file == item ? "checkmark.circle.fill" : "music.note.list"
          ).foregroundStyle(file == item ? skin.accent : skin.text)
            Spacer()
            if let bytes = d.storage[file.lastPathComponent] {
              Text(sizeText(bytes)).font(.caption.monospacedDigit())
            }
          }
        }.buttonStyle(.plain)
      }.overlay {
        if d.versions.isEmpty {
          Text(tr("点「保存快照」保留当前版本。", "Click Save snapshot to keep the current version."))
            .foregroundStyle(.secondary)
        }
      }
      ScrollView { Text(note).frame(maxWidth: .infinity, alignment: .leading) }.frame(height: 120)
      pad(tr("恢复所选版本", "Restore selected version"), "arrow.counterclockwise", true) {
        if let proposal {
          d.save(version: true)
          d.install(proposal)
          dismiss()
        }
      }.disabled(proposal == nil)
    }.padding(18).frame(idealWidth: 700, idealHeight: 540)
  }
}
