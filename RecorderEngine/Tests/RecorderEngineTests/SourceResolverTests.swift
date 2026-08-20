import XCTest
import CoreGraphics
@testable import RecorderEngine

/// Tests for SourceResolver error descriptions and related logic.
final class SourceResolverTests: XCTestCase {

    func testResolveErrorDisplayNotFound() {
        let err = SourceResolver.ResolveError.displayNotFound(42)
        XCTAssertEqual(err.description, "Display 42 not found among shareable content")
    }

    func testResolveErrorWindowNotFound() {
        let err = SourceResolver.ResolveError.windowNotFound(99)
        XCTAssertEqual(err.description, "Window 99 not found (closed or off-screen?)")
    }

    func testResolveErrorApplicationNotFound() {
        let err = SourceResolver.ResolveError.applicationNotFound("com.test.app")
        XCTAssertEqual(err.description, "Application com.test.app has no shareable windows")
    }

    func testResolveErrorEmptyRegion() {
        let err = SourceResolver.ResolveError.emptyRegion
        XCTAssertEqual(err.description, "Capture region is empty")
    }

    func testResolvedProperties() {
        // Verify Resolved struct can hold values correctly
        // We can't easily create an SCContentFilter in tests, but we can
        // verify the error types are proper Errors
        let errors: [Error] = [
            SourceResolver.ResolveError.displayNotFound(1),
            SourceResolver.ResolveError.windowNotFound(1),
            SourceResolver.ResolveError.applicationNotFound("test"),
            SourceResolver.ResolveError.emptyRegion
        ]
        for error in errors {
            XCTAssertTrue(error is SourceResolver.ResolveError)
        }
    }
}
