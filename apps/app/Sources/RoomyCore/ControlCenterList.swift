import Foundation

/// One app in Control Center's "Allow in the Menu Bar" list.
public struct TrackedApp: Equatable, Sendable {
  public let id: String
  /// On while any record of the app is on: one record left on can still draw its icon.
  public let isAllowed: Bool
  /// Bundle ids of other processes that draw this app's items, such as a login item inside it.
  public let helpers: [String]

  public init(id: String, isAllowed: Bool, helpers: [String] = []) {
    self.id = id
    self.isAllowed = isAllowed
    self.helpers = helpers
  }
}

/// Reads and edits the `trackedApplications` value of Control Center's preferences: a binary property list
/// holding an array that alternates a key marker with a record per app. Only `isAllowed` ever changes,
/// because the system ignores a record it did not write itself.
///
/// A record names its app by bundle id, or, for an ad hoc signed app, by the path of its binary. One app can
/// have both kinds, so the records of one app read as one `TrackedApp` and are edited together.
public enum ControlCenterList {
  public static let key = "trackedApplications"

  /// The bundle id of the app a binary belongs to, or nil when it belongs to none.
  public typealias BinaryOwner = (URL) -> String?

  /// The apps in `data`, one per bundle id, or nil when it is not a property list array.
  public static func apps(in data: Data, binaryOwner: BinaryOwner = appID(ofBinary:)) -> [TrackedApp]? {
    guard let list = decode(data) else { return nil }
    var apps: [TrackedApp] = []
    var at: [String: Int] = [:]
    for entry in list {
      guard let record = entry as? [String: Any], let allowed = record["isAllowed"] as? Bool,
        let id = appID(record["location"], binaryOwner)
      else { continue }
      let helpers = (record["menuItemLocations"] as? [Any] ?? []).compactMap { appID($0, binaryOwner) }.filter { $0 != id }
      guard let index = at[id] else {
        at[id] = apps.count
        apps.append(TrackedApp(id: id, isAllowed: allowed, helpers: helpers))
        continue
      }
      let seen = apps[index]
      apps[index] = TrackedApp(
        id: id, isAllowed: seen.isAllowed || allowed, helpers: seen.helpers + helpers.filter { !seen.helpers.contains($0) })
    }
    return apps
  }

  /// `data` with every record of each app in `ids` set to `allowed`, every other byte of meaning untouched.
  /// Returns nil when `data` cannot be read or none of the ids has a record to edit.
  public static func setting(
    _ ids: Set<String>, allowed: Bool, in data: Data, binaryOwner: BinaryOwner = appID(ofBinary:)
  ) -> Data? {
    guard var list = decode(data) else { return nil }
    var edited = false
    for index in list.indices {
      guard var record = list[index] as? [String: Any], record["isAllowed"] is Bool,
        let id = appID(record["location"], binaryOwner), ids.contains(id)
      else { continue }
      record["isAllowed"] = allowed
      list[index] = record
      edited = true
    }
    guard edited else { return nil }
    return try? PropertyListSerialization.data(fromPropertyList: list, format: .binary, options: 0)
  }

  /// The `CFBundleIdentifier` of the nearest `.app` folder around `binary`, read from its Info.plist.
  public static func appID(ofBinary binary: URL) -> String? {
    var folder = binary.standardizedFileURL
    while folder.pathComponents.count > 1 {
      folder.deleteLastPathComponent()
      guard folder.pathExtension == "app" else { continue }
      guard let data = try? Data(contentsOf: folder.appending(path: "Contents/Info.plist")),
        let info = try? PropertyListSerialization.propertyList(from: data, options: [], format: nil) as? [String: Any]
      else { return nil }
      return info["CFBundleIdentifier"] as? String
    }
    return nil
  }

  private static func decode(_ data: Data) -> [Any]? {
    try? PropertyListSerialization.propertyList(from: data, options: [], format: nil) as? [Any]
  }

  private static func appID(_ location: Any?, _ binaryOwner: BinaryOwner) -> String? {
    guard let location = location as? [String: Any] else { return nil }
    if let bundle = location["bundle"] as? [String: Any] { return bundle["_0"] as? String }
    guard let binary = location["adhocBinary"] as? [String: Any], let url = url(binary["_0"]) else { return nil }
    return binaryOwner(url)
  }

  /// A URL as Swift's Codable writes it: a `relative` string, with an optional `base` URL of the same shape.
  private static func url(_ coded: Any?) -> URL? {
    guard let coded = coded as? [String: Any], let relative = coded["relative"] as? String else { return nil }
    return URL(string: relative, relativeTo: url(coded["base"]))
  }
}
