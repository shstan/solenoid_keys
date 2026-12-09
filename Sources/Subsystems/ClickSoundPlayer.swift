// ClickSoundPlayer.swift
// Encapsulated audio subsystem for layering an optional click/solenoid sample
// alongside the trackpad haptic pulse.

import AppKit

/// Loads and plays an optional short audio sample with overlap support for fast typing.
final class ClickSoundPlayer {
    private var templateSound: NSSound?

    /// Loads an audio file into memory from `path`, or clears the loaded sound if `nil`.
    func load(from path: String?) {
        templateSound = path.flatMap { NSSound(contentsOfFile: $0, byReference: false) }
    }

    /// Plays a copy of the loaded sound so rapid consecutive keystrokes can overlap cleanly.
    func play() {
        (templateSound?.copy() as? NSSound)?.play()
    }
}
