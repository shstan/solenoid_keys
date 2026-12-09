# Solenoid Keys

A lightweight macOS menu bar app that actuates the MacBook Force Touch trackpad's haptic motor on every keypress, recreating the tactile feel of an IBM keyboard solenoid at a subtler scale.

Tested on **macOS 27 on MacBook Air** (requires macOS 11+ and a Force Touch trackpad; "Open at Login" requires macOS 13+).

## Build & Run

```bash
./build.sh
```

Move `Solenoid Keys.app` to `/Applications` and launch it. An icon appears in the upper-right menu bar (no Dock icon).

## Permissions

Solenoid Keys requires **Input Monitoring** permission to detect keystrokes globally:

1. Open **System Settings → Privacy & Security → Input Monitoring**.
2. Enable **Solenoid Keys** (then restart the app from its menu bar dropdown if needed).

**Privacy:** The app uses a **listen-only** `CGEvent` tap and does not require Accessibility access. It cannot modify, block, or inject events, and only inspects the event type and auto-repeat flag—key codes and characters are never read or stored.

> If clicks stop working after rebuilding, reset the cached permission and re-allow it:
> ```bash
> tccutil reset ListenEvent local.SolenoidKeys
> ```

## How It Works (Swift APIs)

- **Keystroke detection (`CoreGraphics`)**: `CGPreflightListenEventAccess` / `CGRequestListenEventAccess` check and request Input Monitoring, while `CGEvent.tapCreate(..., options: .listenOnly, ...)` listens for `.keyDown` events on the main run loop.
- **Trackpad discovery (`IOKit`)**: Recursively scans the I/O Registry (`IORegistryCreateIterator`, `IORegistryEntryCreateCFProperty`) for `"Multitouch ID"` entries to locate the built-in Force Touch trackpad.
- **Haptic engine control (`MultitouchSupport.framework`)**: Dynamically loads Apple's private `/System/Library/PrivateFrameworks/MultitouchSupport.framework` via `dlopen`/`dlsym` and bridges four C functions into Swift:
  - `MTActuatorCreateFromDeviceID` / `MTActuatorOpen` / `MTActuatorClose` — open and manage the actuator handle.
  - `MTActuatorActuate(actuator, waveformID, 0, 0, 0)` — fire a specific haptic waveform on demand.
- **Waveform customization**: Each keypress triggers a configurable two-stage solenoid pulse—an immediate **strike** waveform followed by an optional **release** waveform after a `5–120 ms` delay (`DispatchQueue.main.asyncAfter`), optionally layered with a short audio sample via `NSSound`.
  - Standard waveforms (`1–6`): `1` weak click, `2` strong click, `3` buzz, `4` light tap, `5` medium tap, `6` strong tap (`0` disables release).
  - Experimental waveforms (`7–16`): firmware-dependent patterns available in the menu.

*Note: Because trackpad actuation uses a private Apple framework, a future macOS update may change or break it.*

## Project Layout

```text
Sources/
├── App/         # Entry point (Composition Root) & os.Logger categories
├── Engine/      # SolenoidEngine (Facade coordinating all subsystems)
├── Models/      # HapticWaveform & DiagnosticsSnapshot value types
├── Subsystems/  # HapticActuator (Adapter), KeyboardEventMonitor (Observer),
│                # SolenoidSettings (Store), ClickSoundPlayer, LoginItemManager
└── UI/          # StatusMenuBuilder (Builder) & MenuBarController
```

## Future plan(s)
 - add keystroke intensity detection with accelerometer and scale haptic feedback based on it.

## License

MIT — see [LICENSE](LICENSE).
