import Foundation
import Testing
import RoomyCore

/// Where the status item can be: not yet placed, on a screen's menu bar, or on no screen at all.
private enum GeneratedAnchor {
  case none, unplaced, onBar(screen: Int, rect: CGRect), offScreen(CGRect)

  var rect: CGRect? {
    switch self {
    case .none: nil
    case .unplaced: CGRect(x: 0, y: 0, width: 30, height: 24)
    case .onBar(_, let rect), .offScreen(let rect): rect
    }
  }
}

extension SplitMix64 {
  /// One to three displays side by side at uneven heights, each with a menu bar (taller with a notch) and a Dock.
  fileprivate mutating func screens() -> [PanelPlacement.Screen] {
    var left: CGFloat = 0
    return (0..<Int.random(in: 1...3, using: &self)).map { _ in
      let frame = CGRect(
        x: left, y: CGFloat(Int.random(in: -600...600, using: &self)),
        width: CGFloat(Int.random(in: 800...3000, using: &self)), height: CGFloat(Int.random(in: 600...2000, using: &self)))
      left = frame.maxX
      let bar: CGFloat = Bool.random(using: &self) ? 24 : 37
      let dock = CGFloat(Int.random(in: 0...90, using: &self))
      let visible = CGRect(x: frame.minX, y: frame.minY + dock, width: frame.width, height: frame.height - bar - dock)
      return PanelPlacement.Screen(frame: frame, visible: visible)
    }
  }

  fileprivate mutating func anchor(on screens: [PanelPlacement.Screen]) -> GeneratedAnchor {
    let width = CGFloat(Int.random(in: 24...40, using: &self))
    switch Int.random(in: 0..<5, using: &self) {
    case 0: return .none
    case 1: return .unplaced
    case 2:
      let x = Bool.random(using: &self) ? -CGFloat(Int.random(in: 100...5000, using: &self)) : (screens.last?.frame.maxX ?? 0) + 200
      return .offScreen(CGRect(x: x, y: 5000, width: width, height: 24))
    default:
      let index = Int.random(in: 0..<screens.count, using: &self)
      let screen = screens[index]
      let x = screen.frame.minX + CGFloat(Int.random(in: 0...Int(screen.frame.width - width), using: &self))
      return .onBar(screen: index, rect: CGRect(x: x, y: screen.visible.maxY, width: width, height: screen.frame.maxY - screen.visible.maxY))
    }
  }

  fileprivate mutating func panelSize() -> CGSize { CGSize(width: 240, height: CGFloat(Int.random(in: 40...700, using: &self))) }
}

private func panel(_ size: CGSize, _ anchor: GeneratedAnchor, _ screens: [PanelPlacement.Screen]) throws -> CGRect {
  let origin = try #require(PanelPlacement.origin(of: size, under: anchor.rect, screens: screens))
  return CGRect(origin: origin, size: size)
}

@Suite struct PanelPlacementProperties {
  static let rounds = 2000

  @Test func `the panel opens inside a screen's visible frame, below the menu bar and the notch`() throws {
    var rng = SplitMix64(state: SplitMix64.seed &+ 30)
    for _ in 0..<Self.rounds {
      let (screens, size) = (rng.screens(), rng.panelSize())
      let anchor = rng.anchor(on: screens)
      let rect = try panel(size, anchor, screens)
      let home = try #require(screens.first { $0.frame.contains(CGPoint(x: rect.midX, y: rect.maxY)) }, "\(rect) is on no screen")
      #expect(rect.maxY < home.visible.maxY, "\(rect) reaches into the menu bar of \(home)")
      #expect(rect.minX >= home.visible.minX && rect.maxX <= home.visible.maxX, "\(rect) leaves \(home) sideways")
      if size.height < home.visible.height - 8 { #expect(rect.minY >= home.visible.minY, "\(rect) falls off \(home)") }
    }
  }

  @Test func `the panel hangs centred under the icon when it has room`() throws {
    var rng = SplitMix64(state: SplitMix64.seed &+ 31)
    for _ in 0..<Self.rounds {
      let (screens, size) = (rng.screens(), rng.panelSize())
      guard case .onBar(let index, let icon) = rng.anchor(on: screens) else { continue }
      let rect = try panel(size, .onBar(screen: index, rect: icon), screens)
      let visible = screens[index].visible
      #expect(screens[index].frame.contains(CGPoint(x: rect.midX, y: rect.maxY)), "\(rect) left the icon's screen")
      #expect(rect.maxY <= icon.minY && rect.maxY >= icon.minY - 8, "\(rect) does not hang just under \(icon)")
      if icon.midX - size.width / 2 >= visible.minX + 8 && icon.midX + size.width / 2 <= visible.maxX - 8 {
        #expect(abs(rect.midX - icon.midX) < 0.5, "\(rect) is not centred under \(icon)")
      }
    }
  }

  @Test func `an icon on no screen opens the panel at the top right of the main screen`() throws {
    var rng = SplitMix64(state: SplitMix64.seed &+ 32)
    for _ in 0..<Self.rounds {
      let (screens, size) = (rng.screens(), rng.panelSize())
      let anchor = rng.anchor(on: screens)
      guard case .offScreen = anchor else { continue }
      let main = screens[0].visible
      for lost in [anchor, .none, .unplaced] {
        let rect = try panel(size, lost, screens)
        #expect(main.maxX - rect.maxX >= 0 && main.maxX - rect.maxX <= 16, "\(rect) is not at the right of \(main)")
        #expect(main.maxY - rect.maxY >= 0 && main.maxY - rect.maxY <= 8, "\(rect) is not at the top of \(main)")
      }
    }
  }

  @Test func `no screen places no panel`() {
    #expect(PanelPlacement.origin(of: CGSize(width: 240, height: 100), under: nil, screens: []) == nil)
  }
}
