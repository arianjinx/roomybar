# Goal: RoomyBar never strands an icon, asks for the least, and beats the organizer it replaces

RoomyBar climbs a ladder with pstack's poteto-mode Hillclimb. Each rung has a number from `scripts/score`, and a frontier that something real already reached: the model's own rules, the menu bar standard in `Signature.swift`, the floor every menu bar app of the maker holds, and the organizer RoomyBar replaces, measured side by side on the same Mac. A rung counts only on a commit where `scripts/verify.sh` passes.

| Rung | Name | Law | Score (higher is better unless noted) | Baseline | Frontier |
|---|---|---|---|---|---|
| R0 | Gate | All three | `scripts/verify.sh` passes: tests, a release build, and no secret, home path or agent in a commit | yes | yes |
| R1 | Rules | Never wrong | rules of the arrangement, menu bar order and reveal models held by a seeded property test in the `Properties` suite, of the 14 below | 10/10 | 14/14 |
| R2 | Package | Never wrong | checks the packaged `dist/RoomyBar.app` passes: it builds, its signature verifies, bundle id `me.arianpradana.roomybar`, no Dock icon, version from `package.json`, the minimum macOS that `apps/app/Package.swift` targets | 6/6 | 6/6 |
| R3 | Start | Never slow | `--bench`: launch to the first run loop pass, in ms, lower is better; it passes under 100 ms | 134 ms | under 100 ms |
| R4 | Floor | Never slow | `--bench`: physical footprint under 20 MB and idle CPU at 0%, which is at most 1 ms of CPU a second | 12.2 MB, 0.099 ms/s (2/2) | 2/2 |
| R5 | Beat | Never slow | `--bench` with `ORIGINAL_APP` set: footprint and idle CPU at or under the original's, side by side, interleaved runs on the same Mac | not recorded in the repo | 2/2 |
| R6 | Taste | A person | the owner signs off on the panel, Settings and how hiding feels | manual | the owner's yes |

The Baseline column came from the first Mac run, on 17 December 2026 at commit `b40edef` on an Apple M4 with macOS 27.2 (median of 5 runs, 20 s idle), and is never overwritten. R3 starts above its frontier: 134 ms against under 100 ms. The numbers to beat for R3 and R4 come from the family's floor, an empty AppKit status-item app, and from the maker's other menu bar apps. R5's original is chosen when the Mac run happens, from the organizers the owner has installed.

Every rung serves one of three laws: the code is never wrong, never leaks, and is never slow. Framework, language, architecture and infrastructure are free choices made for those laws. Change any of them when it moves a rung and no law breaks.

Climb in order: a rung above an unmet one does not count. Speed rungs start after every correctness rung reaches its frontier. R6 is a person, not a model: agents stop at R5.

## The model's rules (R1)

Each rule is one `@Test` in a `@Suite struct Properties` under `apps/app/Tests/RoomyCoreTests/`, named exactly as below. It checks the rule over many generated inputs from a fixed seed, not one example.

1. `only hidden apps that are on get turned off`: every switch in a plan to turn off belongs to an app the person chose to hide, and is on now.
2. `only apps RoomyBar turned off or the person shows get turned on`: RoomyBar never turns on a switch the person turned off in System Settings.
3. `system apps and RoomyBar itself are never touched`: nothing under `com.apple.` and not RoomyBar itself is ever hidden.
4. `a second pass has nothing left to do`: reconciling twice changes nothing the second time.
5. `a crash never strands an icon`: after a launch, every switch RoomyBar turned off and no longer hides is on.
6. `quitting turns back on every switch RoomyBar turned off and nothing else`: a quit restores RoomyBar's switches and leaves the person's alone.
7. `a quit then a launch hides every hidden app again`: the hidden choices survive a restart.
8. `a switch the person turned back on wins over the hidden choice`: System Settings has the last word.
9. `every switch turned off is recorded before it is flipped`: the state to save always covers the plan, so a crash between the save and the write is recoverable.
10. `a switch the system left on is not recorded as turned off`: a write the system ignored never becomes the person's own switch in the record.

Rules 11 to 13 hold `apps/app/Sources/RoomyCore/MenuBarOrder.swift`, which turns the order the person wants into the ⌘-drags that make the menu bar show it. macOS 27 keeps each icon where it was last dragged, and every drag moves the pointer, so fewer drags is better.

11. `the menu bar shows the order asked`: after the drags, the apps asked for read left to right in the order asked, and no other icon, such as Apple's own, moves.
12. `a second arrange has nothing left to write`: arranging the same order again makes no drag.
13. `swapping two icons rewrites only those two`: from a bar already in order, swapping two apps drags those two and no other.

Rule 14 holds `apps/app/Sources/RoomyCore/Reveals.swift`. An app that starts while its switch is off makes no menu bar item, so the panel turns its switch on for a moment to make one, then off again.

14. `opening a hidden app changes no choice and no switch`: whatever passes, shows, hides, resets or a quit land while the switch is on for a moment, they end with the same choices and switches as without the open.

## Measuring

- `scripts/score --no-gate` measures R1 and R2 in a few seconds. `--bench` adds R3 to R5 and runs the app about two minutes at the defaults; `ORIGINAL_APP=<executable>` adds R5. `--all` lists every failing case of R1 and R2, not only the first.
- A speed claim needs at least 6 interleaved pairs through `scripts/bench`, each from a fresh `scripts/bundle.sh` of the same commit. One `scripts/score --bench` run is a baseline, not a claim that a change is faster.
- Where to look: for R1, the rule above and `apps/app/Sources/RoomyCore/Arrangement.swift`. For R2, `scripts/bundle.sh`. For R3 and R4, a `sample` of the idle process.
- An R1 test must fail first: `scripts/mutants` breaks each rule on purpose and checks its test fails. A test that restates the code does not count.
- Never edit `scripts/score` to raise a number.

## Sources of truth

In order of trust:

1. What the arrangement model, Control Center's list and the packaged app actually do, measured by `scripts/score` and by hand on macOS 27.
2. `Signature.swift`, the menu bar standard shared by the maker's menu bar apps. It stays byte-identical across them; change it only together with the others.
3. The README and `AGENTS.md`.

Every intended difference from a rule here goes in `docs/DEVIATIONS.md`, with the reason.

## Out of scope

- Triggers and rules, a second bar, search, profiles and macOS 26 support.
- Keeping the order by itself. RoomyBar drags icons only when the person clicks Apply Order, because a drag moves the pointer.
- The private exam-mode call. It hides Focus and the microphone indicator and breaks the clock's click.
- Screen Recording, event taps and timers.
- A notarized build for other Macs. It needs a Developer ID, which is the owner's call.
- Signing, uploading or publishing the app anywhere.
- Changing `Signature.swift` or `Glyphs.swift` on their own, without the other menu bar apps.

## Direction for the maker's menu bar apps

This app is one of the maker's menu bar apps, which share a signature, a brand and a Swift guideline. The owner set their direction on 17 December 2026:

- The apps rebuild third-party Mac apps he installs. RoomyBar is the menu bar organizer that replaces the one he has installed.
- Agents study an open-source app from its source and a closed app only when its licence allows it. They write every line themselves and copy no code or assets.
- Every app aims at two speed bars: it beats the app it replaces, side by side on the same Mac, and it starts in under 100 ms and idles under 20 MB with 0% CPU. A benchmark run stays quick.
- Every app ships free, signed and notarized, on GitHub Releases.
