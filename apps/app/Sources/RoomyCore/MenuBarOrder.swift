import Foundation

/// A status item as macOS keeps it: the name it saves its place under, its width in points, and the place it saved,
/// if any. A place is the distance from the right edge of the menu bar, so a larger place sits further left.
public struct MenuBarItem: Equatable, Sendable {
  public let id: String
  public let width: Double
  public let position: Double?

  public init(id: String, width: Double, position: Double? = nil) {
    self.id = id
    self.width = width
    self.position = position
  }
}

/// Turns the order a person wants into the places to save. macOS reads a place once, when the item's app launches.
public enum MenuBarOrder {
  /// The room added beside each new place. Two icons whose widths differ by at most this much can later swap
  /// into each other's gaps without moving a third.
  public static let spare: Double = 16

  /// The places to write, by item id, so `items`, listed left to right, show in that order. It keeps the largest run
  /// of saved places already in order with room for the items between them, and among runs as large it keeps the
  /// items still in their old slot. Only the other items get a place. Neighbours sit at least the wider one's width
  /// apart, rounded up to a whole point, and the rightmost item at least its own width left of `edge`, the place of
  /// the leftmost icon that stays put, such as Apple's own.
  public static func positions(_ items: [MenuBarItem], edge: Double = 0) -> [String: Double] {
    let layout = Layout(items, edge: edge)
    let kept = layout.keep()
    var places: [String: Double] = [:]
    guard let top = kept.first else { return places }
    for k in 0..<top.index {
      places[items[k].id] = top.low + layout.room(k, top.index) + spare * Double(top.index - k)
    }
    for (a, b) in zip(kept, kept.dropFirst()) where b.index - a.index > 1 {
      let slack = a.low - b.high - layout.room(a.index, b.index)
      for k in a.index + 1..<b.index {
        let share = (slack * Double(k - a.index) / Double(b.index - a.index)).rounded(.down)
        places[items[k].id] = a.low - layout.room(a.index, k) - share
      }
    }
    return places
  }
}

/// An item whose saved place stays, with that place rounded down and up to whole points.
private struct Anchor {
  let index: Int
  let low: Double
  let high: Double
}

private struct Layout {
  let items: [MenuBarItem]
  let edge: Double
  /// `start[j] - start[i]` is how far item `i` must sit left of item `j`; index `items.count` is the right edge.
  private let start: [Double]

  init(_ items: [MenuBarItem], edge: Double) {
    self.items = items
    self.edge = edge.rounded(.up)
    var start = [0.0]
    for k in items.indices {
      let next = k + 1 < items.count ? items[k + 1].width : 0
      start.append(start[k] + max(items[k].width, next).rounded(.up))
    }
    self.start = start
  }

  func room(_ i: Int, _ j: Int) -> Double { start[j] - start[i] }

  /// The item at `k` as an anchor, or nil when it saved no place. Index `items.count` is the edge.
  private func anchor(_ k: Int) -> Anchor? {
    guard k < items.count else { return Anchor(index: k, low: edge, high: edge) }
    guard let place = items[k].position else { return nil }
    return Anchor(index: k, low: place.rounded(.down), high: place.rounded(.up))
  }

  /// The slot each item holds now: how many items saved a place further left than its own.
  private func oldSlots() -> [Int] {
    items.map { item in
      guard let place = item.position else { return -1 }
      return items.count(where: { ($0.position ?? -.infinity) > place })
    }
  }

  /// The anchors that stay, left to right, the edge last. A longest chain where each pair has room for the items
  /// between them; a kept item still in its old slot breaks a tie.
  func keep() -> [Anchor] {
    let n = items.count
    let anchors = (0...n).map(anchor)
    let slots = oldSlots()
    var score = [Int?](repeating: nil, count: n + 1)
    var previous = [Int?](repeating: nil, count: n + 1)
    for j in 0...n {
      guard let b = anchors[j] else { continue }
      let gain = j == n ? 0 : (n + 1) + (slots[j] == j ? 1 : 0)
      score[j] = gain
      for i in 0..<j {
        guard let a = anchors[i], let base = score[i], a.low - b.high >= room(i, j) else { continue }
        if base + gain > score[j] ?? 0 {
          score[j] = base + gain
          previous[j] = i
        }
      }
    }
    var kept: [Anchor] = []
    var next: Int? = n
    while let index = next, let a = anchors[index] {
      kept.insert(a, at: 0)
      next = previous[index]
    }
    return kept
  }
}
