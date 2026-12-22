import AppKit

/// What people see when they open the downloaded app: one button to install
/// the keyboard, then how to use it.
public final class SetupWindow: NSObject, NSWindowDelegate {
    private let installer: Installer
    let window = NSWindow(
        contentRect: NSRect(x: 0, y: 0, width: 520, height: 300),
        styleMask: [.titled, .closable], backing: .buffered, defer: false
    )

    public init(installer: Installer) {
        self.installer = installer
        super.init()
        window.title = "ԱԲԳ Armenian Keyboard"
        window.isReleasedWhenClosed = false
        window.delegate = self
        showIntro()
    }

    /// Runs as an ordinary app until the window is closed.
    public func run() -> Never {
        let app = NSApplication.shared
        app.setActivationPolicy(.regular)
        let menu = NSMenu(), appMenu = NSMenu()
        appMenu.addItem(withTitle: "Quit", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        let item = NSMenuItem()
        item.submenu = appMenu
        menu.addItem(item)
        app.mainMenu = menu
        window.center()
        window.makeKeyAndOrderFront(nil)
        app.activate(ignoringOtherApps: true)
        app.run()
        exit(0)
    }

    public func windowWillClose(_ notification: Notification) { NSApp?.terminate(nil) }

    // MARK: Pages

    func showIntro() {
        let installed = installer.installedVersion
        var rows: [NSView] = [
            label("ԱԲԳ Armenian Keyboard", size: 24, weight: .bold),
            label("Every Armenian letter on its own key, with suggestions and autocorrect.", size: 14),
            bullets([
                "Works offline. It never connects to the internet.",
                "What it learns from your typing stays on this Mac.",
                "Installs for your account only. No password needed.",
            ]),
        ]
        let status = installed.map { $0 == installer.version ? "Version \($0) is installed." : "Version \($0) is installed. This is version \(installer.version)." }
            ?? "Version \(installer.version)"
        rows.append(label(status, size: 12, color: .secondaryLabelColor))

        let install = button(installed == nil ? "Install" : installed == installer.version ? "Reinstall" : "Update", #selector(install(_:)))
        install.keyEquivalent = "\r"
        var buttons: [NSView] = [install]
        if installed != nil { buttons.insert(button("Remove", #selector(remove(_:))), at: 0) }
        rows.append(buttonRow(buttons))
        show(rows, width: 520)
    }

    func showReady(_ outcome: Installer.Outcome) {
        Settings.skipFirstUse()
        var rows: [NSView] = []
        if outcome == .ready {
            rows.append(label("ԱԲԳ is installed", size: 24, weight: .bold))
            rows.append(label("Switch to it from the keyboard menu in the menu bar, or press Control-Space or the 🌐 key.", size: 14))
        } else {
            rows.append(label("One more step", size: 24, weight: .bold))
            rows.append(label("Add the keyboard in System Settings: Keyboard › Text Input › Edit › + › Armenian › ԱԲԳ.", size: 14))
            rows.append(button("Open Keyboard Settings", #selector(openSettings(_:))))
        }
        rows.append(keys([
            ("Tab", "takes the grey suggestion"),
            ("↓", "shows other choices"),
            ("Space", "fixes a misspelled word; Delete right after brings yours back"),
        ]))
        let layout = LayoutView(frame: NSRect(origin: .zero, size: LayoutView.size))
        layout.widthAnchor.constraint(equalToConstant: LayoutView.size.width).isActive = true
        layout.heightAnchor.constraint(equalToConstant: LayoutView.size.height).isActive = true
        rows.append(layout)
        rows.append(label("More settings are in the keyboard menu while ԱԲԳ is selected.", size: 12, color: .secondaryLabelColor))
        let done = button("Done", #selector(done(_:)))
        done.keyEquivalent = "\r"
        rows.append(buttonRow([done]))
        show(rows, width: LayoutView.size.width + 56)
    }

    // MARK: Actions

    @objc private func install(_ sender: Any?) {
        do {
            showReady(try installer.install())
        } catch {
            alert("The keyboard could not be installed.", error.localizedDescription)
        }
    }

    @objc private func remove(_ sender: Any?) {
        do {
            try installer.uninstall()
            showIntro()
            alert("The keyboard was removed.", "Your personal dictionary and learned phrases are still in \(Installer.personalFolder). Delete that folder to remove them too.")
        } catch {
            alert("The keyboard could not be removed.", error.localizedDescription)
        }
    }

    @objc private func openSettings(_ sender: Any?) {
        if let url = URL(string: "x-apple.systempreferences:com.apple.Keyboard-Settings.extension") {
            NSWorkspace.shared.open(url)
        }
    }

    @objc private func done(_ sender: Any?) { window.close() }

    private func alert(_ title: String, _ detail: String) {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = detail
        alert.beginSheetModal(for: window)
    }

    // MARK: Building blocks

    private func show(_ rows: [NSView], width: CGFloat) {
        let stack = NSStackView(views: rows)
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 14
        stack.edgeInsets = NSEdgeInsets(top: 26, left: 28, bottom: 22, right: 28)
        stack.translatesAutoresizingMaskIntoConstraints = false
        stack.widthAnchor.constraint(equalToConstant: width).isActive = true
        for row in rows where row is NSTextField || row is NSStackView {
            row.widthAnchor.constraint(equalTo: stack.widthAnchor, constant: -56).isActive = true
        }
        let content = NSView()
        content.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: content.topAnchor), stack.bottomAnchor.constraint(equalTo: content.bottomAnchor),
            stack.leadingAnchor.constraint(equalTo: content.leadingAnchor), stack.trailingAnchor.constraint(equalTo: content.trailingAnchor),
        ])
        window.contentView = content
        content.layoutSubtreeIfNeeded()
        let centre = NSPoint(x: window.frame.midX, y: window.frame.midY)
        window.setContentSize(stack.fittingSize)
        if window.isVisible { window.setFrameOrigin(NSPoint(x: centre.x - window.frame.width / 2, y: centre.y - window.frame.height / 2)) }
    }

    private func label(_ text: String, size: CGFloat, weight: NSFont.Weight = .regular, color: NSColor = .labelColor) -> NSTextField {
        let label = NSTextField(wrappingLabelWithString: text)
        label.font = .systemFont(ofSize: size, weight: weight)
        label.textColor = color
        label.isSelectable = false
        return label
    }

    private func bullets(_ lines: [String]) -> NSTextField {
        label(lines.map { "•  " + $0 }.joined(separator: "\n"), size: 13, color: .secondaryLabelColor)
    }

    private func keys(_ rows: [(String, String)]) -> NSGridView {
        func cell(_ text: String, _ weight: NSFont.Weight) -> NSTextField {
            let cell = NSTextField(labelWithString: text)
            cell.font = .systemFont(ofSize: 13, weight: weight)
            return cell
        }
        let grid = NSGridView(views: rows.map { [cell($0.0, .semibold), cell($0.1, .regular)] })
        grid.rowSpacing = 5
        grid.columnSpacing = 14
        return grid
    }

    private func button(_ title: String, _ action: Selector) -> NSButton {
        let button = NSButton(title: title, target: self, action: action)
        button.controlSize = .large
        return button
    }

    /// Buttons at the right edge, the main one last.
    private func buttonRow(_ buttons: [NSView]) -> NSStackView {
        let spacer = NSView()
        spacer.setContentHuggingPriority(.defaultLow, for: .horizontal)
        let row = NSStackView(views: [spacer] + buttons)
        row.orientation = .horizontal
        row.spacing = 10
        return row
    }
}
