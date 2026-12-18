#if os(macOS)
  import Foundation

  enum Commands {
    static let help = """
      Bandroom CLI · macOS
        --cli catalog
        --cli studio --help
        --cli render [--from blank|rock|classical|canon|jade|stars|FILE.json] [--js FILE.js | --abc FILE.abc]
                     [--transcribe AUDIO] [--voice AUDIO] [--out DIRECTORY] [--stems 0,1,3|all]
        --cli live '{"action":"status"}'
        --cli apply FILE.js|FILE.abc [--play]
        --cli push FILE.json [--play]
      Use - instead of a script filename for stdin. Running without --out validates and prints a summary.
      Export creates song.json, mix.wav, score.mid and optional stems. Use a new folder for each version.
      """
    static func printJSON(_ value: Any) throws {
      let bytes = try JSONSerialization.data(
        withJSONObject: value, options: [.sortedKeys, .withoutEscapingSlashes])
      FileHandle.standardOutput.write(bytes + Data([10]))
    }
    static func bytes(_ path: String) throws -> Data {
      if path == "-" { return FileHandle.standardInput.readDataToEndOfFile() }
      let url = URL(fileURLWithPath: path)
      guard (try url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0) <= 140_000_000 else {
        throw ScoreError("File too large")
      }
      return try Data(contentsOf: url)
    }
    static func project(_ name: String) throws -> Song {
      switch name {
      case "blank": return Song()
      case "rock": return .rock()
      case "classical": return .classical()
      case "jade": return try .jade()
      case "canon": return .canon()
      case "stars": return .demo(true)
      default: return try Song.read(bytes(name))
      }
    }
    static func script(_ path: String, _ a: Song, _ abc: Bool) throws -> Song {
      guard let code = String(data: try bytes(path), encoding: .utf8) else {
        throw ScoreError("Expected UTF-8")
      }
      return try ScoreScript.run(code, on: a, abc: abc)
    }
    static func live(_ request: [String: Any]) throws -> [String: Any] {
      let result = try LiveControl.request(request)
      guard result["ok"] as? Bool == true else {
        throw ScoreError(result["error"] as? String ?? "Live request failed")
      }
      return result
    }
    static func main(_ args: [String]) throws {
      guard let cmd = args.first else {
        print(help)
        return
      }
      switch cmd {
      case "studio": try Runner3.main(Array(args.dropFirst()))
      case "catalog":
        let pedals: [[String: Any]] = EffectKind.allCases.map {
          [
            "id": $0.rawValue, "zh": $0.title(false), "parameters": $0.labels(true),
            "defaults": $0.defaults,
          ]
        }
        let presets: [[String: Any]] = GuitarRig.presets.enumerated().map {
          ["index": $0.offset, "en": $0.element.1, "zh": $0.element.0]
        }
        let pianos = PianoVoice.allCases.map {
          ["id": $0.rawValue, "zh": $0.title(false), "en": $0.title(true)]
        }
        try printJSON([
          "rooms": Hall.presets.enumerated().map {
            ["index": $0.offset, "zh": $0.element.0, "en": $0.element.1] as [String: Any]
          },
          "instruments": ScoreScript.instruments, "pianos": pianos, "effects": pedals,
          "presets": presets, "guitars": GuitarSource.allCases.map(\.rawValue),
        ])
      case "live":
        guard args.count == 2,
          let req = try JSONSerialization.jsonObject(with: Data(args[1].utf8)) as? [String: Any]
        else { throw ScoreError(help) }
        try printJSON(live(req))
      case "apply", "push":
        guard args.count == 2 || (args.count == 3 && args[2] == "--play") else {
          throw ScoreError(help)
        }
        var s: Song
        if cmd == "apply" {
          let state = try live(["action": "project"])
          guard var raw = state["song"] as? [String: Any] else { throw ScoreError("No live song") }
          // Placeholder for validating the unchanged live take, which never crosses the socket.
          raw["voice"] = ""
          s = try script(
            args[1], Song.read(JSONSerialization.data(withJSONObject: raw)),
            args[1].lowercased().hasSuffix(".abc"))
        } else {
          s = try project(args[1])
        }
        if cmd == "push" && s.voice != nil {
          throw ScoreError("Open projects with recorded voice in the app.")
        }
        s.voice = nil
        let payload = try JSONSerialization.jsonObject(with: JSONEncoder().encode(s))
        let response = try live(["action": "apply", "song": payload])
        try printJSON(args.contains("--play") ? live(["action": "play"]) : response)
      case "render":
        var options = [String: String]()
        var p = 1
        while p < args.count {
          guard p + 1 < args.count,
            ["--from", "--js", "--abc", "--out", "--stems", "--transcribe", "--voice"].contains(
              args[p]), options[args[p]] == nil
          else { throw ScoreError(help) }
          options[args[p]] = args[p + 1]
          p += 2
        }
        guard options["--abc"] == nil || options["--js"] == nil else { throw ScoreError(help) }
        var s = try project(options["--from"] ?? "blank")
        if let path = options["--voice"] {
          let data = try bytes(path)
          let samples = try decode(data)
          s.voice = data
          s.events.removeAll { $0.t == 4 }
          let length = min(s.bars * 16, Int(ceil(Double(samples.count) / 44100 / s.step)))
          s.events.append(Note(t: 4, n: 0, s: 0, d: length, v: 112))
        }
        if let path = options["--transcribe"] {
          let samples = try decode(bytes(path), hz: 16000)
          let notes = melody(samples, 0, s.step, s.bars * 16)
          guard !notes.isEmpty else { throw ScoreError("No stable melody found") }
          s.events.removeAll { $0.t == 0 }
          s.events += notes
        }
        if let path = options["--js"] ?? options["--abc"] {
          s = try script(path, s, options["--abc"] != nil)
        }
        let data = try JSONEncoder().encode(s)
        s = try Song.read(data)
        if let v = s.voice { _ = try decode(v) }
        let used = Set(s.events.map(\.t)).sorted()
        var result: [String: Any] = [
          "ok": true, "title": s.title, "bpm": s.bpm, "bars": s.bars, "events": s.events.count,
          "seconds": Double(s.bars * 16) * s.step, "tracks": used,
        ]
        if let dest = options["--out"] {
          let dir = URL(fileURLWithPath: dest, isDirectory: true)
          var stems = [Int]()
          if let arg = options["--stems"] {
            if arg == "all" {
              stems = used
            } else {
              for value in arg.components(separatedBy: ",") {
                guard let t = Int(value), used.contains(t), !stems.contains(t) else {
                  throw ScoreError("Empty or invalid stem " + value)
                }
                stems.append(t)
              }
            }
          }
          let fm = FileManager.default
          let names = ["song.json", "mix.wav", "score.mid"] + stems.map { "track-\($0).wav" }
          for name in names where fm.fileExists(atPath: dir.appendingPathComponent(name).path) {
            throw ScoreError("Output exists. Choose a new directory.")
          }
          try fm.createDirectory(at: dir, withIntermediateDirectories: true)
          try data.write(to: dir.appendingPathComponent(names[0]), options: .withoutOverwriting)
          try s.wav().write(to: dir.appendingPathComponent(names[1]), options: .withoutOverwriting)
          try s.midi().write(to: dir.appendingPathComponent(names[2]), options: .withoutOverwriting)
          for t in stems {
            try s.wav(t).write(
              to: dir.appendingPathComponent("track-\(t).wav"), options: .withoutOverwriting)
          }
          result["files"] = names.map { dir.appendingPathComponent($0).path }
        } else if options["--stems"] != nil {
          throw ScoreError("Stems require --out")
        }
        try printJSON(result)
      case "help", "--help": print(help)
      default: throw ScoreError(help)
      }
    }
  }
#endif
