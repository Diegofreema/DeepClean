import XCTest
@testable import MemManagerKit

final class MemoryReaderTests: XCTestCase {
    func testSnapshotIsValid() {
        let snap = MemoryReader().snapshot()
        XCTAssertTrue(snap.isValid, "host_statistics64 should succeed on a real Mac")
    }

    func testTotalMatchesHardware() {
        let snap = MemoryReader().snapshot()
        // hw.memsize must be a sane power-of-two-ish RAM size (≥ 1 GB).
        XCTAssertGreaterThanOrEqual(snap.total, 1 << 30)
    }

    func testUsedDoesNotExceedTotal() {
        let snap = MemoryReader().snapshot()
        XCTAssertLessThanOrEqual(snap.used, snap.total,
                                 "Used memory cannot exceed physical RAM")
    }

    func testPageSizeIsReasonable() {
        let snap = MemoryReader().snapshot()
        // Intel Macs use 4 KiB pages; Apple Silicon uses 16 KiB. Accept either.
        XCTAssertTrue(snap.pageSize == 4096 || snap.pageSize == 16384,
                      "Unexpected page size \(snap.pageSize)")
    }

    func testUsedFractionInRange() {
        let snap = MemoryReader().snapshot()
        XCTAssertGreaterThanOrEqual(snap.usedFraction, 0)
        XCTAssertLessThanOrEqual(snap.usedFraction, 1)
    }

    func testCompressionRatioIsNilOrPlausible() {
        let snap = MemoryReader().snapshot()
        if let ratio = snap.compressionRatio {
            // Compressor always stores at least as much as it occupies.
            XCTAssertGreaterThanOrEqual(ratio, 1.0)
            XCTAssertGreaterThan(snap.uncompressed, 0)
            XCTAssertGreaterThan(snap.compressed, 0)
        } else {
            XCTAssertEqual(snap.compressed, 0)
        }
    }

    func testSwapUsedNotAboveTotal() {
        let snap = MemoryReader().snapshot()
        XCTAssertLessThanOrEqual(snap.swapUsed, snap.swapTotal == 0 ? .max : snap.swapTotal)
    }

    func testCPUSamplerBaselineThenDelta() {
        let sampler = CPUSampler()
        XCTAssertNil(sampler.sample(), "First call is a baseline and must return nil")

        Thread.sleep(forTimeInterval: 0.2)
        guard let sample = sampler.sample() else {
            return XCTFail("Second sample should produce a delta")
        }
        XCTAssertEqual(sample.coreCount, ProcessInfo.processInfo.processorCount)
        XCTAssertGreaterThanOrEqual(sample.totalUsage, 0)
        XCTAssertLessThanOrEqual(sample.totalUsage, 1)
        for core in sample.perCoreUsage {
            XCTAssertGreaterThanOrEqual(core, 0)
            XCTAssertLessThanOrEqual(core, 1)
        }
    }

    func testLoadAverageAndUptimeArePositive() {
        let load = SystemInfo.loadAverage()
        XCTAssertGreaterThan(load.one, 0, "A running Mac always has nonzero 1-min load")
        XCTAssertGreaterThan(SystemInfo.uptime(), 0)
    }

    func testTopConsumersReturnsSortedResults() {
        let procs = ProcessMemoryReader().topConsumers(limit: 10)
        XCTAssertFalse(procs.isEmpty, "Should see at least this test process")
        XCTAssertLessThanOrEqual(procs.count, 10)
        // Must be sorted descending by footprint.
        for i in 1..<procs.count {
            XCTAssertGreaterThanOrEqual(procs[i - 1].physFootprint, procs[i].physFootprint)
        }
        // Every listed process should have a non-trivial footprint and a real pid.
        for p in procs {
            XCTAssertGreaterThan(p.physFootprint, 0)
            XCTAssertGreaterThan(p.pid, 0)
        }
    }
}
