import Foundation
import Testing
import RoomyCore

let repo = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()

func keysInSources() throws -> Set<String> {
  var keys = Set(standardMenuShortcuts.values)
  let sources = try #require(
    FileManager.default.enumerator(at: repo.appending(path: "Sources"), includingPropertiesForKeys: nil))
  for case let file as URL in sources where file.pathExtension == "swift" {
    let text = try String(contentsOf: file, encoding: .utf8)
    for match in text.matches(of: #/localized\("((?:[^"\\]|\\.)*)"\)/#) { keys.insert(String(match.output.1)) }
  }
  return keys
}

/// Every conversion in a String(format:) string, such as %@, %d, %1$@ or %ld. A translation that adds
/// one, %s included, would read a missing argument, so the test must see them all; %% is literal text.
func formatSpecifiers(_ s: String) -> [String] {
  s.matches(of: /%(?:\d+\$)?[-+ #0'.\d]*(?:hh|h|ll|l|q|z|t|j|L)?[@%a-zA-Z]/).map { String($0.output) }.filter { $0 != "%%" }
}

@Test(arguments: ["id", "de", "es", "fr", "ja", "zh-Hans"])
func `every language translates every string the app shows`(language: String) throws {
  let file = repo.appending(path: "assets/Localizations/\(language).lproj/Localizable.strings")
  let table = try #require(
    try PropertyListSerialization.propertyList(from: Data(contentsOf: file), format: nil) as? [String: String])
  let expected = try keysInSources()
  #expect(expected.count > 30)
  #expect(expected.subtracting(table.keys).sorted() == [], "missing in \(language)")
  #expect(Set(table.keys).subtracting(expected).sorted() == [], "unused in \(language)")
  for (key, value) in table {
    #expect(formatSpecifiers(key) == formatSpecifiers(value), "\(language): \(key) -> \(value)")
    #expect(!value.isEmpty)
  }
}
