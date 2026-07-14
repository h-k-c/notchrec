import Foundation

enum L {
    static let selectSourceFirst = "请先选择要录制的屏幕、窗口或应用"
    static let screenPermissionRequiredShort = "需要屏幕录制权限"
    static let screenPermissionHint = "点击右侧「打开设置」按钮，在隐私与安全性中勾选 VideoLoom 即可"
    static func permissionRequired(for label: String) -> String {
        "需要「\(label)」权限，请在弹窗中允许，或点击「打开设置」手动开启"
    }
}
