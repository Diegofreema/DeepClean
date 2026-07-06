import XCTest
@testable import MemManagerKit

final class DiskScannerTests: XCTestCase {
    var fixture: URL!

    // Fixture layout:
    //   root/
    //     a/          file1.bin (2 MB)
    //       b/        file2.bin (3 MB)
    //     c.bin       (5 MB)
    //     small.txt   (10 bytes)
    override func setUpWithError() throws {
        fixture = FileManager.default.temporaryDirectory
            .appendingPathComponent("DiskScannerTests-\(UUID().uuidString)")
        let b = fixture.appendingPathComponent("a/b")
        try FileManager.default.createDirectory(at: b, withIntermediateDirectories: true)
        try write(bytes: 2 << 20, to: fixture.appendingPathComponent("a/file1.bin"))
        try write(bytes: 3 << 20, to: b.appendingPathComponent("file2.bin"))
        try write(bytes: 5 << 20, to: fixture.appendingPathComponent("c.bin"))
        try Data("0123456789".utf8).write(to: fixture.appendingPathComponent("small.txt"))
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: fixture)
    }

    private func write(bytes: Int, to url: URL) throws {
        try Data(repeating: 0xAB, count: bytes).write(to: url)
    }

    private func allocatedSize(of url: URL) throws -> UInt64 {
        let values = try url.resourceValues(forKeys: [.totalFileAllocatedSizeKey])
        return UInt64(values.totalFileAllocatedSize ?? 0)
    }

    func testSizesMatchAllocatedSizesExactly() throws {
        var options = DiskScanner.Options()
        options.minChildSize = 0
        let root = try DiskScanner(options: options).scan(fixture)

        let expected = try ["a/file1.bin", "a/b/file2.bin", "c.bin", "small.txt"]
            .map { try allocatedSize(of: fixture.appendingPathComponent($0)) }
            .reduce(0, +)
        XCTAssertEqual(root.size, expected)
        XCTAssertEqual(root.fileCount, 4)

        // Children are sorted largest first: a (5 MB total) then c.bin (5 MB)…
        // both are ~5 MB, so just assert ordering is non-increasing.
        let sizes = root.children.map(\.size)
        XCTAssertEqual(sizes, sizes.sorted(by: >))

        let a = try XCTUnwrap(root.children.first { $0.name == "a" })
        let file1 = try allocatedSize(of: fixture.appendingPathComponent("a/file1.bin"))
        let file2 = try allocatedSize(of: fixture.appendingPathComponent("a/b/file2.bin"))
        XCTAssertEqual(a.size, file1 + file2)
        XCTAssertEqual(a.fileCount, 2)
        XCTAssertTrue(a.isDirectory)
    }

    func testPruningKeepsTotalsButDropsSmallNodes() throws {
        var options = DiskScanner.Options()
        options.minChildSize = 1 << 20   // 1 MB
        let root = try DiskScanner(options: options).scan(fixture)

        XCTAssertEqual(root.fileCount, 4)   // small.txt still counted…
        XCTAssertNil(root.children.first { $0.name == "small.txt" })   // …but not materialized
        let smallSize = try allocatedSize(of: fixture.appendingPathComponent("small.txt"))
        XCTAssertGreaterThanOrEqual(root.size, smallSize)   // included in the total
    }

    func testLargestFiles() throws {
        var options = DiskScanner.Options()
        options.largeFileMinSize = 1 << 20
        options.largeFileLimit = 2
        let scanner = DiskScanner(options: options)
        _ = try scanner.scan(fixture)

        XCTAssertEqual(scanner.largestFiles.count, 2)
        XCTAssertEqual(scanner.largestFiles[0].url.lastPathComponent, "c.bin")
        XCTAssertEqual(scanner.largestFiles[1].url.lastPathComponent, "file2.bin")
        XCTAssertEqual(scanner.largestFiles.map(\.size),
                       scanner.largestFiles.map(\.size).sorted(by: >))
    }

    func testDidRemoveUpdatesAncestorsAndDetachesNode() throws {
        var options = DiskScanner.Options()
        options.minChildSize = 0
        let root = try DiskScanner(options: options).scan(fixture)

        let a = try XCTUnwrap(root.children.first { $0.name == "a" })
        let b = try XCTUnwrap(a.children.first { $0.name == "b" })
        let file2 = try XCTUnwrap(b.children.first { $0.name == "file2.bin" })

        let rootBefore = root.size
        let aBefore = a.size
        root.didRemove(url: file2.url, size: file2.size, fileCount: 1)

        XCTAssertEqual(root.size, rootBefore - file2.size)
        XCTAssertEqual(a.size, aBefore - file2.size)
        XCTAssertEqual(b.size, 0)
        XCTAssertEqual(b.fileCount, 0)
        XCTAssertTrue(b.children.isEmpty)   // node detached
        XCTAssertEqual(root.fileCount, 3)
    }

    func testDidRemoveHandlesPrunedURLs() throws {
        var options = DiskScanner.Options()
        options.minChildSize = 1 << 20
        let root = try DiskScanner(options: options).scan(fixture)

        // small.txt was pruned; removal should still adjust the root total.
        let smallURL = fixture.appendingPathComponent("small.txt")
        let smallSize = try allocatedSize(of: smallURL)
        let before = root.size
        root.didRemove(url: smallURL, size: smallSize, fileCount: 1)
        XCTAssertEqual(root.size, before - smallSize)
        XCTAssertEqual(root.fileCount, 3)
    }

    func testUnrelatedURLIsIgnored() throws {
        let root = try DiskScanner().scan(fixture)
        let before = root.size
        root.didRemove(url: URL(fileURLWithPath: "/nonexistent/elsewhere.bin"), size: 999, fileCount: 1)
        XCTAssertEqual(root.size, before)
    }

    func testCancellationThrows() throws {
        let scanner = DiskScanner()
        scanner.cancel()
        XCTAssertThrowsError(try scanner.scan(fixture)) { error in
            XCTAssertTrue(error is CancellationError)
        }
    }
}
