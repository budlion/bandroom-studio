import SwiftUI

/// Opening or cancelling the panel never installs a score.
struct TakeInsert3: View {
  @Environment(\.studioSkin) private var skin
  @ObservedObject var s: Studio
  @ObservedObject var d: Desk3
  @Environment(\.dismiss) private var dismiss
  @State private var revision: UUID
  @State private var cursor: Double
  @State private var bar: Int
  @State private var take: PerformanceTake3
  @State private var byBar = false
  @State private var failure = ""

  init(s: Studio, d: Desk3, take: PerformanceTake3) {
    self.s = s
    self.d = d
    _revision = State(initialValue: d.revision)
    _cursor = State(initialValue: d.at)
    _bar = State(initialValue: d.bar)
    _take = State(initialValue: take)
  }

  private var start: Double { byBar ? d.score.clock.start(of: bar) : cursor }
  private var stale: Bool { d.revision != revision || s.lastTake?.id != take.id }

  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      Label(s.l("插入演奏", "Insert take"), systemImage: "waveform.badge.plus")
        .font(.headline).foregroundStyle(skin.accent)
      ScrollView {
        VStack(alignment: .leading, spacing: 10) {
          Text(tr(d.score.title)).font(.title3.bold())
          ForEach(take.parts) { part in
            HStack {
              Text(tr(part.name))
              Spacer()
              if let clip = part.clips.first {
                Text(String(format: "%.2f s", clip.duration))
              } else {
                let count = part.notes.count
                Text(s.l("\(count) 个音符", count == 1 ? "1 note" : "\(count) notes"))
              }
            }.monospacedDigit()
          }
          Divider()
          Picker(s.l("插入位置", "Position"), selection: $byBar) {
            Text(s.l("当前光标", "Cursor")).tag(false)
            Text(s.l("指定小节", "Bar start")).tag(true)
          }.pickerStyle(.segmented)
          if byBar {
            Stepper(s.l("第 \(bar + 1) 小节", "Bar \(bar + 1)"), value: $bar, in: 0...(d.score.bars.count - 1))
          } else {
            let number = d.score.clock.bar(cursor) + 1
            Text(s.l("第 \(number) 小节", "Bar \(number)") + String(format: " · %.2f s", d.score.clock.seconds(cursor)))
              .monospacedDigit()
          }
          if take.parts.contains(where: { !$0.notes.isEmpty }) {
            Text(s.l("演奏速度 \(take.bpm) BPM。音符将跟随工程速度。", "Played at \(take.bpm) BPM. Notes follow project tempo."))
          }
          if take.parts.contains(where: { !$0.clips.isEmpty }) {
            Text(s.l("麦克风原音会嵌入工程，保持原时长。", "The original microphone audio is embedded at its recorded duration."))
          }
          Text(s.l("每件乐器新增一轨。必要时延长工程，可一步撤销。",
            "One new track per instrument. Adds bars if needed. One undo restores the project."))
          if d.score.parts.contains(where: \.solo) {
            Text(s.l("工程中有独奏轨。取消独奏后可听到新轨。", "Turn off Solo to hear the new tracks.")).bold()
          }
          if stale {
            Text(s.l("录音或工程已改变，请重新打开。", "Take or project changed. Reopen the insert panel.")).bold()
          } else if !failure.isEmpty {
            Text(displayStatus(failure)).bold().textSelection(.enabled)
          }
        }.frame(maxWidth: .infinity, alignment: .leading)
          .fixedSize(horizontal: false, vertical: true).font(.callout)
      }
      HStack {
        pad(s.l("取消", "Cancel"), "", false, 36) { dismiss() }.keyboardShortcut(.cancelAction)
        Spacer()
        pad(s.l("写入新轨", "Add tracks"), "waveform.badge.plus", true, 36) {
          do {
            try s.insertTake(take.id, revision: revision, at: start)
            dismiss()
          } catch { failure = error.localizedDescription }
        }.disabled(stale)
      }
    }.padding().background(skin.panel)
      .onChange(of: start) { _, _ in failure = "" }
      #if os(macOS)
        .frame(minWidth: 400, idealWidth: 480, minHeight: 340, idealHeight: 405)
      #endif
  }
}
