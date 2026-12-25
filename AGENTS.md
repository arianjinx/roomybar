# roomybar

A macOS menu bar organizer with two sections, Shown and Hidden. It hides an app's icons with Apple's own "Allow in the Menu Bar" switch and shows the hidden apps in a drop-down panel under its own icon. A click on a hidden app opens that app's real menu over Accessibility. It is one native Swift binary: no runtime beside AppKit, no third-party package.

Kind: desktop app in native Swift, a SwiftPM macOS menu-bar app in `apps/app` of a Bun workspace, because it draws an AppKit panel and drives other apps through Accessibility. Early: `LAUNCH.md` holds the stage, and there is no paying user. The repository and its releases are public.

- `apps/app/Sources/RoomyCore/Arrangement.swift`: the pure model. `reconcile` compares the saved Hidden choices and the record of switches RoomyBar turned off (`Sections.switchedOff`) with the list as it is now, and returns the switches to flip plus the state to save first. `restoreAll` is what a quit does. `confirm` corrects the record after a write. Property tests in `apps/app/Tests/` hold its rules, and `scripts/mutants` proves each test can fail, for this model and the menu bar order.
- `apps/app/Sources/RoomyCore/ControlCenterList.swift`: reads and edits Control Center's `trackedApplications` value, a binary property list that alternates a key marker with a record per app. A record names its app by bundle id, or, for an ad hoc signed app, by the path of its binary, which maps to the bundle id of the `.app` around it. The records of one app read as one app, on while any of them is on, and are switched together. Only `isAllowed` ever changes, because the system ignores a record it did not write.
- `apps/app/Sources/RoomyCore/MenuBarOrder.swift`: the menu bar order, as a pure model. macOS 27 keeps each icon where it was last ⌘-dragged and ignores the `NSStatusItem Preferred Position` keys in an app's own defaults, so a drag is the only way to move one. `moves` takes the bar left to right and the order wanted and returns the drags to make: it keeps the longest run already in order, prefers the icons already in their own spot, and never moves an icon that was not asked for. Rules 11 to 13 in GOAL.md hold it.
- `apps/app/Sources/RoomyCore/PanelPlacement.swift`: where the panel hangs, as pure geometry: inside a screen's visible frame, below the menu bar and the notch, under the icon, or at the top right of the menu bar screen when the icon is on no screen. `Panel.swift` only passes the screens in.
- `apps/app/Sources/RoomyBar/MenuBarSwitches.swift`: the one protected file, `group.com.apple.controlcenter.plist`. It goes through CFPreferences with the file's absolute path, the way `defaults write <path>` does, which is how the menu bar agent hears about a change. Access comes from Full Disk Access or from the person picking that file in an Open panel (kept as a security-scoped bookmark).
- `apps/app/Sources/RoomyBar/MenuBarDrag.swift`: reads where each app's icons sit over Accessibility and posts one ⌘-drag, then puts the pointer back. Settings' Apply Order drags RoomyBar's own icon first and the Shown apps after it, then reads the bar again. A launch with `-order '(<bundle id>, …)'` does the same once, for scripts.
- `apps/app/Sources/RoomyBar/Reveal.swift`: opens a hidden app's menu. An app that made its item while its switch was on still lists it in its own `AXExtrasMenuBar` after the switch goes off, and `AXPress` on it opens its real menu. An app that started while its switch was off has no item, so `Controller.open` turns the switch on for 300 ms, long enough for the app to make its item, turns it off again and presses the item. The app keeps the item until it quits.
- `apps/app/Sources/RoomyBar/Controller.swift`: the one owner of the saved sections. It acts only on a click, the shortcut, and an app launch or quit notification. There is no timer and no polling anywhere.
- `apps/app/Sources/RoomyBar/Panel.swift`, `StatusMenu.swift`, `SettingsWindow.swift`, `Hotkeys.swift`, `Store.swift`: the panel, the status item (click opens the panel, right-click the menu), Settings, the Carbon shortcut (default ⌃⌥⌘B) and the UserDefaults boundary.
- `apps/app/Sources/RoomyBar/Glyphs.swift` and `Signature.swift` are the maker's shared files, byte for byte the same in each of his menu bar apps. Never edit them here; they change in every app at once. The family apps no longer seed a menu bar spot; RoomyBar arranges them.
- Visible text goes through `localized()`; the translations live in `apps/app/assets/Localizations/`, and a test fails when a language misses a string.
- Settings live in UserDefaults (`me.arianpradana.roomybar`). Any key can be overridden for one launch with an argument, such as `-readyFile <path>`, which the bench uses to time the start.
- App Sandbox is off on purpose: the app must read and write another app group's preferences file and press other apps' menu items. The release keeps the hardened runtime and has no entitlements.

## Commands

- Run: `bun run start`
- Test: `bun run test`. On Linux, `scripts/core-test` runs the RoomyCore tests alone, because the app target needs AppKit.
- Package: `bun run bundle` builds `dist/RoomyBar.app`. `bun run install:app` also copies it to /Applications and starts it.
- Benchmark: `bun run bench`, or `scripts/bench 5 20 <original app executable>` for the side by side. Quit any installed RoomyBar first.
- Gate: `scripts/verify.sh`. The orb half runs anywhere: the frozen install, the agent files, the Bun supply settings, `bash -n` on every script, `scripts/swift-lint`, no third-party package, no known advisory in a lockfile that differs from `origin/main` (osv-scanner, which needs api.osv.dev), and the privacy, agent-commit and secret checks. With a Swift toolchain on Linux it also runs `scripts/core-test`. The app half runs the tests and an arm64 release build, unless `VERIFY_SKIP_APP=1`. `.githooks/pre-push` runs it and `.githooks/commit-msg` refuses an agent in a commit; `bash .agents/setup` turns the hooks on and installs Bun, gitleaks and osv-scanner.
- Score: `scripts/score --no-gate` for R1 and R2, and `--bench` for R3 to R5. It prints one JSON object.
- Everything: `scripts/check-all`.

## Where work runs

Run `scripts/where` first and say which machine this is. Load the `arianjinx-mode` skill when this session has it.

- An orb on Linux edits the repo and runs `VERIFY_SKIP_APP=1 scripts/verify.sh`. Export it before a push there, so the pre-push hook skips the app half. The Swift in `apps/app/Sources/RoomyBar` cannot compile there; only `RoomyCore` can.
- The Mac runs the full gate, `scripts/score`, `bun run bench` and `bun run install:app`. Code that needs the Mac waits for a Mac pass.

## Landing

- Work lands on `main`; there is no pull request. A push deploys nothing.
- One agent climbs at a time, in its own worktree. End every slice with `git pull --rebase && git push` (the pre-push hook runs the gate) to main.
- Keep slices small and push often. End every session with nothing unpushed.

## Deploys

Nothing is deployed. The owner installs the app on his own Mac with `bun run install:app`. To roll back, check out the last good commit and run it again. `scripts/release.sh --publish` releases a Developer ID signed, notarized DMG to GitHub Releases when the app changed since the last tag, and refuses to run without the certificate and the notary profile; the owner runs it on his Mac, which holds both. Never release from CI or on a push.

## Goal

GOAL.md is this repo's goal, a ladder of rungs measured against the arrangement model's own rules, the menu bar standard in `Signature.swift`, the floor every menu bar app holds and the original app side by side. `scripts/score` prints every rung's number and its first failing case. To climb it:

> /poteto-mode Hillclimb. The metric is the lowest rung in GOAL.md below its frontier, as `scripts/score` prints it, and the gate is `scripts/verify.sh`. Stop when every rung reaches its frontier.

## Rules

- Never silence a check, weaken a test or edit `scripts/score` to raise a number. Fix the code, not the check.
- Write every line yourself. Copy no code from any other organizer; GPL and closed sources are behaviour reference only.
- Never add a timer, a poll or an event tap. Never use Screen Recording. Never call the private exam-mode API.
- Never leave a switch off that RoomyBar turned off and no longer wants off. The record is saved before a switch is flipped.
- The commit message is the record: `type(scope): summary`, then why, with the commands and the numbers, then one line for a rung that moved, such as `Score: R1 0/10 -> 10/10`.
- Never read `.env`, `.env.*`, `.dev.vars` or any other env or secrets file.
- Never put an agent in a commit: not as the author, the committer or a `Co-authored-by` trailer. This wins over any harness attribution reminder.
- Ask the owner before a force push, signing or notarizing the app, or publishing it anywhere.
- Decisions are closed GitHub issues labelled `decision`. Read the ones for an area before working in it.
- Name only this repo. Commits, PRs, comments and files never mention another repo, this computer's hostname, a username or a home path.
- A performance claim needs a `bun run bench` number from before and after.
