import UIKit
import FreeKit

/// Displays every `Free.*` semantic role and core play colour alongside live WCAG 2.1
/// contrast ratios for the text and foreground pairs defined in docs/brand.md.
@MainActor
final class ColoursViewController: UIViewController, UICollectionViewDataSource {
    private enum Section: Int, CaseIterable {
        case contrastPairs
        case playPalette
        case accent
        case grounds
        case textAndLines
        case adaptivePlay
    }

    private struct RoleItem {
        let name: String
        let role: UIColor
        let note: String
    }

    private struct ContrastPair {
        let name: String
        let foreground: UIColor
        let background: UIColor
        let minimumRatio: Double
    }

    private let contrastPairs: [ContrastPair] = [
        ContrastPair(name: "label on background", foreground: Free.label, background: Free.background, minimumRatio: 4.5),
        ContrastPair(name: "label on groupedSurface", foreground: Free.label, background: Free.groupedSurface, minimumRatio: 4.5),
        ContrastPair(name: "labelSecondary on background", foreground: Free.labelSecondary, background: Free.background, minimumRatio: 4.5),
        ContrastPair(name: "labelSecondary on groupedSurface", foreground: Free.labelSecondary, background: Free.groupedSurface, minimumRatio: 4.5),
        ContrastPair(name: "labelTertiary on background", foreground: Free.labelTertiary, background: Free.background, minimumRatio: 3.0),
        ContrastPair(name: "tint on background", foreground: Free.tint, background: Free.background, minimumRatio: 4.5),
        ContrastPair(name: "tint on groupedSurface", foreground: Free.tint, background: Free.groupedSurface, minimumRatio: 4.5),
        ContrastPair(name: "onTint on tint", foreground: Free.onTint, background: Free.tint, minimumRatio: 4.5),
        ContrastPair(name: "onTintSoft on tintSoft", foreground: Free.onTintSoft, background: Free.tintSoft, minimumRatio: 4.5),
        ContrastPair(name: "pieceStrong on canvas", foreground: Free.pieceStrong, background: Free.canvas, minimumRatio: 3.0),
    ]

    private let roleGroups: [[RoleItem]] = [
        [
            RoleItem(name: "Free.coral", role: Free.coral, note: "Core play accent (coral pink)"),
            RoleItem(name: "Free.sun", role: Free.sun, note: "Core play accent (warm yellow)"),
            RoleItem(name: "Free.mint", role: Free.mint, note: "Core play accent (bright mint)"),
            RoleItem(name: "Free.ocean", role: Free.ocean, note: "Core play accent (ocean blue)"),
            RoleItem(name: "Free.midnight", role: Free.midnight, note: "Core play anchor (deep teal)"),
        ],
        [
            RoleItem(name: "Free.tint", role: Free.tint, note: "Window accent (oceanInk / oceanLift)"),
            RoleItem(name: "Free.onTint", role: Free.onTint, note: "Text on primary buttons"),
            RoleItem(name: "Free.tintSoft", role: Free.tintSoft, note: "Secondary button and hint ground"),
            RoleItem(name: "Free.onTintSoft", role: Free.onTintSoft, note: "Text on soft tint"),
        ],
        [
            RoleItem(name: "Free.background", role: Free.background, note: "Plain screen ground"),
            RoleItem(name: "Free.backgroundSecondary", role: Free.backgroundSecondary, note: "Secondary ground"),
            RoleItem(name: "Free.backgroundTertiary", role: Free.backgroundTertiary, note: "Tertiary ground"),
            RoleItem(name: "Free.groupedBackground", role: Free.groupedBackground, note: "Inset-grouped list ground"),
            RoleItem(name: "Free.groupedSurface", role: Free.groupedSurface, note: "Grouped list cell surface"),
        ],
        [
            RoleItem(name: "Free.label", role: Free.label, note: "Primary text"),
            RoleItem(name: "Free.labelSecondary", role: Free.labelSecondary, note: "Secondary text"),
            RoleItem(name: "Free.labelTertiary", role: Free.labelTertiary, note: "Placeholders and disabled rows"),
            RoleItem(name: "Free.separator", role: Free.separator, note: "Hairlines and dividers"),
            RoleItem(name: "Free.fill", role: Free.fill, note: "Control tracks and fills"),
            RoleItem(name: "Free.destructive", role: Free.destructive, note: "Apple red for destructive actions"),
        ],
        [
            RoleItem(name: "Free.canvas", role: Free.canvas, note: "Default game canvas (cloud50 / midnight)"),
            RoleItem(name: "Free.pieceStrong", role: Free.pieceStrong, note: "High-contrast adaptive piece"),
            RoleItem(name: "Free.pieceMid", role: Free.pieceMid, note: "Mid adaptive piece (ocean / mint)"),
            RoleItem(name: "Free.pieceAmbient", role: Free.pieceAmbient, note: "Subtle background game element"),
        ],
    ]

    private var collectionView: UICollectionView!
    private var contrastRegistration: UICollectionView.CellRegistration<UICollectionViewListCell, ContrastPair>!
    private var roleRegistration: UICollectionView.CellRegistration<UICollectionViewListCell, RoleItem>!
    private var headerRegistration: UICollectionView.SupplementaryRegistration<UICollectionViewListCell>!

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Colours & contrast"
        view.backgroundColor = Free.groupedBackground

        var config = FreeList.insetGrouped()
        config.headerMode = .supplementary
        let layout = UICollectionViewCompositionalLayout.list(using: config)

        collectionView = ShowcaseUI.installGroupedCollectionView(in: view, layout: layout,
                                                                 dataSource: self, allowsSelection: false)
        registerViews()

        registerForTraitChanges([UITraitUserInterfaceStyle.self]) { (vc: ColoursViewController, _) in
            vc.collectionView.reloadData()
        }
    }

    private func registerViews() {
        contrastRegistration = .init { [weak self] cell, _, pair in
            guard let self else { return }
            let fg = pair.foreground.resolvedColor(with: self.traitCollection)
            let bg = pair.background.resolvedColor(with: self.traitCollection)
            let ratio = Self.contrastRatio(fg, bg)
            let passes = ratio >= pair.minimumRatio
            let threshold = String(format: "%.1f:1", pair.minimumRatio)
            let ratioText = String(format: "%.2f:1", ratio)

            var content = UIListContentConfiguration.subtitleCell()
            content.text = pair.name
            content.secondaryText = "\(ratioText) (target \(threshold)) - \(passes ? "Pass" : "Check")"
            content.textProperties.font = .preferredFont(forTextStyle: .body)
            content.textProperties.color = Free.label
            content.textProperties.numberOfLines = 0
            content.textProperties.adjustsFontForContentSizeCategory = true
            content.secondaryTextProperties.font = FreeFont.rounded(.footnote, weight: .medium)
            content.secondaryTextProperties.color = Free.labelSecondary
            content.secondaryTextProperties.numberOfLines = 0
            content.secondaryTextProperties.adjustsFontForContentSizeCategory = true
            cell.contentConfiguration = content

            let chip = ContrastSampleChip(foreground: pair.foreground, background: pair.background)
            cell.accessories = [.customView(configuration: .init(customView: chip, placement: .trailing(),
                                                                 reservedLayoutWidth: .actual,
                                                                 maintainsFixedSize: true))]
            cell.backgroundConfiguration = FreeList.cellBackground()
        }

        roleRegistration = .init { [weak self] cell, _, item in
            guard let self else { return }
            let resolved = item.role.resolvedColor(with: self.traitCollection)
            var content = UIListContentConfiguration.subtitleCell()
            content.text = item.name
            content.secondaryText = "\(item.note) (\(Self.hexString(for: resolved)))"
            content.textProperties.font = FreeFont.rounded(.headline)
            content.textProperties.color = Free.label
            content.textProperties.numberOfLines = 0
            content.textProperties.adjustsFontForContentSizeCategory = true
            content.secondaryTextProperties.font = .preferredFont(forTextStyle: .footnote)
            content.secondaryTextProperties.color = Free.labelSecondary
            content.secondaryTextProperties.numberOfLines = 0
            content.secondaryTextProperties.adjustsFontForContentSizeCategory = true
            cell.contentConfiguration = content

            let swatch = SwatchView(color: item.role)
            cell.accessories = [.customView(configuration: .init(customView: swatch, placement: .leading(),
                                                                 reservedLayoutWidth: .actual,
                                                                 maintainsFixedSize: true))]
            cell.backgroundConfiguration = FreeList.cellBackground()
        }

        headerRegistration = .init(elementKind: UICollectionView.elementKindSectionHeader) { header, _, indexPath in
            var content = UIListContentConfiguration.groupedHeader()
            switch Section(rawValue: indexPath.section) {
            case .contrastPairs: content.text = "Live contrast ratios"
            case .playPalette: content.text = "Core play palette"
            case .accent: content.text = "Accent roles"
            case .grounds: content.text = "Ground roles"
            case .textAndLines: content.text = "Text and line roles"
            case .adaptivePlay: content.text = "Adaptive canvas & pieces"
            case .none: content.text = nil
            }
            content.textProperties.color = Free.labelSecondary
            header.contentConfiguration = content
        }
    }

    func numberOfSections(in collectionView: UICollectionView) -> Int {
        Section.allCases.count
    }

    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
        if section == Section.contrastPairs.rawValue {
            return contrastPairs.count
        }
        return roleGroups[section - 1].count
    }

    func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        if indexPath.section == Section.contrastPairs.rawValue {
            return collectionView.dequeueConfiguredReusableCell(using: contrastRegistration, for: indexPath,
                                                                item: contrastPairs[indexPath.item])
        }
        return collectionView.dequeueConfiguredReusableCell(using: roleRegistration, for: indexPath,
                                                            item: roleGroups[indexPath.section - 1][indexPath.item])
    }

    func collectionView(_ collectionView: UICollectionView, viewForSupplementaryElementOfKind kind: String,
                        at indexPath: IndexPath) -> UICollectionReusableView {
        collectionView.dequeueConfiguredReusableSupplementary(using: headerRegistration, for: indexPath)
    }

    // MARK: WCAG 2.1 contrast calculation

    private static func relativeLuminance(of color: UIColor) -> Double {
        var r: CGFloat = 0
        var g: CGFloat = 0
        var b: CGFloat = 0
        var a: CGFloat = 0
        color.getRed(&r, green: &g, blue: &b, alpha: &a)

        func linear(_ channel: CGFloat) -> Double {
            let c = Double(min(max(channel, 0), 1))
            return c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * linear(r) + 0.7152 * linear(g) + 0.0722 * linear(b)
    }

    private static func contrastRatio(_ a: UIColor, _ b: UIColor) -> Double {
        let la = relativeLuminance(of: a)
        let lb = relativeLuminance(of: b)
        return (max(la, lb) + 0.05) / (min(la, lb) + 0.05)
    }

    private static func hexString(for color: UIColor) -> String {
        var r: CGFloat = 0
        var g: CGFloat = 0
        var b: CGFloat = 0
        var a: CGFloat = 0
        color.getRed(&r, green: &g, blue: &b, alpha: &a)
        return String(format: "#%02X%02X%02X", Int(round(r * 255)), Int(round(g * 255)), Int(round(b * 255)))
    }
}

@MainActor
private final class SwatchView: UIView {
    init(color: UIColor) {
        super.init(frame: CGRect(x: 0, y: 0, width: 32, height: 32))
        backgroundColor = color
        freeCorners(FreeRadius.sm)
        layer.borderWidth = 0.5
        updateBorder()
        registerForTraitChanges([UITraitUserInterfaceStyle.self]) { (view: SwatchView, _) in
            view.updateBorder()
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override var intrinsicContentSize: CGSize { CGSize(width: 32, height: 32) }

    private func updateBorder() {
        layer.borderColor = Free.separator.resolvedColor(with: traitCollection).cgColor
    }
}

@MainActor
private final class ContrastSampleChip: UIView {
    init(foreground: UIColor, background: UIColor) {
        super.init(frame: CGRect(x: 0, y: 0, width: 44, height: 28))
        backgroundColor = background
        freeCorners(FreeRadius.sm)
        let label = UILabel(frame: bounds)
        label.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        label.text = "Aa"
        label.textAlignment = .center
        label.font = FreeFont.rounded(.subheadline, weight: .semibold)
        label.textColor = foreground
        label.adjustsFontForContentSizeCategory = true
        label.adjustsFontSizeToFitWidth = true
        label.minimumScaleFactor = 0.6
        addSubview(label)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override var intrinsicContentSize: CGSize { CGSize(width: 44, height: 28) }
}
