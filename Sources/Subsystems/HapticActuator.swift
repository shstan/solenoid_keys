// HapticActuator.swift
// Pattern: Adapter
//
// Adapts Apple's private `MultitouchSupport.framework` C functions and IOKit
// I/O Registry discovery into a safe, protocol-oriented Swift interface.
// Because this relies on a private Apple framework, a future macOS update may
// change or remove these symbols.

import Foundation
import IOKit
import os

/// Abstraction over a haptic actuator device.
///
/// Defining a protocol keeps the `SolenoidEngine` decoupled from private C APIs
/// and allows swapping or mocking the actuator in tests.
protocol HapticActuating: AnyObject {
    /// I/O Registry Multitouch ID of the opened trackpad device.
    var deviceID: UInt64 { get }

    /// Most recent return code reported by the actuator motor.
    var status: ActuatorStatus { get }

    /// Fires a single haptic waveform immediately on the trackpad motor.
    @discardableResult
    func actuate(waveform: HapticWaveform) -> Int32
}

/// Concrete Adapter bridging IOKit device discovery and `MultitouchSupport.framework`.
final class MultitouchActuator: HapticActuating {
    // MARK: Private C function signatures

    private typealias MTCreateFn  = @convention(c) (UInt64) -> Unmanaged<CFTypeRef>?
    private typealias MTOpenFn    = @convention(c) (CFTypeRef, UInt32) -> Int32
    private typealias MTActuateFn = @convention(c) (CFTypeRef, Int32, UInt32, Float, Float) -> Int32
    private typealias MTCloseFn   = @convention(c) (CFTypeRef) -> Int32

    /// Dynamically loaded bindings to Apple's private MultitouchSupport framework.
    private struct FrameworkBindings {
        let create: MTCreateFn
        let open: MTOpenFn
        let actuate: MTActuateFn
        let close: MTCloseFn?

        // Fixed absolute path inside the SIP-protected system volume.
        private static let frameworkPath =
            "/System/Library/PrivateFrameworks/MultitouchSupport.framework/MultitouchSupport"

        static func load() -> FrameworkBindings? {
            guard let handle = dlopen(frameworkPath, RTLD_NOW) else {
                AppLogger.haptics.error("Failed to open MultitouchSupport.framework")
                return nil
            }
            func resolve<T>(_ name: String, as type: T.Type) -> T? {
                guard let pointer = dlsym(handle, name) else { return nil }
                return unsafeBitCast(pointer, to: type)
            }
            guard let create  = resolve("MTActuatorCreateFromDeviceID", as: MTCreateFn.self),
                  let open    = resolve("MTActuatorOpen", as: MTOpenFn.self),
                  let actuate = resolve("MTActuatorActuate", as: MTActuateFn.self)
            else {
                AppLogger.haptics.error("Missing required MTActuator* symbols")
                return nil
            }
            let close = resolve("MTActuatorClose", as: MTCloseFn.self)
            return FrameworkBindings(create: create, open: open, actuate: actuate, close: close)
        }
    }

    // MARK: Stored properties

    private let bindings: FrameworkBindings
    private let handle: CFTypeRef
    private var lastReturnCode: Int32?

    let deviceID: UInt64

    var status: ActuatorStatus {
        switch lastReturnCode {
        case nil:      return .notTriedYet
        case 0?:       return .ok
        case let rc?:  return .error(rc)
        }
    }

    // MARK: Initialization & cleanup

    /// Discovers all Force Touch multitouch devices via IOKit and opens the
    /// first one with a working haptic actuator. Returns `nil` if no compatible
    /// trackpad is found.
    init?() {
        guard let bindings = FrameworkBindings.load() else { return nil }
        let ids = Self.discoverMultitouchIDs()
        let idList = ids.map(String.init).joined(separator: ", ")
        AppLogger.haptics.info("Multitouch IDs found: \(idList, privacy: .public)")

        for id in ids {
            guard let actuator = bindings.create(id)?.takeRetainedValue() else {
                AppLogger.haptics.info("No actuator for device \(id, privacy: .public)")
                continue
            }
            let rc = bindings.open(actuator, 0)
            AppLogger.haptics.info("MTActuatorOpen(\(id, privacy: .public)) -> \(rc, privacy: .public)")
            if rc == 0 {
                self.bindings = bindings
                self.handle = actuator
                self.deviceID = id
                return
            }
        }
        return nil
    }

    deinit {
        _ = bindings.close?(handle)
    }

    // MARK: HapticActuating

    @discardableResult
    func actuate(waveform: HapticWaveform) -> Int32 {
        let rc = bindings.actuate(handle, waveform.rawValue, 0, 0, 0)
        if rc != lastReturnCode {
            AppLogger.haptics.info(
                "MTActuatorActuate(\(waveform.rawValue, privacy: .public)) -> \(rc, privacy: .public)"
            )
            lastReturnCode = rc
        }
        return rc
    }

    // MARK: IOKit Discovery

    /// Scans the public I/O Registry recursively for unique `"Multitouch ID"` properties.
    private static func discoverMultitouchIDs() -> [UInt64] {
        var ids: [UInt64] = []
        var iterator: io_iterator_t = 0
        // 0 = default I/O Kit main port (compatible with macOS 11+).
        guard IORegistryCreateIterator(
            0,
            kIOServicePlane,
            IOOptionBits(kIORegistryIterateRecursively),
            &iterator
        ) == KERN_SUCCESS else {
            return ids
        }
        defer { IOObjectRelease(iterator) }

        var entry = IOIteratorNext(iterator)
        while entry != 0 {
            if let number = IORegistryEntryCreateCFProperty(
                entry,
                "Multitouch ID" as CFString,
                kCFAllocatorDefault,
                0
            )?.takeRetainedValue() as? NSNumber {
                let value = number.uint64Value
                if !ids.contains(value) {
                    ids.append(value)
                }
            }
            IOObjectRelease(entry)
            entry = IOIteratorNext(iterator)
        }
        return ids
    }
}
