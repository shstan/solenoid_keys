// main.swift
// Pattern: Composition Root (Dependency Injection)
//
// Solenoid Keys — menu bar background app that actuates the MacBook Force Touch
// trackpad's haptic motor on every keypress, simulating the tactile solenoid
// clicker of classic IBM keyboards at a subtler scale.
//
// Build the app:
//   ./build.sh   (produces "Solenoid Keys.app", signed, hardened runtime)
//
// Permissions:
//   Requires only Input Monitoring (System Settings > Privacy & Security >
//   Input Monitoring). Key presses are observed via a LISTEN-ONLY CGEvent tap,
//   which cannot modify, block, or inject events, and does not require
//   Accessibility. Only event type and the auto-repeat flag are read; key codes
//   and characters are never inspected.
//
// Compatibility:
//   Uses Apple's private MultitouchSupport framework to drive the actuator, so
//   a future macOS update may break it. Requires macOS 11+ ("Open at Login"
//   requires macOS 13+).

import AppKit

let app = NSApplication.shared
app.setActivationPolicy(.accessory) // menu bar only, no Dock icon

// 1. Initialize hardware adapter (fails early if no Force Touch trackpad exists).
guard let actuator = MultitouchActuator() else {
    NSApp.activate(ignoringOtherApps: true)
    let alert = NSAlert()
    alert.messageText = "No haptic trackpad found"
    alert.informativeText = "Solenoid Keys needs a Force Touch trackpad."
    alert.runModal()
    exit(1)
}

// 2. Compose subsystems into the SolenoidEngine facade.
let engine = SolenoidEngine(
    actuator: actuator,
    soundPlayer: ClickSoundPlayer(),
    keyboardMonitor: KeyboardEventMonitor(),
    settings: SolenoidSettings(),
    loginItemManager: LoginItemManager()
)

// 3. Attach the menu bar presentation layer and run the event loop.
let controller = MenuBarController(engine: engine)
controller.start()
app.run()
