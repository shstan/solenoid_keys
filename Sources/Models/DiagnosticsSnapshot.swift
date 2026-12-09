// DiagnosticsSnapshot.swift
// Immutable point-in-time health snapshot passed from the engine facade to the UI.

import Foundation

/// Represents the last status returned by the trackpad's haptic motor.
enum ActuatorStatus: Equatable {
    case notTriedYet
    case ok
    case error(Int32)

    var displayText: String {
        switch self {
        case .notTriedYet:
            return "not tried yet (use Test Click)"
        case .ok:
            return "OK"
        case .error(let code):
            return String(format: "error 0x%08X", UInt32(bitPattern: code))
        }
    }
}

/// Immutable snapshot of runtime diagnostics rendered in the status bar menu.
struct DiagnosticsSnapshot {
    let inputMonitoringAllowed: Bool
    let keyListenerRunning: Bool
    let keysSeen: Int
    let actuatorStatus: ActuatorStatus
    let trackpadDeviceID: UInt64

    var needsPermissionAttention: Bool {
        !inputMonitoringAllowed || !keyListenerRunning
    }
}
