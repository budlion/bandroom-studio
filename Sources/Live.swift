#if os(macOS)
  import Darwin
  import Foundation

  /// Opt-in, same-user IPC. One UTF-8 JSON object followed by LF per connection.
  /// Only start/stop and Studio mutations run on the main thread.
  final class LiveControl {
    typealias Message = [String: Any]
    static let shared = LiveControl()
    private static let limit = 2 * 1024 * 1024
    private let queue = DispatchQueue(label: "bandroom.live.io")
    private var listener: DispatchSourceRead?
    private weak var studio: Studio?
    private var lockFD: Int32 = -1
    private var path = ""
    private var generation = UUID()
    private var proposalsOnly = false
    private var key = 10_000

    private struct Problem: LocalizedError {
      let errorDescription: String?
      init(_ message: String) { errorDescription = message }
    }
    private static func error(_ message: String) -> Message { ["ok": false, "error": message] }
    private static func directory(create: Bool) throws -> String {
      let uid = geteuid()
      let dir =
        ProcessInfo.processInfo.environment["BANDROOM_SOCKET_DIR"] ?? "/private/tmp/Bandroom-\(uid)"
      guard dir.hasPrefix("/"), dir.utf8.count + 11 < 104 else {
        throw Problem("Invalid socket directory")
      }
      if create && mkdir(dir, 0o700) != 0 && errno != EEXIST {
        throw Problem("Cannot create private socket directory")
      }
      var item = stat()
      guard lstat(dir, &item) == 0 else { throw Problem("Live control is off") }
      guard item.st_uid == uid, (item.st_mode & S_IFMT) == S_IFDIR, item.st_mode & 0o777 == 0o700
      else {
        throw Problem("Socket directory must be owned by this user with mode 0700")
      }
      return dir
    }
    private static func openSocket() throws -> Int32 {
      let fd = socket(AF_UNIX, SOCK_STREAM, 0)
      guard fd >= 0 else { throw Problem("Cannot create socket") }
      do {
        try configure(fd)
        return fd
      } catch {
        close(fd)
        throw error
      }
    }
    private static func configure(_ fd: Int32) throws {
      var one: Int32 = 1
      guard fcntl(fd, F_SETFD, FD_CLOEXEC) == 0, fcntl(fd, F_SETFL, O_NONBLOCK) == 0,
        setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &one, socklen_t(MemoryLayout<Int32>.size)) == 0
      else { throw Problem("Cannot configure local socket") }
    }
    private static func verifyPeer(_ fd: Int32) throws {
      var uid = uid_t.max
      var gid = gid_t.max
      guard getpeereid(fd, &uid, &gid) == 0, uid == geteuid() else {
        throw Problem("Peer UID mismatch")
      }
    }
    private static func withAddress(
      _ path: String, _ f: (UnsafePointer<sockaddr>, socklen_t) -> Int32
    ) throws -> Int32 {
      var address = sockaddr_un()
      let bytes = Array(path.utf8) + [0]
      guard bytes.count <= MemoryLayout.size(ofValue: address.sun_path) else {
        throw Problem("Socket path too long")
      }
      address.sun_family = sa_family_t(AF_UNIX)
      address.sun_len = UInt8(2 + bytes.count)
      withUnsafeMutableBytes(of: &address.sun_path) { $0.copyBytes(from: bytes) }
      let length = socklen_t(address.sun_len)
      return withUnsafePointer(to: &address) {
        $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { f($0, length) }
      }
    }

    func start(_ s: Studio, proposalsOnly: Bool = false) throws {
      guard Thread.isMainThread else { throw Problem("Start from the app UI") }
      if listener != nil {
        guard self.proposalsOnly == proposalsOnly && studio === s else { throw Problem("Close the other session first.") }
        return
      }
      let dir = try Self.directory(create: true)
      let file = dir + "/live.sock"
      // A held exclusive lock distinguishes a stale socket from another running copy.
      let lock = open(
        dir + "/live.lock", O_CREAT | O_RDWR | O_NOFOLLOW | O_NONBLOCK | O_EXLOCK | O_CLOEXEC, 0o600
      )
      guard lock >= 0 else { throw Problem("Live control is already in use") }
      var fd: Int32 = -1
      var bound = false
      do {
        var item = stat()
        if lstat(file, &item) == 0 {
          guard item.st_uid == geteuid(), item.st_mode & S_IFMT == S_IFSOCK, unlink(file) == 0
          else {
            throw Problem("Unsafe socket path")
          }
        }
        fd = try Self.openSocket()
        guard try Self.withAddress(file, { Darwin.bind(fd, $0, $1) }) == 0 else {
          throw Problem("Cannot bind socket")
        }
        bound = true
        guard chmod(file, 0o600) == 0, listen(fd, 8) == 0 else {
          throw Problem("Cannot listen on socket")
        }
        let server = fd
        let token = UUID()
        let source = DispatchSource.makeReadSource(fileDescriptor: server, queue: queue)
        let slots = DispatchSemaphore(value: 4)
        source.setEventHandler { [weak self] in
          let client = Darwin.accept(server, nil, nil)
          guard client >= 0 else { return }
          guard slots.wait(timeout: .now()) == .success else {
            close(client)
            return
          }
          DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            defer {
              close(client)
              slots.signal()
            }
            self?.serve(client, token, proposalsOnly)
          }
        }
        source.setCancelHandler { close(server) }
        listener = source
        self.proposalsOnly = proposalsOnly
        studio = s
        generation = token
        path = file
        lockFD = lock
        source.resume()
      } catch {
        if fd >= 0 { close(fd) }
        if bound { unlink(file) }
        close(lock)
        throw error
      }
    }
    func stop() {
      if !Thread.isMainThread {
        DispatchQueue.main.async { self.stop() }
        return
      }
      guard let active = listener else { return }
      generation = UUID()
      if proposalsOnly { studio?.desk?.closeInvitation() }
      proposalsOnly = false
      studio = nil
      listener = nil
      active.cancel()
      unlink(path)
      close(lockFD)
      lockFD = -1
    }

    // Absolute deadlines also bound clients that trickle bytes continuously.
    private static func wait(_ fd: Int32, _ event: Int32, _ until: TimeInterval) throws {
      while true {
        let left = until - ProcessInfo.processInfo.systemUptime
        guard left > 0 else { throw Problem("Timed out") }
        var p = pollfd(fd: fd, events: Int16(event), revents: 0)
        let rc = poll(&p, 1, Int32(ceil(left * 1000)))
        if rc < 0 && errno == EINTR { continue }
        guard rc > 0 else { throw Problem("Live control timed out") }
        return
      }
    }
    private static func readMessage(_ fd: Int32, _ seconds: Double) throws -> Message {
      let until = ProcessInfo.processInfo.systemUptime + seconds
      var received = Data()
      var scratch = [UInt8](repeating: 0, count: 16384)
      while true {
        try wait(fd, POLLIN, until)
        let n = scratch.withUnsafeMutableBytes { Darwin.recv(fd, $0.baseAddress, $0.count, 0) }
        if n < 0 && (errno == EINTR || errno == EAGAIN) { continue }
        guard n >= 0 else { throw Problem("Read failed") }
        if n == 0 { break }
        let line = scratch.prefix(n).prefix(while: { $0 != 10 })
        guard received.count + line.count <= limit else { throw Problem("Message exceeds 2 MiB") }
        received.append(contentsOf: line)
        if line.count < n { break }
      }
      guard let object = try? JSONSerialization.jsonObject(with: received) as? Message else {
        throw Problem("Expected a JSON object")
      }
      return object
    }
    private static func encode(_ object: Message) throws -> Data {
      guard JSONSerialization.isValidJSONObject(object) else {
        throw Problem("Invalid JSON object")
      }
      var data = try JSONSerialization.data(withJSONObject: object)
      guard data.count <= limit else { throw Problem("Message exceeds 2 MiB") }
      data.append(10)
      return data
    }
    private static func send(_ fd: Int32, _ data: Data) throws {
      let end = ProcessInfo.processInfo.systemUptime + 2
      try data.withUnsafeBytes { bytes in
        var off = 0
        while off < bytes.count {
          try wait(fd, POLLOUT, end)
          let n = Darwin.send(fd, bytes.baseAddress!.advanced(by: off), bytes.count - off, 0)
          if n < 0 && (errno == EINTR || errno == EAGAIN) { continue }
          guard n > 0 else { throw Problem("Write failed") }
          off += n
        }
      }
    }
    static func request(_ object: Message) throws -> Message {
      let file = try directory(create: false) + "/live.sock"
      let data = try encode(object)
      let fd = try openSocket()
      defer { close(fd) }
      if try withAddress(file, { Darwin.connect(fd, $0, $1) }) != 0 {
        guard errno == EINPROGRESS else { throw Problem("Live control is off") }
        try wait(fd, POLLOUT, ProcessInfo.processInfo.systemUptime + 1)
      }
      try verifyPeer(fd)
      try send(fd, data)
      return try readMessage(fd, 6)
    }

    private func serve(_ client: Int32, _ token: UUID, _ restricted: Bool) {
      do {
        try Self.configure(client)
        try Self.verifyPeer(client)
      } catch { return }
      do {
        let command = try Self.readMessage(client, 2)
        var incoming: Song?
        if !restricted && command["action"] as? String == "apply" {
          guard var fields = command["song"] as? Message, fields["voice"] == nil else {
            throw Problem("Expected a song without voice data")
          }
          // Validate cut positions without copying any private recording across IPC.
          fields["voice"] = "AA=="
          incoming = try Song.read(JSONSerialization.data(withJSONObject: fields))
          incoming?.voice = nil
        }
        let expires = ProcessInfo.processInfo.systemUptime + 3
        let result: (Message, Song?) = try DispatchQueue.main.sync {
          guard token == generation, let s = studio, ProcessInfo.processInfo.systemUptime < expires
          else { throw Problem("Live control stopped or busy") }
          return try perform(command, incoming, s)
        }
        var reply = result.0
        if let song = result.1 {
          reply["song"] = try JSONSerialization.jsonObject(with: JSONEncoder().encode(song))
        }
        try Self.send(client, Self.encode(reply))
      } catch {
        let message = (error as? Problem)?.errorDescription ?? "Invalid command or project"
        if let data = try? Self.encode(Self.error(message)) { try? Self.send(client, data) }
      }
    }
    private func perform(_ msg: Message, _ incoming: Song?, _ s: Studio) throws -> (Message, Song?)
    {
      guard let action = msg["action"] as? String else { throw Problem("Missing action") }
      if proposalsOnly {
        guard AgentCapabilities3.invitationActions.contains(action), let desk = s.desk
        else { throw Problem("Action unavailable in a proposal session") }
        return (try desk.proposeRemote(msg), nil)
      }
      guard AgentCapabilities3.fullActions.contains(action) else { throw Problem("Unknown action") }
      if s.practice != nil && action != "status" {
        throw Problem("Stop the lesson before using live control")
      }
      func fields(_ allowed: String...) throws {
        guard Set(msg.keys).isSubset(of: Set(allowed + ["action"])) else {
          throw Problem("Unexpected command parameter")
        }
      }
      func integer(_ name: String, _ range: ClosedRange<Int>, _ fallback: Int? = nil) throws -> Int
      {
        if msg[name] == nil, let d = fallback { return d }
        guard let num = msg[name] as? NSNumber, CFGetTypeID(num) != CFBooleanGetTypeID(),
          let value = Int(exactly: num.doubleValue), range.contains(value)
        else { throw Problem("Invalid " + name) }
        return value
      }
      func flag(_ fallback: Bool? = nil) throws -> Bool {
        if msg["enabled"] == nil, let d = fallback { return d }
        guard let a = msg["enabled"] as? NSNumber, CFGetTypeID(a) == CFBooleanGetTypeID() else {
          throw Problem("Expected enabled as boolean")
        }
        return a.boolValue
      }
      func target(_ fallback: Int? = nil) throws -> Int {
        let t = try integer("track", 0...(cn.count - 1), fallback)
        guard s.song.tracks.contains(t) else { throw Problem("Track is not enabled") }
        return t
      }
      func select(_ t: Int, _ bar: Int) {
        s.select(t, bar)
        let i = s.song.tracks.firstIndex(of: t) ?? 0
        s.page = max(0, i - 4)
      }
      var project: Song?
      if !["status", "project"].contains(action) && (s.recorder != nil || s.busy) {
        throw Problem("Recording voice or processing audio")
      }
      if action != "status" && action != "project" && action != "stop" && !s.sheet.isEmpty {
        throw Problem("Finish the open editor before sending changes")
      }
      guard TransportPolicy3.permits(action, recording: s.rec, stagePlaying: s.running,
        studioPlaying: s.desk?.playing == true || s.desk?.progress != nil,
        startingRecord: (msg["enabled"] as? Bool) ?? true) else {
        throw Problem("Stop the active transport before changing playback or recording")
      }
      if action.hasPrefix("studio") {
        guard let d=s.desk else{throw Problem("Studio not attached")}
        do { return (try d.remote(msg),nil) }
        catch { throw Problem(error.localizedDescription) }
      }
      switch action {
      case "status": try fields()
      case "project":
        try fields()
        var copy = s.song
        copy.voice = nil
        project = copy
      case "apply":
        try fields("song")
        guard var value = incoming,
          s.song.voice != nil || !value.events.contains(where: { $0.t == 4 })
        else { throw Problem("Missing voice source") }
        value.voice = s.song.voice
        s.applyScript(value, play: false)
      case "play":
        try fields("bar")
        let b = try integer("bar", 1...s.song.bars, s.bar + 1) - 1
        s.stop()
        s.select(s.track, b)
        s.start()
        if !s.running { throw Problem("Playback did not start") }
      case "stop":
        try fields()
        s.stop()
      case "seek":
        try fields("bar")
        let b = try integer("bar", 1...s.song.bars) - 1
        let resume = s.running && !s.rec
        s.stop()
        s.select(s.track, b)
        if resume { s.start() }
      case "track":
        try fields("track")
        let t = try target()
        guard !s.rec || t != 4 else { throw Problem("Cannot record voice") }
        select(t, s.bar)
      case "mode":
        try fields("mode")
        let mode = try integer("mode", 0...2)
        if mode == 1 && s.track == 4 { throw Problem("Voice has no piano roll") }
        s.releaseAll()
        s.mode = mode
      case "undo", "redo":
        try fields()
        guard s.stageHistoryAvailable else { throw Problem("Stage editing unavailable") }
        if action == "redo" { s.redo() } else { s.undo() }
      case "hit":
        try fields("note", "velocity", "track")
        let t = try target(s.track)
        guard t != 4 else { throw Problem("Cannot trigger voice") }
        let n = try integer("note", low[t]...high[t])
        let v = try integer("velocity", 1...127, s.velocity)
        if t != s.track { select(t, s.bar) }
        let id = key
        key += 1
        let old = s.velocity
        s.velocity = v
        s.hit(id, n, t == 3 ? 0.324 : 0.643)
        s.velocity = old
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { [weak s] in s?.release(id) }
      case "loop":
        try fields("first", "last", "enabled")
        let lo = try integer("first", 1...s.song.bars, s.song.lo + 1)
        let hi = try integer("last", 1...s.song.bars, s.song.hi + 1)
        let enabled = try flag(true)
        guard lo <= hi else { throw Problem("Invalid loop range") }
        let resume = s.running && !s.rec
        s.stop()
        s.setStageLoop(enabled, range: (lo - 1)...(hi - 1))
        if resume { s.start() }
      case "metro":
        try fields("enabled")
        s.metro = try flag()
      case "board":
        try fields("enabled")
        s.showBoard = try flag()
      case "full":
        try fields("enabled")
        s.full = try flag()
      case "fold":
        try fields("enabled")
        s.fold = try flag()
      case "save":
        try fields()
        s.save()
      case "record":
        try fields("enabled", "bar", "track")
        if try flag(true) {
          let t = try target(s.track)
          guard t != 4 else { throw Problem("Microphone recording is not available via IPC") }
          let b = try integer("bar", 1...s.song.bars, s.bar + 1) - 1
          s.stop()
          select(t, b)
          s.start(true)
          if !s.rec { throw Problem("Recording did not start") }
        } else if s.rec {
          s.stop()
        }
      default: throw Problem("Unknown action")
      }
      let status: Message = [
        "ok": true, "title": s.song.title, "bar": s.bar + 1, "bars": s.song.bars, "bpm": s.song.bpm,
        "running": s.running, "recording": s.rec, "silent": s.silent, "track": s.track,
        "tracks": s.song.tracks, "mode": s.mode, "dirty": s.dirty, "events": s.song.events.count,
        "metro": s.metro, "loop": s.song.loop, "first": s.song.lo + 1, "last": s.song.hi + 1,
        "board": s.showBoard, "full": s.full, "fold": s.fold,
      ]
      return (status, project)
    }
  }
#endif
