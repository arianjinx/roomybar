import Testing
import RoomyCore

struct SplitMix64: RandomNumberGenerator {
  var state: UInt64
  mutating func next() -> UInt64 {
    state &+= 0x9E37_79B9_7F4A_7C15
    var z = state
    z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
    z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
    return z ^ (z >> 31)
  }
}

let own = "me.arianpradana.roomybar"
let pool = ["a", "b", "c", "d", "e", "com.apple.controlcenter", "com.apple.Passwords", own]

extension SplitMix64 {
  static let seed: UInt64 = 0x600D_B4A2

  mutating func subset() -> Set<String> {
    Set(pool.filter { _ in Bool.random(using: &self) })
  }

  mutating func apps() -> [TrackedApp] {
    pool.filter { _ in Int.random(in: 0..<5, using: &self) > 0 }.map {
      TrackedApp(id: $0, isAllowed: Bool.random(using: &self))
    }
  }

  mutating func sections() -> Sections { Sections(hidden: subset(), switchedOff: subset()) }

  /// Up to nine status items in the order a person wants, some with no saved place and some sharing one.
  mutating func menuBar(widths: ClosedRange<Double>) -> [MenuBarItem] {
    let usual: [Double?] = [nil, 0, 18, 40, 41.5, 120, 300.25, 640]
    return (0..<Int.random(in: 0...9, using: &self)).map { k in
      let place = Bool.random(using: &self) ? Double.random(in: 0...700, using: &self) : usual.randomElement(using: &self) ?? nil
      return MenuBarItem(id: "item\(k)", width: Double.random(in: widths, using: &self), position: place)
    }
  }
}

extension [MenuBarItem] {
  func placed(_ places: [String: Double]) -> [MenuBarItem] {
    map { MenuBarItem(id: $0.id, width: $0.width, position: places[$0.id] ?? $0.position) }
  }
}

extension [TrackedApp] {
  func applying(_ plan: Plan) -> [TrackedApp] {
    map { app in
      if plan.turnOff.contains(app.id) { return TrackedApp(id: app.id, isAllowed: false) }
      if plan.turnOn.contains(app.id) { return TrackedApp(id: app.id, isAllowed: true) }
      return app
    }
  }

  func app(_ id: String) -> TrackedApp? { first { $0.id == id } }
}

@Suite struct Properties {
  static let rounds = 2000

  @Test func `only hidden apps that are on get turned off`() {
    var rng = SplitMix64(state: SplitMix64.seed)
    for _ in 0..<Self.rounds {
      let (sections, apps) = (rng.sections(), rng.apps())
      let plan = Arrangement.reconcile(sections, apps: apps, own: own).plan
      for id in plan.turnOff {
        #expect(sections.hidden.contains(id), "\(id) was never hidden")
        #expect(apps.app(id)?.isAllowed == true, "\(id) was already off")
      }
    }
  }

  @Test func `only apps RoomyBar turned off or the person shows get turned on`() {
    var rng = SplitMix64(state: SplitMix64.seed &+ 1)
    for _ in 0..<Self.rounds {
      let (sections, apps, shown) = (rng.sections(), rng.apps(), rng.subset())
      let plan = Arrangement.reconcile(sections, apps: apps, own: own, shown: shown).plan
      for id in plan.turnOn {
        #expect(sections.switchedOff.contains(id) || shown.contains(id), "\(id) was the person's own switch")
        #expect(apps.app(id)?.isAllowed == false, "\(id) was already on")
      }
    }
  }

  @Test func `system apps and RoomyBar itself are never touched`() {
    var rng = SplitMix64(state: SplitMix64.seed &+ 2)
    for _ in 0..<Self.rounds {
      let (sections, apps, shown) = (rng.sections(), rng.apps(), rng.subset())
      let plan = Arrangement.reconcile(sections, apps: apps, own: own, shown: shown).plan
      for id in plan.turnOff { #expect(Arrangement.isEligible(id, own: own), "turned off \(id)") }
      #expect(plan.turnOff.isDisjoint(with: [own, "com.apple.controlcenter", "com.apple.Passwords"]))
      let next = Arrangement.reconcile(sections, apps: apps, own: own, shown: shown).sections
      #expect(next.hidden.allSatisfy { Arrangement.isEligible($0, own: own) })
    }
  }

  @Test func `a second pass has nothing left to do`() {
    var rng = SplitMix64(state: SplitMix64.seed &+ 3)
    for _ in 0..<Self.rounds {
      let (sections, apps) = (rng.sections(), rng.apps())
      let first = Arrangement.reconcile(sections, apps: apps, own: own)
      let second = Arrangement.reconcile(first.sections, apps: apps.applying(first.plan), own: own)
      #expect(second.plan.isEmpty, "\(first) then \(second)")
      let third = Arrangement.reconcile(second.sections, apps: apps.applying(first.plan), own: own)
      #expect(third.sections == second.sections)
    }
  }

  @Test func `a crash never strands an icon`() {
    var rng = SplitMix64(state: SplitMix64.seed &+ 4)
    for _ in 0..<Self.rounds {
      let (sections, apps) = (rng.sections(), rng.apps())
      let result = Arrangement.reconcile(sections, apps: apps, own: own)
      let after = apps.applying(result.plan)
      for id in sections.switchedOff where !result.sections.hidden.contains(id) {
        if let app = after.app(id) { #expect(app.isAllowed, "\(id) stays off with RoomyBar not wanting it off") }
      }
    }
  }

  @Test func `quitting turns back on every switch RoomyBar turned off and nothing else`() {
    var rng = SplitMix64(state: SplitMix64.seed &+ 5)
    for _ in 0..<Self.rounds {
      let (sections, apps) = (rng.sections(), rng.apps())
      let result = Arrangement.restoreAll(sections, apps: apps)
      #expect(result.plan.turnOff.isEmpty)
      #expect(result.sections.switchedOff.isEmpty)
      #expect(result.sections.hidden == sections.hidden)
      let after = apps.applying(result.plan)
      for id in sections.switchedOff { if let app = after.app(id) { #expect(app.isAllowed, "\(id) stays off after quit") } }
      for app in apps where !sections.switchedOff.contains(app.id) && !app.isAllowed {
        #expect(after.app(app.id)?.isAllowed == false, "\(app.id) was the person's own switch")
      }
    }
  }

  @Test func `a quit then a launch hides every hidden app again`() {
    var rng = SplitMix64(state: SplitMix64.seed &+ 7)
    for _ in 0..<Self.rounds {
      let (sections, apps) = (rng.sections(), rng.apps())
      let quit = Arrangement.restoreAll(sections, apps: apps)
      let relaunched = apps.applying(quit.plan)
      let launch = Arrangement.reconcile(quit.sections, apps: relaunched, own: own)
      let final = relaunched.applying(launch.plan)
      for id in sections.hidden where Arrangement.isEligible(id, own: own) {
        if let app = final.app(id) { #expect(!app.isAllowed, "\(id) is back in the bar after a restart") }
      }
    }
  }

  @Test func `a switch the person turned back on wins over the hidden choice`() {
    var rng = SplitMix64(state: SplitMix64.seed &+ 8)
    for _ in 0..<Self.rounds {
      let (sections, apps) = (rng.sections(), rng.apps())
      let result = Arrangement.reconcile(sections, apps: apps, own: own)
      for app in apps where app.isAllowed && sections.hidden.contains(app.id) && sections.switchedOff.contains(app.id)
        && Arrangement.isEligible(app.id, own: own)
      {
        #expect(!result.sections.hidden.contains(app.id), "\(app.id) stays hidden against the person's switch")
        #expect(!result.plan.turnOff.contains(app.id))
      }
    }
  }

  @Test func `every switch turned off is recorded before it is flipped`() {
    var rng = SplitMix64(state: SplitMix64.seed &+ 9)
    for _ in 0..<Self.rounds {
      let (sections, apps) = (rng.sections(), rng.apps())
      let result = Arrangement.reconcile(sections, apps: apps, own: own)
      #expect(result.plan.turnOff.isSubset(of: result.sections.switchedOff), "\(result)")
    }
  }

  @Test func `a switch the system left on is not recorded as turned off`() {
    var rng = SplitMix64(state: SplitMix64.seed &+ 6)
    for _ in 0..<Self.rounds {
      let (sections, apps) = (rng.sections(), rng.apps())
      let result = Arrangement.reconcile(sections, apps: apps, own: own)
      let confirmed = Arrangement.confirm(result.sections, plan: result.plan, apps: apps)
      for id in result.plan.turnOff where apps.app(id)?.isAllowed == true {
        #expect(!confirmed.switchedOff.contains(id), "\(id) is recorded off but never was")
      }
      #expect(confirmed.hidden == result.sections.hidden)
    }
  }

  @Test func `the menu bar shows the order asked`() {
    var rng = SplitMix64(state: SplitMix64.seed &+ 10)
    for _ in 0..<Self.rounds {
      let items = rng.menuBar(widths: 8...120)
      let edge = Double.random(in: 0...500, using: &rng)
      let after = items.placed(MenuBarOrder.positions(items, edge: edge))
      for (left, right) in zip(after, after.dropFirst()) {
        guard let l = left.position, let r = right.position else {
          Issue.record("\(left.id) or \(right.id) has no place in \(after)")
          continue
        }
        #expect(l - r >= Swift.max(left.width, right.width), "\(left.id) at \(l) overlaps \(right.id) at \(r)")
      }
      if let last = after.last { #expect((last.position ?? 0) >= edge + last.width, "\(last) runs past the edge at \(edge)") }
    }
  }

  @Test func `a second arrange has nothing left to write`() {
    var rng = SplitMix64(state: SplitMix64.seed &+ 11)
    for _ in 0..<Self.rounds {
      let items = rng.menuBar(widths: 8...120)
      let edge = Double.random(in: 0...500, using: &rng)
      let first = MenuBarOrder.positions(items, edge: edge)
      let second = MenuBarOrder.positions(items.placed(first), edge: edge)
      #expect(second.isEmpty, "\(items) then \(first) then \(second)")
    }
  }

  @Test func `swapping two icons rewrites only those two`() {
    var rng = SplitMix64(state: SplitMix64.seed &+ 12)
    for _ in 0..<Self.rounds {
      let fresh = rng.menuBar(widths: 16...32).map { MenuBarItem(id: $0.id, width: $0.width) }
      guard fresh.count >= 2 else { continue }
      var order = fresh.placed(MenuBarOrder.positions(fresh))
      let i = Int.random(in: 0..<order.count, using: &rng)
      let j = (i + Int.random(in: 1..<order.count, using: &rng)) % order.count
      let pair: Set = [order[i].id, order[j].id]
      order.swapAt(i, j)
      let writes = MenuBarOrder.positions(order)
      #expect(!writes.isEmpty)
      #expect(Set(writes.keys).isSubset(of: pair), "swapped \(pair) in \(order), wrote \(writes)")
    }
  }
}
