import XCTest
@testable import MemManagerKit

final class EnergySamplerTests: XCTestCase {
    func testFirstSampleIsBaselineThenReturnsResults() {
        let sampler = EnergySampler()
        XCTAssertNil(sampler.sample(), "First call must be a baseline and return nil")

        // Burn some CPU on this (same-user) process so at least one row has activity.
        let deadline = Date().addingTimeInterval(0.3)
        var spin = 0.0
        while Date() < deadline { spin += 1 }
        XCTAssertGreaterThan(spin, 0)

        let rows = sampler.sample()
        XCTAssertNotNil(rows)
    }

    func testResultsAreSortedByScoreDescending() {
        let sampler = EnergySampler()
        _ = sampler.sample()
        let deadline = Date().addingTimeInterval(0.3)
        while Date() < deadline {}
        guard let rows = sampler.sample(), rows.count > 1 else {
            // Too few same-user processes to assert ordering — not a failure.
            return
        }
        let scores = rows.map(\.energyImpact)
        XCTAssertEqual(scores, scores.sorted(by: >))
        // Scores and derived fields are non-negative.
        for r in rows {
            XCTAssertGreaterThanOrEqual(r.energyImpact, 0)
            XCTAssertGreaterThanOrEqual(r.cpuCores, 0)
            XCTAssertGreaterThanOrEqual(r.wakeupsPerSecond, 0)
        }
    }

    func testCoefficientsLoadWithSaneValues() {
        let c = EnergyCoefficients.load()
        // CPU is the reference weight; wakeups/disk are small positive; background ≤ default.
        XCTAssertGreaterThan(c.cpuTime, 0)
        XCTAssertGreaterThan(c.cpuWakeups, 0)
        XCTAssertLessThanOrEqual(c.qosBackground, c.qosDefault)
        XCTAssertGreaterThanOrEqual(c.gpuTime, 0)
    }

    func testFallbackMatchesDocumentedDefaults() {
        let f = EnergyCoefficients.fallback
        XCTAssertEqual(f.cpuTime, 1)
        XCTAssertEqual(f.cpuWakeups, 2.0e-4, accuracy: 1e-12)
        XCTAssertEqual(f.qosBackground, 0.8, accuracy: 1e-9)
        XCTAssertFalse(f.loadedFromDisk)
    }

    func testLimitIsRespected() {
        let sampler = EnergySampler()
        _ = sampler.sample()
        let deadline = Date().addingTimeInterval(0.1)
        while Date() < deadline {}
        if let rows = sampler.sample(limit: 3) {
            XCTAssertLessThanOrEqual(rows.count, 3)
        }
    }
}
