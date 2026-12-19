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

  /// A menu bar of up to nine icons left to right, some of them Apple's, and an order wanted for the others.
  mutating func menuBar() -> (current: [String], wanted: [String]) {
    let current = (0..<Int.random(in: 0...9, using: &self)).map { "item\($0)" }.shuffled(using: &self)
    let wanted = current.filter { _ in Int.random(in: 0..<4, using: &self) > 0 }.shuffled(using: &self)
    return (current, wanted)
  }
}

extension [String] {
  func moved(_ moves: [MenuBarMove]) -> [String] { moves.reduce(self) { MenuBarOrder.applying($1, to: $0) } }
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

/// RoomyBar as its Controller runs it: Control Center's list, the saved sections and the pending reveals. Each pass
/// reads the list through the reveals, as the Controller does, and a quit ends every pass after it.
struct Machine: Equatable {
  enum Step {
    case reconcile, show(String), hide(String), reset, quit
    case beginOpen(String), endOpen(String)
  }

  var apps: [TrackedApp]
  var sections: Sections
  var reveals = Reveals()
  var running = true

  mutating func run(_ step: Step) {
    guard running else { return }
    switch step {
    case .reconcile: apply(Arrangement.reconcile(sections, apps: reveals.settled(apps), own: own))
    case .show(let id):
      sections.hidden.remove(id)
      apply(Arrangement.reconcile(sections, apps: reveals.settled(apps), own: own, shown: [id]))
    case .hide(let id):
      sections.hidden.insert(id)
      apply(Arrangement.reconcile(sections, apps: reveals.settled(apps), own: own))
    case .reset:
      write(Arrangement.restoreAll(sections, apps: reveals.settled(apps)).plan)
      sections = Sections()
    case .quit:
      apply(Arrangement.restoreAll(sections, apps: reveals.settled(apps)))
      apps = apps.applying(Plan(turnOff: reveals.endAll()))
      running = false
    case .beginOpen(let id):
      apps = apps.applying(Plan(turnOn: [id]))
      reveals.begin(id)
    case .endOpen(let id):
      if reveals.end(id) { apps = apps.applying(Plan(turnOff: [id])) }
    }
  }

  private mutating func write(_ plan: Plan) {
    reveals.wrote(plan)
    apps = apps.applying(plan)
  }

  private mutating func apply(_ result: Reconciliation) {
    sections = result.sections
    write(result.plan)
    sections = Arrangement.confirm(sections, plan: result.plan, apps: reveals.settled(apps))
  }
}

extension SplitMix64 {
  mutating func step() -> Machine.Step {
    let id = pool.randomElement(using: &self) ?? own
    switch Int.random(in: 0..<9, using: &self) {
    case 0...2: return .reconcile
    case 3...4: return .show(id)
    case 5...6: return .hide(id)
    case 7: return .reset
    default: return .quit
    }
  }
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

  @Test func `opening a hidden app changes no choice and no switch`() {
    var rng = SplitMix64(state: SplitMix64.seed &+ 13)
    for _ in 0..<Self.rounds {
      var plain = Machine(apps: rng.apps(), sections: rng.sections())
      let steps = (0..<Int.random(in: 0...5, using: &rng)).map { _ in rng.step() }
      let begin = Int.random(in: 0...steps.count, using: &rng)
      let end = Int.random(in: begin...steps.count, using: &rng)
      steps[..<begin].forEach { plain.run($0) }
      let panel = plain.reveals.settled(plain.apps).filter { !$0.isAllowed && Arrangement.isEligible($0.id, own: own) }
      guard plain.running, let target = panel.randomElement(using: &rng) else { continue }
      var opened = plain
      opened.run(.beginOpen(target.id))
      for (index, step) in steps.enumerated().dropFirst(begin) {
        if index == end { opened.run(.endOpen(target.id)) }
        opened.run(step)
        plain.run(step)
      }
      if end == steps.count { opened.run(.endOpen(target.id)) }
      #expect(opened.sections == plain.sections, "opening \(target.id) around \(steps) changed the choices")
      #expect(opened.apps == plain.apps, "opening \(target.id) around \(steps) left a switch changed")
    }
  }

  @Test func `the menu bar shows the order asked`() {
    var rng = SplitMix64(state: SplitMix64.seed &+ 10)
    for _ in 0..<Self.rounds {
      let (current, wanted) = rng.menuBar()
      let after = current.moved(MenuBarOrder.moves(current: current, wanted: wanted))
      #expect(after.filter(wanted.contains) == wanted, "\(current) toward \(wanted) gave \(after)")
      let others = current.filter { !wanted.contains($0) }
      #expect(after.filter(others.contains) == others, "an icon that was not asked for moved: \(after)")
    }
  }

  @Test func `a second arrange has nothing left to write`() {
    var rng = SplitMix64(state: SplitMix64.seed &+ 11)
    for _ in 0..<Self.rounds {
      let (current, wanted) = rng.menuBar()
      let after = current.moved(MenuBarOrder.moves(current: current, wanted: wanted))
      #expect(MenuBarOrder.moves(current: after, wanted: wanted).isEmpty, "\(current) toward \(wanted)")
    }
  }

  @Test func `swapping two icons rewrites only those two`() {
    var rng = SplitMix64(state: SplitMix64.seed &+ 12)
    for _ in 0..<Self.rounds {
      let (current, picked) = rng.menuBar()
      let ordered = current.filter(picked.contains)
      guard ordered.count >= 2 else { continue }
      var wanted = ordered
      let i = Int.random(in: 0..<wanted.count, using: &rng)
      let j = (i + Int.random(in: 1..<wanted.count, using: &rng)) % wanted.count
      wanted.swapAt(i, j)
      let moves = MenuBarOrder.moves(current: current, wanted: wanted)
      #expect(!moves.isEmpty)
      #expect(Set(moves.map(\.item)).isSubset(of: [wanted[i], wanted[j]]), "swapped \(wanted[i]) and \(wanted[j]), dragged \(moves)")
    }
  }
}
