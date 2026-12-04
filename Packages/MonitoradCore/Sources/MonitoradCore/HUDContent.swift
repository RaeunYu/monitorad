import Foundation

/// 기기 HUD 카드의 연결 상태.
public enum DeviceConnectionState: Equatable {
    case connected
    case disconnected
}

/// legacy HUD 카드에 표시할 내용.
public enum HUDContent: Equatable {
    /// 지표 값(볼륨/밝기). 기존 HUD와 같은 글리프·16블록 미터를 쓴다.
    case metric(metricID: String, value: Double, isMuted: Bool)
    /// 블루투스 기기 연결. 기기 아이콘·이름·배터리를 표시한다.
    case deviceConnection(BluetoothDeviceInfo)
    /// 블루투스 기기 연결 해제. 아이콘·이름·"연결 해제됨" 상태만 표시한다(배터리·미터 숨김).
    case deviceDisconnection(BluetoothDeviceInfo)

    /// 16블록 미터에 채울 값(0...1). 기기 배터리가 없거나 연결 해제면 nil(미터 숨김).
    public var meterValue: Double? {
        switch self {
        case let .metric(_, value, _):
            return min(max(value, 0), 1)
        case let .deviceConnection(device):
            return device.batteryValue
        case .deviceDisconnection:
            return nil
        }
    }

    /// 기기 HUD일 때의 기기 정보.
    public var deviceInfo: BluetoothDeviceInfo? {
        switch self {
        case let .deviceConnection(device), let .deviceDisconnection(device):
            return device
        case .metric:
            return nil
        }
    }
}

/// 기기 HUD의 표시 모델(연결 상태·아이콘·이름·배터리 %/상태 텍스트).
public struct DeviceHUDPresentation: Equatable {
    public let deviceID: String
    public let name: String
    public let kind: BluetoothDeviceKind
    /// SF Symbol 이름(종류별).
    public let symbolName: String
    public let connectionState: DeviceConnectionState
    public let batteryPercent: Int?
    /// 배터리 % 텍스트. 연결 해제 시 nil(해제 시점 값은 stale).
    public let batteryText: String?
    /// 연결 해제 상태 텍스트("연결 해제됨"). 연결 중이면 nil.
    public let statusText: String?

    public init(device: BluetoothDeviceInfo, connectionState: DeviceConnectionState = .connected) {
        self.deviceID = device.id
        self.name = device.name
        self.kind = device.kind
        self.symbolName = device.kind.symbolName
        self.connectionState = connectionState
        self.batteryPercent = device.batteryPercent

        if connectionState == .connected, let percent = device.batteryPercent {
            let format = LocalizedStrings.localized("bluetooth.hud.batteryPercent", fallback: "%d%%")
            self.batteryText = String(format: format, percent)
        } else {
            self.batteryText = nil
        }

        if connectionState == .disconnected {
            self.statusText = LocalizedStrings.localized("bluetooth.hud.disconnected", fallback: "연결 해제됨")
        } else {
            self.statusText = nil
        }
    }

    /// 배터리 %와 16블록 미터를 표시할지(연결 중 + 배터리 읽기 성공일 때만).
    public var showsBattery: Bool {
        connectionState == .connected && batteryText != nil
    }
}
