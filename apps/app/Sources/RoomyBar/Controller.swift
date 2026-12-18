import AppKit
import RoomyCore

/// An app the person can put in a section: one row of Settings.
struct Entry {
  let app: TrackedApp
  let name: String
  let section: Section
  /// The app's status items left to right; empty while it is Hidden or has no place RoomyBar can move.
  let items: [MenuBarPlaces.Item]

  var id: String { app.id }
  var isMovable: Bool { section == .shown && !items.isEmpty }
}

/// Owns the saved Shown and Hidden choices and brings Control Center's switches in line with them.
/// It acts only on a click, the shortcut and an app launching, so an idle RoomyBar does no work.
final class Controller {
  private let switches = MenuBarSwitches()
  private let own = Bundle.main.bundleIdentifier ?? Signature.bundlePrefix + "roomybar"
  private(set) var sections = Store.sections
  private var statusMenu: StatusMenu?
  private var pending: Task<Void, Never>?
  /// Apps the person chose to relaunch, so their icons move: each opens again once it quits.
  private var relaunching: Set<String> = []
  /// Watches the running apps for a quit. NSWorkspace posts no did-terminate for a menu bar app, which has no Dock icon.
  private var quits: NSKeyValueObservation?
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
    quits = NSWorkspace.shared.observe(\.runningApplications) { [unowned self] _, change in
      guard change.kind == .removal else { return }
      MainActor.assumeIsolated { appsQuit() }
    }
    writeWaitingPlaces()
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
      .filter { Arrangement.isEligible($0.id, own: own) && Arrangement.section(of: $0) == .hidden }
      .compactMap { HiddenApp($0) }
      .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
  }

  /// The apps Settings lists: the running ones and the ones already hidden. Shown apps come first, left to right as
  /// the menu bar shows them, with the ones RoomyBar cannot move last; then the hidden ones by name.
  func arrangeable() -> [Entry] {
    guard let apps = switches.apps() else { return [] }
    let waiting = Store.waitingPlaces
    var entries: [Entry] = []
    for app in apps where Arrangement.isEligible(app.id, own: own) {
      let section = Arrangement.section(of: app)
      guard section == .hidden || !Reveal.running(app).isEmpty else { continue }
      let items = section == .shown ? MenuBarPlaces.items(of: app, waiting: waiting) : []
      entries.append(Entry(app: app, name: AppInfo.name(app.id), section: section, items: items))
    }
    entries.sort { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    let shown: [Entry] = entries.filter { $0.section == .shown }.sorted { Self.left($0) > Self.left($1) }
    let hidden: [Entry] = entries.filter { $0.section == .hidden }
    return shown + hidden
  }

  /// Where an entry's first icon sits, for sorting left to right; an app with no icon RoomyBar can move sorts last.
  private static func left(_ entry: Entry) -> Double {
    guard let first = entry.items.first else { return -Double.infinity }
    return first.position ?? -1
  }

  /// Saves the places that put the movable apps of `order` left to right in that order. An app that is not running
  /// gets its places now. A running app would put its icon back where it was, so its places wait until it quits.
  /// Returns the bundle ids of the running apps whose places wait.
  /// RoomyBar's own icon goes first, left of the apps it shows, and moves when RoomyBar next opens.
  func arrange(_ order: [Entry]) -> [String] {
    let movable = order.filter(\.isMovable)
    let ownKey = MenuBarPlaces.prefix + Signature.appID
    let ownItem = MenuBarPlaces.Item(domain: own, key: ownKey, position: UserDefaults.standard.object(forKey: ownKey) as? Double)
    let wanted = [MenuBarItem(id: ownItem.id, width: statusMenu?.anchor.map { Double($0.width) } ?? MenuBarPlaces.usualWidth, position: ownItem.position)]
      + movable.flatMap { entry -> [MenuBarItem] in
        let width = MenuBarPlaces.width(of: entry.app)
        return entry.items.map { MenuBarItem(id: $0.id, width: width, position: $0.position) }
      }
    let byID = Dictionary(([ownItem] + movable.flatMap(\.items)).map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
    var byDomain: [String: [String: Double]] = [:]
    for (id, place) in MenuBarOrder.positions(wanted, edge: MenuBarPlaces.systemEdge()) {
      guard let item = byID[id] else { continue }
      byDomain[item.domain, default: [:]][item.key] = place
    }
    if let place = byDomain.removeValue(forKey: own)?[ownKey] { UserDefaults.standard.set(place, forKey: ownKey) }
    var waiting = Store.waitingPlaces
    for (domain, places) in byDomain {
      if NSRunningApplication.runningApplications(withBundleIdentifier: domain).isEmpty {
        MenuBarPlaces.write(places, in: domain)
      } else {
        waiting[domain, default: [:]].merge(places) { _, new in new }
      }
    }
    Store.waitingPlaces = waiting
    return byDomain.keys.filter { waiting[$0] != nil }.sorted()
  }

  /// Quits each app so its waiting places are written, then opens it again. Only the person's click on Relaunch
  /// calls this; an app that refuses to quit keeps its places waiting.
  func relaunch(_ ids: [String]) {
    relaunching.formUnion(ids)
    for id in ids {
      for app in NSRunningApplication.runningApplications(withBundleIdentifier: id) { app.terminate() }
    }
  }

  /// A quit app may already have lost its bundle id, so this looks at what still runs instead of at the app that quit.
  private func appsQuit() {
    writeWaitingPlaces()
    for id in relaunching where NSRunningApplication.runningApplications(withBundleIdentifier: id).isEmpty {
      relaunching.remove(id)
      guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) else { continue }
      NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration(), completionHandler: nil)
    }
  }

  /// Writes the waiting places of every app that is not running: at launch, and after any app quits.
  private func writeWaitingPlaces() {
    for (id, places) in Store.waitingPlaces where NSRunningApplication.runningApplications(withBundleIdentifier: id).isEmpty {
      MenuBarPlaces.write(places, in: id)
      Store.waitingPlaces[id] = nil
    }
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
