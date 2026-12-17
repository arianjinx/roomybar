import Foundation
import Testing
import RoomyCore

@Test func `a reset leaves only the defaults, the menu bar spot and the login record`() throws {
  let domain = "me.arianpradana.roomybar.reset-test"
  let defaults = try #require(UserDefaults(suiteName: domain))
  defer { defaults.removePersistentDomain(forName: domain) }
  defaults.setPersistentDomain([
    "hidden": ["com.a"], "switchedOff": ["com.a"], "hotkey.panel": Data(),
    "NSWindow Frame RoomyBar Settings": "10 10 420 270",
    "NSStatusItem Preferred Position roomybar": 330.0, "loginItemConfigured": true,
  ], forName: domain)

  ResetToDefaults.run(defaults, domain: domain)

  let left = try #require(defaults.persistentDomain(forName: domain))
  #expect(left.keys.sorted() == ["NSStatusItem Preferred Position roomybar", "loginItemConfigured"])
  #expect(defaults.object(forKey: "hidden") == nil)
}
