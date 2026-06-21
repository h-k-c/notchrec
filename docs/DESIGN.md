# VideoLoom 设计方案

> 本地优先的 macOS 屏幕 + 摄像头录制工具。无云端。
> 形态：**菜单栏常驻 App（无 Dock 大窗）+ 设置窗口**，并能作为 **PingIsland（Auralink）插件登岛**——岛是主控制面。
> 录制即合成单文件。功能刻意保持精简。

状态：设计阶段（未开始编码）
最后更新：2026-06-21

---

## 1. 目标与非目标

### 目标（v1）
- 屏幕录制 → 实时合成 → 存本地 `.mp4`（H.264/HEVC）。
- 摄像头画面叠加为**右下角圆形小窗**（位置/大小可调），录制时「烧录」进画面（所见即所得）。
- 录制源可选：**整个屏幕 / 指定窗口 / 指定 App / 自定义区域**。
- 音源可选：**麦克风 / 系统声音 / iPhone 或外接设备**（像 Cap 那样的下拉选择）。
- 参数可设：**分辨率、帧率、编码、保存路径、录屏时长**等（低频项进设置窗）。
- **菜单栏常驻 App**：无 Dock 大窗；后台跑录制引擎；点菜单栏图标可开设置窗。能独立使用（不装 PingIsland 也行）。
- **岛是主控制面**：登岛后右耳显示图标（compact），点开内容区（expanded）选尺寸/帧率/开始录、看 ●计时 状态——交互逻辑跟普通录屏软件一致。
- 核心录制逻辑独立成模块，菜单栏 App、设置窗、岛插件共用同一引擎。

### 非目标（v1 明确不做）
- ❌ 任何云端：上传、分享链接、账号、协作评论。
- ❌ 视频后期编辑器（剪辑、字幕、转场）。
- ❌ Windows / 跨平台。
- ⏳ 分轨录制后期叠加（v1 用实时合成；原始分轨可作为可选保留项，非默认）。

---

## 2. 系统与环境

| 项 | 取值 | 说明 |
|---|---|---|
| 最低系统 | **macOS 14.0** | 对齐 PingIsland（14.0），ScreenCaptureKit 现代 API 全可用 |
| 语言 | Swift 6.2 | 本机已具备 |
| UI | SwiftUI（必要处 AppKit 兜底） | |
| 工具链 | Xcode-beta | ⚠️ 需先 `sudo xcode-select -s /Applications/Xcode-beta.app/Contents/Developer` |
| 架构 | Apple Silicon (arm64) 优先 | |

### 必需权限（Info.plist + 系统设置授权）
- **屏幕录制**（Screen Recording）— ScreenCaptureKit，首次需用户在「隐私与安全性」授权。
- **摄像头**（`NSCameraUsageDescription`）。
- **麦克风**（`NSMicrophoneUsageDescription`）。
- 系统声音抓取由 ScreenCaptureKit 提供，无需虚拟声卡。

---

## 3. 总体架构

三层，核心引擎与界面解耦。**菜单栏 App 是引擎宿主**（常驻后台），设置窗和岛插件都是它的「客户端」。

```
┌──────────────────────────────────────────────────────────┐
│  VideoLoom 菜单栏 App (LSUIElement · 无 Dock · 常驻)          │
│  ┌────────────────────────────────────────────────────┐  │
│  │ RecorderEngine (Swift Package · 纯逻辑 · 无 UI 依赖)   │  │
│  │ ScreenCaptureKit ─┐                                 │  │
│  │ AVFoundation ─┤→ FrameCompositor → AVAssetWriter→mp4 │  │
│  │ 设备枚举         (实时合成圆圈)                        │  │
│  └────────────────────────────────────────────────────┘  │
│  ┌──────────────────┐   ┌─────────────────────────────┐  │
│  │ 设置窗 (SwiftUI)  │   │ RecorderControlServer        │  │
│  │ 时长/路径/编码…   │   │ 本地控制通道 (XPC/socket)     │  │
│  └──────────────────┘   └──────────────┬──────────────┘  │
└─────────────────────────────────────────┼─────────────────┘
                                           │ JSON-RPC 间接驱动
                          ┌────────────────▼─────────────────┐
                          │  PingIslandRecorderPlugin         │
                          │  .pingplugin (登岛, 主控制面)      │
                          │  compact=右耳图标                  │
                          │  expanded=内容区: 选尺寸/帧率/开始 │
                          │           录制中 ●00:42 / 停止     │
                          └───────────────────────────────────┘
```

**纪律（最重要的一条）**：`RecorderEngine` **不得**依赖任何 SwiftUI / 界面状态。它只暴露「开始/停止/配置/状态回调」纯接口。菜单栏 App、设置窗、岛插件都是它的客户端。岛插件本身**不录制**，通过控制通道驱动 App 内的引擎。

---

## 4. RecorderEngine 模块设计

Swift Package，目标产物 `RecorderEngine`（library）。无 UI 依赖，可被命令行测试程序直接驱动（这也是 v1 第 1 步的验证方式）。

### 4.1 目录
```
RecorderEngine/
├─ Package.swift
├─ Sources/RecorderEngine/
│  ├─ RecorderEngine.swift        // 对外门面（actor）
│  ├─ Config/
│  │  ├─ RecordingConfig.swift    // 分辨率/帧率/编码/输出路径/圆圈布局
│  │  └─ CaptureSource.swift      // .display / .window / .application / .region
│  ├─ Capture/
│  │  ├─ ScreenCapturer.swift     // 封装 SCStream
│  │  ├─ CameraCapturer.swift     // 封装 AVCaptureSession(视频)
│  │  └─ AudioCapturer.swift      // 麦克风 + 系统声 + 设备枚举
│  ├─ Compose/
│  │  └─ FrameCompositor.swift    // 屏幕帧 + 摄像头圆形帧合成(Core Image/Metal)
│  ├─ Write/
│  │  └─ MovieWriter.swift        // AVAssetWriter 封装
│  ├─ Devices/
│  │  └─ DeviceCatalog.swift      // 枚举摄像头/麦克风/可录窗口(含 iPhone 连续互通)
│  └─ Model/
│     ├─ RecorderState.swift      // idle/preparing/recording/stopping/error
│     └─ RecorderEvent.swift      // 状态/时长/错误 回调事件
└─ Tests/...
```

### 4.2 对外接口（草案）
```swift
public actor RecorderEngine {
    public init()

    // 状态/事件流（App 和插件都订阅这个）
    public var state: RecorderState { get }
    public func events() -> AsyncStream<RecorderEvent>

    // 设备发现
    public func availableSources() async throws -> [CaptureSource]   // 屏幕/窗口/App/区域
    public func availableCameras() -> [DeviceInfo]
    public func availableMicrophones() -> [DeviceInfo]               // 含 iPhone/外接

    // 录制控制
    public func start(_ config: RecordingConfig) async throws
    public func stop() async throws -> URL                           // 返回成片路径
    public func pause() async throws                                 // v1.1 可选
}

public struct RecordingConfig {
    var source: CaptureSource
    var camera: DeviceInfo?              // nil = 不录摄像头
    var cameraBubble: BubbleLayout       // 位置(四角)/直径/边距
    var microphone: DeviceInfo?
    var captureSystemAudio: Bool
    var resolution: ResolutionPolicy     // .native / .fixed(w,h) / .scale(0.5...)
    var fps: Int                         // 30 / 60
    var codec: VideoCodec                // .h264 / .hevc
    var outputDirectory: URL
}
```

### 4.3 关键技术点
- **屏幕**：`SCStream` + `SCContentFilter`（按 display / window / application 过滤；region 用 `sourceRect` 裁剪）。`SCStreamConfiguration` 设置 `width/height/minimumFrameInterval/pixelFormat`，`capturesAudio = true` 抓系统声。
- **摄像头**：`AVCaptureSession` → `AVCaptureVideoDataOutput`，逐帧 `CVPixelBuffer`。
- **圆圈合成**：`FrameCompositor` 用 **Core Image**（圆形蒙版 + 叠加）或 Metal，把摄像头帧裁圆叠到屏幕帧右下角。两路帧用时间戳对齐；屏幕帧为主时钟，摄像头取最近一帧。
- **写盘**：`AVAssetWriter` + `AVAssetWriterInput`（视频）+ 1~2 个音频 input（麦/系统声，混音或分轨道）。
- **设备枚举**：`AVCaptureDevice.DiscoverySession`，iPhone/外接设备经**连续互通**自动作为标准 `AVCaptureDevice` 出现；需处理热插拔（`.wasDisconnected` 通知）。

---

## 5. 菜单栏 App + 设置窗（SwiftUI）

**形态**：`LSUIElement = true`（无 Dock 图标、无主窗口），菜单栏一个状态项。App 常驻后台，宿主 `RecorderEngine` 和 `RecorderControlServer`。

### 5.1 菜单栏状态项
- 空闲：录屏图标；点击弹出小菜单（开始录制 / 打开设置 / 退出）。
- 录制中：图标变红 + `● 00:42`；点击可停止。
- 这是「没装 PingIsland 时」的兜底入口；装了 PingIsland 后主要走岛上。

### 5.2 设置窗口（独立窗，低频项）
- 默认分辨率（原生 / 1080p / 720p / 缩放比）、默认帧率（30/60）、编码（H.264/HEVC）。
- **录屏时长**（无限 / 定时自动停止）。
- 保存目录。
- 摄像头圆圈：默认开关 / 位置（四角）/ 直径 / 边距。
- 默认音源（麦克风 / 系统声）。
- 是否额外保留原始分轨（高级）。
- 权限状态检查与跳转「系统设置」。

### 5.3 录制完成
- 系统通知 + 「在访达中显示」。

### 5.4 与 Engine 关系
App 持有 `RecorderEngine` 实例，菜单项/设置窗订阅 `events()`；所有录制能力来自 Engine，UI 不直接碰 ScreenCaptureKit。**高频操作（选尺寸/帧率/开始录）主要在岛上完成**（见 §6），菜单栏只是轻量兜底。

---

## 6. PingIsland 插件（登岛）

> 仅在 v1 之后做；但接口现在就预留。

### 6.1 PingIsland 插件协议（已核实）
- 形态：`<id>.pingplugin` bundle = `Contents/<id>.manifest.json` + 可执行文件。
- 通信：**JSON-RPC over stdin/stdout**。方法：`initialize` / `shutdown` / `hookEvent`；渲染 `island/compact`、`island/expanded`、`island/notify`。
- 槽位：`slots: ["compact","expanded"]`——岛上小卡片，非完整窗口。
- manifest 示例：
```json
{
  "id": "com.auralink.recorder",
  "name": "录屏",
  "version": "1.0.0",
  "protocolVersion": "2.0",
  "author": "Auralink",
  "category": "tools",
  "executable": "PingIslandRecorderPlugin",
  "slots": ["compact", "expanded"],
  "permissions": ["screen", "camera", "microphone"],
  "icon": { "sfSymbol": "record.circle", "color": "#FF3B30" }
}
```

### 6.2 插件职责（岛是主控制面）
- **compact（右耳图标）**：空闲显示录屏图标；录制中图标变红 + `● 00:42`。
- **expanded（内容区，主控制面）**：点开后在岛内容区操作——
  - 选录制源（屏幕/窗口/App/区域）、选尺寸、选帧率、摄像头圆圈开关；
  - 「开始录制」；录制中显示计时 + 「停止」。
  - 交互逻辑跟普通录屏软件一致，只是承载在岛上。
- 插件**自己不做重型录制**。它通过**本地控制通道**（XPC 或 Unix domain socket）把 配置 + start/stop 指令转发给常驻的 VideoLoom 菜单栏 App 里的 `RecorderEngine`，并接收状态回推到岛上刷新。

### 6.3 控制通道（v1 就预留，插件期才接）
- `RecorderEngine` 外再包一层 `RecorderControlServer`（监听本地 socket，转译为 Engine 调用）。
- App 启动时拉起该 server；插件作为 client 连入。
- 协议保持极简：`{ "cmd": "start"|"stop"|"status", ... }` → 状态事件回流。

---

## 7. 开发阶段（每步可独立运行/验证）

| 阶段 | 产出 | 验证方式 |
|---|---|---|
| **P1** | RecorderEngine：ScreenCaptureKit 录全屏 → 存 mp4 | 命令行 test 跑通、能播放 |
| **P2** | 摄像头圆圈实时合成 | 成片右下角有圆形摄像头 |
| **P3** | 音频：麦克风 + 系统声 + 设备枚举 | 成片有声、可切音源 |
| **P4** | 源过滤：窗口/App/区域 + 分辨率/帧率 | 各源各参数成片正确 |
| **P5** | 菜单栏 App（LSUIElement）+ 设置窗 | 菜单栏能开始/停止、设置项生效 |
| **P6** | RecorderControlServer 本地控制通道 | 外部进程能下发配置 + start/stop |
| **P7** | PingIslandRecorderPlugin `.pingplugin` | 装进 PingIsland，右耳图标 + 内容区控制 |

- **v1（可独立使用）= P1–P5**：菜单栏 App 自给自足。
- **完整体验（登岛，主控制面）= P6–P7**：因为岛才是主舞台，P6/P7 是核心目标而非附属，建议紧接着做。

---

## 8. 主要风险与对策

| 风险 | 影响 | 对策 |
|---|---|---|
| 实时合成性能（高分辨率 60fps 叠圆圈） | 掉帧 | Metal 合成 / 降采样摄像头帧 / 必要时退回分轨 |
| 屏幕+摄像头+音频多路时间戳对齐 | 音画不同步 | 统一以屏幕帧 PTS 为主时钟，音频按采样时间写入 |
| Xcode-beta + macOS 27 早期框架坑 | 偶发崩溃 | 锁定 SCK 成熟 API；隔离 beta-only 用法 |
| iPhone/外接设备热插拔 | 录制中断 | 监听断开通知，优雅停止 + 提示 |
| 沙盒 vs 权限（若上架 MAS） | 功能受限 | v1 先非沙盒自用；MAS 另立 target（参考 PingIsland 的做法） |

---

## 9. 待决策（开始编码前）
- [ ] 项目名/Bundle 前缀：`VideoLoom` + `com.auralink.recorder`？（沿用 Auralink 命名空间便于登岛）
- [ ] v1 是否需要「暂停/继续」录制（影响 writer 设计）。
- [ ] 默认编码 H.264 还是 HEVC（HEVC 体积小但兼容性略低）。
- [ ] 是否默认额外保留原始分轨文件。
