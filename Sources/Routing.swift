import Foundation

struct NodePoint: Codable, Hashable {
  var x: Double
  var y: Double
}
struct Cable: Codable, Hashable {
  var from: String
  var to: String
}
struct RigScene: Identifiable, Codable {
  var id = UUID()
  var step: Int
  var name: String
  var rig: GuitarRig
}
extension GuitarRig {
  var linear: [Cable] {
    let keys = ["in"] + pedals.map { $0.id.uuidString } + ["out"]
    return zip(keys, keys.dropFirst()).map { Cable(from: $0.0, to: $0.1) }
  }
  var edges: [Cable] { links ?? linear }
  // Kahn ordering includes disconnected pedals so that reconnecting an isolated
  // node can't introduce a hidden feedback cycle.
  func ordered() -> [String]? {
    let nodes = pedals.map { $0.id.uuidString }
    let keys = Set(["in", "out"] + nodes)
    let cables = edges
    guard cables.count <= 91, Set(cables).count == cables.count,
      positions.count <= keys.count,
      positions.allSatisfy({
        keys.contains($0.key) && abs($0.value.x) <= 100000 && abs($0.value.y) <= 100000
      }),
      cables.allSatisfy({
        keys.contains($0.from) && keys.contains($0.to) && $0.from != "out" && $0.to != "in"
      })
    else { return nil }
    var todo = nodes
    var order = ["in"]
    while !todo.isEmpty {
      guard
        let i = todo.firstIndex(where: { name in
          !cables.contains { edge in edge.to == name && !order.contains(edge.from) }
        })
      else { return nil }
      order.append(todo.remove(at: i))
    }
    return order + ["out"]
  }
  mutating func connect(_ from: String, _ to: String) -> Bool {
    var trial = self
    trial.links = edges + [Cable(from: from, to: to)]
    guard trial.valid else { return false }
    self = trial
    return true
  }
  mutating func disconnect(_ edge: Cable) { links = edges.filter { $0 != edge } }
  mutating func addPedal(_ pedal: Pedal) {
    guard pedals.count < 12 else { return }
    if var wires = links {
      let key = pedal.id.uuidString
      if let k = wires.firstIndex(where: { $0.to == "out" }) {
        let before = wires.remove(at: k)
        wires.append(Cable(from: before.from, to: key))
        wires.append(Cable(from: key, to: "out"))
      }
      links = wires
    }
    pedals.append(pedal)
  }
  mutating func removePedal(_ id: UUID) {
    let key = id.uuidString
    if let wires = links {
      var kept = wires.filter { $0.to != key && $0.from != key }
      for a in wires where a.to == key {
        for b in wires where b.from == key {
          let bridge = Cable(from: a.from, to: b.to)
          if !kept.contains(bridge) { kept.append(bridge) }
        }
      }
      links = kept
    }
    positions[key] = nil
    pedals.removeAll { $0.id == id }
  }
  mutating func serial() {
    links = nil
    positions = [:]
  }
  static var parallel: GuitarRig {
    var r = GuitarRig(pedals: [
      Pedal(kind: .overdrive), Pedal(kind: .amp), Pedal(kind: .chorus), Pedal(kind: .delay),
      Pedal(kind: .reverb),
    ])
    let k = r.pedals.map { $0.id.uuidString }
    r.links = [
      ("in", k[0]), (k[0], k[1]), ("in", k[2]), (k[2], k[3]), (k[1], k[4]), (k[3], k[4]),
      (k[4], "out"),
    ].map { Cable(from: $0.0, to: $0.1) }
    for (id, x, y) in [
      ("in", 94, 275), (k[0], 330, 164), (k[1], 590, 164), (k[2], 330, 386), (k[3], 590, 386),
      (k[4], 846, 275), ("out", 1076, 275),
    ] { r.positions[id] = NodePoint(x: Double(x), y: Double(y)) }
    return r
  }
}
extension Song {
  func rigAt(_ step: Int) -> GuitarRig {
    automation ? (scenes.last { $0.step <= step }?.rig ?? rig) : rig
  }
  mutating func spliceScenes(_ first: Int, _ last: Int, _ inserted: Int, copy: Bool) {
    let shift = inserted - (last - first)
    var next = scenes.compactMap { scene -> RigScene? in
      var x = scene
      if x.step < first { return x }
      if x.step < last { return nil }
      x.step += shift
      return x
    }
    if copy {
      for x in scenes where x.step >= first - 16 && x.step < first && next.count < 128 {
        next.append(RigScene(step: x.step + 16, name: x.name, rig: x.rig))
      }
    }
    scenes = next.sorted { $0.step < $1.step }
  }
}
