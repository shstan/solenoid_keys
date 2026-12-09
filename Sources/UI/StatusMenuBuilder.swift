// StatusMenuBuilder.swift
// Pattern: Builder
//
// Constructs the menu bar dropdown (`NSMenu`) and its embedded release-delay
// slider view from the current `SolenoidEngine` state. Separating menu layout
// from `MenuBarController` keeps view assembly declarative and easy to scan.

import AppKit

/// Action selectors wired onto menu items built by `StatusMenuBuilder`.
struct StatusMenuActions {
    let openPrivacySettings: Selector
    let relaunch: Selector
    let toggleEnabled: Selector
    let pickStrike: Selector
    let pickRelease: Selector
    let delayChanged: Selector
    let chooseSound: Selector
    let clearSound: Selector
    let testClick: Selector
    let toggleLoginItem: Selector
    let quit: Selector
}

/// Builder that populates an `NSMenu` with diagnostics, haptic controls, sound options,
/// and app lifecycle items.
struct StatusMenuBuilder {
    let target: AnyObject
    let actions: StatusMenuActions

    /// Formats the delay slider caption (e.g., `"Release delay: 25 ms"`).
    static func delayLabelText(for milliseconds: Double) -> String {
        "Release delay: \(Int(milliseconds)) ms"
    }

    /// Rebuilds `menu` in place and returns the live `NSTextField` inside the
    /// release-delay slider view so drag updates can refresh its caption.
    @discardableResult
    func populate(menu: NSMenu, using engine: SolenoidEngine) -> NSTextField {
        menu.removeAllItems()

        addDiagnosticsSection(to: menu, snapshot: engine.diagnosticsSnapshot())
        menu.addItem(.separator())

        addEnableToggle(to: menu, isEnabled: engine.isEnabled)
        menu.addItem(.separator())

        let delayLabel = addHapticControls(to: menu, engine: engine)
        menu.addItem(.separator())

        addSoundControls(to: menu, engine: engine)
        menu.addItem(.separator())

        addUtilityItems(to: menu, engine: engine)
        menu.addItem(.separator())

        menu.addItem(makeItem("Quit", action: actions.quit, keyEquivalent: "q"))
        return delayLabel
    }

    // MARK: Section builders

    private func addDiagnosticsSection(to menu: NSMenu, snapshot: DiagnosticsSnapshot) {
        addDisabledInfo(
            "Input Monitoring: \(snapshot.inputMonitoringAllowed ? "allowed" : "NOT allowed")",
            to: menu
        )
        addDisabledInfo(
            "Key listener: \(snapshot.keyListenerRunning ? "running" : "not running")",
            to: menu
        )
        addDisabledInfo("Key presses seen: \(snapshot.keysSeen)", to: menu)
        addDisabledInfo("Trackpad motor: \(snapshot.actuatorStatus.displayText)", to: menu)
        addDisabledInfo("Trackpad device ID: \(snapshot.trackpadDeviceID)", to: menu)

        if snapshot.needsPermissionAttention {
            menu.addItem(makeItem("Open Privacy Settings…", action: actions.openPrivacySettings))
        }
        menu.addItem(makeItem("Restart App", action: actions.relaunch))
    }

    private func addEnableToggle(to menu: NSMenu, isEnabled: Bool) {
        let item = makeItem("Enabled", action: actions.toggleEnabled)
        item.state = isEnabled ? .on : .off
        menu.addItem(item)
    }

    private func addHapticControls(to menu: NSMenu, engine: SolenoidEngine) -> NSTextField {
        let strikeItem = NSMenuItem(
            title: "Strike: \(engine.strikeWaveform.displayLabel)",
            action: nil,
            keyEquivalent: ""
        )
        strikeItem.submenu = makeWaveformSubmenu(
            selected: engine.strikeWaveform,
            includeOff: false,
            action: actions.pickStrike
        )
        menu.addItem(strikeItem)

        let releaseItem = NSMenuItem(
            title: "Release: \(engine.releaseWaveform.displayLabel)",
            action: nil,
            keyEquivalent: ""
        )
        releaseItem.submenu = makeWaveformSubmenu(
            selected: engine.releaseWaveform,
            includeOff: true,
            action: actions.pickRelease
        )
        menu.addItem(releaseItem)

        let (sliderContainer, label) = makeDelaySliderView(
            delayMs: engine.releaseDelayMs,
            isEnabled: !engine.releaseWaveform.isOff
        )
        let sliderItem = NSMenuItem()
        sliderItem.view = sliderContainer
        menu.addItem(sliderItem)
        return label
    }

    private func addSoundControls(to menu: NSMenu, engine: SolenoidEngine) {
        addDisabledInfo("Sound: \(engine.soundDisplayName)", to: menu)
        menu.addItem(makeItem("Choose Sound…", action: actions.chooseSound))
        if engine.soundPath != nil {
            menu.addItem(makeItem("No Sound", action: actions.clearSound))
        }
    }

    private func addUtilityItems(to menu: NSMenu, engine: SolenoidEngine) {
        menu.addItem(makeItem("Test Click", action: actions.testClick, keyEquivalent: "t"))

        if engine.isLoginItemSupported {
            let loginItem = makeItem("Open at Login", action: actions.toggleLoginItem)
            loginItem.state = engine.isLoginItemEnabled ? .on : .off
            menu.addItem(loginItem)
        }
    }

    // MARK: Component factories

    private func addDisabledInfo(_ title: String, to menu: NSMenu) {
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        item.isEnabled = false
        menu.addItem(item)
    }

    private func makeItem(_ title: String, action: Selector, keyEquivalent: String = "") -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: keyEquivalent)
        item.target = target
        return item
    }

    private func makeWaveformSubmenu(
        selected: HapticWaveform,
        includeOff: Bool,
        action: Selector
    ) -> NSMenu {
        let submenu = NSMenu()

        func append(_ waveform: HapticWaveform, to targetMenu: NSMenu) {
            let item = makeItem(waveform.displayLabel, action: action)
            item.tag = Int(waveform.rawValue)
            item.state = (waveform == selected) ? .on : .off
            targetMenu.addItem(item)
        }

        if includeOff {
            append(.off, to: submenu)
            submenu.addItem(.separator())
        }

        for waveform in HapticWaveform.standardWaveforms {
            append(waveform, to: submenu)
        }

        submenu.addItem(.separator())

        let experimentalMenu = NSMenu()
        for waveform in HapticWaveform.experimentalWaveforms {
            append(waveform, to: experimentalMenu)
        }
        let experimentalParent = NSMenuItem(
            title: "Experimental (7–16)",
            action: nil,
            keyEquivalent: ""
        )
        experimentalParent.submenu = experimentalMenu
        if selected.isExperimental {
            experimentalParent.state = .mixed
        }
        submenu.addItem(experimentalParent)

        return submenu
    }

    private func makeDelaySliderView(delayMs: Double, isEnabled: Bool) -> (NSView, NSTextField) {
        let container = NSView(frame: NSRect(x: 0, y: 0, width: 240, height: 48))

        let label = NSTextField(labelWithString: Self.delayLabelText(for: delayMs))
        label.font = NSFont.menuFont(ofSize: 0)
        label.frame = NSRect(x: 20, y: 26, width: 210, height: 18)
        label.textColor = isEnabled ? .labelColor : .disabledControlTextColor

        let slider = NSSlider(
            value: delayMs,
            minValue: 5,
            maxValue: 120,
            target: target,
            action: actions.delayChanged
        )
        slider.frame = NSRect(x: 18, y: 4, width: 206, height: 20)
        slider.isContinuous = true
        slider.isEnabled = isEnabled

        container.addSubview(label)
        container.addSubview(slider)
        return (container, label)
    }
}
