import Foundation

/// legacy HUD 카드에 표시할 내용.
public enum HUDContent: Equatable {
    /// 지표 값(볼륨/밝기). 기존 HUD와 같은 글리프·16블록 미터를 쓴다.
    case metric(metricID: String, value: Double, isMuted: Bool)
    /// 블루투스 기기 연결. 기기 아이콘·이름·배터리를 표시한다.
    case deviceConnection(BluetoothDeviceInfo)

    /// 16블록 미터에 채울 값(0...1). 기기 배터리가 없으면 nil(미터 숨김).
    public var meterValue: Double? {
        switch self {
        case let .metric(_, value, _):
            return min(max(value, 0), 1)
        case let .deviceConnection(device):
            return device.batteryValue
        }
    }
}

/// 기기 연결 HUD의 표시 모델(아이콘·이름·배터리 %).
public struct DeviceHUDPresentation: Equatable {
    public let deviceID: String
    public let name: String
    public let kind: BluetoothDeviceKind
    /// SF Symbol 이름(종류별).
    public let symbolName: String
    public let batteryPercent: Int?
    /// 배터리 % 텍스트(없으면 nil → 표시 생략).
    public let batteryText: String?

    public init(device: BluetoothDeviceInfo) {
        self.deviceID = device.id
        self.name = device.name
        self.kind = device.kind
        self.symbolName = device.kind.symbolName
        self.batteryPercent = device.batteryPercent
        if let percent = device.batteryPercent {
            let format = LocalizedStrings.localized("bluetooth.hud.batteryPercent", fallback: "%d%%")
            self.batteryText = String(format: format, percent)
        } else {
            self.batteryText = nil
        }
    }
}
