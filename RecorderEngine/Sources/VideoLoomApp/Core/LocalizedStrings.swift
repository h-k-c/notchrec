import Foundation

// MARK: - Localized Strings

/// Centralised localisation namespace.  Every user-visible string lives here.
///
/// Strings are reactive: SwiftUI views that observe `LanguageManager.shared`
/// (via `@ObservedObject`) will automatically re-render when the language changes.
///
/// Usage:
///     Text(L.selectSourceFirst)
///     showError(L.noCameraDetected)
enum L {

    // MARK: - Helper

    private static func loc(en: String, zh: String) -> String {
        LanguageManager.shared.currentLanguage == .chinese ? zh : en
    }

    // MARK: - General / Permissions

    static var selectSourceFirst: String {
        loc(en: "Please select a screen, window, or app to record",
            zh: "请先选择要录制的屏幕、窗口或应用")
    }

    static var screenPermissionRequiredShort: String {
        loc(en: "Screen recording permission required",
            zh: "需要屏幕录制权限")
    }

    static var screenPermissionHint: String {
        loc(en: "Click 'Open Settings' and enable VideoLoom in Privacy & Security",
            zh: "点击「打开设置」按钮，在隐私与安全性中勾选 VideoLoom 即可")
    }

    static func permissionRequired(for label: String) -> String {
        loc(en: "\(label) permission required. Allow in the popup or click 'Open Settings' to enable manually.",
            zh: "需要「\(label)」权限，请在弹窗中允许，或点击「打开设置」手动开启")
    }

    static var openSettings: String {
        loc(en: "Open Settings", zh: "打开设置")
    }

    static var videoLoomSettings: String {
        loc(en: "VideoLoom Settings", zh: "VideoLoom 设置")
    }

    static var recordingSaved: String {
        loc(en: "Recording Saved", zh: "录制已保存")
    }

    // MARK: - Permission labels

    static var permissionScreenRecording: String {
        loc(en: "Screen Recording", zh: "屏幕录制")
    }

    static var permissionCamera: String {
        loc(en: "Camera", zh: "摄像头")
    }

    static var permissionMicrophone: String {
        loc(en: "Microphone", zh: "麦克风")
    }

    // MARK: - Activation

    static var activationTitle: String {
        loc(en: "Activate VideoLoom", zh: "激活 VideoLoom")
    }

    static var activationSubtitle: String {
        loc(en: "Enter the license key you received after purchase",
            zh: "输入购买后收到的激活码")
    }

    static var activationPlaceholder: String {
        loc(en: "XXXXX-XXXXX-XXXXX-XXXXX-XXXXX",
            zh: "XXXXX-XXXXX-XXXXX-XXXXX-XXXXX")
    }

    static var activationVerifying: String {
        loc(en: "Verifying license key…", zh: "正在验证激活码…")
    }

    static var activationActivateButton: String {
        loc(en: "Activate", zh: "激活")
    }

    static var activationSuccess: String {
        loc(en: "Activated!", zh: "激活成功！")
    }

    static var activationEnterApp: String {
        loc(en: "Enter VideoLoom", zh: "进入 VideoLoom")
    }

    static var activationFailed: String {
        loc(en: "Activation Failed", zh: "激活失败")
    }

    static var activationRetry: String {
        loc(en: "Retry", zh: "重试")
    }

    static var activationBuyLicense: String {
        loc(en: "Buy License", zh: "购买激活码")
    }

    static var activationContactSupport: String {
        loc(en: "Contact Support", zh: "联系支持")
    }

    // MARK: - License Status Labels

    static var licenseNotActivated: String {
        loc(en: "Enter license key to use VideoLoom",
            zh: "请输入激活码以使用 VideoLoom")
    }

    static var licenseActivating: String {
        loc(en: "Verifying license key…", zh: "正在验证激活码…")
    }

    static var licenseActivated: String {
        loc(en: "Activated", zh: "已激活")
    }

    static var licenseExpired: String {
        loc(en: "License expired. Please renew or reactivate.",
            zh: "许可证已过期，请续费或重新激活")
    }

    // MARK: - License Error Messages

    static var licenseActivationFailedCheckKey: String {
        loc(en: "Activation failed. Please check your license key.",
            zh: "激活失败，请检查激活码是否正确")
    }

    static var licenseCannotConnectServer: String {
        loc(en: "Cannot connect to activation server. Please check your network and try again.",
            zh: "无法连接激活服务器，请检查网络后重试")
    }

    static func licenseActivationFailed(_ desc: String) -> String {
        loc(en: "Activation failed: \(desc)",
            zh: "激活失败：\(desc)")
    }

    static var licenseNeedInternet: String {
        loc(en: "Internet connection required to verify license. Please check your network.",
            zh: "需要联网验证许可证，请检查网络连接")
    }

    static var licenseVerificationExpired: String {
        loc(en: "License verification expired. Please reconnect to the internet and restart the app.",
            zh: "许可证验证已过期，请联网后重新打开应用")
    }

    static var licenseActivateBeforeRecording: String {
        loc(en: "Please activate VideoLoom before recording",
            zh: "请先激活 VideoLoom 后再录制")
    }

    // MARK: - Settings

    static var settingsSaveLocation: String {
        loc(en: "Save Location", zh: "保存位置")
    }

    static var settingsSaveTo: String {
        loc(en: "Save recordings to", zh: "录制文件保存到")
    }

    static var settingsChoose: String {
        loc(en: "Choose…", zh: "选择…")
    }

    static var settingsVideo: String {
        loc(en: "Video", zh: "视频")
    }

    static var settingsCodec: String {
        loc(en: "Codec", zh: "编码")
    }

    static var settingsQuality: String {
        loc(en: "Quality", zh: "质量")
    }

    static var settingsQualityEconomy: String {
        loc(en: "Economy", zh: "省空间")
    }

    static var settingsQualityBalanced: String {
        loc(en: "Balanced", zh: "均衡")
    }

    static var settingsQualityHigh: String {
        loc(en: "High", zh: "高质量")
    }

    static var settingsResolution: String {
        loc(en: "Resolution", zh: "分辨率")
    }

    static var settingsResolutionOriginal: String {
        loc(en: "Original", zh: "原始")
    }

    static var settingsFrameRate: String {
        loc(en: "Frame Rate", zh: "帧率")
    }

    static var settingsCameraOverlay: String {
        loc(en: "Camera Overlay", zh: "摄像头浮窗")
    }

    static var settingsStyle: String {
        loc(en: "Style", zh: "样式")
    }

    static var settingsBubble: String {
        loc(en: "Bubble", zh: "圆形气泡")
    }

    static var settingsRect: String {
        loc(en: "Borderless Rounded", zh: "无边框圆角")
    }

    static var settingsCutout: String {
        loc(en: "Cutout", zh: "人像抠图")
    }

    static var settingsSize: String {
        loc(en: "Size", zh: "大小")
    }

    static var settingsCameraOverlayHint: String {
        loc(en: "Drag the camera overlay anywhere on screen during recording.",
            zh: "录制时可将摄像头浮窗拖到屏幕任意位置。")
    }

    static var settingsRecording: String {
        loc(en: "Recording", zh: "录制")
    }

    static var settingsDisplayMode: String {
        loc(en: "Display Mode", zh: "显示模式")
    }

    static var settingsDynamicIsland: String {
        loc(en: "Dynamic Island", zh: "灵动岛")
    }

    static var settingsPill: String {
        loc(en: "Pill", zh: "药丸")
    }

    static var settingsShowOn: String {
        loc(en: "Show on", zh: "显示在")
    }

    static var settingsBuiltin: String {
        loc(en: "Built-in", zh: "内建屏")
    }

    static var settingsExternal: String {
        loc(en: "External", zh: "外接屏")
    }

    static var settingsCountdown: String {
        loc(en: "Countdown", zh: "倒计时")
    }

    static var settingsOff: String {
        loc(en: "Off", zh: "关闭")
    }

    static var settingsCountdown321: String {
        loc(en: "3-2-1", zh: "3-2-1")
    }

    static var settingsExportAudio: String {
        loc(en: "Export Audio", zh: "导出音频")
    }

    static var settingsGlobalShortcut: String {
        loc(en: "Global shortcut ⌘⇧R to start / stop recording anytime.",
            zh: "全局快捷键 ⌘⇧R 可随时开始 / 停止录制。")
    }

    static var settingsLanguage: String {
        loc(en: "Language", zh: "语言")
    }

    // MARK: - Notch

    static var notchSaved: String {
        loc(en: "Saved", zh: "已保存")
    }

    static var notchOpen: String {
        loc(en: "Open", zh: "打开")
    }

    static var notchDone: String {
        loc(en: "Done", zh: "完成")
    }

    // MARK: - Recording Bar

    static func recordingLowDisk(_ mb: Int64) -> String {
        loc(en: "Low disk space: \(mb) MB remaining. Recording will stop soon.",
            zh: "磁盘空间不足：剩余 \(mb) MB，即将自动停止")
    }

    static var recordingSavedLabel: String {
        loc(en: "Saved", zh: "已保存")
    }

    static var recordingOpenFile: String {
        loc(en: "Open File", zh: "打开文件")
    }

    static var recordingDone: String {
        loc(en: "Done", zh: "完成")
    }

    // MARK: - Region Selector

    static var regionDragHint: String {
        loc(en: "Drag to select recording area    ·    Esc to cancel",
            zh: "拖动选择录制区域    ·    Esc 取消")
    }

    // MARK: - Recording Errors

    static var noCameraDetected: String {
        loc(en: "No camera detected. Please check camera permissions.",
            zh: "未检测到摄像头设备，请确认权限已授权")
    }

    static var noMicDetected: String {
        loc(en: "No microphone detected. Please check microphone permissions.",
            zh: "未检测到麦克风设备，请确认权限已授权")
    }

    // MARK: - Recorder Engine Errors

    static var engineAlreadyRecording: String {
        loc(en: "Already recording", zh: "已在录制中")
    }

    static var engineNotRecording: String {
        loc(en: "Not currently recording", zh: "当前未在录制")
    }

    static var enginePermissionDenied: String {
        loc(en: "Screen recording permission required", zh: "缺少屏幕录制权限")
    }

    static func engineSourceUnavailable(_ s: String) -> String {
        loc(en: "Capture source unavailable: \(s)", zh: "采集源不可用：\(s)")
    }

    static func engineWriteFailed(_ e: String) -> String {
        loc(en: "Write failed: \(e)", zh: "写入失败：\(e)")
    }

    static func engineCaptureFailed(_ e: String) -> String {
        loc(en: "Capture failed: \(e)", zh: "采集失败：\(e)")
    }

    // MARK: - Setup Bar

    static var setupExpandVideoLoom: String {
        loc(en: "Expand VideoLoom", zh: "展开 VideoLoom")
    }

    static var setupCollapseToOrb: String {
        loc(en: "Collapse to orb", zh: "收起为小球")
    }

    static func setupScreenLabel(_ name: String) -> String {
        loc(en: "Screen: \(name)", zh: "屏幕：\(name)")
    }

    static var setupRegionReselect: String {
        loc(en: "Region recording (click to reselect)", zh: "区域录制（点按重新框选）")
    }

    static var setupSelectRegion: String {
        loc(en: "Select recording region", zh: "框选录制区域")
    }

    static var setupCameraOff: String {
        loc(en: "Camera Off", zh: "关闭摄像头")
    }

    static func setupCameraLabel(_ name: String) -> String {
        loc(en: "Camera: \(name)", zh: "摄像头：\(name)")
    }

    static var setupMicOff: String {
        loc(en: "Mic Off", zh: "关闭麦克风")
    }

    static var setupSystemAudio: String {
        loc(en: "System Audio", zh: "系统音频")
    }

    static func setupAudioLabel(micOn: Bool, sysOn: Bool) -> String {
        let on = loc(en: "On", zh: "开")
        let off = loc(en: "Off", zh: "关")
        return loc(en: "Audio: Mic \(micOn ? on : off) · System \(sysOn ? on : off)",
                   zh: "声音：麦克风\(micOn ? on : off) · 系统音频\(sysOn ? on : off)")
    }

    static var setupSettings: String {
        loc(en: "Settings…", zh: "设置…")
    }

    static var setupQuitVideoLoom: String {
        loc(en: "Quit VideoLoom", zh: "退出 VideoLoom")
    }

    static var setupMoreOptions: String {
        loc(en: "More Options", zh: "更多选项")
    }

    static var setupApps: String {
        loc(en: "Apps", zh: "应用")
    }

    static var setupNoApps: String {
        loc(en: "No apps", zh: "无应用")
    }

    static var setupWindows: String {
        loc(en: "Windows", zh: "窗口")
    }

    static var setupNoWindows: String {
        loc(en: "No windows", zh: "无窗口")
    }

    static func setupWindowAppLabel(_ name: String) -> String {
        loc(en: "Window / App: \(name)", zh: "窗口 / 应用：\(name)")
    }

    static var setupNone: String {
        loc(en: "None", zh: "未选择")
    }

    static var setupStopRecording: String {
        loc(en: "Stop Recording", zh: "停止录制")
    }

    static var setupStartRecording: String {
        loc(en: "Start Recording", zh: "开始录制")
    }

    static var setupDefault: String {
        loc(en: "Default", zh: "默认")
    }

    static var setupBuiltin: String {
        loc(en: "Built-in", zh: "内建")
    }

    // MARK: - Common

    static var commonOff: String {
        loc(en: "Off", zh: "关闭")
    }

    static var commonOn: String {
        loc(en: "On", zh: "开")
    }
}
