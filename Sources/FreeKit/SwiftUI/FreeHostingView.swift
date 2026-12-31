//  FreeHostingView.swift
//  Clean UIKit container for hosting a SwiftUI game stage inside `FreeGameMode.makeGameView(context:)`.

import SwiftUI
import UIKit

/// Hosts a SwiftUI `View` cleanly inside a `UIView` returned from `FreeGameMode.makeGameView(context:)`.
///
/// Automatically attaches its internal `UIHostingController` as a child of the nearest ancestor
/// view controller (`FreeGameHost`) when added to a window, and detaches it on removal — giving
/// SwiftUI full Dynamic Type, safe-area, and trait propagation with zero retain cycles.
@MainActor
public final class FreeHostingView<Content: View>: UIView {
    /// The underlying SwiftUI hosting controller.
    public let hostingController: UIHostingController<Content>
    private weak var attachedParent: UIViewController?

    /// Updates or reads the hosted SwiftUI view tree.
    public var rootView: Content {
        get { hostingController.rootView }
        set { hostingController.rootView = newValue }
    }

    public init(rootView: Content, backgroundColor: UIColor = Free.canvas) {
        self.hostingController = UIHostingController(rootView: rootView)
        super.init(frame: .zero)
        self.backgroundColor = backgroundColor
        hostingController.view.backgroundColor = .clear
        addSubview(hostingController.view)
        hostingController.view.pinToEdges(of: self)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    public override func willMove(toWindow newWindow: UIWindow?) {
        super.willMove(toWindow: newWindow)
        if newWindow == nil, attachedParent != nil {
            hostingController.willMove(toParent: nil)
            hostingController.removeFromParent()
            attachedParent = nil
        }
    }

    public override func didMoveToWindow() {
        super.didMoveToWindow()
        guard window != nil, attachedParent == nil, let parent = nearestViewController() else { return }
        parent.addChild(hostingController)
        hostingController.didMove(toParent: parent)
        attachedParent = parent
    }

    private func nearestViewController() -> UIViewController? {
        var responder: UIResponder? = next
        while let current = responder {
            if let vc = current as? UIViewController {
                return vc
            }
            responder = current.next
        }
        return nil
    }
}
