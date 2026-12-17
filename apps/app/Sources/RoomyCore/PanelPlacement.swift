import Foundation
#if canImport(CoreGraphics)
  import CoreGraphics
#endif

/// Where the drop-down panel hangs. Pure geometry in AppKit's screen coordinates, where y grows upwards.
public enum PanelPlacement {
  /// A display: its whole frame, and the part below the menu bar and beside the Dock.
  public struct Screen: Equatable, Sendable {
    public let frame: CGRect
    public let visible: CGRect

    public init(frame: CGRect, visible: CGRect) {
      self.frame = frame
      self.visible = visible
    }
  }

  /// How far the panel keeps from the screen's sides, and how far it hangs under the menu bar.
  static let margin: CGFloat = 8
  static let drop: CGFloat = 4

  /// The panel's origin under `anchor`, the status item's frame, on the screen that holds the anchor's centre.
  /// With no anchor, one AppKit has not placed yet (at the origin), or one on no screen, as when macOS 27 moves
  /// the icon into its overflow, the panel hangs at the top right of the first screen, the main one.
  /// It always hangs below the menu bar, so never behind the notch. Nil when there is no screen.
  public static func origin(of size: CGSize, under anchor: CGRect?, screens: [Screen]) -> CGPoint? {
    let placed = anchor.flatMap { rect in
      rect.origin == .zero ? nil : screens.first { $0.frame.contains(CGPoint(x: rect.midX, y: rect.midY)) }.map { (rect, $0) }
    }
    guard let screen = placed?.1 ?? screens.first else { return nil }
    let visible = screen.visible
    let midX = placed?.0.midX ?? visible.maxX
    let x = min(max(midX - size.width / 2, visible.minX + margin), visible.maxX - size.width - margin)
    let top = min(visible.maxY, placed?.0.minY ?? visible.maxY) - drop
    return CGPoint(x: x, y: top - size.height)
  }
}
