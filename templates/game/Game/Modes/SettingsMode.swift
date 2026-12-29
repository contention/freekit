import UIKit
import FreeKit

/// A mode exercising all four `FreeSetting` kinds: toggle, choice, stepper and slider.
///
/// Changes made in the menu's settings screen apply live and persist between launches.
@MainActor
final class SettingsMode: FreeGameMode {
    static let id = "settings"

    let title = "Orbit"
    let detail: String? = "Pieces shaped by toggle, choice, stepper and slider settings."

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
    private let ringView = FreeRingView()
    private var pebbles: [FreePebbleView] = []
    private var showsRing = true
    private var arrangement = "Circle"
    private var count = 5
    private var scale: CGFloat = 1.0

    var primaryPebble: UIView? { pebbles.first }

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = Free.canvas
        ringView.isAccessibilityElement = false
        addSubview(ringView)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    func configure(showsRing: Bool, arrangement: String, count: Int, scale: CGFloat, animated: Bool) {
        self.showsRing = showsRing
        self.arrangement = arrangement
        self.count = count
        self.scale = scale

        let palette = [Free.coral, Free.sun, Free.mint, Free.ocean, Free.pieceStrong]
        while pebbles.count < count {
            let color = palette[pebbles.count % palette.count]
            let pebble = FreePebbleView(color: color)
            pebble.isAccessibilityElement = true
            pebble.accessibilityLabel = "Piece \(pebbles.count + 1)"
            addSubview(pebble)
            pebbles.append(pebble)
        }
        while pebbles.count > count {
            pebbles.removeLast().removeFromSuperview()
        }

        if animated {
            FreeMotion.pop { self.layoutElements() }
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

        for (index, pebble) in pebbles.enumerated() {
            let point: CGPoint
            if count == 1 {
                point = center
            } else {
                switch arrangement {
                case "Line":
                    let span = min(bounds.width - FreeSpace.s8 * 2, orbit * 2.2)
                    let t = CGFloat(index) / CGFloat(max(1, count - 1)) - 0.5
                    point = CGPoint(x: center.x + t * span, y: center.y)
                case "Arc":
                    let t = CGFloat(index) / CGFloat(max(1, count - 1))
                    let angle = -.pi * 0.85 + t * (.pi * 0.7)
                    point = CGPoint(x: center.x + cos(angle) * orbit,
                                    y: center.y + sin(angle) * orbit + orbit * 0.25)
                default: // Circle
                    let angle = -.pi / 2 + CGFloat(index) * (2 * .pi / CGFloat(count))
                    point = CGPoint(x: center.x + cos(angle) * orbit,
                                    y: center.y + sin(angle) * orbit)
                }
            }
            pebble.frame = CGRect(x: point.x - diameter / 2, y: point.y - diameter / 2,
                                  width: diameter, height: diameter)
        }
    }
}
