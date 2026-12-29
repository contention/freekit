import UIKit
import FreeKit

/// A simple mode with an optional on-screen menu button alongside two-finger tap.
///
/// Drag the piece around the canvas, or tap it to bounce through the five FreeKit colours.
@MainActor
final class PlainMode: FreeGameMode {
    static let id = "plain"

    let title = "Bounce"
    let detail: String? = "Drag or tap the piece, with an optional on-screen menu button."

    private var canvasView: PlainCanvasView?

    func makeGameView(context: FreeModeContext) -> UIView {
        let view = PlainCanvasView(onOpenMenu: {
            context.openMenu()
        })
        canvasView = view
        return view
    }

    func splashLanding(in gameView: UIView, carriedFrame: CGRect) -> FreeSplashLanding? {
        guard let canvasView else { return nil }
        canvasView.layoutIfNeeded()
        return FreeSplashLanding(onto: canvasView.pebble, in: gameView)
    }

    func begin() {
        canvasView?.resetToCenter(animated: false)
    }
}

@MainActor
private final class PlainCanvasView: UIView {
    let pebble = FreePebbleView(color: Free.coral)
    private let pebbleDiameter: CGFloat = 60
    private var colorIndex = 0
    private var hasPositioned = false

    init(onOpenMenu: @escaping @MainActor () -> Void) {
        super.init(frame: .zero)
        backgroundColor = Free.canvas

        pebble.frame = CGRect(x: 0, y: 0, width: pebbleDiameter, height: pebbleDiameter)
        pebble.isAccessibilityElement = true
        pebble.accessibilityLabel = "Play piece"
        pebble.accessibilityHint = "Drag to move or tap to change colour"
        addSubview(pebble)

        let pan = UIPanGestureRecognizer(target: self, action: #selector(handlePan(_:)))
        pebble.addGestureRecognizer(pan)

        let tap = UITapGestureRecognizer(target: self, action: #selector(handleTap))
        pebble.addGestureRecognizer(tap)

        // Optional on-screen menu button (helpful for younger kids alongside two-finger tap).
        var menuConfig = UIButton.Configuration.freeSecondary("Menu")
        menuConfig.buttonSize = .small
        let menuButton = UIButton(configuration: menuConfig)
        menuButton.translatesAutoresizingMaskIntoConstraints = false
        menuButton.addAction(UIAction { _ in
            FreeHaptics.touch()
            onOpenMenu()
        }, for: .primaryActionTriggered)
        addSubview(menuButton)

        NSLayoutConstraint.activate([
            menuButton.topAnchor.constraint(equalTo: safeAreaLayoutGuide.topAnchor, constant: FreeSpace.s3),
            menuButton.trailingAnchor.constraint(equalTo: layoutMarginsGuide.trailingAnchor),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard bounds.width > 0, bounds.height > 0 else { return }
        if !hasPositioned {
            hasPositioned = true
            pebble.center = CGPoint(x: bounds.midX, y: bounds.midY)
        } else {
            pebble.center = clampedPoint(pebble.center)
        }
    }

    func resetToCenter(animated: Bool) {
        guard bounds.width > 0, bounds.height > 0 else { return }
        let target = CGPoint(x: bounds.midX, y: bounds.midY)
        if animated {
            FreeMotion.animate { self.pebble.center = target }
        } else {
            pebble.center = target
        }
    }

    private func clampedPoint(_ point: CGPoint) -> CGPoint {
        let inset = safeAreaInsets
        let half = pebbleDiameter / 2 + FreeSpace.s4
        return CGPoint(
            x: min(max(point.x, inset.left + half), bounds.width - inset.right - half),
            y: min(max(point.y, inset.top + half), bounds.height - inset.bottom - half)
        )
    }

    @objc private func handleTap() {
        colorIndex = (colorIndex + 1) % Free.playPalette.count
        let nextColor = Free.playPalette[colorIndex]
        FreeHaptics.pop()
        pebble.transform = CGAffineTransform(scaleX: 1.18, y: 1.18)
        FreeMotion.pop {
            self.pebble.backgroundColor = nextColor
            self.pebble.transform = .identity
        }
    }

    @objc private func handlePan(_ gesture: UIPanGestureRecognizer) {
        let clamped = clampedPoint(gesture.location(in: self))

        switch gesture.state {
        case .began:
            FreeHaptics.prepare()
            setLifted(true)
        case .changed:
            pebble.center = clamped
        case .ended, .cancelled:
            setLifted(false)
            FreeHaptics.touch()
        default:
            break
        }
    }

    private func setLifted(_ lifted: Bool) {
        let isDark = traitCollection.userInterfaceStyle == .dark
        let shadowColor = (isDark ? Free.background : Free.midnight).resolvedColor(with: traitCollection)
        FreeMotion.animate {
            self.pebble.layer.shadowColor = shadowColor.cgColor
            self.pebble.layer.shadowOpacity = lifted ? (isDark ? 0.45 : 0.16) : 0
            self.pebble.layer.shadowRadius = lifted ? 12 : 0
            self.pebble.layer.shadowOffset = lifted ? CGSize(width: 0, height: 8) : .zero
        }
    }
}
