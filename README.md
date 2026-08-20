<div align="center">

![NotchRec](assets/icon.svg)

# NotchRec

**轻量、原生、开源的 macOS 录屏工具**
A lightweight, native, open-source macOS screen recorder

[![Platform](https://img.shields.io/badge/platform-macOS%2014%2B-blue?logo=apple)](https://developer.apple.com/macos/)
[![Swift](https://img.shields.io/badge/Swift-5.9%2B-orange?logo=swift)](https://swift.org)
[![SwiftPM](https://img.shields.io/badge/SwiftPM-compatible-brightgreen?logo=swift)](https://swift.org/package-manager/)
[![License](https://img.shields.io/badge/license-MIT-green)](LICENSE)
[![Tests](https://img.shields.io/badge/tests-164%20passing-brightgreen)]()
[![GitHub Stars](https://img.shields.io/github/stars/h-k-c/notchrec?style=social)](https://github.com/h-k-c/notchrec/stargazers)

[English](#english) · [中文](#中文)

</div>

---

## 🧭 项目简介

NotchRec 是一款用 **ScreenCaptureKit** 打造的 macOS 原生屏幕录制工具：

- **无云端、无账号、无遥测** —— 录制全程在本地完成，不经过任何服务器
- **免费开源** —— MIT 许可证，无激活码、无订阅、无任何付费功能
- **原生体验** —— 无需 Electron，占用低，画质像素级精准

> 原名 VideoLoom，现已更名为 NotchRec 并完全开源。

---

## 中文

### ✨ 功能特性

| 功能 | 说明 |
|------|------|
| 🖥️ 全屏 / 窗口 / 区域 / 应用录制 | 支持选择显示器、应用窗口、拖拽框选区域或单个应用 |
| 📷 摄像头浮窗 | 圆形气泡 / 圆角浮窗 / 人像抠图三种样式，录制中可自由拖动调整大小 |
| 🎙️ 麦克风 + 系统音频 | 同时录制麦克风和桌面音频，适合教程、演示 |
| 🎵 独立音频导出 | 录制结束自动导出 .m4a 音频（Passthrough 无二次压缩） |
| 🔌 设备热插拔 | 摄像头 / 麦克风即插即用，接入实时刷新 |
| 🏝️ 灵动岛联动 | 配合 [Auralink](https://github.com/h-k-c/ping-island) 在灵动岛展示录制状态与控制 |
| ⌨️ 全局快捷键 | <code>⌘⇧R</code> 随时开始 / 停止录制 |
| 🎬 编码预设 | H.264 / HEVC，省空间 / 均衡 / 高质量，帧率可调 |
| ⏸️ 暂停 / 继续 | 录制中随时暂停，时间轴无缝衔接 |
| 📸 录制截图 | 录制中一键截图，PNG 保存至同目录 |

### 🚀 快速开始

**环境要求**

- macOS 14 (Sonoma) 或更高
- Xcode 15+ / Swift 5.9+

**克隆并构建**

    git clone https://github.com/h-k-c/notchrec.git
    cd notchrec/RecorderEngine
    swift build -c release

**打包为 .app**

    # 可选：设置你的开发者证书指纹（不设置则使用 ad-hoc 签名）
    export NOTCHREC_SIGN_IDENTITY="你的证书指纹"

    ./scripts/package_app.sh
    # 输出：dist/NotchRec.app

**首次使用**

1. 打开 NotchRec.app
2. 系统会请求**屏幕录制**权限 → 点击允许，按提示重启应用
3. 按需开启摄像头 / 麦克风权限

### 🏗️ 架构设计

    RecorderEngine/
    ├── Sources/
    │   ├── RecorderEngine/          # 纯逻辑层（无 UI 依赖）
    │   │   ├── Capture/             # 屏幕 / 摄像头 / 麦克风采集
    │   │   ├── Compose/             # 帧合成（摄像头气泡 / 抠图）
    │   │   ├── Write/               # AVAssetWriter 封装
    │   │   ├── Devices/             # 设备枚举 & 热插拔
    │   │   └── RecorderEngine.swift # 公共 API 入口
    │   ├── NotchRecApp/             # AppKit + SwiftUI 界面层（药丸 / 灵动岛）
    │   └── recordtest/              # 命令行测试入口
    ├── Tests/
    │   └── RecorderEngineTests/     # 单元测试（164 个）
    scripts/
    └── package_app.sh               # 打包脚本

**核心依赖**

- **ScreenCaptureKit** — 屏幕 / 窗口 / 区域采集（macOS 12.3+）
- **AVFoundation** — 音视频编码（H.264 / HEVC）
- **AppKit + SwiftUI** — 界面层

### 🧪 测试

    cd RecorderEngine
    swift test

### ❓ 常见问题

**Q: 为什么首次启动后需要重启应用？**
A: macOS 的 TCC（透明、同意和控制）机制要求授予屏幕录制权限后重启应用才能生效。

**Q: 每次重新构建后都要重新授权屏幕录制？**
A: 仅在使用 ad-hoc 签名时如此。设置 <code>NOTCHREC_SIGN_IDENTITY</code> 使用开发者证书签名即可保持稳定。

**Q: 支持哪些 macOS 版本？**
A: 需要 macOS 14 (Sonoma) 或更高版本，因为使用了 ScreenCaptureKit 的新特性。

**Q: 可以只录制某个应用吗？**
A: 可以。选择应用模式后，NotchRec 会精确捕获该应用的窗口区域，不录制全屏。

**Q: 录制文件保存在哪里？**
A: 默认保存在 <code>~/Movies/NotchRec/</code> 目录，视频为 .mp4，音频为 .m4a。可在设置中修改。

### 🔒 开源与隐私

- NotchRec 以 **MIT 许可证** 开源，可自由使用、修改、分发
- **不收集任何数据**：无遥测、无分析、无账号；录制内容只保存在你自己的设备上
- **无任何付费功能**：所有功能免费开放

### 🤝 贡献

欢迎任何形式的贡献！请参阅 [CONTRIBUTING.md](CONTRIBUTING.md)。

- 🐛 报告 Bug → [Issues](https://github.com/h-k-c/notchrec/issues)
- 💡 功能建议 → [Discussions](https://github.com/h-k-c/notchrec/discussions)
- 🧑‍💻 提交代码 → [Pull Requests](https://github.com/h-k-c/notchrec/pulls)

### 🙏 致谢

- [ScreenCaptureKit](https://developer.apple.com/documentation/screencapturekit) — Apple 官方屏幕采集框架
- [Auralink](https://github.com/h-k-c/ping-island) — 灵动岛联动方案
- 灵感来源于 [Loom](https://www.loom.com) 的简洁录制体验

### 📄 License

本项目基于 [MIT License](LICENSE) 开源。

---

## English

### ✨ Features

| Feature | Description |
|---------|-------------|
| 🖥️ Full screen / Window / Region / App | Record a display, an app window, a drag-selected area, or a single app |
| 📷 Camera overlay | Bubble / rounded-rectangle / cutout styles, freely draggable & resizable while recording |
| 🎙️ Mic + System audio | Record microphone and desktop audio simultaneously |
| 🎵 Standalone audio export | Auto-export .m4a after recording (passthrough, no re-encode) |
| 🔌 Hot-plug devices | Camera / mic lists refresh instantly on connect/disconnect |
| 🏝️ Dynamic Island | Integrates with [Auralink](https://github.com/h-k-c/ping-island) for island recording controls |
| ⌨️ Global shortcut | <code>⌘⇧R</code> to start / stop from anywhere |
| 🎬 Codec presets | H.264 / HEVC, Economy / Balanced / High quality, adjustable FPS |
| ⏸️ Pause / Resume | Pause mid-recording; timeline stitches seamlessly |
| 📸 In-recording screenshot | One-tap PNG capture saved next to the video |

### 🚀 Getting Started

**Requirements**

- macOS 14 (Sonoma) or later
- Xcode 15+ / Swift 5.9+

**Build**

    git clone https://github.com/h-k-c/notchrec.git
    cd notchrec/RecorderEngine
    swift build -c release

**Package as .app**

    export NOTCHREC_SIGN_IDENTITY="your-certificate-fingerprint"  # optional
    ./scripts/package_app.sh
    # Output: dist/NotchRec.app

### 🏗️ Architecture

    RecorderEngine/
    ├── Sources/
    │   ├── RecorderEngine/          # Pure logic layer (no UI)
    │   │   ├── Capture/             # Screen / camera / mic capture
    │   │   ├── Compose/             # Frame composition (camera overlay)
    │   │   ├── Write/               # AVAssetWriter wrapper
    │   │   ├── Devices/             # Device enumeration & hot-plug
    │   │   └── RecorderEngine.swift # Public API entry
    │   ├── NotchRecApp/             # AppKit + SwiftUI UI layer
    │   └── recordtest/              # CLI test entry
    ├── Tests/
    │   └── RecorderEngineTests/     # 164 unit tests
    scripts/
    └── package_app.sh               # Packaging script

### 🧪 Testing

    cd RecorderEngine
    swift test

### ❓ FAQ

**Q: Why restart after first launch?**
A: macOS TCC requires a restart after granting screen recording permission for it to take effect.

**Q: Do I need to re-authorize after every rebuild?**
A: Only with ad-hoc signing. Set <code>NOTCHREC_SIGN_IDENTITY</code> to a Developer certificate for a stable identity.

**Q: Which macOS versions are supported?**
A: macOS 14 (Sonoma) or later, thanks to newer ScreenCaptureKit features.

**Q: Can I record just one app?**
A: Yes — app mode captures that app's window precisely, without recording the full screen.

**Q: Where are recordings saved?**
A: By default in <code>~/Movies/NotchRec/</code> — video as .mp4, audio as .m4a. Change it in Settings.

### 🔒 Open Source & Privacy

- NotchRec is released under the **MIT License** — free to use, modify and distribute
- **No data collection**: no telemetry, no analytics, no accounts; recordings stay on your device
- **No paid features**: everything is free

### 🤝 Contributing

Contributions are welcome! See [CONTRIBUTING.md](CONTRIBUTING.md).

- 🐛 Report bugs → [Issues](https://github.com/h-k-c/notchrec/issues)
- 💡 Suggest features → [Discussions](https://github.com/h-k-c/notchrec/discussions)
- 🧑‍💻 Submit code → [Pull Requests](https://github.com/h-k-c/notchrec/pulls)

### 🙏 Credits

- [ScreenCaptureKit](https://developer.apple.com/documentation/screencapturekit) — Apple's screen capture framework
- [Auralink](https://github.com/h-k-c/ping-island) — Dynamic Island integration
- Inspired by [Loom](https://www.loom.com)'s clean recording experience

### 📄 License

Licensed under the [MIT License](LICENSE).

---

<div align="center">

Made with ❤️ on macOS · Swift + ScreenCaptureKit + AVFoundation

</div>
