# FreeKit, the brand book

FreeKit is the shared identity and game shell for a series of **100% free iOS games and apps for kids and families**. Zero ads, zero purchase cost, zero in-app purchases, zero subscriptions, zero accounts, zero tracking, ever.

Too many games aimed at kids exist to funnel families into subscriptions, coin packs, ad loops and manipulative wait timers. FreeKit exists to build honest, joyful, genuinely free alternatives — whether a game is high-energy arcade fun, a clever puzzle, a creative toy, or a quiet distraction-free experience.

It is a thin layer over UIKit, not a replacement for it: Apple's controls, layouts and behaviours stay for app chrome; the vibrant five-colour palette, SF Pro Rounded display type, continuous shapes and shared game shell make every app recognisably part of the FreeKit set.

## Principles

- **Free, full stop.** Zero ads, zero IAPs, zero subscriptions, zero paywalls, zero "watch a video for extra lives", zero artificial energy/wait timers, zero external links kids can accidentally tap out of play.
- **Never nag.** No sign-ups, no rating prompts, no notification permission nags, no analytics or tracking SDKs.
- **Play first.** A game stage does whatever makes the game genuinely fun: calm and minimal, or lively with HUDs, scores, timers, buttons, celebrations, sound effects and bounce. FreeKit gets out of the way of play while keeping menus, settings and persistence effortless.
- **UIKit first, skin second.** In menus, settings and non-game screens, use Apple's controls and let FreeKit's semantic tokens style them. On iOS 26, Liquid Glass navigation bars, tab bars and toolbars float over your content and pick up the ground automatically — never fight them with custom bar backgrounds.
- **Accessible to everyone.** WCAG AA contrast in UI chrome, Dynamic Type everywhere, VoiceOver labels and actions, Reduce Motion fallbacks, and never carrying gameplay meaning by colour alone.

## Colour

Five vibrant core palette colours (`#EF476F`, `#FFD166`, `#06D6A0`, `#118AB2`, `#073B4C`) sit at the heart of every FreeKit game experience, paired with crisp derived light and dark grounds and accessible Ocean tint steps for UI chrome.

### Core play palette

| Token | Hex | Role in play |
| --- | --- | --- |
| `Free.coral` | `#EF476F` | Vibrant coral-pink accent for pieces, highlights, targets |
| `Free.sun` | `#FFD166` | Warm sunny yellow for stars, rewards, tiles |
| `Free.mint` | `#06D6A0` | Bright emerald mint for progress, matches, go-states |
| `Free.ocean` | `#118AB2` | Bright ocean blue for primary pieces, water, skies |
| `Free.midnight` | `#073B4C` | Deep midnight teal anchor, dark canvas and strong contrast ink |
| `Free.playPalette` | array of all 5 | Convenience cycle for multi-colour pieces, tiles and blocks |
| `Free.adaptivePlayPalette` | adaptive 5-array | `[coral, sun, mint, ocean, pieceStrong]` — safe on both light and dark canvases |
| `Free.piece(_:)` / `Free.onPiece(_:)` | adaptive 5-cycle | Cycles `Free.adaptivePlayPalette` paired with contrast-safe ink (`onCoral`, `onSun`, `onMint`, `onOcean`, `onPieceStrong`) |
| `Free.pieceSymbol(_:)` / `Free.pieceSymbols` | 5 SF Symbols | Distinct shapes (`circle.fill`, `star.fill`, `triangle.fill`, `diamond.fill`, `square.fill`) paired with `Free.piece(_:)` so games never rely on colour alone |

### Semantic UI roles

App chrome (menus, settings, lists, non-game screens) uses semantic roles that map one-to-one onto UIKit's semantic colours and hold WCAG AA contrast in both light and dark modes:

| Role token | Replaces in UIKit | Light | Dark |
| --- | --- | --- | --- |
| `tint` | `tintColor` (window) | `oceanInk` `#0C6E8F` | `oceanLift` `#4AC4E8` |
| `onTint` | text on `.filled()` buttons | `cloud50` `#F5F9FA` | `midnight900` `#04242F` |
| `tintSoft` / `onTintSoft` | `.tinted()` buttons, hints | `#DFF0F5` / `#0C6E8F` | `#105369` / `#E6F6FA` |
| `background` | `systemBackground` | `cloud50` `#F5F9FA` | `midnight900` `#04242F` |
| `backgroundSecondary` | `secondarySystemBackground` | `cloud100` `#E6EFF2` | `midnight` `#073B4C` |
| `backgroundTertiary` | `tertiarySystemBackground` | `cloud200` `#D1E1E6` | `midnight700` `#0F5268` |
| `groupedBackground` | `systemGroupedBackground` | `cloud100` `#E6EFF2` | `midnight900` `#04242F` |
| `groupedSurface` | `secondarySystemGroupedBackground` | `cloud50` `#F5F9FA` | `midnight` `#073B4C` |
| `label` | `label` | `midnight` `#073B4C` | `#F0F7F9` |
| `labelSecondary` | `secondaryLabel` | `#355C69` | `#A4C2CC` |
| `labelTertiary` | `tertiaryLabel`, `placeholderText` | `#587A85` | `#7295A1` |
| `separator` | `separator` | `cloud200` `#D1E1E6` | `#175266` |
| `fill` | `systemFill` | `cloud200` `#D1E1E6` | `midnight700` `#0F5268` |
| `destructive` | `systemRed` (unchanged) | `#FF3B30` | `#FF453A` |
| `canvas` | game stage backdrop | `cloud50` `#F5F9FA` | `midnight` `#073B4C` |
| `pieceStrong` | high-contrast adaptive piece | `midnight` `#073B4C` | `cloud50` `#F5F9FA` |
| `pieceMid` | mid adaptive piece | `ocean` `#118AB2` | `mint` `#06D6A0` |
| `pieceAmbient` | subtle background game element | `cloud200` `#D1E1E6` | `midnight700` `#0F5268` |

Rules:

- Set `tint` once on the window via `FreeAppearance.apply(to:)`. UI chrome inherits it cleanly.
- In UI chrome, use `Free.*` semantic roles (never raw pure `#FFFFFF`/`#000000` or UIKit `.systemBackground`/`.label`).
- On game stages, put the five core colours (`Free.coral`, `Free.sun`, `Free.mint`, `Free.ocean`, `Free.midnight`) at the heart of the experience on `Free.canvas` (or a deliberate game-stage background). Additional hues are fine only when gameplay genuinely calls for them (for example, a full rainbow colouring app).
- `destructive` stays Apple's red. It is the one colour outside the palette in UI chrome, on purpose: it means danger everywhere on iOS.
- App chrome follows the system appearance. Individual game stages may lock light or dark appearance via `overrideUserInterfaceStyle` when the game's art or visibility requires it.

Every UI text pair holds at least 4.5:1 in both modes (`labelTertiary` holds at least 3:1). Live contrast ratios for every pair appear in `Showcase/FreeShowcase.xcodeproj` and are enforced in `FreeKitTests`.

## Type

SF Pro, the system font, with Dynamic Type. The series signature is **SF Pro Rounded for display text and numbers**: large titles, sheet titles, level names, scores and timers are rounded; everything you read is plain SF Pro.

- Use UIKit text styles, never fixed sizes in UI chrome: `large-title`, `title-1`, `title-2`, `title-3` in the rounded design (`FreeFont.rounded(_:)`); `headline`, `body`, `callout`, `subheadline`, `footnote`, `caption` in the default design (`UIFont.preferredFont(forTextStyle:)`).
- Game counters, scores and timers use `FreeFont.numeral(size:weight:)`: rounded, monospaced digits (`.medium` default, `.bold` for energetic arcade HUDs, `.light` for large clocks).
- Set `adjustsFontForContentSizeCategory = true` on every label. Test at the largest accessibility size.
- Sentence case in UI chrome (titles, settings, menu labels).

## Shape

- **Every corner is continuous** (`view.freeCorners(_:)` sets `layer.cornerCurve = .continuous`). Squircles sit naturally alongside iOS system chrome.
- **Buttons in UI chrome are capsules** (`.freePrimary`, `.freeSecondary`, `.freePlain`). Inside a game stage, buttons and controls may use capsule or rounded shapes that fit the game's feel.
- Radii: `FreeRadius.sm` (8), `md` (12), `lg` (20), `xl` (32). Nested shapes are concentric: inner radius = outer radius minus padding.
- Separate UI surfaces by ground colour step (`groupedBackground` to `groupedSurface`), not by heavy borders or drop shadows.
- **Counter pebbles**: a label and a number on a capsule at least 44pt tall, using `backgroundSecondary`, `tintSoft` or `tint` (or a core play colour with readable contrast) to show emphasis.

## Spacing

An 8-point rhythm with a 4-point half step: `s1` (4), `s2` (8), `s3` (12), `s4` (16), `s5` (20), `s6` (24), `s8` (32), `s12` (48). Use the view's `layoutMargins` and `readableContentGuide` for outer margins so iPad and landscape behave.

## Motion

- **`FreeMotion.animate(duration:bounce:)`**: smooth spring (default `bounce: 0`) for UI transitions and calm games, or pass a positive `bounce` for livelier feel.
- **`FreeMotion.pop`**: playful spring (`duration: 0.4, bounce: 0.3`) for game pops, scores, rewards and celebratory moments.
- Celebrations, confetti, bounces and dynamic gameplay animations are welcome when they make the game more fun — avoid harsh strobing or flashing.
- **Always honour Reduce Motion**: `FreeMotion` automatically falls back to a 0.3s crossfade with no movement when `UIAccessibility.isReduceMotionEnabled` is on. Custom game animations should tone down or disable screen motion under Reduce Motion.

## Haptics and sound

- **`FreeHaptics`**:
  - `.touch()` — soft impact for landing pieces and toggles.
  - `.snap()` — crisp light impact for dragged pieces snapping into place.
  - `.pop()` — punchier medium impact for popping targets, clearing lines and scoring.
  - `.tick()` — selection detent for steppers, sliders and pickers.
  - `.celebrate()` — `.success` notification feedback for wins, high scores and finished levels.
  - `.warning()` — `.warning` notification feedback for invalid moves or low time.
  - Call `FreeHaptics.prepare()` when a drag or rapid interaction begins.
  - Set `FreeHaptics.isEnabled` from `FreeSetting.haptics()` when offering a haptics toggle.
- **Sound**: sound effects and music are welcome in games! FreeKit includes `FreeAudio.shared` — a lock-free real-time `.ambient` synthesizer (wooden taps, tile clacks, rotating marimba/Rhodes chords, celesta fanfares, coin chimes, clockwork ticks, velocity-scaled physics impacts, rally pings, bubbly pops, procedural drum kit via `FreeDrumVoice`/`playDrum`, custom procedural clips, optional warm stereo `ambience`, plus a 28-voice polyphonic ADSR synth engine with resonant filter, Karplus–Strong plucked strings, vocal formant choir, `FreeScale`, `FreeEnvelope`, `FreeSynthTimbre`, and live pitch/pan/volume/brightness modulation so apps can craft their own generative music) that honours the Ring/Silent switch and mixes cleanly with other audio. Offer a sound toggle via `FreeSetting.soundEffects()` in global (`FreeGame.settings`) or mode settings and bind it to `FreeAudio.shared.isEnabled`.

## Iconography

- In UI chrome, use SF Symbols at the weight of the text beside them, rendering mode `.hierarchical`, coloured by `tint` or `labelSecondary`.
- In the series menu's mode rows, starting over (new round or clearing the board) always uses `arrow.clockwise`, and undo uses `arrow.uturn.backward`.
- On the game stage, custom art, icons, SF Symbols and playful illustrations are welcome.
- App icons use the core palette (`midnight` `#073B4C` or `cloud50` `#F5F9FA` ground with vibrant `coral`, `sun`, `mint` or `ocean` shapes). Provide dark and tinted variants as iOS asks.

## Splash

Every FreeKit game opens the same way on cold launch (never when returning from the background):

- The launch screen hands over seamlessly on `Free.canvas` (`LaunchBackground`: `#F5F9FA` in light mode, `#073B4C` in dark mode).
- FreeKit centres the app's logo and name (in `FreeFont.rounded(.largeTitle)`) on `Free.canvas`, fades them in, and holds briefly.
- One element of the splash (a piece of the logo, or another view the app chooses) carries over into the restored game mode: it moves smoothly to its landing spot in the game while the rest of the splash fades away, and becomes part of that game.
- Under Reduce Motion, the splash crossfades without movement (0.3s).
- A mode with no landing place still works: the carried element fades away with the rest of the splash.
- VoiceOver announces the app name while the splash is up, then moves focus to the game view when the splash ends.

## Game stages, the menu and series copy

A game stage belongs to the game. Modes may be minimal and distraction-free, or full of on-screen controls, buttons, HUDs, scores, timers, tool pickers and celebrations — whatever makes the game fun.

The shared shell is owned by `FreeGameHost` and provides one consistent menu across every app, opened by **a two-finger tap** (and optionally from a visible on-screen button calling `context.openMenu()` for younger kids):

1. **Header**: the app's logo (or rounded title, with the app name set for VoiceOver) and a line or two about the app centred above the list, scrolling away with the menu.
2. **Game modes**: every mode in order, the current one ticked, its actions as symbol buttons on its row (`.newGame` / `.clear`), and a settings button on each mode that declares settings.
3. **Settings** (when `FreeGame.settings` is non-empty): a row pushing the game's global settings screen.
4. **How to play**: the current mode's and app's instructions, followed by FreeKit's localisable gesture notes.
5. **Series section**: FreeKit's unremovable localisable promise ("100% free. No ads, no in-app purchases, no subscriptions, no accounts, no tracking."), privacy line (settings and progress stay on this device) and "More FreeKit games" row.
6. **Footer**: the app's version and credits centred in footnote type.

All shared series copy lives in one localisable file in FreeKit (`Sources/FreeKit/Resources/en.lproj/Localizable.strings`).

- **Undo**: modes that support undo get shake-to-undo automatically (with a fallback Undo button on the mode's menu row when Shake to Undo is off), VoiceOver Undo, and can also wire an on-screen button to `context.undo()`.
- **Settings are declarative**: games (`FreeGame.settings`) and modes (`FreeGameMode.settings`) list `[FreeSetting]` values (toggle, choice, stepper, slider) and the host builds the settings screens, applies changes live (no Save), and persists them on the device.
- **Nothing is forgotten**: the selected mode and all settings are saved locally in `UserDefaults`, never synced or sent anywhere. Legacy `StillKit.*` keys are migrated automatically.
- **VoiceOver**: every interactive game piece and button gets an `accessibilityLabel`; the host exposes "Open menu", "Undo" (where supported) and magic tap.

## Voice

- Clear, warm, honest, kid- and parent-friendly.
- No manipulative urgency ("Only 2 hours left!", "Buy now!", "Watch an ad to continue!").
- Keep instructions short so kids can jump right in.

## Accessibility

- WCAG AA contrast (4.5:1 text, 3:1 large text / non-text marks) in UI chrome, in both light and dark modes.
- Support Dynamic Type, VoiceOver (labels on interactive pieces and buttons, adjustable traits where pieces step between states), Reduce Motion and Increase Contrast.
- Never carry gameplay meaning by colour alone: pair colour with shape, pattern, icon or number so colour-blind players can play effortlessly.

## Building it

`docs/uikit.md` explains how FreeKit layers this over UIKit and how `FreeGameHost` works. The code is `Sources/FreeKit/`. To start a new app or adopt FreeKit in an existing app, follow `AGENTS.md`.
