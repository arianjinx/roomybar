<p><img src="docs/icon.png" width="96" height="96" alt="RoomyBar icon"></p>

# RoomyBar

macOS menu bar app that hides menu bar icons in a drop-down panel. One native Swift binary.

RoomyBar gives your menu bar room. You put each app in one of two sections, Shown or Hidden. Hidden apps leave the bar and wait in a small panel under the RoomyBar icon. Click a hidden app in the panel and its real menu opens, without its icon coming back to the bar.

It hides apps with the "Allow in the Menu Bar" switch in System Settings, so Focus, the microphone indicator and the clock keep working. It asks for no Screen & System Audio Recording, and uses no timers and no polling. It acts only when you click, press its shortcut or open an app.

## Install

1. Download `RoomyBar-<version>.dmg` from the [latest release](https://github.com/arianjinx/roomybar/releases/latest).
2. Open the DMG and drag RoomyBar onto the Applications folder.
3. Open RoomyBar from Applications. Its icon appears in the menu bar.
4. Open Settings from the icon's right-click menu and allow the two permissions below.

RoomyBar needs macOS 27 or later on a Mac with Apple silicon. Each release is signed and notarized by Apple, so it opens with no warning. On its first run it adds itself to System Settings › General › Login Items & Extensions, so it starts each time you log in. Turn that off with Start at Login in its menu.

## Use

1. In Settings, set each app to Shown or Hidden.
2. Click the RoomyBar icon, or press ⌃⌥⌘B, to see the hidden apps.
3. Click a hidden app to open its menu.

To change the order of the icons, move the Shown apps up or down in Settings and press Apply Order. The top of the list is the left of the menu bar, and RoomyBar's own icon always comes first. RoomyBar Command-drags each icon into place for you, so the pointer moves for a moment and then comes back. macOS remembers the order after a restart.

When you quit RoomyBar, it turns back on every switch it turned off. If it ever crashes, it does the same at its next launch, so a hidden app never stays gone while RoomyBar is not running. A switch you turn off yourself in System Settings stays off.

RoomyBar is in English, Indonesian, German, Spanish, French, Japanese and Simplified Chinese.

## Permissions

RoomyBar asks for both permissions in its Settings window. Press Allow beside each one.

| Permission | When it asks | Why |
| --- | --- | --- |
| Access to the menu bar list | When you press Allow beside "Menu bar list" and pick `group.com.apple.controlcenter.plist`. Full Disk Access also works. | To read and flip the "Allow in the Menu Bar" switch for each app. macOS keeps those switches in this file. |
| System & App Protection Override on macOS 27.3 and later (Device Control and Data Access on 27.0 to 27.2) | When you press Allow beside that name | To open a hidden app's menu, and to move icons into the order you set. |

RoomyBar does not ask for Screen & System Audio Recording and makes no network connections.

## Uninstall

1. Open the RoomyBar menu and turn off Start at Login.
2. Choose Quit RoomyBar, which turns every hidden app back on.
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

`bun run install:app` builds `dist/RoomyBar.app`, copies it to Applications and opens it. It needs a Developer ID or Apple Development certificate. Without one, run `scripts/bundle.sh` and open the app in `dist/`. `scripts/release.sh` builds the DMG for a release. [AGENTS.md](AGENTS.md) lists every command and how the code is laid out, [GOAL.md](GOAL.md) holds the goals the project measures itself against, and [docs/DEVIATIONS.md](docs/DEVIATIONS.md) says where RoomyBar departs from them.

## Contributing

This is a personal project. Open an issue before you send a pull request.

## License

[MIT](LICENSE), © 2026 Arian Pradana.

Made by [arianjinx](https://arianpradana.me).
