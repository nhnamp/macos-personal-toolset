import XCTest
@testable import WorkspaceMotion

final class DockSwipeReleaseTests: XCTestCase {
    func testHorizontalReplacementPreservesEverythingExceptVelocityX() throws {
        var original = serializedRelease(axis: 1)
        let release = try XCTUnwrap(DockSwipeRelease(bytes: original))
        XCTAssertEqual(release.progress, -0.25)
        XCTAssertEqual(release.velocity, -5)

        let changed = release.bytes(replacingVelocityWith: -80)
        write(UInt32(bitPattern: -80 * 65536), into: &original, at: 92)
        XCTAssertEqual(changed, original)
    }

    func testVerticalReplacementChangesVelocityY() throws {
        var original = serializedRelease(axis: 2)
        let release = try XCTUnwrap(DockSwipeRelease(bytes: original))
        XCTAssertEqual(release.velocity, 4)

        let changed = release.bytes(replacingVelocityWith: 200)
        write(200 * 65536, into: &original, at: 96)
        XCTAssertEqual(changed, original)
    }

    func testIgnoresCancelledAndMalformedEvents() {
        var cancelled = serializedRelease(axis: 1)
        cancelled[47] = 8
        XCTAssertNil(DockSwipeRelease(bytes: cancelled))
        XCTAssertNil(DockSwipeRelease(bytes: Array(serializedRelease(axis: 1).dropLast())))
        XCTAssertNil(DockSwipeRelease(bytes: serializedRelease(axis: 3)))

        var invalidLength = serializedRelease(axis: 1)
        invalidLength[5] = 200
        XCTAssertNil(DockSwipeRelease(bytes: invalidLength))
    }

    private func serializedRelease(axis: UInt8) -> [UInt8] {
        var bytes = [UInt8](repeating: 0, count: 104)
        bytes[3] = 2
        bytes[5] = 96
        bytes[6] = 0x10
        bytes[7] = 0x6D
        write(2, into: &bytes, at: 32)
        write(40, into: &bytes, at: 36)
        write(23, into: &bytes, at: 40)
        bytes[47] = 4
        bytes[68] = axis
        write(UInt32(bitPattern: -16384), into: &bytes, at: 72)
        write(28, into: &bytes, at: 76)
        write(9, into: &bytes, at: 80)
        write(UInt32(bitPattern: -5 * 65536), into: &bytes, at: 92)
        write(4 * 65536, into: &bytes, at: 96)
        return bytes
    }

    private func write(_ value: UInt32, into bytes: inout [UInt8], at index: Int) {
        for byte in 0..<4 {
            bytes[index + byte] = UInt8(truncatingIfNeeded: value >> (8 * byte))
        }
    }
}
