# FinderPlus

[![CI](https://github.com/TansirFlow/FinderPlus/actions/workflows/ci.yml/badge.svg)](https://github.com/TansirFlow/FinderPlus/actions/workflows/ci.yml)
[![Release](https://github.com/TansirFlow/FinderPlus/actions/workflows/release.yml/badge.svg)](https://github.com/TansirFlow/FinderPlus/actions/workflows/release.yml)
[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)

给 macOS 访达（Finder）右键菜单补上 Windows 风格的常用功能，并以常驻菜单栏 App + `.pkg` 安装包的形式提供。

## 功能

所有 FinderPlus 右键菜单项都带有与顶部菜单栏一致的 `folder.badge.plus` 图标标识，便于与系统原生菜单项区分。

在**文件夹空白处**右键：

- 新建文件：文本文档 (.txt) / Markdown (.md) / JSON (.json) / 自定义文件名…
- 在终端中打开：在该目录新开一个 Terminal 窗口
- 在新窗口中打开：在新 Finder 窗口中打开当前文件夹
- 粘贴文件（移动到此）：把之前“剪切”的文件/文件夹移动进来，重名自动加编号
- 前往文件夹…：输入路径直接打开对应文件夹（支持 `~` 开头、预填当前目录，相当于访达快捷键 `⌘⇧G`）
- 检查更新…：向 GitHub Releases 查询是否有新版本

在**文件或文件夹**上右键：

- 拷贝路径：复制 POSIX 路径到剪贴板（多选每行一个）
- 剪切文件：配合“粘贴文件（移动到此）”实现移动（不是复制）
- 在终端中打开：选中单个文件夹时进入该文件夹，否则进入父目录
- 在新窗口中打开：选中文件夹时在新 Finder 窗口打开该文件夹；选中文件时在新窗口打开其所在文件夹
- 前往文件夹…：输入路径直接打开对应文件夹（支持 `~` 开头，相当于访达快捷键 `⌘⇧G`）
- 新建文件 / 粘贴文件：选中单个文件夹时作用于该文件夹

顶部**菜单栏图标**（FinderPlus）：

- 显示当前版本号
- 检查更新…（自动检查每 24 小时一次；发现新版本时菜单项变为“发现新版本 vX…”）
- 设置…：打开设置窗口
  - **完全磁盘访问权限**：显示当前是否已授权，一键打开系统设置对应页面，支持重新检测和一键重启 FinderPlus 使授权生效
  - **开机自启**：开关“登录时自动启动 FinderPlus”，显示当前状态（已启用 / 已关闭 / 需要在系统设置中允许）
  - **访达扩展**：一键打开访达扩展设置页
- 使用说明…
- GitHub 仓库
- 退出 FinderPlus

## 安装

1. 到 [Releases](../../releases/latest) 下载 `FinderPlus-<版本>.pkg`（同时提供 `.pkg.sha256`）。
2. 双击 `.pkg` 按安装器提示安装。安装脚本会自动：
   - 把 `FinderPlus.app` 安装到 `/Applications`
   - 注册并启用访达扩展
   - 为当前登录用户启动菜单栏 App
3. 应用使用 ad-hoc 签名，未做 Apple 公证。如果首次打开被 Gatekeeper 拦截，可先移除安装包的隔离标记再安装：

   ```bash
   xattr -dr com.apple.quarantine ~/Downloads/FinderPlus-*.pkg
   ```

   或在 Finder 中右键安装包 → 打开。安装后的 App 若被拦截，也可执行：

   ```bash
   xattr -dr com.apple.quarantine /Applications/FinderPlus.app
   ```

4. 如果访达右键菜单没有出现新项目：到 **系统设置 > 通用 > 登录项与扩展 > 访达扩展** 确认 FinderPlus 已开启；仍不生效时重新登录或重启电脑。
5. 首次在桌面、文稿、下载或外置磁盘上执行新建/剪切/粘贴时，macOS 会弹出隐私授权，请点“允许”。为了避免反复弹窗：点击菜单栏 FinderPlus 图标 → **设置…** → **打开完全磁盘访问权限设置**，在列表中添加 `FinderPlus.app` 并开启开关，然后回到设置窗口点击 **重启 FinderPlus**，重启后点击 **重新检测** 确认显示“已授权”。
6. 首次启动会自动启用开机自启；可在菜单栏 **设置…** 中随时开关“登录时自动启动 FinderPlus”。

> 支持 macOS 13 及以上，通用二进制（Apple Silicon + Intel）。

## 检查更新

- 菜单栏图标 → **检查更新…**：手动向 GitHub API `repos/TansirFlow/FinderPlus/releases/latest` 查询，发现新版本会显示版本说明与“前往下载”按钮。
- 菜单栏 App 启动后及每 24 小时自动检查一次，有新版本时把菜单项更新为“发现新版本 vX…”；不弹窗打扰。
- 版本号由构建时注入（`CFBundleShortVersionString`），按 `major.minor.patch` 数字比较。
- 命令行检查（用于调试）：

  ```bash
  /Applications/FinderPlus.app/Contents/MacOS/FinderPlus --check-update
  ```

  输出 `up-to-date ...` 或 `update-available current=... latest=... url=...`。

## 从源码构建

需要 macOS 13+ 和 Xcode Command Line Tools（`swiftc`、`codesign`、`lipo`、`pkgbuild`、`productbuild`、`ditto`、`PlistBuddy`）。

```bash
VERSION=1.0.1 BUILD_NUMBER=2 UPDATE_REPO=TansirFlow/FinderPlus ./build.sh
```

产物在 `dist/`：`FinderPlus.app`、`FinderPlus-<VERSION>.pkg` 及 `.pkg.sha256`。
环境变量 `ARCHS` 默认 `arm64 x86_64`，`PACKAGE=0` 可跳过 pkg 打包，`UPDATE_REPO` 用于覆盖更新检测指向的仓库（默认 `TansirFlow/FinderPlus`）。

### 发布新版本

推送 `v*` 标签即可触发 `.github/workflows/release.yml`，在 GitHub Actions 的 macOS runner 上构建通用二进制、打 `.pkg` 并自动创建 GitHub Release：

```bash
git tag v1.0.2
git push origin v1.0.2
```

CI（`.github/workflows/ci.yml`）会在推送到 `main` 和 PR 时验证构建、签名与 pkg 产物。

## 实现说明

- 右键菜单由沙盒化的 Finder Sync 扩展（`Sources/FinderSync.swift`）提供；扩展以 `NSExtensionMain` 为入口，不直接操作文件，而是通过 `finderplus://` URL scheme 唤起常驻的菜单栏 App（`Sources/main.swift`）执行操作。
- 菜单栏 App 使用 `NSStatusItem` 提供顶部状态栏图标与下拉菜单；首次启动自动注册登录项（`SMAppService`），之后可在设置窗口中开关。
- 宿主 App 启动时通过文件锁保证单实例，避免出现重复的菜单栏图标；pkg 安装脚本会等待旧进程退出后再启动新版本。
- 访达扩展只由 pkg 安装脚本通过 `pluginkit` 注册/启用一次（App 启动时不再重复调用）；安装脚本在注册后会清理可能被 Finder 重复拉起的扩展实例，避免右键菜单中的同一项出现两次。
- `Sources/SettingsWindow.swift` 提供设置窗口：通过尝试读取 TCC 数据库判断完全磁盘访问权限状态，并引导跳转到对应系统设置页面；同时管理开机自启与访达扩展设置入口。
- 右键菜单项通过 `NSMenuItem.image` 使用与顶部菜单栏一致的 `folder.badge.plus` 模板图标，与系统原生菜单项区分。
- 安装包由 `pkgbuild` + `productbuild` 生成；`packaging/scripts/postinstall` 负责注册/启用扩展并启动菜单栏 App。
- “剪切文件”使用 FinderPlus 自己的剪贴板格式（`com.tansor.finderplus.cut-files`），不会干扰系统的 ⌘C/⌘V；粘贴成功后待移动列表清空。
- 更新检查逻辑在 `Sources/UpdateChecker.swift`，仅使用系统 `URLSession` 与 `ServiceManagement`，无第三方依赖。
- 应用使用 ad-hoc 签名，未做 Apple 公证；重新编译后系统可能要求重新授予权限。
- 如果把自己的 fork 用来发布，把 `UPDATE_REPO` 设为你的 `owner/repo` 即可（CI/Release 已自动使用 `${{ github.repository }}`）。

## 目录结构

```
Sources/FinderSync.swift     Finder Sync 扩展：右键菜单项
Sources/main.swift           菜单栏宿主 App：状态栏菜单、URL 分发、文件操作、界面提示
Sources/SettingsWindow.swift 设置窗口：完全磁盘访问引导、开机自启开关
Sources/UpdateChecker.swift  GitHub Releases 更新检测
Resources/*-Info.plist       宿主 App 与扩展的 Info.plist 模板
Ext.entitlements             扩展沙盒 entitlements
packaging/scripts/           pkg 安装后脚本（注册扩展并启动 App）
build.sh                     通用二进制构建、版本注入、签名、pkg 打包
.github/workflows/           CI 与 Release 工作流
```

## License

[MIT](LICENSE)
