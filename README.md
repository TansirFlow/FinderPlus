# FinderPlus

[![CI](https://github.com/TansirFlow/FinderPlus/actions/workflows/ci.yml/badge.svg)](https://github.com/TansirFlow/FinderPlus/actions/workflows/ci.yml)
[![Release](https://github.com/TansirFlow/FinderPlus/actions/workflows/release.yml/badge.svg)](https://github.com/TansirFlow/FinderPlus/actions/workflows/release.yml)
[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)

给 macOS 访达（Finder）右键菜单补上 Windows 风格的常用功能。

## 功能

在**文件夹空白处**右键：

- 新建文件：文本文档 (.txt) / Markdown (.md) / JSON (.json) / 自定义文件名…
- 在终端中打开：在该目录新开一个 Terminal 窗口
- 粘贴文件（移动到此）：把之前“剪切”的文件/文件夹移动进来，重名自动加编号
- 检查更新…：向 GitHub Releases 查询是否有新版本

在**文件或文件夹**上右键：

- 拷贝路径：复制 POSIX 路径到剪贴板（多选每行一个）
- 剪切文件：配合“粘贴文件（移动到此）”实现移动（不是复制）
- 在终端中打开：选中单个文件夹时进入该文件夹，否则进入父目录
- 新建文件 / 粘贴文件：选中单个文件夹时作用于该文件夹

## 安装

1. 到 [Releases](../../releases/latest) 下载 `FinderPlus-<版本>.zip`（同时提供 `.sha256` 校验文件）。
2. 解压后把 `FinderPlus.app` 拖到 `/Applications`（或任意固定目录）。
3. 去掉下载隔离标记（应用为 ad-hoc 签名，未做 Apple 公证）：

   ```bash
   xattr -dr com.apple.quarantine /Applications/FinderPlus.app
   open /Applications/FinderPlus.app
   ```

   也可以右键 `FinderPlus.app` → 打开，在弹窗中确认打开。
4. 如果右键菜单没有出现新项目：到 **系统设置 > 通用 > 登录项与扩展 > 访达扩展**，确认已开启 FinderPlus，必要时重启访达。
5. 首次在桌面、文稿、下载或外置磁盘上执行新建/剪切/粘贴时，macOS 会弹出隐私授权，请点“允许”。不想被反复询问可到 **系统设置 > 隐私与安全性 > 完全磁盘访问权限** 中添加 `FinderPlus.app`。

> 支持 macOS 13 及以上，通用二进制（Apple Silicon + Intel）。

## 检查更新

- 双击打开 `FinderPlus.app` 时，会自动请求 GitHub API `repos/TansirFlow/FinderPlus/releases/latest` 检查新版本；有新版本会显示版本说明与“前往下载”按钮。
- 访达空白处右键 → **检查更新…** 可随时手动检查。
- 版本号由构建时注入（`CFBundleShortVersionString`），比较方式为 `major.minor.patch` 数字比较；发现新版打开对应 Release 页面。
- 命令行检查（用于调试）：

  ```bash
  /Applications/FinderPlus.app/Contents/MacOS/FinderPlus --check-update
  ```

  输出 `up-to-date ...` 或 `update-available current=... latest=... url=...`。

## 从源码构建

需要 macOS 13+ 和 Xcode Command Line Tools（`swiftc`、`codesign`、`lipo`、`ditto`、`PlistBuddy`）。

```bash
VERSION=1.0.0 BUILD_NUMBER=1 UPDATE_REPO=TansirFlow/FinderPlus ./build.sh
```

产物在 `dist/`：`FinderPlus.app`、`FinderPlus-<VERSION>.zip` 及 `.sha256`。
环境变量 `ARCHS` 默认 `arm64 x86_64`，`PACKAGE=0` 可跳过 zip 打包，`UPDATE_REPO` 用于覆盖更新检测指向的仓库（默认 `TansirFlow/FinderPlus`）。

### 发布新版本

推送 `v*` 标签即可触发 `.github/workflows/release.yml`，在 GitHub Actions 的 macOS runner 上构建通用二进制并自动创建 GitHub Release：

```bash
git tag v1.0.1
git push origin v1.0.1
```

CI（`.github/workflows/ci.yml`）会在推送到 `main` 和 PR 时验证构建与签名。

## 实现说明

- 右键菜单由沙盒化的 Finder Sync 扩展（`Sources/FinderSync.swift`）提供；扩展不直接操作文件，而是通过 `finderplus://` URL scheme 唤起宿主 App（`Sources/main.swift`）执行操作。
- 宿主 App 每次执行完动作即退出，不留常驻进程。
- “剪切文件”使用 FinderPlus 自己的剪贴板格式（`com.tansor.finderplus.cut-files`），不会干扰系统的 ⌘C/⌘V；粘贴成功后待移动列表清空。
- 更新检查逻辑在 `Sources/UpdateChecker.swift`，仅使用系统 `URLSession`，无第三方依赖。
- 应用使用 ad-hoc 签名，未做 Apple 公证；重新编译后系统可能要求重新授予权限。
- 如果把自己的 fork 用来发布，把 `UPDATE_REPO` 设为你的 `owner/repo` 即可（CI/Release 已自动使用 `${{ github.repository }}`）。

## 目录结构

```
Sources/FinderSync.swift     Finder Sync 扩展：右键菜单项
Sources/main.swift           宿主 App：URL 分发、文件操作、界面提示
Sources/UpdateChecker.swift  GitHub Releases 更新检测
Resources/*-Info.plist       宿主 App 与扩展的 Info.plist 模板
Ext.entitlements             扩展沙盒 entitlements
build.sh                     通用二进制构建、版本注入、签名、打包
.github/workflows/           CI 与 Release 工作流
```

## License

[MIT](LICENSE)
