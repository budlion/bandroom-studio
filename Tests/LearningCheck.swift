import SwiftUI

extension IdeasCheck {
  static func learningChecks() throws {
    let progress = LearningProgress3("obsolete,select,listen,listen")
    try check(progress.storage == "listen,select" && progress.next == .place, "resume across removed or repeated lessons")
    try check(LearningProgress3(Lesson3.allCases.map(\.id).joined(separator: ",")).next == nil, "all lessons complete")
    try check(Lesson3.related(tab: 5, instrument: 1) == .pedals && Lesson3.related(tab: 2, instrument: 0) == .mix,
      "route the current Studio tool to practice")
    let independent = Desk3(vault: nil)
    let original = independent.score, revision = independent.revision
    for lesson in Lesson3.allCases {
      let task = LessonAttempt3(lesson)
      let d = task.desk()
      _ = try d.score.checked()
      try check(!task.achieved(in: d) && !task.achieved(in: independent), "no automatic pass for \(lesson.id)")
      switch lesson {
      case .listen:
        d.at = 4
        try check(!task.achieved(in: d), "seeking alone does not count as playback")
        d.playing = true
      case .select:
        d.focus = d.score.parts[1].id
        d.update { $0.parts[0].solo = true; $0.parts[1].solo = true }
        try check(!task.achieved(in: d), "soloing both is not isolating guitar")
        d.update { $0.parts[0].solo = false }
      case .place:
        d.change { $0.notes.append(Tone3(pitch: 60, start: 6, duration: 0.5)) }
        try check(!task.achieved(in: d), "wrong bar does not count")
        d.change { $0.notes.append(Tone3(pitch: 60, start: 2, duration: 0.5)) }
      case .undo: d.history(false)
      case .mix: d.change { $0.volume = 0.55 }
      case .pan:
        d.change { $0.pan = -0.25 }
        try check(!task.achieved(in: d), "panning left does not move guitar right")
        d.change { $0.pan = 0.25 }
      case .tempo: d.update { $0.bars[0].bpm = 90; $0.bars[0].endBPM = 90 }
      case .automation: d.change { $0.curves["volume"] = [Knot3(beat: 1, value: 0.45)] }
      case .tone: d.change { $0.piano = .felt }
      case .reverb: d.change { $0.sendA = 0.46 }
      case .pedals:
        d.change { $0.rig.output = 0.3 }
        try check(!task.achieved(in: d), "changing master output is not a pedal adjustment")
        d.change { $0.rig.pedals[0].values[0] = 0.72 }
      case .compare:
        let request = RigRequest3(revision: d.revision, track: d.focus, cursor: 0, first: 0, a: 0, b: 2)
        d.install(try request.projects(d.score)[1])
      case .strudel:
        let candidate = try Strudel3.read(Data(#"s("bd ~ sd ~")"#.utf8), cycles: 1, into: d.score)
        d.install(candidate)
      case .plugins:
        d.change { $0.notes[0].velocity = 56 }
        try check(!task.achieved(in: d), "an arbitrary piano edit is not Chamber Pulse")
        d.history(false)
        let candidate = try ArrangementHost3.plan(ArrangementPlugin3.example(), source: d.score,
          scope: task.scope(d.revision))
        try d.adopt(candidate, auditioned: candidate.id)
      case .record:
        let recorder = try PhraseRecording3(selection: PhraseSelection3(d), instrument: 0, playbackStart: 1)
        recorder.touch(1, pitch: 60, at: recorder.origin)
        let take = try recorder.finish(at: recorder.end)
        try d.insertPhrase(take, auditioned: take.id)
      case .master: d.update { $0.master.gainDB = -3 }
      }
      try check(d.error.isEmpty && task.achieved(in: d), "goal reached \(lesson.id)")
      let retry = LessonAttempt3(lesson)
      try check(!retry.achieved(in: d) && !retry.achieved(in: retry.desk()), "fresh retry \(lesson.id)")
      d.save(version: true, now: true)
      d.stop()
    }
    try check(independent.score == original && independent.revision == revision && independent.undo.isEmpty,
      "practice does not edit the active desk")
  }

  static func learningSnapshots() throws {
    let original = StudioLanguage.shared.english
    defer { StudioLanguage.shared.english = original }
    StudioLanguage.shared.english = true
    try snapshot("Learn-Path", LearningPath3(device: ""), 820, 640)
    StudioLanguage.shared.english = false
    try snapshot("Learn-ZH", LearningPath3(device: "", related: .pan), 670, 620)
    StudioLanguage.shared.english = true
    for lesson in [Lesson3.listen, .place, .mix, .tempo, .automation, .plugins] {
      let view = LessonExercise3(attempt: LessonAttempt3(lesson), device: "", completed: {},
        retry: {}, advance: {}, allDone: false)
      try snapshot("Learn-" + lesson.id, view.padding(), 760, 560)
    }
  }
}
