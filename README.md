# FreeKit

The shared visual identity and game shell for **100% free iOS games and apps for kids and families**. Zero ads, zero purchase cost, zero in-app purchases, zero subscriptions, zero accounts, zero tracking. Ever.

FreeKit provides three layers:

1. **The game shell (`FreeGameHost`)**: owns the window, cold-launch splash and carry-over transition, mode switching, automatic `pause()` / `resume()` and `keepsScreenAwake` idle-timer lifecycle, series menu (with `freeMenuWillOpen` / `freeMenuDidClose` notifications), declarative global & mode settings screens (plus `.soundEffects()`, `.haptics()`, `.dynamicAnimations()`, and `.playColor()` presets with `FreePlayColor`), `UserDefaults` persistence for settings (`FreeSetting`) and scoped non-setting game state (`context.storage` / `FreeStateStore`, with high-score/lowest-time/Codable helpers and automatic `StillKit.*` migration), two-finger tap, shake to undo, Liquid-Glass kid-friendly on-screen Menu/Undo buttons (`FreeShellButton`, `FreeMenuButton`, `FreeUndoButton`), gesture hints, VoiceOver wiring and shared series copy. A FreeKit game writes its splash and its game modes (`FreeGame`, `FreeSplash`, `FreeGameMode`, `FreeSetting`).
2. **Visual & sensory primitives**: the vibrant five-colour core palette (`Free.coral` `#EF476F`, `Free.sun` `#FFD166`, `Free.mint` `#06D6A0`, `Free.ocean` `#118AB2`, `Free.midnight` `#073B4C`, `Free.playPalette`, `Free.adaptivePlayPalette`, `Free.piece(_:)` / `Free.onPiece(_:)` / colour-blind `Free.pieceSymbol(_:)`), `UIColor.mixed(with:amount:)`, WCAG-verified semantic UI roles (`Free.*` and SwiftUI `.free*` `ShapeStyle`s), SF Pro Rounded display type (`FreeFont`, `FreeTypography`, `.freeNumeralFont()`), capsule button presets, continuous corners (`FreeRadius`), spacing (`FreeSpace`), inset-grouped lists (`FreeList`), smooth and bouncy springs (`FreeMotion`), toggleable expressive haptics (`FreeHaptics`), and a lock-free real-time `.ambient` procedural synthesizer (`FreeAudio` — puzzle/arcade voices, velocity-scaled physics impacts, procedural drum kit, custom clip registration, stereo cross-delay ambience & concert-hall reverb, isolated `.sfx`/`.bed` buses, plus a 36-voice polyphonic ADSR synth engine with felt/concert piano, Karplus–Strong strings, vocal choir, `FreeScale`, `FreeEnvelope`, and `FreeSynthTimbre` for app-controlled generative audio).
3. **Reusable SwiftUI & CoreGraphics game toolkits**: `FreeHostingView` for SwiftUI stages, SwiftUI HUDs, overlays and effects (`FreeStatPebble`, `FreeComboPebble`, `FreeProgressBar`, `FreeDeltaChip`, `FreeLevelBadge`, `FreePressureBadge`, `FreeTokenCoinView`, `FreeChallengeCard`, `FreeMilestoneBanner`, `FreeGameOverView`, `FreeStageCard`, `FreeFloatingCallout`, `FreeUrgencyRim`, `FreeBackdropCanvas`, `FreeCelebrationCanvas`, `FreeRadarCanvas`, `FreeOneFingerTap`), plus 60 fps CoreGraphics canvas tools (`FreeDisplayCutout`, `FreeArena`, `FreeRoundedBlock`, `FreeGlow`, `FreeImpactEffects`, `FreeDisplayLink`, `FreeGravitySensor`).

## Starting a new game app

Run the setup script against a fresh iOS app `.xcodeproj` (iOS 17 or later) from any terminal or VS Code with SweetPad, without opening Xcode:

```bash
scripts/new-app.sh /path/to/MyGame/MyGame.xcodeproj
```

The script builds and runs `Tools/free-setup/`, which parses the `.xcodeproj` directly:

- Checks the deployment target is iOS 17.0 or later.
- Adds the FreeKit package dependency (`https://github.com/contention/FreeKit`, Up to Next Major) and links it to the app target.
- Copies the starter game from `templates/game/` (`<App>Game.swift`, `<App>Splash.swift`, sample modes, one-line `SceneDelegate.swift`, `AccentColor`, `LaunchBackground` on `Free.canvas`, `Info.plist`, `CLAUDE.md`). Supports both Xcode 16+ synchronized folders and classic `PBXGroup` projects.
- Removes untouched Xcode template `ViewController.swift` and `Main.storyboard` files.
- Builds for `generic/platform=iOS Simulator` to confirm everything compiles.

Pass `--files-only` when migrating an existing app that already depends on FreeKit.

## Minimal app entry point

```swift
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

## Running the showcase on a device

`Showcase/FreeShowcase.xcodeproj` references FreeKit by local path so it always builds against the working tree. It includes catalogue screens for every public primitive (with the five core play colours, live WCAG contrast ratios, Dynamic Type sizes, buttons, corners, spacing, lists, smooth & playful motion and haptics) plus the sample game built directly from `templates/game/`.

To install on a physical iPhone with a personal team:

1. Copy `Showcase/Config/Local.xcconfig.example` to `Showcase/Config/Local.xcconfig` and fill in your `DEVELOPMENT_TEAM` (and optional `PRODUCT_BUNDLE_IDENTIFIER`).
2. Open `Showcase/FreeShowcase.xcodeproj` in Xcode (or build from VS Code with SweetPad), select your iPhone and run.

## Non-game apps

Non-game apps use the public visual primitives directly with `FreeAppearance.apply(to: window)` in their scene delegate and `AccentColor` set to `#0C6E8F` (Any) and `#4AC4E8` (Dark).

## Docs

- `docs/brand.md`: the rules (mission, core colour palette, semantic roles, type, shape, motion, splash, series copy).
- `docs/uikit.md`: building games with `FreeGameHost` and layering primitives over UIKit.
- `AGENTS.md`: instructions for agents starting a new app, adopting/migrating to FreeKit, or changing FreeKit itself.

## Releasing

Put the new version in `VERSION` (for example `0.6.0`) in the same commit as the changes it ships, and push to `main`. The release workflow builds the package, then creates the tag and a GitHub release. Tags have no `v` prefix.

## Requirements

iOS 17+. Liquid Glass aware on iOS 26.
