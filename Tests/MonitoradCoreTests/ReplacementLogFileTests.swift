import MonitoradCore
import XCTest

/// replacement 진단 파일 로거(append·경로 생성·512KB truncate).
final class ReplacementLogFileTests: XCTestCase {
    private var directoryURL: URL!

    override func setUp() {
        super.setUp()
        directoryURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("monitorad-logfile-tests-\(UUID().uuidString)", isDirectory: true)
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: directoryURL)
        super.tearDown()
    }

    private func makeWriter(maxFileSizeBytes: Int = ReplacementLogFile.defaultMaxFileSizeBytes) -> ReplacementLogFile {
        ReplacementLogFile(
            fileURL: directoryURL.appendingPathComponent("Logs/Monitorad/replacement.log"),
            maxFileSizeBytes: maxFileSizeBytes
        )
    }

    func testAppendCreatesDirectoryAndWritesTimestampedLines() throws {
        let writer = makeWriter()
        XCTAssertNil(writer.currentFileSize())

        XCTAssertTrue(writer.append(level: "INFO", message: "tap 설치됨(level=hid)"))
        XCTAssertTrue(writer.append(level: "ERROR", message: "tap 생성 실패(HID/session 모두)"))

        let contents = try String(contentsOf: writer.fileURL, encoding: .utf8)
        let lines = contents.split(separator: "\n")
        XCTAssertEqual(lines.count, 2)
        XCTAssertTrue(contents.contains("[INFO] tap 설치됨(level=hid)"))
        XCTAssertTrue(contents.contains("[ERROR] tap 생성 실패(HID/session 모두)"))
        XCTAssertTrue(lines[0].hasPrefix("20"), "ISO8601 타임스탬프로 시작해야 한다")
    }

    func testFileIsTruncatedWhenExceedingMaxSize() throws {
        // 한도를 작게 잡아 초과 상황을 재현한다.
        let writer = makeWriter(maxFileSizeBytes: 200)
        XCTAssertTrue(writer.append(level: "INFO", message: String(repeating: "a", count: 120)))
        XCTAssertTrue(writer.append(level: "INFO", message: String(repeating: "b", count: 120)))
        let sizeBefore = try XCTUnwrap(writer.currentFileSize())
        XCTAssertGreaterThan(sizeBefore, 200)

        // 한도 초과 상태에서 append하면 기존 내용을 지우고 새로 시작한다.
        XCTAssertTrue(writer.append(level: "INFO", message: "after-truncate"))
        let sizeAfter = try XCTUnwrap(writer.currentFileSize())
        XCTAssertLessThan(sizeAfter, sizeBefore)
        let contents = try String(contentsOf: writer.fileURL, encoding: .utf8)
        XCTAssertFalse(contents.contains("bbbb"))
        XCTAssertTrue(contents.contains("after-truncate"))
    }

    func testFileIsTruncatedWhenExactlyAtLimit() throws {
        // 한도와 정확히 같은 크기에서도 append 전에 truncate한다(>= 조건).
        let writer = makeWriter(maxFileSizeBytes: 100)
        try FileManager.default.createDirectory(
            at: writer.fileURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try Data(repeating: 0x61, count: 100).write(to: writer.fileURL)

        XCTAssertTrue(writer.append(level: "INFO", message: "after-exact-limit"))

        let contents = try String(contentsOf: writer.fileURL, encoding: .utf8)
        XCTAssertFalse(contents.contains(String(repeating: "a", count: 100)))
        XCTAssertTrue(contents.contains("after-exact-limit"))
        XCTAssertLessThan(try XCTUnwrap(writer.currentFileSize()), 100)
    }

    func testDefaultMaxSizeIs512KB() {
        XCTAssertEqual(ReplacementLogFile.defaultMaxFileSizeBytes, 512 * 1024)
    }
}
