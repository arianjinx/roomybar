import Foundation
import RoomyCore

/// UserDefaults boundary. A missing hotkey key means the default shortcut; empty data means the person cleared it.
enum Store {
  private static let defaults = UserDefaults.standard

  private enum Key {
    static let hidden = "hidden"
    static let switchedOff = "switchedOff"
    static let hotkey = "hotkey.panel"
    static let waitingPlaces = "waitingPlaces"
  }

  /// Menu bar places saved for apps that were running, by bundle id then key. Each is written when its app quits.
  static var waitingPlaces: [String: [String: Double]] {
    get { defaults.dictionary(forKey: Key.waitingPlaces) as? [String: [String: Double]] ?? [:] }
    set { defaults.set(newValue, forKey: Key.waitingPlaces) }
  }

  static var sections: Sections {
    get {
      Sections(
        hidden: Set(defaults.stringArray(forKey: Key.hidden) ?? []),
        switchedOff: Set(defaults.stringArray(forKey: Key.switchedOff) ?? []))
    }
    set {
      defaults.set(newValue.hidden.sorted(), forKey: Key.hidden)
      defaults.set(newValue.switchedOff.sorted(), forKey: Key.switchedOff)
    }
  }

  static func hotkey() -> Hotkey? {
    guard let data = defaults.data(forKey: Key.hotkey) else { return Hotkey.panel }
    return try? JSONDecoder().decode(Hotkey.self, from: data)
  }

  static func setHotkey(_ key: Hotkey?) {
    defaults.set(key.flatMap { try? JSONEncoder().encode($0) } ?? Data(), forKey: Key.hotkey)
  }

  /// A launch argument `-readyFile <path>` makes the app create that file on its first run loop pass,
  /// so scripts/bench can time the start from outside, with no timer inside the app.
  static func signalReady() {
    guard let path = defaults.string(forKey: "readyFile") else { return }
    Task { _ = FileManager.default.createFile(atPath: path, contents: nil) }
  }

  /// The grant for Control Center's list lives in a file of its own, so a reset never takes the access away.
  static var listBookmark: Data? {
    get { try? Data(contentsOf: bookmarkFile) }
    set {
      guard let newValue else {
        try? FileManager.default.removeItem(at: bookmarkFile)
        return
      }
      try? FileManager.default.createDirectory(at: bookmarkFile.deletingLastPathComponent(), withIntermediateDirectories: true)
      try? newValue.write(to: bookmarkFile, options: .atomic)
    }
  }

  private static var bookmarkFile: URL {
    FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
      .appending(path: "RoomyBar/control-center-list.bookmark")
  }
}
