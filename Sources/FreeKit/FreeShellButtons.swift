//  FreeShellButtons.swift
//  Kid-friendly, Liquid-Glass-aware on-screen Menu and Undo buttons for UIKit game stages.

import UIKit

/// Ready-made on-screen shell buttons for younger players (alongside two-finger tap and
/// shake to undo). Uses iOS 26 Liquid Glass automatically when available, falls back to
/// `Free.tintSoft` / `Free.onTintSoft` on iOS 17–18, guarantees a 44pt+ tap target, and
/// sets FreeKit's localised VoiceOver labels.
@MainActor
public enum FreeShellButton {
    /// Visual presentation for an on-screen shell button.
    public enum Style: Equatable, Sendable {
        /// Circular 44×44pt SF Symbol button (cleanest for crowded game HUDs).
        case compact
        /// Capsule button with a title (optional custom title overrides FreeKit's default).
        case labeled(title: String? = nil)
    }

    /// Safe-area corner used by `pin(_:to:in:inset:)`.
    public enum Corner: Sendable {
        case topLeading
        case topTrailing
        case bottomLeading
        case bottomTrailing
    }

    /// Creates an on-screen Menu button wired to `context.openMenu()`.
    public static func menu(context: FreeModeContext, style: Style = .compact) -> UIButton {
        makeButton(
            symbol: "line.3.horizontal",
            defaultTitle: FreeSeriesCopy.menu,
            accessibilityLabel: FreeSeriesCopy.openMenu,
            style: style
        ) { [weak context] in
            FreeHaptics.touch()
            context?.openMenu()
        }
    }

    /// Creates an on-screen Undo button wired to `context.undo()`.
    public static func undo(context: FreeModeContext, style: Style = .compact) -> UIButton {
        makeButton(
            symbol: "arrow.uturn.backward",
            defaultTitle: FreeSeriesCopy.undo,
            accessibilityLabel: FreeSeriesCopy.undo,
            style: style
        ) { [weak context] in
            if context?.undo() == true {
                FreeHaptics.touch()
            }
        }
    }

    /// Adds `button` to `container` and pins it cleanly inside the safe area at `corner`.
    public static func pin(
        _ button: UIButton,
        to corner: Corner,
        in container: UIView,
        inset: CGFloat = FreeSpace.s4
    ) {
        button.translatesAutoresizingMaskIntoConstraints = false
        if button.superview !== container {
            container.addSubview(button)
        }
        let safe = container.safeAreaLayoutGuide
        var constraints: [NSLayoutConstraint] = []
        switch corner {
        case .topLeading:
            constraints = [
                button.topAnchor.constraint(equalTo: safe.topAnchor, constant: inset),
                button.leadingAnchor.constraint(equalTo: safe.leadingAnchor, constant: inset),
            ]
        case .topTrailing:
            constraints = [
                button.topAnchor.constraint(equalTo: safe.topAnchor, constant: inset),
                button.trailingAnchor.constraint(equalTo: safe.trailingAnchor, constant: -inset),
            ]
        case .bottomLeading:
            constraints = [
                button.bottomAnchor.constraint(equalTo: safe.bottomAnchor, constant: -inset),
                button.leadingAnchor.constraint(equalTo: safe.leadingAnchor, constant: inset),
            ]
        case .bottomTrailing:
            constraints = [
                button.bottomAnchor.constraint(equalTo: safe.bottomAnchor, constant: -inset),
                button.trailingAnchor.constraint(equalTo: safe.trailingAnchor, constant: -inset),
            ]
        }
        NSLayoutConstraint.activate(constraints)
    }

    private static func makeButton(
        symbol: String,
        defaultTitle: String,
        accessibilityLabel: String,
        style: Style,
        action: @escaping @MainActor () -> Void
    ) -> UIButton {
        var config: UIButton.Configuration
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            config = .glass()
            config.baseForegroundColor = Free.label
        } else {
            config = .filled()
            config.baseBackgroundColor = Free.tintSoft
            config.baseForegroundColor = Free.onTintSoft
        }
        #else
        config = .filled()
        config.baseBackgroundColor = Free.tintSoft
        config.baseForegroundColor = Free.onTintSoft
        #endif

        config.cornerStyle = .capsule
        switch style {
        case .compact:
            config.image = UIImage(
                systemName: symbol,
                withConfiguration: UIImage.SymbolConfiguration(pointSize: 16, weight: .semibold)
            )
            config.contentInsets = .zero
        case .labeled(let customTitle):
            config.title = customTitle ?? defaultTitle
            config.buttonSize = .medium
            config.titleTextAttributesTransformer = .free(.subheadline)
        }

        let button = UIButton(configuration: config)
        button.accessibilityLabel = accessibilityLabel
        button.addAction(UIAction { _ in action() }, for: .primaryActionTriggered)
        NSLayoutConstraint.activate([
            button.widthAnchor.constraint(greaterThanOrEqualToConstant: 44),
            button.heightAnchor.constraint(greaterThanOrEqualToConstant: 44),
        ])
        return button
    }
}
