// KeyboardEventMonitor.swift
// Pattern: Observer / Delegate
//
// Manages macOS Input Monitoring permission checks and a LISTEN-ONLY `CGEvent`
// tap for global key-down events. Decouples C-callback bridging and retry timers
// from the engine facade via `KeyboardEventMonitorDelegate`.
//
// Privacy guarantee:
//   - Uses `.listenOnly`, so events cannot be modified, blocked, or injected.
//   - Only inspects event type and `.keyboardEventAutorepeat`.
//   - Key codes and characters are never read, stored, or transmitted.

import CoreGraphics
import Foundation
import os

/// Observer protocol notified when keystrokes occur or listener state changes.
protocol KeyboardEventMonitorDelegate: AnyObject {
    /// Called on a non-repeating key-down event (no key identity is ever provided).
    func keyboardMonitorDidDetectKeyDown(_ monitor: KeyboardEventMonitor)

    /// Called when the event tap starts running (e.g., after Input Monitoring is granted).
    func keyboardMonitorDidChangeRunningState(_ monitor: KeyboardEventMonitor)
}

/// Global listen-only keyboard observer backed by `CGEvent.tapCreate`.
final class KeyboardEventMonitor {
    weak var delegate: KeyboardEventMonitorDelegate?

    private var eventTap: CFMachPort?
    private var retryTimer: Timer?

    /// Count of key-down events observed since launch (count only, no key data).
    private(set) var keysSeen: Int = 0

    /// Whether macOS currently grants Input Monitoring permission to this process.
    var isPermissionAllowed: Bool {
        CGPreflightListenEventAccess()
    }

    /// Whether the `CGEvent` tap is active and attached to the main run loop.
    var isRunning: Bool {
        eventTap != nil
    }

    deinit {
        retryTimer?.invalidate()
        if let tap = eventTap {
            CGEvent.tapEnable(tap: tap, enable: false)
        }
    }

    /// Requests Input Monitoring access if needed and starts listening.
    /// If permission is not yet granted, polls quietly every 2 seconds until allowed.
    func start() {
        let allowed = isPermissionAllowed
        AppLogger.keyboard.info("Input Monitoring allowed at launch: \(allowed, privacy: .public)")
        if !allowed {
            _ = CGRequestListenEventAccess()
        }
        if !installEventTap() {
            schedulePermissionRetry()
        }
    }

    /// Attempts to create and attach the listen-only key-down event tap.
    @discardableResult
    func installEventTap() -> Bool {
        if eventTap != nil { return true }
        guard isPermissionAllowed else { return false }

        let mask = CGEventMask(1) << CGEventType.keyDown.rawValue
        let userInfo = Unmanaged.passUnretained(self).toOpaque()
        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .listenOnly,
            eventsOfInterest: mask,
            callback: Self.cEventTapCallback,
            userInfo: userInfo
        ) else {
            AppLogger.keyboard.info(
                "CGEvent.tapCreate failed even though Input Monitoring is allowed"
            )
            return false
        }

        AppLogger.keyboard.info("Key tap created")
        let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
        eventTap = tap
        delegate?.keyboardMonitorDidChangeRunningState(self)
        return true
    }

    // MARK: Private helpers

    private func schedulePermissionRetry() {
        retryTimer?.invalidate()
        retryTimer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] timer in
            guard let self = self else {
                timer.invalidate()
                return
            }
            if self.installEventTap() {
                timer.invalidate()
                self.retryTimer = nil
            }
        }
    }

    private func handleTapEvent(type: CGEventType, event: CGEvent) {
        switch type {
        case .tapDisabledByTimeout, .tapDisabledByUserInput:
            // macOS can temporarily disable a tap; immediately re-enable it.
            AppLogger.keyboard.info(
                "Key tap was disabled by macOS (\(type.rawValue, privacy: .public)); re-enabling"
            )
            if let tap = eventTap {
                CGEvent.tapEnable(tap: tap, enable: true)
            }

        case .keyDown:
            keysSeen += 1
            if keysSeen == 1 {
                AppLogger.keyboard.info("First key press received")
            }
            let isRepeat = event.getIntegerValueField(.keyboardEventAutorepeat) != 0
            if !isRepeat {
                delegate?.keyboardMonitorDidDetectKeyDown(self)
            }

        default:
            break
        }
    }

    /// C-compatible callback bridged into `KeyboardEventMonitor.handleTapEvent`.
    private static let cEventTapCallback: CGEventTapCallBack = { _, type, event, refcon in
        if let refcon = refcon {
            let monitor = Unmanaged<KeyboardEventMonitor>.fromOpaque(refcon).takeUnretainedValue()
            monitor.handleTapEvent(type: type, event: event)
        }
        // Listen-only tap: return the event completely untouched.
        return Unmanaged.passUnretained(event)
    }
}
