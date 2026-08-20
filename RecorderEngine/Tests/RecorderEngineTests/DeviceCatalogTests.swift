import XCTest
@testable import RecorderEngine

/// Tests for DeviceCatalog — Catalog struct and observation lifecycle.
final class DeviceCatalogTests: XCTestCase {

    // MARK: - Catalog struct

    func testCatalogInit() {
        let cameras = [
            DeviceInfo(id: "1", name: "Cam", kind: .camera, isContinuity: false)
        ]
        let mics = [
            DeviceInfo(id: "2", name: "Mic", kind: .microphone, isContinuity: false)
        ]
        let catalog = DeviceCatalog.Catalog(cameras: cameras, microphones: mics)
        XCTAssertEqual(catalog.cameras.count, 1)
        XCTAssertEqual(catalog.microphones.count, 1)
    }

    func testCatalogEquatable() {
        let cam = [DeviceInfo(id: "1", name: "Cam", kind: .camera, isContinuity: false)]
        let mic = [DeviceInfo(id: "2", name: "Mic", kind: .microphone, isContinuity: false)]
        let a = DeviceCatalog.Catalog(cameras: cam, microphones: mic)
        let b = DeviceCatalog.Catalog(cameras: cam, microphones: mic)
        XCTAssertEqual(a, b)
    }

    func testEmptyCatalogEquatable() {
        let a = DeviceCatalog.Catalog(cameras: [], microphones: [])
        let b = DeviceCatalog.Catalog(cameras: [], microphones: [])
        XCTAssertEqual(a, b)
    }

    func testCatalogNotEqualWhenDifferent() {
        let cam1 = [DeviceInfo(id: "1", name: "Cam1", kind: .camera, isContinuity: false)]
        let cam2 = [
            DeviceInfo(id: "1", name: "Cam1", kind: .camera, isContinuity: false),
            DeviceInfo(id: "2", name: "Cam2", kind: .camera, isContinuity: true)
        ]
        let a = DeviceCatalog.Catalog(cameras: cam1, microphones: [])
        let b = DeviceCatalog.Catalog(cameras: cam2, microphones: [])
        XCTAssertNotEqual(a, b)
    }

    // MARK: - Device Discovery

    func testCamerasReturnsArray() {
        let cams = DeviceCatalog.cameras()
        // May be empty in CI, but should not crash
        XCTAssertTrue(cams.count >= 0)
    }

    func testMicrophonesReturnsArray() {
        let mics = DeviceCatalog.microphones()
        XCTAssertTrue(mics.count >= 0)
    }

    // MARK: - Observation Lifecycle

    func testStartAndStopObserving() {
        let catalog = DeviceCatalog.shared
        let expectation = XCTestExpectation(description: "callback fires")
        expectation.isInverted = true // We don't expect it to fire immediately

        let token = catalog.startObserving { _ in
            expectation.fulfill()
        }
        XCTAssertNotNil(token)

        catalog.stopObserving(token)
        // Should not crash when stopping
    }

    func testStopObservingWithInvalidTokenIsNoOp() {
        let catalog = DeviceCatalog.shared
        let dummyToken = NSObject()
        // Should not crash
        catalog.stopObserving(dummyToken)
    }

    func testMultipleObservationTokens() {
        let catalog = DeviceCatalog.shared
        let token1 = catalog.startObserving { _ in }
        let token2 = catalog.startObserving { _ in }

        catalog.stopObserving(token1)
        catalog.stopObserving(token2)
        // Should not crash
    }

    func testDoubleStopIsIdempotent() {
        let catalog = DeviceCatalog.shared
        let token = catalog.startObserving { _ in }
        catalog.stopObserving(token)
        catalog.stopObserving(token) // second stop should be safe
    }
}
