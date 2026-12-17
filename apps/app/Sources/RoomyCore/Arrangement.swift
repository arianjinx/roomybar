import Foundation

/// Which apps the person chose to hide, and which of those switches RoomyBar itself turned off.
/// `switchedOff` is the crash record: it is saved before a switch is flipped, so the next launch
/// can turn back on every switch RoomyBar turned off and no longer wants off.
public struct Sections: Equatable, Sendable {
  public var hidden: Set<String>
  public var switchedOff: Set<String>

  public init(hidden: Set<String> = [], switchedOff: Set<String> = []) {
    self.hidden = hidden
    self.switchedOff = switchedOff
  }
}

public enum Section: Sendable {
  case shown, hidden
}

/// The switches to flip, with the state to save before flipping them.
public struct Plan: Equatable, Sendable {
  public var turnOff: Set<String> = []
  public var turnOn: Set<String> = []
  public init(turnOff: Set<String> = [], turnOn: Set<String> = []) {
    self.turnOff = turnOff
    self.turnOn = turnOn
  }
  public var isEmpty: Bool { turnOff.isEmpty && turnOn.isEmpty }
}

public struct Reconciliation: Equatable, Sendable {
  public var plan: Plan
  /// Save this before writing the plan.
  public var sections: Sections

  public init(plan: Plan, sections: Sections) {
    self.plan = plan
    self.sections = sections
  }
}

public enum Arrangement {
  /// System items stay: hiding the clock or Control Center would break the menu bar. RoomyBar never hides itself.
  public static func isEligible(_ id: String, own: String) -> Bool {
    id != own && !id.hasPrefix("com.apple.")
  }

  /// The section an app is really in: Hidden only while its switch is off, whoever turned it off. A saved choice
  /// whose switch is still on, such as a write the system ignored, shows as Shown, so the panel never lists an app
  /// whose icon is still in the bar.
  public static func section(of app: TrackedApp) -> Section {
    app.isAllowed ? .shown : .hidden
  }

  /// Compares the saved choices with the list as it is now.
  /// - A hidden app whose switch is on gets turned off and recorded.
  /// - An app RoomyBar turned off that is no longer hidden gets turned back on.
  /// - A hidden app whose switch is on although RoomyBar turned it off was turned back on by the person: it leaves
  ///   the hidden section, because the person's switch in System Settings wins.
  /// - An app the person switched off in System Settings is never turned back on, unless `shown` names it.
  public static func reconcile(
    _ sections: Sections, apps: [TrackedApp], own: String, shown: Set<String> = []
  ) -> Reconciliation {
    let byID = Dictionary(apps.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
    var next = sections
    var plan = Plan()
    next.hidden.subtract(shown)
    next.hidden = next.hidden.filter { isEligible($0, own: own) }

    for id in next.hidden {
      guard let app = byID[id], app.isAllowed else { continue }
      if sections.switchedOff.contains(id) {
        next.hidden.remove(id)
        next.switchedOff.remove(id)
      } else {
        plan.turnOff.insert(id)
        next.switchedOff.insert(id)
      }
    }
    for id in sections.switchedOff where !next.hidden.contains(id) {
      if let app = byID[id], !app.isAllowed {
        plan.turnOn.insert(id)
      } else {
        next.switchedOff.remove(id)
      }
    }
    for id in shown where isEligible(id, own: own) {
      if let app = byID[id], !app.isAllowed { plan.turnOn.insert(id) }
    }
    return Reconciliation(plan: plan, sections: next)
  }

  /// What a quit does: every switch RoomyBar turned off goes back on, so no icon stays gone while the app is not
  /// running. The hidden choices stay, and the record of turned-off switches empties, so the next launch
  /// turns them off again instead of reading them as the person's own switch.
  public static func restoreAll(_ sections: Sections, apps: [TrackedApp]) -> Reconciliation {
    let off = Set(apps.filter { !$0.isAllowed }.map(\.id))
    var next = sections
    next.switchedOff = []
    return Reconciliation(plan: Plan(turnOff: [], turnOn: sections.switchedOff.intersection(off)), sections: next)
  }

  /// The saved state after `plan` was written and the list read again. A switch the system left on
  /// was never turned off, so it comes out of the record; a later pass would take it for the person's own choice.
  /// A switch turned back on is no longer RoomyBar's to track either.
  public static func confirm(_ sections: Sections, plan: Plan, apps: [TrackedApp]) -> Sections {
    let stillOn = Set(apps.filter(\.isAllowed).map(\.id))
    var next = sections
    next.switchedOff.subtract(plan.turnOff.intersection(stillOn))
    next.switchedOff.subtract(plan.turnOn.intersection(stillOn))
    return next
  }
}
