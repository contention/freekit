import UIKit
import FreeKit

/// Displays continuous corner radii (`FreeRadius`), counter pebbles and the spacing scale (`FreeSpace`).
@MainActor
final class ShapeSpaceViewController: UIViewController {
    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Shape & spacing"
        view.backgroundColor = Free.groupedBackground

        let stack = ShowcaseUI.installScrollableStack(in: view, spacing: FreeSpace.s6, topPadding: FreeSpace.s5)

        // Radii
        stack.addArrangedSubview(ShowcaseUI.makeHeading("Continuous corners (FreeRadius)"))
        let radii: [(String, CGFloat)] = [
            ("sm (8pt)", FreeRadius.sm),
            ("md (12pt)", FreeRadius.md),
            ("lg (20pt)", FreeRadius.lg),
            ("xl (32pt)", FreeRadius.xl),
        ]
        for (name, radius) in radii {
            let card = UIView()
            card.backgroundColor = Free.groupedSurface
            card.freeCorners(radius)
            let label = UILabel()
            label.text = name
            label.font = FreeFont.rounded(.headline)
            label.textColor = Free.label
            label.numberOfLines = 0
            label.adjustsFontForContentSizeCategory = true
            label.translatesAutoresizingMaskIntoConstraints = false
            card.addSubview(label)
            NSLayoutConstraint.activate([
                label.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: FreeSpace.s5),
                label.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -FreeSpace.s5),
                label.topAnchor.constraint(equalTo: card.topAnchor, constant: FreeSpace.s5),
                label.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -FreeSpace.s5),
            ])
            stack.addArrangedSubview(card)
        }

        // Counter pebbles
        stack.addArrangedSubview(ShowcaseUI.makeHeading("Counter pebbles"))
        let pebbleRow = UIStackView()
        pebbleRow.axis = .vertical
        pebbleRow.spacing = FreeSpace.s3
        pebbleRow.addArrangedSubview(makeCounterPebble(label: "Best", value: "128",
                                                       ground: Free.backgroundSecondary,
                                                       labelColor: Free.labelSecondary,
                                                       valueColor: Free.label))
        pebbleRow.addArrangedSubview(makeCounterPebble(label: "New best", value: "144",
                                                       ground: Free.tintSoft,
                                                       labelColor: Free.onTintSoft,
                                                       valueColor: Free.onTintSoft))
        pebbleRow.addArrangedSubview(makeCounterPebble(label: "Combo", value: "3x",
                                                       ground: Free.tint,
                                                       labelColor: Free.onTint,
                                                       valueColor: Free.onTint))
        stack.addArrangedSubview(pebbleRow)

        // Spacing scale
        stack.addArrangedSubview(ShowcaseUI.makeHeading("Spacing rhythm (FreeSpace)"))
        let spaces: [(String, CGFloat)] = [
            ("s1", FreeSpace.s1),
            ("s2", FreeSpace.s2),
            ("s3", FreeSpace.s3),
            ("s4", FreeSpace.s4),
            ("s5", FreeSpace.s5),
            ("s6", FreeSpace.s6),
            ("s8", FreeSpace.s8),
            ("s12", FreeSpace.s12),
        ]
        let spaceCard = UIView()
        spaceCard.backgroundColor = Free.groupedSurface
        spaceCard.freeCorners(FreeRadius.lg)
        let spaceStack = UIStackView()
        spaceStack.axis = .vertical
        spaceStack.spacing = FreeSpace.s3
        spaceStack.translatesAutoresizingMaskIntoConstraints = false
        spaceCard.addSubview(spaceStack)
        NSLayoutConstraint.activate([
            spaceStack.leadingAnchor.constraint(equalTo: spaceCard.leadingAnchor, constant: FreeSpace.s4),
            spaceStack.trailingAnchor.constraint(equalTo: spaceCard.trailingAnchor, constant: -FreeSpace.s4),
            spaceStack.topAnchor.constraint(equalTo: spaceCard.topAnchor, constant: FreeSpace.s4),
            spaceStack.bottomAnchor.constraint(equalTo: spaceCard.bottomAnchor, constant: -FreeSpace.s4),
        ])
        for (name, value) in spaces {
            spaceStack.addArrangedSubview(makeSpaceRow(name: name, value: value))
        }
        stack.addArrangedSubview(spaceCard)
    }

    private func makeCounterPebble(label title: String, value: String, ground: UIColor,
                                   labelColor: UIColor, valueColor: UIColor) -> UIView {
        let pebble = CapsuleView()
        pebble.backgroundColor = ground

        let titleLabel = UILabel()
        titleLabel.text = title
        titleLabel.font = .preferredFont(forTextStyle: .footnote)
        titleLabel.textColor = labelColor
        titleLabel.adjustsFontForContentSizeCategory = true

        let valueLabel = UILabel()
        valueLabel.text = value
        valueLabel.font = FreeFont.rounded(.title3, weight: .medium)
        valueLabel.textColor = valueColor
        valueLabel.adjustsFontForContentSizeCategory = true

        let row = UIStackView(arrangedSubviews: [titleLabel, valueLabel])
        row.axis = .horizontal
        row.spacing = FreeSpace.s3
        row.alignment = .center
        row.translatesAutoresizingMaskIntoConstraints = false
        pebble.addSubview(row)

        NSLayoutConstraint.activate([
            pebble.heightAnchor.constraint(greaterThanOrEqualToConstant: 44),
            row.leadingAnchor.constraint(equalTo: pebble.leadingAnchor, constant: FreeSpace.s5),
            row.trailingAnchor.constraint(equalTo: pebble.trailingAnchor, constant: -FreeSpace.s5),
            row.topAnchor.constraint(equalTo: pebble.topAnchor, constant: FreeSpace.s2),
            row.bottomAnchor.constraint(equalTo: pebble.bottomAnchor, constant: -FreeSpace.s2),
        ])
        return pebble
    }

    private func makeSpaceRow(name: String, value: CGFloat) -> UIView {
        let row = UIStackView()
        row.axis = .horizontal
        row.spacing = FreeSpace.s3
        row.alignment = .center

        let label = UILabel()
        label.text = "\(name) (\(Int(value))pt)"
        label.font = .preferredFont(forTextStyle: .subheadline)
        label.textColor = Free.label
        label.adjustsFontForContentSizeCategory = true
        label.setContentHuggingPriority(.required, for: .horizontal)

        let bar = UIView()
        bar.backgroundColor = Free.tint
        bar.freeCorners(FreeRadius.sm / 2)
        bar.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            bar.widthAnchor.constraint(equalToConstant: value * 3),
            bar.heightAnchor.constraint(equalToConstant: 12),
        ])

        let spacer = UIView()
        row.addArrangedSubview(label)
        row.addArrangedSubview(bar)
        row.addArrangedSubview(spacer)
        return row
    }
}

@MainActor
private final class CapsuleView: UIView {
    override func layoutSubviews() {
        super.layoutSubviews()
        freeCorners(min(bounds.height / 2, FreeRadius.xl))
    }
}
