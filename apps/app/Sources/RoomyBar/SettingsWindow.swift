import AppKit
import Carbon.HIToolbox
import RoomyCore

/// An accessory app has no main menu, so nothing maps Escape or ⌘W to Close unless the window does.
final class ClosableWindow: NSWindow {
  override func performKeyEquivalent(with event: NSEvent) -> Bool {
    let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
    let commandW = flags == .command && event.charactersIgnoringModifiers == "w"
    let escape = flags.isEmpty && Int(event.keyCode) == kVK_Escape
    guard commandW || escape else { return super.performKeyEquivalent(with: event) }
    performClose(nil)
    return true
  }
}

/// The list's content view. Flipped, so the first row sits at the top and the list starts scrolled to it.
final class FlippedView: NSView {
  override var isFlipped: Bool { true }
}

/// Built on first open only. Each open rebuilds the rows, so the app list and the permissions are current.
final class SettingsWindow: NSObject, NSWindowDelegate {
  private static let width: CGFloat = 440
  private static let listHeight: CGFloat = 220

  private let window: NSWindow
  private unowned let controller: Controller
  private let status = NSGridView()
  private let apps = NSGridView()
  private let recorder = NSButton()
  private let clearButton = NSButton()
  private let applyButton = NSButton()
  private let warning = NSTextField(wrappingLabelWithString: "")
  private var entries: [Entry] = []
  /// What the window shows now. A refresh that would show the same skips the rebuild, so nothing moves on focus.
  private var shown: Snapshot?

  private struct Snapshot: Equatable {
    let list: Bool
    let accessibility: Bool
    let error: String?
    let rows: [String]
  }
  private var recording: Any?

  init(controller: Controller) {
    self.controller = controller
    window = ClosableWindow(
      contentRect: NSRect(x: 0, y: 0, width: Self.width, height: 400), styleMask: [.titled, .closable],
      backing: .buffered, defer: true)
    super.init()
    window.title = localized("RoomyBar Settings")
    window.isReleasedWhenClosed = false
    window.delegate = self
    window.contentView = buildContent()
    window.setFrameAutosaveName("Settings")
  }

  func show() {
    refresh()
    NSApp.activate()
    window.makeKeyAndOrderFront(nil)
    window.orderFrontRegardless()
  }

  func windowWillClose(_ notification: Notification) { stopRecording() }

  func windowDidResignKey(_ notification: Notification) { stopRecording() }

  /// A new order waiting for Apply Order survives a trip to another window.
  func windowDidBecomeKey(_ notification: Notification) {
    guard !applyButton.isEnabled else { return }
    refresh()
  }

  private func buildContent() -> NSView {
    status.rowSpacing = 6
    status.columnSpacing = 8
    apps.rowSpacing = 6
    apps.columnSpacing = 12
    apps.yPlacement = .center
    recorder.setButtonType(.pushOnPushOff)
    recorder.target = self
    recorder.action = #selector(record)
    recorder.widthAnchor.constraint(equalToConstant: 160).isActive = true
    clearButton.image = Glyph.close.image(16, filled: true)
    clearButton.isBordered = false
    clearButton.contentTintColor = .tertiaryLabelColor
    clearButton.target = self
    clearButton.action = #selector(clear)
    clearButton.setAccessibilityLabel(localized("Clear the shortcut"))
    warning.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
    warning.textColor = .systemOrange
    warning.isHidden = true
    warning.preferredMaxLayoutWidth = Self.width - 48
    applyButton.title = localized("Apply Order")
    applyButton.bezelStyle = .push
    applyButton.target = self
    applyButton.action = #selector(applyOrder)
    applyButton.isEnabled = false

    let separator = NSBox()
    separator.boxType = .separator
    let reset = NSButton(title: localized("Reset to Defaults…"), target: self, action: #selector(confirmReset))
    let content = NSStackView(views: [
      status, caption(localized("Apps")), hint(), listScroll(), applyButton, shortcutRow(), warning, separator, reset,
      Signature.shared.creditButton(),
    ])
    content.orientation = .vertical
    content.alignment = .leading
    content.spacing = 12
    content.edgeInsets = NSEdgeInsets(top: 24, left: 24, bottom: 20, right: 24)
    separator.widthAnchor.constraint(equalToConstant: Self.width - 48).isActive = true
    return content
  }

  private func caption(_ text: String) -> NSTextField {
    let label = NSTextField(labelWithString: text)
    label.font = .systemFont(ofSize: NSFont.smallSystemFontSize, weight: .semibold)
    label.textColor = .secondaryLabelColor
    return label
  }

  private func hint() -> NSTextField {
    let label = NSTextField(wrappingLabelWithString: localized("Shown apps are listed left to right, as in the menu bar. Apply Order drags the icons into place and moves the pointer for a moment."))
    label.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
    label.textColor = .secondaryLabelColor
    label.preferredMaxLayoutWidth = Self.width - 48
    return label
  }

  private func listScroll() -> NSScrollView {
    let scroll = NSScrollView()
    scroll.hasVerticalScroller = true
    scroll.drawsBackground = false
    scroll.borderType = .bezelBorder
    let document = FlippedView()
    document.translatesAutoresizingMaskIntoConstraints = false
    apps.translatesAutoresizingMaskIntoConstraints = false
    document.addSubview(apps)
    scroll.documentView = document
    let clip = scroll.contentView
    NSLayoutConstraint.activate([
      document.topAnchor.constraint(equalTo: clip.topAnchor),
      document.leadingAnchor.constraint(equalTo: clip.leadingAnchor),
      document.widthAnchor.constraint(equalTo: clip.widthAnchor),
      apps.topAnchor.constraint(equalTo: document.topAnchor, constant: 8),
      apps.leadingAnchor.constraint(equalTo: document.leadingAnchor, constant: 8),
      document.bottomAnchor.constraint(equalTo: apps.bottomAnchor, constant: 8),
      scroll.widthAnchor.constraint(equalToConstant: Self.width - 48),
      scroll.heightAnchor.constraint(equalToConstant: Self.listHeight),
    ])
    return scroll
  }

  private func shortcutRow() -> NSStackView {
    let label = NSTextField(labelWithString: localized("Show hidden apps:"))
    recorder.setAccessibilityTitleUIElement(label)
    let row = NSStackView(views: [label, recorder, clearButton])
    row.spacing = 8
    return row
  }

  private func refresh() {
    let next = controller.arrangeable()
    let snapshot = Snapshot(
      list: controller.hasListAccess, accessibility: controller.hasAccessibility, error: controller.listAccessError,
      rows: next.map { "\($0.id) \($0.section == .hidden) \($0.isMovable)" })
    applyButton.isEnabled = false
    refreshShortcut()
    guard snapshot != shown else { return }
    shown = snapshot
    entries = next
    refillStatus()
    refillApps()
    fitToContent()
  }

  private func refillStatus() {
    Self.empty(status)
    status.addRow(with: statusRow(localized("Menu bar list:"), granted: controller.hasListAccess, action: #selector(allowList)))
    status.addRow(with: statusRow(String(format: localized("%@:"), accessibilityListName()), granted: controller.hasAccessibility, action: #selector(allowAccessibility)))
    if let problem = controller.listAccessError, !controller.hasListAccess {
      let note = NSTextField(wrappingLabelWithString: problem)
      note.textColor = .systemRed
      note.preferredMaxLayoutWidth = 300
      status.addRow(with: [NSGridCell.emptyContentView, note])
    }
    status.column(at: 0).xPlacement = .trailing
    let height = NSButton(title: localized("Allow…"), target: nil, action: nil).fittingSize.height
    for index in 0..<2 {
      status.row(at: index).height = height
      status.row(at: index).yPlacement = .center
    }
  }

  private func statusRow(_ title: String, granted: Bool, action: Selector) -> [NSView] {
    let label = NSTextField(labelWithString: title)
    guard granted else {
      let button = NSButton(title: localized("Allow…"), target: self, action: action)
      return [label, button]
    }
    let value = NSTextField(labelWithString: localized("Allowed"))
    value.textColor = .secondaryLabelColor
    return [label, value]
  }

  private func refillApps() {
    Self.empty(apps)
    for (tag, entry) in entries.enumerated() {
      let popup = NSPopUpButton()
      popup.addItems(withTitles: [localized("Shown"), localized("Hidden")])
      popup.selectItem(at: entry.section == .hidden ? 1 : 0)
      popup.tag = tag
      popup.target = self
      popup.action = #selector(sectionChanged(_:))
      let label = NSTextField(labelWithString: entry.name)
      popup.setAccessibilityTitleUIElement(label)
      apps.addRow(with: entry.isMovable ? [label, popup, moveButtons(tag)] : [label, popup])
    }
    guard entries.isEmpty else { return }
    let note = controller.hasListAccess ? localized("No apps with a menu bar icon are running.") : localized("Allow access to the menu bar list to see your apps.")
    apps.addRow(with: [NSTextField(labelWithString: note)])
  }

  /// Up and down for a Shown app, so the list order becomes the menu bar order on Apply Order.
  private func moveButtons(_ tag: Int) -> NSView {
    let up = arrowButton("chevron.up", localized("Move Up"), #selector(moveUp(_:)), tag)
    up.isEnabled = tag > 0 && entries[tag - 1].isMovable
    let down = arrowButton("chevron.down", localized("Move Down"), #selector(moveDown(_:)), tag)
    down.isEnabled = tag + 1 < entries.count && entries[tag + 1].isMovable
    let row = NSStackView(views: [up, down])
    row.spacing = 2
    return row
  }

  private func arrowButton(_ symbol: String, _ label: String, _ action: Selector, _ tag: Int) -> NSButton {
    let image = NSImage(systemSymbolName: symbol, accessibilityDescription: label) ?? NSImage()
    let button = NSButton(image: image, target: self, action: action)
    button.isBordered = false
    button.toolTip = label
    button.tag = tag
    return button
  }

  @objc private func moveUp(_ sender: NSButton) { move(sender.tag, by: -1) }
  @objc private func moveDown(_ sender: NSButton) { move(sender.tag, by: 1) }

  private func move(_ index: Int, by step: Int) {
    let other = index + step
    guard entries.indices.contains(index), entries.indices.contains(other), entries[index].isMovable, entries[other].isMovable
    else { return }
    entries.swapAt(index, other)
    shown = nil
    applyButton.isEnabled = true
    refillApps()
  }

  /// Drags the icons into the new order. The pointer moves for a moment and comes back.
  @objc private func applyOrder() {
    applyButton.isEnabled = false
    Task {
      if await !controller.arrange(entries) { NSSound.beep() }
      refresh()
    }
  }

  /// Removing a grid row leaves its views on screen, so a refill would draw over the old rows without this.
  private static func empty(_ grid: NSGridView) {
    while grid.numberOfRows > 0 { grid.removeRow(at: 0) }
    while grid.numberOfColumns > 0 { grid.removeColumn(at: 0) }
    grid.subviews.forEach { $0.removeFromSuperview() }
  }

  private func refreshShortcut() {
    let key = Store.hotkey()
    recorder.state = .off
    clearButton.isHidden = key == nil
    if let key {
      recorder.title = key.label
      return
    }
    let center = NSMutableParagraphStyle()
    center.alignment = .center
    recorder.attributedTitle = NSAttributedString(
      string: localized("Record Shortcut"),
      attributes: [.foregroundColor: NSColor.secondaryLabelColor, .font: NSFont.systemFont(ofSize: NSFont.systemFontSize), .paragraphStyle: center])
  }

  private func fitToContent() {
    guard let size = window.contentView?.fittingSize else { return }
    var frame = window.frameRect(forContentRect: NSRect(origin: .zero, size: size))
    frame.origin = NSPoint(x: window.frame.minX, y: window.frame.maxY - frame.height)
    window.setFrame(frame, display: true, animate: false)
  }

  @objc private func sectionChanged(_ sender: NSPopUpButton) {
    guard entries.indices.contains(sender.tag) else { return }
    controller.setSection(sender.indexOfSelectedItem == 1 ? .hidden : .shown, for: entries[sender.tag].id)
  }

  @objc private func allowList() {
    controller.requestListAccess()
    refresh()
  }

  @objc private func allowAccessibility() { Reveal.requestAccessibility() }

  @objc private func clear() {
    stopRecording()
    showWarning(nil)
    controller.setHotkey(nil)
    refreshShortcut()
  }

  /// A click on the recorder that is listening cancels it. The global shortcut would swallow the combination
  /// being typed, so it is off while recording.
  @objc private func record(_ sender: NSButton) {
    let wasRecording = recording != nil
    stopRecording()
    showWarning(nil)
    guard !wasRecording else { return }
    controller.setRecording(true)
    sender.state = .on
    sender.title = localized("Type Shortcut…")
    recording = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [unowned self] event in handle(event) }
  }

  private func handle(_ event: NSEvent) -> NSEvent? {
    guard !event.isARepeat else { return nil }
    let flags = event.modifierFlags.intersection([.command, .option, .control, .shift])
    switch (Int(event.keyCode), flags.isEmpty) {
    case (kVK_Escape, true):
      stopRecording()
    case (kVK_Tab, _):
      stopRecording()
      return event
    case (kVK_Delete, true), (kVK_ForwardDelete, true):
      controller.setHotkey(nil)
      stopRecording()
    default:
      accept(event)
    }
    return nil
  }

  private func accept(_ event: NSEvent) {
    guard let key = Hotkey(event: event) else {
      showWarning(localized("Use ⌘, ⌥ or ⌃ in the shortcut."))
      NSSound.beep()
      return
    }
    if let held = controller.record(key) {
      showWarning(held.message)
      NSSound.beep()
    } else {
      showWarning(nil)
      stopRecording()
    }
  }

  private func stopRecording() {
    guard let recording else { return }
    NSEvent.removeMonitor(recording)
    self.recording = nil
    controller.setRecording(false)
    refreshShortcut()
  }

  private func showWarning(_ text: String?) {
    warning.stringValue = text ?? ""
    warning.isHidden = text == nil
    if let text {
      NSAccessibility.post(
        element: warning, notification: .announcementRequested,
        userInfo: [.announcement: text, .priority: NSAccessibilityPriorityLevel.high.rawValue])
    }
    fitToContent()
  }

  @objc private func confirmReset() {
    stopRecording()
    Self.resetAlert().beginSheetModal(for: window) { [unowned self] response in
      guard response == .alertFirstButtonReturn else { return }
      controller.resetToDefaults()
      showWarning(nil)
      refresh()
    }
  }

  static func resetAlert() -> NSAlert {
    let alert = NSAlert()
    alert.messageText = localized("Reset RoomyBar to its defaults?")
    alert.informativeText = localized("Every app comes back to the menu bar and the shortcut returns to its default. Start at Login and the icon's place in the menu bar don't change.")
    alert.addButton(withTitle: localized("Reset")).hasDestructiveAction = true
    alert.addButton(withTitle: localized("Cancel"))
    return alert
  }
}
