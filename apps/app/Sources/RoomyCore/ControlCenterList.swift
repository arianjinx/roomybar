import Foundation

/// One app in Control Center's "Allow in the Menu Bar" list.
public struct TrackedApp: Equatable, Sendable {
  public let id: String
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
public enum ControlCenterList {
  public static let key = "trackedApplications"

  /// The apps in `data`, or nil when it is not a property list array.
  public static func apps(in data: Data) -> [TrackedApp]? {
    guard let list = decode(data) else { return nil }
    return list.compactMap { entry in
      guard let record = entry as? [String: Any], let allowed = record["isAllowed"] as? Bool,
        let id = bundleID(record["location"])
      else { return nil }
      let helpers = (record["menuItemLocations"] as? [Any] ?? []).compactMap(bundleID).filter { $0 != id }
      return TrackedApp(id: id, isAllowed: allowed, helpers: helpers)
    }
  }

  /// `data` with the switch of each app in `ids` set to `allowed`, every other byte of meaning untouched.
  /// Returns nil when `data` cannot be read or none of the ids has a record to edit.
  public static func setting(_ ids: Set<String>, allowed: Bool, in data: Data) -> Data? {
    guard var list = decode(data) else { return nil }
    var edited = false
    for index in list.indices {
      guard var record = list[index] as? [String: Any], record["isAllowed"] is Bool,
        let id = bundleID(record["location"]), ids.contains(id)
      else { continue }
      record["isAllowed"] = allowed
      list[index] = record
      edited = true
    }
    guard edited else { return nil }
    return try? PropertyListSerialization.data(fromPropertyList: list, format: .binary, options: 0)
  }

  private static func decode(_ data: Data) -> [Any]? {
    try? PropertyListSerialization.propertyList(from: data, options: [], format: nil) as? [Any]
  }

  private static func bundleID(_ location: Any?) -> String? {
    guard let location = location as? [String: Any], let bundle = location["bundle"] as? [String: Any] else { return nil }
    return bundle["_0"] as? String
  }
}
