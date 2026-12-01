import os

/// replacement 모드 진단 로그.
///
/// Console.app 또는 터미널에서 확인한다:
/// `log stream --subsystem com.raeunyu.monitorad --category replacement`
enum ReplacementLog {
    private static let logger = Logger(subsystem: "com.raeunyu.monitorad", category: "replacement")

    static func info(_ message: String) {
        logger.info("\(message, privacy: .public)")
    }

    static func notice(_ message: String) {
        logger.notice("\(message, privacy: .public)")
    }

    static func error(_ message: String) {
        logger.error("\(message, privacy: .public)")
    }

    static func debug(_ message: String) {
        logger.debug("\(message, privacy: .public)")
    }
}
