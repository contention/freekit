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
            "shell.action.undo",
            "shell.action.settings",
            "shell.action.newGame",
            "shell.action.clearBoard",
            "shell.action.cancel",
            "setting.sound.title",
            "setting.sound.footer",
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
