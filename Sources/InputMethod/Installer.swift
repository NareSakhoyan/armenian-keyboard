import AppKit
import Carbon

/// Puts the keyboard where macOS looks for it, for the current user only.
/// Nothing here needs an administrator password.
public struct Installer {
    public enum Outcome: Equatable {
        /// The keyboard is in the menu bar's keyboard menu.
        case ready
        /// macOS knows the keyboard, but the user has to add it in System Settings.
        case needsAdding
    }

    public static let personalFolder = "~/Library/Application Support/Armenian Keyboard"

    /// The app being run, which may sit in Downloads or a build folder.
    let source: URL
    let home: URL
    /// Tells macOS about the installed app, so no logout is needed.
    var register: (URL) -> Bool = { TISRegisterInputSource($0 as CFURL) == noErr }
    /// Adds ԱԲԳ to the keyboard menu. Returns false if it is still off afterwards.
    var turnOn: () -> Bool = Installer.enable
    var turnOff: () -> Void = { Installer.keyboards().forEach { TISDisableInputSource($0) } }
    /// Takes ԱԲԳ Basic out of the keyboard menu.
    var turnOffOldLayout: () -> Void = { Installer.sources(from: Installer.oldLayoutID).forEach { TISDisableInputSource($0) } }
    /// Quits a running copy, so its files can be replaced.
    var quit: (URL) -> Void = Installer.quitApp

    public init(source: URL = Bundle.main.bundleURL, home: URL = FileManager.default.homeDirectoryForCurrentUser) {
        self.source = source.standardizedFileURL
        self.home = home
    }

    var installedApp: URL { home.appendingPathComponent("Library/Input Methods/Armenian Keyboard.app") }
    /// ԱԲԳ Basic, a plain layout that versions up to 0.6.1 installed next to ԱԲԳ.
    var oldLayout: URL { home.appendingPathComponent("Library/Keyboard Layouts/Armenian Basic.bundle") }

    /// True when macOS started this copy as the keyboard itself.
    public var isInstalledCopy: Bool { source.path.contains("/Library/Input Methods/") }

    var installedVersion: String? { Self.version(of: installedApp) }
    var version: String { Self.version(of: source) ?? "" }

    private static func version(of app: URL) -> String? {
        let info = NSDictionary(contentsOf: app.appendingPathComponent("Contents/Info.plist"))
        return info?["CFBundleShortVersionString"] as? String
    }

    public func install() throws -> Outcome {
        if source != installedApp.standardizedFileURL {
            quit(installedApp)
            try replace(installedApp, with: source)
        }
        // The keyboard is in place by now, so a leftover layout is not a failure.
        try? removeOldLayout()
        return register(installedApp) && turnOn() ? .ready : .needsAdding
    }

    /// Leaves the personal dictionary and learned phrases alone.
    public func uninstall() throws {
        turnOff()
        quit(installedApp)
        if FileManager.default.fileExists(atPath: installedApp.path) {
            try FileManager.default.removeItem(at: installedApp)
        }
        try removeOldLayout()
    }

    private func removeOldLayout() throws {
        guard FileManager.default.fileExists(atPath: oldLayout.path) else { return }
        turnOffOldLayout()
        try FileManager.default.removeItem(at: oldLayout)
    }

    /// Copies first and swaps after, so a failed copy can't leave the user
    /// without the version they had.
    private func replace(_ target: URL, with new: URL) throws {
        let files = FileManager.default
        let staging = target.deletingLastPathComponent().appendingPathComponent(".installing-" + target.lastPathComponent)
        try files.createDirectory(at: target.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? files.removeItem(at: staging)
        try files.copyItem(at: new, to: staging)
        Self.removeDownloadMark(from: staging)
        if files.fileExists(atPath: target.path) { try files.removeItem(at: target) }
        try files.moveItem(at: staging, to: target)
    }

    /// The person already agreed to open the download. The copy keeps macOS's
    /// download mark, and macOS won't start a marked keyboard in the background:
    /// it is listed, but typing does nothing.
    private static func removeDownloadMark(from app: URL) {
        removexattr(app.path, "com.apple.quarantine", XATTR_NOFOLLOW)
        for case let file as URL in FileManager.default.enumerator(at: app, includingPropertiesForKeys: nil) ?? .init() {
            removexattr(file.path, "com.apple.quarantine", XATTR_NOFOLLOW)
        }
    }

    // MARK: macOS

    static let oldLayoutID = "io.github.armkeyboard.keyboardlayout.ArmenianBasic"

    /// The keyboard and its app, as macOS lists them, whether on or off.
    private static func keyboards() -> [TISInputSource] {
        Bundle.main.bundleIdentifier.map(sources(from:)) ?? []
    }

    /// Everything macOS lists for one bundle, whether on or off.
    private static func sources(from bundle: String) -> [TISInputSource] {
        let filter = [kTISPropertyBundleID as String: bundle] as CFDictionary
        return TISCreateInputSourceList(filter, true)?.takeRetainedValue() as? [TISInputSource] ?? []
    }

    private static func enable() -> Bool {
        let found = keyboards()
        found.forEach { TISEnableInputSource($0) }
        // Only the keyboard itself can be picked; its app is listed but can't.
        return found.contains { isTrue($0, kTISPropertyInputSourceIsSelectCapable) && isTrue($0, kTISPropertyInputSourceIsEnabled) }
    }

    private static func isTrue(_ source: TISInputSource, _ property: CFString) -> Bool {
        guard let value = TISGetInputSourceProperty(source, property) else { return false }
        return CFBooleanGetValue(Unmanaged<CFBoolean>.fromOpaque(value).takeUnretainedValue())
    }

    private static func quitApp(_ app: URL) {
        let path = app.standardizedFileURL.path
        let running = NSWorkspace.shared.runningApplications.filter {
            $0.bundleURL?.standardizedFileURL.path == path && $0.processIdentifier != getpid()
        }
        // Ask first, so it can save what it learned.
        running.forEach { $0.terminate() }
        let deadline = Date() + 2
        while running.contains(where: { !$0.isTerminated }), Date() < deadline {
            RunLoop.current.run(until: Date() + 0.1)
        }
        running.filter { !$0.isTerminated }.forEach { $0.forceTerminate() }
    }
}
