import Foundation

/// replacement 진단 파일 로그(순수 파일 쓰기).
///
/// 한 줄씩 append하고, 파일 크기가 한도(기본 512KB)를 넘으면 기존 내용을 지우고 새로 시작한다.
/// 타임스탬프는 ISO8601(밀리초 포함)로 남긴다.
public final class ReplacementLogFile {
    /// 기본 최대 파일 크기(바이트). 초과 시 truncate.
    public static let defaultMaxFileSizeBytes = 512 * 1024

    /// 로그 파일 경로.
    public let fileURL: URL
    /// 최대 파일 크기(바이트).
    public let maxFileSizeBytes: Int

    private let fileManager: FileManager
    private let timestampFormatter: ISO8601DateFormatter

    public init(
        fileURL: URL,
        maxFileSizeBytes: Int = ReplacementLogFile.defaultMaxFileSizeBytes,
        fileManager: FileManager = .default
    ) {
        self.fileURL = fileURL
        self.maxFileSizeBytes = maxFileSizeBytes
        self.fileManager = fileManager

        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        formatter.timeZone = TimeZone(identifier: "UTC")
        self.timestampFormatter = formatter
    }

    /// 현재 파일 크기(바이트). 파일이 없으면 nil.
    public func currentFileSize() -> Int? {
        guard let attributes = try? fileManager.attributesOfItem(atPath: fileURL.path),
              let size = attributes[.size] as? NSNumber
        else { return nil }
        return size.intValue
    }

    /// 한 줄을 append한다. 성공 여부를 반환한다.
    /// 파일 크기가 한도 이상(≥)이면 기존 파일을 지운 뒤 새 파일로 시작한다.
    @discardableResult
    public func append(level: String, message: String, date: Date = Date()) -> Bool {
        do {
            try fileManager.createDirectory(
                at: fileURL.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            if let size = currentFileSize(), size >= maxFileSizeBytes {
                try? fileManager.removeItem(at: fileURL)
            }

            let line = "\(timestampFormatter.string(from: date)) [\(level)] \(message)\n"
            guard let data = line.data(using: .utf8) else { return false }

            if fileManager.fileExists(atPath: fileURL.path) {
                let handle = try FileHandle(forWritingTo: fileURL)
                defer { try? handle.close() }
                try handle.seekToEnd()
                try handle.write(contentsOf: data)
            } else {
                try data.write(to: fileURL, options: .atomic)
            }
            return true
        } catch {
            // 진단 로그 실패는 앱 동작에 영향을 주지 않는다.
            return false
        }
    }
}
