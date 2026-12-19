/// The history cursor moves only after the owner has validated the target and
/// produced its inverse. Entries may be snapshots or small inverse commands.
/// The owner also decides which work (e.g. a file write) has to succeed first.
struct CommandLedger3<Entry> {
  private(set) var past: [Entry] = []
  private(set) var future: [Entry] = []
  let limit: Int

  init(limit: Int = 40) {
    precondition(limit > 0)
    self.limit = limit
  }

  func next(forward: Bool) -> Entry? { forward ? future.last : past.last }

  mutating func record(_ entry: Entry) {
    past.append(entry)
    if past.count > limit { past.removeFirst() }
    discardFuture()
  }

  mutating func discardFuture() { future.removeAll() }

  /// Called synchronously by the history owner, never across a suspension.
  mutating func advance(forward: Bool, inverse: Entry) {
    if forward {
      precondition(!future.isEmpty)
      future.removeLast()
      past.append(inverse)
    } else {
      precondition(!past.isEmpty)
      past.removeLast()
      future.append(inverse)
    }
  }
}
