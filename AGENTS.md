# FreeKit: instructions for agents

FreeKit is the shared visual identity and game shell for a series of **100% free iOS games and apps for kids and families** — zero ads, zero purchase cost, zero in-app purchases, zero subscriptions, zero accounts, zero tracking, and zero dark patterns. It is a thin layer over UIKit. For games, `FreeGameHost` owns the shell (window setup, cold-launch splash and carry-over animation, mode switching, series menu, declarative settings screens, persistence, two-finger tap, shake to undo, hints, VoiceOver and shared series copy). Apps write their splash and their game modes.

Three jobs come here: **starting a new app**, **adopting or migrating to FreeKit in an existing app**, or **changing FreeKit itself**.

Read `docs/brand.md` (the rules) and `docs/uikit.md` (how the layering and `FreeGameHost` work) before any job. If you are working in an app repo and cannot see those files, read them from https://github.com/contention/FreeKit.

---

## The rules, short form

These are what every FreeKit app must follow. `scripts/new-app.sh` copies them into the app's `CLAUDE.md`.

- **Free forever, zero dark patterns:** never add ads, in-app purchases, subscriptions, paywalls, energy/wait timers, rating prompts, notification nags, accounts, tracking/analytics, or external links kids can accidentally tap out of play.
- **Core palette at the heart of every game:** build games around the five FreeKit colours — `Free.coral` (`#EF476F`), `Free.sun` (`#FFD166`), `Free.mint` (`#06D6A0`), `Free.ocean` (`#118AB2`), `Free.midnight` (`#073B4C`) (`Free.playPalette`, `Free.adaptivePlayPalette`, `Free.piece(_:)` / `Free.onPiece(_:)` / `Free.pieceSymbol(_:)`) — on `Free.canvas`.
- **UI chrome uses `Free.*` semantic roles:** no raw hex, no `.white`/`.black`, no UIKit system colours (`.systemBackground`, `.label`, `.systemBlue`...) in menus, settings or app chrome. Keep UI text pairs at WCAG AA contrast (4.5:1 text, 3:1 large/placeholder).
- **The window tint is the UI accent:** set once via `FreeAppearance.apply(to: window)`.
- **Type:** display text, titles, scores and timers in `FreeFont.rounded(_:)` / `FreeFont.numeral()`; reading text in `UIFont.preferredFont(forTextStyle:)`. `adjustsFontForContentSizeCategory = true` on every label.
- **Buttons:** in UI chrome use `.freePrimary`, `.freeSecondary`, `.freePlain` (capsules). On a game stage, buttons and controls may use capsule or rounded shapes that suit gameplay; use `FreeShellButton` (UIKit) or `FreeMenuButton` / `FreeUndoButton` (SwiftUI) for kid-friendly corner Menu/Undo buttons.
- **Shape:** `freeCorners(_:)` with `FreeRadius` values (continuous corners). Separate UI surfaces using the step between `groupedBackground` and `groupedSurface`.
- **Motion:** `FreeMotion.animate` (smooth, optional `bounce:`) and `FreeMotion.pop` (playful bounce). Always honour Reduce Motion (`FreeMotion.allowsDynamicAnimations(enabled:)`).
- **Haptics & sound:** `FreeHaptics` (`isEnabled`, `.touch()`, `.snap()`, `.pop()`, `.tick()`, `.celebrate()`, `.warning()`) and `FreeAudio.shared` (lock-free real-time `.ambient` audio honouring the Ring/Silent switch, with `isEnabled`, `ambience`, stereo concert-hall reverb (`hallReverb`, `bedReverb`), isolated `.sfx`/`.bed` buses (`FreeAudioBus`, `setBedVolume(_:fadeSeconds:)`, `releaseBedVoices()`), master glue compression, arcade/puzzle voices, velocity-scaled physics impacts, procedural drum kit via `FreeDrumVoice` + `playDrum`, custom clip registration, plus a 36-voice polyphonic ADSR synth (18 `.sfx` + 18 `.bed`) with resonant TPT filter, acoustic felt/upright/concert piano synthesis (`hammerNoise`, `stringStiffness`, `FreeEnvelope.piano(pitchMIDI:sustain:felt:)`), Karplus–Strong plucked strings, vocal formant choir, `FreeScale`, `FreeEnvelope`, `FreeSynthTimbre`, `noteOn`/`noteOff`, live pitch/pan/volume/brightness modulation, `playNote`, and `playChord` for app-controlled generative audio). Offer toggles via `FreeSetting.soundEffects()`, `FreeSetting.haptics()`, `FreeSetting.dynamicAnimations()`, and palette pickers via `FreeSetting.playColor()`.
- **CoreGraphics & 60 fps canvas toolkit:** reuse `FreeDisplayCutout`, `FreeArena`, `FreeRoundedBlock`, `FreeGlow`, `FreeImpactEffects`, `FreeDisplayLink`, `FreeGravitySensor`, and `UIColor.mixed(with:amount:)` for custom UIKit/CoreGraphics game stages.
- **SwiftUI game UI:** host SwiftUI stages via `FreeHostingView(rootView:)`, and use FreeKit's built-in SwiftUI tokens (`.freeCanvas`, `.freeStageSurface`, `.freePiece(_:)`, `.freeOnPiece(_:)`, `Free.pieceSymbol(_:)`, `FreeTypography`, `.freeNumeralFont()`, `FreeMotion.uiAnimation(reduceMotion:)`, `FreeOneFingerTap`, `FreeMenuButton`, `FreeUndoButton`) and reusable HUD/overlay components (`FreeStatPebble`, `FreeComboPebble`, `FreeProgressBar`, `FreeDeltaChip`, `FreeLevelBadge`, `FreePressureBadge`, `FreeTokenCoinView`, `FreeChallengeCard`, `FreeMilestoneBanner`, `FreeGameOverView`, `FreeStageCard`, `FreeFloatingCallout`, `FreeUrgencyRim`).
- **iOS 26:** no custom backgrounds or tints on navigation bars, tab bars or toolbars. Liquid Glass picks up the ground.
- **Game shell & lifecycle:** games launch with `FreeGameHost.launch(MyGame(), in: windowScene)`. Write the app's `FreeGame`, `FreeSplash` and `FreeGameMode`s. Never rebuild the series menu, settings screens, two-finger tap, shake-to-undo handler, hint view or mode-persistence store by hand. Implement `pause()` / `resume()` for timers/sensors, set `keepsScreenAwake = true` for mindful/passive modes, and store non-setting game state (high scores, saved boards, positions) in `context.storage` / `context.globalStorage` (`FreeStateStore`).
- **Game stages belong to the game:** `makeGameView(context:)` returns a full-screen `UIView`. Gameplay controls (`UIButton`), HUDs, scores, timers, visual effects, celebrations, and locking light/dark appearance (`overrideUserInterfaceStyle`) on the game stage are all allowed when the game needs them. Use `context.openMenu()` / `context.undo()` if you want visible on-screen buttons for younger players. Never embed `UINavigationBar` or `UITabBar` inside a mode view (debug builds assert this).
- **Settings are declarative:** games (`FreeGame.settings`) and modes (`FreeGameMode.settings`) list `[FreeSetting]` (`.toggle`, `.choice`, `.stepper`, `.slider`) and read values from `context.globalSettings` and `context.settings`. No custom settings view controllers.
- **Splash:** supply logo and optional carried view in `FreeSplash`, and return a `FreeSplashLanding` per mode. FreeKit owns layout, timing, animation, Reduce Motion fallback and VoiceOver focus.
- **Leave alone:** alerts, action sheets, menus, share sheet, keyboards, system sheet chrome, and Apple's red for destructive actions.

---

## Starting a new app

1. Create a fresh iOS App project (iOS 17.0+ deployment target).
2. Run the setup tool from FreeKit (works from any terminal or VS Code / SweetPad without opening Xcode):

   ```bash
   scripts/new-app.sh /path/to/MyGame/MyGame.xcodeproj
   ```

   This verifies the iOS 17+ target, links FreeKit via Swift Package Manager, copies the starter files from `templates/game/` (game definition, splash, starter modes, one-line `SceneDelegate`, `AccentColor`, `LaunchBackground` on `Free.canvas`, `Info.plist`, `CLAUDE.md`), removes untouched Xcode template `ViewController.swift` and `Main.storyboard`, and verifies the simulator build.
3. Build the app's splash (`<App>Splash.swift`) and game modes (`Modes/*.swift`). Do not rebuild shell code, settings screens, menu code, or `UserDefaults` code for modes/settings.
4. Build for `generic/platform=iOS Simulator` and verify the "Done when" checklist below on a device.

---

## Adopting or migrating to FreeKit in an existing app

Work in passes. **After each pass: build, summarise the diff, list anything you were unsure of, and stop for the person to review on a device before starting the next.** Never combine passes.

> **Migrating an existing StillKit app?** Replace `import StillKit` with `import FreeKit`, rename `Still*` symbols to `Free*`, update `AccentColor` (`#0C6E8F` / `#4AC4E8`) and `LaunchBackground` (`#F5F9FA` / `#073B4C`), adopt the core five-colour palette (`Free.coral`, `Free.sun`, `Free.mint`, `Free.ocean`, `Free.midnight`) in game modes, and update `CLAUDE.md`. Saved `StillKit.*` `UserDefaults` keys migrate to `FreeKit.*` automatically on first launch.

### Pass 0: set up

1. Check the app's deployment target is iOS 17 or later. If not, stop and ask.
2. Confirm the FreeKit package is added to the app target (`https://github.com/contention/FreeKit`, Up to Next Major). For a fresh setup, run `scripts/new-app.sh /path/to/App.xcodeproj`. If FreeKit is already added, run `scripts/new-app.sh --files-only --skip-build /path/to/App.xcodeproj` when ready to adopt the host.
3. Copy `templates/app-CLAUDE.md` into the app's `CLAUDE.md` (append or replace old StillKit section if one exists).
4. Build. Stop.

### Pass 1: wire up (or adopt `FreeGameHost` for games)

- **For non-game apps:** call `FreeAppearance.apply(to: window)` in the scene delegate before `makeKeyAndVisible()`, set **AccentColor** (`#0C6E8F` Any, `#4AC4E8` Dark), and remove conflicting global appearance code.
- **For games:** launch via `FreeGameHost.launch(MyGame(), in: windowScene)`, which handles `FreeAppearance.apply(to:)` automatically, and set **AccentColor** (`#0C6E8F` Any, `#4AC4E8` Dark) and **LaunchBackground** (`#F5F9FA` Any, `#073B4C` Dark).
- Build. Stop.

### Pass 2: grounds, text and colours

1. Inventory existing colours in UI chrome and game modes:

   ```
   grep -rnE 'UIColor\(|Color\(|\.system(Background|GroupedBackground|Blue|Green|Red|Orange|Gray[0-9]?|Fill)|secondarySystem|tertiarySystem|\.(label|secondaryLabel|tertiaryLabel|placeholderText|separator|white|black)\b|#colorLiteral|named:' --include='*.swift' . | grep -v 'Free\.'
   ```

2. Present a table: file, line, current value, proposed role. Use the mapping below for UI chrome and propose how game elements map onto the core 5-colour palette (`Free.coral`, `Free.sun`, `Free.mint`, `Free.ocean`, `Free.midnight`) and `Free.canvas`. **Wait for approval before changing anything.**
3. Apply the approved mapping.
4. Build. Stop.

| Found (UI chrome) | Replace with |
| --- | --- |
| `.systemBackground` | `Free.background` |
| `.secondarySystemBackground` | `Free.backgroundSecondary` |
| `.tertiarySystemBackground` | `Free.backgroundTertiary` |
| `.systemGroupedBackground` | `Free.groupedBackground` |
| `.secondarySystemGroupedBackground` | `Free.groupedSurface` |
| `.label` | `Free.label` |
| `.secondaryLabel` | `Free.labelSecondary` |
| `.tertiaryLabel`, `.quaternaryLabel`, `.placeholderText` | `Free.labelTertiary` |
| `.separator`, `.opaqueSeparator` | `Free.separator` |
| `.systemFill` family, grey tracks | `Free.fill` |
| `.systemBlue`, custom accent, `.tintColor` | delete and inherit, or `Free.tint` |
| `.systemRed` on a destructive action | keep (`role: .destructive` where possible) |
| Game pieces / tiles / highlights | `Free.canvas`, `Free.coral`, `Free.sun`, `Free.mint`, `Free.ocean`, `Free.midnight`, `Free.playPalette`, `Free.pieceStrong/Mid/Ambient` |

SwiftUI views inside the app: use FreeKit's built-in `ShapeStyle` tokens (`.freeCanvas`, `.freeStageSurface`, `.freeLabel`, `.freeTint`, `.freeCoral`, `.freePiece(_:)`, `.freeOnPiece(_:)`, etc.).

### Pass 3: type

1. Inventory `UIFont.systemFont(ofSize:`, `UIFont(name:`, `.boldSystemFont`, `Font.system(size:` and labels without `adjustsFontForContentSizeCategory`.
2. Propose nearest text styles (display/titles/scores/timers in `FreeFont.rounded(_:)` or `FreeFont.numeral()`). Wait for approval.
3. Apply, set `adjustsFontForContentSizeCategory = true`, and check nothing truncates at the largest accessibility size.
4. Build. Stop.

### Pass 4: controls, lists, shape, motion and haptics

1. UI chrome buttons: move to `.freePrimary` / `.freeSecondary` / `.freePlain`.
2. Lists: `UICollectionView` lists use `FreeList.insetGrouped()` and `FreeList.cellBackground()`.
3. Remove custom bar backgrounds, bar button tints and blur views added to bars.
4. Corners: `layer.cornerRadius` -> `freeCorners(_:)` with `FreeRadius`.
5. Motion & haptics: move UI transitions to `FreeMotion.animate` / `FreeMotion.pop` (so Reduce Motion works automatically), and use `FreeHaptics` (`.touch()`, `.snap()`, `.pop()`, `.tick()`, `.celebrate()`, `.warning()`).
6. Build. Stop.

### Pass 5: adopt `FreeGameHost` and series signatures

1. **Inventory first.** List every mode, its settings, legacy `UserDefaults` keys, menu/gesture code, splash/launch behaviour, and any on-screen HUD buttons that should call `context.openMenu()` or `context.undo()`. Wait for approval before changing storage or layout.
2. Move each mode into a `FreeGameMode`, convert settings to `[FreeSetting]`, write `FreeGame`, `FreeSplash`, and `migrateStorage(using:)` for any non-StillKit legacy keys.
3. Launch with `FreeGameHost.launch(MyGame(), in: windowScene)` and delete redundant hand-built menu/settings/gesture/persistence code.
4. Build. Stop.

### Done when

- [ ] Zero ads, IAPs, subscriptions, paywalls, tracking, accounts, rating prompts or notification nags.
- [ ] Core five-colour palette (`#EF476F`, `#FFD166`, `#06D6A0`, `#118AB2`, `#073B4C`) is at the heart of the game; UI chrome uses `Free.*` semantic roles.
- [ ] Every screen checked in light and dark mode (and any intentionally locked game stage verified).
- [ ] Largest accessibility text size: nothing truncated or overlapping in UI chrome or HUDs.
- [ ] Reduce Motion on: `FreeMotion` crossfades without movement; splash crossfades without movement.
- [ ] VoiceOver: splash announces app name then focuses the game; interactive game pieces and controls have labels; host's "Open menu", "Undo" (where supported) and magic tap work.
- [ ] Debug auditor passes with zero violations (`UINavigationBar` / `UITabBar` not embedded in modes); cold-launch splash carries over and does not replay on return from background; two-finger tap (and any optional on-screen menu button) opens the menu; selected mode and settings survive quitting, relaunching and updating from an older build.
- [ ] No custom bar backgrounds on iOS 26.

Report the checklist with each item ticked or explained.

---

## Changing FreeKit itself

- Keep every public API source-compatible within a major version (before 1.0, breaking changes bump the minor version).
- Shell plumbing (`FreeMenu`, `FreeTapGesture`, `FreeHintView`, `FreeShakeToUndo`) stays internal so games get one consistent shell from `FreeGameHost`.
- Any change to a UI colour value must keep all contrast pairs in `docs/brand.md` at 4.5:1 for text (3:1 for `labelTertiary`, large text and non-text marks) in both modes. Verify via `FreeKitTests` and `Showcase/FreeShowcase.xcodeproj`.
- Keep `Showcase/FreeShowcase.xcodeproj`, `templates/game/`, `Tools/free-setup/` and `scripts/new-app.sh` in sync with any public API change. The sample game in `Showcase` compiles the files in `templates/game/Game/` directly.
- Update `docs/` and `templates/app-CLAUDE.md` in the same branch as the code.
- Verify all targets before opening a PR:
  - `xcodebuild -scheme FreeKit -destination 'generic/platform=iOS Simulator' build`
  - `xcodebuild -scheme FreeKit -destination 'platform=iOS Simulator,name=...' test` (or `build-for-testing` if no simulator runtime is installed locally)
  - `xcodebuild -project Showcase/FreeShowcase.xcodeproj -scheme FreeShowcase -destination 'generic/platform=iOS Simulator' build`
  - `bash scripts/test-setup.sh`
- `swift build` on macOS will fail for the root FreeKit package because it imports UIKit; use `xcodebuild`. (`Tools/free-setup` is its own macOS Swift package.)
- Suggest the version bump (patch for fixes, minor for additions, major for breaking changes; before 1.0, breaking changes bump the minor). Once the person agrees, write it to `VERSION`. A push to `main` that changes `VERSION` builds, tags and releases it (`.github/workflows/release.yml`). Never create tags or releases by hand.
