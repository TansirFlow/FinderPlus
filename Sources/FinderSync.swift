import Cocoa
import FinderSync

private let actionScheme = "finderplus"

@objc(FinderSync)
final class FinderSync: FIFinderSync {
    private var selectedURLs: [URL] = []
    private var newFileDirectory: URL?
    private var terminalDirectory: URL?
    private var pasteDirectory: URL?
    private lazy var brandIcon: NSImage = FinderSync.makeBrandIcon()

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
            selectedURLs = []
            newFileDirectory = dir
            terminalDirectory = dir
            pasteDirectory = dir

            addNewFileItems(to: menu)
            addOpenTerminalItem(to: menu)
            addPasteItem(to: menu)
            menu.addItem(.separator())
            addCheckUpdateItem(to: menu)

        case .contextualMenuForItems:
            let items = controller.selectedItemURLs() ?? []
            guard !items.isEmpty else { return nil }
            selectedURLs = items

            let singleFolder = (items.count == 1 && isDirectory(items[0])) ? items[0] : nil
            let parent = items[0].deletingLastPathComponent()
            newFileDirectory = singleFolder ?? parent
            terminalDirectory = singleFolder ?? parent
            pasteDirectory = singleFolder

            addCopyPathItem(to: menu)
            addCutItem(to: menu)
            addOpenTerminalItem(to: menu)
            addNewFileItems(to: menu)
            if singleFolder != nil {
                addPasteItem(to: menu)
            }

        @unknown default:
            return nil
        }

        return menu.items.isEmpty ? nil : menu
    }

    // MARK: - Menu construction (target left nil; Finder routes actions to the extension)

    private func addMenuItem(_ title: String, action: Selector, to menu: NSMenu) {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
        item.image = brandIcon
        menu.addItem(item)
    }

    private func addNewFileItems(to menu: NSMenu) {
        let parentItem = NSMenuItem(title: "新建文件", action: nil, keyEquivalent: "")
        parentItem.image = brandIcon
        let submenu = NSMenu(title: "新建文件")
        for (title, action) in [
            ("文本文档 (.txt)", #selector(newTextFile)),
            ("Markdown 文档 (.md)", #selector(newMarkdownFile)),
            ("JSON 文件 (.json)", #selector(newJSONFile))
        ] {
            let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
            item.image = brandIcon
            submenu.addItem(item)
        }
        submenu.addItem(.separator())
        let custom = NSMenuItem(title: "自定义文件名…", action: #selector(newCustomFile), keyEquivalent: "")
        custom.image = brandIcon
        submenu.addItem(custom)
        parentItem.submenu = submenu
        menu.addItem(parentItem)
    }

    private func addCopyPathItem(to menu: NSMenu) {
        addMenuItem("拷贝路径", action: #selector(copyPathAction), to: menu)
    }

    private func addCutItem(to menu: NSMenu) {
        addMenuItem("剪切文件", action: #selector(cutAction), to: menu)
    }

    private func addPasteItem(to menu: NSMenu) {
        addMenuItem("粘贴文件（移动到此）", action: #selector(pasteAction), to: menu)
    }

    private func addOpenTerminalItem(to menu: NSMenu) {
        addMenuItem("在终端中打开", action: #selector(openTerminalAction), to: menu)
    }

    private func addCheckUpdateItem(to menu: NSMenu) {
        addMenuItem("检查更新…", action: #selector(checkUpdateAction), to: menu)
    }

    // MARK: - Actions

    @objc func newTextFile() {
        createNewFile(type: "txt")
    }

    @objc func newMarkdownFile() {
        createNewFile(type: "md")
    }

    @objc func newJSONFile() {
        createNewFile(type: "json")
    }

    @objc func newCustomFile() {
        createNewFile(type: "custom")
    }

    private func createNewFile(type: String) {
        let dir = newFileDirectory
            ?? FIFinderSyncController.default().targetedURL()
            ?? FileManager.default.homeDirectoryForCurrentUser
        send(action: "newfile", params: [("dir", dir.path), ("type", type)])
    }

    @objc func copyPathAction() {
        let urls = currentSelectedURLs()
        guard !urls.isEmpty else { return }
        send(action: "copypath", params: urls.map { ("path", $0.path) })
    }

    @objc func cutAction() {
        let urls = currentSelectedURLs()
        guard !urls.isEmpty else { return }
        send(action: "cut", params: urls.map { ("path", $0.path) })
    }

    @objc func pasteAction() {
        let dir = pasteDirectory
            ?? FIFinderSyncController.default().targetedURL()
            ?? FileManager.default.homeDirectoryForCurrentUser
        send(action: "paste", params: [("dir", dir.path)])
    }

    @objc func openTerminalAction() {
        let dir = terminalDirectory
            ?? FIFinderSyncController.default().targetedURL()
            ?? FileManager.default.homeDirectoryForCurrentUser
        send(action: "terminal", params: [("dir", dir.path)])
    }

    @objc func checkUpdateAction() {
        send(action: "checkupdate", params: [])
    }

    // MARK: - Helpers

    private func currentSelectedURLs() -> [URL] {
        if !selectedURLs.isEmpty {
            return selectedURLs
        }
        return FIFinderSyncController.default().selectedItemURLs() ?? []
    }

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

    private static func makeBrandIcon() -> NSImage {
        let points: CGFloat = 16
        let pixels = 32
        guard let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: pixels,
            pixelsHigh: pixels,
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        ) else {
            return NSImage(size: NSSize(width: points, height: points))
        }
        rep.size = NSSize(width: points, height: points)

        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)

        let side = CGFloat(pixels)
        let rect = NSRect(x: 2, y: 2, width: side - 4, height: side - 4)
        let path = NSBezierPath(roundedRect: rect, xRadius: 7, yRadius: 7)
        NSColor(srgbRed: 0.13, green: 0.45, blue: 0.93, alpha: 1).setFill()
        path.fill()

        let attributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 19, weight: .heavy),
            .foregroundColor: NSColor.white
        ]
        let text = NSAttributedString(string: "F", attributes: attributes)
        let textSize = text.size()
        text.draw(at: NSPoint(x: (side - textSize.width) / 2, y: (side - textSize.height) / 2 - 1))

        NSGraphicsContext.restoreGraphicsState()

        let image = NSImage(size: NSSize(width: points, height: points))
        image.addRepresentation(rep)
        return image
    }
}
