import Foundation
import Testing
import RoomyCore

private func bundle(_ id: String) -> [String: Any] { ["bundle": ["_0": id]] }

private func record(_ id: String, allowed: Bool, helpers: [String] = []) -> [String: Any] {
  [
    "isAllowed": allowed,
    "location": bundle(id),
    "menuItemLocations": ([id] + helpers).map(bundle),
    "extra": Data([1, 2, 3]),
    "count": 7,
    "when": Date(timeIntervalSince1970: 86_400),
  ]
}

private func list() throws -> Data {
  let entries: [Any] = [
    bundle("com.a"), record("com.a", allowed: true, helpers: ["com.a.helper"]),
    bundle("com.b"), record("com.b", allowed: false),
    ["adhocBinary": ["_0": ["relative": "file:///tmp/Thing"]]],
    ["isAllowed": true, "location": ["adhocBinary": ["_0": ["relative": "file:///tmp/Thing"]]]],
  ]
  return try PropertyListSerialization.data(fromPropertyList: entries, format: .binary, options: 0)
}

@Test func `the list names each app with its switch and helpers`() throws {
  let apps = try #require(ControlCenterList.apps(in: try list()))
  #expect(apps == [
    TrackedApp(id: "com.a", isAllowed: true, helpers: ["com.a.helper"]),
    TrackedApp(id: "com.b", isAllowed: false),
  ])
}

@Test func `setting a switch changes nothing else in the list`() throws {
  let original = try list()
  let off = try #require(ControlCenterList.setting(["com.a"], allowed: false, in: original))
  #expect(ControlCenterList.apps(in: off)?.map(\.isAllowed) == [false, false])
  let back = try #require(ControlCenterList.setting(["com.a"], allowed: true, in: off))
  let before = try PropertyListSerialization.propertyList(from: original, options: [], format: nil)
  let after = try PropertyListSerialization.propertyList(from: back, options: [], format: nil)
  #expect((before as? NSArray)?.isEqual(after) == true)
}

@Test func `setting an app with no record or a list that is not an array edits nothing`() throws {
  #expect(ControlCenterList.setting(["com.missing"], allowed: false, in: try list()) == nil)
  #expect(ControlCenterList.setting(["com.a"], allowed: false, in: Data("nope".utf8)) == nil)
  #expect(ControlCenterList.apps(in: Data()) == nil)
}
