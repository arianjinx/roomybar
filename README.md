<p><img src="docs/icon.png" width="96" height="96" alt="RoomyBar icon"></p>

# RoomyBar

macOS menu bar organizer: hide apps in a drop-down panel with Apple's own switch. One native Swift binary.

RoomyBar gives your menu bar room. You put each app in one of two sections, Shown or Hidden. Hidden apps leave the bar and wait in a small panel under the RoomyBar icon. Click a hidden app in the panel and its real menu opens, without its icon coming back to the bar.

It hides apps with the "Allow in the Menu Bar" switch in System Settings, so Focus, the microphone indicator and the clock keep working. It uses no Screen Recording, no timers and no polling: it acts only when you click, press its shortcut or open an app.

## Install

Download `RoomyBar-1.0.0.dmg` from [Releases](https://github.com/arianjinx/roomybar/releases), open it and drag RoomyBar to Applications. It is signed with a Developer ID and notarized. A Homebrew cask file, `roomybar.rb`, is attached to each release. To build it from source instead, see below.

## Use

1. Open RoomyBar. Its icon appears in the menu bar.
2. Open Settings from the icon's right-click menu. Press Allow beside "Menu bar list" and pick `group.com.apple.controlcenter.plist` in the panel that opens. This is the file where macOS keeps the "Allow in the Menu Bar" list. Giving RoomyBar Full Disk Access also works.
3. Press Allow beside "Accessibility", so RoomyBar can open a hidden app's menu.
4. Set each app to Shown or Hidden.
5. Click the RoomyBar icon, or press ⌃⌥⌘B, to see the hidden apps. Click one to open its menu.

To change the order of the icons, move the Shown apps up or down in Settings and press Apply Order. The top of the list is the left of the menu bar. macOS moves an icon only when its app opens, so for an app that is running RoomyBar asks first: Relaunch quits and reopens it now, and At Next Launch moves the icon the next time it opens. Command-dragging an icon still works too.

RoomyBar turns back on every switch it turned off when you quit it, and again at launch if it ever crashed, so a hidden app never stays gone with RoomyBar not running. A switch you turn off yourself in System Settings stays off.

RoomyBar is in English, Indonesian, German, Spanish, French, Japanese and Simplified Chinese.

## Requirements

macOS 27 on a Mac with Apple silicon.

## Permissions

| Permission | Why |
| --- | --- |
| Access to the menu bar list (one file you pick, or Full Disk Access) | to read and flip the "Allow in the Menu Bar" switches |
| Accessibility | to open a hidden app's menu |

RoomyBar does not ask for Screen Recording and makes no network connections.

## Uninstall

1. Open the RoomyBar menu and turn off Start at Login.
2. Choose Quit RoomyBar, which turns every app back on.
3. Drag RoomyBar from Applications to the Trash.
4. To remove its settings too, run:

   ```sh
   defaults delete me.arianpradana.roomybar
   ```

## Build from source

You need a Mac with Apple silicon on macOS 27, Xcode with Swift 6.2 or later, and [Bun](https://bun.sh).

```sh
bash .agents/setup
bun run install:app
```

`bun run install:app` builds `dist/RoomyBar.app`, copies it to Applications and opens it. [AGENTS.md](AGENTS.md) lists every command and how the code is laid out, [GOAL.md](GOAL.md) holds the goals the project measures itself against, and [docs/DEVIATIONS.md](docs/DEVIATIONS.md) says where RoomyBar departs from them.

## License

[MIT](LICENSE), © 2026 Arian Pradana.

Made by [arianjinx](https://arianpradana.me).
