// SolenoidEngine.swift
// Pattern: Facade
//
// `SolenoidEngine` provides a single, high-level interface to the application's
// core behavior—simulating an IBM-style keyboard solenoid using the MacBook's
// trackpad haptic motor—while hiding the coordination of five subsystems:
//
//   1. `HapticActuating`      – Private MultitouchSupport / IOKit hardware adapter
//   2. `ClickSoundPlayer`     – Overlapping acoustic click playback
//   3. `KeyboardEventMonitor` – Listen-only CGEvent tap & permission polling
//   4. `SettingsStoring`      – Persistent UserDefaults configuration
//   5. `LoginItemManager`     – macOS SMAppService login-item management
//
// Clients (such as `MenuBarController`) interact only with this facade and
// never reach into low-level OS frameworks directly.

import Foundation

/// Facade coordinating keyboard monitoring, haptic actuation, audio layering,
/// settings persistence, and login-item configuration.
final class SolenoidEngine: KeyboardEventMonitorDelegate {
    // MARK: Coordinated subsystems

    private let actuator: HapticActuating
    private let soundPlayer: ClickSoundPlayer
    private let keyboardMonitor: KeyboardEventMonitor
    private let settings: SettingsStoring
    private let loginItemManager: LoginItemManager

    /// Callback invoked when observable engine state changes (e.g., enabled toggle
    /// or keyboard tap becoming active) so the UI can refresh its status bar icon.
    var onStateChanged: (() -> Void)?

    // MARK: Initialization

    init(
        actuator: HapticActuating,
        soundPlayer: ClickSoundPlayer,
        keyboardMonitor: KeyboardEventMonitor,
        settings: SettingsStoring,
        loginItemManager: LoginItemManager
    ) {
        self.actuator = actuator
        self.soundPlayer = soundPlayer
        self.keyboardMonitor = keyboardMonitor
        self.settings = settings
        self.loginItemManager = loginItemManager
        self.keyboardMonitor.delegate = self
    }

    // MARK: Lifecycle

    /// Loads any configured sound sample and begins listening for global keystrokes.
    func start() {
        soundPlayer.load(from: settings.soundPath)
        keyboardMonitor.start()
        onStateChanged?()
    }

    // MARK: Solenoid actuation

    /// Performs one two-phase solenoid "clack":
    /// 1. Fires the immediate strike waveform (plunger hit) and plays any layered audio sample.
    /// 2. If a release waveform is configured, schedules the spring-back pulse after `releaseDelayMs`.
    func triggerSolenoidClick() {
        actuator.actuate(waveform: settings.strikeWaveform)
        soundPlayer.play()

        let release = settings.releaseWaveform
        if !release.isOff {
            let delaySeconds = settings.releaseDelayMs / 1000.0
            DispatchQueue.main.asyncAfter(deadline: .now() + delaySeconds) { [weak self] in
                self?.actuator.actuate(waveform: release)
            }
        }
    }

    // MARK: State queries

    var isEnabled: Bool { settings.enabled }
    var isKeyListenerRunning: Bool { keyboardMonitor.isRunning }
    var strikeWaveform: HapticWaveform { settings.strikeWaveform }
    var releaseWaveform: HapticWaveform { settings.releaseWaveform }
    var releaseDelayMs: Double { settings.releaseDelayMs }
    var soundPath: String? { settings.soundPath }
    var soundDisplayName: String {
        settings.soundPath.map { ($0 as NSString).lastPathComponent } ?? "none"
    }

    var isLoginItemSupported: Bool { loginItemManager.isSupported }
    var isLoginItemEnabled: Bool { loginItemManager.isEnabled }

    /// Captures a point-in-time diagnostics summary across subsystems for the UI.
    func diagnosticsSnapshot() -> DiagnosticsSnapshot {
        DiagnosticsSnapshot(
            inputMonitoringAllowed: keyboardMonitor.isPermissionAllowed,
            keyListenerRunning: keyboardMonitor.isRunning,
            keysSeen: keyboardMonitor.keysSeen,
            actuatorStatus: actuator.status,
            trackpadDeviceID: actuator.deviceID
        )
    }

    // MARK: Configuration mutations

    func toggleEnabled() {
        settings.enabled.toggle()
        onStateChanged?()
    }

    func setStrikeWaveform(_ waveform: HapticWaveform, preview: Bool = true) {
        settings.strikeWaveform = waveform
        if preview { triggerSolenoidClick() }
    }

    func setReleaseWaveform(_ waveform: HapticWaveform, preview: Bool = true) {
        settings.releaseWaveform = waveform
        if preview { triggerSolenoidClick() }
    }

    func setReleaseDelayMs(_ milliseconds: Double, preview: Bool = false) {
        settings.releaseDelayMs = milliseconds.rounded()
        if preview { triggerSolenoidClick() }
    }

    func setSoundPath(_ path: String?, preview: Bool = true) {
        settings.soundPath = path
        soundPlayer.load(from: path)
        if preview && path != nil {
            triggerSolenoidClick()
        }
    }

    @available(macOS 13, *)
    func toggleLoginItem() throws -> LoginItemToggleOutcome {
        try loginItemManager.toggle()
    }

    // MARK: KeyboardEventMonitorDelegate

    func keyboardMonitorDidDetectKeyDown(_ monitor: KeyboardEventMonitor) {
        guard settings.enabled else { return }
        triggerSolenoidClick()
    }

    func keyboardMonitorDidChangeRunningState(_ monitor: KeyboardEventMonitor) {
        onStateChanged?()
    }
}
