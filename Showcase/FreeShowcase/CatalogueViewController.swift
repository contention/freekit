import UIKit
import FreeKit

/// Root screen of the FreeShowcase app: launches the sample game and lists every
/// visual primitive catalogue screen.
@MainActor
final class CatalogueViewController: UIViewController, UICollectionViewDataSource, UICollectionViewDelegate {
    private enum Section: Int, CaseIterable {
        case game
        case primitives
    }

    private struct Entry {
        let title: String
        let detail: String
        let symbol: String
        let makeDestination: @MainActor () -> UIViewController
    }

    private lazy var entries: [Entry] = [
        Entry(title: "Colours & contrast",
              detail: "Core five-colour play palette, Free roles and live WCAG contrast ratios.",
              symbol: "paintpalette",
              makeDestination: { ColoursViewController() }),
        Entry(title: "Typography",
              detail: "SF Pro Rounded display styles, numerals and Dynamic Type.",
              symbol: "textformat",
              makeDestination: { TypographyViewController() }),
        Entry(title: "Buttons",
              detail: "Primary, secondary and plain capsules, enabled and disabled.",
              symbol: "capsule",
              makeDestination: { ButtonsViewController() }),
        Entry(title: "Shape & spacing",
              detail: "Continuous corners, counter pebbles and the 8pt rhythm.",
              symbol: "square.on.circle",
              makeDestination: { ShapeSpaceViewController() }),
        Entry(title: "Lists",
              detail: "Inset-grouped lists, system controls and destructive actions.",
              symbol: "list.bullet.rectangle",
              makeDestination: { ListsViewController() }),
        Entry(title: "Motion",
              detail: "Smooth and bouncy springs plus Reduce Motion crossfade.",
              symbol: "wind",
              makeDestination: { MotionViewController() }),
        Entry(title: "Haptics",
              detail: "Touch, snap, pop, tick, celebrate, warning and drag-to-snap.",
              symbol: "hand.tap",
              makeDestination: { HapticsViewController() }),
        Entry(title: "Game UI & audio",
              detail: "HUD pebbles, progress bars, coins, overlays, effects and FreeAudio.",
              symbol: "sparkles",
              makeDestination: { GameUIViewController() }),
    ]

    private var collectionView: UICollectionView!
    private var gameLaunchRegistration: UICollectionView.CellRegistration<UICollectionViewListCell, Void>!
    private var entryRegistration: UICollectionView.CellRegistration<UICollectionViewListCell, Entry>!
    private var headerRegistration: UICollectionView.SupplementaryRegistration<UICollectionViewListCell>!
    private var footerRegistration: UICollectionView.SupplementaryRegistration<UICollectionViewListCell>!

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "FreeKit"
        view.backgroundColor = Free.groupedBackground

        let layout = UICollectionViewCompositionalLayout { sectionIndex, environment in
            var config = FreeList.insetGrouped()
            config.headerMode = .supplementary
            config.footerMode = sectionIndex == Section.game.rawValue ? .supplementary : .none
            return .list(using: config, layoutEnvironment: environment)
        }

        collectionView = ShowcaseUI.installGroupedCollectionView(in: view, layout: layout,
                                                                 dataSource: self, delegate: self)
        registerViews()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        navigationController?.setNavigationBarHidden(false, animated: animated)
    }

    private func registerViews() {
        gameLaunchRegistration = .init { [weak self] cell, _, _ in
            cell.contentConfiguration = nil
            cell.accessories = []
            cell.backgroundConfiguration = FreeList.cellBackground()
            let container = cell.contentView.subviews.compactMap { $0 as? UIStackView }.first ?? {
                let stack = UIStackView()
                stack.axis = .vertical
                stack.spacing = FreeSpace.s3
                stack.translatesAutoresizingMaskIntoConstraints = false

                let summary = UILabel()
                summary.text = "Three sample modes (Bounce with an on-screen menu button, Trail with undo, Orbit with all four setting kinds) plus the cold-launch splash carry-over."
                summary.font = .preferredFont(forTextStyle: .subheadline)
                summary.textColor = Free.labelSecondary
                summary.numberOfLines = 0
                summary.adjustsFontForContentSizeCategory = true

                let button = UIButton(configuration: .freePrimary("Launch sample game"))
                button.addAction(UIAction { [weak self] _ in
                    self?.launchSampleGame()
                }, for: .primaryActionTriggered)

                stack.addArrangedSubview(summary)
                stack.addArrangedSubview(button)
                cell.contentView.addSubview(stack)
                let defaults = UIListContentConfiguration.cell().directionalLayoutMargins
                let horizontal = defaults.leading > 0 ? defaults.leading : FreeSpace.s5
                NSLayoutConstraint.activate([
                    stack.leadingAnchor.constraint(equalTo: cell.contentView.leadingAnchor, constant: horizontal),
                    stack.trailingAnchor.constraint(equalTo: cell.contentView.trailingAnchor, constant: -horizontal),
                    stack.topAnchor.constraint(equalTo: cell.contentView.topAnchor, constant: FreeSpace.s4),
                    stack.bottomAnchor.constraint(equalTo: cell.contentView.bottomAnchor, constant: -FreeSpace.s4),
                ])
                return stack
            }()
            _ = container
        }

        entryRegistration = .init { cell, _, entry in
            var content = UIListContentConfiguration.subtitleCell()
            content.text = entry.title
            content.secondaryText = entry.detail
            content.image = UIImage(systemName: entry.symbol)
            content.imageProperties.preferredSymbolConfiguration = UIImage.SymbolConfiguration(textStyle: .body)
            content.textProperties.font = FreeFont.rounded(.headline)
            content.textProperties.color = Free.label
            content.textProperties.numberOfLines = 0
            content.textProperties.adjustsFontForContentSizeCategory = true
            content.secondaryTextProperties.font = .preferredFont(forTextStyle: .subheadline)
            content.secondaryTextProperties.color = Free.labelSecondary
            content.secondaryTextProperties.numberOfLines = 0
            content.secondaryTextProperties.adjustsFontForContentSizeCategory = true
            content.textToSecondaryTextVerticalPadding = FreeSpace.s1
            cell.contentConfiguration = content
            cell.accessories = [.disclosureIndicator()]
            cell.backgroundConfiguration = FreeList.cellBackground()
        }

        headerRegistration = .init(elementKind: UICollectionView.elementKindSectionHeader) { header, _, indexPath in
            var content = UIListContentConfiguration.groupedHeader()
            content.text = Section(rawValue: indexPath.section) == .game ? "Game shell" : "Catalogue"
            content.textProperties.color = Free.labelSecondary
            header.contentConfiguration = content
        }

        footerRegistration = .init(elementKind: UICollectionView.elementKindSectionFooter) { footer, _, _ in
            var content = UIListContentConfiguration.groupedFooter()
            content.text = "Tap with two fingers (or tap the on-screen Menu button in Bounce) to open the series menu. Swipe from the left edge to return to the catalogue."
            content.textProperties.color = Free.labelSecondary
            footer.contentConfiguration = content
        }
    }

    private func launchSampleGame() {
        let hostVC = FreeGameHost.makeViewController(for: FreeSampleGame())
        navigationController?.setNavigationBarHidden(true, animated: true)
        navigationController?.pushViewController(hostVC, animated: true)
    }

    // MARK: Data source

    func numberOfSections(in collectionView: UICollectionView) -> Int {
        Section.allCases.count
    }

    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
        Section(rawValue: section) == .game ? 1 : entries.count
    }

    func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        if Section(rawValue: indexPath.section) == .game {
            return collectionView.dequeueConfiguredReusableCell(using: gameLaunchRegistration, for: indexPath, item: ())
        }
        return collectionView.dequeueConfiguredReusableCell(using: entryRegistration, for: indexPath,
                                                            item: entries[indexPath.item])
    }

    func collectionView(_ collectionView: UICollectionView, viewForSupplementaryElementOfKind kind: String,
                        at indexPath: IndexPath) -> UICollectionReusableView {
        if kind == UICollectionView.elementKindSectionFooter {
            return collectionView.dequeueConfiguredReusableSupplementary(using: footerRegistration, for: indexPath)
        }
        return collectionView.dequeueConfiguredReusableSupplementary(using: headerRegistration, for: indexPath)
    }

    // MARK: Selection

    func collectionView(_ collectionView: UICollectionView, shouldHighlightItemAt indexPath: IndexPath) -> Bool {
        Section(rawValue: indexPath.section) == .primitives
    }

    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        collectionView.deselectItem(at: indexPath, animated: true)
        guard Section(rawValue: indexPath.section) == .primitives else { return }
        navigationController?.pushViewController(entries[indexPath.item].makeDestination(), animated: true)
    }
}
