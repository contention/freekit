import UIKit
import FreeKit

/// The app's `FreeGame` definition.
///
/// FreeKit owns the window, cold-launch splash layout and transition, mode switching,
/// series menu, settings screens, persistence, gestures, shake to undo, hints and VoiceOver.
@MainActor
final class FreeSampleGame: FreeGame {
    let name = "FreeSample"

    var logo: UIView? {
        FreeSampleLogoView(size: 24)
    }

    let about = "A sample game showing how FreeKit hosts modes, settings, undo, optional HUD buttons and splash carry-over."

    let howToPlay = [
        "Play with the colourful pieces on the canvas.",
    ]

    let credits = [
        "Built with FreeKit.",
    ]

    let modes: [any FreeGameMode] = [
        PlainMode(),
        UndoMode(),
        SettingsMode(),
    ]

    let settings: [FreeSetting] = [
        .toggle("Sound effects", key: "sound", default: true,
                footer: "Respects Silent Mode and plays alongside other audio."),
    ]

    func makeSplash() -> FreeSplash {
        FreeSampleSplash.make()
    }
}
