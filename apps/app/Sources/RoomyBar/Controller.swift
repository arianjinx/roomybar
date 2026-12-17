import AppKit
import RoomyCore

/// An app the person can put in a section: one row of Settings.
struct Entry {
  let id: String
  let name: String
  let section: Section
}

/// Owns the saved Shown and Hidden choices and brings Control Center's switches in line with them.
/// It acts only on a click, the shortcut and an app launching, so an idle RoomyBar does no work.
final class Controller {
  private let switches = MenuBarSwitches()
  private let own = Bundle.main.bundleIdentifier ?? Signature.bundlePrefix + "roomybar"
  private(set) var sections = Store.sections
  private var statusMenu: StatusMenu?
  private var pending: Task<Void, Never>?
  private lazy var panel = Panel(controller: self)
  private lazy var settings = SettingsWindow(controller: self)
  private lazy var hotkeys = Hotkeys { [unowned self] in togglePanel() }

  /// MenuBarAgent lists a new app a moment after its icon appears; this is how long to wait before looking.
  private static let listingDelay = Duration.seconds(2)

  func start() {
    statusMenu = StatusMenu(controller: self)
    registerHotkey()
    if !sections.hidden.isEmpty || !sections.switchedOff.isEmpty { reconcile() }
    NSWorkspace.shared.notificationCenter.addObserver(
      forName: NSWorkspace.didLaunchApplicationNotification, object: nil, queue: .main
    ) { [unowned self] _ in
      MainActor.assumeIsolated { appLaunched() }
    }
    Store.signalReady()
  }


  var hasListAccess: Bool { switches.apps() != nil }
  var hasAccessibility: Bool { AXIsProcessTrusted() }

  /// Turns off the hidden apps that are on, and turns back on what RoomyBar switched off and no longer hides.
  /// At launch this also undoes what a crash left behind.
  func reconcile(shown: Set<String> = []) {
    guard let apps = switches.apps() else { return }
    apply(Arrangement.reconcile(sections, apps: apps, own: own, shown: shown))
  }

  func setSection(_ section: Section, for id: String) {
    if section == .hidden { sections.hidden.insert(id) } else { sections.hidden.remove(id) }
    reconcile(shown: section == .shown ? [id] : [])
  }

  /// Every switch RoomyBar turned off goes back on, so no icon stays gone while the app is not running.
  func restoreOnQuit() {
    guard let apps = switches.apps() else { return }
    apply(Arrangement.restoreAll(sections, apps: apps))
  }

  /// Every saved choice goes, every app comes back to the menu bar, and the shortcut returns to its default.
  func resetToDefaults() {
    if let apps = switches.apps() { write(Arrangement.restoreAll(sections, apps: apps).plan) }
    ResetToDefaults.run()
    sections = Store.sections
    registerHotkey()
  }

  /// The text of the last pick that failed, for Settings to show; nil after a pick that worked.
  private(set) var listAccessError: String?

  @discardableResult
  func requestListAccess() -> Bool {
    closePanel()
    switch switches.requestAccess() {
    case .granted:
      listAccessError = nil
      reconcile()
      return true
    case .cancelled:
      return false
    case .failed(let message):
      listAccessError = message
      return false
    }
  }

  /// The saved record goes to disk before any switch is flipped, then is corrected by what the list says afterwards.
  private func apply(_ result: Reconciliation) {
    sections = result.sections
    Store.sections = sections
    guard !result.plan.isEmpty else { return }
    write(result.plan)
    guard let apps = switches.apps() else { return }
    sections = Arrangement.confirm(sections, plan: result.plan, apps: apps)
    Store.sections = sections
  }

  private func write(_ plan: Plan) {
    if !plan.turnOff.isEmpty { switches.set(plan.turnOff, allowed: false) }
    if !plan.turnOn.isEmpty { switches.set(plan.turnOn, allowed: true) }
  }

  private func appLaunched() {
    guard !sections.hidden.isEmpty else { return }
    pending?.cancel()
    pending = Task {
      guard (try? await Task.sleep(for: Self.listingDelay)) != nil else { return }
      reconcile()
    }
  }


  /// The hidden apps that are running, so the panel can open them; nil when the list cannot be read.
  func hiddenApps() -> [HiddenApp]? {
    guard let apps = switches.apps() else { return nil }
    return apps
      .filter { Arrangement.isEligible($0.id, own: own) && Arrangement.section(of: $0, in: sections) == .hidden }
      .compactMap { HiddenApp($0) }
      .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
  }

  /// The apps Settings lists: the running ones and the ones already hidden.
  func arrangeable() -> [Entry] {
    guard let apps = switches.apps() else { return [] }
    return apps
      .filter { Arrangement.isEligible($0.id, own: own) }
      .map { ($0, Arrangement.section(of: $0, in: sections)) }
      .filter { $0.1 == .hidden || !Reveal.running($0.0).isEmpty }
      .map { Entry(id: $0.0.id, name: AppInfo.name($0.0.id), section: $0.1) }
      .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
  }


  func togglePanel() { panel.toggle(below: statusMenu?.anchor) }
  func showPanel() { panel.show(below: statusMenu?.anchor) }
  func closePanel() { panel.close() }

  func openSettings() {
    closePanel()
    settings.show()
  }

  /// Opens the app's real menu, or asks for the permission that is missing.
  func open(_ app: TrackedApp) {
    switch Reveal.open(app) {
    case .opened: break
    case .needsAccessibility: Reveal.requestAccessibility()
    case .notFound: NSSound.beep()
    }
  }

  func setHotkey(_ key: Hotkey?) {
    Store.setHotkey(key)
    registerHotkey()
  }

  /// Saves `key` unless something already holds it, and says what does.
  func record(_ key: Hotkey) -> Conflict? {
    if let held = conflict(key, system: Hotkeys.systemShortcuts()) { return held }
    let previous = Store.hotkey()
    Store.setHotkey(key)
    guard hotkeys.register(key) else {
      Store.setHotkey(previous)
      return .otherApp
    }
    return nil
  }

  /// The shortcut belongs to other apps while the recorder listens, or it would swallow the keys being typed.
  func setRecording(_ on: Bool) {
    if on { hotkeys.unregister() } else { registerHotkey() }
  }

  private func registerHotkey() { hotkeys.register(Store.hotkey()) }
}
