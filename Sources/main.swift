import AppKit
import IOKit.ps
import ServiceManagement

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private static let autoKey = "autoByPowerSource"

    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let menu = NSMenu()
    private let toggleItem = NSMenuItem(title: "Prevent Sleep", action: #selector(toggleSleep), keyEquivalent: "")
    private let autoItem = NSMenuItem(title: "Auto-switch on Charger Plug/Unplug", action: #selector(toggleAuto), keyEquivalent: "")
    private let stateItem = NSMenuItem(title: "", action: nil, keyEquivalent: "")
    private let loginItem = NSMenuItem(title: "Launch at Login", action: #selector(toggleLogin), keyEquivalent: "")
    private var lastOnAC: Bool?

    private var autoEnabled: Bool {
        get { UserDefaults.standard.bool(forKey: Self.autoKey) }
        set { UserDefaults.standard.set(newValue, forKey: Self.autoKey) }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        toggleItem.target = self
        autoItem.target = self
        loginItem.target = self
        stateItem.isEnabled = false

        menu.delegate = self
        menu.addItem(stateItem)
        menu.addItem(.separator())
        menu.addItem(toggleItem)
        menu.addItem(autoItem)
        menu.addItem(loginItem)
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "Quit", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
        statusItem.menu = menu

        UserDefaults.standard.register(defaults: [Self.autoKey: true])
        lastOnAC = PowerSource.isOnAC()
        startPowerSourceMonitoring()
        enableLaunchAtLoginOnFirstRun()
        refresh()
    }

    /// Only once, so turning it off later sticks. Skipped for dev builds so
    /// the login item doesn't point at the build folder.
    private func enableLaunchAtLoginOnFirstRun() {
        let key = "didSetUpLaunchAtLogin"
        guard !UserDefaults.standard.bool(forKey: key),
              Bundle.main.bundlePath.hasPrefix("/Applications/") else { return }
        UserDefaults.standard.set(true, forKey: key)
        if SMAppService.mainApp.status != .enabled {
            try? SMAppService.mainApp.register()
        }
    }

    private func startPowerSourceMonitoring() {
        let context = Unmanaged.passUnretained(self).toOpaque()
        let source = IOPSNotificationCreateRunLoopSource({ context in
            guard let context else { return }
            let delegate = Unmanaged<AppDelegate>.fromOpaque(context).takeUnretainedValue()
            DispatchQueue.main.async { delegate.powerSourceChanged() }
        }, context)?.takeRetainedValue()
        if let source {
            CFRunLoopAddSource(CFRunLoopGetMain(), source, .defaultMode)
        }
    }

    /// IOPS notifications also fire for battery percentage updates, so only
    /// act on an actual plug/unplug. Manual toggles stay until the next one.
    private func powerSourceChanged() {
        let onAC = PowerSource.isOnAC()
        guard onAC != lastOnAC else { return }
        lastOnAC = onAC
        guard autoEnabled else { return }
        if Pmset.isSleepDisabled() != onAC, let error = Pmset.setSleepDisabled(onAC) {
            showError("Could not change sleep setting", error)
        }
        refresh()
    }

    @objc private func toggleAuto() {
        autoEnabled.toggle()
        refresh()
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        refresh()
    }

    private func refresh() {
        let disabled = Pmset.isSleepDisabled()
        toggleItem.state = disabled ? .on : .off
        stateItem.title = disabled ? "Sleep is disabled" : "Sleep is enabled"
        autoItem.state = autoEnabled ? .on : .off
        loginItem.state = SMAppService.mainApp.status == .enabled ? .on : .off

        statusItem.button?.image = nil
        statusItem.button?.title = disabled ? "🫨" : "🥱"
        statusItem.button?.toolTip = stateItem.title
    }

    @objc private func toggleSleep() {
        let target = !Pmset.isSleepDisabled()
        if let error = Pmset.setSleepDisabled(target) {
            showError("Could not change sleep setting", error)
        }
        refresh()
    }

    @objc private func toggleLogin() {
        do {
            if SMAppService.mainApp.status == .enabled {
                try SMAppService.mainApp.unregister()
            } else {
                try SMAppService.mainApp.register()
            }
        } catch {
            showError("Could not change login item", error.localizedDescription)
        }
        refresh()
    }

    private func showError(_ title: String, _ message: String) {
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = message
        alert.alertStyle = .warning
        alert.runModal()
    }
}

enum PowerSource {
    static func isOnAC() -> Bool {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let type = IOPSGetProvidingPowerSourceType(info)?.takeUnretainedValue() else {
            return true
        }
        return (type as String) == kIOPSACPowerValue
    }
}

enum Pmset {
    static func isSleepDisabled() -> Bool {
        let result = run("/usr/bin/pmset", ["-g"])
        for line in result.output.split(separator: "\n") {
            let parts = line.split(whereSeparator: { $0 == " " || $0 == "\t" })
            if parts.count >= 2, parts[0] == "SleepDisabled" {
                return parts[1] == "1"
            }
        }
        return false
    }

    /// Returns nil on success, or an error message.
    static func setSleepDisabled(_ disabled: Bool) -> String? {
        let value = disabled ? "1" : "0"

        // Passwordless path, works if the sudoers rule from install-sudoers.sh is installed.
        let sudo = run("/usr/bin/sudo", ["-n", "/usr/bin/pmset", "-a", "disablesleep", value])
        if sudo.status == 0 { return nil }

        let script = "do shell script \"/usr/bin/pmset -a disablesleep \(value)\" with administrator privileges"
        let osa = run("/usr/bin/osascript", ["-e", script])
        if osa.status == 0 { return nil }
        if osa.error.contains("-128") { return nil }
        return osa.error.isEmpty ? "osascript exited with status \(osa.status)" : osa.error
    }

    private static func run(_ path: String, _ args: [String]) -> (status: Int32, output: String, error: String) {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: path)
        process.arguments = args
        let out = Pipe()
        let err = Pipe()
        process.standardOutput = out
        process.standardError = err
        process.standardInput = FileHandle.nullDevice
        do {
            try process.run()
        } catch {
            return (-1, "", error.localizedDescription)
        }
        let outData = out.fileHandleForReading.readDataToEndOfFile()
        let errData = err.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return (
            process.terminationStatus,
            String(decoding: outData, as: UTF8.self),
            String(decoding: errData, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
        )
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
