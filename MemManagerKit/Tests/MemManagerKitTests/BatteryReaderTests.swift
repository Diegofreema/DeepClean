import XCTest
@testable import MemManagerKit

final class BatteryReaderTests: XCTestCase {
    func testAbsentSnapshotIsNotPresent() {
        let a = BatterySnapshot.absent
        XCTAssertFalse(a.isPresent)
        XCTAssertNil(a.healthPercent)
        XCTAssertNil(a.cycleCount)
    }

    func testSnapshotIsInternallyConsistent() {
        // Runs on whatever hardware executes the tests: a battery Mac or a desktop.
        let b = BatteryReader().snapshot()
        if b.isPresent {
            XCTAssertTrue((0...100).contains(b.percent), "percent out of range: \(b.percent)")
            if let health = b.healthPercent {
                // Raw health can exceed 100 on a fresh battery but should be sane.
                XCTAssertTrue((1...130).contains(health), "implausible health: \(health)")
            }
            if let design = b.designCapacity { XCTAssertGreaterThan(design, 0) }
            if let cycles = b.cycleCount { XCTAssertGreaterThanOrEqual(cycles, 0) }
            if let temp = b.temperature { XCTAssertTrue((-20...80).contains(temp)) }
        } else {
            // Desktop: everything capacity-related is nil, but the reading still succeeds.
            XCTAssertEqual(b.percent, 0)
            XCTAssertNil(b.healthPercent)
        }
    }

    func testLowPowerModeFlagMatchesProcessInfo() {
        let b = BatteryReader().snapshot()
        XCTAssertEqual(b.lowPowerMode, ProcessInfo.processInfo.isLowPowerModeEnabled)
    }
}
