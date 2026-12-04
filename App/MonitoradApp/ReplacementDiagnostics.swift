import Foundation
import MonitoradCore
import os

/// replacement 모드 진단 로그.
///
/// os_log와 파일(`~/Library/Logs/Monitorad/replacement.log`)에 동시에 기록한다.
/// 파일이 512KB를 넘으면 기존 내용을 지우고 새로 시작한다(truncate).
/// 로그 확인:
/// - `log stream --predicate 'subsystem == "com.raeunyu.monitorad"' --level debug`
/// - `tail -f ~/Library/Logs/Monitorad/replacement.log`
enum ReplacementDiagnostics {
    /// 파일 로그 최대 크기(바이트). 초과 시 truncate.
    static let maxFileSizeBytes = 512 * 1024

    private static let logger = Logger(subsystem: "com.raeunyu.monitorad", category: "replacement")
    private static let ioQueue = DispatchQueue(label: "com.raeunyu.monitorad.replacement-diagnostics")
    private static let fileLogger = ReplacementLogFile(fileURL: logFileURL)

    /// 파일 로그 경로. `~/Library/Logs/Monitorad/replacement.log`.
    static var logFileURL: URL {
        let library = FileManager.default.urls(for: .libraryDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library", isDirectory: true)
        return library
            .appendingPathComponent("Logs", isDirectory: true)
            .appendingPathComponent("Monitorad", isDirectory: true)
            .appendingPathComponent("replacement.log")
    }

    static func info(_ message: String) {
        logger.info("\(message, privacy: .public)")
        write(level: "INFO", message: message)
    }

    static func notice(_ message: String) {
        logger.notice("\(message, privacy: .public)")
        write(level: "NOTICE", message: message)
    }

    static func error(_ message: String) {
        logger.error("\(message, privacy: .public)")
        write(level: "ERROR", message: message)
    }

    static func debug(_ message: String) {
        logger.debug("\(message, privacy: .public)")
        write(level: "DEBUG", message: message)
    }

    // MARK: - 파일 기록

    private static func write(level: String, message: String) {
        ioQueue.async {
            // 파일 쓰기는 Core의 ReplacementLogFile이 담당한다(512KB 초과 시 truncate).
            fileLogger.append(level: level, message: message)
        }
    }
}
