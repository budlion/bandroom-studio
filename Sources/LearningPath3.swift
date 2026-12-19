import SwiftUI

extension Lesson3 {
  static func related(tab: Int, instrument: Int) -> Lesson3 {
    switch tab {
    case 1: return .automation
    case 2: return .mix
    case 3: return .tempo
    case 4: return .record
    case 5: return [1,4].contains(instrument) ? .pedals : .tone
    case 6: return .reverb
    case 7: return .master
    default: return .place
    }
  }

  var stage: String {
    switch level {
    case 1: return tr("听和写", "Listen and write")
    case 2: return tr("节奏与平衡", "Time and balance")
    case 3: return tr("音色与空间", "Tone and space")
    default: return tr("完成合奏", "Build the ensemble")
    }
  }
}

/// This view never receives the user's Desk3. Only the requested output device and
/// the relevant topic pass through from the studio.
struct LearningPath3: View {
  let device: String
  var related: Lesson3 = .place
  @Environment(\.studioSkin) private var skin
  @Environment(\.dismiss) private var dismiss
  @AppStorage("studio.learn.v1.done") private var done = ""
  @AppStorage("studio.learn.v1.current") private var recent = ""
  @State private var attempt: LessonAttempt3?
  private var progress: LearningProgress3 { LearningProgress3(done) }
  private var resume: Lesson3? {
    if let last = Lesson3(rawValue: recent), !progress.completed.contains(last) { return last }
    return progress.next
  }

  private func open(_ lesson: Lesson3) {
    recent = lesson.id
    attempt = LessonAttempt3(lesson)
  }
  var body: some View {
    VStack(spacing: 12) {
      HStack {
        if attempt != nil {
          Button(tr("课程", "Lessons"), systemImage: "chevron.left") { attempt = nil }
        } else {
          Label(tr("学习中心", "Learning center"), systemImage: "book.fill").font(.headline)
        }
        Spacer()
        Text("\(progress.completed.count) / \(Lesson3.allCases.count)").monospacedDigit()
          .accessibilityLabel(tr("已完成 \(progress.completed.count) 课", "\(progress.completed.count) lessons completed"))
        Button(tr("关闭", "Close")) { dismiss() }
      }.frame(minHeight: 34)
      ProgressView(value: Double(progress.completed.count), total: Double(Lesson3.allCases.count))
        .tint(skin.accent)
      if let attempt {
        LessonExercise3(attempt: attempt, device: device, completed: {
          var record = progress
          record.completed.insert(attempt.lesson)
          done = record.storage
        }, retry: { open(attempt.lesson) }, advance: {
          if let next = progress.next { open(next) } else { self.attempt = nil }
        }, allDone: progress.next == nil)
        .id(attempt.baseline.id)
      } else {
        index
      }
    }.foregroundStyle(skin.text).padding(16)
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    #if os(macOS)
      .frame(minWidth: 570, idealWidth: 820, minHeight: 470, idealHeight: 640)
    #endif
    .background { skin.base.ignoresSafeArea() }
  }

  private var index: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 10) {
        Text(tr("从四小节开始", "Start with four bars")).font(.title2.bold())
        Text(tr("用练习曲试一试，随时可以重来。你的作品不会改变。",
          "Experiment on a practice score. Restart anytime. Your project stays untouched."))
          .font(.callout).fixedSize(horizontal: false, vertical: true)
        if let resume {
          pad((done.isEmpty && recent.isEmpty ? tr("开始", "Start") : tr("继续", "Continue"))
            + " · " + resume.title, "play.fill", true, 40) { open(resume) }
        } else {
          Label(tr("课程全部完成。选一课再练一次吧。", "All lessons complete. Pick any lesson to revisit."),
            systemImage: "checkmark.seal.fill").foregroundStyle(skin.accent)
        }
        if resume != related {
          Button(tr("当前工具练习 · ", "For this tool · ") + related.title) { open(related) }
            .buttonStyle(.plain).foregroundStyle(skin.accent).frame(minHeight: 36)
        }
        ForEach(1...4, id: \.self) { level in
          let lessons = Lesson3.allCases.filter { $0.level == level }
          Text("0\(level)   " + (lessons.first?.stage ?? ""))
            .font(.headline).foregroundStyle(skin.accent).padding(.top, 8)
          VStack(spacing: 0) {
            ForEach(lessons) { lesson in
              let earned = progress.completed.contains(lesson)
              Button { open(lesson) } label: {
                HStack(spacing: 12) {
                  Image(systemName: earned ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(earned ? skin.accent : skin.text.opacity(0.65))
                  Text(lesson.title)
                  Spacer()
                  Image(systemName: "chevron.right").font(.caption)
                }.padding(.horizontal, 12).frame(minHeight: 44).contentShape(Rectangle())
              }.buttonStyle(.plain)
                .accessibilityValue(earned ? tr("已完成", "Complete") : tr("待练习", "To practice"))
                .accessibilityIdentifier("learn." + lesson.id)
              if lesson != lessons.last { Divider().padding(.leading, 38) }
            }
          }.background(skin.panel, in: RoundedRectangle(cornerRadius: skin.radius))
        }
      }.frame(maxWidth: .infinity, alignment: .leading).padding(.trailing, 5)
    }
  }
}
