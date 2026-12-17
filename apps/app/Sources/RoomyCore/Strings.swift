import Foundation

/// The text for `key` in the person's language, from the app's Localizable.strings, or `key` itself.
public func localized(_ key: String) -> String { Bundle.main.localizedString(forKey: key, value: nil, table: nil) }
