//  FreeStateStore.swift
//  Lightweight, device-local key-value and Codable persistence for non-setting game state
//  (high scores, best times, unlocked levels, saved puzzle boards, and piece positions).

import CoreGraphics
import Foundation

/// Scoped, device-local persistence for gameplay progress and state that is not a user-facing
/// menu setting (for example high scores, best times, unlocked levels, in-progress puzzle
/// boards, or a dragged landmark's saved position).
///
/// Accessed via `context.storage` (scoped to one `FreeGameMode`) and `context.globalStorage`
/// (shared across all modes in the app). All data stays strictly on this device in `UserDefaults`,
/// namespaced cleanly away from FreeKit's settings keys (`FreeKit.state.*`).
public final class FreeStateStore {
    private let scope: FreeSettingsScope
    private let defaults: UserDefaults
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()

    init(scope: FreeSettingsScope, defaults: UserDefaults) {
        self.scope = scope
        self.defaults = defaults
    }

    static func storageKey(scope: FreeSettingsScope, key: String) -> String {
        switch scope {
        case .global:
            "FreeKit.state.global.\(key)"
        case .mode(let modeID):
            "FreeKit.state.mode.\(modeID).\(key)"
        }
    }

    private func namespaced(_ key: String) -> String {
        Self.storageKey(scope: scope, key: key)
    }

    // MARK: - Primitives

    public func contains(_ key: String) -> Bool {
        defaults.object(forKey: namespaced(key)) != nil
    }

    public func remove(_ key: String) {
        defaults.removeObject(forKey: namespaced(key))
    }

    public func bool(_ key: String, default defaultValue: Bool = false) -> Bool {
        let full = namespaced(key)
        guard defaults.object(forKey: full) != nil else { return defaultValue }
        return defaults.bool(forKey: full)
    }

    public func set(_ value: Bool, forKey key: String) {
        defaults.set(value, forKey: namespaced(key))
    }

    public func int(_ key: String, default defaultValue: Int = 0) -> Int {
        let full = namespaced(key)
        guard let number = defaults.object(forKey: full) as? NSNumber else { return defaultValue }
        return number.intValue
    }

    public func set(_ value: Int, forKey key: String) {
        defaults.set(value, forKey: namespaced(key))
    }

    public func double(_ key: String, default defaultValue: Double = 0) -> Double {
        let full = namespaced(key)
        guard let number = defaults.object(forKey: full) as? NSNumber else { return defaultValue }
        return number.doubleValue
    }

    public func set(_ value: Double, forKey key: String) {
        defaults.set(value, forKey: namespaced(key))
    }

    public func string(_ key: String) -> String? {
        defaults.string(forKey: namespaced(key))
    }

    public func set(_ value: String?, forKey key: String) {
        let full = namespaced(key)
        if let value {
            defaults.set(value, forKey: full)
        } else {
            defaults.removeObject(forKey: full)
        }
    }

    /// Reads a previously saved `CGPoint`, or `nil` if none has been stored.
    public func point(_ key: String) -> CGPoint? {
        guard let pair = defaults.array(forKey: namespaced(key)) as? [Double], pair.count == 2 else {
            return nil
        }
        return CGPoint(x: pair[0], y: pair[1])
    }

    /// Saves a `CGPoint` (for example a normalised `[0...1]` screen position).
    public func set(_ point: CGPoint, forKey key: String) {
        defaults.set([Double(point.x), Double(point.y)], forKey: namespaced(key))
    }

    // MARK: - Best scores & times

    /// Records `score` if it exceeds the stored high score for `key`.
    /// Returns `true` when a new best score was saved.
    @discardableResult
    public func recordBest(_ score: Int, forKey key: String = "bestScore") -> Bool {
        let current = int(key, default: 0)
        guard score > current else { return false }
        set(score, forKey: key)
        return true
    }

    /// Records `value` if no value has been saved yet or if `value` is strictly lower than
    /// the stored record (for example fastest puzzle completion time or fewest moves).
    /// Returns `true` when a new best was saved.
    @discardableResult
    public func recordLowest(_ value: Double, forKey key: String = "bestTime") -> Bool {
        guard value.isFinite else { return false }
        if contains(key), double(key) <= value {
            return false
        }
        set(value, forKey: key)
        return true
    }

    // MARK: - Codable snapshots

    /// Decodes a `Codable` value (such as an in-progress puzzle board) previously saved for `key`.
    public func codable<T: Decodable>(_ type: T.Type, forKey key: String) -> T? {
        guard let data = defaults.data(forKey: namespaced(key)) else { return nil }
        return try? decoder.decode(type, from: data)
    }

    /// Encodes and stores a `Codable` snapshot for `key`.
    @discardableResult
    public func setCodable<T: Encodable>(_ value: T, forKey key: String) -> Bool {
        guard let data = try? encoder.encode(value) else { return false }
        defaults.set(data, forKey: namespaced(key))
        return true
    }
}
