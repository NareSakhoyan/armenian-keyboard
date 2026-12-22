import Foundation
import Testing
@testable import InputMethod

@Suite struct InstallerTests {
    private let files = FileManager.default
    private let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    private var home: URL { root.appendingPathComponent("home") }

    /// A stand-in for the downloaded app.
    private func download(version: String) throws -> URL {
        let app = root.appendingPathComponent("Downloads \(version)/Armenian Keyboard.app")
        try files.createDirectory(at: app.appendingPathComponent("Contents"), withIntermediateDirectories: true)
        let info = ["CFBundleShortVersionString": version] as NSDictionary
        try info.write(to: app.appendingPathComponent("Contents/Info.plist"))
        return app
    }

    private func installer(_ version: String, turnsOn: Bool = true) throws -> Installer {
        var installer = Installer(source: try download(version: version), home: home)
        installer.register = { _ in true }
        installer.turnOn = { turnsOn }
        installer.turnOff = {}
        installer.turnOffOldLayout = {}
        installer.quit = { _ in }
        return installer
    }

    @Test func installedCopyLosesTheDownloadMark() throws {
        defer { try? files.removeItem(at: root) }
        let installer = try installer("1.0")
        let mark = "com.apple.quarantine", value = Array("0083;00000000;Safari;".utf8)
        let downloaded = try download(version: "1.0")
        for file in [downloaded, downloaded.appendingPathComponent("Contents/Info.plist")] {
            #expect(setxattr(file.path, mark, value, value.count, 0, 0) == 0)
        }
        #expect(try installer.install() == .ready)
        let installed = home.appendingPathComponent("Library/Input Methods/Armenian Keyboard.app")
        for file in [installed, installed.appendingPathComponent("Contents/Info.plist")] {
            #expect(getxattr(file.path, mark, nil, 0, 0, 0) == -1)
        }
        #expect(getxattr(downloaded.path, mark, nil, 0, 0, 0) > 0)
    }

    @Test func installsUpdatesAndRemoves() throws {
        defer { try? files.removeItem(at: root) }
        let first = try installer("1.0")
        #expect(first.installedVersion == nil)
        #expect(try first.install() == .ready)
        #expect(first.installedVersion == "1.0")

        // Things only the old version had must not survive an update.
        let leftover = home.appendingPathComponent("Library/Input Methods/Armenian Keyboard.app/Contents/old.txt")
        try "old".write(to: leftover, atomically: true, encoding: .utf8)
        let words = home.appendingPathComponent("Library/Application Support/Armenian Keyboard/words.txt")
        try files.createDirectory(at: words.deletingLastPathComponent(), withIntermediateDirectories: true)
        try "բառ".write(to: words, atomically: true, encoding: .utf8)

        let second = try installer("2.0")
        #expect(second.installedVersion == "1.0")
        #expect(try second.install() == .ready)
        #expect(second.installedVersion == "2.0")
        #expect(files.fileExists(atPath: leftover.path) == false)
        #expect(try files.contentsOfDirectory(atPath: home.appendingPathComponent("Library/Input Methods").path) == ["Armenian Keyboard.app"])

        try second.uninstall()
        #expect(second.installedVersion == nil)
        #expect(files.fileExists(atPath: words.path)) // personal files stay
        try second.uninstall() // removing twice is fine
    }

    @Test func saysWhenTheKeyboardStillHasToBeAdded() throws {
        defer { try? files.removeItem(at: root) }
        #expect(try installer("1.0", turnsOn: false).install() == .needsAdding)
        var unknown = try installer("1.0")
        unknown.register = { _ in false }
        #expect(try unknown.install() == .needsAdding)
    }

    @Test func removesTheLayoutOlderVersionsInstalled() throws {
        defer { try? files.removeItem(at: root) }
        let old = home.appendingPathComponent("Library/Keyboard Layouts/Armenian Basic.bundle")
        var turnedOff = 0
        var installer = try installer("1.0")
        installer.turnOffOldLayout = { turnedOff += 1 }

        _ = try installer.install() // nothing to remove
        #expect(turnedOff == 0)

        try files.createDirectory(at: old, withIntermediateDirectories: true)
        #expect(try installer.install() == .ready)
        #expect(files.fileExists(atPath: old.path) == false)
        #expect(turnedOff == 1)

        try files.createDirectory(at: old, withIntermediateDirectories: true)
        try installer.uninstall()
        #expect(files.fileExists(atPath: old.path) == false)
        #expect(turnedOff == 2)
    }

    @Test func keepsTheOldVersionIfTheNewOneCannotBeCopied() throws {
        defer { try? files.removeItem(at: root) }
        _ = try installer("1.0").install()
        var broken = Installer(source: root.appendingPathComponent("missing.app"), home: home)
        broken.quit = { _ in }
        broken.register = { _ in true }
        #expect(throws: (any Error).self) { try broken.install() }
        #expect(broken.installedVersion == "1.0")
    }

    @Test func knowsWhetherItIsTheInstalledCopy() {
        let installed = URL(fileURLWithPath: "/Users/someone/Library/Input Methods/Armenian Keyboard.app")
        #expect(Installer(source: installed, home: home).isInstalledCopy)
        #expect(Installer(source: URL(fileURLWithPath: "/Users/someone/Downloads/Armenian Keyboard.app"), home: home).isInstalledCopy == false)
    }
}
