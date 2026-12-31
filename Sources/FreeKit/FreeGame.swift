import UIKit

// MARK: - Game definition

/// A FreeKit game or app hosted by `FreeGameHost`.
///
/// An app conforms to `FreeGame` once and hands it to `FreeGameHost.launch(_:in:)`.
/// FreeKit owns the window, cold-launch splash layout and carry-over transition,
/// mode switching, series menu, settings screens, persistence, two-finger tap,
/// shake to undo, gesture hints and VoiceOver wiring.
@MainActor
public protocol FreeGame {
    /// The app's name. Shown on the splash, read by VoiceOver for the menu title,
    /// and placed in the footer's version line.
    var name: String { get }

    /// Optional logo shown in the series menu's scrolling header (about 24pt tall).
    var logo: UIView? { get }

    /// A line or two about the app, centred above the menu's list.
    var about: String { get }

    /// Optional lines shown in the menu's "How to play" section before the series
    /// gesture notes.
    var howToPlay: [String] { get }

    /// Footer lines shown below the app's version line (for example, author and credits).
    /// Inline markdown links are tappable.
    var credits: [String] { get }

    /// Whether the status bar is hidden while playing. Defaults to `false`.
    var prefersStatusBarHidden: Bool { get }

    /// Builds the cold-launch splash: an optional logo view and an optional element
    /// inside it that carries over into the restored game mode.
    func makeSplash() -> FreeSplash

    /// The game's modes in menu order. The first mode is used on first launch.
    var modes: [any FreeGameMode] { get }

    /// Declarative app-wide settings shared across all modes. When non-empty, the host
    /// shows a Settings row in the series menu, applies changes live, persists values
    /// on the device, and notifies `settingDidChange(key:settings:)` (and the active
    /// mode's `globalSettingDidChange(key:context:)`).
    var settings: [FreeSetting] { get }

    /// Called immediately when one of the game's global settings changes in the menu.
    func settingDidChange(key: String, settings: FreeSettingsReader)

    /// Optional one-time migration from legacy `UserDefaults` keys into FreeKit's
    /// storage, called before the host restores the selected mode and settings.
    /// (Any legacy `StillKit.*` keys are migrated automatically before this runs.)
    func migrateStorage(using migration: FreeStorageMigration)
}

public extension FreeGame {
    var logo: UIView? { nil }
    var howToPlay: [String] { [] }
    var credits: [String] { [] }
    var prefersStatusBarHidden: Bool { false }
    var settings: [FreeSetting] { [] }
    func makeSplash() -> FreeSplash { FreeSplash() }
    func settingDidChange(key: String, settings: FreeSettingsReader) {}
    func migrateStorage(using migration: FreeStorageMigration) {}
}

// MARK: - Game mode

/// One playable mode of a `FreeGame`.
///
/// A mode returns a full-screen `UIView` for its game stage. Modes may include on-screen
/// gameplay controls, HUDs, scores, timers, celebrations, custom buttons (including calling
/// `context.openMenu()` or `context.undo()`), and may lock light or dark appearance via
/// `overrideUserInterfaceStyle` when the game art needs it. Avoid full navigation chrome
/// (`UINavigationBar`, `UITabBar`) that conflicts with the host.
@MainActor
public protocol FreeGameMode: AnyObject {
    /// Stable identifier used to persist the selected mode and its settings in `UserDefaults`.
    /// Keep this value stable across releases so saved choices survive updates.
    static var id: String { get }

    /// The mode's name in the series menu.
    var title: String { get }

    /// A short description shown beneath the mode's name in the series menu.
    var detail: String? { get }

    /// Whether this mode supports undo. Controls whether the game hint teaches shake to undo
    /// and whether VoiceOver offers the Undo action.
    var supportsUndo: Bool { get }

    /// Whether there is currently a move to undo. Defaults to `supportsUndo`.
    /// Shaking, `context.undo()` and the menu's fallback Undo row button act only when both
    /// `supportsUndo` and `canUndo` are `true`.
    var canUndo: Bool { get }

    /// Row actions shown as symbol buttons on this mode's row when it is the current mode
    /// (for example `.newGame` or `.clear`). Evaluated fresh each time the menu opens;
    /// omit any action that currently has nothing to act on.
    var actions: [FreeModeAction] { get }

    /// Declarative settings for this mode. The host builds the settings screen, applies
    /// changes live and persists them on the device.
    var settings: [FreeSetting] { get }

    /// Optional mode-specific how-to-play lines shown when this mode is active.
    var howToPlay: [String] { get }

    /// Screen edges where a swipe should reach the game before system gestures
    /// (for example `.bottom` for a control near the home indicator). Defaults to `[]`.
    var deferredSystemGestureEdges: UIRectEdge { get }

    /// Whether the display should stay awake without dimming while this mode is actively
    /// playing (useful for mindful, breathing, or passive kinetic modes). Defaults to `false`.
    /// `FreeGameHost` automatically disables the idle timer only while this mode is active and
    /// restores it whenever the menu opens, the app resigns active, or the mode ends.
    var keepsScreenAwake: Bool { get }

    /// Builds the mode's game view.
    func makeGameView(context: FreeModeContext) -> UIView

    /// Where the splash's carried element should land in `gameView`, given its starting frame
    /// converted into `gameView` coordinates. Return `nil` to fade the element out with the
    /// rest of the splash.
    func splashLanding(in gameView: UIView, carriedFrame: CGRect) -> FreeSplashLanding?

    /// Called when this mode becomes active and ready for play (after the splash finishes on
    /// cold launch, or right after switching modes). The host plays the game hint alongside this.
    func begin()

    /// Called when the active mode should pause live timers, sensors, or simulation because the
    /// series menu opened or the app resigned active. Always paired with `resume()` if the same
    /// mode returns to foreground play.
    func pause()

    /// Called when a paused mode resumes active play (once both the series menu is closed and
    /// the app is active).
    func resume()

    /// Called when the host switches away from this mode.
    func end()

    /// Called immediately when one of this mode's settings changes in the menu.
    func settingDidChange(key: String, context: FreeModeContext)

    /// Called immediately when one of the game's global settings (`FreeGame.settings`)
    /// changes in the menu while this mode is active.
    func globalSettingDidChange(key: String, context: FreeModeContext)

    /// Called on device shake (or via `context.undo()`, VoiceOver, or the menu's fallback Undo
    /// button) when `supportsUndo` and `canUndo` are `true`.
    func undo()
}

public extension FreeGameMode {
    var detail: String? { nil }
    var supportsUndo: Bool { false }
    var canUndo: Bool { supportsUndo }
    var actions: [FreeModeAction] { [] }
    var settings: [FreeSetting] { [] }
    var howToPlay: [String] { [] }
    var deferredSystemGestureEdges: UIRectEdge { [] }
    var keepsScreenAwake: Bool { false }
    func splashLanding(in gameView: UIView, carriedFrame: CGRect) -> FreeSplashLanding? { nil }
    func pause() {}
    func resume() {}
    func end() {}
    func settingDidChange(key: String, context: FreeModeContext) {}
    func globalSettingDidChange(key: String, context: FreeModeContext) {}
    func undo() {}
}

extension FreeGameMode {
    var modeID: String { Self.id }
}

// MARK: - Mode context

/// Context handed to a `FreeGameMode` by the host.
///
/// Gives a mode access to its persisted settings plus optional hooks to open the series
/// menu or trigger undo from on-screen gameplay controls (helpful for younger players
/// alongside two-finger tap and shake to undo).
@MainActor
public final class FreeModeContext {
    /// Reads this mode's persisted setting values, falling back to their declared defaults.
    public let settings: FreeSettingsReader

    /// Reads the game's persisted global setting values (`FreeGame.settings`),
    /// falling back to their declared defaults.
    public let globalSettings: FreeSettingsReader

    /// Scoped device-local persistence for this mode's non-setting state (high scores,
    /// best times, unlocked levels, saved puzzle boards, or piece positions).
    public let storage: FreeStateStore

    /// App-wide device-local persistence shared across all modes (non-setting state).
    public let globalStorage: FreeStateStore

    private let onDeferredEdgesChanged: @MainActor () -> Void
    private let onIdleTimerChanged: @MainActor () -> Void
    private let onOpenMenu: @MainActor () -> Bool
    private let onUndo: @MainActor () -> Bool

    init(settings: FreeSettingsReader,
         globalSettings: FreeSettingsReader,
         storage: FreeStateStore,
         globalStorage: FreeStateStore,
         onDeferredEdgesChanged: @escaping @MainActor () -> Void = {},
         onIdleTimerChanged: @escaping @MainActor () -> Void = {},
         onOpenMenu: @escaping @MainActor () -> Bool = { false },
         onUndo: @escaping @MainActor () -> Bool = { false }) {
        self.settings = settings
        self.globalSettings = globalSettings
        self.storage = storage
        self.globalStorage = globalStorage
        self.onDeferredEdgesChanged = onDeferredEdgesChanged
        self.onIdleTimerChanged = onIdleTimerChanged
        self.onOpenMenu = onOpenMenu
        self.onUndo = onUndo
    }

    /// Tells the host to re-read `deferredSystemGestureEdges` for the current mode.
    public func setNeedsUpdateOfDeferredSystemGestureEdges() {
        onDeferredEdgesChanged()
    }

    /// Tells the host to re-read `keepsScreenAwake` for the current mode (for example when a
    /// timed or breathing session starts or stops).
    public func setNeedsUpdateOfIdleTimer() {
        onIdleTimerChanged()
    }

    /// Opens the series menu sheet. Returns `true` if the menu was presented.
    /// Useful when a game offers a visible menu or pause button for younger players.
    @discardableResult
    public func openMenu() -> Bool {
        onOpenMenu()
    }

    /// Triggers undo for the current mode if `supportsUndo` and `canUndo` are both `true`.
    /// Returns `true` if an undo ran.
    @discardableResult
    public func undo() -> Bool {
        onUndo()
    }
}

// MARK: - Mode actions and confirmation

/// A symbol action shown on the current mode's row in the series menu.
///
/// Symbols are consistent across FreeKit: starting over (new round or clearing the board)
/// uses `arrow.clockwise`. Undo (`arrow.uturn.backward`) is added automatically by the host
/// when Shake to Undo is turned off in system settings.
@MainActor
public struct FreeModeAction {
    public var title: String
    public var confirmation: FreeConfirmation?
    let symbol: String
    let handler: @MainActor () -> Void

    private init(title: String, symbol: String, confirmation: FreeConfirmation?,
                 handler: @escaping @MainActor () -> Void) {
        self.title = title
        self.symbol = symbol
        self.confirmation = confirmation
        self.handler = handler
    }

    /// Starts a new round of the mode. Drawn with `arrow.clockwise`.
    public static func newGame(title: String? = nil, confirmation: FreeConfirmation? = nil,
                               action: @escaping @MainActor () -> Void) -> FreeModeAction {
        FreeModeAction(title: title ?? FreeSeriesCopy.newGame,
                       symbol: "arrow.clockwise",
                       confirmation: confirmation,
                       handler: action)
    }

    /// Clears the board or canvas. Drawn with `arrow.clockwise`.
    public static func clear(title: String? = nil, confirmation: FreeConfirmation? = nil,
                             action: @escaping @MainActor () -> Void) -> FreeModeAction {
        FreeModeAction(title: title ?? FreeSeriesCopy.clearBoard,
                       symbol: "arrow.clockwise",
                       confirmation: confirmation,
                       handler: action)
    }
}

/// The confirmation sheet presented before a destructive or progress-losing action runs.
public struct FreeConfirmation: Sendable {
    public var title: String
    public var message: String?
    public var confirm: String
    public var cancel: String
    public var isDestructive: Bool

    public init(_ title: String, message: String? = nil, confirm: String,
                cancel: String? = nil, isDestructive: Bool = true) {
        self.title = title
        self.message = message
        self.confirm = confirm
        self.cancel = cancel ?? FreeSeriesCopy.cancel
        self.isDestructive = isDestructive
    }
}

// MARK: - Splash

/// The cold-launch splash configuration returned by `FreeGame.makeSplash()`.
///
/// FreeKit lays out the logo and app name on `Free.canvas` (name in `FreeFont.rounded`),
/// holds briefly, and then carries `carriedView` into the restored game mode's landing place
/// while the rest of the splash fades away. Under Reduce Motion, the splash crossfades without
/// movement.
@MainActor
public struct FreeSplash {
    /// Optional logo view centred on `Free.canvas`.
    public var logo: UIView?

    /// Whether FreeKit renders `game.name` beneath `logo` in `FreeFont.rounded(.largeTitle)`.
    /// Defaults to `true`. Set to `false` when `logo` itself is the app's wordmark.
    /// VoiceOver always announces `game.name`.
    public var showsName: Bool

    /// An optional element (typically a subview of `logo`, or `logo` itself) that moves from
    /// its place on the splash to the restored mode's landing frame while the rest of the
    /// splash fades away.
    public var carriedView: UIView?

    public init(logo: UIView? = nil, showsName: Bool = true, carriedView: UIView? = nil) {
        self.logo = logo
        self.showsName = showsName
        self.carriedView = carriedView
    }
}

/// Where the splash's carried element lands inside a mode's game view.
@MainActor
public struct FreeSplashLanding {
    /// Destination frame in the game view's coordinate space.
    public var targetFrame: CGRect

    /// Optional view in the game view that the carried element becomes. Hidden while the
    /// carried element is in flight and revealed when it arrives.
    public weak var targetView: UIView?

    /// Called when the carried element arrives at `targetFrame` (or just before the crossfade
    /// under Reduce Motion). Receives the carried view so the mode can adopt it or reveal its
    /// own game piece.
    public var onArrival: (@MainActor (_ carriedView: UIView) -> Void)?

    /// Lands the carried element at `targetFrame` (in the game view's coordinates).
    public init(frame targetFrame: CGRect, onArrival: (@MainActor (_ carriedView: UIView) -> Void)? = nil) {
        self.targetFrame = targetFrame
        self.targetView = nil
        self.onArrival = onArrival
    }

    /// Lands the carried element directly onto `targetView` inside `gameView`.
    /// FreeKit converts `targetView`'s bounds into `gameView`, hides `targetView` while the
    /// carried element is in flight, and restores it on arrival.
    public init(onto targetView: UIView, in gameView: UIView,
                onArrival: (@MainActor (_ carriedView: UIView) -> Void)? = nil) {
        self.targetFrame = targetView.convert(targetView.bounds, to: gameView)
        self.targetView = targetView
        self.onArrival = onArrival
    }
}
