// HapticWaveform.swift
// Domain value type representing a Force Touch trackpad haptic waveform ID.

import Foundation

/// Value type encapsulating trackpad haptic waveform IDs and display metadata.
///
/// Waveform IDs 1–6 correspond to well-known macOS Force Touch patterns
/// (names from `mactic` documentation). IDs 7–16 are firmware-dependent
/// experimental patterns; ID `0` disables actuation (used for the optional
/// release/spring-back phase).
struct HapticWaveform: Equatable, Hashable {
    let rawValue: Int32

    static let off = HapticWaveform(rawValue: 0)
    static let defaultStrike = HapticWaveform(rawValue: 6)
    static let defaultRelease = HapticWaveform(rawValue: 4)

    static let standardWaveforms: [HapticWaveform] = (1...6).map(HapticWaveform.init)
    static let experimentalWaveforms: [HapticWaveform] = (7...16).map(HapticWaveform.init)

    private static let knownNames: [Int32: String] = [
        1: "weak click",
        2: "strong click",
        3: "buzz",
        4: "light tap",
        5: "medium tap",
        6: "strong tap",
    ]

    var isOff: Bool { rawValue == 0 }
    var isExperimental: Bool { rawValue >= 7 }

    /// Human-readable label shown in the menu bar UI (e.g., `"6 – strong tap"` or `"off"`).
    var displayLabel: String {
        if isOff { return "off" }
        if let name = Self.knownNames[rawValue] {
            return "\(rawValue) – \(name)"
        }
        return "\(rawValue)"
    }
}
