import Cocoa
import ServiceManagement

final class SettingsWindowController: NSObject, NSWindowDelegate {
    private var window: NSWindow?
    private var fdaStatusLabel: NSTextField?
    private var autoStartCheckbox: NSButton?
    private var autoStartStatusLabel: NSTextField?

    private let fdaSettingsURL = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles")!
    private let loginItemsSettingsURL = URL(string: "x-apple.systempreferences:com.apple.LoginItems-Settings.extension")!
    private let extensionsSettingsURL = URL(string: "x-apple.systempreferences:com.apple.ExtensionsPreferences?extensionPoint=com.apple.FinderSync")!

    private let contentWidth: CGFloat = 532

    func show() {
        if window == nil {
            buildWindow()
        }
        refreshState()
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }

    // MARK: - Window construction

    private func buildWindow() {
        let w = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 580, height: 560),
            styleMask: [.titled, .closable, .miniaturizable],
            backing: .buffered,
            defer: false
        )
        w.title = "FinderPlus 设置"
        w.isReleasedWhenClosed = false
        w.delegate = self
        w.center()

        let content = NSView()
        w.contentView = content

        let stack = NSStackView()
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 10
        stack.translatesAutoresizingMaskIntoConstraints = false
        content.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: content.topAnchor, constant: 20),
            stack.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 24),
            stack.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -24),
            stack.bottomAnchor.constraint(lessThanOrEqualTo: content.bottomAnchor, constant: -20)
        ])

        // Full Disk Access section
        stack.addArrangedSubview(heading("完全磁盘访问权限"))
        stack.addArrangedSubview(body(
            "为避免每次在桌面、文稿、下载或外置磁盘上新建、剪切或粘贴文件时弹出权限询问，建议开启完全磁盘访问权限。\n" +
            "方法：点击下方按钮打开系统设置，在“完全磁盘访问权限”中点击“+”，选择 /Applications/FinderPlus.app，并打开右侧开关。"
        ))

        let fdaStatus = statusLabel("当前状态：检测中…")
        fdaStatusLabel = fdaStatus
        stack.addArrangedSubview(fdaStatus)
        stack.addArrangedSubview(row([
            button("打开完全磁盘访问权限设置", action: #selector(openFullDiskAccess(_:))),
            button("重新检测", action: #selector(refreshClicked(_:))),
            button("重启 FinderPlus", action: #selector(restartApp(_:)))
        ]))
        stack.addArrangedSubview(body(
            "授予权限后需重启 FinderPlus 才会生效；重启后点击“重新检测”确认状态变为“已授权”。"
        ))

        stack.addArrangedSubview(separator())

        // Launch at login section
        stack.addArrangedSubview(heading("开机自启"))
        let checkbox = NSButton(
            checkboxWithTitle: "登录时自动启动 FinderPlus",
            target: self,
            action: #selector(toggleAutoStart(_:))
        )
        autoStartCheckbox = checkbox
        stack.addArrangedSubview(checkbox)

        let autoStatus = statusLabel("")
        autoStartStatusLabel = autoStatus
        stack.addArrangedSubview(autoStatus)
        stack.addArrangedSubview(row([
            button("打开登录项设置", action: #selector(openLoginItems(_:)))
        ]))

        stack.addArrangedSubview(separator())

        // Finder extension section
        stack.addArrangedSubview(heading("访达扩展"))
        stack.addArrangedSubview(body(
            "如果右键菜单没有出现，请在系统设置的访达扩展页面确认 FinderPlus 已开启，必要时重新登录或重启电脑。"
        ))
        stack.addArrangedSubview(row([
            button("打开访达扩展设置", action: #selector(openFinderExtensions(_:)))
        ]))

        window = w
    }

    private func heading(_ text: String) -> NSTextField {
        let label = NSTextField(labelWithString: text)
        label.font = NSFont.systemFont(ofSize: 15, weight: .semibold)
        return label
    }

    private func body(_ text: String) -> NSTextField {
        let label = NSTextField(wrappingLabelWithString: text)
        label.font = NSFont.systemFont(ofSize: 13)
        label.textColor = .secondaryLabelColor
        label.preferredMaxLayoutWidth = contentWidth
        return label
    }

    private func statusLabel(_ text: String) -> NSTextField {
        let label = NSTextField(labelWithString: text)
        label.font = NSFont.systemFont(ofSize: 13, weight: .medium)
        return label
    }

    private func button(_ title: String, action: Selector) -> NSButton {
        let b = NSButton(title: title, target: self, action: action)
        b.bezelStyle = .rounded
        return b
    }

    private func row(_ views: [NSView], spacing: CGFloat = 8) -> NSStackView {
        let s = NSStackView(views: views)
        s.orientation = .horizontal
        s.alignment = .centerY
        s.spacing = spacing
        return s
    }

    private func separator() -> NSBox {
        let box = NSBox()
        box.boxType = .separator
        box.translatesAutoresizingMaskIntoConstraints = false
        box.widthAnchor.constraint(equalToConstant: contentWidth).isActive = true
        return box
    }

    // MARK: - State refresh

    private func refreshState() {
        let granted = SettingsWindowController.hasFullDiskAccess()
        fdaStatusLabel?.stringValue = granted ? "当前状态：已授权" : "当前状态：未授权"
        fdaStatusLabel?.textColor = granted ? .systemGreen : .systemOrange
        refreshAutoStart()
    }

    private func refreshAutoStart() {
        let status = SMAppService.mainApp.status
        switch status {
        case .enabled:
            autoStartCheckbox?.state = .on
            autoStartStatusLabel?.stringValue = "状态：已启用"
            autoStartStatusLabel?.textColor = .systemGreen
        case .notRegistered:
            autoStartCheckbox?.state = .off
            autoStartStatusLabel?.stringValue = "状态：已关闭"
            autoStartStatusLabel?.textColor = .secondaryLabelColor
        case .requiresApproval:
            autoStartCheckbox?.state = .on
            autoStartStatusLabel?.stringValue = "状态：需要在“系统设置 > 通用 > 登录项与扩展”中允许 FinderPlus"
            autoStartStatusLabel?.textColor = .systemOrange
        case .notFound:
            autoStartCheckbox?.state = .off
            autoStartStatusLabel?.stringValue = "状态：无法设置（请将 FinderPlus.app 放到 /Applications）"
            autoStartStatusLabel?.textColor = .systemOrange
        @unknown default:
            autoStartCheckbox?.state = .off
            autoStartStatusLabel?.stringValue = "状态：未知"
            autoStartStatusLabel?.textColor = .secondaryLabelColor
        }
    }

    static func hasFullDiskAccess() -> Bool {
        let candidates = [
            NSHomeDirectory() + "/Library/Application Support/com.apple.TCC/TCC.db",
            "/Library/Application Support/com.apple.TCC/TCC.db"
        ]
        for path in candidates {
            if let handle = FileHandle(forReadingAtPath: path) {
                handle.closeFile()
                return true
            }
        }
        return false
    }

    // MARK: - Actions

    @objc private func openFullDiskAccess(_ sender: Any?) {
        NSWorkspace.shared.open(fdaSettingsURL)
    }

    @objc private func openLoginItems(_ sender: Any?) {
        NSWorkspace.shared.open(loginItemsSettingsURL)
    }

    @objc private func openFinderExtensions(_ sender: Any?) {
        NSWorkspace.shared.open(extensionsSettingsURL)
    }

    @objc private func refreshClicked(_ sender: Any?) {
        refreshState()
    }

    @objc private func toggleAutoStart(_ sender: NSButton) {
        UserDefaults.standard.set(true, forKey: "LoginItemConfigured")
        let service = SMAppService.mainApp
        let status = service.status
        do {
            if sender.state == .on {
                if status == .notRegistered || status == .notFound {
                    try service.register()
                }
            } else {
                if status != .notRegistered {
                    try service.unregister()
                }
            }
        } catch {
            showAlert("设置开机自启失败", error.localizedDescription)
        }
        refreshAutoStart()
    }

    @objc private func restartApp(_ sender: Any?) {
        let appPath = Bundle.main.bundleURL.path
        let escaped = "'" + appPath.replacingOccurrences(of: "'", with: "'\\''") + "'"
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/sh")
        process.arguments = ["-c", "sleep 1; /usr/bin/open -g \(escaped)"]
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        do {
            try process.run()
        } catch {
            showAlert("重启失败", error.localizedDescription)
            return
        }
        NSApp.terminate(nil)
    }

    private func showAlert(_ title: String, _ message: String) {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = message
        alert.addButton(withTitle: "好")
        alert.runModal()
    }
}
