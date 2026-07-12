<div align="center">

![VideoLoom](assets/icon.svg)

# VideoLoom

**轻量、原生的 macOS 录屏工具**
A lightweight, native macOS screen recorder

[![Platform](https://img.shields.io/badge/platform-macOS%2014%2B-blue?logo=apple)](https://developer.apple.com/macos/)
[![Swift](https://img.shields.io/badge/Swift-5.9%2B-orange?logo=swift)](https://swift.org)
[![SwiftPM](https://img.shields.io/badge/SwiftPM-compatible-brightgreen?logo=swift)](https://swift.org/package-manager/)
[![License](https://img.shields.io/badge/license-MIT-green)](LICENSE)
[![GitHub Stars](https://img.shields.io/github/stars/h-k-c/videoloom?style=social)](https://github.com/h-k-c/videoloom/stargazers)

[English](#english) · [中文](#中文)

</div>

---

## 中文

### 📑 目录

- [功能特性](#-功能特性)
- [快速开始](#-快速开始)
- [架构设计](#️-架构设计)
- [常见问题](#-常见问题)
- [签名说明](#-签名说明)
- [贡献指南](#-贡献指南)
- [致谢](#-致谢)
- [License](#license)

### ✨ 功能特性

| 功能 | 说明 |
|------|------|
| 🖥️ 全屏 / 窗口 / 区域 / 应用录制 | 支持选择显示器、应用窗口、自定义区域或单个应用 |
| 📷 摄像头浮窗 | Loom 风格圆形摄像头气泡，可拖动到屏幕任意位置 |
| 🎙️ 麦克风 + 系统音频 | 同时录制麦克风和桌面音频 |
|  独立音频导出 | 录制结束后自动导出 `.m4a` 音频文件（Passthrough 无二次压缩） |
| 🔌 设备热插拔 | 摄像头 / 麦克风接入即刷新，无需重启 |
| 🏝️ 灵动岛联动 | 配合 [Auralink](https://github.com/h-k-c/ping-island) 在灵动岛展示录制状态和控制按钮 |
| ⌨️ 全局快捷键 | `⌘⇧R` 随时开始 / 停止录制 |
|  编码预设 | H.264 / HEVC，省空间 / 均衡 / 高质量，帧率可调 |
| ⏸️ 暂停 / 继续 | 录制过程中随时暂停，时间轴无缝衔接 |
| 📸 录制截图 | 录制中一键截图，PNG 保存至同目录 |

### 🚀 快速开始

**环境要求**

- macOS 14 (Sonoma) 或更高
- Xcode 15+ / Swift 5.9+

**构建 & 运行**

```bash
git clone https://github.com/h-k-c/videoloom.git
cd videoloom/RecorderEngine
swift build -c release
```

**打包为 .app**

```bash
# 可选：设置你的开发者证书（不设置则使用 ad-hoc 签名）
export VIDEOLOOM_SIGN_IDENTITY="你的证书指纹"

./scripts/package_app.sh
# 输出到 dist/VideoLoom.app
```

**首次使用**

1. 打开 VideoLoom.app
2. 系统会请求**屏幕录制**权限 → 点击允许，按提示重启应用
3. 按需开启摄像头 / 麦克风权限

### 🏗️ 架构设计

```
RecorderEngine/
├── Sources/
│   ├── RecorderEngine/          # 纯逻辑层（无 UI 依赖）
│   │   ├── Capture/             # 屏幕 / 摄像头 / 麦克风采集
│   │   ├── Compose/             # 帧合成（摄像头气泡）
│   │   ├── Write/               # AVAssetWriter 封装
│   │   ├── Devices/             # 设备枚举 & 热插拔
│   │   └── RecorderEngine.swift # 公共 API 入口
│   ├── VideoLoomApp/            # AppKit + SwiftUI 界面层
│   └── VideoLoomPlugin/         # Auralink 灵动岛插件（JSON-RPC 子进程）
├── Tests/
│   └── RecorderEngineTests/     # 单元测试
scripts/
└── package_app.sh               # 打包脚本
```

**核心依赖**

- **ScreenCaptureKit** — 屏幕 / 窗口 / 区域采集（macOS 12.3+）
- **AVFoundation** — 音视频编码（H.264 / HEVC）
- **AppKit + SwiftUI** — 界面层
- **JSON-RPC** — 灵动岛插件通信协议

###  常见问题

**Q: 为什么首次启动后需要重启应用？**
A: macOS 的 TCC（透明、同意和控制）机制要求授予屏幕录制权限后重启应用才能生效。

**Q: 每次重新构建后都要重新授权屏幕录制？**
A: 如果使用 ad-hoc 签名会这样。设置 `VIDEOLOOM_SIGN_IDENTITY` 环境变量使用开发者证书签名即可保持稳定。

**Q: 支持哪些 macOS 版本？**
A: 需要 macOS 14 (Sonoma) 或更高版本，因为使用了 ScreenCaptureKit 的新特性。

**Q: 可以只录制某个应用吗？**
A: 可以。选择应用模式后，VideoLoom 会精确捕获该应用的窗口区域，不会录制全屏。

**Q: 录制文件保存在哪里？**
A: 默认保存在 `~/Movies/VideoLoom/` 目录下，视频为 `.mp4`，音频为 `.m4a`。

### 🔒 签名说明

为使 macOS TCC（屏幕录制权限）在重新构建后保持稳定，建议使用 Apple Developer 证书签名：

```bash
export VIDEOLOOM_SIGN_IDENTITY="你的证书 SHA-1 指纹"
./scripts/package_app.sh
```

不设置时自动降级为 ad-hoc 签名——功能正常，但每次新构建后需在「系统设置 → 屏幕录制」重新授权。

### 🤝 贡献指南

欢迎任何形式的贡献！请参阅 [CONTRIBUTING.md](CONTRIBUTING.md) 了解如何参与。

- 🐛 报告 Bug → [Issues](https://github.com/h-k-c/videoloom/issues)
- 💡 功能建议 → [Discussions](https://github.com/h-k-c/videoloom/discussions)
-  提交代码 → [Pull Requests](https://github.com/h-k-c/videoloom/pulls)

### 🙏 致谢

- [ScreenCaptureKit](https://developer.apple.com/documentation/screencapturekit) — Apple 官方屏幕采集框架
- [Auralink](https://github.com/h-k-c/ping-island) — 灵动岛联动插件
- 灵感来源于 [Loom](https://www.loom.com) 的简洁录制体验

---

## English

### 📑 Table of Contents

- [Features](#-features)
- [Getting Started](#-getting-started)
- [Architecture](#️-architecture)
- [FAQ](#-faq)
- [Code Signing](#-code-signing)
- [Contributing](#-contributing)
- [Credits](#-credits)
- [License](#license)

### ✨ Features

| Feature | Description |
|---------|-------------|
| 🖥️ Full screen / Window / Region / App | Record a display, app window, drag-selected area, or a specific app |
|  Camera bubble | Loom-style draggable circular camera overlay |
| 🎙️ Mic + System audio | Capture microphone and desktop audio simultaneously |
| 🎵 Standalone audio export | Auto-export `.m4a` after recording (passthrough, no re-encode) |
| 🔌 Hot-plug devices | Camera / mic list refreshes instantly on connect/disconnect |
| ️ Dynamic Island | Integrates with [Auralink](https://github.com/h-k-c/ping-island) for island recording controls |
| ⌨️ Global shortcut | `⌘⇧R` to start / stop from anywhere |
| 🎬 Codec presets | H.264 / HEVC, Economy / Balanced / High quality, adjustable FPS |
| ️ Pause / Resume | Pause mid-recording, timeline stitched seamlessly |
| 📸 In-recording screenshot | One-tap PNG capture saved alongside the video |

### 🚀 Getting Started

**Requirements**

- macOS 14 (Sonoma) or later
- Xcode 15+ / Swift 5.9+

**Build**

```bash
git clone https://github.com/h-k-c/videoloom.git
cd videoloom/RecorderEngine
swift build -c release
```

**Package as .app**

```bash
export VIDEOLOOM_SIGN_IDENTITY="your-certificate-fingerprint"  # optional
./scripts/package_app.sh
# Output: dist/VideoLoom.app
```

### 🏗️ Architecture

```
RecorderEngine/
├── Sources/
│   ├── RecorderEngine/          # Pure logic layer (no UI dependencies)
│   │   ├── Capture/             # Screen / camera / mic capture
│   │   ├── Compose/             # Frame composition (camera bubble)
│   │   ├── Write/               # AVAssetWriter wrapper
│   │   ├── Devices/             # Device enumeration & hot-plug
│   │   └── RecorderEngine.swift # Public API entry point
│   ├── VideoLoomApp/            # AppKit + SwiftUI UI layer
│   └── VideoLoomPlugin/         # Auralink Dynamic Island plugin (JSON-RPC subprocess)
├── Tests/
│   └── RecorderEngineTests/     # Unit tests
scripts/
└── package_app.sh               # Packaging script
```

**Core Dependencies**

- **ScreenCaptureKit** — Screen / window / region capture (macOS 12.3+)
- **AVFoundation** — Audio/video encoding (H.264 / HEVC)
- **AppKit + SwiftUI** — UI layer
- **JSON-RPC** — Dynamic Island plugin communication protocol

### ❓ FAQ

**Q: Why do I need to restart the app after first launch?**
A: macOS TCC (Transparency, Consent, and Control) requires a restart after granting screen recording permission.

**Q: Do I need to re-authorize screen recording after each rebuild?**
A: Only with ad-hoc signing. Set `VIDEOLOOM_SIGN_IDENTITY` to use a Developer certificate for stable identity.

**Q: Which macOS versions are supported?**
A: macOS 14 (Sonoma) or later, as VideoLoom uses newer ScreenCaptureKit features.

**Q: Can I record just one app?**
A: Yes. Select app mode and VideoLoom will precisely capture that app's window area without recording the full screen.

**Q: Where are recordings saved?**
A: By default in `~/Movies/VideoLoom/` — video as `.mp4`, audio as `.m4a`.

### 🔒 Code Signing

VideoLoom uses `VIDEOLOOM_SIGN_IDENTITY` (env var) for codesigning. Without it, ad-hoc signing is used — the app works but macOS TCC may re-prompt for screen recording permission after each new build. Use an Apple Developer certificate for a stable identity.

### 🤝 Contributing

Contributions are welcome! See [CONTRIBUTING.md](CONTRIBUTING.md) for details.

- 🐛 Report bugs → [Issues](https://github.com/h-k-c/videoloom/issues)
- 💡 Suggest features → [Discussions](https://github.com/h-k-c/videoloom/discussions)
-  Submit code → [Pull Requests](https://github.com/h-k-c/videoloom/pulls)

### 🙏 Credits

- [ScreenCaptureKit](https://developer.apple.com/documentation/screencapturekit) — Apple's screen capture framework
- [Auralink](https://github.com/h-k-c/ping-island) — Dynamic Island integration plugin
- Inspired by [Loom](https://www.loom.com)'s clean recording experience

---

<div align="center">

Made with ❤️ on macOS · Swift + ScreenCaptureKit + AVFoundation

[⬆ Back to top](#videoloom)

</div>
<div align="center">

<img src="https://img.shields.io/badge/platform-macOS%2014%2B-blue?logo=apple" />
<img src="https://img.shields.io/badge/swift-5.9-orange?logo=swift" />
<img src="https://img.shields.io/badge/license-MIT-green" />

# 🎬 VideoLoom

**轻量、原生的 macOS 录屏工具**
A lightweight, native macOS screen recorder

[English](#english) · [中文](#中文)

</div>

---

## 中文

### ✨ 功能特性

| 功能 | 说明 |
|------|------|
| 🖥️ 全屏 / 窗口 / 区域录制 | 支持选择显示器、应用窗口或自定义区域 |
| 📷 摄像头浮窗 | Loom 风格圆形摄像头气泡，可拖动到屏幕任意位置 |
| 🎙️ 麦克风 + 系统音频 | 同时录制麦克风和桌面音频 |
| 🎵 独立音频导出 | 录制结束后自动导出 `.m4a` 音频文件（Passthrough 无二次压缩） |
| 🔌 设备热插拔 | 摄像头 / 麦克风接入即刷新，无需重启 |
| 🏝️ 灵动岛联动 | 配合 [Auralink](https://github.com/h-k-c/ping-island) 在灵动岛展示录制状态和控制按钮 |
| ⌨️ 全局快捷键 | `⌘⇧R` 随时开始 / 停止录制 |
| 🎬 编码预设 | H.264 / HEVC，省空间 / 均衡 / 高质量，帧率可调 |
| ⏸️ 暂停 / 继续 | 录制过程中随时暂停，时间轴无缝衔接 |
| 📸 录制截图 | 录制中一键截图，PNG 保存至同目录 |

### 🚀 快速开始

**环境要求**
- macOS 14 (Sonoma) 或更高
- Xcode 15+ / Swift 5.9+

**构建 & 运行**

```bash
git clone https://github.com/h-k-c/videoloom.git
cd videoloom/RecorderEngine
swift build -c release
```

**打包为 .app**

```bash
# 可选：设置你的开发者证书（不设置则使用 ad-hoc 签名）
export VIDEOLOOM_SIGN_IDENTITY="你的证书指纹"

./scripts/package_app.sh
# 输出到 dist/VideoLoom.app
```

**首次使用**

1. 打开 VideoLoom.app
2. 系统会请求**屏幕录制**权限 → 点击允许，按提示重启应用
3. 按需开启摄像头 / 麦克风权限

### 🏗️ 架构

```
RecorderEngine/
├── Sources/
│   ├── RecorderEngine/          # 纯逻辑层（无 UI 依赖）
│   │   ├── Capture/             # 屏幕 / 摄像头 / 麦克风采集
│   │   ├── Compose/             # 帧合成（摄像头气泡）
│   │   ├── Write/               # AVAssetWriter 封装
│   │   ├── Devices/             # 设备枚举 & 热插拔
│   │   └── RecorderEngine.swift # 公共 API 入口
│   ├── VideoLoomApp/            # AppKit + SwiftUI 界面层
│   └── VideoLoomPlugin/         # Auralink 灵动岛插件（JSON-RPC 子进程）
scripts/
└── package_app.sh               # 打包脚本
```

### 🔒 签名说明

为使 macOS TCC（屏幕录制权限）在重新构建后保持稳定，建议使用 Apple Developer 证书签名：

```bash
export VIDEOLOOM_SIGN_IDENTITY="你的证书 SHA-1 指纹"
./scripts/package_app.sh
```

不设置时自动降级为 ad-hoc 签名——功能正常，但每次新构建后需在「系统设置 → 屏幕录制」重新授权。

---

## English

### ✨ Features

| Feature | Description |
|---------|-------------|
| 🖥️ Full screen / Window / Region | Record a display, app window, or drag-selected area |
| 📷 Camera bubble | Loom-style draggable circular camera overlay |
| 🎙️ Mic + System audio | Capture microphone and desktop audio simultaneously |
| 🎵 Standalone audio export | Auto-export `.m4a` after recording (passthrough, no re-encode) |
| 🔌 Hot-plug devices | Camera / mic list refreshes instantly on connect/disconnect |
| 🏝️ Dynamic Island | Integrates with [Auralink](https://github.com/h-k-c/ping-island) for island recording controls |
| ⌨️ Global shortcut | `⌘⇧R` to start / stop from anywhere |
| 🎬 Codec presets | H.264 / HEVC, Economy / Balanced / High quality, adjustable FPS |
| ⏸️ Pause / Resume | Pause mid-recording, timeline stitched seamlessly |
| 📸 In-recording screenshot | One-tap PNG capture saved alongside the video |

### 🚀 Getting Started

**Requirements**
- macOS 14 (Sonoma) or later
- Xcode 15+ / Swift 5.9+

**Build**

```bash
git clone https://github.com/h-k-c/videoloom.git
cd videoloom/RecorderEngine
swift build -c release
```

**Package as .app**

```bash
export VIDEOLOOM_SIGN_IDENTITY="your-certificate-fingerprint"  # optional
./scripts/package_app.sh
# Output: dist/VideoLoom.app
```

### 🔒 Code Signing

VideoLoom uses `VIDEOLOOM_SIGN_IDENTITY` (env var) for codesigning. Without it, ad-hoc signing is used — the app works but macOS TCC may re-prompt for screen recording permission after each new build. Use an Apple Developer certificate for a stable identity.

---

<div align="center">

Made with ❤️ on macOS · Swift + ScreenCaptureKit + AVFoundation

</div>
