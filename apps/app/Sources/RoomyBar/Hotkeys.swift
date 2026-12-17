import AppKit
import Carbon.HIToolbox
import RoomyCore

/// The panel's global shortcut through Carbon's RegisterEventHotKey: no Accessibility permission and no event tap.
final class Hotkeys {
  /// The four-character code "RMYB" that marks RoomyBar's hotkey event.
  private static let signature = OSType(0x524D_5942)

  private var ref: EventHotKeyRef?
  private let onPress: () -> Void

  init(onPress: @escaping () -> Void) {
    self.onPress = onPress
    let spec = [EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))]
    InstallEventHandler(GetApplicationEventTarget(), hotkeyPressed, 1, spec, Unmanaged.passUnretained(self).toOpaque(), nil)
  }

  /// Registers `key` exclusively, so macOS refuses one another app already holds that way. False when it refused.
  @discardableResult
  func register(_ key: Hotkey?) -> Bool {
    unregister()
    guard let key else { return true }
    let id = EventHotKeyID(signature: Self.signature, id: 1)
    return RegisterEventHotKey(key.keyCode, key.modifiers, id, GetApplicationEventTarget(), OptionBits(kEventHotKeyExclusive), &ref) == noErr
  }

  func unregister() {
    if let ref { UnregisterEventHotKey(ref) }
    ref = nil
  }

  /// The enabled shortcuts macOS itself uses. Those that need the fn key never match a recorded one.
  static func systemShortcuts() -> Set<KeyCombo> {
    var array: Unmanaged<CFArray>?
    guard CopySymbolicHotKeys(&array) == noErr, let list = array?.takeRetainedValue() as? [[String: Any]] else { return [] }
    let fn = 0x20000
    return Set(list.compactMap { entry -> KeyCombo? in
      guard (entry[kHISymbolicHotKeyEnabled] as? Bool) == true, let code = entry[kHISymbolicHotKeyCode] as? Int,
        let modifiers = entry[kHISymbolicHotKeyModifiers] as? Int, modifiers & fn == 0, code < 0xFFFF
      else { return nil }
      return KeyCombo(keyCode: UInt32(code), modifiers: UInt32(modifiers))
    })
  }

  fileprivate func fire() { onPress() }
}

/// Carbon delivers hotkey events on the main run loop, so the handler runs on the main actor.
private nonisolated func hotkeyPressed(_: EventHandlerCallRef?, event: EventRef?, context: UnsafeMutableRawPointer?) -> OSStatus {
  guard let context else { return OSStatus(eventNotHandledErr) }
  let hotkeys = Unmanaged<Hotkeys>.fromOpaque(context).takeUnretainedValue()
  MainActor.assumeIsolated { hotkeys.fire() }
  return noErr
}

extension Hotkey {
  /// Builds a shortcut from a key press, or nil when it has no ⌘, ⌥ or ⌃: a bare key would steal typing.
  init?(event: NSEvent) {
    let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
    guard !flags.isDisjoint(with: [.command, .option, .control]) else { return nil }
    var carbon: UInt32 = 0
    var symbols = ""
    if flags.contains(.control) { carbon |= UInt32(controlKey); symbols += "⌃" }
    if flags.contains(.option) { carbon |= UInt32(optionKey); symbols += "⌥" }
    if flags.contains(.shift) { carbon |= UInt32(shiftKey); symbols += "⇧" }
    if flags.contains(.command) { carbon |= UInt32(cmdKey); symbols += "⌘" }
    let key = Self.keyNames[Int(event.keyCode)] ?? (event.charactersIgnoringModifiers ?? "?").uppercased()
    self.init(keyCode: UInt32(event.keyCode), modifiers: carbon, label: symbols + key)
  }

  static let panel = Hotkey(keyCode: UInt32(kVK_ANSI_B), modifiers: UInt32(controlKey | optionKey | cmdKey), label: "⌃⌥⌘B")

  private static let keyNames: [Int: String] = [
    kVK_UpArrow: "↑", kVK_DownArrow: "↓", kVK_LeftArrow: "←", kVK_RightArrow: "→",
    kVK_Space: "Space", kVK_Return: "↩", kVK_Tab: "⇥", kVK_Delete: "⌫", kVK_ForwardDelete: "⌦",
    kVK_Home: "↖", kVK_End: "↘", kVK_PageUp: "⇞", kVK_PageDown: "⇟",
    kVK_F1: "F1", kVK_F2: "F2", kVK_F3: "F3", kVK_F4: "F4", kVK_F5: "F5", kVK_F6: "F6",
    kVK_F7: "F7", kVK_F8: "F8", kVK_F9: "F9", kVK_F10: "F10", kVK_F11: "F11", kVK_F12: "F12",
  ]
}
