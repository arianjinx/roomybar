import Foundation

/// One ⌘-drag: `item` goes right next to `anchor`, on its left or its right.
public struct MenuBarMove: Equatable, Sendable {
  public enum Side: Sendable { case before, after }

  public let item: String
  public let side: Side
  public let anchor: String

  public init(_ item: String, _ side: Side, _ anchor: String) {
    self.item = item
    self.side = side
    self.anchor = anchor
  }
}

/// Turns the order a person wants into the drags that make the menu bar show it. macOS 27 keeps each icon where it
/// was last dragged, so a drag is the only lever, and every drag moves the pointer: this keeps them few.
public enum MenuBarOrder {
  /// The drags, in the order to make them, that put the items of `wanted` left to right in that order. `current` is
  /// the menu bar left to right and may hold items that are not wanted, such as Apple's own; those never move.
  /// The largest run of wanted items already in order stays put, and each other item is dragged next to a neighbour
  /// it should have.
  public static func moves(current: [String], wanted: [String]) -> [MenuBarMove] {
    let wanted = wanted.filter(current.contains)
    let slot = Dictionary(uniqueKeysWithValues: current.enumerated().map { ($1, $0) })
    let staying = longestRun(wanted.map { slot[$0] ?? 0 }).map { wanted[$0] }
    guard let first = staying.first, let firstIndex = wanted.firstIndex(of: first) else { return [] }
    var moves: [MenuBarMove] = []
    for k in stride(from: firstIndex - 1, through: 0, by: -1) { moves.append(MenuBarMove(wanted[k], .before, wanted[k + 1])) }
    for k in firstIndex + 1..<max(wanted.count, firstIndex + 1) where !staying.contains(wanted[k]) {
      moves.append(MenuBarMove(wanted[k], .after, wanted[k - 1]))
    }
    return moves
  }

  /// `order` with `move` made, as the menu bar shows it afterwards.
  public static func applying(_ move: MenuBarMove, to order: [String]) -> [String] {
    var order = order.filter { $0 != move.item }
    guard let at = order.firstIndex(of: move.anchor) else { return order + [move.item] }
    order.insert(move.item, at: move.side == .before ? at : at + 1)
    return order
  }

  /// The indices of a longest strictly increasing run in `values`. Among runs as long, it keeps the values already at
  /// their own rank, so swapping two leaves every other one in place.
  private static func longestRun(_ values: [Int]) -> [Int] {
    let rank = Dictionary(uniqueKeysWithValues: values.sorted().enumerated().map { ($1, $0) })
    let gain = values.indices.map { values.count + 1 + (rank[values[$0]] == $0 ? 1 : 0) }
    var score = gain
    var previous = [Int?](repeating: nil, count: values.count)
    for j in values.indices {
      for i in 0..<j where values[i] < values[j] && score[i] + gain[j] > score[j] {
        score[j] = score[i] + gain[j]
        previous[j] = i
      }
    }
    guard var at = score.indices.max(by: { score[$0] < score[$1] }) else { return [] }
    var run = [at]
    while let back = previous[at] {
      run.insert(back, at: 0)
      at = back
    }
    return run
  }
}
