import Foundation
import MonitoradCore

/// `--debug-bluetooth-dump` 실행 인자가 있을 때만 배터리/팝오버 진단을
/// `/tmp/monitorad-bt-dump.log`에 기록한다(릴리스 기본 비활성).
enum BluetoothDebugDump {
    static let isEnabled = ProcessInfo.processInfo.arguments.contains("--debug-bluetooth-dump")
    static let fileURL = URL(fileURLWithPath: "/tmp/monitorad-bt-dump.log")

    private static let formatter: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter
    }()
    private static var didStart = false

    static func log(_ message: String) {
        guard isEnabled else { return }
        let line = "\(formatter.string(from: Date())) \(message)\n"
        if !didStart {
            didStart = true
            try? line.write(to: fileURL, atomically: true, encoding: .utf8)
            return
        }
        if let handle = try? FileHandle(forWritingTo: fileURL) {
            defer { try? handle.close() }
            try? handle.seekToEnd()
            try? handle.write(contentsOf: Data(line.utf8))
        } else {
            try? line.write(to: fileURL, atomically: true, encoding: .utf8)
        }
    }

    static func logDevices(_ devices: [BluetoothDeviceInfo], label: String) {
        guard isEnabled else { return }
        let description = devices
            .map { "\($0.id)/\($0.name)/connected=\($0.isConnected)/battery=\($0.batteryPercent.map(String.init) ?? "nil")" }
            .joined(separator: " | ")
        log("\(label): devices(\(devices.count)) [\(description)]")
    }

    static func logReadings(_ readings: [BatteryReading], label: String) {
        guard isEnabled else { return }
        let description = readings
            .map { "\($0.metricID)/\($0.name)/available=\($0.availability.isAvailable)/reason=\($0.availability.unavailableReason ?? "-")" }
            .joined(separator: " | ")
        log("\(label): readings(\(readings.count)) [\(description)]")
    }

    static func logRows(_ rows: [MetricRowDescriptor], label: String) {
        guard isEnabled else { return }
        let description = rows
            .map { "\($0.id)/\($0.displayName)/selected=\($0.isSelected)/unavailable=\($0.unavailableReason ?? "-")/disabled=\($0.selectionDisabledReason ?? "-")" }
            .joined(separator: " | ")
        log("\(label): rows(\(rows.count)) [\(description)]")
    }
}
