import UIKit
import FreeKit

/// A mode exercising all four `FreeSetting` kinds: toggle, choice, stepper and slider.
///
/// Changes made in the menu's settings screen apply live and persist between launches.
@MainActor
final class SettingsMode: FreeGameMode {
    static let id = "settings"

    let title = "Orbit"
    let detail: String? = "Spin the orbit or tap pieces. Customise layout, count and scale in settings."

    let howToPlay: [String] = [
        "Drag anywhere to spin the orbit, tap a piece to pop and recolour it, or tap the canvas to ripple.",
    ]

    let settings: [FreeSetting] = [
        .toggle("Outer ring", key: "ring", default: true),
        .choice("Arrangement", key: "arrangement", options: ["Circle", "Line", "Arc"], default: "Circle"),
        .stepper("Pieces", key: "pebbles", range: 1...9, default: 5),
        .slider("Scale", key: "scale", range: 0.6...1.4, default: 1.0, valueLabel: { value in
            "\(Int((value * 100).rounded()))%"
        }),
    ]

    private var canvasView: OrbitCanvasView?
    private var activeContext: FreeModeContext?

    func makeGameView(context: FreeModeContext) -> UIView {
        activeContext = context
        let view = OrbitCanvasView()
        canvasView = view
        applySettings(from: context, animated: false)
        return view
    }

    func splashLanding(in gameView: UIView, carriedFrame: CGRect) -> FreeSplashLanding? {
        guard let canvasView, let first = canvasView.primaryPebble else { return nil }
        canvasView.layoutIfNeeded()
        return FreeSplashLanding(onto: first, in: gameView)
    }

    func begin() {
        guard let activeContext else { return }
        applySettings(from: activeContext, animated: false)
    }

    func end() {
        canvasView?.stopSpin()
    }

    func settingDidChange(key: String, context: FreeModeContext) {
        activeContext = context
        applySettings(from: context, animated: true)
    }

    private func applySettings(from context: FreeModeContext, animated: Bool) {
        canvasView?.configure(
            showsRing: context.settings.bool("ring"),
            arrangement: context.settings.string("arrangement"),
            count: context.settings.int("pebbles"),
            scale: CGFloat(context.settings.double("scale")),
            animated: animated
        )
    }
}

@MainActor
private final class OrbitCanvasView: UIView {
    private static let palette: [UIColor] = [Free.coral, Free.sun, Free.mint, Free.ocean, Free.pieceStrong]

    private let ringView = FreeRingView()
    private var pebbles: [FreePebbleView] = []
    private var colorIndices: [Int] = []
    private var showsRing = true
    private var arrangement = "Circle"
    private var count = 5
    private var scale: CGFloat = 1.0
    private var rotationAngle: CGFloat = 0

    // Interactive spin state
    private var lastPanAngle: CGFloat = 0
    private var lastPanTime: CFTimeInterval = 0
    private var angularVelocity: CGFloat = 0
    private var lastTickStep: Int = 0
    private var displayLink: CADisplayLink?
    private var lastFrameTime: CFTimeInterval = 0

    var primaryPebble: UIView? { pebbles.first }

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = Free.canvas
        ringView.isAccessibilityElement = false
        addSubview(ringView)

        let tap = UITapGestureRecognizer(target: self, action: #selector(handleTap(_:)))
        tap.numberOfTouchesRequired = 1
        addGestureRecognizer(tap)

        let pan = UIPanGestureRecognizer(target: self, action: #selector(handlePan(_:)))
        pan.maximumNumberOfTouches = 1
        addGestureRecognizer(pan)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func willMove(toWindow newWindow: UIWindow?) {
        if newWindow == nil {
            stopSpin()
        }
        super.willMove(toWindow: newWindow)
    }

    func stopSpin() {
        displayLink?.invalidate()
        displayLink = nil
        angularVelocity = 0
    }

    func configure(showsRing: Bool, arrangement: String, count: Int, scale: CGFloat, animated: Bool) {
        self.showsRing = showsRing
        self.arrangement = arrangement
        self.count = count
        self.scale = scale

        var newlyAdded: [FreePebbleView] = []
        let center = CGPoint(x: bounds.midX, y: bounds.midY)
        let diameter = 38 * scale

        while pebbles.count < count {
            let colorIndex = pebbles.count % Self.palette.count
            let pebble = FreePebbleView(color: Self.palette[colorIndex])
            pebble.bounds = CGRect(x: 0, y: 0, width: diameter, height: diameter)
            pebble.center = center
            if animated && bounds.width > 0 {
                pebble.alpha = 0
                pebble.transform = CGAffineTransform(scaleX: 0.25, y: 0.25)
            }
            pebble.isAccessibilityElement = true
            pebble.accessibilityTraits = .button
            pebble.accessibilityLabel = "Piece \(pebbles.count + 1)"
            pebble.accessibilityHint = "Tap to bounce and change colour"
            addSubview(pebble)
            pebbles.append(pebble)
            colorIndices.append(colorIndex)
            newlyAdded.append(pebble)
        }
        while pebbles.count > count {
            pebbles.removeLast().removeFromSuperview()
            colorIndices.removeLast()
        }

        if animated {
            FreeMotion.pop {
                for pebble in newlyAdded {
                    pebble.alpha = 1
                    pebble.transform = .identity
                }
                self.layoutElements()
            }
        } else {
            layoutElements()
        }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        layoutElements()
    }

    private func layoutElements() {
        guard bounds.width > 0, bounds.height > 0 else { return }
        let center = CGPoint(x: bounds.midX, y: bounds.midY)
        let orbit = min(bounds.width, bounds.height) * 0.28 * scale
        let diameter = 38 * scale

        ringView.alpha = showsRing ? 1 : 0
        ringView.frame = CGRect(x: center.x - orbit, y: center.y - orbit,
                                width: orbit * 2, height: orbit * 2)

        let cosR = cos(rotationAngle)
        let sinR = sin(rotationAngle)

        for (index, pebble) in pebbles.enumerated() {
            let offset: CGPoint
            if count == 1 {
                offset = .zero
            } else {
                switch arrangement {
                case "Line":
                    let span = min(bounds.width - FreeSpace.s8 * 2, orbit * 2.2)
                    let t = CGFloat(index) / CGFloat(max(1, count - 1)) - 0.5
                    let x = t * span
                    offset = CGPoint(x: x * cosR, y: x * sinR)
                case "Arc":
                    let t = CGFloat(index) / CGFloat(max(1, count - 1))
                    let angle = -.pi * 0.85 + t * (.pi * 0.7) + rotationAngle
                    offset = CGPoint(x: cos(angle) * orbit,
                                     y: sin(angle) * orbit + orbit * 0.25)
                default: // Circle
                    let angle = -.pi / 2 + CGFloat(index) * (2 * .pi / CGFloat(count)) + rotationAngle
                    offset = CGPoint(x: cos(angle) * orbit,
                                     y: sin(angle) * orbit)
                }
            }
            let target = CGPoint(x: center.x + offset.x, y: center.y + offset.y)
            pebble.bounds = CGRect(x: 0, y: 0, width: diameter, height: diameter)
            pebble.center = target
        }
    }

    // MARK: - Touch interactions

    @objc private func handleTap(_ gesture: UITapGestureRecognizer) {
        let point = gesture.location(in: self)
        let hitRadius = max(19 * scale + 10, 30)

        let hit = pebbles.enumerated().min {
            hypot($0.element.center.x - point.x, $0.element.center.y - point.y)
                < hypot($1.element.center.x - point.x, $1.element.center.y - point.y)
        }

        if let hit, hypot(hit.element.center.x - point.x, hit.element.center.y - point.y) <= hitRadius {
            popPebble(at: hit.offset)
        } else {
            rippleAllPebbles()
        }
    }

    private func popPebble(at index: Int) {
        guard index < pebbles.count, index < colorIndices.count else { return }
        let pebble = pebbles[index]
        colorIndices[index] = (colorIndices[index] + 1) % Self.palette.count
        let nextColor = Self.palette[colorIndices[index]]

        FreeHaptics.pop()
        if UIAccessibility.isReduceMotionEnabled {
            FreeMotion.animate {
                pebble.backgroundColor = nextColor
            }
        } else {
            pebble.transform = CGAffineTransform(scaleX: 1.28, y: 1.28)
            FreeMotion.pop {
                pebble.backgroundColor = nextColor
                pebble.transform = .identity
            }
        }
    }

    private func rippleAllPebbles() {
        FreeHaptics.touch()
        guard !UIAccessibility.isReduceMotionEnabled else { return }
        for (index, pebble) in pebbles.enumerated() {
            let delay = TimeInterval(index) * 0.045
            UIView.animate(withDuration: 0.14, delay: delay, options: [.curveEaseOut]) {
                pebble.transform = CGAffineTransform(scaleX: 1.2, y: 1.2)
            } completion: { _ in
                FreeMotion.pop {
                    pebble.transform = .identity
                }
            }
        }
    }

    @objc private func handlePan(_ gesture: UIPanGestureRecognizer) {
        let center = CGPoint(x: bounds.midX, y: bounds.midY)
        let point = gesture.location(in: self)
        let angle = atan2(point.y - center.y, point.x - center.x)
        let now = CACurrentMediaTime()

        switch gesture.state {
        case .began:
            stopSpin()
            FreeHaptics.prepare()
            lastPanAngle = angle
            lastPanTime = now
            lastTickStep = tickStep(for: rotationAngle)

        case .changed:
            let delta = Self.normalizedAngleDelta(angle - lastPanAngle)
            let dt = max(now - lastPanTime, 1.0 / 240.0)
            let instantaneousVelocity = delta / CGFloat(dt)
            angularVelocity = angularVelocity * 0.55 + instantaneousVelocity * 0.45
            lastPanAngle = angle
            lastPanTime = now

            rotationAngle += delta
            layoutElements()

            let step = tickStep(for: rotationAngle)
            if step != lastTickStep {
                lastTickStep = step
                FreeHaptics.tick()
            }

        case .ended, .cancelled:
            guard !UIAccessibility.isReduceMotionEnabled, abs(angularVelocity) > 0.35 else {
                angularVelocity = 0
                return
            }
            angularVelocity = min(max(angularVelocity, -14), 14)
            startSpinCoast()

        default:
            break
        }
    }

    private func startSpinCoast() {
        displayLink?.invalidate()
        lastFrameTime = CACurrentMediaTime()
        let link = CADisplayLink(target: self, selector: #selector(stepSpinCoast(_:)))
        link.add(to: .main, forMode: .common)
        displayLink = link
    }

    @objc private func stepSpinCoast(_ link: CADisplayLink) {
        let now = CACurrentMediaTime()
        let dt = min(max(now - lastFrameTime, 0), 0.05)
        lastFrameTime = now

        rotationAngle += angularVelocity * CGFloat(dt)
        layoutElements()

        // Smooth exponential damping
        angularVelocity *= CGFloat(pow(0.12, dt))
        if abs(angularVelocity) < 0.08 {
            stopSpin()
        }
    }

    private func tickStep(for angle: CGFloat) -> Int {
        Int((angle / (.pi / 6)).rounded(.down))
    }

    private static func normalizedAngleDelta(_ delta: CGFloat) -> CGFloat {
        var d = delta
        while d > .pi { d -= 2 * .pi }
        while d < -.pi { d += 2 * .pi }
        return d
    }
}
