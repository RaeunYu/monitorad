import Foundation

/// 배터리(비조작) 지표의 식별자 규칙.
///
/// ADR-0002에 따라 배터리는 ``AdjustableMetric``에 얹지 않고 이 별도 표시 계층을 쓴다.
/// 식별자는 DeviceAddress 기반으로 영속화되어 연결이 끊겨도 선택이 유지되고, 재연결 시 복원된다.
public enum BatteryMetricID {
    /// 배터리 지표 식별자 prefix.
    public static let prefix = "battery:"

    /// DeviceAddress로 배터리 지표 식별자를 만든다(예: `battery:04-69-f8-d4-2e-8a`).
    public static func id(deviceID: String) -> String {
        prefix + deviceID
    }

    /// 배터리 지표 식별자에서 DeviceAddress를 꺼낸다.
    /// 형식이 `battery:` + 유효한 DeviceAddress가 아니면 nil(설정 오염 ID 방어).
    public static func deviceID(from metricID: String) -> String? {
        guard metricID.hasPrefix(prefix) else { return nil }
        let deviceID = String(metricID.dropFirst(prefix.count))
        return isValidDeviceAddress(deviceID) ? deviceID : nil
    }

    /// 배터리 지표 식별자인지. `battery:` + 유효한 DeviceAddress만 인정한다.
    public static func isBatteryMetric(_ metricID: String) -> Bool {
        deviceID(from: metricID) != nil
    }

    /// IOKit DeviceAddress 형식(`04-69-f8-d4-2e-8a`처럼 hex 2자리 6쌍, '-' 구분)인지.
    public static func isValidDeviceAddress(_ deviceID: String) -> Bool {
        let parts = deviceID.split(separator: "-", omittingEmptySubsequences: false)
        guard parts.count == 6 else { return false }
        return parts.allSatisfy { part in
            part.count == 2 && part.allSatisfy(\.isHexDigit)
        }
    }
}

/// 배터리 지표의 표시 가능 여부.
public enum BatteryAvailability: Equatable {
    /// 연결됐고 잔량을 읽을 수 있다.
    case available
    /// 표시할 수 없음과 사유(미연결·잔량 읽기 실패 등).
    case unavailable(reason: String)

    public var isAvailable: Bool {
        self == .available
    }

    public var unavailableReason: String? {
        guard case let .unavailable(reason) = self else { return nil }
        return reason
    }
}

/// 블루투스 기기 배터리 잔량의 read-only 표시 모델(ADR-0002).
///
/// 조작 지표(``AdjustableMetric``)와 분리되어 메뉴바 인디케이터·팝오버에만 쓰인다.
/// legacy 볼륨/밝기 HUD의 지표로는 노출하지 않는다.
public struct BatteryReading: Equatable, Identifiable {
    /// 기기 스냅샷.
    public let device: BluetoothDeviceInfo
    /// 표시 가능 여부와 사유.
    public let availability: BatteryAvailability

    /// 기본 생성자: 연결 상태·잔량 읽기 결과로 가용성을 판정한다.
    public init(device: BluetoothDeviceInfo) {
        self.device = device
        if !device.isConnected {
            self.availability = .unavailable(
                reason: LocalizedStrings.localized(
                    "battery.unavailable.disconnected",
                    fallback: "기기가 연결되지 않았습니다"
                )
            )
        } else if device.batteryPercent == nil {
            self.availability = .unavailable(
                reason: LocalizedStrings.localized(
                    "battery.unavailable.unreadable",
                    fallback: "배터리 값을 읽을 수 없습니다"
                )
            )
        } else {
            self.availability = .available
        }
    }

    /// 가용성을 명시하는 생성자(테스트/향후 확장용).
    public init(device: BluetoothDeviceInfo, availability: BatteryAvailability) {
        self.device = device
        self.availability = availability
    }

    /// 영속 식별자(`battery:<DeviceAddress>`).
    public var metricID: String {
        BatteryMetricID.id(deviceID: device.id)
    }

    public var id: String {
        metricID
    }

    /// 팝오버·접근성에 쓰는 표시명(IOKit Product 그대로).
    public var name: String {
        device.name
    }

    /// 메뉴바 링 안에 그릴 SF Symbol 이름(기기 종류별).
    public var symbolName: String {
        device.kind.symbolName
    }

    /// 잔량 %(0...100). 읽을 수 없으면 nil.
    public var percent: Int? {
        device.batteryPercent
    }

    /// 링 진행률(잔량 % / 100, 0...1).
    public var ringProgress: Double {
        guard let percent else { return 0 }
        return min(max(Double(percent) / 100.0, 0), 1)
    }

    /// 팝오버/접근성 보조 표시용 잔량 텍스트. 없으면 nil.
    public var batteryText: String? {
        guard let percent else { return nil }
        let format = LocalizedStrings.localized("bluetooth.hud.batteryPercent", fallback: "%d%%")
        return String(format: format, percent)
    }

    /// IOKit 스냅샷 목록을 배터리 표시 모델로 변환한다(연결된 기기 순서 유지).
    public static func readings(from devices: [BluetoothDeviceInfo]) -> [BatteryReading] {
        devices.map(BatteryReading.init(device:))
    }
}
