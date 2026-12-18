#if os(macOS)
  import Foundation
  enum Runner3 {
    static let usage = """
      studio --from blank|demo|canon|jade|rock|FILE [--js FILE] [--expect SHA256]
             [--out NEW_DIRECTORY] [--stems all|0,1] [--rate 44100|48000|96000] [--bits 16|24|32]
             [--irA FILE] [--irB FILE] [--audio TRACK FILE BEAT] [--bank TRACK] [--zone TRACK FILE ROOT VELOCITY]
             [--only project|audio|score|mix] [--tail SECONDS] [--au-list | --instruments | --devices]
      studio --from FILE.strudel [--cycles 1..64] [--only project|mix] [--out NEW]
      studio --from PROJECT.json --strudel FILE [--cycles N] [--start-bar ZERO_BASED]
      studio --from PROJECT.json --only strudel|strudel-source --out NEW
      --devices     List audio inputs, outputs and MIDI sources without opening a recording session.
      --only mix    Write mix.wav alone. Incompatible with --stems.
      --only audio  Include the editable project, embedded media and report alongside the audio.
      --tail        Render 0–12 seconds of decay after the score (default 0, total at most 900).
      --remix       Add dry stems, A/B returns and premaster at 44.1 kHz float32. No --stems or --only mix.
      studio --from PROJECT.json --scope FIRST COUNT TRACKS --compare A.json B.json --out NEW
      studio --classify TEXT    Inspect a single direction using offline rules, without opening a project.
      studio --from PROJECT.json --scope FIRST COUNT TRACKS (zero-based, e.g. 48 4 2,5)
             [--context | --plan space|reply|soften|swell | --plan-text TEXT | --plugin FILE.plugin.json | --proposal PATCH.json]
             [--only mix --out NEW | --accept-proposal ID --only project --out NEW]
      """
    // Comparison emits only matched listening copies. The source and edits remain untouched.
    private static func compare(
      _ project: Opus, _ scope: Selection3, _ paths: (String, String), _ url: URL, _ destination: String
    ) throws {
      let fm = FileManager.default
      let dest = URL(fileURLWithPath: destination, isDirectory: true)
      guard !fm.fileExists(atPath: dest.path) else { throw OpusError("Choose a new output directory.") }
      func candidate(_ path: String, _ name: String) throws -> Candidate3 {
        let file = URL(fileURLWithPath: path)
        let attrs = try file.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey])
        guard path != "-", attrs.isRegularFile == true, let size = attrs.fileSize, size <= 1_048_576 else {
          throw OpusError("Each proposal must be a regular file of at most 1 MiB.")
        }
        return try Candidate3(project, scope, NoteProposal3.parse(Commands.bytes(path)), name: name)
      }
      let first = try candidate(paths.0, "A"), second = try candidate(paths.1, "B")
      guard first.id != second.id else { throw OpusError("Choose two different proposals.") }
      var ideas = [first, second]
      // Overlapping edits or a combination beyond 512 edits cannot be kept together.
      if let combined = try? first.merged(second, from: project) { ideas.append(combined) }
      let clips = try Audition3.render(project, ideas, matchFiles: true)
      for clip in clips {
        if let blocked = clip.blocked { throw OpusError(blocked) }
        guard clip.lufs.isFinite, clip.lufs > -70 else { throw OpusError("Cannot match this quiet take.") }
      }
      let temp = dest.deletingLastPathComponent().appendingPathComponent("Bandroom-Listen-" + UUID().uuidString)
      try fm.createDirectory(at: temp, withIntermediateDirectories: true)
      defer { try? fm.removeItem(at: temp) }
      let names = ["original", "A", "B", "AB"]
      var rows = [[String: Any]]()
      for (index, clip) in clips.enumerated() {
        let file = names[index] + ".wav"
        try clip.wav.write(to: temp.appendingPathComponent(file), options: .atomic)
        var entry: [String: Any] = [
          "file": file, "originalLUFS": clip.lufs, "appliedGain": Double(clip.gain), "seconds": clip.seconds,
        ]
        if index > 0 { entry["proposalId"] = ideas[index - 1].id }
        rows.append(entry)
      }
      let report: [String: Any] = [
        "schema": 1, "rate": 44100, "bits": 24, "clips": rows,
        "combined": ideas.count == 3, "targetLUFS": clips.map(\.lufs).min()!,
      ]
      let data = try JSONSerialization.data(withJSONObject: report, options: [.prettyPrinted, .sortedKeys])
      try data.write(to: temp.appendingPathComponent("comparison.json"), options: .atomic)
      guard try Files3.hash(Files3.read(url)) == scope.base else {
        throw OpusError("Project changed while rendering.")
      }
      try fm.moveItem(at: temp, to: dest)
      try Commands.printJSON(report)
    }
    static func execute(_ args: [String]) throws {
      if args.first == "--classify" {
        guard args.count == 2 else { throw OpusError(usage) }
        var info = ["engine": "rules"]
        switch PhrasePlanner3.inspect(args[1]) {
        case .recognized(let method):
          info["status"] = "recognized"
          info["direction"] = method.rawValue
        case .manual: info["status"] = "manual"
        case .clarify: info["status"] = "clarify"
        case .unknown: info["status"] = "unknown"
        }
        try Commands.printJSON(info)
        return
      }
      var source = "blank"
      var code: String?
      var patternFile: String?, cycles: Int?, startBar: Int?
      var out: String?
      var digest: String?
      var stems = ""
      var remix = false
      var selection: (Int, Int, String)?
      var plan, patch, accepted, plugin: String?
      var comparison: (String, String)?
      var context = false
      var rate = 44100
      var bits = 24
      var only: String?
      var tail: Double?
      var assets = [(kind: String, i: Int, path: String, q: Double, root: Int, vel: Int)]()
      var a = args.makeIterator()
      func require() throws -> String {
        guard let v = a.next() else { throw OpusError(usage) }
        return v
      }
      func number() throws -> Int {
        guard let n = Int(try require()) else { throw OpusError(usage) }
        return n
      }
      while let flag = a.next() {
        switch flag {
        case "--from": source = try require()
        case "--strudel":
          guard patternFile == nil else { throw OpusError(usage) }
          patternFile = try require()
        case "--cycles":
          guard cycles == nil else { throw OpusError(usage) }
          cycles = try number()
        case "--start-bar":
          guard startBar == nil else { throw OpusError(usage) }
          startBar = try number()
        case "--remix": remix = true
        case "--scope":
          guard selection == nil else { throw OpusError(usage) }
          selection = try (number(), number(), require())
        case "--plugin":
          guard plugin == nil else { throw OpusError(usage) }
          plugin = try require()
        case "--plan":
          guard plan == nil else { throw OpusError(usage) }
          plan = try require()
        case "--plan-text":
          guard plan == nil else { throw OpusError(usage) }
          switch PhrasePlanner3.inspect(try require()) {
          case .recognized(let method): plan = method.rawValue
          case .unknown: throw OpusError(PhrasePlanner3.unknown)
          case .clarify, .manual: throw OpusError(PhrasePlanner3.clarify)
          }
        case "--compare":
          guard comparison == nil else { throw OpusError(usage) }
          comparison = try (require(), require())
        case "--context": context = true
        case "--proposal": patch = try require()
        case "--accept-proposal": accepted = try require()
        case "--js": code = try require()
        case "--expect": digest = try require()
        case "--rate": rate = try number()
        case "--bits": bits = try number()
        case "--only":
          let mode = try require()
          guard only == nil, ["project", "audio", "score", "mix", "strudel", "strudel-source"].contains(mode)
          else { throw OpusError(usage) }
          only = mode
        case "--tail":
          guard tail == nil, let seconds = Double(try require()) else { throw OpusError(usage) }
          tail = seconds
        case "--out": out = try require()
        case "--stems":
          stems = try require()
          guard !stems.isEmpty else { throw OpusError(usage) }
        case "--bank": assets.append(("bank", try number(), "", 0, 0, 0))
        case "--irA", "--irB": assets.append((String(flag.suffix(1)), 0, try require(), 0, 0, 0))
        case "--zone":
          assets.append(("zone", try number(), try require(), 0, try number(), try number()))
        case "--audio":
          let i = try number()
          let file = try require()
          guard let q = Double(try require()), q.isFinite, q >= 0 else { throw Failure.invalid }
          assets.append(("audio", i, file, q, 0, 0))
        case "--devices":
          guard args.count == 1 else { throw OpusError(usage) }
          func ports(_ outputs: Bool) -> [[String: Any]] {
            AudioPort3.list(outputs: outputs).map { p in
              ["name": p.name, "channels": p.channels, "labels": p.labels, "rate": p.sampleRate]
            }
          }
          try Commands.printJSON([
            "audioInputs": ports(false), "audioOutputs": ports(true),
            "midiSources": Port3.midi().map(\.name),
          ] as [String: Any])
          return
        case "--au-list", "--instruments":
          guard args.count == 1 else { throw OpusError(usage) }
          try Commands.printJSON(
            Plugins3.list(instrument: flag == "--instruments").map {
              ["id": $0.id, "name": $0.name, "maker": $0.maker]
            })
          return
        case "--help":
          print(usage)
          return
        default: throw OpusError(usage)
        }
      }
      let mixOnly = only == "mix"
      let patternInput = URL(fileURLWithPath: source).pathExtension.lowercased() == "strudel"
      let patternOutput = only == "strudel" || only == "strudel-source"
      guard cycles == nil || patternInput || patternFile != nil, startBar == nil || patternFile != nil,
        !(patternInput && patternFile != nil),
        patternFile == nil || (code == nil && selection == nil && patch == nil && plan == nil),
        !patternOutput || (stems.isEmpty && !remix && assets.isEmpty)
      else { throw OpusError(usage) }
      let writesAudio = only == nil || only == "audio" || mixOnly
      guard [44100, 48000, 96000].contains(rate), [16, 24, 32].contains(bits),
        tail == nil || writesAudio, !mixOnly || stems.isEmpty,
        !remix || (writesAudio && !mixOnly && stems.isEmpty)
      else { throw OpusError(usage) }
      let old: Opus
      let url = URL(fileURLWithPath: source)
      let initial: Data?
      switch source {
      case "demo":
        old = try Opus.demo()
        initial = nil
      case "blank":
        old = Opus()
        initial = nil
      case "rock", "classical", "canon", "jade", "stars":
        old = try Opus.from(Commands.project(source)).checked()
        initial = nil
      default:
        let bytes = try patternInput ? Strudel3.bytes(url) : Files3.read(url)
        initial = bytes
        old = try patternInput ? Strudel3.read(bytes, cycles: cycles) : Opus.open(bytes, ext: url.pathExtension)
      }
      let hash = initial.map { Files3.hash($0) } ?? ""
      guard digest == nil || (!hash.isEmpty && digest == hash) else {
        throw OpusError("版本冲突，重新读取源文件后再应用")
      }
      var s = old
      if context || plan != nil || plugin != nil || patch != nil || accepted != nil || selection != nil || comparison != nil {
        guard let (first, count, tracks) = selection, let initial, url.pathExtension.lowercased() == "json",
          code == nil, assets.isEmpty, !remix, stems.isEmpty,
          [context, plan != nil, plugin != nil, patch != nil, comparison != nil].filter({ $0 }).count == 1
        else { throw OpusError(usage) }
        // A frozen project already has stable IDs. Do not convert templates at proposal time.
        s = try Opus.read(initial)
        let ids = try tracks.components(separatedBy: ",").map { t -> UUID in
          guard let i = Int(t), s.parts.indices.contains(i) else { throw OpusError(usage) }
          return s.parts[i].id
        }
        let scope = try Selection3(s, base: hash, first: first, count: count, tracks: Set(ids))
        if let comparison {
          guard let out, accepted == nil, only == nil, tail == nil, rate == 44100, bits == 24 else {
            throw OpusError(usage)
          }
          try compare(s, scope, comparison, url, out)
          return
        }
        if let plugin {
          guard out == nil, only == nil, accepted == nil, tail == nil else { throw OpusError(usage) }
          let data = try ArrangementPlugin3.read(URL(fileURLWithPath: plugin))
          let manifest = try ArrangementPlugin3.parse(data)
          let candidate = try ArrangementHost3.plan(manifest, source: s, scope: scope)
          try Commands.printJSON(JSONSerialization.jsonObject(with: JSONEncoder().encode(candidate.proposal)))
          return
        }
        if context || plan != nil {
          guard out == nil, only == nil, accepted == nil else { throw OpusError(usage) }
          if let plan, let method = Idea3(rawValue: plan) {
            let idea = try method.plan(s, in: scope)
            try Commands.printJSON(JSONSerialization.jsonObject(with: JSONEncoder().encode(idea.proposal)))
          } else if context {
            try Commands.printJSON(scope.context(s))
          } else { throw OpusError(usage) }
          return
        }
        guard let patch else { throw OpusError(usage) }
        let suggestion = try Candidate3(s, scope, NoteProposal3.parse(Commands.bytes(patch)), name: "Proposal")
        if out == nil, accepted == nil, only == nil {
          try Commands.printJSON(suggestion.summary())
          return
        }
        guard out != nil, (only == "project" && accepted == suggestion.id)
          || (mixOnly && accepted == nil && s.parts.allSatisfy({ $0.au == nil && $0.auInstrument == nil }))
        else { throw OpusError(usage) }
        s = suggestion.score
      }
      if let patternFile {
        s = try Strudel3.read(Strudel3.bytes(URL(fileURLWithPath: patternFile)),
          cycles: cycles, into: s, bar: startBar ?? 0)
      }
      if let code { s = try s.scripted(String(decoding: Commands.bytes(code), as: UTF8.self)) }
      for x in assets {
        guard s.parts.indices.contains(x.i), x.q <= s.length else { throw Failure.invalid }
        if x.kind == "bank" {
          let zones = Library3.zones(s.parts[x.i].instrument)
          guard !zones.isEmpty else { throw OpusError("请选择古筝或二胡") }
          s.parts[x.i].zones = zones
        } else {
          let path = URL(fileURLWithPath: x.path)
          try s.loadAudio(
            Files3.read(path), path.lastPathComponent, kind: x.kind, index: x.i, at: x.q,
            root: x.root, velocity: x.vel)
        }
      }
      _ = try s.checked()
      let duration = s.duration
      var report: [String: Any] = ["seconds": duration]
      if writesAudio {
        let frames = try Render3.frameCount(duration: duration, tail: tail ?? 0)
        report["audioSeconds"] = Double(Bounce3.wavFrames(frames, rate: rate)) / Double(rate)
        report["tailSeconds"] = tail ?? 0
        report["rate"] = rate
        report["bits"] = bits
      }
      if !mixOnly {
        report["sourceSHA256"] = hash
        report["title"] = s.title
        report["bars"] = s.bars.count
        report["notes"] = s.noteCount
        report["changes"] = s.differences(old)
        report["tracks"] = s.parts.enumerated().map { i, p in
          [
            "index": i, "id": p.id.uuidString, "name": p.name, "instrument": p.instrument,
            "zones": p.zones.count, "clips": p.clips.count, "notes": p.notes.count,
          ] as [String: Any]
        }
      }
      let pattern = try patternOutput ? Strudel3.export(s, original: only == "strudel-source") : nil
      if let pattern {
        report["strudelBytes"] = pattern.count
        report["exportMode"] = only
        report["scope"] = only == "strudel" ? "Notes and velocity only. No audio, mix or effects." : "Original import, before edits."
      }
      guard let out else {
        try Commands.printJSON(report)
        return
      }
      let fm = FileManager.default
      let dest = URL(fileURLWithPath: out, isDirectory: true)
      guard !fm.fileExists(atPath: dest.path) else { throw OpusError("输出目录已存在，请指定新目录") }
      let tmp = dest.deletingLastPathComponent().appendingPathComponent(
        "Bandroom-Exporting-" + UUID().uuidString)
      try fm.createDirectory(at: tmp, withIntermediateDirectories: true)
      defer { try? fm.removeItem(at: tmp) }
      func save(_ name: String, _ data: Data) throws {
        try data.write(to: tmp.appendingPathComponent(name), options: .atomic)
      }
      if let pattern {
        try save(only == "strudel-source" ? "original.strudel" : "notes.strudel", pattern)
      } else if !mixOnly { try save("project.json", s.data3()) }
      if only == nil || only == "score" {
        for key in ["mid", "musicxml", "staff", "number", "tab"] {
          let file = ["mid", "musicxml"].contains(key) ? "score." + key : key + ".html"
          try save(file, Files3.deliver(s, key))
        }
      }
      if writesAudio {
        func writeWave(_ id: UUID?, _ file: String) throws {
          let bounce = remix && id == nil
            ? try Render3.remix(s, to: tmp.appendingPathComponent("remix", isDirectory: true), tail: tail ?? 0)
            : try Render3.render(s, solo: id, tail: tail ?? 0)
          try save(file, bounce.wav(rate: rate, bits: bits))
          if id == nil {
            report["LUFS"] = bounce.lufs.isFinite ? bounce.lufs as Any : "silence"
            report["dBTP"] = bounce.peakDB.isFinite ? bounce.peakDB as Any : "silence"
          }
        }
        try writeWave(nil, "mix.wav")
        if !stems.isEmpty {
          let choices =
            stems == "all" ? s.parts.indices.map { String($0) } : stems.components(separatedBy: ",")
          for key in Set(choices) {
            guard let i = Int(key), s.parts.indices.contains(i) else { throw OpusError("分轨索引无效") }
            try writeWave(s.parts[i].id, String(format: "stem-%02d.wav", i))
          }
        }
      }
      if initial != nil, try Files3.hash(Files3.read(url)) != hash {
        throw OpusError("渲染时源文件已改变，取消提交")
      }
      if !mixOnly {
        try save(
          "report.json",
          JSONSerialization.data(withJSONObject: report, options: [.prettyPrinted, .sortedKeys]))
      }
      try fm.moveItem(at: tmp, to: dest)
      try Commands.printJSON(report)
    }
    static func main(_ args: [String]) throws {
      // Audio Unit instantiation can ask for callbacks on the main run loop.
      final class ResultBox: @unchecked Sendable { var result: Result<Void, Error>? }
      let box = ResultBox()
      DispatchQueue.global(qos: .userInitiated).async {
        let outcome = Result { try execute(args) }
        DispatchQueue.main.async { box.result = outcome }
      }
      while box.result == nil { RunLoop.current.run(until: Date().addingTimeInterval(0.005)) }
      try box.result?.get()
    }
  }
#endif
