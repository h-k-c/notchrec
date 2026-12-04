<div align="center">

<img src="assets/icon.svg" width="120" alt="NotchRec">

# NotchRec

**A lightweight, native screen recorder for macOS — right in your notch.**

Screen · Window · Region · App recording, a draggable camera bubble, mic + system audio.
No Electron. No account. No telemetry. Free and open source.

[![Platform](https://img.shields.io/badge/platform-macOS%2014%2B-blue?logo=apple)](https://developer.apple.com/macos/)
[![Swift](https://img.shields.io/badge/Swift-5.9%2B-orange?logo=swift)](https://swift.org)
[![License](https://img.shields.io/badge/license-MIT-green)](LICENSE)
[![Tests](https://img.shields.io/badge/tests-164%20passing-brightgreen)]()
[![Download](https://img.shields.io/badge/⬇_Download-1.0.1-2ea44f)](https://github.com/h-k-c/notchrec/releases/latest)

**[⬇ Download for macOS](https://github.com/h-k-c/notchrec/releases/latest)** · **[brew install](#install)** · [中文说明](#中文)

</div>

---

![NotchRec demo](assets/demo.gif)

## Why NotchRec

- **It lives in the notch.** The recording controls are a pill / Dynamic Island at the top of your screen, not another window fighting for space.
- **Camera bubble built in.** Circle, rounded rectangle, or a person cut-out — draggable and resizable *while* you record.
- **Native, not Electron.** Swift + ScreenCaptureKit + AVFoundation. ~3 MB on disk, low CPU, pixel-accurate capture.
- **Signed and notarized.** Double-click and go — no "unidentified developer" dance.
- **Yours.** MIT licensed, no analytics, no account, no cloud. Recordings never leave your Mac.

## Install

### Homebrew (recommended)

```bash
brew tap h-k-c/tap
brew trust h-k-c/tap          # Homebrew asks you to trust third-party taps once
brew install --cask notchrec
```

*(Older Homebrew versions skip the `brew trust` step.)*

### Direct download

Grab `NotchRec-1.0.1.zip` from the [latest release](https://github.com/h-k-c/notchrec/releases/latest), unzip, and drag **NotchRec.app** into `/Applications`.

**Requires macOS 14 (Sonoma) or later.**

First launch asks for **Screen Recording** permission. macOS requires you to quit and reopen the app once after granting it — that's a TCC rule, not a NotchRec quirk.

## Features

| | Feature |
|---|---|
| 🖥️ | **Full screen / Window / Region / App** — record a display, an app window, a drag-selected area, or a single app |
| 📷 | **Camera overlay** — bubble / rounded-rectangle / cut-out styles, freely draggable & resizable while recording |
| 🎙️ | **Mic + system audio** — record microphone and desktop audio at the same time |
| 🎵 | **Standalone audio export** — automatic `.m4a` after recording (passthrough, no re-encode) |
| 🔌 | **Hot-plug devices** — camera / mic lists refresh instantly on connect or disconnect |
| 🏝️ | **Dynamic Island UI** — recording status and controls inside the notch, no external plugin |
| ⌨️ | **Global shortcut** — `⌘⇧R` starts / stops from anywhere |
| 🎬 | **Codec presets** — H.264 / HEVC, Economy / Balanced / High quality, adjustable FPS |
| ⏸️ | **Pause / resume** — pause mid-recording; the timeline stitches seamlessly |
| ✏️ | **Draw while recording** — sketch on screen with a pen; strokes are baked into the video |
| 📸 | **Screenshot while recording** — one-tap PNG saved next to the video |
| 🔄 | **Auto-update** — Sparkle, checks once a day |

## Requirements

- macOS 14 (Sonoma) or later
- Xcode 15+ / Swift 5.9+ (only to build from source)

## Build from source

```bash
git clone https://github.com/h-k-c/notchrec.git
cd notchrec/RecorderEngine
swift build -c release
```

Package it as a `.app`:

```bash
# optional: your Developer ID, otherwise ad-hoc signing
export NOTCHREC_SIGN_IDENTITY="your-certificate-fingerprint"

./scripts/package_app.sh
# → dist/NotchRec.app
```

Releasing (notarize + appcast + GitHub release) is one command — see `scripts/release.sh`.

## Architecture

```
RecorderEngine/
├── Sources/
│   ├── RecorderEngine/          # pure logic, no UI
│   │   ├── Capture/             # screen / camera / mic capture
│   │   ├── Compose/             # frame compositing (camera bubble / cut-out)
│   │   ├── Write/               # AVAssetWriter wrapper
│   │   ├── Devices/             # device enumeration & hot-plug
│   │   └── RecorderEngine.swift # public API entry point
│   ├── NotchRecApp/             # AppKit + SwiftUI layer (pill / Dynamic Island)
│   └── recordtest/              # CLI test entry
├── Tests/
│   └── RecorderEngineTests/     # 164 unit tests
scripts/
├── package_app.sh               # build + sign + bundle
└── release.sh                   # notarize + appcast + publish
```

**Core dependencies:** ScreenCaptureKit (capture), AVFoundation (encode), AppKit + SwiftUI (UI), Sparkle (updates).

## Testing

```bash
cd RecorderEngine
swift test
```

## FAQ

**Why does the app need a restart after the first launch?**
macOS TCC requires a restart after Screen Recording permission is granted. This is system behaviour, not a NotchRec bug.

**Do I need to re-authorize after every rebuild?**
Only with ad-hoc signing. Set `NOTCHREC_SIGN_IDENTITY` to sign with your Developer certificate and the identity stays stable.

**Can I record a single app instead of the whole screen?**
Yes — app mode captures that app's window precisely.

**Where are recordings saved?**
`~/Movies/NotchRec/` by default (`.mp4` video, `.m4a` audio). Configurable in Settings.

**Is anything sent anywhere?**
No. No telemetry, no analytics, no account. The only network request is the daily update check.

## Privacy

- **No data collection** — no telemetry, no analytics, no accounts
- **Recordings stay on your device**
- **Open source** — read every line, or build it yourself

## Contributing

Contributions of any kind are welcome — see [CONTRIBUTING.md](CONTRIBUTING.md).

- 🐛 Bugs → [Issues](https://github.com/h-k-c/notchrec/issues)
- 💡 Ideas → [Discussions](https://github.com/h-k-c/notchrec/discussions)
- 🧑‍💻 Code → [Pull Requests](https://github.com/h-k-c/notchrec/pulls)

If NotchRec saved you some time, a ⭐ helps other people find it.

## Credits

- [ScreenCaptureKit](https://developer.apple.com/documentation/screencapturekit) — Apple's screen capture framework
- [PingIsland](https://github.com/h-k-c/ping-island) — Dynamic Island UI reference (notch UI ported from it)
- Inspired by [Loom](https://www.loom.com)'s frictionless recording experience

## License

[MIT](LICENSE) — free to use, modify and distribute.

---

<details>
<summary><h3>中文</h3></summary>

**NotchRec 是一款轻量、原生、开源的 macOS 录屏工具** —— 录制控件就住在屏幕顶部的灵动岛里。

### 安装

```bash
brew tap h-k-c/tap && brew trust h-k-c/tap
brew install --cask notchrec
```

或从 [最新 Release](https://github.com/h-k-c/notchrec/releases/latest) 下载 `NotchRec-1.0.1.zip`，解压后拖进 `/Applications`。需要 macOS 14 (Sonoma) 或更高版本。

首次启动会请求**屏幕录制**权限，授权后需重启一次应用（macOS TCC 机制要求）。

### 功能特性

| 功能 | 说明 |
|------|------|
| 🖥️ 全屏 / 窗口 / 区域 / 应用录制 | 支持选择显示器、应用窗口、拖拽框选区域或单个应用 |
| 📷 摄像头浮窗 | 圆形气泡 / 圆角浮窗 / 人像抠图三种样式，录制中可自由拖动调整大小 |
| 🎙️ 麦克风 + 系统音频 | 同时录制麦克风和桌面音频，适合教程、演示 |
| 🎵 独立音频导出 | 录制结束自动导出 `.m4a` 音频（Passthrough 无二次压缩） |
| 🔌 设备热插拔 | 摄像头 / 麦克风即插即用，接入实时刷新 |
| 🏝️ 灵动岛形态 | 内置灵动岛（Notch）界面展示录制状态与控制，无需任何外部插件 |
| ⌨️ 全局快捷键 | `⌘⇧R` 随时开始 / 停止录制 |
| 🎬 编码预设 | H.264 / HEVC，省空间 / 均衡 / 高质量，帧率可调 |
| ⏸️ 暂停 / 继续 | 录制中随时暂停，时间轴无缝衔接 |
| ✏️ 录制中标注 | 录制时在屏幕上用画笔涂抹，笔迹直接烙进视频 |
| 📸 录制截图 | 录制中一键截图，PNG 保存至同目录 |
| 🔄 自动更新 | Sparkle 驱动，每天检查一次 |

### 从源码构建

```bash
git clone https://github.com/h-k-c/notchrec.git
cd notchrec/RecorderEngine
swift build -c release

# 打包为 .app（可选：设置你的开发者证书指纹）
export NOTCHREC_SIGN_IDENTITY="你的证书指纹"
./scripts/package_app.sh
# 输出：dist/NotchRec.app
```

测试：

```bash
cd RecorderEngine
swift test
```

### 常见问题

**Q: 为什么首次启动后需要重启应用？**
A: macOS 的 TCC 机制要求授予屏幕录制权限后重启应用才能生效。

**Q: 每次重新构建后都要重新授权屏幕录制？**
A: 仅在使用 ad-hoc 签名时如此。设置 `NOTCHREC_SIGN_IDENTITY` 使用开发者证书签名即可保持稳定。

**Q: 录制文件保存在哪里？**
A: 默认 `~/Movies/NotchRec/`，视频 `.mp4`、音频 `.m4a`，可在设置中修改。

### 开源与隐私

- 以 **MIT 许可证** 开源，可自由使用、修改、分发
- **不收集任何数据**：无遥测、无分析、无账号；录制内容只保存在你自己的设备上
- **无任何付费功能**：所有功能免费开放

### 致谢

- [ScreenCaptureKit](https://developer.apple.com/documentation/screencapturekit) — Apple 官方屏幕采集框架
- [PingIsland](https://github.com/h-k-c/ping-island) — 灵动岛 UI 视觉参考
- 灵感来源于 [Loom](https://www.loom.com) 的简洁录制体验

</details>
