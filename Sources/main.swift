import Cocoa

private let cutPasteboardType = NSPasteboard.PasteboardType("com.tansor.finderplus.cut-files")

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var handledURL = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
            if !self.handledURL {
                self.runManualLaunch()
            }
        }
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        handledURL = true
        NSApp.activate(ignoringOtherApps: true)
        var hasAsyncWork = false
        for url in urls {
            if handle(url) {
                hasAsyncWork = true
            }
        }
        if !hasAsyncWork {
            NSApp.terminate(nil)
        }
    }

    // MARK: - URL dispatch

    private func handle(_ url: URL) -> Bool {
        guard url.scheme == "finderplus" else { return false }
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
            guard let dir = single("dir"), let type = single("type") else { return false }
            createNewFile(in: dir, type: type)
        case "copypath":
            copyPaths(all("path"))
        case "cut":
            cutFiles(all("path"))
        case "paste":
            guard let dir = single("dir") else { return false }
            pasteFiles(into: dir)
        case "terminal":
            guard let dir = single("dir") else { return false }
            openTerminal(at: dir)
        case "checkupdate":
            checkForUpdatesInteractive()
            return true
        default:
            break
        }
        return false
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

    // MARK: - Updates

    private func runManualLaunch() {
        UpdateChecker.check { result in
            switch result {
            case .success(.updateAvailable(let current, let release)):
                self.showUpdateAvailable(current: current, release: release)
            case .success(.upToDate(let current, _)):
                self.showWelcome(updateNote: "当前版本 v\(current) 已是最新版本。")
            case .failure(let error):
                self.showWelcome(updateNote: "检查更新失败：\(error.localizedDescription)")
            }
            NSApp.terminate(nil)
        }
    }

    private func checkForUpdatesInteractive() {
        UpdateChecker.check { result in
            switch result {
            case .success(.upToDate(let current, _)):
                self.showAlert("检查更新", "当前版本 v\(current) 已是最新版本。")
            case .success(.updateAvailable(let current, let release)):
                self.showUpdateAvailable(current: current, release: release)
            case .failure(let error):
                self.showAlert("检查更新失败", error.localizedDescription)
            }
            NSApp.terminate(nil)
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

    // MARK: - UI

    private func showAlert(_ title: String, _ message: String) {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = message
        alert.addButton(withTitle: "好")
        NSApp.activate(ignoringOtherApps: true)
        alert.runModal()
    }

    private func showWelcome(updateNote: String) {
        let alert = NSAlert()
        alert.messageText = "FinderPlus \(UpdateChecker.currentVersion())"
        alert.informativeText = """
        \(updateNote)

        如果右键菜单还没有出现，请到：
        系统设置 > 通用 > 登录项与扩展 > 访达扩展
        确认已启用 FinderPlus。

        访达空白处右键：新建文件 / 在终端中打开 / 粘贴文件 / 检查更新…
        文件或文件夹上右键：拷贝路径 / 剪切文件 / 在终端中打开
        """
        alert.addButton(withTitle: "好")
        NSApp.activate(ignoringOtherApps: true)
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

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.run()
