import Foundation

/// Localised series copy and shell strings, loaded from FreeKit's resource bundle.
enum FreeSeriesCopy {
    static var seriesSectionTitle: String { localized("series.section.title") }
    static var seriesPromise: String { localized("series.promise") }
    static var seriesPrivacy: String { localized("series.privacy") }
    static var seriesMoreApps: String { localized("series.moreApps") }
    static var gestureMenu: String { localized("series.gesture.menu") }
    static var gestureUndoShake: String { localized("series.gesture.undoShake") }
    static var gestureUndoMenu: String { localized("series.gesture.undoMenu") }

    static var hintMenu: String { localized("shell.hint.menu") }
    static var hintUndo: String { localized("shell.hint.undo") }
    static var modesHeader: String { localized("shell.menu.modesHeader") }
    static var howToPlayHeader: String { localized("shell.menu.howToPlayHeader") }
    static var openMenu: String { localized("shell.action.openMenu") }
    static var menu: String { localized("shell.action.menu") }
    static var undo: String { localized("shell.action.undo") }
    static var settings: String { localized("shell.action.settings") }
    static var newGame: String { localized("shell.action.newGame") }
    static var clearBoard: String { localized("shell.action.clearBoard") }
    static var cancel: String { localized("shell.action.cancel") }

    static var settingSoundTitle: String { localized("setting.sound.title") }
    static var settingSoundFooter: String { localized("setting.sound.footer") }
    static var settingHapticsTitle: String { localized("setting.haptics.title") }
    static var settingHapticsFooter: String { localized("setting.haptics.footer") }
    static var settingDynamicAnimationsTitle: String { localized("setting.dynamicAnimations.title") }
    static var settingDynamicAnimationsFooter: String { localized("setting.dynamicAnimations.footer") }

    static func localized(_ key: String) -> String {
        NSLocalizedString(key, bundle: .module, comment: "")
    }
}
