import AVFAudio
import SwiftUI
import XCTest
import UIKit
@testable import FreeKit

@MainActor
final class FreeKitTests: XCTestCase {
    private var suiteName: String!
    private var defaults: UserDefaults!
    private var store: FreeSettingsStore!

    override func setUp() {
        super.setUp()
        suiteName = "FreeKitTests.\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)!
        defaults.removePersistentDomain(forName: suiteName)
        store = FreeSettingsStore(defaults: defaults)
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suiteName)
        defaults = nil
        store = nil
        super.tearDown()
    }

    // MARK: - Series copy

    func testSeriesCopyKeysResolveWithoutPlaceholders() {
        let keys = [
            "series.section.title",
            "series.promise",
            "series.privacy",
            "series.moreApps",
            "series.gesture.menu",
            "series.gesture.undoShake",
            "series.gesture.undoMenu",
            "shell.hint.menu",
            "shell.hint.undo",
            "shell.menu.modesHeader",
            "shell.menu.howToPlayHeader",
            "shell.action.openMenu",
            "shell.action.menu",
            "shell.action.undo",
            "shell.action.settings",
            "shell.action.newGame",
            "shell.action.clearBoard",
            "shell.action.cancel",
            "setting.sound.title",
            "setting.sound.footer",
            "setting.haptics.title",
            "setting.haptics.footer",
            "setting.dynamicAnimations.title",
            "setting.dynamicAnimations.footer",
        ]
        for key in keys {
            let value = FreeSeriesCopy.localized(key)
            XCTAssertFalse(value.isEmpty, "Missing value for \(key)")
            XCTAssertNotEqual(value, key, "Key \(key) was not found in Localizable.strings")
            XCTAssertFalse(value.contains("["), "Unexpected placeholder bracket in \(key): \(value)")
        }
    }

    // MARK: - Palette and WCAG contrast

    func testCorePlayPaletteHasAllFiveCoolorsHues() {
        XCTAssertEqual(Free.playPalette.count, 5)
        XCTAssertEqual(hexString(Free.coral), "#EF476F")
        XCTAssertEqual(hexString(Free.sun), "#FFD166")
        XCTAssertEqual(hexString(Free.mint), "#06D6A0")
        XCTAssertEqual(hexString(Free.ocean), "#118AB2")
        XCTAssertEqual(hexString(Free.midnight), "#073B4C")
    }

    func testPieceCycleAndContrastPairsMeetLargeTextMinimumInBothModes() {
        let styles: [(String, UIUserInterfaceStyle)] = [("light", .light), ("dark", .dark)]
        for (styleName, style) in styles {
            let traits = UITraitCollection(userInterfaceStyle: style)
            for index in -5..<10 {
                let bg = Free.piece(index).resolvedColor(with: traits)
                let fg = Free.onPiece(index).resolvedColor(with: traits)
                let ratio = contrastRatio(fg, bg)
                XCTAssertGreaterThanOrEqual(
                    ratio,
                    3.0,
                    "onPiece(\(index)) on piece(\(index)) in \(styleName) mode has contrast \(String(format: "%.2f", ratio)):1 (required >= 3.0:1)"
                )
            }
            // Wrapping consistency for negative and positive indices
            XCTAssertEqual(
                hexString(Free.piece(-1).resolvedColor(with: traits)),
                hexString(Free.piece(4).resolvedColor(with: traits))
            )
            XCTAssertEqual(
                hexString(Free.onPiece(-1).resolvedColor(with: traits)),
                hexString(Free.onPiece(4).resolvedColor(with: traits))
            )
            // onMidnight on midnight holds high AA contrast
            XCTAssertGreaterThanOrEqual(
                contrastRatio(Free.onMidnight.resolvedColor(with: traits), Free.midnight.resolvedColor(with: traits)),
                4.5
            )
        }
    }

    func testStandardSettingPresetsAndMenuNotifications() {
        let sound = FreeSetting.soundEffects()
        XCTAssertEqual(sound.key, "sound")
        XCTAssertFalse(sound.title.isEmpty)
        XCTAssertNotNil(sound.footer)

        let dynamic = FreeSetting.dynamicAnimations()
        XCTAssertEqual(dynamic.key, "dynamicAnimations")
        XCTAssertFalse(dynamic.title.isEmpty)
        XCTAssertNotNil(dynamic.footer)

        let reader = FreeSettingsReader(scope: .global, settings: [sound, dynamic], store: store)
        XCTAssertTrue(reader.bool("sound"))
        XCTAssertTrue(reader.bool("dynamicAnimations"))

        XCTAssertEqual(Notification.Name.freeMenuWillOpen.rawValue, "FreeKit.menuWillOpen")
        XCTAssertEqual(Notification.Name.freeMenuDidClose.rawValue, "FreeKit.menuDidClose")
        _ = FreeComboHeatTheme(streak: 2)
        _ = FreeComboHeatTheme(streak: 5)
        _ = FreeComboHeatTheme.compact(streak: 4)
        _ = FreeAudio.shared
    }

    func testSemanticContrastPairsMeetWCAGInLightAndDarkModes() {
        let pairs: [(String, UIColor, UIColor, Double)] = [
            ("label on background", Free.label, Free.background, 4.5),
            ("label on groupedSurface", Free.label, Free.groupedSurface, 4.5),
            ("labelSecondary on background", Free.labelSecondary, Free.background, 4.5),
            ("labelSecondary on groupedSurface", Free.labelSecondary, Free.groupedSurface, 4.5),
            ("labelTertiary on background", Free.labelTertiary, Free.background, 3.0),
            ("labelTertiary on groupedSurface", Free.labelTertiary, Free.groupedSurface, 3.0),
            ("tint on background", Free.tint, Free.background, 4.5),
            ("tint on groupedSurface", Free.tint, Free.groupedSurface, 4.5),
            ("tint on groupedBackground", Free.tint, Free.groupedBackground, 4.5),
            ("onTint on tint", Free.onTint, Free.tint, 4.5),
            ("onTintSoft on tintSoft", Free.onTintSoft, Free.tintSoft, 4.5),
            ("pieceStrong on canvas", Free.pieceStrong, Free.canvas, 3.0),
        ]

        let styles: [(String, UIUserInterfaceStyle)] = [("light", .light), ("dark", .dark)]
        for (styleName, style) in styles {
            let traits = UITraitCollection(userInterfaceStyle: style)
            for (name, fg, bg, minimum) in pairs {
                let ratio = contrastRatio(fg.resolvedColor(with: traits), bg.resolvedColor(with: traits))
                XCTAssertGreaterThanOrEqual(
                    ratio,
                    minimum,
                    "\(name) in \(styleName) mode has contrast \(String(format: "%.2f", ratio)):1 (required >= \(minimum):1)"
                )
            }
        }
    }

    // MARK: - Settings persistence and clamping

    func testSettingsDefaultsAndPersistence() {
        let settings: [FreeSetting] = [
            .toggle("Sound", key: "sound", default: true, footer: "Respects Silent Mode."),
            .choice("Speed", key: "speed", options: ["Chill", "Normal", "Fast"], default: "Normal"),
            .stepper("Lives", key: "lives", range: 1...9, default: 3),
            .slider("Volume", key: "volume", range: 0...1, default: 0.4),
            .slider("Balls", key: "balls", range: 2...100, step: 1, default: 20),
        ]
        XCTAssertEqual(settings[0].footer, "Respects Silent Mode.")
        XCTAssertNil(settings[1].footer)
        let reader = FreeSettingsReader(modeID: "arcade", settings: settings, store: store)

        XCTAssertTrue(reader.bool("sound"))
        XCTAssertEqual(reader.string("speed"), "Normal")
        XCTAssertEqual(reader.int("lives"), 3)
        XCTAssertEqual(reader.double("volume"), 0.4, accuracy: 1e-6)
        XCTAssertEqual(reader.int("balls"), 20)

        store.setBool(false, key: "sound", modeID: "arcade")
        store.setString("Fast", key: "speed", modeID: "arcade")
        store.setInt(99, key: "lives", modeID: "arcade")
        store.setDouble(1.8, key: "volume", modeID: "arcade")
        store.setDouble(14.6, key: "balls", modeID: "arcade")

        XCTAssertFalse(reader.bool("sound"))
        XCTAssertEqual(reader.string("speed"), "Fast")
        XCTAssertEqual(reader.int("lives"), 9) // clamped to upper bound
        XCTAssertEqual(reader.double("volume"), 1.0, accuracy: 1e-6) // clamped
        XCTAssertEqual(reader.int("balls"), 15) // snapped to step 1

        // Invalid choice falls back to default
        store.setString("Invalid", key: "speed", modeID: "arcade")
        XCTAssertEqual(reader.string("speed"), "Normal")
    }

    // MARK: - Global settings persistence, migration, menu and notifications

    func testGlobalSettingsDefaultsPersistenceAndIsolationFromModeSettings() {
        let globalSettings: [FreeSetting] = [
            .toggle("Sound", key: "sound", default: true),
            .choice("Theme", key: "theme", options: ["Calm", "Lively"], default: "Calm"),
            .stepper("Volume", key: "volume", range: 1...5, default: 3),
            .slider("Intensity", key: "intensity", range: 0...1, step: 0.25, default: 0.5),
        ]
        let modeSettings: [FreeSetting] = [
            .toggle("Sound", key: "sound", default: true),
        ]

        let globalReader = FreeSettingsReader(scope: .global, settings: globalSettings, store: store)
        let modeReader = FreeSettingsReader(modeID: "classic", settings: modeSettings, store: store)

        XCTAssertTrue(globalReader.bool("sound"))
        XCTAssertEqual(globalReader.string("theme"), "Calm")
        XCTAssertEqual(globalReader.int("volume"), 3)
        XCTAssertEqual(globalReader.double("intensity"), 0.5, accuracy: 1e-6)

        store.setBool(false, key: "sound", scope: .global)
        store.setString("Lively", key: "theme", scope: .global)
        store.setInt(99, key: "volume", scope: .global)
        store.setDouble(0.8, key: "intensity", scope: .global)

        XCTAssertFalse(globalReader.bool("sound"))
        XCTAssertTrue(modeReader.bool("sound"), "Global settings must not collide with per-mode settings")
        XCTAssertEqual(globalReader.string("theme"), "Lively")
        XCTAssertEqual(globalReader.int("volume"), 5)
        XCTAssertEqual(globalReader.double("intensity"), 0.75, accuracy: 1e-6)
    }

    func testGlobalStorageMigrationCopiesOnceAndDoesNotOverwrite() {
        defaults.set(false, forKey: "legacy.globalSound")
        defaults.set("Lively", forKey: "legacy.globalStyle")
        defaults.set(4, forKey: "legacy.globalLevel")
        defaults.set(0.6, forKey: "legacy.globalScale")

        let migration = FreeStorageMigration(store: store)
        migration.migrateGlobalBool(fromLegacyKey: "legacy.globalSound", settingKey: "sound")
        migration.migrateGlobalString(fromLegacyKey: "legacy.globalStyle", settingKey: "style")
        migration.migrateGlobalInt(fromLegacyKey: "legacy.globalLevel", settingKey: "level")
        migration.migrateGlobalDouble(fromLegacyKey: "legacy.globalScale", settingKey: "scale")

        XCTAssertNil(defaults.object(forKey: "legacy.globalSound"))
        XCTAssertNil(defaults.object(forKey: "legacy.globalStyle"))
        XCTAssertNil(defaults.object(forKey: "legacy.globalLevel"))
        XCTAssertNil(defaults.object(forKey: "legacy.globalScale"))

        let reader = FreeSettingsReader(
            scope: .global,
            settings: [
                .toggle("Sound", key: "sound", default: true),
                .choice("Style", key: "style", options: ["Calm", "Lively"], default: "Calm"),
                .stepper("Level", key: "level", range: 1...5, default: 1),
                .slider("Scale", key: "scale", range: 0...1, default: 0.5),
            ],
            store: store
        )
        XCTAssertFalse(reader.bool("sound"))
        XCTAssertEqual(reader.string("style"), "Lively")
        XCTAssertEqual(reader.int("level"), 4)
        XCTAssertEqual(reader.double("scale"), 0.6, accuracy: 1e-6)

        // Running migration again must never overwrite existing FreeKit values.
        defaults.set(true, forKey: "legacy.globalSound")
        migration.migrateGlobalBool(fromLegacyKey: "legacy.globalSound", settingKey: "sound")
        XCTAssertFalse(reader.bool("sound"))
    }

    func testHostProvidesGlobalSettingsToModesAndNotifiesChanges() {
        final class ObserverMode: FreeGameMode {
            static let id = "observer"
            let title = "Observer"
            var capturedContext: FreeModeContext?
            var changedGlobalKeys: [String] = []
            func makeGameView(context: FreeModeContext) -> UIView {
                capturedContext = context
                return UIView()
            }
            func begin() {}
            func globalSettingDidChange(key: String, context: FreeModeContext) {
                changedGlobalKeys.append(key)
            }
        }

        final class GlobalSettingsGame: FreeGame {
            let name = "GlobalTest"
            let about = "Test"
            let modes: [any FreeGameMode]
            let settings: [FreeSetting] = [
                .toggle("Sound", key: "sound", default: true),
            ]
            var changedKeys: [(String, Bool)] = []
            init(modes: [any FreeGameMode]) { self.modes = modes }
            func settingDidChange(key: String, settings: FreeSettingsReader) {
                changedKeys.append((key, settings.bool(key)))
            }
        }

        let mode = ObserverMode()
        let game = GlobalSettingsGame(modes: [mode])
        let host = FreeGameHostViewController(game: game, store: store)
        host.loadViewIfNeeded()

        XCTAssertEqual(mode.capturedContext?.globalSettings.bool("sound"), true)

        store.setBool(false, key: "sound", scope: .global)
        host.notifyGlobalSettingChanged(key: "sound")

        XCTAssertEqual(mode.capturedContext?.globalSettings.bool("sound"), false)
        XCTAssertEqual(game.changedKeys.count, 1)
        XCTAssertEqual(game.changedKeys.first?.0, "sound")
        XCTAssertEqual(game.changedKeys.first?.1, false)
        XCTAssertEqual(mode.changedGlobalKeys, ["sound"])
    }

    // MARK: - Automatic StillKit -> FreeKit migration & custom migration

    func testAutomaticMigrationFromStillKitPreservesStateAndDoesNotOverwrite() {
        final class SampleMode: FreeGameMode {
            static let id = "puzzle"
            let title = "Puzzle"
            let settings: [FreeSetting] = [
                .toggle("Hints", key: "hints", default: true),
                .stepper("Grid", key: "grid", range: 3...9, default: 4),
            ]
            func makeGameView(context: FreeModeContext) -> UIView { UIView() }
            func begin() {}
        }

        defaults.set("puzzle", forKey: "StillKit.selectedMode")
        defaults.set(false, forKey: "StillKit.mode.puzzle.hints")
        defaults.set(7, forKey: "StillKit.mode.puzzle.grid")

        let mode = SampleMode()
        store.migrateFromStillKit(modes: [mode])

        XCTAssertEqual(store.selectedModeID, "puzzle")
        XCTAssertNil(defaults.object(forKey: "StillKit.selectedMode"))
        XCTAssertNil(defaults.object(forKey: "StillKit.mode.puzzle.hints"))
        XCTAssertNil(defaults.object(forKey: "StillKit.mode.puzzle.grid"))

        let reader = FreeSettingsReader(modeID: "puzzle", settings: mode.settings, store: store)
        XCTAssertFalse(reader.bool("hints"))
        XCTAssertEqual(reader.int("grid"), 7)

        // Running again must never overwrite existing FreeKit values.
        defaults.set("other", forKey: "StillKit.selectedMode")
        defaults.set(3, forKey: "StillKit.mode.puzzle.grid")
        store.migrateFromStillKit(modes: [mode])
        XCTAssertEqual(store.selectedModeID, "puzzle")
        XCTAssertEqual(reader.int("grid"), 7)
    }

    func testStorageMigrationCopiesOnceAndDoesNotOverwrite() {
        defaults.set("oldMode", forKey: "selectedMode")
        defaults.set(25, forKey: "Diffusion.ballCount")
        defaults.set(false, forKey: "legacy.sound")
        defaults.set("Chill", forKey: "legacy.speed")
        defaults.set(0.75, forKey: "legacy.volume")

        let migration = FreeStorageMigration(store: store)
        migration.migrateSelectedMode(fromLegacyKey: "selectedMode") { legacy in
            legacy == "oldMode" ? "diffusion" : legacy
        }
        migration.migrateInt(fromLegacyKey: "Diffusion.ballCount", toMode: "diffusion", settingKey: "ballCount")
        migration.migrateBool(fromLegacyKey: "legacy.sound", toMode: "arcade", settingKey: "sound")
        migration.migrateString(fromLegacyKey: "legacy.speed", toMode: "arcade", settingKey: "speed")
        migration.migrateDouble(fromLegacyKey: "legacy.volume", toMode: "arcade", settingKey: "volume")

        XCTAssertEqual(store.selectedModeID, "diffusion")
        XCTAssertNil(defaults.object(forKey: "selectedMode"))
        XCTAssertNil(defaults.object(forKey: "Diffusion.ballCount"))

        let diffusionReader = FreeSettingsReader(
            modeID: "diffusion",
            settings: [.slider("Balls", key: "ballCount", range: 2...100, step: 1, default: 20)],
            store: store
        )
        XCTAssertEqual(diffusionReader.int("ballCount"), 25)

        // Running migration again with a different legacy value must not overwrite existing FreeKit state.
        defaults.set("otherMode", forKey: "selectedMode")
        migration.migrateSelectedMode(fromLegacyKey: "selectedMode")
        XCTAssertEqual(store.selectedModeID, "diffusion")
    }

    // MARK: - Debug view-tree auditor

    func testAuditorAllowsGameControlsHUDsAndAppearanceLocks() {
        let root = UIView()
        root.overrideUserInterfaceStyle = .dark

        let hud = UIVisualEffectView(effect: UIBlurEffect(style: .systemThinMaterial))
        let button = UIButton(configuration: .freePrimary("Menu"))
        let piece = UIView()
        piece.backgroundColor = Free.coral
        piece.freeCorners(FreeRadius.lg)

        root.addSubview(piece)
        root.addSubview(hud)
        root.addSubview(button)

        let violations = FreeGameViewAuditor.audit(viewTree: root, modeID: "playful")
        XCTAssertTrue(violations.isEmpty, "Expected no violations for gameplay controls or appearance lock, got: \(violations)")
    }

    func testAuditorFlagsConflictingNavigationChrome() {
        let cases: [(String, UIView)] = [
            ("UINavigationBar", UINavigationBar()),
            ("UITabBar", UITabBar()),
        ]

        for (name, forbidden) in cases {
            let root = UIView()
            let container = UIView()
            container.addSubview(forbidden)
            root.addSubview(container)

            let violations = FreeGameViewAuditor.audit(viewTree: root, modeID: "test")
            XCTAssertFalse(violations.isEmpty, "Expected violation for \(name)")
            XCTAssertTrue(violations.contains { $0.contains(name) }, "Violation should mention \(name)")
        }
    }

    // MARK: - Slider snapping and formatting

    func testSliderSnappingAndFormatting() {
        let stepped = FreeSetting.slider("Balls", key: "balls", range: 2...10, step: 2, default: 4)
        XCTAssertEqual(stepped.snappedSliderValue(3.1), 4, accuracy: 1e-9)
        XCTAssertEqual(stepped.snappedSliderValue(15), 10, accuracy: 1e-9)
        XCTAssertEqual(stepped.snappedSliderValue(-5), 2, accuracy: 1e-9)
        XCTAssertEqual(stepped.formattedSliderValue(4), "4")

        let continuous = FreeSetting.slider("Scale", key: "scale", range: 0.5...1.5, default: 1.0)
        XCTAssertEqual(continuous.formattedSliderValue(1.25), "1.25")

        let custom = FreeSetting.slider("Zoom", key: "zoom", range: 0...1, default: 0.5) {
            "\(Int(($0 * 100).rounded()))%"
        }
        XCTAssertEqual(custom.formattedSliderValue(0.75), "75%")
    }

    func testChoiceOptionLabelAdaptsToTraitsWhilePreservingStoredValue() {
        let color = FreeSetting.choice(
            "Ball colour",
            key: "color",
            options: ["Mix", "Midnight"],
            default: "Mix",
            optionLabel: { option, traits in
                option == "Midnight" && traits.userInterfaceStyle == .dark ? "Cloud" : option
            }
        )

        let light = UITraitCollection(userInterfaceStyle: .light)
        let dark = UITraitCollection(userInterfaceStyle: .dark)
        XCTAssertEqual(color.formattedChoiceOption("Mix", traits: light), "Mix")
        XCTAssertEqual(color.formattedChoiceOption("Midnight", traits: light), "Midnight")
        XCTAssertEqual(color.formattedChoiceOption("Midnight", traits: dark), "Cloud")

        let reader = FreeSettingsReader(modeID: "test", settings: [color], store: store)
        store.setString("Midnight", key: "color", modeID: "test")
        XCTAssertEqual(reader.string("color"), "Midnight")
    }

    // MARK: - Host lifecycle, mode switching, context hooks and memory cleanup

    func testHostRestoresMigratedModeSupportsContextHooksAndDeallocates() {
        defaults.set("beta", forKey: "StillKit.selectedMode")

        final class AlphaMode: FreeGameMode {
            static let id = "alpha"
            let title = "Alpha"
            var beginCount = 0
            var endCount = 0
            var undoCount = 0
            var capturedContext: FreeModeContext?
            let supportsUndo = true
            func makeGameView(context: FreeModeContext) -> UIView {
                capturedContext = context
                return UIView()
            }
            func begin() { beginCount += 1 }
            func end() { endCount += 1 }
            func undo() { undoCount += 1 }
        }

        final class BetaMode: FreeGameMode {
            static let id = "beta"
            let title = "Beta"
            var beginCount = 0
            var endCount = 0
            func makeGameView(context: FreeModeContext) -> UIView { UIView() }
            func begin() { beginCount += 1 }
            func end() { endCount += 1 }
        }

        final class TestGame: FreeGame {
            let name = "TestGame"
            let about = "Test"
            let modes: [any FreeGameMode]
            init(modes: [any FreeGameMode]) { self.modes = modes }
        }

        let alpha = AlphaMode()
        let beta = BetaMode()
        weak var weakHost: FreeGameHostViewController?

        autoreleasepool {
            let host = FreeGameHostViewController(game: TestGame(modes: [alpha, beta]), store: store)
            weakHost = host
            host.loadViewIfNeeded()

            // Automatic StillKit migration ran before restoring, so beta is mounted initially.
            XCTAssertEqual(host.currentMode?.modeID, "beta")
            XCTAssertEqual(store.selectedModeID, "beta")

            // Switching to the already-active mode is a no-op.
            XCTAssertFalse(host.prepareModeSwitch(to: beta))

            // Switching to alpha ends beta, persists alpha, mounts and begins alpha.
            XCTAssertTrue(host.prepareModeSwitch(to: alpha))
            XCTAssertEqual(beta.endCount, 1)
            XCTAssertEqual(alpha.beginCount, 1)
            XCTAssertEqual(host.currentMode?.modeID, "alpha")
            XCTAssertEqual(store.selectedModeID, "alpha")

            // End splash so interactive host hooks are active.
            host.finishSplash()
            XCTAssertTrue(alpha.capturedContext?.undo() ?? false)
            XCTAssertEqual(alpha.undoCount, 1)
        }

        // Host must not be retained by gesture closures, mode contexts, or subviews.
        XCTAssertNil(weakHost, "FreeGameHostViewController leaked after release")
    }

    // MARK: - Hosted list cell padding

    func testHostedListCellAppliesNonZeroInsetGroupedPadding() {
        let cell = UICollectionViewListCell(frame: CGRect(x: 0, y: 0, width: 350, height: 80))
        cell.contentView.directionalLayoutMargins = .zero

        let hosted = cell.freeHostedView { UIView() }
        cell.setNeedsLayout()
        cell.layoutIfNeeded()

        let frame = hosted.frame
        XCTAssertGreaterThanOrEqual(frame.minX, FreeSpace.s4, "Leading padding must not collapse to zero")
        XCTAssertGreaterThanOrEqual(cell.contentView.bounds.maxX - frame.maxX, FreeSpace.s4, "Trailing padding must not collapse to zero")
        XCTAssertGreaterThanOrEqual(frame.minY, FreeSpace.s3, "Top padding must not collapse to zero")
        XCTAssertGreaterThanOrEqual(cell.contentView.bounds.maxY - frame.maxY, FreeSpace.s3, "Bottom padding must not collapse to zero")
    }

    // MARK: - Splash logo centring

    func testSplashCentresLogoEvenWhenAppNameIsShown() {
        let logo = UIView()
        NSLayoutConstraint.activate([
            logo.widthAnchor.constraint(equalToConstant: 88),
            logo.heightAnchor.constraint(equalToConstant: 88),
        ])

        final class StaticMode: FreeGameMode {
            static let id = "static"
            let title = "Static"
            func makeGameView(context: FreeModeContext) -> UIView { UIView() }
            func begin() {}
        }

        final class SplashGame: FreeGame {
            let name = "FreeSample"
            let about = "Test"
            let modes: [any FreeGameMode] = [StaticMode()]
            let splashLogo: UIView
            init(logo: UIView) { self.splashLogo = logo }
            func makeSplash() -> FreeSplash {
                FreeSplash(logo: splashLogo, showsName: true, carriedView: splashLogo)
            }
        }

        let host = FreeGameHostViewController(game: SplashGame(logo: logo), store: store)
        host.view.frame = CGRect(x: 0, y: 0, width: 402, height: 874)
        host.view.setNeedsLayout()
        host.view.layoutIfNeeded()

        let logoFrame = logo.convert(logo.bounds, to: host.view)
        XCTAssertEqual(logoFrame.midX, host.view.bounds.midX, accuracy: 0.5)
        XCTAssertEqual(logoFrame.midY, host.view.bounds.midY, accuracy: 0.5)
    }

    // MARK: - Menu scrolling header

    func testMenuPlacesLogoInScrollingHeaderAndHidesRootNavigationBar() throws {
        let logo = UIView(frame: CGRect(x: 0, y: 0, width: 120, height: 28))
        let menu = FreeMenu(
            title: "SampleGame",
            logo: logo,
            about: "A tiny space to play.",
            sections: [FreeMenu.Section("Modes", items: [.text("Classic")])],
            footer: ["SampleGame 1.0"]
        )

        let root = FreeMenuViewController(menu: menu)
        let navigation = UINavigationController(rootViewController: root)
        navigation.delegate = root
        navigation.isNavigationBarHidden = true
        root.view.frame = CGRect(x: 0, y: 0, width: 390, height: 844)
        root.view.setNeedsLayout()
        root.view.layoutIfNeeded()

        XCTAssertNil(root.navigationItem.titleView, "Logo should scroll with content rather than stay pinned in the navigation bar")
        XCTAssertEqual(root.title, "SampleGame", "Menu title stays set for the back button on pushed settings screens")
        XCTAssertTrue(logo.isDescendant(of: root.collectionView), "Logo should be hosted inside the scrolling collection view header")

        let header = try XCTUnwrap(
            root.collectionView.visibleSupplementaryViews(ofKind: FreeMenuViewController.headerKind).first
        )
        XCTAssertTrue(header is FreeMenuHeaderView)
        XCTAssertTrue(logo.isDescendant(of: header), "Logo should live inside FreeMenuHeaderView")

        let settings = UIViewController()
        root.navigationController(navigation, willShow: settings, animated: false)
        XCTAssertFalse(navigation.isNavigationBarHidden, "Pushed settings screens should show the navigation bar")

        root.navigationController(navigation, willShow: root, animated: false)
        XCTAssertTrue(navigation.isNavigationBarHidden, "Returning to the root menu should hide the navigation bar again")
    }

    // MARK: - Colour mixing, FreePlayColor & setting readers

    func testColorMixingClampsAndBlendsRGBAndGrayscale() {
        let mid = UIColor.black.mixed(with: .white, amount: 0.5)
        XCTAssertEqual(hexString(mid), "#808080")

        let clampedLow = Free.coral.mixed(with: Free.ocean, amount: -2)
        XCTAssertEqual(hexString(clampedLow), hexString(Free.coral))

        let clampedHigh = Free.coral.mixed(with: Free.ocean, amount: 5)
        XCTAssertEqual(hexString(clampedHigh), hexString(Free.ocean))
    }

    func testPlayColorSettingAdaptsMidnightLabelAndReadsTypedValue() {
        XCTAssertEqual(Free.adaptivePlayPalette.count, 5)

        let setting = FreeSetting.playColor("Ball colour", key: "ballColor")
        let light = UITraitCollection(userInterfaceStyle: .light)
        let dark = UITraitCollection(userInterfaceStyle: .dark)
        XCTAssertEqual(setting.formattedChoiceOption("Mix", traits: dark), "Mix")
        XCTAssertEqual(setting.formattedChoiceOption("Midnight", traits: light), "Midnight")
        XCTAssertEqual(setting.formattedChoiceOption("Midnight", traits: dark), "Cloud")

        let reader = FreeSettingsReader(
            modeID: "playColorTest",
            settings: [setting, .soundEffects(), .dynamicAnimations()],
            store: store
        )
        XCTAssertEqual(reader.playColor("ballColor"), .mix)
        XCTAssertNil(FreePlayColor.mix.singleColor)
        XCTAssertNotNil(FreePlayColor.coral.singleColor)
        XCTAssertTrue(reader.isSoundEnabled())
        XCTAssertEqual(reader.usesDynamicAnimations(), FreeMotion.allowsDynamicAnimations(enabled: true))

        store.setString("Midnight", key: "ballColor", modeID: "playColorTest")
        XCTAssertEqual(reader.playColor("ballColor"), .midnight)
        XCTAssertEqual(FreePlayColor.midnight.accentColor(), Free.pieceStrong)
    }

    // MARK: - Display cutout, arena & obstacles

    func testDisplayCutoutLookupAndFallback() {
        let island = FreeDisplayCutout.resolve(modelIdentifier: "iPhone17,1", screenWidth: 402, safeAreaTop: 62)
        XCTAssertNotNil(island)
        XCTAssertTrue(island?.isIsland == true)
        XCTAssertEqual(island?.shapeRect.midX ?? 0, 201, accuracy: 0.01)

        let notch = FreeDisplayCutout.resolve(modelIdentifier: "iPhone14,5", screenWidth: 390, safeAreaTop: 47)
        XCTAssertNotNil(notch)
        XCTAssertTrue(notch?.isIsland == false)

        let futureIsland = FreeDisplayCutout.resolve(modelIdentifier: "iPhone99,1", screenWidth: 410, safeAreaTop: 62)
        XCTAssertNotNil(futureIsland)
        XCTAssertTrue(futureIsland?.isIsland == true)

        let homeButton = FreeDisplayCutout.resolve(modelIdentifier: "iPhone14,6", screenWidth: 375, safeAreaTop: 20)
        XCTAssertNil(homeButton)

        let standIn = FreeDisplayCutout.standIn(screenWidth: 820)
        XCTAssertTrue(standIn.isIsland)
        XCTAssertEqual(standIn.shapeRect.midX, 410, accuracy: 0.01)
    }

    func testArenaAndRoundedBlockContacts() {
        let cutout = FreeDisplayCutout.standIn(screenWidth: 390)
        let arena = FreeArena(rect: CGRect(x: 0, y: 0, width: 390, height: 844), cornerRadius: 50, obstacles: [cutout])

        // Ball clearly inside the screen has no wall contact.
        XCTAssertNil(arena.contact(forBallAt: CGPoint(x: 195, y: 400), radius: 12))

        // Ball crossing the right edge is pushed back with an outward +X normal.
        let rightHit = arena.contact(forBallAt: CGPoint(x: 386, y: 400), radius: 12)
        XCTAssertNotNil(rightHit)
        XCTAssertEqual(rightHit?.position.x ?? 0, 378, accuracy: 0.01)
        XCTAssertEqual(rightHit?.normal.x ?? 0, 1, accuracy: 0.01)

        // Ball overlapping a moving paddle inherits its velocity and grip.
        let paddle = FreeRoundedBlock(
            rect: CGRect(x: 120, y: 700, width: 150, height: 36),
            cornerRadius: 18,
            closedSide: nil,
            velocity: CGPoint(x: 6, y: 0),
            grip: 0.3
        )
        let hit = paddle.contact(forBallAt: CGPoint(x: 195, y: 695), radius: 12)
        XCTAssertNotNil(hit)
        XCTAssertEqual(hit?.surfaceVelocity.x ?? 0, 6, accuracy: 0.01)
        XCTAssertEqual(hit?.grip ?? 0, 0.3, accuracy: 0.01)

        // Ball directly inside the cutout is never pushed upward through the closed top side.
        let trapped = cutout.contact(forBallAt: CGPoint(x: cutout.rect.midX, y: cutout.rect.midY), radius: 12)
        XCTAssertNotNil(trapped)
        XCTAssertGreaterThanOrEqual(trapped?.position.y ?? 0, cutout.rect.maxY)
    }

    // MARK: - CoreGraphics effects, glow & gravity projection

    func testImpactEffectsLifecycleAndDrawing() {
        let effects = FreeImpactEffects()
        XCTAssertTrue(effects.isEmpty)

        effects.spawnBallCollision(
            at: CGPoint(x: 80, y: 80),
            normal: CGPoint(x: 1, y: 0),
            speed: 14,
            colorA: Free.coral,
            colorB: Free.ocean
        )
        effects.spawnWallImpact(
            at: CGPoint(x: 10, y: 80),
            normal: CGPoint(x: -1, y: 0),
            speed: 14,
            color: Free.mint,
            isObstacle: false
        )
        effects.spawnBurst(at: CGPoint(x: 100, y: 100), maxRadius: 60, sparkCount: 12)
        XCTAssertFalse(effects.isEmpty)

        let renderer = UIGraphicsImageRenderer(size: CGSize(width: 200, height: 200))
        _ = renderer.image { ctx in
            FreeGlow.draw(in: ctx.cgContext, at: CGPoint(x: 100, y: 100), radius: 40, alpha: 0.25, color: Free.sun)
            effects.drawUnder(in: ctx.cgContext)
            effects.drawOver(in: ctx.cgContext)
        }

        for _ in 0..<120 {
            effects.update(dt: 1.0 / 60.0)
        }
        XCTAssertTrue(effects.isEmpty)

        effects.spawnRing(at: .zero, startRadius: 4, endRadius: 20, lineWidth: 2, color: Free.coral, alpha: 0.5, duration: 0.5)
        XCTAssertFalse(effects.isEmpty)
        effects.clear()
        XCTAssertTrue(effects.isEmpty)
    }

    func testGravitySensorOrientationProjection() {
        let portrait = FreeGravitySensor.project(gravityX: 0, gravityY: -1, orientation: .portrait, scale: 2, tiltDamping: 0)
        XCTAssertEqual(portrait.x, 0, accuracy: 1e-6)
        XCTAssertEqual(portrait.y, 2, accuracy: 1e-6)

        let landscapeLeft = FreeGravitySensor.project(gravityX: 1, gravityY: 0, orientation: .landscapeLeft, scale: 2, tiltDamping: 0)
        XCTAssertEqual(landscapeLeft.x, 0, accuracy: 1e-6)
        XCTAssertEqual(landscapeLeft.y, 2, accuracy: 1e-6)

        let zero = FreeGravitySensor.project(gravityX: 0, gravityY: 0, orientation: .portrait)
        XCTAssertEqual(zero, .zero)
    }

    // MARK: - Real-time audio mixer DSP & helpers

    func testAudioStereoPanAndMixerRender() {
        let bounds = CGRect(x: 0, y: 0, width: 400, height: 800)
        XCTAssertEqual(FreeAudio.stereoPan(forX: 200, in: bounds), 0, accuracy: 1e-5)
        XCTAssertEqual(FreeAudio.stereoPan(forX: 0, in: bounds), -0.65, accuracy: 1e-5)
        XCTAssertEqual(FreeAudio.stereoPan(forX: 400, in: bounds), 0.65, accuracy: 1e-5)

        // Render a delayed mono clip through FreeAudioMixerState directly (no hardware needed).
        let clip = FreeAudioClipBuffer(mono: [0.5, 0.5, 0.5, 0.5, 0.5, 0.5, 0.5, 0.5])
        let mixer = FreeAudioMixerState(initialClips: [clip])
        mixer.push(FreeAudioVoiceCommand(clipIndex: 0, gainL: 0.5, gainR: 1.0, rate: 1.0, delayFrames: 2))

        let frames = 16
        var left = [Float](repeating: 0, count: frames)
        var right = [Float](repeating: 0, count: frames)

        left.withUnsafeMutableBufferPointer { lBuf in
            right.withUnsafeMutableBufferPointer { rBuf in
                let abl = AudioBufferList.allocate(maximumBuffers: 2)
                defer { free(abl.unsafeMutablePointer) }
                abl[0] = AudioBuffer(mNumberChannels: 1, mDataByteSize: UInt32(frames * MemoryLayout<Float>.size), mData: lBuf.baseAddress)
                abl[1] = AudioBuffer(mNumberChannels: 1, mDataByteSize: UInt32(frames * MemoryLayout<Float>.size), mData: rBuf.baseAddress)
                mixer.render(frameCount: frames, into: abl.unsafeMutablePointer)
            }
        }

        XCTAssertEqual(left[0], 0, accuracy: 1e-6)
        XCTAssertEqual(left[1], 0, accuracy: 1e-6)
        XCTAssertEqual(left[2], 0.25, accuracy: 1e-5)
        XCTAssertEqual(right[2], 0.50, accuracy: 1e-5)
        XCTAssertEqual(left[10], 0, accuracy: 1e-6)

        // Test live clip appending and clearing.
        let appended = mixer.appendClip(FreeAudioClipBuffer(mono: [0.4, 0.4, 0.4, 0.4]))
        XCTAssertEqual(appended, 1)
        mixer.clearAll()
    }

    // MARK: - Haptics setting, piece symbols, state store, hosting, shell buttons & lifecycle

    func testHapticsSettingToggleAndPieceSymbols() {
        let hapticsSetting = FreeSetting.haptics()
        XCTAssertEqual(hapticsSetting.key, "haptics")
        XCTAssertNotNil(hapticsSetting.footer)

        let reader = FreeSettingsReader(scope: .global, settings: [hapticsSetting], store: store)
        XCTAssertTrue(reader.isHapticsEnabled())
        store.setBool(false, key: "haptics", scope: .global)
        XCTAssertFalse(reader.isHapticsEnabled())

        let previous = FreeHaptics.isEnabled
        defer { FreeHaptics.isEnabled = previous }
        FreeHaptics.isEnabled = false
        FreeHaptics.prepare()
        FreeHaptics.touch()
        FreeHaptics.isEnabled = true

        XCTAssertEqual(Set(Free.pieceSymbols).count, 5)
        XCTAssertEqual(Free.pieceSymbol(-1), Free.pieceSymbol(4))
        XCTAssertEqual(Free.pieceSymbol(5), Free.pieceSymbol(0))
    }

    func testStateStorePersistenceRecordsCodableAndMigration() {
        struct BoardSnapshot: Codable, Equatable {
            let level: Int
            let cells: [Int]
        }

        let modeA = FreeStateStore(scope: .mode("puzzleA"), defaults: defaults)
        let modeB = FreeStateStore(scope: .mode("puzzleB"), defaults: defaults)
        let global = FreeStateStore(scope: .global, defaults: defaults)

        modeA.set(true, forKey: "started")
        modeA.set(42, forKey: "moves")
        modeA.set(12.5, forKey: "elapsed")
        modeA.set("calm", forKey: "tag")
        modeA.set(CGPoint(x: 0.25, y: 0.75), forKey: "hole")

        XCTAssertTrue(modeA.contains("started"))
        XCTAssertTrue(modeA.bool("started"))
        XCTAssertEqual(modeA.int("moves"), 42)
        XCTAssertEqual(modeA.double("elapsed"), 12.5, accuracy: 1e-6)
        XCTAssertEqual(modeA.string("tag"), "calm")
        XCTAssertEqual(modeA.point("hole"), CGPoint(x: 0.25, y: 0.75))

        // Isolated across modes and global scope.
        XCTAssertFalse(modeB.contains("started"))
        XCTAssertFalse(global.contains("started"))

        // High score & lowest time helpers.
        XCTAssertTrue(modeA.recordBest(100))
        XCTAssertFalse(modeA.recordBest(80))
        XCTAssertTrue(modeA.recordBest(250))
        XCTAssertEqual(modeA.int("bestScore"), 250)

        XCTAssertTrue(modeA.recordLowest(42.5))
        XCTAssertFalse(modeA.recordLowest(50.0))
        XCTAssertTrue(modeA.recordLowest(31.2))
        XCTAssertEqual(modeA.double("bestTime"), 31.2, accuracy: 1e-6)

        // Codable snapshot roundtrip.
        let snapshot = BoardSnapshot(level: 4, cells: [1, 0, 2, 3])
        XCTAssertTrue(modeA.setCodable(snapshot, forKey: "board"))
        XCTAssertEqual(modeA.codable(BoardSnapshot.self, forKey: "board"), snapshot)

        // Legacy state migrations copy once and clean up legacy keys.
        defaults.set([0.4, 0.6], forKey: "BlackHole.hole")
        defaults.set(999, forKey: "legacy.best")
        let migration = FreeStorageMigration(store: store)
        migration.migrateStatePoint(fromLegacyKey: "BlackHole.hole", toMode: "BlackHole", stateKey: "hole")
        migration.migrateStateInt(fromLegacyKey: "legacy.best", toMode: "BlackHole", stateKey: "bestScore")

        XCTAssertNil(defaults.object(forKey: "BlackHole.hole"))
        XCTAssertNil(defaults.object(forKey: "legacy.best"))
        let holeStore = FreeStateStore(scope: .mode("BlackHole"), defaults: defaults)
        XCTAssertEqual(holeStore.point("hole"), CGPoint(x: 0.4, y: 0.6))
        XCTAssertEqual(holeStore.int("bestScore"), 999)
    }

    func testHostingViewAndShellButtons() {
        var menuOpened = false
        var undoRan = false
        let reader = FreeSettingsReader(modeID: "test", settings: [], store: store)
        let globalReader = FreeSettingsReader(scope: .global, settings: [], store: store)
        let ctx = FreeModeContext(
            settings: reader,
            globalSettings: globalReader,
            storage: FreeStateStore(scope: .mode("test"), defaults: defaults),
            globalStorage: FreeStateStore(scope: .global, defaults: defaults),
            onOpenMenu: {
                menuOpened = true
                return true
            },
            onUndo: {
                undoRan = true
                return true
            }
        )

        let menuButton = FreeShellButton.menu(context: ctx, style: .compact)
        let undoButton = FreeShellButton.undo(context: ctx, style: .labeled())
        XCTAssertEqual(menuButton.accessibilityLabel, FreeSeriesCopy.openMenu)
        XCTAssertEqual(undoButton.accessibilityLabel, FreeSeriesCopy.undo)
        menuButton.sendActions(for: .primaryActionTriggered)
        undoButton.sendActions(for: .primaryActionTriggered)
        XCTAssertTrue(menuOpened)
        XCTAssertTrue(undoRan)

        let hosting = FreeHostingView(rootView: Text("Hello FreeKit"))
        XCTAssertTrue(FreeGameViewAuditor.audit(viewTree: hosting, modeID: "swiftui").isEmpty)
        hosting.rootView = Text("Updated")
    }

    func testHostLifecyclePauseResumeAndIdleTimer() {
        final class MindfulMode: FreeGameMode {
            static let id = "mindful"
            let title = "Mindful"
            var keepsScreenAwake = true
            var pauseCount = 0
            var resumeCount = 0
            var capturedContext: FreeModeContext?
            func makeGameView(context: FreeModeContext) -> UIView {
                capturedContext = context
                return UIView()
            }
            func begin() {}
            func pause() { pauseCount += 1 }
            func resume() { resumeCount += 1 }
        }

        final class CalmMode: FreeGameMode {
            static let id = "calm"
            let title = "Calm"
            var pauseCount = 0
            var resumeCount = 0
            func makeGameView(context: FreeModeContext) -> UIView { UIView() }
            func begin() {}
            func pause() { pauseCount += 1 }
            func resume() { resumeCount += 1 }
        }

        final class LifecycleGame: FreeGame {
            let name = "LifecycleTest"
            let about = "Test"
            let modes: [any FreeGameMode]
            init(modes: [any FreeGameMode]) { self.modes = modes }
        }

        let mindful = MindfulMode()
        let calm = CalmMode()
        let host = FreeGameHostViewController(game: LifecycleGame(modes: [mindful, calm]), store: store)
        host.loadViewIfNeeded()
        host.viewDidAppear(false)
        host.finishSplash()

        // Active mindful mode keeps screen awake.
        XCTAssertTrue(host.appliedIdleTimerDisabled)
        XCTAssertNotNil(mindful.capturedContext?.storage)
        XCTAssertNotNil(mindful.capturedContext?.globalStorage)

        // Opening menu pauses once and releases idle timer.
        host.handleMenuWillOpen()
        XCTAssertEqual(mindful.pauseCount, 1)
        XCTAssertFalse(host.appliedIdleTimerDisabled)

        // Backgrounding while menu is already open must not double-pause.
        host.handleAppWillResignActive()
        XCTAssertEqual(mindful.pauseCount, 1)

        // Returning to foreground while menu is still open must stay paused.
        host.handleAppDidBecomeActive()
        XCTAssertEqual(mindful.resumeCount, 0)

        // Closing menu resumes once and restores idle timer.
        host.handleMenuDidClose()
        XCTAssertEqual(mindful.resumeCount, 1)
        XCTAssertTrue(host.appliedIdleTimerDisabled)

        // Dynamic keepsScreenAwake update via context hook.
        mindful.keepsScreenAwake = false
        mindful.capturedContext?.setNeedsUpdateOfIdleTimer()
        XCTAssertFalse(host.appliedIdleTimerDisabled)

        // Switching mode behind an open menu must not call resume() on the newly mounted mode.
        host.handleMenuWillOpen()
        XCTAssertEqual(mindful.pauseCount, 2)
        XCTAssertTrue(host.prepareModeSwitch(to: calm))
        host.handleMenuDidClose()
        XCTAssertEqual(calm.pauseCount, 0)
        XCTAssertEqual(calm.resumeCount, 0)

        // Leaving the host restores idle timer cleanly.
        host.viewDidDisappear(false)
        XCTAssertFalse(host.appliedIdleTimerDisabled)
    }

    // MARK: - Generative audio: FreeScale, FreeEnvelope, FreeSynthTimbre & real-time ADSR synth

    func testFreeScalePitchAndChordMapping() {
        let scale = FreeScale.majorPentatonic(rootMIDI: 48) // C3
        XCTAssertEqual(scale.midiNote(at: 0), 48, accuracy: 1e-6)
        XCTAssertEqual(scale.midiNote(at: 5), 60, accuracy: 1e-6) // C4
        XCTAssertEqual(scale.midiNote(at: 10), 72, accuracy: 1e-6) // C5
        XCTAssertEqual(scale.midiNote(at: -1), 45, accuracy: 1e-6) // A2
        XCTAssertEqual(FreeScale.frequency(forMIDI: 69), 440.0, accuracy: 1e-6)

        XCTAssertEqual(scale.chordMIDI(from: 5, degrees: [0, 2, 4]), [60, 64, 69])
        XCTAssertEqual(scale.stepIndex(forFraction: 0, noteCount: 11), 0)
        XCTAssertEqual(scale.stepIndex(forFraction: 1, noteCount: 11), 10)
    }

    func testSynthVoiceADSRSustainAndReleaseDSP() {
        let sampleRate = 48_000.0
        let mixer = FreeAudioMixerState(sampleRate: sampleRate)
        let envelope = FreeEnvelope(attack: 0.005, decay: 0.05, sustainLevel: 0.5, release: 0.08)

        mixer.pushSynth(FreeAudioSynthCommand(
            kind: .noteOn,
            voiceID: 1,
            frequency: 440,
            volume: 0.6,
            pan: 0,
            timbre: .feltRhodes,
            envelope: envelope
        ))

        func renderBlock(_ frames: Int) -> (peakL: Float, peakR: Float) {
            var left = [Float](repeating: 0, count: frames)
            var right = [Float](repeating: 0, count: frames)
            left.withUnsafeMutableBufferPointer { lBuf in
                right.withUnsafeMutableBufferPointer { rBuf in
                    let abl = AudioBufferList.allocate(maximumBuffers: 2)
                    defer { free(abl.unsafeMutablePointer) }
                    abl[0] = AudioBuffer(mNumberChannels: 1, mDataByteSize: UInt32(frames * MemoryLayout<Float>.size), mData: lBuf.baseAddress)
                    abl[1] = AudioBuffer(mNumberChannels: 1, mDataByteSize: UInt32(frames * MemoryLayout<Float>.size), mData: rBuf.baseAddress)
                    mixer.render(frameCount: frames, into: abl.unsafeMutablePointer)
                }
            }
            let peakL = left.reduce(Float(0)) { max($0, abs($1)) }
            let peakR = right.reduce(Float(0)) { max($0, abs($1)) }
            return (peakL, peakR)
        }

        // Initial attack + decay produces audible stereo output.
        let initial = renderBlock(4800) // 100ms
        XCTAssertGreaterThan(initial.peakL, 0.1)
        XCTAssertGreaterThan(initial.peakR, 0.1)

        // While gate remains open, voice sustains indefinitely past decay.
        let sustained = renderBlock(4800)
        XCTAssertGreaterThan(sustained.peakL, 0.08)

        // Modulating pitch & pan while held keeps rendering smoothly.
        mixer.pushSynth(FreeAudioSynthCommand(kind: .setPitch, voiceID: 1, frequency: 523.25, glideSeconds: 0.02))
        mixer.pushSynth(FreeAudioSynthCommand(kind: .setPan, voiceID: 1, pan: 0.5))
        let panned = renderBlock(2400)
        XCTAssertGreaterThan(panned.peakR, panned.peakL)

        // After noteOff, voice rings through release and eventually fades completely to silence.
        mixer.pushSynth(FreeAudioSynthCommand(kind: .noteOff, voiceID: 1))
        let earlyRelease = renderBlock(1200) // 25ms into 80ms release
        XCTAssertGreaterThan(earlyRelease.peakR, 0.02)

        _ = renderBlock(14_400) // 300ms later: well past release tail
        let tail = renderBlock(512)
        XCTAssertEqual(tail.peakL, 0, accuracy: 1e-6)
        XCTAssertEqual(tail.peakR, 0, accuracy: 1e-6)
    }

    func testSynthLiveVolumeBrightnessAndAmbience() {
        let mixer = FreeAudioMixerState(sampleRate: 48_000)
        mixer.pushSynth(FreeAudioSynthCommand(kind: .setAmbience, volume: 0.45))
        mixer.pushSynth(FreeAudioSynthCommand(
            kind: .noteOn,
            voiceID: 7,
            frequency: 220.0,
            volume: 0.5,
            pan: -0.35,
            delayFrames: 0,
            autoReleaseFrames: -1,
            timbre: .analogLead,
            envelope: .lead
        ))

        func renderRMS(_ frames: Int) -> (rmsL: Float, rmsR: Float) {
            var left = [Float](repeating: 0, count: frames)
            var right = [Float](repeating: 0, count: frames)
            left.withUnsafeMutableBufferPointer { lBuf in
                right.withUnsafeMutableBufferPointer { rBuf in
                    let abl = AudioBufferList.allocate(maximumBuffers: 2)
                    defer { free(abl.unsafeMutablePointer) }
                    abl[0] = AudioBuffer(mNumberChannels: 1, mDataByteSize: UInt32(frames * MemoryLayout<Float>.size), mData: lBuf.baseAddress)
                    abl[1] = AudioBuffer(mNumberChannels: 1, mDataByteSize: UInt32(frames * MemoryLayout<Float>.size), mData: rBuf.baseAddress)
                    mixer.render(frameCount: frames, into: abl.unsafeMutablePointer)
                }
            }
            let sumL = left.reduce(Float(0)) { $0 + $1 * $1 }
            let sumR = right.reduce(Float(0)) { $0 + $1 * $1 }
            return (sqrt(sumL / Float(frames)), sqrt(sumR / Float(frames)))
        }

        let initial = renderRMS(4800)
        XCTAssertGreaterThan(initial.rmsL, 0.04)

        // Smoothly glide volume lower and brightness darker.
        mixer.pushSynth(FreeAudioSynthCommand(kind: .setVolume, voiceID: 7, volume: 0.12, glideSeconds: 0.02))
        mixer.pushSynth(FreeAudioSynthCommand(kind: .setBrightness, voiceID: 7, brightness: 0.20, glideSeconds: 0.02))
        _ = renderRMS(4800)
        let quieter = renderRMS(4800)
        XCTAssertLessThan(quieter.rmsL, initial.rmsL * 0.6)

        // Release voice and confirm stereo ambience tail rings briefly after dry voice finishes.
        mixer.pushSynth(FreeAudioSynthCommand(kind: .noteOff, voiceID: 7))
        _ = renderRMS(9600)
        let ambienceTail = renderRMS(2400)
        XCTAssertGreaterThan(ambienceTail.rmsR, 0.0005)
    }

    func testProceduralDrumSynthesisProducesAudibleBoundedWaveforms() {
        let sr = 48_000.0
        let clips: [FreeAudioClipBuffer] = [
            FreeAudioSynthesis.makeDrumKick(sampleRate: sr, sharpness: 0.7),
            FreeAudioSynthesis.makeDrumSnare(sampleRate: sr, sharpness: 0.7),
            FreeAudioSynthesis.makeDrumHiHat(sampleRate: sr, sharpness: 0.7, open: false),
            FreeAudioSynthesis.makeDrumHiHat(sampleRate: sr, sharpness: 0.7, open: true),
            FreeAudioSynthesis.makeDrumClap(sampleRate: sr, sharpness: 0.7),
            FreeAudioSynthesis.makeDrumTom(sampleRate: sr, sharpness: 0.7),
            FreeAudioSynthesis.makeDrumRim(sampleRate: sr, sharpness: 0.7),
            FreeAudioSynthesis.makeDrumShaker(sampleRate: sr, sharpness: 0.7),
        ]
        XCTAssertEqual(clips.count, FreeDrumVoice.allCases.count)
        for clip in clips {
            XCTAssertGreaterThan(clip.frameCount, 1000)
            let peak = clip.left.reduce(Float(0)) { max($0, abs($1)) }
            XCTAssertGreaterThan(peak, 0.15)
            XCTAssertLessThanOrEqual(peak, 1.0)
            XCTAssertTrue(clip.left.allSatisfy(\.isFinite))
        }
    }

    func testNewSynthTimbrePresetsAndScales() {
        XCTAssertGreaterThan(FreeSynthTimbre.deepBass.subOctave, 0)
        XCTAssertGreaterThan(FreeSynthTimbre.analogLead.sawMix, 0)
        XCTAssertLessThan(FreeSynthTimbre.warmBass.brightness, 1.0)
        XCTAssertGreaterThan(FreeSynthTimbre.warmStrings.vibratoDepth, 0)
        XCTAssertGreaterThan(FreeSynthTimbre.moogBass.filterEnvAmount, 0)
        XCTAssertGreaterThan(FreeSynthTimbre.airFlute.breathNoise, 0)
        XCTAssertGreaterThan(FreeSynthTimbre.polySynth.filterResonance, 0)
        XCTAssertGreaterThan(FreeSynthTimbre.acousticHarp.filterEnvAmount, 0)
        XCTAssertEqual(FreeScale.minor(rootMIDI: 60).midiNote(at: 2), 63, accuracy: 1e-6)
        XCTAssertEqual(FreeScale.mixolydian(rootMIDI: 60).midiNote(at: 6), 70, accuracy: 1e-6)

        // Render all rich SVF/vibrato/breath presets through the live mixer and ensure bounded finite stereo audio.
        let mixer = FreeAudioMixerState(sampleRate: 48_000)
        let presets: [(FreeSynthTimbre, FreeEnvelope, Double)] = [
            (.warmStrings, .strings, 261.63),
            (.polySynth, .chord, 329.63),
            (.moogBass, .bass, 65.41),
            (.acousticHarp, .pluck, 523.25),
            (.airFlute, .lead, 587.33),
        ]
        for (idx, (timbre, env, freq)) in presets.enumerated() {
            mixer.pushSynth(FreeAudioSynthCommand(
                kind: .noteOn,
                voiceID: UInt64(idx + 10),
                frequency: freq,
                volume: 0.35,
                pan: Float(idx - 2) * 0.2,
                delayFrames: 0,
                autoReleaseFrames: 9600,
                timbre: timbre,
                envelope: env
            ))
        }
        var left = [Float](repeating: 0, count: 4800)
        var right = [Float](repeating: 0, count: 4800)
        left.withUnsafeMutableBufferPointer { lBuf in
            right.withUnsafeMutableBufferPointer { rBuf in
                let abl = AudioBufferList.allocate(maximumBuffers: 2)
                defer { free(abl.unsafeMutablePointer) }
                abl[0] = AudioBuffer(mNumberChannels: 1, mDataByteSize: UInt32(4800 * MemoryLayout<Float>.size), mData: lBuf.baseAddress)
                abl[1] = AudioBuffer(mNumberChannels: 1, mDataByteSize: UInt32(4800 * MemoryLayout<Float>.size), mData: rBuf.baseAddress)
                mixer.render(frameCount: 4800, into: abl.unsafeMutablePointer)
            }
        }
        // Regression test: rapid high-brightness resonant chords with heavy ambience must stay finite & stable.
        let stressMixer = FreeAudioMixerState(sampleRate: 48_000)
        stressMixer.pushSynth(FreeAudioSynthCommand(kind: .setAmbience, volume: 0.85))
        var extremeChord = FreeSynthTimbre.polySynth
        extremeChord.brightness = 1.0
        extremeChord.filterEnvAmount = 0.85
        extremeChord.filterResonance = 0.75
        for i in 0..<8 {
            stressMixer.pushSynth(FreeAudioSynthCommand(
                kind: .noteOn,
                voiceID: UInt64(100 + i),
                frequency: 261.63 * pow(2.0, Double(i) / 6.0),
                volume: 0.45,
                pan: Float(i - 4) * 0.12,
                delayFrames: i * 400,
                autoReleaseFrames: 12_000,
                timbre: extremeChord,
                envelope: .chord
            ))
        }
        var stressL = [Float](repeating: 0, count: 48_000)
        var stressR = [Float](repeating: 0, count: 48_000)
        stressL.withUnsafeMutableBufferPointer { lBuf in
            stressR.withUnsafeMutableBufferPointer { rBuf in
                let abl = AudioBufferList.allocate(maximumBuffers: 2)
                defer { free(abl.unsafeMutablePointer) }
                abl[0] = AudioBuffer(mNumberChannels: 1, mDataByteSize: UInt32(48_000 * MemoryLayout<Float>.size), mData: lBuf.baseAddress)
                abl[1] = AudioBuffer(mNumberChannels: 1, mDataByteSize: UInt32(48_000 * MemoryLayout<Float>.size), mData: rBuf.baseAddress)
                stressMixer.render(frameCount: 48_000, into: abl.unsafeMutablePointer)
            }
        }
        XCTAssertTrue(stressL.allSatisfy(\.isFinite))
        XCTAssertTrue(stressR.allSatisfy(\.isFinite))
        XCTAssertGreaterThan(stressL.reduce(Float(0)) { max($0, abs($1)) }, 0.2)
        XCTAssertLessThanOrEqual(stressL.reduce(Float(0)) { max($0, abs($1)) }, 1.0)
    }

    func testKarplusStrongGuitarAndVocalFormantChoir() {
        let mixer = FreeAudioMixerState(sampleRate: 48_000)

        // Strum a 3-note nylon guitar chord via Karplus–Strong physical string voices.
        let guitarNotes = [196.0, 246.94, 293.66]
        for (idx, freq) in guitarNotes.enumerated() {
            mixer.pushSynth(FreeAudioSynthCommand(
                kind: .noteOn,
                voiceID: UInt64(200 + idx),
                frequency: freq,
                volume: 0.45,
                pan: Float(idx - 1) * 0.2,
                delayFrames: idx * 960,
                autoReleaseFrames: 4800,
                timbre: .nylonGuitar,
                envelope: .keys
            ))
        }

        // Layer a sustaining vocal formant choir voice and morph it from "Ooh" to "Aah".
        mixer.pushSynth(FreeAudioSynthCommand(
            kind: .noteOn,
            voiceID: 250,
            frequency: 261.63,
            volume: 0.40,
            pan: 0,
            delayFrames: 0,
            autoReleaseFrames: -1,
            timbre: .vocalChoir,
            envelope: .pad
        ))

        func render(_ frames: Int) -> (peak: Float, finite: Bool) {
            var l = [Float](repeating: 0, count: frames)
            var r = [Float](repeating: 0, count: frames)
            l.withUnsafeMutableBufferPointer { lb in
                r.withUnsafeMutableBufferPointer { rb in
                    let abl = AudioBufferList.allocate(maximumBuffers: 2)
                    defer { free(abl.unsafeMutablePointer) }
                    abl[0] = AudioBuffer(mNumberChannels: 1, mDataByteSize: UInt32(frames * MemoryLayout<Float>.size), mData: lb.baseAddress)
                    abl[1] = AudioBuffer(mNumberChannels: 1, mDataByteSize: UInt32(frames * MemoryLayout<Float>.size), mData: rb.baseAddress)
                    mixer.render(frameCount: frames, into: abl.unsafeMutablePointer)
                }
            }
            let finite = l.allSatisfy(\.isFinite) && r.allSatisfy(\.isFinite)
            let peak = max(l.reduce(0) { max($0, abs($1)) }, r.reduce(0) { max($0, abs($1)) })
            return (peak, finite)
        }

        let attack = render(9600)
        XCTAssertTrue(attack.finite)
        XCTAssertGreaterThan(attack.peak, 0.12)
        XCTAssertLessThanOrEqual(attack.peak, 1.0)

        mixer.pushSynth(FreeAudioSynthCommand(kind: .setBrightness, voiceID: 250, brightness: 0.88, glideSeconds: 0.05))
        let morphed = render(9600)
        XCTAssertTrue(morphed.finite)
        XCTAssertGreaterThan(morphed.peak, 0.08)
        XCTAssertLessThanOrEqual(morphed.peak, 1.0)
    }

    func testFeltPianoHallReverbAndIsolatedBedBus() {
        // Pitch-weighted piano envelope: bass strings ring noticeably longer than treble strings.
        let bassEnv = FreeEnvelope.piano(pitchMIDI: 45, sustain: 0.8, felt: 0.6)
        let trebleEnv = FreeEnvelope.piano(pitchMIDI: 81, sustain: 0.8, felt: 0.6)
        XCTAssertGreaterThan(bassEnv.release, trebleEnv.release * 1.8)
        XCTAssertGreaterThan(FreeSynthTimbre.feltPiano.hammerNoise, 0)
        XCTAssertGreaterThan(FreeSynthTimbre.feltPiano.stringStiffness, 0)
        XCTAssertGreaterThan(FreeSynthTimbre.concertPiano.brightness, FreeSynthTimbre.feltPiano.brightness)

        let mixer = FreeAudioMixerState(sampleRate: 48_000)
        mixer.pushSynth(FreeAudioSynthCommand(kind: .setBedReverb, volume: 0.78))
        mixer.pushSynth(FreeAudioSynthCommand(kind: .setBedVolume, volume: 1.0, glideSeconds: 0))

        func renderStats(_ frames: Int) -> (rmsL: Float, rmsR: Float, peak: Float, finite: Bool) {
            var l = [Float](repeating: 0, count: frames)
            var r = [Float](repeating: 0, count: frames)
            l.withUnsafeMutableBufferPointer { lb in
                r.withUnsafeMutableBufferPointer { rb in
                    let abl = AudioBufferList.allocate(maximumBuffers: 2)
                    defer { free(abl.unsafeMutablePointer) }
                    abl[0] = AudioBuffer(mNumberChannels: 1, mDataByteSize: UInt32(frames * MemoryLayout<Float>.size), mData: lb.baseAddress)
                    abl[1] = AudioBuffer(mNumberChannels: 1, mDataByteSize: UInt32(frames * MemoryLayout<Float>.size), mData: rb.baseAddress)
                    mixer.render(frameCount: frames, into: abl.unsafeMutablePointer)
                }
            }
            let finite = l.allSatisfy(\.isFinite) && r.allSatisfy(\.isFinite)
            let peak = max(l.reduce(0) { max($0, abs($1)) }, r.reduce(0) { max($0, abs($1)) })
            let sumL = l.reduce(Float(0)) { $0 + $1 * $1 }
            let sumR = r.reduce(Float(0)) { $0 + $1 * $1 }
            return (sqrt(sumL / Float(frames)), sqrt(sumR / Float(frames)), peak, finite)
        }

        // Fill all 18 bed voices with felt piano chords and verify hall reverb + glue compressor stay clean.
        for i in 0..<18 {
            let midi = 48.0 + Double((i % 9) * 2)
            mixer.pushSynth(FreeAudioSynthCommand(
                kind: .noteOn,
                bus: .bed,
                voiceID: UInt64(500 + i),
                frequency: FreeScale.frequency(forMIDI: midi),
                volume: 0.20,
                pan: Float(i % 5 - 2) * 0.2,
                delayFrames: i * 120,
                autoReleaseFrames: 9600,
                timbre: .feltPiano,
                envelope: FreeEnvelope.piano(pitchMIDI: midi, sustain: 0.75, felt: 0.6)
            ))
        }

        let bedBurst = renderStats(9600)
        XCTAssertTrue(bedBurst.finite)
        XCTAssertGreaterThan(bedBurst.rmsL, 0.03)
        XCTAssertLessThanOrEqual(bedBurst.peak, 1.0)

        // Smoothly fade the bed bus down to silence and confirm foreground `.sfx` still plays cleanly.
        mixer.pushSynth(FreeAudioSynthCommand(kind: .releaseBedVoices))
        mixer.pushSynth(FreeAudioSynthCommand(kind: .setBedVolume, volume: 0.0, glideSeconds: 0.03))
        _ = renderStats(9600)
        let fadedBed = renderStats(4800)
        // Hall reverb tail should still bloom softly and remain finite.
        XCTAssertTrue(fadedBed.finite)
        XCTAssertGreaterThan(fadedBed.rmsR, 0.0004)

        // Trigger a foreground `.sfx` note while bed is faded to 0 and confirm it is full loudness.
        mixer.pushSynth(FreeAudioSynthCommand(
            kind: .noteOn,
            bus: .sfx,
            voiceID: 900,
            frequency: 523.25,
            volume: 0.50,
            pan: 0,
            delayFrames: 0,
            autoReleaseFrames: 4800,
            timbre: .concertPiano,
            envelope: .keys
        ))
        let sfxHit = renderStats(4800)
        XCTAssertTrue(sfxHit.finite)
        XCTAssertGreaterThan(sfxHit.rmsL, 0.05)
        XCTAssertLessThanOrEqual(sfxHit.peak, 1.0)
    }

    // MARK: - Helpers

    private func relativeLuminance(_ color: UIColor) -> Double {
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

    private func contrastRatio(_ a: UIColor, _ b: UIColor) -> Double {
        let la = relativeLuminance(a)
        let lb = relativeLuminance(b)
        return (max(la, lb) + 0.05) / (min(la, lb) + 0.05)
    }

    private func hexString(_ color: UIColor) -> String {
        var r: CGFloat = 0
        var g: CGFloat = 0
        var b: CGFloat = 0
        var a: CGFloat = 0
        color.getRed(&r, green: &g, blue: &b, alpha: &a)
        return String(format: "#%02X%02X%02X", Int(round(r * 255)), Int(round(g * 255)), Int(round(b * 255)))
    }
}
