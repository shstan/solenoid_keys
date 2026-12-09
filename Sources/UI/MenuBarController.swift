// MenuBarController.swift
// Presentation Controller for the macOS menu bar status item.
//
// Owns the `NSStatusItem`, refreshes the status icon, delegates menu assembly
// to `StatusMenuBuilder`, and routes all user actions through the `SolenoidEngine`
// facade. Contains no direct hardware, audio, or event-tap code.

import AppKit
import UniformTypeIdentifiers

final class MenuBarController: NSObject, NSMenuDelegate {
    private static let inputMonitoringSettingsURL =
        URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ListenEvent")!

    private let engine: SolenoidEngine
    private var statusItem: NSStatusItem!
    private var delayLabel: NSTextField?

    private lazy var menuBuilder = StatusMenuBuilder(
        target: self,
        actions: StatusMenuActions(
            openPrivacySettings: #selector(openPrivacySettings),
            relaunch: #selector(relaunch),
            toggleEnabled: #selector(toggleEnabled),
            pickStrike: #selector(pickStrike(_:)),
            pickRelease: #selector(pickRelease(_:)),
            delayChanged: #selector(delayChanged(_:)),
            chooseSound: #selector(chooseSound),
            clearSound: #selector(clearSound),
            testClick: #selector(testClick),
            toggleLoginItem: #selector(toggleLoginItem),
            quit: #selector(quit)
        )
    )

    /// Optional custom template icon loaded from `Resources/MenuBarIcon(.png/@2x.png)`.
    private lazy var customMenuIcon: NSImage? = {
        guard let img = Bundle.main.image(forResource: "MenuBarIcon") else { return nil }
        img.isTemplate = true // lets macOS adapt tint for light/dark menu bars
        img.size = NSSize(width: 18, height: 18)
        return img
    }()

    init(engine: SolenoidEngine) {
        self.engine = engine
        super.init()
        self.engine.onStateChanged = { [weak self] in
            self?.updateStatusIcon()
        }
    }

    /// Creates the menu bar item and starts the underlying `SolenoidEngine`.
    func start() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        let menu = NSMenu()
        menu.delegate = self
        statusItem.menu = menu

        engine.start()
        updateStatusIcon()
    }

    // MARK: Status icon rendering

    private func updateStatusIcon() {
        guard let button = statusItem?.button else { return }

        let listening = engine.isKeyListenerRunning
        if listening, let customIcon = customMenuIcon {
            button.image = customIcon
            button.title = ""
            button.appearsDisabled = !engine.isEnabled
            return
        }

        let symbolName = listening ? "keyboard" : "exclamationmark.triangle"
        if let symbolImage = NSImage(
            systemSymbolName: symbolName,
            accessibilityDescription: "Solenoid Keys"
        ) {
            symbolImage.isTemplate = true
            button.image = symbolImage
            button.title = ""
        } else {
            button.image = nil
            button.title = listening ? "⌨" : "⚠︎"
        }
        button.appearsDisabled = !engine.isEnabled
    }

    // MARK: NSMenuDelegate

    /// Rebuilds the menu on every open so diagnostics and checkmarks stay current.
    func menuNeedsUpdate(_ menu: NSMenu) {
        delayLabel = menuBuilder.populate(menu: menu, using: engine)
    }

    // MARK: User actions

    @objc private func toggleEnabled() {
        engine.toggleEnabled()
    }

    @objc private func pickStrike(_ sender: NSMenuItem) {
        engine.setStrikeWaveform(HapticWaveform(rawValue: Int32(sender.tag)))
    }

    @objc private func pickRelease(_ sender: NSMenuItem) {
        engine.setReleaseWaveform(HapticWaveform(rawValue: Int32(sender.tag)))
    }

    @objc private func delayChanged(_ sender: NSSlider) {
        let isMouseUp = NSApp.currentEvent?.type == .leftMouseUp
        engine.setReleaseDelayMs(sender.doubleValue, preview: isMouseUp)
        delayLabel?.stringValue = StatusMenuBuilder.delayLabelText(for: engine.releaseDelayMs)
    }

    @objc private func chooseSound() {
        NSApp.activate(ignoringOtherApps: true)
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.audio]
        panel.canChooseDirectories = false
        panel.message = "Pick a short solenoid / click sample"
        if panel.runModal() == .OK, let url = panel.url {
            engine.setSoundPath(url.path)
        }
    }

    @objc private func clearSound() {
        engine.setSoundPath(nil, preview: false)
    }

    @objc private func testClick() {
        engine.triggerSolenoidClick()
    }

    @objc private func openPrivacySettings() {
        NSWorkspace.shared.open(Self.inputMonitoringSettingsURL)
    }

    @objc private func toggleLoginItem() {
        guard #available(macOS 13, *) else { return }
        do {
            let outcome = try engine.toggleLoginItem()
            if outcome == .requiresSystemApproval {
                showAlert(
                    title: "Approve in System Settings",
                    message: "Turn on Solenoid Keys in System Settings > General > Login Items."
                )
            }
        } catch {
            showAlert(
                title: "Couldn't change Open at Login",
                message: error.localizedDescription
            )
        }
    }

    /// Restarts the app bundle (Input Monitoring often takes effect only after relaunch).
    @objc private func relaunch() {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/sh")
        process.arguments = ["-c", "sleep 1; /usr/bin/open \"$1\"", "sh", Bundle.main.bundlePath]
        try? process.run()
        NSApp.terminate(nil)
    }

    @objc private func quit() {
        NSApp.terminate(nil)
    }

    // MARK: Alerts

    private func showAlert(title: String, message: String) {
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = message
        alert.runModal()
    }
}
