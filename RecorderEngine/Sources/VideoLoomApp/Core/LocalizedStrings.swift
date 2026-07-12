import Foundation

enum L {
    static let selectSourceFirst = "先选择要录制的内容"
    static let screenPermissionRequired = "需要「屏幕录制」权限，请在系统设置中开启后重启应用"
    static let screenPermissionRequiredShort = "需要「屏幕录制」权限，请在系统设置中开启"
    static func permissionRequired(for label: String) -> String {
        "需要「\(label)」权限才能录制"
    }
}
