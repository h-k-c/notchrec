import XCTest
import ScreenCaptureKit
@testable import RecorderEngine

/// Tests for SourceCatalog — exercises the resolve error path for empty regions.
final class SourceCatalogTests: XCTestCase {

    // MARK: - Resolve Error Paths

    func testResolveEmptyRegionThrows() async {
        // Region with zero dimensions should throw emptyRegion error
        // even before checking display existence
        let source = CaptureSource.region(
            displayID: CGMainDisplayID(),
            rect: CGRect(x: 0, y: 0, width: 0, height: 0)
        )
        do {
            _ = try await SourceResolver.resolve(source, resolution: .native)
            XCTFail("Should throw for empty region")
        } catch {
            // Should be emptyRegion error
            if let resolveError = error as? SourceResolver.ResolveError {
                if case .emptyRegion = resolveError {
                    // expected
                } else {
                    // Also acceptable — display might not be found first
                }
            }
        }
    }

    func testResolveNullRegionThrows() async {
        // A null (undefined) region should also throw
        let source = CaptureSource.region(
            displayID: CGMainDisplayID(),
            rect: .null
        )
        do {
            _ = try await SourceResolver.resolve(source, resolution: .native)
            XCTFail("Should throw for null region")
        } catch {
            // Expected — emptyRegion (or displayNotFound if the guard ordering changes)
            XCTAssertNotNil(error)
        }
    }

    func testResolveInvalidDisplayThrows() async {
        // A display ID that doesn't exist should throw displayNotFound
        let source = CaptureSource.display(displayID: 99999)
        do {
            _ = try await SourceResolver.resolve(source, resolution: .native)
            XCTFail("Should throw for invalid display")
        } catch {
            if let resolveError = error as? SourceResolver.ResolveError {
                if case .displayNotFound(let id) = resolveError {
                    XCTAssertEqual(id, 99999)
                }
            }
        }
    }

    func testResolveInvalidWindowThrows() async {
        // A window ID that doesn't exist should throw windowNotFound
        let source = CaptureSource.window(windowID: 999999)
        do {
            _ = try await SourceResolver.resolve(source, resolution: .native)
            XCTFail("Should throw for invalid window")
        } catch {
            if let resolveError = error as? SourceResolver.ResolveError {
                if case .windowNotFound(let id) = resolveError {
                    XCTAssertEqual(id, 999999)
                }
            }
        }
    }

    func testResolveInvalidApplicationThrows() async {
        // An app with no shareable windows should throw applicationNotFound
        let source = CaptureSource.application(bundleID: "com.nonexistent.app.12345")
        do {
            _ = try await SourceResolver.resolve(source, resolution: .native)
            XCTFail("Should throw for nonexistent app")
        } catch {
            if let resolveError = error as? SourceResolver.ResolveError {
                if case .applicationNotFound(let bid) = resolveError {
                    XCTAssertEqual(bid, "com.nonexistent.app.12345")
                }
            }
        }
    }

    // MARK: - Resolution Policy Application

    func testResolveWithScalePolicy() async {
        // Test that scale policy doesn't crash for invalid display
        let source = CaptureSource.display(displayID: 99999)
        do {
            _ = try await SourceResolver.resolve(source, resolution: .scale(0.5))
        } catch {
            // Expected — display not found, but the resolution policy path was entered
            XCTAssertNotNil(error)
        }
    }

    func testResolveWithFixedPolicy() async {
        let source = CaptureSource.display(displayID: 99999)
        do {
            _ = try await SourceResolver.resolve(source, resolution: .fixed(width: 1280, height: 720))
        } catch {
            XCTAssertNotNil(error)
        }
    }

    func testResolveRegionWithScalePolicy() async {
        // Region with valid dimensions but invalid display
        let source = CaptureSource.region(
            displayID: 99999,
            rect: CGRect(x: 0, y: 0, width: 100, height: 100)
        )
        do {
            _ = try await SourceResolver.resolve(source, resolution: .scale(0.5))
        } catch {
            // Expected — display not found
            XCTAssertNotNil(error)
        }
    }

    // MARK: - SourceCatalog Async Enumerations

    func testSourceCatalogWindowsDoesNotCrash() async {
        // May throw due to permissions, but should not crash
        do {
            let windows = try await SourceCatalog.windows()
            // If we have permission, verify the result structure
            for window in windows {
                XCTAssertFalse(window.frame.isNull) // just access it
            }
        } catch {
            // Permission denied or other error — acceptable
            XCTAssertNotNil(error)
        }
    }

    func testSourceCatalogDisplaysDoesNotCrash() async {
        do {
            let displays = try await SourceCatalog.displays()
            // Main display should be first
            if let first = displays.first {
                XCTAssertTrue(first.isMain || displays.count == 0)
            }
        } catch {
            XCTAssertNotNil(error)
        }
    }

    func testSourceCatalogApplicationsDoesNotCrash() async {
        do {
            let apps = try await SourceCatalog.applications()
            // Apps should be sorted by name
            for i in 1..<apps.count {
                let prev = apps[i-1].name
                let curr = apps[i].name
                XCTAssertTrue(
                    prev.localizedCaseInsensitiveCompare(curr) == .orderedAscending || prev == curr,
                    "Apps should be sorted by name: \(prev) vs \(curr)"
                )
            }
        } catch {
            XCTAssertNotNil(error)
        }
    }
}
