import UIKit

// MARK: - Adaptive play-colour choice

/// User-selectable colour option built around FreeKit's adaptive five-colour play palette.
///
/// Pair with `FreeSetting.playColor(...)` and `FreeSettingsReader.playColor(_:)`.
/// `.midnight` resolves to `Free.pieceStrong` (Midnight in light mode, Cloud in dark mode)
/// and displays as `"Cloud"` in dark mode so settings copy always matches the canvas.
public enum FreePlayColor: String, CaseIterable, Sendable {
    case mix = "Mix"
    case coral = "Coral"
    case sun = "Sun"
    case mint = "Mint"
    case ocean = "Ocean"
    case midnight = "Midnight"

    /// The five single-colour options (excluding `.mix`).
    public static let singleCases: [FreePlayColor] = [.coral, .sun, .mint, .ocean, .midnight]

    /// The five adaptive FreeKit play colours (`Free.adaptivePlayPalette`).
    public static var palette: [UIColor] { Free.adaptivePlayPalette }

    /// The single colour represented by this option, or `nil` for `.mix`.
    public var singleColor: UIColor? {
        switch self {
        case .mix:      nil
        case .coral:    Free.coral
        case .sun:      Free.sun
        case .mint:     Free.mint
        case .ocean:    Free.ocean
        case .midnight: Free.pieceStrong
        }
    }

    /// Accent colour for mode-level glows and guides not tied to a single piece.
    /// Returns `singleColor` when a single hue is selected, or `fallback` in `.mix` mode.
    public func accentColor(fallback: UIColor = Free.pieceMid) -> UIColor {
        singleColor ?? fallback
    }

    /// Display title for settings lists, adapting `.midnight` to `"Cloud"` in dark mode.
    public func displayName(for traits: UITraitCollection) -> String {
        if self == .midnight, traits.userInterfaceStyle == .dark {
            return "Cloud"
        }
        return rawValue
    }
}

// MARK: - Declarative mode settings

/// One configurable setting of a `FreeGameMode`.
///
/// The host builds an inset-grouped settings list from a mode's `[FreeSetting]`, applies
/// every change live (no Save button), and persists values on the device in `UserDefaults`.
public struct FreeSetting: Sendable {
    enum Kind: Sendable {
        case toggle(defaultValue: Bool)
        case choice(options: [String], defaultValue: String,
                    optionLabel: (@Sendable (String, UITraitCollection) -> String)?)
        case stepper(range: ClosedRange<Int>, step: Int, defaultValue: Int)
        case slider(range: ClosedRange<Double>, step: Double?, defaultValue: Double,
                    valueLabel: (@Sendable (Double) -> String)?)
    }

    public let key: String
    public let title: String
    public let footer: String?
    let kind: Kind

    private init(key: String, title: String, footer: String? = nil, kind: Kind) {
        self.key = key
        self.title = title
        self.footer = footer
        self.kind = kind
    }

    /// A boolean switch.
    public static func toggle(_ title: String, key: String, default defaultValue: Bool,
                              footer: String? = nil) -> FreeSetting {
        FreeSetting(key: key, title: title, footer: footer, kind: .toggle(defaultValue: defaultValue))
    }

    /// Standard toggle for `.ambient` sound effects, with consistent series copy and footer.
    public static func soundEffects(key: String = "sound", default defaultValue: Bool = true) -> FreeSetting {
        .toggle(
            FreeSeriesCopy.settingSoundTitle,
            key: key,
            default: defaultValue,
            footer: FreeSeriesCopy.settingSoundFooter
        )
    }

    /// Standard toggle for tactile `FreeHaptics`, with consistent series copy and footer.
    public static func haptics(key: String = "haptics", default defaultValue: Bool = true) -> FreeSetting {
        .toggle(
            FreeSeriesCopy.settingHapticsTitle,
            key: key,
            default: defaultValue,
            footer: FreeSeriesCopy.settingHapticsFooter
        )
    }

    /// Standard toggle for celebratory/dynamic animations, with consistent series copy and footer.
    public static func dynamicAnimations(key: String = "dynamicAnimations", default defaultValue: Bool = true) -> FreeSetting {
        .toggle(
            FreeSeriesCopy.settingDynamicAnimationsTitle,
            key: key,
            default: defaultValue,
            footer: FreeSeriesCopy.settingDynamicAnimationsFooter
        )
    }

    /// Standard choice setting for picking from FreeKit's adaptive five-colour play palette
    /// (with an optional `"Mix"` option). Automatically adapts `"Midnight"` to `"Cloud"` in
    /// dark mode while keeping the persisted value stable.
    public static func playColor(
        _ title: String = "Colour",
        key: String = "color",
        includesMix: Bool = true,
        default defaultValue: FreePlayColor = .mix,
        footer: String? = nil
    ) -> FreeSetting {
        let cases = includesMix ? FreePlayColor.allCases : FreePlayColor.singleCases
        let resolvedDefault = cases.contains(defaultValue) ? defaultValue : (cases.first ?? .coral)
        return .choice(
            title,
            key: key,
            options: cases.map(\.rawValue),
            default: resolvedDefault.rawValue,
            footer: footer,
            optionLabel: { option, traits in
                (FreePlayColor(rawValue: option) ?? resolvedDefault).displayName(for: traits)
            }
        )
    }

    /// One selection from a fixed list of options.
    ///
    /// Pass `optionLabel` to customise how each option is titled for the current traits
    /// (for example, adapting a colour name between light and dark mode) while keeping
    /// the stored option value stable.
    public static func choice(_ title: String, key: String, options: [String],
                              default defaultValue: String,
                              footer: String? = nil,
                              optionLabel: (@Sendable (String, UITraitCollection) -> String)? = nil) -> FreeSetting {
        FreeSetting(key: key, title: title, footer: footer,
                    kind: .choice(options: options, defaultValue: defaultValue, optionLabel: optionLabel))
    }

    /// A whole-number stepper within `range`.
    public static func stepper(_ title: String, key: String, range: ClosedRange<Int>,
                               step: Int = 1, default defaultValue: Int,
                               footer: String? = nil) -> FreeSetting {
        let safeStep = max(1, step)
        let clamped = min(max(defaultValue, range.lowerBound), range.upperBound)
        return FreeSetting(key: key, title: title, footer: footer,
                           kind: .stepper(range: range, step: safeStep, defaultValue: clamped))
    }

    /// A slider within `range`. Pass `step` (for example `1`) for discrete increments.
    public static func slider(_ title: String, key: String, range: ClosedRange<Double>,
                              step: Double? = nil, default defaultValue: Double,
                              footer: String? = nil,
                              valueLabel: (@Sendable (Double) -> String)? = nil) -> FreeSetting {
        let clamped = min(max(defaultValue, range.lowerBound), range.upperBound)
        return FreeSetting(key: key, title: title, footer: footer,
                           kind: .slider(range: range, step: step, defaultValue: clamped, valueLabel: valueLabel))
    }

    func formattedChoiceOption(_ option: String, traits: UITraitCollection) -> String {
        guard case .choice(_, _, let optionLabel) = kind, let optionLabel else { return option }
        return optionLabel(option, traits)
    }

    func formattedSliderValue(_ value: Double) -> String {
        guard case .slider(_, let step, _, let label) = kind else { return "\(value)" }
        if let label { return label(value) }
        if let step, step >= 1, step.rounded() == step {
            return "\(Int(value.rounded()))"
        }
        return String(format: "%.2f", value)
    }

    func snappedSliderValue(_ raw: Double) -> Double {
        guard case .slider(let range, let step, _, _) = kind else { return raw }
        var value = min(max(raw, range.lowerBound), range.upperBound)
        if let step, step > 0 {
            let steps = ((value - range.lowerBound) / step).rounded()
            value = range.lowerBound + steps * step
            value = min(max(value, range.lowerBound), range.upperBound)
        }
        return value
    }
}

// MARK: - Persistence store (internal)

enum FreeSettingsScope: Equatable {
    case global
    case mode(String)

    var debugDescription: String {
        switch self {
        case .global: "global settings"
        case .mode(let id): "mode '\(id)'"
        }
    }
}

final class FreeSettingsStore {
    static let selectedModeKey = "FreeKit.selectedMode"
    static let legacyStillSelectedModeKey = "StillKit.selectedMode"

    let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    static func globalStorageKey(settingKey: String) -> String {
        "FreeKit.global.\(settingKey)"
    }

    static func storageKey(modeID: String, settingKey: String) -> String {
        "FreeKit.mode.\(modeID).\(settingKey)"
    }

    static func storageKey(scope: FreeSettingsScope, settingKey: String) -> String {
        switch scope {
        case .global: globalStorageKey(settingKey: settingKey)
        case .mode(let modeID): storageKey(modeID: modeID, settingKey: settingKey)
        }
    }

    static func legacyStillStorageKey(modeID: String, settingKey: String) -> String {
        "StillKit.mode.\(modeID).\(settingKey)"
    }

    /// Idempotently copies any saved `StillKit.*` selected mode and setting values for
    /// `modes` into `FreeKit.*`, removing the legacy keys once copied. Never overwrites
    /// an existing `FreeKit.*` value.
    @MainActor
    func migrateFromStillKit(modes: [any FreeGameMode]) {
        if selectedModeID == nil,
           let legacyMode = defaults.string(forKey: Self.legacyStillSelectedModeKey) {
            selectedModeID = legacyMode
            defaults.removeObject(forKey: Self.legacyStillSelectedModeKey)
        }

        for mode in modes {
            let modeID = mode.modeID
            for setting in mode.settings {
                let destination = Self.storageKey(modeID: modeID, settingKey: setting.key)
                let legacy = Self.legacyStillStorageKey(modeID: modeID, settingKey: setting.key)
                guard defaults.object(forKey: destination) == nil,
                      let value = defaults.object(forKey: legacy) else { continue }
                defaults.set(value, forKey: destination)
                defaults.removeObject(forKey: legacy)
            }
        }
    }

    var selectedModeID: String? {
        get { defaults.string(forKey: Self.selectedModeKey) }
        set {
            if let newValue {
                defaults.set(newValue, forKey: Self.selectedModeKey)
            } else {
                defaults.removeObject(forKey: Self.selectedModeKey)
            }
        }
    }

    func bool(for setting: FreeSetting, scope: FreeSettingsScope) -> Bool {
        let key = Self.storageKey(scope: scope, settingKey: setting.key)
        if defaults.object(forKey: key) != nil {
            return defaults.bool(forKey: key)
        }
        if case .toggle(let defaultValue) = setting.kind { return defaultValue }
        return false
    }

    func bool(for setting: FreeSetting, modeID: String) -> Bool {
        bool(for: setting, scope: .mode(modeID))
    }

    func setBool(_ value: Bool, key settingKey: String, scope: FreeSettingsScope) {
        defaults.set(value, forKey: Self.storageKey(scope: scope, settingKey: settingKey))
    }

    func setBool(_ value: Bool, key settingKey: String, modeID: String) {
        setBool(value, key: settingKey, scope: .mode(modeID))
    }

    func string(for setting: FreeSetting, scope: FreeSettingsScope) -> String {
        let key = Self.storageKey(scope: scope, settingKey: setting.key)
        if case .choice(let options, let defaultValue, _) = setting.kind {
            if let stored = defaults.string(forKey: key), options.contains(stored) {
                return stored
            }
            return defaultValue
        }
        return defaults.string(forKey: key) ?? ""
    }

    func string(for setting: FreeSetting, modeID: String) -> String {
        string(for: setting, scope: .mode(modeID))
    }

    func setString(_ value: String, key settingKey: String, scope: FreeSettingsScope) {
        defaults.set(value, forKey: Self.storageKey(scope: scope, settingKey: settingKey))
    }

    func setString(_ value: String, key settingKey: String, modeID: String) {
        setString(value, key: settingKey, scope: .mode(modeID))
    }

    func int(for setting: FreeSetting, scope: FreeSettingsScope) -> Int {
        let key = Self.storageKey(scope: scope, settingKey: setting.key)
        switch setting.kind {
        case .stepper(let range, _, let defaultValue):
            if let stored = defaults.object(forKey: key) as? NSNumber {
                return min(max(stored.intValue, range.lowerBound), range.upperBound)
            }
            return defaultValue
        case .slider(let range, _, let defaultValue, _):
            let raw = (defaults.object(forKey: key) as? NSNumber)?.doubleValue ?? defaultValue
            let clamped = min(max(raw, range.lowerBound), range.upperBound)
            return Int(setting.snappedSliderValue(clamped).rounded())
        default:
            return defaults.integer(forKey: key)
        }
    }

    func int(for setting: FreeSetting, modeID: String) -> Int {
        int(for: setting, scope: .mode(modeID))
    }

    func setInt(_ value: Int, key settingKey: String, scope: FreeSettingsScope) {
        defaults.set(value, forKey: Self.storageKey(scope: scope, settingKey: settingKey))
    }

    func setInt(_ value: Int, key settingKey: String, modeID: String) {
        setInt(value, key: settingKey, scope: .mode(modeID))
    }

    func double(for setting: FreeSetting, scope: FreeSettingsScope) -> Double {
        let key = Self.storageKey(scope: scope, settingKey: setting.key)
        switch setting.kind {
        case .slider(let range, _, let defaultValue, _):
            if let stored = defaults.object(forKey: key) as? NSNumber {
                let clamped = min(max(stored.doubleValue, range.lowerBound), range.upperBound)
                return setting.snappedSliderValue(clamped)
            }
            return defaultValue
        case .stepper(let range, _, let defaultValue):
            if let stored = defaults.object(forKey: key) as? NSNumber {
                return Double(min(max(stored.intValue, range.lowerBound), range.upperBound))
            }
            return Double(defaultValue)
        default:
            return defaults.double(forKey: key)
        }
    }

    func double(for setting: FreeSetting, modeID: String) -> Double {
        double(for: setting, scope: .mode(modeID))
    }

    func setDouble(_ value: Double, key settingKey: String, scope: FreeSettingsScope) {
        defaults.set(value, forKey: Self.storageKey(scope: scope, settingKey: settingKey))
    }

    func setDouble(_ value: Double, key settingKey: String, modeID: String) {
        setDouble(value, key: settingKey, scope: .mode(modeID))
    }
}

// MARK: - Settings reader (public)

/// Reads persisted values for a `FreeGame` (global settings) or one `FreeGameMode`.
///
/// Accessed via `context.settings`, `context.globalSettings`, or
/// `FreeGame.settingDidChange(key:settings:)`. Always returns a value within the
/// setting's declared range or options, falling back to its default.
public final class FreeSettingsReader {
    private let scope: FreeSettingsScope
    private let settingsByKey: [String: FreeSetting]
    private let store: FreeSettingsStore

    init(scope: FreeSettingsScope, settings: [FreeSetting], store: FreeSettingsStore) {
        self.scope = scope
        var map: [String: FreeSetting] = [:]
        map.reserveCapacity(settings.count)
        for setting in settings {
            if map[setting.key] != nil {
                assertionFailure("FreeKit: duplicate setting key '\(setting.key)' for \(scope.debugDescription)")
                continue
            }
            map[setting.key] = setting
        }
        self.settingsByKey = map
        self.store = store
    }

    convenience init(modeID: String, settings: [FreeSetting], store: FreeSettingsStore) {
        self.init(scope: .mode(modeID), settings: settings, store: store)
    }

    public func bool(_ key: String) -> Bool {
        guard let setting = setting(for: key) else { return false }
        return store.bool(for: setting, scope: scope)
    }

    public func string(_ key: String) -> String {
        guard let setting = setting(for: key) else { return "" }
        return store.string(for: setting, scope: scope)
    }

    public func int(_ key: String) -> Int {
        guard let setting = setting(for: key) else { return 0 }
        return store.int(for: setting, scope: scope)
    }

    public func double(_ key: String) -> Double {
        guard let setting = setting(for: key) else { return 0 }
        return store.double(for: setting, scope: scope)
    }

    /// Reads a `FreeSetting.playColor(...)` value, falling back to `fallback`.
    public func playColor(_ key: String = "color", default fallback: FreePlayColor = .mix) -> FreePlayColor {
        FreePlayColor(rawValue: string(key)) ?? fallback
    }

    /// Convenience reader for `FreeSetting.soundEffects(key:)`.
    public func isSoundEnabled(_ key: String = "sound") -> Bool {
        bool(key)
    }

    /// Convenience reader for `FreeSetting.haptics(key:)`.
    public func isHapticsEnabled(_ key: String = "haptics") -> Bool {
        bool(key)
    }

    /// Convenience reader for `FreeSetting.dynamicAnimations(key:)` combined with
    /// `!UIAccessibility.isReduceMotionEnabled`.
    public func usesDynamicAnimations(_ key: String = "dynamicAnimations") -> Bool {
        FreeMotion.allowsDynamicAnimations(enabled: bool(key))
    }

    private func setting(for key: String) -> FreeSetting? {
        guard let setting = settingsByKey[key] else {
            assertionFailure("FreeKit: unknown setting key '\(key)' for \(scope.debugDescription)")
            return nil
        }
        return setting
    }
}

// MARK: - Storage migration (public)

/// One-time migration helper from an existing app's legacy `UserDefaults` keys into
/// FreeKit's storage.
///
/// Every method is idempotent: if FreeKit already has a saved value at the destination key,
/// it is never overwritten. Once copied, the legacy key is removed.
public struct FreeStorageMigration {
    private let store: FreeSettingsStore

    init(store: FreeSettingsStore) {
        self.store = store
    }

    /// Migrates the saved selected mode identifier from `legacyKey`.
    /// Pass `map` if the mode's identifier changed during adoption.
    public func migrateSelectedMode(fromLegacyKey legacyKey: String,
                                    map: (String) -> String? = { $0 }) {
        guard store.selectedModeID == nil,
              let legacy = store.defaults.string(forKey: legacyKey) else { return }
        if let mapped = map(legacy) {
            store.selectedModeID = mapped
        }
        store.defaults.removeObject(forKey: legacyKey)
    }

    /// Migrates a boolean setting from `legacyKey` into a mode setting.
    public func migrateBool(fromLegacyKey legacyKey: String, toMode modeID: String, settingKey: String) {
        migrateValue(fromLegacyKey: legacyKey, scope: .mode(modeID), settingKey: settingKey) { defaults in
            defaults.object(forKey: legacyKey) != nil ? defaults.bool(forKey: legacyKey) : nil
        }
    }

    /// Migrates a string setting from `legacyKey` into a mode setting.
    public func migrateString(fromLegacyKey legacyKey: String, toMode modeID: String, settingKey: String) {
        migrateValue(fromLegacyKey: legacyKey, scope: .mode(modeID), settingKey: settingKey) { defaults in
            defaults.string(forKey: legacyKey)
        }
    }

    /// Migrates an integer setting from `legacyKey` into a mode setting. Works for both `.stepper` and integer `.slider` settings.
    public func migrateInt(fromLegacyKey legacyKey: String, toMode modeID: String, settingKey: String) {
        migrateValue(fromLegacyKey: legacyKey, scope: .mode(modeID), settingKey: settingKey) { defaults in
            (defaults.object(forKey: legacyKey) as? NSNumber)?.intValue
        }
    }

    /// Migrates a floating-point setting from `legacyKey` into a mode setting.
    public func migrateDouble(fromLegacyKey legacyKey: String, toMode modeID: String, settingKey: String) {
        migrateValue(fromLegacyKey: legacyKey, scope: .mode(modeID), settingKey: settingKey) { defaults in
            (defaults.object(forKey: legacyKey) as? NSNumber)?.doubleValue
        }
    }

    /// Migrates a boolean setting from `legacyKey` into a global game setting.
    public func migrateGlobalBool(fromLegacyKey legacyKey: String, settingKey: String) {
        migrateValue(fromLegacyKey: legacyKey, scope: .global, settingKey: settingKey) { defaults in
            defaults.object(forKey: legacyKey) != nil ? defaults.bool(forKey: legacyKey) : nil
        }
    }

    /// Migrates a string setting from `legacyKey` into a global game setting.
    public func migrateGlobalString(fromLegacyKey legacyKey: String, settingKey: String) {
        migrateValue(fromLegacyKey: legacyKey, scope: .global, settingKey: settingKey) { defaults in
            defaults.string(forKey: legacyKey)
        }
    }

    /// Migrates an integer setting from `legacyKey` into a global game setting.
    public func migrateGlobalInt(fromLegacyKey legacyKey: String, settingKey: String) {
        migrateValue(fromLegacyKey: legacyKey, scope: .global, settingKey: settingKey) { defaults in
            (defaults.object(forKey: legacyKey) as? NSNumber)?.intValue
        }
    }

    /// Migrates a floating-point setting from `legacyKey` into a global game setting.
    public func migrateGlobalDouble(fromLegacyKey legacyKey: String, settingKey: String) {
        migrateValue(fromLegacyKey: legacyKey, scope: .global, settingKey: settingKey) { defaults in
            (defaults.object(forKey: legacyKey) as? NSNumber)?.doubleValue
        }
    }

    /// Migrates a legacy `[Double]` two-element point into a mode's `FreeStateStore`.
    public func migrateStatePoint(fromLegacyKey legacyKey: String, toMode modeID: String, stateKey: String) {
        let destination = FreeStateStore.storageKey(scope: .mode(modeID), key: stateKey)
        guard store.defaults.object(forKey: destination) == nil,
              let pair = store.defaults.array(forKey: legacyKey) as? [Double],
              pair.count == 2 else { return }
        store.defaults.set(pair, forKey: destination)
        store.defaults.removeObject(forKey: legacyKey)
    }

    /// Migrates a legacy integer (such as a best score or unlocked level) into a mode's `FreeStateStore`.
    public func migrateStateInt(fromLegacyKey legacyKey: String, toMode modeID: String, stateKey: String) {
        let destination = FreeStateStore.storageKey(scope: .mode(modeID), key: stateKey)
        guard store.defaults.object(forKey: destination) == nil,
              let value = (store.defaults.object(forKey: legacyKey) as? NSNumber)?.intValue else { return }
        store.defaults.set(value, forKey: destination)
        store.defaults.removeObject(forKey: legacyKey)
    }

    /// Migrates raw `Data` (such as a JSON-encoded board snapshot) into a mode's `FreeStateStore`.
    public func migrateStateData(fromLegacyKey legacyKey: String, toMode modeID: String, stateKey: String) {
        let destination = FreeStateStore.storageKey(scope: .mode(modeID), key: stateKey)
        guard store.defaults.object(forKey: destination) == nil,
              let data = store.defaults.data(forKey: legacyKey) else { return }
        store.defaults.set(data, forKey: destination)
        store.defaults.removeObject(forKey: legacyKey)
    }

    private func migrateValue(fromLegacyKey legacyKey: String, scope: FreeSettingsScope,
                              settingKey: String, read: (UserDefaults) -> Any?) {
        let destination = FreeSettingsStore.storageKey(scope: scope, settingKey: settingKey)
        guard store.defaults.object(forKey: destination) == nil,
              let value = read(store.defaults) else { return }
        store.defaults.set(value, forKey: destination)
        store.defaults.removeObject(forKey: legacyKey)
    }
}
