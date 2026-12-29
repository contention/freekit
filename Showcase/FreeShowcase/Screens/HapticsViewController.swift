import UIKit
import FreeKit

/// Interactive haptic tester: individual triggers (`touch`, `snap`, `pop`, `tick`, `celebrate`,
/// `warning`) plus a draggable piece on `Free.canvas` that snaps onto targets.
@MainActor
final class HapticsViewController: UIViewController {
    private let stage = HapticSnapStageView()

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Haptics"
        view.backgroundColor = Free.background

        let stack = ShowcaseUI.installScrollableStack(in: view, spacing: FreeSpace.s4, topPadding: FreeSpace.s5)

        let buttonsRow = UIStackView()
        buttonsRow.axis = .vertical
        buttonsRow.spacing = FreeSpace.s3

        let triggers: [(String, @MainActor () -> Void)] = [
            ("FreeHaptics.touch()", { FreeHaptics.touch() }),
            ("FreeHaptics.snap()", { FreeHaptics.snap() }),
            ("FreeHaptics.pop()", { FreeHaptics.pop() }),
            ("FreeHaptics.tick()", { FreeHaptics.tick() }),
            ("FreeHaptics.celebrate()", { FreeHaptics.celebrate() }),
            ("FreeHaptics.warning()", { FreeHaptics.warning() }),
        ]

        for (title, action) in triggers {
            let button = UIButton(configuration: .freeSecondary(title))
            button.addAction(UIAction { _ in action() }, for: .primaryActionTriggered)
            buttonsRow.addArrangedSubview(button)
        }

        let stageHeading = ShowcaseUI.makeHeading("Drag and snap")
        let note = ShowcaseUI.makeNote(
            "Drag the piece over the three wells. Calls prepare() on drag start, snap() as it locks onto a well, and touch() when released."
        )

        stage.translatesAutoresizingMaskIntoConstraints = false
        stage.heightAnchor.constraint(equalToConstant: 220).isActive = true

        stack.addArrangedSubview(buttonsRow)
        stack.addArrangedSubview(stageHeading)
        stack.addArrangedSubview(note)
        stack.addArrangedSubview(stage)
    }
}

@MainActor
private final class HapticSnapStageView: UIView {
    private let piece = AdjustablePebbleView()
    private var wells: [UIView] = []
    private var snappedIndex: Int? = 1
    private var isDragging = false

    private let pieceSize: CGFloat = 52
    private let wellSize: CGFloat = 60
    private let snapRadius: CGFloat = 44

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = Free.canvas
        freeCorners(FreeRadius.xl)

        let wellColors = [Free.sun, Free.mint, Free.ocean]
        for index in 0..<3 {
            let well = UIView()
            well.backgroundColor = wellColors[index]
            well.alpha = 0.35
            well.freeCorners(wellSize / 2)
            well.isAccessibilityElement = false
            well.tag = index
            addSubview(well)
            wells.append(well)
        }

        piece.backgroundColor = Free.coral
        piece.freeCorners(pieceSize / 2)
        piece.frame = CGRect(x: 0, y: 0, width: pieceSize, height: pieceSize)
        piece.isAccessibilityElement = true
        piece.accessibilityLabel = "Draggable piece"
        piece.accessibilityTraits = .adjustable
        piece.onAdjust = { [weak self] delta in
            self?.stepWell(by: delta)
        }
        addSubview(piece)
        updateAccessibilityValue()

        let pan = UIPanGestureRecognizer(target: self, action: #selector(handlePan(_:)))
        piece.addGestureRecognizer(pan)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard bounds.width > 0 else { return }
        let positions = wellCenters()
        for (well, center) in zip(wells, positions) {
            well.frame = CGRect(x: center.x - wellSize / 2, y: center.y - wellSize / 2,
                                width: wellSize, height: wellSize)
        }
        if !isDragging, let index = snappedIndex, index < positions.count {
            piece.center = positions[index]
        }
    }

    private func wellCenters() -> [CGPoint] {
        [
            CGPoint(x: bounds.width * 0.22, y: bounds.midY),
            CGPoint(x: bounds.width * 0.50, y: bounds.midY),
            CGPoint(x: bounds.width * 0.78, y: bounds.midY),
        ]
    }

    private func stepWell(by delta: Int) {
        let current = snappedIndex ?? 1
        let next = min(max(current + delta, 0), wells.count - 1)
        guard next != current else { return }
        snappedIndex = next
        updateAccessibilityValue()
        FreeHaptics.snap()
        let target = wellCenters()[next]
        FreeMotion.pop { self.piece.center = target }
    }

    private func updateAccessibilityValue() {
        if let index = snappedIndex {
            piece.accessibilityValue = "Well \(index + 1) of \(wells.count)"
        } else {
            piece.accessibilityValue = nil
        }
    }

    @objc private func handlePan(_ gesture: UIPanGestureRecognizer) {
        let point = gesture.location(in: self)
        let centers = wellCenters()

        switch gesture.state {
        case .began:
            isDragging = true
            FreeHaptics.prepare()
            setLifted(true)
        case .changed:
            if let hit = centers.enumerated().first(where: { hypot($0.element.x - point.x, $0.element.y - point.y) <= snapRadius }) {
                if snappedIndex != hit.offset {
                    snappedIndex = hit.offset
                    FreeHaptics.snap()
                }
                piece.center = hit.element
            } else {
                snappedIndex = nil
                let half = pieceSize / 2 + FreeSpace.s2
                piece.center = CGPoint(
                    x: min(max(point.x, half), bounds.width - half),
                    y: min(max(point.y, half), bounds.height - half)
                )
            }
        case .ended, .cancelled:
            isDragging = false
            setLifted(false)
            let nearest = centers.enumerated().min {
                hypot($0.element.x - piece.center.x, $0.element.y - piece.center.y)
                    < hypot($1.element.x - piece.center.x, $1.element.y - piece.center.y)
            }
            if let nearest {
                snappedIndex = nearest.offset
                updateAccessibilityValue()
                FreeHaptics.touch()
                FreeMotion.pop { self.piece.center = nearest.element }
            }
        default:
            break
        }
    }

    private func setLifted(_ lifted: Bool) {
        let isDark = traitCollection.userInterfaceStyle == .dark
        let shadowColor = (isDark ? Free.background : Free.midnight).resolvedColor(with: traitCollection)
        FreeMotion.animate {
            self.piece.layer.shadowColor = shadowColor.cgColor
            self.piece.layer.shadowOpacity = lifted ? (isDark ? 0.45 : 0.16) : 0
            self.piece.layer.shadowRadius = lifted ? 12 : 0
            self.piece.layer.shadowOffset = lifted ? CGSize(width: 0, height: 8) : .zero
        }
    }
}

@MainActor
private final class AdjustablePebbleView: UIView {
    var onAdjust: ((Int) -> Void)?

    override func accessibilityIncrement() {
        onAdjust?(1)
    }

    override func accessibilityDecrement() {
        onAdjust?(-1)
    }
}
