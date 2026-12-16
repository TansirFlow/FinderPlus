import Cocoa
import Darwin
import ServiceManagement

private let cutPasteboardType = NSPasteboard.PasteboardType("com.tansor.finderplus.cut-files")
private let extensionBundleID = "com.tansor.finderplus.ext"

private var instanceLockHandle: FileHandle?

private func acquireSingleInstanceLockOrExit() {
    let lockPath = (NSTemporaryDirectory() as NSString).appendingPathComponent("com.tansor.finderplus.instance.lock")
    let fm = FileManager.default
    if !fm.fileExists(atPath: lockPath) {
        fm.createFile(atPath: lockPath, contents: nil, attributes: [.posixPermissions: 0o600])
    }
    guard let handle = FileHandle(forUpdatingAtPath: lockPath) else { return }
    if flock(handle.fileDescriptor, LOCK_EX | LOCK_NB) != 0 {
        try? handle.close()
        exit(0)
    }
    instanceLockHandle = handle
    handle.truncateFile(atOffset: 0)
    handle.write(Data("\(getpid())\n".utf8))
}

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private var statusItem: NSStatusItem?
    private var statusMenu: NSMenu?
    private var versionItem: NSMenuItem?
    private var updateItem: NSMenuItem?

    private var latestRelease: GitHubRelease?
    private var isCheckingUpdate = false
    private var updateTimer: Timer?
    private var settingsWindowController: SettingsWindowController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        setupStatusItem()
        registerExtensionAndLaunchItem()
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) { [weak self] in
            self?.checkForUpdatesSilently()
        }
        updateTimer = Timer.scheduledTimer(withTimeInterval: 24 * 60 * 60, repeats: true) { [weak self] _ in
            self?.checkForUpdatesSilently()
        }
    }

    // MARK: - Status item

    private func setupStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = item.button {
            if let symbol = NSImage(systemSymbolName: "folder.badge.plus", accessibilityDescription: "FinderPlus") {
                symbol.isTemplate = true
                button.image = symbol
            } else {
                button.title = "FP"
            }
            button.toolTip = "FinderPlus"
        }

        let menu = NSMenu()
        menu.autoenablesItems = false
        menu.delegate = self

        let version = NSMenuItem(title: "FinderPlus", action: nil, keyEquivalent: "")
        version.isEnabled = false
        menu.addItem(version)
        versionItem = version

        menu.addItem(.separator())

        let update = NSMenuItem(title: "检查更新…", action: #selector(updateAction(_:)), keyEquivalent: "")
        update.target = self
        menu.addItem(update)
        updateItem = update

        let settings = NSMenuItem(title: "设置…", action: #selector(openSettings(_:)), keyEquivalent: ",")
        settings.target = self
        menu.addItem(settings)

        let help = NSMenuItem(title: "使用说明…", action: #selector(showHelp(_:)), keyEquivalent: "")
        help.target = self
        menu.addItem(help)

        let github = NSMenuItem(title: "GitHub 仓库", action: #selector(openHomepage(_:)), keyEquivalent: "")
        github.target = self
        menu.addItem(github)

        menu.addItem(.separator())

        let quit = NSMenuItem(title: "退出 FinderPlus", action: #selector(quitApp(_:)), keyEquivalent: "q")
        quit.target = self
        menu.addItem(quit)

        item.menu = menu
        statusItem = item
        statusMenu = menu
        refreshMenuItems()
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        refreshMenuItems()
    }

    private func refreshMenuItems() {
        versionItem?.title = "FinderPlus v\(UpdateChecker.currentVersion())"
        if isCheckingUpdate {
            updateItem?.title = "正在检查更新…"
            updateItem?.isEnabled = false
        } else if let release = latestRelease {
            updateItem?.title = "发现新版本 v\(release.version)…"
            updateItem?.isEnabled = true
        } else {
            updateItem?.title = "检查更新…"
            updateItem?.isEnabled = true
        }
    }

    // MARK: - Extension registration / login item

    private func registerExtensionAndLaunchItem() {
        DispatchQueue.global(qos: .utility).async {
            let bundlePath = Bundle.main.bundleURL.path
            let appexPath = Bundle.main.bundleURL
                .appendingPathComponent("Contents/PlugIns/FinderPlusExt.appex").path
            let lsregister = "/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister"

            Self.runProcess(lsregister, ["-f", bundlePath])
            Self.runProcess("/usr/bin/pluginkit", ["-a", appexPath])
            Self.runProcess("/usr/bin/pluginkit", ["-e", "use", "-i", extensionBundleID])
        }

        let defaults = UserDefaults.standard
        if defaults.object(forKey: "LoginItemConfigured") == nil {
            defaults.set(true, forKey: "LoginItemConfigured")
            let service = SMAppService.mainApp
            switch service.status {
            case .notRegistered, .notFound:
                try? service.register()
            default:
                break
            }
        }
    }

    private static func runProcess(_ path: String, _ arguments: [String]) {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: path)
        process.arguments = arguments
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        try? process.run()
        process.waitUntilExit()
    }

    // MARK: - URL dispatch

    func application(_ application: NSApplication, open urls: [URL]) {
        for url in urls {
            handle(url)
        }
    }

    private func handle(_ url: URL) {
        guard url.scheme == "finderplus" else { return }
        let action = url.host ?? ""
        let queryItems = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []

        func single(_ name: String) -> String? {
            queryItems.first { $0.name == name }?.value
        }
        func all(_ name: String) -> [String] {
            queryItems.filter { $0.name == name }.compactMap { $0.value }
        }

        switch action {
        case "newfile":
            guard let dir = single("dir"), let type = single("type") else { return }
            createNewFile(in: dir, type: type)
        case "copypath":
            copyPaths(all("path"))
        case "cut":
            cutFiles(all("path"))
        case "paste":
            guard let dir = single("dir") else { return }
            pasteFiles(into: dir)
        case "terminal":
            guard let dir = single("dir") else { return }
            openTerminal(at: dir)
        case "gotofolder":
            let dir = single("dir") ?? FileManager.default.homeDirectoryForCurrentUser.path
            showGoToFolder(prefill: dir)
        case "opennewwindow":
            guard let dir = single("dir") else { return }
            openInNewWindow(at: dir)
        case "checkupdate":
            checkForUpdatesInteractive()
        default:
            break
        }
    }

    // MARK: - New file

    private func createNewFile(in dirPath: String, type: String) {
        let fm = FileManager.default
        guard fm.fileExists(atPath: dirPath) else {
            showAlert("新建文件失败", "目标文件夹不存在：\(dirPath)")
            return
        }

        let dirURL = URL(fileURLWithPath: dirPath, isDirectory: true)
        let fileName: String

        switch type {
        case "txt":
            fileName = "未命名.txt"
        case "md":
            fileName = "未命名.md"
        case "json":
            fileName = "未命名.json"
        case "custom":
            guard let name = promptFileName() else { return }
            fileName = name
        default:
            return
        }

        let target = uniqueURL(in: dirURL, fileName: fileName)
        if fm.createFile(atPath: target.path, contents: Data(), attributes: nil) {
            NSWorkspace.shared.activateFileViewerSelecting([target])
        } else {
            showAlert("新建文件失败", "无法在 \(dirPath) 创建文件，请检查写入权限。")
        }
    }

    private func promptFileName() -> String? {
        let alert = NSAlert()
        alert.messageText = "新建文件"
        alert.informativeText = "输入文件名（不带扩展名时自动补 .txt）："
        alert.addButton(withTitle: "创建")
        alert.addButton(withTitle: "取消")

        let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 260, height: 24))
        field.stringValue = "未命名.txt"
        field.placeholderString = "文件名"
        alert.accessoryView = field
        alert.window.initialFirstResponder = field

        NSApp.activate(ignoringOtherApps: true)
        let response = alert.runModal()
        guard response == .alertFirstButtonReturn else { return nil }

        var name = field.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return nil }
        guard !name.contains("/") && !name.contains(":") && name != "." && name != ".." else {
            showAlert("文件名无效", "文件名不能包含 “/” 或 “:”，也不能是 “.” 或 “..”。")
            return nil
        }
        if !name.contains(".") {
            name += ".txt"
        }
        return name
    }

    private func uniqueURL(in dir: URL, fileName: String) -> URL {
        let fm = FileManager.default
        var candidate = dir.appendingPathComponent(fileName)
        if !fm.fileExists(atPath: candidate.path) { return candidate }

        let base = (fileName as NSString).deletingPathExtension
        let ext = (fileName as NSString).pathExtension
        var index = 2
        while true {
            let name = ext.isEmpty ? "\(base) \(index)" : "\(base) \(index).\(ext)"
            candidate = dir.appendingPathComponent(name)
            if !fm.fileExists(atPath: candidate.path) { return candidate }
            index += 1
        }
    }

    // MARK: - Copy path

    private func copyPaths(_ paths: [String]) {
        guard !paths.isEmpty else { return }
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(paths.joined(separator: "\n"), forType: .string)
    }

    // MARK: - Cut / paste (move)

    private func cutFiles(_ paths: [String]) {
        let fm = FileManager.default
        let existing = paths.filter { fm.fileExists(atPath: $0) }
        guard !existing.isEmpty else { return }
        guard let data = try? JSONEncoder().encode(existing) else { return }
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setData(data, forType: cutPasteboardType)
    }

    private func pasteFiles(into dirPath: String) {
        let pasteboard = NSPasteboard.general
        guard let data = pasteboard.data(forType: cutPasteboardType),
              let paths = try? JSONDecoder().decode([String].self, from: data),
              !paths.isEmpty else {
            showAlert("没有可粘贴的文件", "先在要移动的文件或文件夹上右键，选择“剪切文件”。")
            return
        }

        let fm = FileManager.default
        guard fm.fileExists(atPath: dirPath) else {
            showAlert("粘贴失败", "目标文件夹不存在：\(dirPath)")
            return
        }

        let destDir = URL(fileURLWithPath: dirPath, isDirectory: true).standardizedFileURL
        var movedCount = 0
        var failures: [String] = []

        for path in paths {
            let src = URL(fileURLWithPath: path).standardizedFileURL
            guard fm.fileExists(atPath: src.path) else {
                failures.append("找不到：\(src.lastPathComponent)")
                continue
            }
            if destDir.path == src.path {
                failures.append("不能移动到自身：\(src.lastPathComponent)")
                continue
            }
            if destDir.path.hasPrefix(src.path + "/") {
                failures.append("不能移动到自身子目录：\(src.lastPathComponent)")
                continue
            }

            var dest = destDir.appendingPathComponent(src.lastPathComponent)
            if fm.fileExists(atPath: dest.path) {
                if dest.path == src.path { continue }
                dest = uniqueURL(in: destDir, fileName: src.lastPathComponent)
            }

            do {
                try fm.moveItem(at: src, to: dest)
                movedCount += 1
            } catch {
                failures.append("\(src.lastPathComponent)：\(error.localizedDescription)")
            }
        }

        if movedCount > 0 && failures.isEmpty {
            pasteboard.clearContents()
        } else if !failures.isEmpty {
            showAlert("粘贴完成，但有部分失败", failures.joined(separator: "\n"))
        }
    }

    // MARK: - Terminal

    private func openTerminal(at dirPath: String) {
        let fm = FileManager.default
        guard fm.fileExists(atPath: dirPath) else { return }

        let candidates = [
            "/System/Applications/Utilities/Terminal.app",
            "/Applications/Utilities/Terminal.app"
        ]
        guard let terminalPath = candidates.first(where: { fm.fileExists(atPath: $0) }) else {
            showAlert("找不到终端", "未找到 Terminal.app")
            return
        }

        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/open")
        process.arguments = ["-a", terminalPath, dirPath]
        do {
            try process.run()
            process.waitUntilExit()
            if process.terminationStatus != 0 {
                showAlert("打开终端失败", "open 退出码：\(process.terminationStatus)")
            }
        } catch {
            showAlert("打开终端失败", error.localizedDescription)
        }
    }

    // MARK: - Go to folder

    private func showGoToFolder(prefill: String) {
        let alert = NSAlert()
        alert.messageText = "前往文件夹"
        alert.informativeText = "输入文件夹路径（支持 ~ 开头，相当于访达快捷键 ⌘⇧G）："
        alert.addButton(withTitle: "前往")
        alert.addButton(withTitle: "取消")

        let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 380, height: 24))
        field.stringValue = prefill
        field.placeholderString = "/Users/…"
        alert.accessoryView = field
        alert.window.initialFirstResponder = field

        NSApp.activate(ignoringOtherApps: true)
        field.selectText(nil)
        let response = alert.runModal()
        guard response == .alertFirstButtonReturn else { return }

        var raw = field.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        if raw.count >= 2 && raw.hasPrefix("\"") && raw.hasSuffix("\"") {
            raw = String(raw.dropFirst().dropLast())
        }
        guard !raw.isEmpty else { return }

        let expanded = (raw as NSString).expandingTildeInPath
        let url = URL(fileURLWithPath: expanded).standardizedFileURL
        var isDir: ObjCBool = false
        if FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir) {
            if isDir.boolValue {
                NSWorkspace.shared.open(url)
            } else {
                NSWorkspace.shared.activateFileViewerSelecting([url])
            }
        } else {
            showAlert("路径不存在", "找不到：\(url.path)")
        }
    }

    // MARK: - Open in new window

    private func openInNewWindow(at dirPath: String) {
        guard FileManager.default.fileExists(atPath: dirPath) else {
            showAlert("打开失败", "文件夹不存在：\(dirPath)")
            return
        }
        let url = URL(fileURLWithPath: dirPath, isDirectory: true)
        NSWorkspace.shared.open(url)
    }

    // MARK: - Updates

    private func checkForUpdatesSilently() {
        UpdateChecker.check { [weak self] result in
            if case .success(.updateAvailable(_, let release)) = result {
                self?.latestRelease = release
                self?.refreshMenuItems()
            }
        }
    }

    @objc private func updateAction(_ sender: Any?) {
        if let release = latestRelease {
            showUpdateAvailable(current: UpdateChecker.currentVersion(), release: release)
            return
        }
        checkForUpdatesInteractive()
    }

    private func checkForUpdatesInteractive() {
        guard !isCheckingUpdate else { return }
        isCheckingUpdate = true
        refreshMenuItems()

        UpdateChecker.check { [weak self] result in
            guard let self = self else { return }
            self.isCheckingUpdate = false
            switch result {
            case .success(.upToDate(let current, _)):
                self.refreshMenuItems()
                self.showAlert("检查更新", "当前版本 v\(current) 已是最新版本。")
            case .success(.updateAvailable(let current, let release)):
                self.latestRelease = release
                self.refreshMenuItems()
                self.showUpdateAvailable(current: current, release: release)
            case .failure(let error):
                self.refreshMenuItems()
                self.showAlert("检查更新失败", error.localizedDescription)
            }
        }
    }

    private func showUpdateAvailable(current: String, release: GitHubRelease) {
        let notes = release.body.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedNotes = notes.count > 600 ? String(notes.prefix(600)) + "…" : notes

        let alert = NSAlert()
        alert.messageText = "发现新版本 v\(release.version)"
        var info = "当前版本：v\(current)"
        if !trimmedNotes.isEmpty {
            info += "\n\n\(trimmedNotes)"
        }
        alert.informativeText = info
        alert.addButton(withTitle: "前往下载")
        alert.addButton(withTitle: "稍后")
        NSApp.activate(ignoringOtherApps: true)
        if alert.runModal() == .alertFirstButtonReturn {
            NSWorkspace.shared.open(release.htmlURL)
        }
    }

    // MARK: - Menu actions

    @objc private func openSettings(_ sender: Any?) {
        if settingsWindowController == nil {
            settingsWindowController = SettingsWindowController()
        }
        settingsWindowController?.show()
    }

    @objc private func openHomepage(_ sender: Any?) {
        if let url = URL(string: "https://github.com/TansirFlow/FinderPlus") {
            NSWorkspace.shared.open(url)
        }
    }

    @objc private func showHelp(_ sender: Any?) {
        showAlert("FinderPlus 使用说明", """
        访达空白处右键：新建文件 / 在终端中打开 / 粘贴文件（移动到此）
        文件或文件夹上右键：拷贝路径 / 剪切文件 / 在终端中打开

        如果右键菜单没有出现，请到：
        系统设置 > 通用 > 登录项与扩展 > 访达扩展
        确认已启用 FinderPlus。

        首次在桌面、文稿、下载或外置磁盘执行操作时，macOS 会弹出隐私授权，请点“允许”。
        为避免反复弹窗，请打开菜单栏“设置…”，按引导开启“完全磁盘访问权限”，然后重启 FinderPlus。
        """)
    }

    @objc private func quitApp(_ sender: Any?) {
        NSApp.terminate(nil)
    }

    // MARK: - UI

    private func showAlert(_ title: String, _ message: String) {
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = message
        alert.addButton(withTitle: "好")
        alert.runModal()
    }
}

private func runHeadlessUpdateCheck() -> Never {
    UpdateChecker.check { result in
        switch result {
        case .success(.upToDate(let current, let latest)):
            print("up-to-date current=\(current) latest=\(latest)")
            exit(0)
        case .success(.updateAvailable(let current, let release)):
            print("update-available current=\(current) latest=\(release.version) url=\(release.htmlURL.absoluteString)")
            exit(0)
        case .failure(let error):
            print("error \(error.localizedDescription)")
            exit(1)
        }
    }
    dispatchMain()
}

if CommandLine.arguments.contains("--check-update") {
    runHeadlessUpdateCheck()
}

acquireSingleInstanceLockOrExit()

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.run()
