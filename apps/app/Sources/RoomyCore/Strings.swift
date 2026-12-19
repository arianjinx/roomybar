import Foundation

/// The text for `key` in the person's language, from the app's Localizable.strings, or `key` itself.
public func localized(_ key: String) -> String { Bundle.main.localizedString(forKey: key, value: nil, table: nil) }

/// The name of the System Settings › Privacy & Security list that holds the Accessibility permission, in
/// the person's language. macOS 27, RoomyBar's minimum, calls it Device Control and Data Access; its link
/// anchor and the permission behind it kept their old names. Every text that sends the person to that
/// list takes its name from here, so a later rename changes one line.
public func accessibilityListName() -> String { localized("Device Control and Data Access") }
