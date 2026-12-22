import AppKit
import InputMethod
import InputMethodKit

let installer = Installer()

// Used by scripts/install.sh and scripts/uninstall.sh.
if CommandLine.arguments.contains("--install") {
    do {
        let outcome = try installer.install()
        print(outcome == .ready
            ? "Installed. Pick ԱԲԳ from the keyboard menu in the menu bar."
            : "Installed. Now add ԱԲԳ in System Settings > Keyboard > Text Input > Edit > + > Armenian.")
        exit(0)
    } catch {
        print("Could not install: \(error.localizedDescription)")
        exit(1)
    }
}
if CommandLine.arguments.contains("--uninstall") {
    do {
        try installer.uninstall()
        print("Removed. Your words and phrases are still in \(Installer.personalFolder).")
        exit(0)
    } catch {
        print("Could not remove: \(error.localizedDescription)")
        exit(1)
    }
}

// Opened by a person, from a download or a build folder: offer to install it.
if !installer.isInstalledCopy {
    SetupWindow(installer: installer).run()
}

// Keeps the class in the binary; macOS looks it up by name.
_ = ArmenianInputController.self

guard
    let connection = Bundle.main.object(forInfoDictionaryKey: "InputMethodConnectionName") as? String,
    let server = IMKServer(name: connection, bundleIdentifier: Bundle.main.bundleIdentifier)
else {
    fatalError("Run the built app bundle, not the bare executable.")
}

WordStore.shared.load()
// The installer asks a running copy to quit before it replaces it.
NotificationCenter.default.addObserver(forName: NSApplication.willTerminateNotification, object: nil, queue: .main) { _ in
    WordStore.shared.saveNow()
}
withExtendedLifetime(server) {
    NSApplication.shared.run()
}
