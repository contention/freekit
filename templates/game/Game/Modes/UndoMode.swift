import UIKit
import FreeKit

/// A mode that supports shake to undo and a clear row action.
///
/// Tap anywhere on the canvas to hop the piece to that spot, leaving colourful dots behind.
/// Shake the device (or use the menu's Undo button when Shake to Undo is off) to step back.
@MainActor
final class UndoMode: FreeGameMode {
    static let id = "undo"

    let title = "Trail"
    let detail: String? = "Tap to drop colourful stepping stones. Shake to undo."
    let supportsUndo = true

    var canUndo: Bool {
        canvasView?.canUndo ?? false
    }

    var actions: [FreeModeAction] {
        guard let canvasView, canvasView.canUndo else { return [] }
        return [
            .clear { [weak self] in
                self?.canvasView?.clearAll()
            }
        ]
    }

    var howToPlay: [String] {
        ["Tap anywhere to place a colourful stepping stone."]
    }

    private var canvasView: TraceCanvasView?

    func makeGameView(context: FreeModeContext) -> UIView {
        let view = TraceCanvasView()
        canvasView = view
        return view
    }

    func splashLanding(in gameView: UIView, carriedFrame: CGRect) -> FreeSplashLanding? {
        guard let canvasView else { return nil }
        canvasView.layoutIfNeeded()
        return FreeSplashLanding(onto: canvasView.activePebble, in: gameView)
    }

    func begin() {
        canvasView?.ensureInitialPosition()
    }

    func undo() {
        canvasView?.undoStep()
    }
}

@MainActor
private final class TraceCanvasView: UIView {
    let activePebble = FreePebbleView(color: Free.coral)
    private let activeSize: CGFloat = 46
    private let stoneSize: CGFloat = 22
    private var history: [CGPoint] = []
    private var stones: [UIView] = []

    var canUndo: Bool { !history.isEmpty }

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = Free.canvas

        activePebble.frame = CGRect(x: 0, y: 0, width: activeSize, height: activeSize)
        activePebble.isAccessibilityElement = true
        activePebble.accessibilityLabel = "Active piece"
        addSubview(activePebble)

        let tap = UITapGestureRecognizer(target: self, action: #selector(handleTap(_:)))
        tap.numberOfTouchesRequired = 1
        addGestureRecognizer(tap)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func layoutSubviews() {
        super.layoutSubviews()
        ensureInitialPosition()
    }

    func ensureInitialPosition() {
        guard history.isEmpty, bounds.width > 0, bounds.height > 0 else { return }
        activePebble.center = defaultPoint()
    }

    private func defaultPoint() -> CGPoint {
        CGPoint(x: bounds.midX, y: bounds.height * 0.35)
    }

    private func clampedPoint(_ point: CGPoint) -> CGPoint {
        let inset = safeAreaInsets
        let half = activeSize / 2 + FreeSpace.s4
        return CGPoint(
            x: min(max(point.x, inset.left + half), bounds.width - inset.right - half),
            y: min(max(point.y, inset.top + half), bounds.height - inset.bottom - half)
        )
    }

    @objc private func handleTap(_ gesture: UITapGestureRecognizer) {
        let point = clampedPoint(gesture.location(in: self))
        let previous = activePebble.center
        history.append(previous)

        let trailColors = [Free.sun, Free.mint, Free.ocean, Free.coral]
        let stone = FreePebbleView(color: trailColors[stones.count % trailColors.count])
        stone.frame = CGRect(x: 0, y: 0, width: stoneSize, height: stoneSize)
        stone.center = previous
        stone.alpha = 0
        stone.isAccessibilityElement = false
        insertSubview(stone, belowSubview: activePebble)
        stones.append(stone)

        FreeHaptics.pop()
        FreeMotion.pop {
            stone.alpha = 1
            self.activePebble.center = point
        }
    }

    func undoStep() {
        guard let previous = history.popLast() else { return }
        let removedStone = stones.popLast()
        FreeHaptics.tick()
        FreeMotion.animate({
            self.activePebble.center = previous
            removedStone?.alpha = 0
        }, completion: { _ in
            removedStone?.removeFromSuperview()
        })
    }

    func clearAll() {
        let toRemove = stones
        stones.removeAll()
        history.removeAll()
        let home = defaultPoint()
        FreeHaptics.touch()
        FreeMotion.animate({
            self.activePebble.center = home
            toRemove.forEach { $0.alpha = 0 }
        }, completion: { _ in
            toRemove.forEach { $0.removeFromSuperview() }
        })
    }
}
