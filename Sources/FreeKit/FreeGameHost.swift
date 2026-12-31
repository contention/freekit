import UIKit

// MARK: - Game host entry point

/// Launches and hosts a `FreeGame`.
///
/// An app calls `FreeGameHost.launch(MyGame(), in: windowScene)` once in its scene delegate.
/// FreeKit creates the window, applies `FreeAppearance`, migrates any legacy `StillKit.*`
/// settings, runs the cold-launch splash, hosts each game mode on `Free.canvas`, and manages
/// the series menu, settings screens, persistence, gestures, shake to undo, hints and VoiceOver.
@MainActor
public enum FreeGameHost {
    /// Creates the window, applies `FreeAppearance`, installs the game host as its root
    /// view controller, and makes the window key and visible.
    @discardableResult
    public static func launch(_ game: any FreeGame, in windowScene: UIWindowScene) -> UIWindow {
        let window = UIWindow(windowScene: windowScene)
        FreeAppearance.apply(to: window)
        window.rootViewController = makeViewController(for: game)
        window.makeKeyAndVisible()
        return window
    }

    /// Builds the game host view controller for embedding (for example, launching a sample
    /// game from a catalogue). Apps should call `launch(_:in:)` from their scene delegate.
    public static func makeViewController(for game: any FreeGame) -> UIViewController {
        FreeGameHostViewController(game: game, store: FreeSettingsStore())
    }
}

// MARK: - Splash timings (internal)

enum FreeSplashTiming {
    /// Splash logo and name fade-in duration (normal motion).
    static let fadeIn: TimeInterval = 0.4
    /// Splash fade-in and crossfade duration under Reduce Motion.
    static let reduceMotionFade: TimeInterval = 0.3
    /// Brief pause showing the app name and logo before carrying into the game.
    static let hold: TimeInterval = 1.2
    /// Backdrop and non-carried splash elements fade-out duration during carry.
    static let backdropFadeOut: TimeInterval = 0.4
    /// Spring duration for the carried element gliding to its landing frame.
    static let carrySpring: TimeInterval = 0.6
}

// MARK: - Debug view-tree auditor (internal)

enum FreeGameViewAuditor {
    /// Inspects a mode's view tree for full navigation chrome that conflicts with the host
    /// (`UINavigationBar` or `UITabBar`). Gameplay controls (`UIButton`, `UIVisualEffectView`,
    /// HUDs) and per-stage `overrideUserInterfaceStyle` locks are permitted.
    @MainActor
    static func audit(viewTree root: UIView, modeID: String) -> [String] {
        var violations: [String] = []

        func walk(_ view: UIView) {
            if view is UINavigationBar {
                violations.append("FreeKit [\(modeID)]: mode view tree must not contain UINavigationBar.")
            }
            if view is UITabBar {
                violations.append("FreeKit [\(modeID)]: mode view tree must not contain UITabBar.")
            }
            for subview in view.subviews {
                walk(subview)
            }
        }

        walk(root)
        return violations
    }

    @MainActor
    static func assertClean(viewTree root: UIView, modeID: String) {
        #if DEBUG
        let violations = audit(viewTree: root, modeID: modeID)
        if !violations.isEmpty {
            assertionFailure(violations.joined(separator: "\n"))
        }
        #endif
    }
}

// MARK: - Host view controller (internal)

@MainActor
final class FreeGameHostViewController: UIViewController {
    private let game: any FreeGame
    private let store: FreeSettingsStore
    private let modes: [any FreeGameMode]

    private(set) var currentMode: (any FreeGameMode)?
    private var currentGameView: UIView?
    private var modeContexts: [String: FreeModeContext] = [:]
    private lazy var globalSettingsReader = FreeSettingsReader(scope: .global, settings: game.settings, store: store)
    private lazy var globalStateStore = FreeStateStore(scope: .global, defaults: store.defaults)

    private let gameContainer = FreeGameContainerView()
    private lazy var hintView = FreeHintView.pinned(to: view)
    private var undoView: FreeShakeToUndo?

    // Lifecycle & idle-timer state
    private var lifecycleObservers: [NSObjectProtocol] = []
    private var isHostVisible = false
    private var isAppActive = true
    private var isMenuPresented = false
    private(set) var isModePaused = false
    private(set) var appliedIdleTimerDisabled = false

    // Cold-launch splash state
    private var hasPlayedSplash = false
    private var isPlayingSplash = false
    private var splashTask: Task<Void, Never>?
    private var splashBackdrop: UIView?
    private var splashContentView: UIView?
    private var splashCarryOverlay: UIView?
    private var splashData: FreeSplash?

    init(game: any FreeGame, store: FreeSettingsStore) {
        self.game = game
        self.store = store
        self.modes = game.modes
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    deinit {
        splashTask?.cancel()
        for observer in lifecycleObservers {
            NotificationCenter.default.removeObserver(observer)
        }
        if appliedIdleTimerDisabled {
            Task { @MainActor in
                UIApplication.shared.isIdleTimerDisabled = false
            }
        }
    }

    override var prefersStatusBarHidden: Bool {
        game.prefersStatusBarHidden
    }

    override var preferredScreenEdgesDeferringSystemGestures: UIRectEdge {
        currentMode?.deferredSystemGestureEdges ?? []
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = Free.canvas

        // Automatically migrate any saved StillKit.* keys, then run any custom app migration.
        store.migrateFromStillKit(modes: modes)
        game.migrateStorage(using: FreeStorageMigration(store: store))

        // Full-screen container for the active mode's view.
        gameContainer.backgroundColor = Free.canvas
        gameContainer.onMagicTap = { [weak self] in self?.openMenu() ?? false }
        view.addSubview(gameContainer)
        gameContainer.pinToEdges(of: view)

        // Two-finger tap opens the series menu.
        view.addFreeTap(fingers: 2) { [weak self] in
            self?.openMenu()
        }

        // Shake to undo calls the active mode when it supports undo and has something to undo.
        undoView = view.addFreeUndo { [weak self] in
            self?.performUndo()
        }

        // Ensure hint sits above the game container.
        _ = hintView

        // Restore the previously selected mode, or fall back to the first mode.
        if let restored = restoredMode() {
            mountMode(restored)
        }

        // Prepare the cold-launch splash over the mounted game view.
        installSplash()

        // Drive automatic pause/resume and idle-timer restoration for the active mode.
        installLifecycleObservers()
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        isHostVisible = true
        syncIdleTimer()
        guard !hasPlayedSplash else { return }
        hasPlayedSplash = true
        playSplash()
    }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        isHostVisible = false
        syncIdleTimer()
        if isMovingFromParent || isBeingDismissed {
            splashTask?.cancel()
            splashTask = nil
            splashCarryOverlay?.removeFromSuperview()
            splashCarryOverlay = nil
            hintView.stop(animated: false)
            isModePaused = false
            currentMode?.end()
        }
    }

    private func installLifecycleObservers() {
        let center = NotificationCenter.default
        lifecycleObservers = [
            center.addObserver(forName: UIApplication.willResignActiveNotification, object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor in self?.handleAppWillResignActive() }
            },
            center.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor in self?.handleAppDidBecomeActive() }
            },
            center.addObserver(forName: .freeMenuWillOpen, object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor in self?.handleMenuWillOpen() }
            },
            center.addObserver(forName: .freeMenuDidClose, object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor in self?.handleMenuDidClose() }
            },
        ]
    }

    func handleAppWillResignActive() {
        isAppActive = false
        syncModePauseState()
        syncIdleTimer()
    }

    func handleAppDidBecomeActive() {
        isAppActive = true
        syncModePauseState()
        syncIdleTimer()
    }

    func handleMenuWillOpen() {
        isMenuPresented = true
        syncModePauseState()
        syncIdleTimer()
    }

    func handleMenuDidClose() {
        isMenuPresented = false
        syncModePauseState()
        syncIdleTimer()
    }

    private func syncModePauseState() {
        guard !isPlayingSplash, let mode = currentMode else { return }
        let shouldPause = !isAppActive || isMenuPresented
        if shouldPause && !isModePaused {
            isModePaused = true
            mode.pause()
        } else if !shouldPause && isModePaused {
            isModePaused = false
            mode.resume()
        }
    }

    func syncIdleTimer() {
        let shouldKeepAwake = isHostVisible
            && !isPlayingSplash
            && isAppActive
            && !isMenuPresented
            && (currentMode?.keepsScreenAwake ?? false)
        if shouldKeepAwake != appliedIdleTimerDisabled {
            appliedIdleTimerDisabled = shouldKeepAwake
            UIApplication.shared.isIdleTimerDisabled = shouldKeepAwake
        }
    }

    override func accessibilityPerformMagicTap() -> Bool {
        openMenu()
    }

    // MARK: - Mode lifecycle

    private func restoredMode() -> (any FreeGameMode)? {
        if let savedID = store.selectedModeID,
           let match = modes.first(where: { $0.modeID == savedID }) {
            return match
        }
        return modes.first
    }

    func context(for mode: any FreeGameMode) -> FreeModeContext {
        if let existing = modeContexts[mode.modeID] {
            return existing
        }
        let reader = FreeSettingsReader(modeID: mode.modeID, settings: mode.settings, store: store)
        let stateStore = FreeStateStore(scope: .mode(mode.modeID), defaults: store.defaults)
        let created = FreeModeContext(
            settings: reader,
            globalSettings: globalSettingsReader,
            storage: stateStore,
            globalStorage: globalStateStore,
            onDeferredEdgesChanged: { [weak self] in
                self?.setNeedsUpdateOfScreenEdgesDeferringSystemGestures()
            },
            onIdleTimerChanged: { [weak self] in
                self?.syncIdleTimer()
            },
            onOpenMenu: { [weak self] in
                self?.openMenu() ?? false
            },
            onUndo: { [weak self] in
                self?.performUndo() ?? false
            }
        )
        modeContexts[mode.modeID] = created
        return created
    }

    /// Swaps the active mode immediately behind the dismissing menu sheet so the previous
    /// mode never flashes as the sheet slides away.
    @discardableResult
    func prepareModeSwitch(to nextMode: any FreeGameMode) -> Bool {
        guard currentMode?.modeID != nextMode.modeID else { return false }
        isModePaused = false
        currentMode?.end()
        store.selectedModeID = nextMode.modeID
        mountMode(nextMode)
        nextMode.begin()
        syncIdleTimer()
        return true
    }

    /// Runs once the menu sheet has finished dismissing after a mode switch.
    func completeModeSwitch(to nextMode: any FreeGameMode) {
        hintView.playGameHint(canUndo: nextMode.supportsUndo)
        if let gameView = currentGameView {
            UIAccessibility.post(notification: .screenChanged, argument: gameView)
        }
    }

    private func mountMode(_ mode: any FreeGameMode) {
        let previousView = currentGameView
        let ctx = context(for: mode)
        let nextView = mode.makeGameView(context: ctx)

        gameContainer.addSubview(nextView)
        nextView.pinToEdges(of: gameContainer)

        currentMode = mode
        currentGameView = nextView
        undoView?.isEnabled = mode.supportsUndo
        setNeedsUpdateOfScreenEdgesDeferringSystemGestures()
        updateVoiceOverActions(for: mode, gameView: nextView)

        view.layoutIfNeeded()
        FreeGameViewAuditor.assertClean(viewTree: nextView, modeID: mode.modeID)
        previousView?.removeFromSuperview()
    }

    private func updateVoiceOverActions(for mode: any FreeGameMode, gameView: UIView) {
        var hostActions: [UIAccessibilityCustomAction] = [
            UIAccessibilityCustomAction(name: FreeSeriesCopy.openMenu) { [weak self] _ in
                self?.openMenu() ?? false
            }
        ]
        if mode.supportsUndo {
            hostActions.append(UIAccessibilityCustomAction(name: FreeSeriesCopy.undo) { [weak self] _ in
                self?.performUndo() ?? false
            })
        }

        gameContainer.accessibilityCustomActions = hostActions

        // Preserve any mode-supplied custom actions on the game view itself while appending ours.
        let existing = (gameView.accessibilityCustomActions ?? []).filter { action in
            action.name != FreeSeriesCopy.openMenu && action.name != FreeSeriesCopy.undo
        }
        gameView.accessibilityCustomActions = existing + hostActions

        // If a mode's root game view has no label and no accessible children, make it an element
        // so VoiceOver can focus it and reach the host's actions.
        if !gameView.isAccessibilityElement && !hasAccessibleDescendant(in: gameView) {
            gameView.isAccessibilityElement = true
            if gameView.accessibilityLabel == nil {
                gameView.accessibilityLabel = "\(game.name), \(mode.title)"
            }
        }
    }

    private func hasAccessibleDescendant(in view: UIView) -> Bool {
        for subview in view.subviews {
            if subview.isAccessibilityElement || hasAccessibleDescendant(in: subview) {
                return true
            }
        }
        return false
    }

    @discardableResult
    func performUndo() -> Bool {
        guard !isPlayingSplash, let mode = currentMode, mode.supportsUndo, mode.canUndo else {
            return false
        }
        mode.undo()
        return true
    }

    // MARK: - Cold-launch splash

    private func installSplash() {
        let splash = game.makeSplash()
        self.splashData = splash
        isPlayingSplash = true

        let backdrop = UIView()
        backdrop.backgroundColor = Free.canvas
        backdrop.isAccessibilityElement = true
        backdrop.accessibilityLabel = game.name
        backdrop.accessibilityTraits = .header
        backdrop.accessibilityViewIsModal = true
        view.addSubview(backdrop)
        backdrop.pinToEdges(of: view)

        let contentView = UIView()
        contentView.backgroundColor = .clear
        contentView.alpha = 0
        backdrop.addSubview(contentView)
        contentView.pinToEdges(of: backdrop)

        var nameLabel: UILabel?
        if splash.showsName {
            let label = UILabel()
            label.text = game.name
            label.font = FreeFont.rounded(.largeTitle, weight: .semibold)
            label.textColor = Free.label
            label.textAlignment = .center
            label.numberOfLines = 0
            label.adjustsFontForContentSizeCategory = true
            label.translatesAutoresizingMaskIntoConstraints = false
            contentView.addSubview(label)
            nameLabel = label
        }

        if let logo = splash.logo {
            logo.translatesAutoresizingMaskIntoConstraints = false
            contentView.addSubview(logo)

            // Keep the logo (and its carried element) at the exact screen centre rather than
            // shifting it upward to counterbalance the app name beneath it.
            let centerY = logo.centerYAnchor.constraint(equalTo: contentView.centerYAnchor)
            centerY.priority = .defaultHigh

            NSLayoutConstraint.activate([
                logo.centerXAnchor.constraint(equalTo: contentView.centerXAnchor),
                centerY,
                logo.topAnchor.constraint(greaterThanOrEqualTo: contentView.safeAreaLayoutGuide.topAnchor,
                                          constant: FreeSpace.s4),
                logo.leadingAnchor.constraint(greaterThanOrEqualTo: contentView.layoutMarginsGuide.leadingAnchor,
                                              constant: FreeSpace.s4),
                logo.trailingAnchor.constraint(lessThanOrEqualTo: contentView.layoutMarginsGuide.trailingAnchor,
                                               constant: -FreeSpace.s4),
            ])

            if let nameLabel {
                NSLayoutConstraint.activate([
                    nameLabel.topAnchor.constraint(equalTo: logo.bottomAnchor, constant: FreeSpace.s4),
                    nameLabel.centerXAnchor.constraint(equalTo: contentView.centerXAnchor),
                    nameLabel.leadingAnchor.constraint(greaterThanOrEqualTo: contentView.layoutMarginsGuide.leadingAnchor,
                                                       constant: FreeSpace.s4),
                    nameLabel.trailingAnchor.constraint(lessThanOrEqualTo: contentView.layoutMarginsGuide.trailingAnchor,
                                                        constant: -FreeSpace.s4),
                    nameLabel.bottomAnchor.constraint(lessThanOrEqualTo: contentView.safeAreaLayoutGuide.bottomAnchor,
                                                      constant: -FreeSpace.s4),
                ])
            }
        } else if let nameLabel {
            NSLayoutConstraint.activate([
                nameLabel.centerXAnchor.constraint(equalTo: contentView.centerXAnchor),
                nameLabel.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
                nameLabel.leadingAnchor.constraint(greaterThanOrEqualTo: contentView.layoutMarginsGuide.leadingAnchor,
                                                   constant: FreeSpace.s4),
                nameLabel.trailingAnchor.constraint(lessThanOrEqualTo: contentView.layoutMarginsGuide.trailingAnchor,
                                                    constant: -FreeSpace.s4),
            ])
        }

        self.splashBackdrop = backdrop
        self.splashContentView = contentView
    }

    private func playSplash() {
        guard let backdrop = splashBackdrop, let contentView = splashContentView else {
            finishSplash()
            return
        }

        UIAccessibility.post(notification: .screenChanged, argument: backdrop)

        let fadeIn = UIAccessibility.isReduceMotionEnabled
            ? FreeSplashTiming.reduceMotionFade
            : FreeSplashTiming.fadeIn

        splashTask = Task { @MainActor [weak self, weak contentView] in
            await withCheckedContinuation { continuation in
                UIView.animate(withDuration: fadeIn, delay: 0, options: [.curveEaseInOut], animations: {
                    contentView?.alpha = 1
                }, completion: { _ in
                    continuation.resume()
                })
            }

            do {
                try await Task.sleep(for: .seconds(FreeSplashTiming.hold))
            } catch {
                return
            }

            guard let self, !Task.isCancelled else { return }
            self.splashTask = nil
            self.transitionSplashToGame()
        }
    }

    private func transitionSplashToGame() {
        guard let backdrop = splashBackdrop else {
            finishSplash()
            return
        }

        view.layoutIfNeeded()

        let carriedView = splashData?.carriedView
        let gameView = currentGameView
        let mode = currentMode

        var landing: FreeSplashLanding?
        var startFrameInHost: CGRect = .zero
        var targetFrameInHost: CGRect = .zero

        if let carriedView, let gameView, let mode {
            startFrameInHost = carriedView.convert(carriedView.bounds, to: view)
            let startFrameInGame = carriedView.convert(carriedView.bounds, to: gameView)
            landing = mode.splashLanding(in: gameView, carriedFrame: startFrameInGame)
            if let landing {
                targetFrameInHost = gameView.convert(landing.targetFrame, to: view)
            }
        }

        let canCarry = !UIAccessibility.isReduceMotionEnabled
            && carriedView != nil
            && landing != nil
            && gameView != nil
            && startFrameInHost.width > 0
            && startFrameInHost.height > 0
            && targetFrameInHost.width > 0
            && targetFrameInHost.height > 0

        if canCarry, let carriedView, let landing {
            // Host the carried view inside a constraint-free wrapper on a frame-based overlay so
            // Auto Layout never fights the scale transform or self-sizing constraints from the splash.
            let carryOverlay = UIView(frame: view.bounds)
            let carryWrapper = UIView(frame: startFrameInHost)

            UIView.performWithoutAnimation {
                carryOverlay.autoresizingMask = [.flexibleWidth, .flexibleHeight]
                carryOverlay.isUserInteractionEnabled = false
                carryOverlay.backgroundColor = .clear
                view.addSubview(carryOverlay)

                carryWrapper.isUserInteractionEnabled = false
                carryWrapper.backgroundColor = .clear
                carryOverlay.addSubview(carryWrapper)

                carriedView.removeFromSuperview()
                carriedView.translatesAutoresizingMaskIntoConstraints = false
                carryWrapper.addSubview(carriedView)

                let fallbackWidth = carriedView.widthAnchor.constraint(equalToConstant: startFrameInHost.width)
                fallbackWidth.priority = .defaultHigh
                let fallbackHeight = carriedView.heightAnchor.constraint(equalToConstant: startFrameInHost.height)
                fallbackHeight.priority = .defaultHigh

                NSLayoutConstraint.activate([
                    carriedView.centerXAnchor.constraint(equalTo: carryWrapper.centerXAnchor),
                    carriedView.centerYAnchor.constraint(equalTo: carryWrapper.centerYAnchor),
                    fallbackWidth,
                    fallbackHeight,
                ])

                landing.targetView?.alpha = 0
                carryOverlay.layoutIfNeeded()
            }
            self.splashCarryOverlay = carryOverlay

            let scaleX = targetFrameInHost.width / startFrameInHost.width
            let scaleY = targetFrameInHost.height / startFrameInHost.height

            UIView.animate(withDuration: FreeSplashTiming.backdropFadeOut, delay: 0, options: [.curveEaseOut]) {
                backdrop.alpha = 0
            }

            UIView.animate(springDuration: FreeSplashTiming.carrySpring, bounce: 0, animations: {
                carryWrapper.center = CGPoint(x: targetFrameInHost.midX, y: targetFrameInHost.midY)
                carryWrapper.transform = CGAffineTransform(scaleX: scaleX, y: scaleY)
            }, completion: { [weak self] _ in
                guard let self else { return }
                landing.targetView?.alpha = 1
                landing.onArrival?(carriedView)
                self.cleanUpAndFinishSplash()
            })
        } else {
            // Reduce Motion, or no landing place: plain crossfade with no movement.
            if let carriedView {
                landing?.onArrival?(carriedView)
            }
            FreeMotion.animate({
                backdrop.alpha = 0
            }, completion: { [weak self] _ in
                self?.cleanUpAndFinishSplash()
            })
        }
    }

    private func cleanUpAndFinishSplash() {
        splashCarryOverlay?.removeFromSuperview()
        splashCarryOverlay = nil
        splashBackdrop?.removeFromSuperview()
        splashBackdrop = nil
        splashContentView = nil
        splashData = nil
        finishSplash()
    }

    func finishSplash() {
        isPlayingSplash = false
        isModePaused = false
        guard let mode = currentMode, let gameView = currentGameView else { return }
        FreeGameViewAuditor.assertClean(viewTree: gameView, modeID: mode.modeID)
        mode.begin()
        syncModePauseState()
        syncIdleTimer()
        hintView.playGameHint(canUndo: mode.supportsUndo)
        UIAccessibility.post(notification: .screenChanged, argument: gameView)
    }

    // MARK: - Series menu

    @discardableResult
    func openMenu() -> Bool {
        guard !isPlayingSplash, presentedViewController == nil else { return false }

        if let mode = currentMode, let gameView = currentGameView {
            FreeGameViewAuditor.assertClean(viewTree: gameView, modeID: mode.modeID)
        }

        let menu = buildMenu()
        return menu.present(from: self)
    }

    private func makeModeMenuItem(_ mode: any FreeGameMode, activeID: String?) -> FreeMenu.Item {
        let isSelected = (mode.modeID == activeID)

        var rowActions: [FreeMenu.RowAction] = []
        if isSelected {
            if mode.supportsUndo && mode.canUndo && !FreeShakeToUndo.isAvailable {
                rowActions.append(FreeMenu.RowAction(FreeSeriesCopy.undo, symbol: "arrow.uturn.backward") { [weak self] in
                    _ = self?.performUndo()
                })
            }
            for action in mode.actions {
                rowActions.append(FreeMenu.RowAction(action.title, symbol: action.symbol,
                                                     confirmation: action.confirmation, action: action.handler))
            }
        }

        let settingsBuilder: (@MainActor () -> UIViewController)?
        if mode.settings.isEmpty {
            settingsBuilder = nil
        } else {
            settingsBuilder = { [weak self] in
                guard let self else { return UIViewController() }
                let ctx = self.context(for: mode)
                return FreeModeSettingsViewController(title: mode.title, scope: .mode(mode.modeID),
                                                      settings: mode.settings, store: self.store) { key in
                    mode.settingDidChange(key: key, context: ctx)
                }
            }
        }

        var switched = false
        return FreeMenu.Item.choice(mode.title, detail: mode.detail, isSelected: isSelected,
                                    actions: rowActions, settings: settingsBuilder,
                                    beforeClose: { [weak self] in
            switched = self?.prepareModeSwitch(to: mode) ?? false
        }) { [weak self] in
            if switched {
                self?.completeModeSwitch(to: mode)
            }
        }
    }

    private func buildMenu() -> FreeMenu {
        let activeID = currentMode?.modeID

        // Section 1: Game modes.
        let modeItems = modes.map { makeModeMenuItem($0, activeID: activeID) }

        // Section 2: How to play (mode lines + app lines + series gesture notes).
        var howToPlayItems: [FreeMenu.Item] = []
        if let mode = currentMode {
            howToPlayItems.append(contentsOf: mode.howToPlay.map { .text($0) })
        }
        howToPlayItems.append(contentsOf: game.howToPlay.map { .text($0) })
        howToPlayItems.append(.text(FreeSeriesCopy.gestureMenu))
        if currentMode?.supportsUndo == true {
            let undoNote = FreeShakeToUndo.isAvailable
                ? FreeSeriesCopy.gestureUndoShake
                : FreeSeriesCopy.gestureUndoMenu
            howToPlayItems.append(.text(undoNote))
        }

        // Section 3: Shared series section (fixed order, cannot be removed or reordered).
        let seriesItems: [FreeMenu.Item] = [
            .text(FreeSeriesCopy.seriesPromise),
            .text(FreeSeriesCopy.seriesPrivacy),
            .disabled(FreeSeriesCopy.seriesMoreApps),
        ]

        var sections: [FreeMenu.Section] = [
            FreeMenu.Section(FreeSeriesCopy.modesHeader, items: modeItems),
        ]

        // Optional section: Global game settings (when declared on FreeGame).
        if !game.settings.isEmpty {
            let globalItem = FreeMenu.Item.navigation(FreeSeriesCopy.settings, symbol: "gearshape") { [weak self] in
                guard let self else { return UIViewController() }
                return FreeModeSettingsViewController(title: FreeSeriesCopy.settings, scope: .global,
                                                      settings: self.game.settings, store: self.store) { [weak self] key in
                    self?.notifyGlobalSettingChanged(key: key)
                }
            }
            sections.append(FreeMenu.Section(items: [globalItem]))
        }

        sections.append(contentsOf: [
            FreeMenu.Section(FreeSeriesCopy.howToPlayHeader, items: howToPlayItems),
            FreeMenu.Section(FreeSeriesCopy.seriesSectionTitle, items: seriesItems),
        ])

        let footer = [FreeMenu.version(of: game.name)] + game.credits

        return FreeMenu(title: game.name, logo: game.logo, about: game.about,
                        sections: sections, footer: footer)
    }

    func notifyGlobalSettingChanged(key: String) {
        game.settingDidChange(key: key, settings: globalSettingsReader)
        if let active = currentMode {
            active.globalSettingDidChange(key: key, context: context(for: active))
        }
    }
}

// MARK: - Container view for VoiceOver magic tap

@MainActor
private final class FreeGameContainerView: UIView {
    var onMagicTap: (@MainActor () -> Bool)?

    override func accessibilityPerformMagicTap() -> Bool {
        onMagicTap?() ?? false
    }
}
