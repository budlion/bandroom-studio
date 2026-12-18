import SwiftUI
import UniformTypeIdentifiers

/// The library only manages installed recipes. The parent owns scope and approval.
struct PluginPanel3: View {
  var library = PluginLibrary3.local
  let ready: Bool
  let preview: (ArrangementPlugin3) -> Void
  @State private var inventory = PluginLibrary3.Inventory()
  @State private var importing = false
  @State private var remove: PluginLibrary3.Entry?
  @State private var problem = ""

  var body: some View {
    DisclosureGroup {
      VStack(alignment: .leading, spacing: 9) {
        Text(tr("只处理所选音符。插件不能运行脚本、访问设备或写入工程。",
          "Selected notes only. These plug-ins cannot run scripts, access devices or write projects."))
          .font(.caption).foregroundStyle(.secondary)
        HStack {
          Button(tr("安装 JSON 插件", "Install JSON plug-in")) { importing = true }
          Button(tr("刷新", "Refresh")) { update() }
        }
        Button(tr("试听内置示例 · Chamber Pulse", "Preview example · Chamber Pulse")) {
          do { preview(try ArrangementPlugin3.example()) } catch { problem = error.localizedDescription }
        }.disabled(!ready)
        if !problem.isEmpty { Text(problem).foregroundStyle(.red).textSelection(.enabled) }
        ForEach(inventory.rejected, id: \.self) { file in
          Text(tr("已忽略无效或冲突的文件 ", "Skipped invalid or conflicting file ") + file)
            .font(.caption)
        }
        ForEach(inventory.entries) { entry in
          Divider()
          let item = entry.plugin
          Toggle(isOn: Binding(get: { entry.enabled }, set: { enabled in
            if enabled != entry.enabled { update { try library.toggle(entry) } }
          })) {
            Text(item.name + " · v\(item.version)").font(.headline)
          }
          Text(item.id).font(.caption.monospaced()).textSelection(.enabled)
          Text(item.steps.map { step in
            let kind: String
            switch step.op {
            case .velocity: kind = tr("力度", "Velocity")
            case .gate: kind = tr("时值 %", "Length %")
            case .delay: kind = tr("延迟 ms", "Delay ms")
            case .transpose: kind = tr("移调", "Transpose")
            }
            return "\(kind) \(step.value) · \(step.offset + 1)/\(step.every)"
          }.joined(separator: "     ")).font(.caption)
          HStack {
            Button(tr("生成插件试听", "Preview plug-in")) { preview(item) }
              .disabled(!ready || !entry.enabled)
            Button(tr("移除", "Remove"), role: .destructive) { remove = entry }
          }
        }
      }.frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 6)
    } label: {
      Label(tr("编曲插件", "Arrangement plug-ins"), systemImage: "puzzlepiece.extension")
    }
    .onAppear { update() }
    .fileImporter(isPresented: $importing, allowedContentTypes: [.json]) { result in
      update {
        let file = try result.get()
        let access = file.startAccessingSecurityScopedResource()
        defer { if access { file.stopAccessingSecurityScopedResource() } }
        try library.install(ArrangementPlugin3.read(file))
      }
    }
    .confirmationDialog(tr("移除编曲插件？", "Remove arrangement plug-in?"),
      isPresented: Binding(get: { remove != nil }, set: { if !$0 { remove = nil } }),
      presenting: remove) { entry in
      Button(tr("移除 ", "Remove ") + entry.plugin.name, role: .destructive) {
        update { try library.remove(entry) }
      }
    }
  }

  private func update(_ action: () throws -> Void = {}) {
    do {
      try action()
      inventory = try library.discover()
      problem = ""
    } catch {
      inventory = (try? library.discover()) ?? .init()
      problem = error.localizedDescription
    }
  }
}
