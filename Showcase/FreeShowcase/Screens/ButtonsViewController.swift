import UIKit
import FreeKit

/// Displays the three capsule button presets in enabled and disabled states.
@MainActor
final class ButtonsViewController: UIViewController {
    private let statusLabel = ShowcaseUI.makeNote("Tap any enabled button.", alignment: .center)

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Buttons"
        view.backgroundColor = Free.background

        let stack = ShowcaseUI.installScrollableStack(in: view, spacing: FreeSpace.s4, topPadding: FreeSpace.s6)

        stack.addArrangedSubview(ShowcaseUI.makeHeading("Enabled"))
        stack.addArrangedSubview(makeButton(.freePrimary("Primary action"), name: "Primary"))
        stack.addArrangedSubview(makeButton(.freeSecondary("Secondary action"), name: "Secondary"))
        stack.addArrangedSubview(makeButton(.freePlain("Plain action"), name: "Plain"))
        stack.addArrangedSubview(statusLabel)

        stack.addArrangedSubview(ShowcaseUI.makeHeading("Disabled"))
        stack.addArrangedSubview(makeButton(.freePrimary("Primary disabled"), name: nil, enabled: false))
        stack.addArrangedSubview(makeButton(.freeSecondary("Secondary disabled"), name: nil, enabled: false))
        stack.addArrangedSubview(makeButton(.freePlain("Plain disabled"), name: nil, enabled: false))
    }

    private func makeButton(_ config: UIButton.Configuration, name: String?, enabled: Bool = true) -> UIButton {
        let button = UIButton(configuration: config)
        button.isEnabled = enabled
        if let name {
            button.addAction(UIAction { [weak self] _ in
                FreeHaptics.touch()
                self?.statusLabel.text = "\(name) tapped."
            }, for: .primaryActionTriggered)
        }
        return button
    }
}
