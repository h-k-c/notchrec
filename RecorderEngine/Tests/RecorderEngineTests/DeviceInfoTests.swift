import XCTest
import CoreGraphics
@testable import RecorderEngine

/// Tests for Devices module: DeviceInfo, DisplayInfo, WindowInfo, AppInfo.
final class DeviceInfoTests: XCTestCase {

    // MARK: - DeviceInfo

    func testDeviceInfoInit() {
        let cam = DeviceInfo(id: "abc-123", name: "FaceTime HD", kind: .camera, isContinuity: false)
        XCTAssertEqual(cam.id, "abc-123")
        XCTAssertEqual(cam.name, "FaceTime HD")
        XCTAssertEqual(cam.kind, .camera)
        XCTAssertFalse(cam.isContinuity)
    }

    func testDeviceInfoEquatable() {
        let a = DeviceInfo(id: "1", name: "Cam", kind: .camera, isContinuity: false)
        let b = DeviceInfo(id: "1", name: "Cam", kind: .camera, isContinuity: false)
        let c = DeviceInfo(id: "2", name: "Cam", kind: .camera, isContinuity: false)
        XCTAssertEqual(a, b)
        XCTAssertNotEqual(a, c)
    }

    func testDeviceInfoHashable() {
        let a = DeviceInfo(id: "1", name: "Cam", kind: .camera, isContinuity: false)
        let b = DeviceInfo(id: "1", name: "Cam", kind: .camera, isContinuity: false)
        let set: Set<DeviceInfo> = [a, b]
        XCTAssertEqual(set.count, 1)
    }

    func testDeviceInfoIdentifiable() {
        let mic = DeviceInfo(id: "mic-42", name: "Built-in Mic", kind: .microphone, isContinuity: false)
        XCTAssertEqual(mic.id, "mic-42")
    }

    func testDeviceInfoContinuity() {
        let iphone = DeviceInfo(id: "iphone-1", name: "iPhone 15", kind: .camera, isContinuity: true)
        XCTAssertTrue(iphone.isContinuity)
    }

    func testDeviceInfoKindEquatable() {
        XCTAssertEqual(DeviceInfo.Kind.camera, DeviceInfo.Kind.camera)
        XCTAssertEqual(DeviceInfo.Kind.microphone, DeviceInfo.Kind.microphone)
        XCTAssertNotEqual(DeviceInfo.Kind.camera, DeviceInfo.Kind.microphone)
    }

    // MARK: - DisplayInfo

    func testDisplayInfoInit() {
        let display = DisplayInfo(id: 1, name: "Main Display", width: 2560, height: 1600, isMain: true)
        XCTAssertEqual(display.id, 1)
        XCTAssertEqual(display.name, "Main Display")
        XCTAssertEqual(display.width, 2560)
        XCTAssertEqual(display.height, 1600)
        XCTAssertTrue(display.isMain)
    }

    func testDisplayInfoEquatable() {
        let a = DisplayInfo(id: 1, name: "A", width: 1920, height: 1080, isMain: true)
        let b = DisplayInfo(id: 1, name: "A", width: 1920, height: 1080, isMain: true)
        let c = DisplayInfo(id: 2, name: "B", width: 2560, height: 1600, isMain: false)
        XCTAssertEqual(a, b)
        XCTAssertNotEqual(a, c)
    }

    func testDisplayInfoIdentifiable() {
        let display = DisplayInfo(id: 42, name: "Test", width: 1920, height: 1080, isMain: false)
        XCTAssertEqual(display.id, 42)
    }

    // MARK: - WindowInfo

    func testWindowInfoInit() {
        let frame = CGRect(x: 100, y: 200, width: 800, height: 600)
        let win = WindowInfo(id: 99, title: "My Window", appName: "Safari", bundleID: "com.apple.Safari", frame: frame)
        XCTAssertEqual(win.id, 99)
        XCTAssertEqual(win.title, "My Window")
        XCTAssertEqual(win.appName, "Safari")
        XCTAssertEqual(win.bundleID, "com.apple.Safari")
        XCTAssertEqual(win.frame, frame)
    }

    func testWindowInfoEquatable() {
        let frame = CGRect(x: 0, y: 0, width: 100, height: 100)
        let a = WindowInfo(id: 1, title: "A", appName: "App", bundleID: "com.a", frame: frame)
        let b = WindowInfo(id: 1, title: "A", appName: "App", bundleID: "com.a", frame: frame)
        let c = WindowInfo(id: 2, title: "B", appName: "App", bundleID: "com.b", frame: frame)
        XCTAssertEqual(a, b)
        XCTAssertNotEqual(a, c)
    }

    func testWindowInfoNilBundleID() {
        let frame = CGRect(x: 0, y: 0, width: 50, height: 50)
        let win = WindowInfo(id: 1, title: "", appName: "Unknown", bundleID: nil, frame: frame)
        XCTAssertNil(win.bundleID)
    }

    // MARK: - AppInfo

    func testAppInfoInit() {
        let app = AppInfo(id: "com.apple.Safari", name: "Safari", windowCount: 3)
        XCTAssertEqual(app.id, "com.apple.Safari")
        XCTAssertEqual(app.name, "Safari")
        XCTAssertEqual(app.windowCount, 3)
    }

    func testAppInfoEquatable() {
        let a = AppInfo(id: "com.a", name: "A", windowCount: 1)
        let b = AppInfo(id: "com.a", name: "A", windowCount: 1)
        let c = AppInfo(id: "com.b", name: "B", windowCount: 2)
        XCTAssertEqual(a, b)
        XCTAssertNotEqual(a, c)
    }

    func testAppInfoIdentifiable() {
        let app = AppInfo(id: "com.test.app", name: "Test", windowCount: 1)
        XCTAssertEqual(app.id, "com.test.app")
    }
}
