import UIKit
import FreeKit

/// Displays every `FreeFont` display style, numeral variant and plain text style at the
/// active Dynamic Type size.
@MainActor
final class TypographyViewController: UIViewController, UICollectionViewDataSource {
    private struct Sample {
        let title: String
        let specimen: String
        let font: UIFont
    }

    private struct SectionGroup {
        let header: String
        let items: [Sample]
    }

    private var groups: [SectionGroup] = []
    private var collectionView: UICollectionView!
    private var cellRegistration: UICollectionView.CellRegistration<UICollectionViewListCell, Sample>!
    private var headerRegistration: UICollectionView.SupplementaryRegistration<UICollectionViewListCell>!

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Typography"
        view.backgroundColor = Free.groupedBackground
        rebuildGroups()

        var config = FreeList.insetGrouped()
        config.headerMode = .supplementary
        let layout = UICollectionViewCompositionalLayout.list(using: config)

        collectionView = ShowcaseUI.installGroupedCollectionView(in: view, layout: layout,
                                                                 dataSource: self, allowsSelection: false)
        registerViews()

        registerForTraitChanges([UITraitPreferredContentSizeCategory.self]) { (vc: TypographyViewController, _) in
            vc.rebuildGroups()
            vc.collectionView.reloadData()
        }
    }

    private func rebuildGroups() {
        let category = traitCollection.preferredContentSizeCategory.rawValue
        groups = [
            SectionGroup(header: "Active size category: \(category)", items: [
                Sample(title: "FreeFont.rounded(.largeTitle)", specimen: "Large title", font: FreeFont.rounded(.largeTitle)),
                Sample(title: "FreeFont.rounded(.title1)", specimen: "Title 1", font: FreeFont.rounded(.title1)),
                Sample(title: "FreeFont.rounded(.title2)", specimen: "Title 2", font: FreeFont.rounded(.title2)),
                Sample(title: "FreeFont.rounded(.title3)", specimen: "Title 3", font: FreeFont.rounded(.title3)),
                Sample(title: "FreeFont.rounded(.headline)", specimen: "Rounded headline", font: FreeFont.rounded(.headline)),
            ]),
            SectionGroup(header: "Numerals (monospaced digits)", items: [
                Sample(title: "FreeFont.numeral(weight: .bold)", specimen: "9850", font: FreeFont.numeral(size: 44, weight: .bold)),
                Sample(title: "FreeFont.numeral(weight: .medium)", specimen: "0428", font: FreeFont.numeral(size: 44, weight: .medium)),
                Sample(title: "FreeFont.numeral(weight: .light)", specimen: "12:00", font: FreeFont.numeral(size: 44, weight: .light)),
            ]),
            SectionGroup(header: "Reading styles (SF Pro)", items: [
                Sample(title: "FreeFont.text(.headline)", specimen: "Headline reading style", font: FreeFont.text(.headline)),
                Sample(title: "FreeFont.text(.body)", specimen: "Body copy scales cleanly with Dynamic Type.", font: FreeFont.text(.body)),
                Sample(title: "FreeFont.text(.callout)", specimen: "Callout style for gentle emphasis.", font: FreeFont.text(.callout)),
                Sample(title: "FreeFont.text(.subheadline)", specimen: "Subheadline for descriptions.", font: FreeFont.text(.subheadline)),
                Sample(title: "FreeFont.text(.footnote)", specimen: "Footnote for notes and credits.", font: FreeFont.text(.footnote)),
                Sample(title: "FreeFont.text(.caption1)", specimen: "Caption 1 label", font: FreeFont.text(.caption1)),
                Sample(title: "FreeFont.text(.caption2)", specimen: "Caption 2 label", font: FreeFont.text(.caption2)),
            ]),
        ]
    }

    private func registerViews() {
        cellRegistration = .init { cell, _, sample in
            var content = UIListContentConfiguration.subtitleCell()
            content.text = sample.specimen
            content.secondaryText = "\(sample.title) - \(Int(sample.font.pointSize.rounded()))pt"
            content.textProperties.font = sample.font
            content.textProperties.color = Free.label
            content.textProperties.numberOfLines = 0
            content.textProperties.adjustsFontForContentSizeCategory = true
            content.secondaryTextProperties.font = .preferredFont(forTextStyle: .footnote)
            content.secondaryTextProperties.color = Free.labelSecondary
            content.secondaryTextProperties.numberOfLines = 0
            content.secondaryTextProperties.adjustsFontForContentSizeCategory = true
            content.textToSecondaryTextVerticalPadding = FreeSpace.s1
            cell.contentConfiguration = content
            cell.backgroundConfiguration = FreeList.cellBackground()
        }

        headerRegistration = .init(elementKind: UICollectionView.elementKindSectionHeader) { [weak self] header, _, indexPath in
            guard let self else { return }
            var content = UIListContentConfiguration.groupedHeader()
            content.text = self.groups[indexPath.section].header
            content.textProperties.color = Free.labelSecondary
            header.contentConfiguration = content
        }
    }

    func numberOfSections(in collectionView: UICollectionView) -> Int {
        groups.count
    }

    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
        groups[section].items.count
    }

    func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        collectionView.dequeueConfiguredReusableCell(using: cellRegistration, for: indexPath,
                                                     item: groups[indexPath.section].items[indexPath.item])
    }

    func collectionView(_ collectionView: UICollectionView, viewForSupplementaryElementOfKind kind: String,
                        at indexPath: IndexPath) -> UICollectionReusableView {
        collectionView.dequeueConfiguredReusableSupplementary(using: headerRegistration, for: indexPath)
    }
}
