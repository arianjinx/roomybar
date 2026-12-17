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

@Test func `a binary belongs to the app folder around it`() throws {
  let root = FileManager.default.temporaryDirectory.appending(path: "roomybar-\(UInt64.random(in: 0...UInt64.max))")
  defer { try? FileManager.default.removeItem(at: root) }
  let app = root.appending(path: "Dimmer.app")
  try FileManager.default.createDirectory(at: app.appending(path: "Contents/MacOS"), withIntermediateDirectories: true)
  let info = try PropertyListSerialization.data(
    fromPropertyList: ["CFBundleIdentifier": "me.example.dimmer"], format: .xml, options: 0)
  try info.write(to: app.appending(path: "Contents/Info.plist"))

  #expect(ControlCenterList.appID(ofBinary: app.appending(path: "Contents/MacOS/Dimmer")) == "me.example.dimmer")
  #expect(ControlCenterList.appID(ofBinary: root.appending(path: "Loose/Dimmer")) == nil)
  #expect(ControlCenterList.appID(ofBinary: root.appending(path: "Gone.app/Contents/MacOS/Gone")) == nil)
}

/// A generated record: whose it is and how it names its app. `owner` nil means no app can be found for it.
private struct GeneratedRecord {
  let owner: String?
  let byBinary: Bool
  let allowed: Bool
}

private let binaries = Dictionary(uniqueKeysWithValues: ["com.a", "com.b", "com.c"].map { ("/Applications/\($0).app/Contents/MacOS/main", $0) })

private func owner(_ binary: URL) -> String? { binaries[binary.path] }

private func adhoc(_ path: String) -> [String: Any] { ["adhocBinary": ["_0": ["relative": "file://" + path]]] }

extension SplitMix64 {
  fileprivate mutating func records() -> [GeneratedRecord] {
    (0..<Int.random(in: 0...6, using: &self)).map { _ in
      let byBinary = Bool.random(using: &self)
      let owner = Int.random(in: 0..<5, using: &self) == 0 && byBinary ? nil : ["com.a", "com.b", "com.c"].randomElement(using: &self)
      return GeneratedRecord(owner: owner, byBinary: byBinary, allowed: Bool.random(using: &self))
    }
  }
}

private func encode(_ records: [GeneratedRecord]) throws -> (entries: [Any], data: Data) {
  let entries: [Any] = records.flatMap { generated -> [Any] in
    let location = generated.byBinary ? adhoc("/Applications/\(generated.owner ?? "nobody").app/Contents/MacOS/main") : bundle(generated.owner ?? "nobody")
    return [location, ["isAllowed": generated.allowed, "location": location, "when": 7]]
  }
  return (entries, try PropertyListSerialization.data(fromPropertyList: entries, format: .binary, options: 0))
}

@Suite struct ListProperties {
  static let rounds = 500

  @Test func `an app is on while any record of it is on, whether the record names its bundle or its binary`() throws {
    var rng = SplitMix64(state: SplitMix64.seed &+ 20)
    for _ in 0..<Self.rounds {
      let records = rng.records()
      var expected: [(id: String, on: Bool)] = []
      for record in records {
        guard let id = record.owner else { continue }
        if let at = expected.firstIndex(where: { $0.id == id }) { expected[at].on = expected[at].on || record.allowed } else { expected.append((id, record.allowed)) }
      }
      let apps = try #require(ControlCenterList.apps(in: try encode(records).data, binaryOwner: owner))
      #expect(apps.map(\.id) == expected.map(\.id), "\(records)")
      #expect(apps.map(\.isAllowed) == expected.map(\.on), "\(records)")
    }
  }

  @Test func `hiding apps turns off every record of them and leaves every other entry alone`() throws {
    var rng = SplitMix64(state: SplitMix64.seed &+ 21)
    for _ in 0..<Self.rounds {
      let records = rng.records()
      let ids = Set(["com.a", "com.b", "com.c"].filter { _ in Bool.random(using: &rng) })
      let (entries, data) = try encode(records)
      let hit = records.contains { $0.owner.map(ids.contains) == true }
      guard let edited = ControlCenterList.setting(ids, allowed: false, in: data, binaryOwner: owner) else {
        #expect(!hit, "\(ids) has a record in \(records) but nothing was edited")
        continue
      }
      let after = try #require(try PropertyListSerialization.propertyList(from: edited, options: [], format: nil) as? [Any])
      #expect(after.count == entries.count)
      for (index, record) in records.enumerated() {
        let (marker, entry) = (index * 2, index * 2 + 1)
        #expect((entries[marker] as? NSDictionary)?.isEqual(after[marker]) == true)
        guard let id = record.owner, ids.contains(id) else {
          #expect((entries[entry] as? NSDictionary)?.isEqual(after[entry]) == true, "\(record) changed")
          continue
        }
        #expect((after[entry] as? [String: Any])?["isAllowed"] as? Bool == false, "\(record) is still on")
      }
      for app in try #require(ControlCenterList.apps(in: edited, binaryOwner: owner)) where ids.contains(app.id) {
        #expect(!app.isAllowed, "\(app.id) still reads on")
      }
    }
  }

  /// A launch on a list mixing bundle and binary records, where the system ignores some writes: whatever the saved
  /// choice says, an app shows as Hidden exactly when no record of it is left on to draw its icon.
  @Test func `a chosen app shows as Hidden only when every record of it is off`() throws {
    var rng = SplitMix64(state: SplitMix64.seed &+ 22)
    for _ in 0..<Self.rounds {
      let records = rng.records()
      let ids = ["com.a", "com.b", "com.c"]
      let sections = Sections(
        hidden: Set(ids.filter { _ in Bool.random(using: &rng) }), switchedOff: Set(ids.filter { _ in Bool.random(using: &rng) }))
      var data = try encode(records).data
      let apps = try #require(ControlCenterList.apps(in: data, binaryOwner: owner))
      let plan = Arrangement.reconcile(sections, apps: apps, own: own).plan
      for (flip, allowed) in [(plan.turnOff, false), (plan.turnOn, true)] where Int.random(in: 0..<4, using: &rng) > 0 {
        data = ControlCenterList.setting(flip, allowed: allowed, in: data, binaryOwner: owner) ?? data
      }
      let raw = try #require(try PropertyListSerialization.propertyList(from: data, options: [], format: nil) as? [Any])
      for app in try #require(ControlCenterList.apps(in: data, binaryOwner: owner)) {
        let allOff = records.indices.filter { records[$0].owner == app.id }
          .allSatisfy { (raw[$0 * 2 + 1] as? [String: Any])?["isAllowed"] as? Bool == false }
        #expect((Arrangement.section(of: app) == .hidden) == allOff, "\(app.id) in \(records), \(sections)")
      }
    }
  }
}

@Test func `setting an app with no record or a list that is not an array edits nothing`() throws {
  #expect(ControlCenterList.setting(["com.missing"], allowed: false, in: try list()) == nil)
  #expect(ControlCenterList.setting(["com.a"], allowed: false, in: Data("nope".utf8)) == nil)
  #expect(ControlCenterList.apps(in: Data()) == nil)
}
