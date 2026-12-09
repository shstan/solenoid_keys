// SolenoidSettings.swift
// Pattern: Repository / Settings Store
//
// Encapsulates persistent user preferences backed by `UserDefaults`, isolating
// storage keys and default values from the rest of the application.

import Foundation

/// Protocol for reading and persisting Solenoid Keys user preferences.
protocol SettingsStoring: AnyObject {
    var enabled: Bool { get set }
    var strikeWaveform: HapticWaveform { get set }
    var releaseWaveform: HapticWaveform { get set }
    var releaseDelayMs: Double { get set }
    var soundPath: String? { get set }
}

/// `UserDefaults`-backed repository storing user preferences under `local.solenoid-keys`.
///
/// Values are loaded once on initialization and cached in memory so keystroke
/// callbacks never incur `UserDefaults` / `CFPreferences` lookup overhead; writes
/// persist immediately via `didSet`.
final class SolenoidSettings: SettingsStoring {
    private enum Key {
        static let enabled        = "enabled"
        static let strike         = "strike"
        static let release        = "release"
        static let releaseDelayMs = "releaseDelayMs"
        static let soundPath      = "soundPath"
    }

    private let defaults: UserDefaults

    var enabled: Bool {
        didSet { defaults.set(enabled, forKey: Key.enabled) }
    }

    /// Waveform fired on initial plunger strike.
    var strikeWaveform: HapticWaveform {
        didSet { defaults.set(Int(strikeWaveform.rawValue), forKey: Key.strike) }
    }

    /// Waveform fired on spring-back release; `.off` (0) disables the second pulse.
    var releaseWaveform: HapticWaveform {
        didSet { defaults.set(Int(releaseWaveform.rawValue), forKey: Key.release) }
    }

    /// Delay in milliseconds between the strike pulse and the release pulse.
    var releaseDelayMs: Double {
        didSet { defaults.set(releaseDelayMs, forKey: Key.releaseDelayMs) }
    }

    /// Optional filesystem path to a user-chosen audio sample.
    var soundPath: String? {
        didSet { defaults.set(soundPath, forKey: Key.soundPath) }
    }

    init(suiteName: String = "local.solenoid-keys") {
        let store = UserDefaults(suiteName: suiteName)!
        self.defaults = store
        self.enabled = store.object(forKey: Key.enabled) as? Bool ?? true

        let strikeRaw = store.object(forKey: Key.strike) as? Int
            ?? Int(HapticWaveform.defaultStrike.rawValue)
        self.strikeWaveform = HapticWaveform(rawValue: Int32(strikeRaw))

        let releaseRaw = store.object(forKey: Key.release) as? Int
            ?? Int(HapticWaveform.defaultRelease.rawValue)
        self.releaseWaveform = HapticWaveform(rawValue: Int32(releaseRaw))

        self.releaseDelayMs = store.object(forKey: Key.releaseDelayMs) as? Double ?? 25
        self.soundPath = store.string(forKey: Key.soundPath)
    }
}
