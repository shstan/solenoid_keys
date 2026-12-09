// LoginItemManager.swift
// Encapsulated service wrapper around macOS `SMAppService` for "Open at Login".

import Foundation
import ServiceManagement

/// Result of toggling the "Open at Login" service registration.
enum LoginItemToggleOutcome {
    case updated
    case requiresSystemApproval
}

/// Manages macOS login item registration when running inside a `.app` bundle.
final class LoginItemManager {
    /// Login item registration requires macOS 13+ and running from a bundled `.app`.
    var isSupported: Bool {
        guard Bundle.main.bundleURL.pathExtension == "app" else { return false }
        if #available(macOS 13, *) {
            return true
        }
        return false
    }

    /// Whether the app is currently enabled to launch at login.
    var isEnabled: Bool {
        guard isSupported, #available(macOS 13, *) else { return false }
        return SMAppService.mainApp.status == .enabled
    }

    /// Toggles "Open at Login" registration and returns whether user approval is needed.
    @available(macOS 13, *)
    func toggle() throws -> LoginItemToggleOutcome {
        let service = SMAppService.mainApp
        if service.status == .enabled {
            try service.unregister()
            return .updated
        } else {
            try service.register()
            return service.status == .requiresApproval ? .requiresSystemApproval : .updated
        }
    }
}
