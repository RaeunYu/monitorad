import Foundation

/// 블루투스 연결/해제 이벤트에서 "새 연결"만 HUD 표시 대상으로 승격하는 순수 리듀서.
///
/// 시작 시 이미 연결된 기기는 baseline으로 등록해 HUD를 띄우지 않고, 이후에 새로 나타난
/// 기기 연결만 이벤트로 반환한다. 같은 기기의 중복 알림은 nil(무시)이다.
public struct BluetoothDeviceEventReducer {
    private var knownDeviceIDs: Set<String>

    public init(seedDevices: [BluetoothDeviceInfo] = []) {
        self.knownDeviceIDs = Set(seedDevices.map(\.id))
    }

    /// 시작 시점의 연결 기기를 baseline으로 등록한다(HUD 없음).
    public mutating func seedBaseline(_ devices: [BluetoothDeviceInfo]) {
        knownDeviceIDs.formUnion(devices.map(\.id))
    }

    /// 새 연결 이벤트. 이미 알던 기기(중복 알림)면 nil.
    public mutating func connected(_ device: BluetoothDeviceInfo) -> BluetoothDeviceInfo? {
        guard !knownDeviceIDs.contains(device.id) else { return nil }
        knownDeviceIDs.insert(device.id)
        return device
    }

    /// 해제 이벤트. 이후 같은 기기가 다시 연결되면 새 연결로 취급한다.
    public mutating func disconnected(_ deviceID: String) {
        knownDeviceIDs.remove(deviceID)
    }

    /// 현재 baseline으로 알고 있는 기기 식별자(테스트/진단용).
    public var knownIDs: Set<String> {
        knownDeviceIDs
    }
}
