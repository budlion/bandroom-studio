import SwiftUI

struct RigSheet3: View {
  let part: Part3
  let apply: (Part3) -> Void
  @StateObject private var local = Studio(restore: false)
  @Environment(\.dismiss) var dismiss
  var body: some View {
    Blueprint(s: local).onAppear {
      local.song.rig = part.rig
      local.song.automation = false
      local.sheet = "blueprint"
    }.onChange(of: local.sheet) { _, value in
      if value.isEmpty {
        var p = part
        p.rig = local.song.rig
        apply(p)
        dismiss()
      }
    }.onDisappear { local.stop() }
  }
}
struct Script3: View {
  @ObservedObject var d: Desk3
  @Environment(\.dismiss) var dismiss
  @State private var code = """
    // 第 1 轨，8 拍渐强
    const p = studio.part(0)
    const end = studio.at(score.bars.length)
    studio.curve(0, "expression",
        [[0,0.45],[Math.min(end,8),1]], "smooth")
    """
  @State private var proposal: Opus?
  @State private var from: UUID?
  @State private var message = "先预览修改，再作为一次编辑应用。只运行自己审阅过的脚本。"
  @State private var busy = false
  var body: some View {
    VStack(alignment: .leading, spacing: 13) {
      HStack {
        Text("制作脚本  /  JavaScript").font(.title3.bold()).foregroundStyle(gold)
        Spacer()
        Button("关闭") { dismiss() }
      }
      Text("音轨与小节从 0 开始，时间以四分拍计。").font(.caption).foregroundStyle(.secondary)
      TextEditor(text: $code).font(.system(size: 14, design: .monospaced)).autocorrectionDisabled()
        .scrollContentBackground(.hidden)
        .padding(8).background(ink, in: RoundedRectangle(cornerRadius: 6)).disabled(busy)
        .onChange(of: code) { _, _ in
          proposal = nil
          message = "脚本已修改，请重新预览"
        }
      ScrollView {
        Text(message).frame(maxWidth: .infinity, alignment: .leading).textSelection(.enabled)
      }.frame(height: 104)
      HStack {
        pad("预览变更", "eye") { preview() }.disabled(busy)
        Spacer()
        pad("应用", "checkmark", true) {
          guard let proposal, d.revision == from else {
            message = "版本冲突，请重新预览"
            return
          }
          d.install(proposal)
          dismiss()
        }.disabled(proposal == nil || busy)
      }
    }.padding(20).frame(idealWidth: 750, idealHeight: 570).background(rgb(0x1d2521))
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
          let diff = next.differences(saved)
          message = diff.isEmpty ? "无变化" : diff.joined(separator: "\n")
        case .failure(let e):
          proposal = nil
          message = e.localizedDescription
        }
      }
    }
  }
}
struct Versions3: View {
  @ObservedObject var d: Desk3
  @Environment(\.dismiss) var dismiss
  @State private var proposal: Opus?
  @State private var note = "选择一个版本，查看相对于当前工程的改动。"
  @State private var item: URL?
  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      HStack {
        Text("工程版本库").font(.title2.bold()).foregroundStyle(gold)
        Spacer()
        pad("保存快照", "plus") { d.save(version: true) }
        Button("关闭") { dismiss() }
      }
      List(d.versions, id: \.self) { file in
        Button {
          item = file
          do {
            let next = try Opus.read(Files3.read(file))
            proposal = next
            note =
              ([next.title + " · \(next.parts.count) 轨 / \(next.noteCount) 音符"]
              + next.differences(d.score)).joined(separator: "\n")
          } catch {
            proposal = nil
            note = error.localizedDescription
          }
        } label: {
          Label(
            file.lastPathComponent == "previous.json"
              ? "上次自动备份" : file.deletingPathExtension().lastPathComponent,
            systemImage: file == item ? "checkmark.circle.fill" : "music.note.list"
          ).foregroundStyle(file == item ? gold : .white)
        }.buttonStyle(.plain)
      }.overlay { if d.versions.isEmpty { Text("点「保存快照」保留当前版本。").foregroundStyle(.secondary) } }
      ScrollView { Text(note).frame(maxWidth: .infinity, alignment: .leading) }.frame(height: 120)
      pad("恢复所选版本", "arrow.counterclockwise", true) {
        if let proposal {
          d.save(version: true)
          d.install(proposal)
          dismiss()
        }
      }.disabled(proposal == nil)
    }.padding(18).frame(idealWidth: 700, idealHeight: 540)
  }
}
