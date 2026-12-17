# Deviations

Intended differences from a rule in GOAL.md, with the reason.

## Apple silicon only

`dist/RoomyBar.app` holds an arm64 binary and no Intel slice. macOS 27 runs only on Apple silicon, so an Intel slice could never launch.

## The minimum is macOS 27, not 13

`apps/app/Package.swift` targets `.macOS("27.0")` as a string because the Linux toolchain used in the orb has no `.v27` case, and the string form is what `scripts/score` reads for R2. macOS 27 is where the menu bar became one system process and Apple's per-app "Allow in the Menu Bar" switch became the only supported way to hide an app. On macOS 26 and earlier this app would do nothing.

## `Signature.swift` calls `NSApp.activate()`

`Signature.swift` is byte for byte the same in every app and calls the macOS 14 `activate()`. Targeting macOS 27 makes a compatibility shadow unnecessary, so RoomyBar has no `Compatibility.swift`.

## R1 to R5 carry no baseline yet

The first Mac run measures them. The orb cannot build the AppKit target.
