import Foundation
import RoomyCore
import Testing

@Test(arguments: [
  (27, 0, "Device Control and Data Access"), (27, 2, "Device Control and Data Access"),
  (27, 3, "System & App Protection Override"), (28, 0, "System & App Protection Override"),
])
func `the Accessibility list takes the name its macOS shows`(major: Int, minor: Int, name: String) {
  let version = OperatingSystemVersion(majorVersion: major, minorVersion: minor, patchVersion: 0)
  #expect(accessibilityListName(macOS: version) == name)
}
