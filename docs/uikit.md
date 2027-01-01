# Layering over UIKit

How FreeKit sits over UIKit without rebuilding UIKit. Visual primitives live in `Sources/FreeKit/FreeKit.swift`; the game shell lives in `Sources/FreeKit/FreeGame.swift`, `FreeSetting.swift` and `FreeGameHost.swift`.

## The layers

1. **Roles and primitives.** Semantic UI colours (`Free.tint`, `Free.background`, `Free.label`...), the five core play colours (`Free.coral`, `Free.sun`, `Free.mint`, `Free.ocean`, `Free.midnight`, `Free.playPalette`), `Free.canvas`, rounded display type (`FreeFont.rounded(_:)`, `FreeFont.numeral()`), capsule button presets, continuous corners (`freeCorners(_:)`), spacing tokens (`FreeSpace`), smooth & bouncy springs (`FreeMotion`) and expressive haptics (`FreeHaptics`).
2. **Global appearance.** `FreeAppearance.apply(to: window)` sets the window tint, navigation titles and the few controls that do not inherit tint in every state.
3. **The game shell (`FreeGameHost`).** For every FreeKit game, FreeKit owns the shell: window setup, cold-launch splash and carry-over animation, mode switching, series menu, declarative mode settings screens, persistence (plus automatic migration from `StillKit.*`), two-finger tap, shake to undo, hints, VoiceOver and shared series copy. The shell plumbing (`FreeMenu`, `FreeTapGesture`, `FreeHintView`, `FreeShakeToUndo`) is internal to the package so every app shares the exact same shell.

## Building a FreeKit game

A game app writes only its `FreeGame`, its `FreeSplash` and its `FreeGameMode`s.

### 1. Launch the host

```swift
// SceneDelegate.swift
import UIKit
import FreeKit

final class SceneDelegate: UIResponder, UIWindowSceneDelegate {
    var window: UIWindow?

    func scene(_ scene: UIScene, willConnectTo session: UISceneSession,
               options connectionOptions: UIScene.ConnectionOptions) {
        guard let windowScene = scene as? UIWindowScene else { return }
        window = FreeGameHost.launch(MyGame(), in: windowScene)
    }
}
```

`FreeGameHost.launch(_:in:)` creates the window, calls `FreeAppearance.apply(to:)`, automatically migrates any saved `StillKit.*` keys, runs any custom `migrateStorage(using:)`, restores the saved mode and settings, plays the cold-launch splash and hosts the active mode full screen on `Free.canvas`.

### 2. Define the game and splash

Conform to `FreeGame`:

```swift
@MainActor
final class MyGame: FreeGame {
    let name = "MyGame"
    var logo: UIView? { MyLogoView(size: 24) }
    let about = "A 100% free puzzle game for the whole family."
    let howToPlay = ["Match three tiles of the same shape and colour."]
    let credits = ["Made by Your Name."]
    let modes: [any FreeGameMode] = [ClassicMode(), TimedMode()]

    func makeSplash() -> FreeSplash {
        // FreeKit centres logo and name on Free.canvas, then carries carriedView
        // into the restored mode's splashLanding(in:carriedFrame:) while the rest fades.
        FreeSplash(logo: logoContainer, showsName: true, carriedView: tileView)
    }
}
```

- `settings: [FreeSetting]` on `FreeGame`: optional app-wide settings shared across all modes (for example Sound effects or Haptics). When non-empty, the host adds a Settings row to the series menu, applies changes live, persists them on the device, notifies `FreeGame.settingDidChange(key:settings:)` and the active mode's `globalSettingDidChange(key:context:)`, and exposes them through `context.globalSettings`.

Set `showsName: false` on `FreeSplash` when `logo` itself is the app's wordmark. VoiceOver always announces `game.name`, then moves focus to the game view when the splash ends. Under Reduce Motion, the splash crossfades without movement. The splash runs on cold launch only, never when returning from the background.

### 3. Build each mode

Each mode conforms to `FreeGameMode`:

- `static var id: String`: stable persistence key. Never change it after shipping.
- `makeGameView(context:) -> UIView`: returns a full-screen `UIView` for the game stage. Modes can include gameplay controls (`UIButton`), HUDs, scoreboards, timers, visual effects, celebrations, sound effects, and may set `overrideUserInterfaceStyle` on the game view if the game art requires a fixed light or dark stage. Avoid embedding full app navigation chrome (`UINavigationBar` or `UITabBar`), which conflicts with `FreeGameHost` (debug builds assert against those).
- `context.openMenu()` and `context.undo()`: optional hooks on `FreeModeContext` so games for younger kids can offer visible on-screen Menu or Undo buttons alongside two-finger tap and shake to undo. Use `FreeShellButton.menu(context:)` / `FreeShellButton.undo(context:)` (UIKit) or `FreeMenuButton` / `FreeUndoButton` (SwiftUI) for Liquid-Glass-aware corner buttons with 44pt+ targets and localised VoiceOver labels.
- `context.storage` and `context.globalStorage` (`FreeStateStore`): scoped, device-local persistence for non-setting game state (high scores via `recordBest(_:forKey:)`, fastest times via `recordLowest(_:forKey:)`, primitives, `CGPoint`, and `Codable` board snapshots) namespaced cleanly under `FreeKit.state.*`.
- `splashLanding(in:carriedFrame:) -> FreeSplashLanding?`: returns where the splash's carried element lands (`FreeSplashLanding(onto: view, in: gameView)` or `FreeSplashLanding(frame: rect, onArrival: ...)`). Return `nil` if nothing lands in this mode; the element fades with the rest of the splash.
- `supportsUndo`, `canUndo`, `undo()`: declare undo capability and availability. The host wires device shake to `undo()`, teaches it in the game hint when Shake to Undo is on, adds an Undo row button (`arrow.uturn.backward`) when Shake to Undo is off, exposes Undo to VoiceOver, and powers `context.undo()`.
- `actions: [FreeModeAction]`: symbol actions on the current mode's row (`.newGame` or `.clear`, both drawn as `arrow.clockwise`). Evaluated fresh each time the menu opens; omit any action with nothing to act on. Pass `FreeConfirmation` when confirming loses progress.
- `settings: [FreeSetting]`: declarative settings (`.toggle`, `.choice`, `.stepper`, `.slider`). Pass `optionLabel` on `.choice` when display labels adapt to traits (such as light/dark colour names) while keeping stored option values stable. The host builds the inset-grouped settings screen, applies changes live with no Save button, persists them in `UserDefaults` on the device, and calls `settingDidChange(key:context:)`. Modes read values from `context.settings` (`bool`, `string`, `int`, `double`).
- `begin()`, `pause()`, `resume()`, and `end()`: lifecycle hooks driven automatically by `FreeGameHost`. `pause()` fires when the series menu opens or the app resigns active; `resume()` fires once both the menu is closed and the app is active again (always paired 1-to-1 with `pause()`).
- `keepsScreenAwake`: return `true` for mindful, breathing, or passive kinetic modes that shouldn't dim the display while active. `FreeGameHost` automatically restores the idle timer when switching modes, opening the menu, or backgrounding; call `context.setNeedsUpdateOfIdleTimer()` if it changes dynamically.
- `deferredSystemGestureEdges`: return edges (such as `.bottom`) where a swipe should reach the game before system gestures.

### 4. One-time storage migration

When upgrading an existing `StillKit` app to `FreeKit`, `FreeGameHost` automatically migrates `StillKit.selectedMode` and `StillKit.mode.<modeID>.<settingKey>` keys into `FreeKit.*` before restoring — no extra migration code needed.

When adopting `FreeKit` in an app with older custom `UserDefaults` keys, implement `migrateStorage(using:)` on your `FreeGame`:

```swift
func migrateStorage(using migration: FreeStorageMigration) {
    migration.migrateSelectedMode(fromLegacyKey: "selectedMode")
    migration.migrateInt(fromLegacyKey: "Diffusion.ballCount", toMode: "Diffusion", settingKey: "ballCount")
}
```

### 5. What the host builds in the menu

The menu structure is consistent across the series and rebuilt fresh each time a two-finger tap (or `context.openMenu()`, VoiceOver action, or magic tap) opens it:

1. Scrolling header with the app's logo (or rounded title) and `about` centred above the list.
2. **Game mode** section: every mode in `modes` order, current mode checked, row actions on the current mode (including fallback Undo when Shake to Undo is off), and a settings gear on every mode with non-empty `settings`.
3. **Settings** row (when `game.settings` is non-empty): pushes the app-wide settings screen for `FreeGame.settings`.
4. **How to play** section: the current mode's `howToPlay`, the game's `howToPlay`, and FreeKit's localisable gesture notes.
5. **FreeKit** section: FreeKit's shared localisable promise ("100% free. No ads, no in-app purchases, no subscriptions, no accounts, no tracking."), privacy line and "More FreeKit games" row.
6. **Footer**: version line (`name version (build)`) followed by `credits`.

## Visual primitives (inside game views and non-game apps)

### Appearance setup for non-game apps

```swift
// SceneDelegate.swift (non-game app)
let window = UIWindow(windowScene: windowScene)
FreeAppearance.apply(to: window)
window.rootViewController = RootViewController()
window.makeKeyAndVisible()
self.window = window
```

Set the asset catalog's **AccentColor** to `#0C6E8F` (Any) and `#4AC4E8` (Dark). For games, set **LaunchBackground** to `#F5F9FA` (Any) and `#073B4C` (Dark), matching `Free.canvas`, and point `UILaunchScreen.UIColorName` at `LaunchBackground`.

### Grounds and lists

```swift
view.backgroundColor = Free.background          // plain screens
// or Free.groupedBackground for settings-style lists
// or Free.canvas for game views
```

Lists use `UICollectionView` with `FreeList.insetGrouped()` for the layout and `FreeList.cellBackground()` in the cell registration.

### What to customise, and what to leave alone (UI chrome)

| Element | Do | Leave alone |
| --- | --- | --- |
| Window | `tintColor = Free.tint` | `overrideUserInterfaceStyle` on UI chrome (game stages may lock light/dark when needed) |
| Navigation bar | Title fonts (rounded) and colour | Backgrounds on iOS 26 (Liquid Glass picks up your ground); bar button colours |
| Tab bar | Nothing on iOS 26: selected items follow the tint | Backgrounds, item colours |
| Buttons | `.freePrimary`, `.freeSecondary`, `.freePlain`: capsules | System `.glass()` buttons on iOS 26 if used |
| Switch, slider, progress, page control | Tint and track colours (in `apply`) | Thumb shapes, sizes |
| Segmented control | Nothing: selected segment follows the ground | Custom fonts |
| Lists | Grounds, cell background, separator colour | Cell layout, accessories, swipe actions |
| Alerts, action sheets, context menus, share sheet, keyboard | Nothing | Everything. These are the system speaking. |
| Destructive actions | `role: .destructive` (Apple's red) | Never recolour red into the palette |
| SF Symbols (UI chrome) | `.hierarchical` rendering, tint or `labelSecondary` | Over-styled custom replacements in menus/settings |

### On iOS 26 and Liquid Glass

Navigation bars, toolbars and tab bars float above content as glass, and Apple's guidance (TN3106) is to remove custom bar backgrounds. `FreeAppearance` sets titles only on iOS 26, and falls back to opaque `Free.background` bars with no hairline on iOS 18 and earlier.

### Custom elements inside game views

- Colours: build around `Free.coral`, `Free.sun`, `Free.mint`, `Free.ocean`, `Free.midnight` (`Free.playPalette`, `Free.adaptivePlayPalette`, `Free.piece(_:)` / `Free.onPiece(_:)` / `Free.pieceSymbol(_:)`) on `Free.canvas`, or adaptive roles `Free.pieceStrong`, `Free.pieceMid`, `Free.pieceAmbient`. Blend resolved colours cleanly with `UIColor.mixed(with:amount:)`.
- Corners: `view.freeCorners(FreeRadius.lg)` (continuous), or `view.applyFreeConcentricCorners()` / `view.freeDisplayCornerRadius` for full-screen stages on iOS 26+.
- Type: `FreeFont.rounded(.title2)`, `FreeFont.numeral()`. Set `adjustsFontForContentSizeCategory = true`.
- Motion: `FreeMotion.animate { ... }` (smooth, optional `bounce:`), `FreeMotion.pop { ... }` (playful bounce; crossfades under Reduce Motion), and `FreeMotion.allowsDynamicAnimations(enabled:)` (or `context.globalSettings.usesDynamicAnimations()`).
- Haptics & audio: `FreeHaptics.touch()`, `.snap()`, `.pop()`, `.tick()`, `.celebrate()`, `.warning()` (`FreeHaptics.isEnabled`, call `FreeHaptics.prepare()` on drag start) and `FreeAudio.shared` (lock-free real-time `.ambient` synthesizer supporting puzzle/arcade voices, velocity-scaled physics impacts, procedural drums via `FreeDrumVoice` + `playDrum`, `isEnabled`, `ambience`, stereo hall reverb (`hallReverb`, `bedReverb`), isolated `.sfx`/`.bed` buses (`FreeAudioBus`, `setBedVolume(_:fadeSeconds:)`, `releaseBedVoices()`), `prepare(includePhysics:includeDrums:)`, `resetCooldowns()`, `stereoPan(forX:in:)`, custom clips via `registerClip(_:)`, and a 36-voice real-time polyphonic ADSR synth (18 `.sfx` + 18 `.bed`) with resonant filter, acoustic felt/upright/concert piano synthesis, Karplus–Strong plucked strings, and vocal formant choir for app-driven generative audio via `FreeScale`, `FreeEnvelope`, `FreeSynthTimbre`, `noteOn`/`noteOff`/`setVoicePitch`/`setVoicePan`/`setVoiceVolume`/`setVoiceBrightness`/`releaseAllVoices`, `playNote`, and `playChord`).
- Menu lifecycle: observe `Notification.Name.freeMenuWillOpen` and `Notification.Name.freeMenuDidClose` to pause live timers, audio, or physics while the series menu sheet is open.
- Accessibility: every interactive game piece and control gets an `accessibilityLabel`; pair colour with shape, icon or label so colour is never the only cue.

### CoreGraphics & 60 fps canvas toolkit (`Canvas/`)

Games rendered directly in CoreGraphics (`UIView.draw(_:)` + `CADisplayLink`) get zero-allocation, hardware-aware primitives under `Sources/FreeKit/Canvas/`:

- **`FreeDisplayCutout`:** measured iPhone Dynamic Island and notch geometry (including Simulator support, future-island fallback, `.standIn(screenWidth:)` for iPad, `shapeRect`, `shapeCornerRadius`, and `path`), plus `UIView.applyFreeConcentricCorners()` and `freeDisplayCornerRadius`.
- **`FreeArena`, `FreeObstacle`, `FreeRoundedBlock`:** 2D rounded-display wall bounds and solid (optionally moving/grippy) rounded-rect obstacles; `FreeDisplayCutout` conforms to `FreeObstacle` out of the box.
- **`FreeGlow`:** cached radial `CGGradient` drawer resolving dynamic `UIColor`s per trait collection.
- **`FreeImpactEffects`:** fixed-capacity, zero-allocation 60 fps particle pool for collision rings, directional edge-hugging wall ripple arcs, specular flashes, sparks, and multi-colour celebratory bursts (`drawUnder(in:)` / `drawOver(in:)`).
- **`FreeDisplayLink`:** weak-proxy `@MainActor` `CADisplayLink` wrapper that avoids retain cycles and auto-invalidates on `deinit`.
- **`FreeGravitySensor`:** orientation-aware, smoothed CoreMotion tilt-to-screen-gravity sampler (`start()`, `stop()`, `sample(in:)`).

### SwiftUI game stages and shared game UI

Games written in SwiftUI embed cleanly inside `FreeGameMode.makeGameView(context:)` using `FreeHostingView(rootView:)` (which manages `UIHostingController` child attachment/detachment automatically) and get first-class FreeKit tokens and reusable game-stage components out of the box:

- **Hosting & shell buttons (`FreeHostingView.swift`, `FreeSwiftUI.swift`, `FreeShellButtons.swift`):** `FreeHostingView(rootView:backgroundColor:)`, `FreeMenuButton` / `FreeUndoButton` (SwiftUI) and `FreeShellButton.menu(context:)` / `.undo(context:)` / `.pin(_:to:in:)` (UIKit) — Liquid-Glass-aware corner buttons for younger players.
- **Tokens & gestures (`FreeSwiftUI.swift`):** `ShapeStyle` colours (`.freeCanvas`, `.freeStageSurface`, `.freeFill`, `.freeLabel`, `.freeLabelSecondary`, `.freeTint`, `.freeOnTint`, `.freeCoral`/`.freeSun`/`.freeMint`/`.freeOcean`/`.freeMidnight` with paired `.freeOn*`, `.freePiece(_:)`/`.freeOnPiece(_:)`), `Free.pieceSymbol(_:)`, `FreeTypography`, `.freeNumeralFont()`, `FreeMotion.uiAnimation(reduceMotion:)`, `FreeMotion.popAnimation`, `.freeFadeIn(...)`, and `FreeOneFingerTap` / `.onFreeSingleFingerTap` (which coexists with FreeKit's two-finger menu tap).
- **HUD primitives (`FreeGameHUD.swift`):** `FreeStatPebble`, `FreeComboPebble` (with `FreeComboHeatTheme` and optional grace segments), `FreeProgressBar` (plus `.bestChase(...)`), `FreeDeltaChip`, `FreeLevelBadge`, `FreePressureBadge` (`.timer`, `.moves`, `.custom`), `FreeTokenCoinView` / `FreeTokenCoinRow` / `FreeTokenCoinsPebble`, `FreeMilestoneBanner`, and `FreeChallengeCard`.
- **End-of-run & stage cards (`FreeGameOverView.swift`, `FreeStageBanner.swift`, `FreeEffects.swift`):** `FreeGameOverView` (choreographed reveal, animated score count-up, Best gauge, `FreeRunStatTile` row, `FreeActionPill` with `FreeSheenSweepOverlay`, `FreeCrownEmblem` / `FreeMosaicEmblem`), `FreeStageCard` (celebration/alert full-stage card with `FreeCelebrationCanvas` / `FreeRadarCanvas`, `FreeHeroBonusChip`, `FreeStageFooterStrip`, `FreeStageBannerButton`), `FreeBackdropCanvas`, `FreeUrgencyRim`, `FreeFloatingCallout`, and `FreeCanvasPaths`.
- **Standard settings (`FreeSetting.swift`):** `FreeSetting.soundEffects()`, `FreeSetting.haptics()`, `FreeSetting.dynamicAnimations()`, and `FreeSetting.playColor(_:key:includesMix:default:)` (paired with `FreePlayColor` and `FreeSettingsReader.playColor(_:)` / `.isSoundEnabled()` / `.isHapticsEnabled()` / `.usesDynamicAnimations()`) provide consistent series wording, footers, and dark-mode Midnight/Cloud label adaptation.
