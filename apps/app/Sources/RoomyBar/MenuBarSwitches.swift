import AppKit
import RoomyCore
import UniformTypeIdentifiers

/// Control Center's "Allow in the Menu Bar" list: the one protected file macOS keeps it in. Reads and writes go
/// through CFPreferences with the file's absolute path, which is how the menu bar agent hears about a change.
/// Access comes from Full Disk Access or from the person picking that one file in an Open panel. macOS can drop the
/// pick's grant, as it did after a restart, so every read that works keeps a security-scoped bookmark, and each
/// launch takes its access back from that bookmark before the first read.
final class MenuBarSwitches {
  private static let folder = NSHomeDirectory() + "/Library/Group Containers/group.com.apple.controlcenter/Library/Preferences"
  private static let fileName = "group.com.apple.controlcenter.plist"
  private static let domain = folder + "/group.com.apple.controlcenter"
  private static let file = URL(fileURLWithPath: folder).appending(path: fileName)
  private var scoped: URL?

  init() { resumeAccess() }

  /// The apps in the list, or nil when macOS keeps the file from this app.
  func apps() -> [TrackedApp]? {
    guard let data = listData() else { return nil }
    return ControlCenterList.apps(in: data)
  }

  /// Sets the switch of every app in `ids`. False when the write did not reach the file.
  @discardableResult
  func set(_ ids: Set<String>, allowed: Bool) -> Bool {
    guard let data = listData(), let edited = ControlCenterList.setting(ids, allowed: allowed, in: data) else { return false }
    let domain = Self.domain as CFString
    CFPreferencesSetValue(ControlCenterList.key as CFString, edited as CFData, domain, kCFPreferencesCurrentUser, kCFPreferencesAnyHost)
    return CFPreferencesSynchronize(domain, kCFPreferencesCurrentUser, kCFPreferencesAnyHost)
  }

  /// What the Open panel ended in. `failed` carries the text Settings shows, so a pick that did not work never fails silently.
  enum Access {
    case granted
    case cancelled
    case failed(String)
  }

  /// Opens a panel with the file already selected and keeps the file the person picks.
  func requestAccess() -> Access {
    let panel = NSOpenPanel()
    panel.directoryURL = URL(fileURLWithPath: Self.folder).appending(path: Self.fileName)
    panel.allowedContentTypes = [UTType.propertyList]
    panel.canChooseDirectories = false
    panel.allowsMultipleSelection = false
    panel.message = String(format: localized("Choose %@ and press Allow."), Self.fileName)
    panel.prompt = localized("Allow")
    NSApp.activate()
    guard panel.runModal() == .OK, let url = panel.url else { return apps() == nil ? .cancelled : .granted }
    guard url.standardizedFileURL.path == Self.file.path else {
      return .failed(String(format: localized("Choose the file named %@."), Self.fileName))
    }
    if let problem = keep(url) { return .failed(String(format: localized("RoomyBar could not save its access: %@"), problem)) }
    return apps() == nil ? .failed(localized("macOS did not let RoomyBar read that file.")) : .granted
  }

  /// CFPreferences keeps a refused read for the life of the process and never asks again, so a pick could not
  /// take effect until a restart. The file is opened first, and CFPreferences is asked only once macOS allows it.
  private func listData() -> Data? {
    guard let probe = FileHandle(forReadingAtPath: Self.file.path) else { return nil }
    try? probe.close()
    if scoped == nil { _ = keep(Self.file) }
    CFPreferencesSynchronize(Self.domain as CFString, kCFPreferencesCurrentUser, kCFPreferencesAnyHost)
    let value = CFPreferencesCopyValue(
      ControlCenterList.key as CFString, Self.domain as CFString, kCFPreferencesCurrentUser, kCFPreferencesAnyHost)
    return value as? Data
  }

  /// Saves a bookmark of `url` and takes its access, so the next launch reads without a pick. The error text, or nil.
  private func keep(_ url: URL) -> String? {
    do {
      let bookmark = try url.bookmarkData(options: .withSecurityScope, includingResourceValuesForKeys: nil, relativeTo: nil)
      Store.saveListBookmark(bookmark)
      take(bookmark)
      return nil
    } catch {
      return error.localizedDescription
    }
  }

  private func resumeAccess() {
    guard let bookmark = Store.listBookmark else { return }
    take(bookmark)
  }

  /// A bookmark goes stale when Control Center's list is written to a new file; it is saved again once its access is back.
  private func take(_ bookmark: Data) {
    var stale = false
    guard let url = try? URL(resolvingBookmarkData: bookmark, options: .withSecurityScope, relativeTo: nil, bookmarkDataIsStale: &stale),
      url.startAccessingSecurityScopedResource()
    else { return }
    scoped?.stopAccessingSecurityScopedResource()
    scoped = url
    if stale, let fresh = try? url.bookmarkData(options: .withSecurityScope, includingResourceValuesForKeys: nil, relativeTo: nil) {
      Store.saveListBookmark(fresh)
    }
  }
}
