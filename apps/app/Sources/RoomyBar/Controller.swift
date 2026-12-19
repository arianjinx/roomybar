import AppKit
import RoomyCore

/// An app the person can put in a section: one row of Settings.
struct Entry {
  let app: TrackedApp
  let name: String
  let section: Section
  /// Where the app's leftmost icon sits on screen; nil while it is Hidden or Accessibility cannot tell.
  let frame: CGRect?

  var id: String { app.id }
  var isMovable: Bool { section == .shown && frame != nil }
}

/// Owns the saved Shown and Hidden choices and brings Control Center's switches in line with them.
/// It acts only on a click, the shortcut and an app launching, so an idle RoomyBar does no work.
final class Controller {
  private let switches = MenuBarSwitches()
  private var reveals = Reveals()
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
    if let order = Store.launchOrder { Task { await arrangeAtLaunch(order) } }
    Store.signalReady()
  }


  var hasListAccess: Bool { switches.apps() != nil }
  var hasAccessibility: Bool { AXIsProcessTrusted() }

  /// The list as the saved choices see it, with an app turned on for a moment to open its menu still off.
  private func listed() -> [TrackedApp]? { switches.apps().map(reveals.settled) }

  /// Turns off the hidden apps that are on, and turns back on what RoomyBar switched off and no longer hides.
  /// At launch this also undoes what a crash left behind.
  func reconcile(shown: Set<String> = []) {
    guard let apps = listed() else { return }
    apply(Arrangement.reconcile(sections, apps: apps, own: own, shown: shown))
  }

  func setSection(_ section: Section, for id: String) {
    if section == .hidden { sections.hidden.insert(id) } else { sections.hidden.remove(id) }
    reconcile(shown: section == .shown ? [id] : [])
  }

  /// Every switch RoomyBar turned off goes back on, so no icon stays gone while the app is not running.
  func restoreOnQuit() {
    guard let apps = listed() else { return }
    apply(Arrangement.restoreAll(sections, apps: apps))
    let left = reveals.endAll()
    if !left.isEmpty { switches.set(left, allowed: false) }
  }

  /// Every saved choice goes, every app comes back to the menu bar, and the shortcut returns to its default.
  func resetToDefaults() {
    if let apps = listed() { write(Arrangement.restoreAll(sections, apps: apps).plan) }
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
    guard let apps = listed() else { return }
    sections = Arrangement.confirm(sections, plan: result.plan, apps: apps)
    Store.sections = sections
  }

  private func write(_ plan: Plan) {
    reveals.wrote(plan)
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
    guard let apps = listed() else { return nil }
    return apps
      .filter { Arrangement.isEligible($0.id, own: own) && Arrangement.section(of: $0) == .hidden }
      .compactMap { HiddenApp($0) }
      .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
  }

  /// The apps Settings lists: the running ones and the ones already hidden. Shown apps come first, left to right as
  /// the menu bar shows them, with the ones RoomyBar cannot move last; then the hidden ones by name.
  func arrangeable() -> [Entry] {
    guard let apps = listed() else { return [] }
    var entries: [Entry] = []
    for app in apps where Arrangement.isEligible(app.id, own: own) {
      let section = Arrangement.section(of: app)
      guard section == .hidden || !Reveal.running(app).isEmpty else { continue }
      let frame = section == .shown ? MenuBarDrag.frame(of: [app.id] + app.helpers) : nil
      entries.append(Entry(app: app, name: AppInfo.name(app.id), section: section, frame: frame))
    }
    entries.sort { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    let shown: [Entry] = entries.filter { $0.section == .shown }.sorted { Self.left($0) > Self.left($1) }
    let hidden: [Entry] = entries.filter { $0.section == .hidden }
    return shown + hidden
  }

  /// Where an entry's first icon sits, for sorting left to right; an app with no icon RoomyBar can move sorts last.
  private static func left(_ entry: Entry) -> Double {
    guard let frame = entry.frame else { return -Double.infinity }
    return -frame.minX
  }

  /// ⌘-drags the movable apps of `order` into that order, left to right, with RoomyBar's own icon first, then reads
  /// the bar again. Returns whether it shows the order asked. The drags move the pointer, so only Apply Order and a
  /// launch with `-order` call this.
  func arrange(_ order: [Entry]) async -> Bool {
    guard AXIsProcessTrusted() else {
      Reveal.requestAccessibility()
      return false
    }
    var owners = Dictionary(order.filter(\.isMovable).map { ($0.id, [$0.app.id] + $0.app.helpers) }, uniquingKeysWith: { first, _ in first })
    owners[own] = [own]
    let wanted = [own] + order.filter(\.isMovable).map(\.id).filter { $0 != own }
    let bar = { () -> (order: [String], frames: [String: CGRect]) in
      let frames = owners.compactMapValues(MenuBarDrag.frame(of:))
      return (frames.keys.sorted { frames[$0]?.minX ?? 0 < frames[$1]?.minX ?? 0 }, frames)
    }
    for move in MenuBarOrder.moves(current: bar().order, wanted: wanted) {
      let frames = bar().frames
      guard let item = frames[move.item], let anchor = frames[move.anchor] else { continue }
      let x = move.side == .before ? anchor.minX + 2 : anchor.maxX - 2
      await MenuBarDrag.drag(from: CGPoint(x: item.midX, y: item.midY), to: CGPoint(x: x, y: anchor.midY))
    }
    let shown = bar().order
    return shown == wanted.filter(shown.contains)
  }

  /// A launch with `-order '(<bundle id>, …)'` arranges those apps once the menu bar has listed them.
  private func arrangeAtLaunch(_ ids: [String]) async {
    guard (try? await Task.sleep(for: Self.listingDelay)) != nil else { return }
    let entries = arrangeable()
    _ = await arrange(ids.compactMap { id in entries.first { $0.id == id } })
  }

  func togglePanel() { panel.toggle(below: statusMenu?.anchor) }
  func showPanel() { panel.show(below: statusMenu?.anchor) }
  func closePanel() { panel.close() }

  func openSettings() {
    closePanel()
    settings.show()
  }

  /// An app that starts while its switch is off never makes its menu bar item, and keeps one it made after the switch
  /// goes off again. This is how long the switch stays on for it to make one: it took up to 130 ms on macOS 27.2, and an
  /// on and off with no pause between can reach the app as no change at all.
  private static let itemPause = Duration.milliseconds(300)

  /// Opens the app's real menu, or asks for the permission that is missing.
  func open(_ app: TrackedApp) {
    Task {
      var result = await Reveal.open(app)
      if case .notFound = result, switches.set([app.id], allowed: true) {
        reveals.begin(app.id)
        try? await Task.sleep(for: Self.itemPause)
        if reveals.end(app.id) { switches.set([app.id], allowed: false) }
        result = await Reveal.open(app)
      }
      switch result {
      case .opened: break
      case .needsAccessibility: Reveal.requestAccessibility()
      case .notFound: NSSound.beep()
      }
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
