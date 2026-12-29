import UIKit

// MARK: - Taps

/// A tap with several fingers. FreeKit uses one: a two-finger tap opens the menu.
/// Games can also offer a visible menu button using `context.openMenu()`.
///
/// It recognises alongside the app's own gestures and never cancels their touches, so a drag
/// or a flick under one finger carries on. A tap with more fingers than it asks for fails it,
/// so a three-finger tap never counts as a two-finger one.
///
/// VoiceOver keeps multi-finger taps for itself, so the host also exposes "Open menu" and
/// "Undo" as accessibility custom actions and maps the magic tap to opening the menu.
@MainActor
final class FreeTapGesture: UITapGestureRecognizer, UIGestureRecognizerDelegate {
    private let action: @MainActor () -> Void

    init(fingers: Int, action: @escaping @MainActor () -> Void) {
        self.action = action
        super.init(target: nil, action: nil)
        addTarget(self, action: #selector(recognized))
        numberOfTouchesRequired = fingers
        cancelsTouchesInView = false
        delegate = self
    }

    @objc private func recognized() { action() }

    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
                           shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool {
        true
    }
}

extension UIView {
    /// Calls `action` when `fingers` fingers tap this view. Internal to `FreeGameHost`.
    @MainActor
    @discardableResult
    func addFreeTap(fingers: Int, action: @escaping @MainActor () -> Void) -> FreeTapGesture {
        let gesture = FreeTapGesture(fingers: fingers, action: action)
        addGestureRecognizer(gesture)
        return gesture
    }
}

// MARK: - Hints

/// The hint pebble that teaches the series gestures. Internal to `FreeGameHost`.
@MainActor
final class FreeHintView: UIView {
    /// How long after `playGameHint` the message fades in.
    static let delay: TimeInterval = 3
    /// How long the menu-only hint stays.
    static let duration: TimeInterval = 3
    /// How long the game hint stays when it also teaches undo: two sentences take longer to read.
    static let longDuration: TimeInterval = 4.5

    private let label = UILabel()
    private var sequence: Task<Void, Never>?

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = Free.tintSoft
        alpha = 0
        isUserInteractionEnabled = false
        isAccessibilityElement = false
        accessibilityElementsHidden = true

        label.font = .preferredFont(forTextStyle: .footnote)
        label.adjustsFontForContentSizeCategory = true
        label.textColor = Free.onTintSoft
        label.textAlignment = .center
        label.numberOfLines = 0
        label.translatesAutoresizingMaskIntoConstraints = false
        addSubview(label)

        // The menu teaches itself once it is open.
        NotificationCenter.default.addObserver(self, selector: #selector(menuWillOpen),
                                               name: .freeMenuWillOpen, object: nil)
        NSLayoutConstraint.activate([
            label.topAnchor.constraint(equalTo: topAnchor, constant: FreeSpace.s2),
            label.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -FreeSpace.s2),
            label.leadingAnchor.constraint(equalTo: leadingAnchor, constant: FreeSpace.s4),
            label.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -FreeSpace.s4),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    deinit {
        sequence?.cancel()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        // A capsule while it is one line; continuous corners if large text wraps it.
        freeCorners(min(bounds.height / 2, FreeRadius.lg))
    }

    /// The line that teaches the series gestures when a game begins.
    static func gameMessage(canUndo: Bool) -> String {
        let menu = FreeSeriesCopy.hintMenu
        guard canUndo, FreeShakeToUndo.isAvailable else { return menu }
        return menu + " " + FreeSeriesCopy.hintUndo
    }

    /// Teaches the series gestures as a game begins. Does nothing while VoiceOver is running.
    func playGameHint(canUndo: Bool) {
        stop(animated: false)
        guard !UIAccessibility.isVoiceOverRunning else { return }

        let teachesUndo = canUndo && FreeShakeToUndo.isAvailable
        let message = Self.gameMessage(canUndo: canUndo)
        let holding = teachesUndo ? Self.longDuration : Self.duration

        sequence = Task { @MainActor [weak self] in
            do {
                try await Task.sleep(for: .seconds(Self.delay))
                guard let self, !Task.isCancelled else { return }
                self.label.text = message
                FreeMotion.animate { self.alpha = 1 }
            } catch {
                return
            }

            do {
                try await Task.sleep(for: .seconds(holding))
                guard let self, !Task.isCancelled else { return }
                FreeMotion.animate { self.alpha = 0 }
                self.sequence = nil
            } catch {
                // Stopped.
            }
        }
    }

    @objc private func menuWillOpen() {
        guard sequence != nil else { return }
        stop()
    }

    /// Ends the sequence: call when the gesture is used, or the screen changes.
    func stop(animated: Bool = true) {
        sequence?.cancel()
        sequence = nil
        if animated {
            FreeMotion.animate { self.alpha = 0 }
        } else {
            alpha = 0
        }
    }

    /// A hint view at the bottom centre of `view`, above the safe area.
    static func pinned(to view: UIView) -> FreeHintView {
        let hint = FreeHintView()
        hint.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(hint)
        NSLayoutConstraint.activate([
            hint.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            hint.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -FreeSpace.s6),
            hint.widthAnchor.constraint(lessThanOrEqualToConstant: 300),
            hint.leadingAnchor.constraint(greaterThanOrEqualTo: view.layoutMarginsGuide.leadingAnchor),
            hint.trailingAnchor.constraint(lessThanOrEqualTo: view.layoutMarginsGuide.trailingAnchor),
        ])
        return hint
    }
}

// MARK: - Shake to undo

/// Undo by shaking the device, wired internally by `FreeGameHost`.
@MainActor
final class FreeShakeToUndo: UIView {
    /// Whether a shake undoes. Set from the current mode.
    var isEnabled = true

    /// Whether the person allows shake to undo (Settings > Accessibility > Touch > Shake to
    /// Undo). When false, the host offers undo on the current mode's row in the menu instead.
    static var isAvailable: Bool { UIAccessibility.isShakeToUndoEnabled }

    private let action: @MainActor () -> Void

    init(action: @escaping @MainActor () -> Void) {
        self.action = action
        super.init(frame: .zero)
        isUserInteractionEnabled = false
        isAccessibilityElement = false
        accessibilityElementsHidden = true

        // Presenting something can take first responder away; take it back once the game is
        // in front again.
        let center = NotificationCenter.default
        center.addObserver(self, selector: #selector(listen),
                           name: UIApplication.didBecomeActiveNotification, object: nil)
        center.addObserver(self, selector: #selector(listen), name: .freeMenuDidClose, object: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override var canBecomeFirstResponder: Bool { true }

    override func willMove(toWindow newWindow: UIWindow?) {
        if newWindow == nil && isFirstResponder {
            resignFirstResponder()
        }
        super.willMove(toWindow: newWindow)
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        listen()
    }

    @objc private func listen() {
        guard window != nil, !isFirstResponder, !isCovered else { return }
        becomeFirstResponder()
    }

    override func motionEnded(_ motion: UIEvent.EventSubtype, with event: UIEvent?) {
        guard motion == .motionShake else {
            super.motionEnded(motion, with: event)
            return
        }
        // Not passed on: the shake is ours, so the system's undo alert never appears.
        guard isEnabled, Self.isAvailable, window != nil, !isCovered else { return }
        action()
    }

    /// Whether something is presented over this view, such as the menu.
    private var isCovered: Bool {
        var top = window?.rootViewController
        while let presented = top?.presentedViewController, !presented.isBeingDismissed {
            top = presented
        }
        guard let top else { return false }
        return !isDescendant(of: top.view)
    }
}

extension UIView {
    /// Calls `action` when the device is shaken while this view is on screen.
    @MainActor
    @discardableResult
    func addFreeUndo(action: @escaping @MainActor () -> Void) -> FreeShakeToUndo {
        let undo = FreeShakeToUndo(action: action)
        addSubview(undo)
        return undo
    }
}

// MARK: - Internal layout helpers

extension UIView {
    @MainActor
    func pinToEdges(of container: UIView) {
        translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            leadingAnchor.constraint(equalTo: container.leadingAnchor),
            trailingAnchor.constraint(equalTo: container.trailingAnchor),
            topAnchor.constraint(equalTo: container.topAnchor),
            bottomAnchor.constraint(equalTo: container.bottomAnchor),
        ])
    }
}

extension UICollectionViewListCell {
    /// Reuses an existing custom subview of type `V` inset with standard inset-grouped list cell
    /// padding, clearing any list content configuration and applying `FreeList.cellBackground()`.
    ///
    /// Constraints are pinned directly to `contentView` rather than `contentView.layoutMarginsGuide`,
    /// because UIKit resets a list cell's `contentView` layout margins when `contentConfiguration`
    /// is `nil`.
    @MainActor
    func freeHostedView<V: UIView>(make: () -> V) -> V {
        contentConfiguration = nil
        accessories = []
        backgroundConfiguration = FreeList.cellBackground()
        if let existing = contentView.subviews.first(where: { $0 is V }) as? V {
            return existing
        }
        let hosted = make()
        hosted.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(hosted)

        let defaults = UIListContentConfiguration.cell().directionalLayoutMargins
        let horizontal = defaults.leading > 0 ? defaults.leading : FreeSpace.s5
        let vertical = max(defaults.top, FreeSpace.s3)
        NSLayoutConstraint.activate([
            hosted.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: horizontal),
            hosted.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -horizontal),
            hosted.topAnchor.constraint(equalTo: contentView.topAnchor, constant: vertical),
            hosted.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -vertical),
        ])
        return hosted
    }
}
