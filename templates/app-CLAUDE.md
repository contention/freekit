## FreeKit series

This app is part of the FreeKit series and uses the FreeKit package
(https://github.com/contention/FreeKit). Every FreeKit app is 100% free:
zero ads, zero purchase cost, zero in-app purchases, zero subscriptions,
zero accounts, zero tracking, and zero dark patterns.

Read FreeKit's `AGENTS.md`, `docs/brand.md` and `docs/uikit.md` before changing any UI.

- **Free forever:** never add ads, IAPs, subscriptions, paywalls, wait/energy timers, rating prompts, notification nags, accounts, analytics, or external links kids can accidentally tap out of play.
- **Shell:** launch with `FreeGameHost.launch(MyGame(), in: windowScene)`. FreeKit owns the window, cold-launch splash layout and transition, mode switching, series menu, settings screens, persistence, two-finger tap, shake to undo, hints, VoiceOver wiring and shared series copy. Write only the app's `FreeGame`, `FreeSplash` and `FreeGameMode`s, and nothing else of the shell.
- **Game stages:** `makeGameView(context:)` returns a full-screen `UIView`. Gameplay controls (`UIButton`), HUDs, scores, timers, celebrations, sound effects (respecting `.ambient` audio), and per-stage light/dark locks (`overrideUserInterfaceStyle`) are allowed when the game needs them. Use `context.openMenu()` / `context.undo()` if you offer optional on-screen buttons for younger players. Do not embed `UINavigationBar` or `UITabBar` inside a mode view.
- **Settings:** declare app-wide settings on `FreeGame.settings` and mode settings on `FreeGameMode.settings` as `[FreeSetting]` (`.toggle`, `.choice`, `.stepper`, `.slider`, plus standard presets `.soundEffects()` and `.dynamicAnimations()`), and read them from `context.globalSettings` / `context.settings`. Never build custom settings view controllers or save mode/settings keys in `UserDefaults` by hand.
- **Splash:** return a `FreeSplash` (logo and optional carried view) from `makeSplash()`, and return a `FreeSplashLanding` from each mode's `splashLanding(in:carriedFrame:)`. FreeKit owns timing, animation and Reduce Motion fallback.
- **Colours:** build games around the core five-colour palette (`Free.coral`, `Free.sun`, `Free.mint`, `Free.ocean`, `Free.midnight`, `Free.playPalette`, `Free.piece(_:)` / `Free.onPiece(_:)`) on `Free.canvas`. Use semantic `Free.*` roles (`background`, `groupedBackground`, `label`, `tint`, etc.) in UI chrome. In SwiftUI, use the built-in `.free*` `ShapeStyle` tokens directly.
- **Type:** `FreeFont.rounded` / `FreeTypography` / `.freeNumeralFont()` for display text and numbers, `preferredFont(forTextStyle:)` for reading text. Dynamic Type always (`adjustsFontForContentSizeCategory = true`).
- **Shape, motion, haptics & audio:** `freeCorners(_:)` with `FreeRadius`; `FreeMotion.animate` / `FreeMotion.pop` / `FreeMotion.uiAnimation(reduceMotion:)` (always honouring Reduce Motion); `FreeHaptics` (`touch`, `snap`, `pop`, `tick`, `celebrate`, `warning`); `FreeAudio.shared` for procedural `.ambient` sound effects.
- **Shared SwiftUI game UI:** reuse FreeKit's HUD, overlay and effect components (`FreeStatPebble`, `FreeComboPebble`, `FreeProgressBar`, `FreeDeltaChip`, `FreeLevelBadge`, `FreePressureBadge`, `FreeTokenCoinView`, `FreeChallengeCard`, `FreeMilestoneBanner`, `FreeGameOverView`, `FreeStageCard`, `FreeFloatingCallout`, `FreeUrgencyRim`, `FreeOneFingerTap`) and `Notification.Name.freeMenuWillOpen` / `.freeMenuDidClose`.
- **iOS 26:** no custom navigation bar, tab bar or toolbar backgrounds or tints.
- **System UI:** never restyle alerts, menus, keyboards, system sheet chrome or destructive red.
