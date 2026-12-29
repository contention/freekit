import UIKit
import FreeKit

/// Interactive demonstration of `FreeMotion.animate` and `FreeMotion.pop`, honouring Reduce
/// Motion automatically.
@MainActor
final class MotionViewController: UIViewController {
    private let stage = UIView()
    private let pebbleA = UIView()
    private let pebbleB = UIView()
    private let statusLabel = UILabel()
    private var movedRight = false

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Motion"
        view.backgroundColor = Free.background

        stage.backgroundColor = Free.canvas
        stage.freeCorners(FreeRadius.xl)
        stage.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(stage)

        pebbleA.backgroundColor = Free.coral
        pebbleA.freeCorners(28)
        pebbleA.frame = CGRect(x: 0, y: 0, width: 56, height: 56)
        stage.addSubview(pebbleA)

        // Used under Reduce Motion to demonstrate a pure crossfade with zero movement.
        pebbleB.backgroundColor = Free.mint
        pebbleB.freeCorners(28)
        pebbleB.frame = CGRect(x: 0, y: 0, width: 56, height: 56)
        pebbleB.alpha = 0
        stage.addSubview(pebbleB)

        statusLabel.font = .preferredFont(forTextStyle: .subheadline)
        statusLabel.textColor = Free.labelSecondary
        statusLabel.textAlignment = .center
        statusLabel.numberOfLines = 0
        statusLabel.adjustsFontForContentSizeCategory = true
        statusLabel.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(statusLabel)

        let smoothButton = UIButton(configuration: .freePrimary("Smooth spring (animate)"))
        smoothButton.translatesAutoresizingMaskIntoConstraints = false
        smoothButton.addAction(UIAction { [weak self] _ in
            self?.triggerMotion(bouncy: false)
        }, for: .primaryActionTriggered)
        view.addSubview(smoothButton)

        let popButton = UIButton(configuration: .freeSecondary("Playful spring (pop)"))
        popButton.translatesAutoresizingMaskIntoConstraints = false
        popButton.addAction(UIAction { [weak self] _ in
            self?.triggerMotion(bouncy: true)
        }, for: .primaryActionTriggered)
        view.addSubview(popButton)

        let readable = view.readableContentGuide
        NSLayoutConstraint.activate([
            stage.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: FreeSpace.s6),
            stage.leadingAnchor.constraint(equalTo: readable.leadingAnchor),
            stage.trailingAnchor.constraint(equalTo: readable.trailingAnchor),
            stage.heightAnchor.constraint(equalToConstant: 180),

            statusLabel.topAnchor.constraint(equalTo: stage.bottomAnchor, constant: FreeSpace.s5),
            statusLabel.leadingAnchor.constraint(equalTo: readable.leadingAnchor),
            statusLabel.trailingAnchor.constraint(equalTo: readable.trailingAnchor),

            smoothButton.topAnchor.constraint(equalTo: statusLabel.bottomAnchor, constant: FreeSpace.s5),
            smoothButton.leadingAnchor.constraint(equalTo: readable.leadingAnchor),
            smoothButton.trailingAnchor.constraint(equalTo: readable.trailingAnchor),

            popButton.topAnchor.constraint(equalTo: smoothButton.bottomAnchor, constant: FreeSpace.s3),
            popButton.leadingAnchor.constraint(equalTo: readable.leadingAnchor),
            popButton.trailingAnchor.constraint(equalTo: readable.trailingAnchor),
        ])

        updateStatus()
        NotificationCenter.default.addObserver(self, selector: #selector(reduceMotionChanged),
                                               name: UIAccessibility.reduceMotionStatusDidChangeNotification,
                                               object: nil)
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        positionPebbles()
    }

    @objc private func reduceMotionChanged() {
        updateStatus()
        positionPebbles()
    }

    private func updateStatus() {
        if UIAccessibility.isReduceMotionEnabled {
            statusLabel.text = "Reduce Motion is ON: FreeMotion uses a 0.3s crossfade with no movement."
        } else {
            statusLabel.text = "Reduce Motion is OFF: choose smooth (bounce 0) or playful pop (bounce 0.3)."
        }
    }

    private func positionPebbles() {
        guard stage.bounds.width > 0 else { return }
        let left = CGPoint(x: FreeSpace.s8 + 28, y: stage.bounds.midY)
        let right = CGPoint(x: stage.bounds.width - FreeSpace.s8 - 28, y: stage.bounds.midY)

        if UIAccessibility.isReduceMotionEnabled {
            pebbleA.center = left
            pebbleB.center = right
            pebbleA.alpha = movedRight ? 0 : 1
            pebbleB.alpha = movedRight ? 1 : 0
        } else {
            pebbleA.alpha = 1
            pebbleB.alpha = 0
            pebbleA.center = movedRight ? right : left
        }
    }

    private func triggerMotion(bouncy: Bool) {
        movedRight.toggle()
        if bouncy {
            FreeHaptics.pop()
            FreeMotion.pop {
                self.positionPebbles()
            }
        } else {
            FreeHaptics.touch()
            FreeMotion.animate {
                self.positionPebbles()
            }
        }
    }
}
