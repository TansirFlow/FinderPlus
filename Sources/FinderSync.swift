import Cocoa
import FinderSync

private let actionScheme = "finderplus"

@objc(FinderSync)
final class FinderSync: FIFinderSync {

    override init() {
        super.init()
        FIFinderSyncController.default().directoryURLs = [URL(fileURLWithPath: "/")]
    }

    override func menu(for menuKind: FIMenuKind) -> NSMenu? {
        let menu = NSMenu(title: "")
        let controller = FIFinderSyncController.default()

        switch menuKind {
        case .contextualMenuForContainer, .contextualMenuForSidebar, .toolbarItemMenu:
            let dir = controller.targetedURL() ?? FileManager.default.homeDirectoryForCurrentUser
            addNewFileItems(to: menu, destination: dir)
            addOpenTerminalItem(to: menu, directory: dir)
            addPasteItem(to: menu, destination: dir)
            menu.addItem(.separator())
            addCheckUpdateItem(to: menu)

        case .contextualMenuForItems:
            let items = controller.selectedItemURLs() ?? []
            guard !items.isEmpty else { return nil }

            addCopyPathItem(to: menu, urls: items)
            addCutItem(to: menu, urls: items)

            let terminalDir: URL
            if items.count == 1 && isDirectory(items[0]) {
                terminalDir = items[0]
            } else {
                terminalDir = items[0].deletingLastPathComponent()
            }
            addOpenTerminalItem(to: menu, directory: terminalDir)

            let singleFolder = (items.count == 1 && isDirectory(items[0])) ? items[0] : nil
            let newFileDir = singleFolder ?? items[0].deletingLastPathComponent()
            addNewFileItems(to: menu, destination: newFileDir)
            if let folder = singleFolder {
                addPasteItem(to: menu, destination: folder)
            }

        @unknown default:
            return nil
        }

        return menu.items.isEmpty ? nil : menu
    }

    // MARK: - Menu construction

    private func addNewFileItems(to menu: NSMenu, destination: URL) {
        guard isDirectory(destination) else { return }
        let parentItem = NSMenuItem(title: "新建文件", action: nil, keyEquivalent: "")
        let submenu = NSMenu(title: "新建文件")

        let types: [(String, String)] = [
            ("文本文档 (.txt)", "txt"),
            ("Markdown 文档 (.md)", "md"),
            ("JSON 文件 (.json)", "json")
        ]
        for (title, ext) in types {
            let item = NSMenuItem(title: title, action: #selector(createNewFile(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = ["dir": destination.path, "type": ext]
            submenu.addItem(item)
        }
        submenu.addItem(.separator())
        let custom = NSMenuItem(title: "自定义文件名…", action: #selector(createNewFile(_:)), keyEquivalent: "")
        custom.target = self
        custom.representedObject = ["dir": destination.path, "type": "custom"]
        submenu.addItem(custom)

        parentItem.submenu = submenu
        menu.addItem(parentItem)
    }

    private func addCopyPathItem(to menu: NSMenu, urls: [URL]) {
        let item = NSMenuItem(title: "拷贝路径", action: #selector(copyPathAction(_:)), keyEquivalent: "")
        item.target = self
        item.representedObject = ["paths": urls.map { $0.path }]
        menu.addItem(item)
    }

    private func addCutItem(to menu: NSMenu, urls: [URL]) {
        let item = NSMenuItem(title: "剪切文件", action: #selector(cutAction(_:)), keyEquivalent: "")
        item.target = self
        item.representedObject = ["paths": urls.map { $0.path }]
        menu.addItem(item)
    }

    private func addPasteItem(to menu: NSMenu, destination: URL) {
        guard isDirectory(destination) else { return }
        let item = NSMenuItem(title: "粘贴文件（移动到此）", action: #selector(pasteAction(_:)), keyEquivalent: "")
        item.target = self
        item.representedObject = ["dir": destination.path]
        menu.addItem(item)
    }

    private func addOpenTerminalItem(to menu: NSMenu, directory: URL) {
        guard isDirectory(directory) else { return }
        let item = NSMenuItem(title: "在终端中打开", action: #selector(openTerminalAction(_:)), keyEquivalent: "")
        item.target = self
        item.representedObject = ["dir": directory.path]
        menu.addItem(item)
    }

    private func addCheckUpdateItem(to menu: NSMenu) {
        let item = NSMenuItem(title: "检查更新…", action: #selector(checkUpdateAction(_:)), keyEquivalent: "")
        item.target = self
        menu.addItem(item)
    }

    // MARK: - Actions

    @objc private func createNewFile(_ sender: NSMenuItem) {
        guard let info = sender.representedObject as? [String: Any],
              let dir = info["dir"] as? String,
              let type = info["type"] as? String else { return }
        send(action: "newfile", params: [("dir", dir), ("type", type)])
    }

    @objc private func copyPathAction(_ sender: NSMenuItem) {
        guard let info = sender.representedObject as? [String: Any],
              let paths = info["paths"] as? [String] else { return }
        send(action: "copypath", params: paths.map { ("path", $0) })
    }

    @objc private func cutAction(_ sender: NSMenuItem) {
        guard let info = sender.representedObject as? [String: Any],
              let paths = info["paths"] as? [String] else { return }
        send(action: "cut", params: paths.map { ("path", $0) })
    }

    @objc private func pasteAction(_ sender: NSMenuItem) {
        guard let info = sender.representedObject as? [String: Any],
              let dir = info["dir"] as? String else { return }
        send(action: "paste", params: [("dir", dir)])
    }

    @objc private func openTerminalAction(_ sender: NSMenuItem) {
        guard let info = sender.representedObject as? [String: Any],
              let dir = info["dir"] as? String else { return }
        send(action: "terminal", params: [("dir", dir)])
    }

    @objc private func checkUpdateAction(_ sender: NSMenuItem) {
        send(action: "checkupdate", params: [])
    }

    // MARK: - Helpers

    private func send(action: String, params: [(String, String)]) {
        var components = URLComponents()
        components.scheme = actionScheme
        components.host = action
        if !params.isEmpty {
            components.queryItems = params.map { URLQueryItem(name: $0.0, value: $0.1) }
        }
        guard let url = components.url else { return }
        NSWorkspace.shared.open(url)
    }

    private func isDirectory(_ url: URL) -> Bool {
        var isDir: ObjCBool = false
        guard FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir) else { return false }
        return isDir.boolValue
    }
}
