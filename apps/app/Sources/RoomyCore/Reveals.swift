import Foundation

/// The hidden apps RoomyBar has turned on for a moment, so an app that started while its switch was off makes its
/// menu bar item, which it keeps once the switch is off again. While one is pending, every pass reads its switch as
/// still off, so the moment is never taken for the person turning it back on.
public struct Reveals: Equatable, Sendable {
  public private(set) var pending: Set<String> = []

  public init() {}

  /// Marks `id` pending once its switch is on.
  public mutating func begin(_ id: String) { pending.insert(id) }

  /// A plan that turns a pending switch on has decided it stays on, so its reveal no longer turns it off.
  public mutating func wrote(_ plan: Plan) { pending.subtract(plan.turnOn) }

  /// Whether the reveal of `id` still owns its switch and turns it off again.
  public mutating func end(_ id: String) -> Bool { pending.remove(id) != nil }

  /// The switches every pending reveal still owns, for a quit to turn off again.
  public mutating func endAll() -> Set<String> {
    defer { pending = [] }
    return pending
  }

  /// The list as the saved choices see it: a pending app reads as off.
  public func settled(_ apps: [TrackedApp]) -> [TrackedApp] {
    apps.map { pending.contains($0.id) ? TrackedApp(id: $0.id, isAllowed: false, helpers: $0.helpers) : $0 }
  }
}
