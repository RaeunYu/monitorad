import Foundation

/// 블루투스 연결/해제 이벤트에서 "새 연결"만 HUD 표시 대상으로 승격하는 순수 리듀서.
///
/// 시작 시 이미 연결된 기기는 baseline으로 등록해 HUD를 띄우지 않고, 이후에 새로 나타난
/// 기기 연결만 이벤트로 반환한다. 같은 기기의 중복 알림은 nil(무시)이다.
public struct BluetoothDeviceEventReducer {
    /// 알려진 기기(연결됨/알림을 받은) id → info. reconcile 시 해제 콜백에 info를 넘기기 위해 유지한다.
    private var knownDevices: [String: BluetoothDeviceInfo]

    public init(seedDevices: [BluetoothDeviceInfo] = []) {
        // 같은 DeviceAddress가 중복으로 들어와도 크래시하지 않도록 id 기준으로 dedupe한다.
        self.knownDevices = [:]
        for device in seedDevices {
            knownDevices[device.id] = device
        }
    }

    /// 시작 시점의 연결 기기를 baseline으로 등록한다(HUD 없음).
    public mutating func seedBaseline(_ devices: [BluetoothDeviceInfo]) {
        for device in devices {
            knownDevices[device.id] = device
        }
    }

    /// 새 연결 이벤트. 이미 알던 기기(중복 알림)면 nil.
    public mutating func connected(_ device: BluetoothDeviceInfo) -> BluetoothDeviceInfo? {
        guard knownDevices[device.id] == nil else { return nil }
        knownDevices[device.id] = device
        return device
    }

    /// 해제 이벤트. 이후 같은 기기가 다시 연결되면 새 연결로 취급한다.
    @discardableResult
    public mutating func disconnected(_ deviceID: String) -> BluetoothDeviceInfo? {
        knownDevices.removeValue(forKey: deviceID)
    }

    /// 현재 레지스트리 스냅샷과 known 기기를 맞춘다.
    ///
    /// terminated 서비스의 속성 read가 실패해도, 현재 BT HID 서비스 ID 스냅샷에서 사라진 ID를
    /// 해제로 판정할 수 있다. 사라진 기기 info를 id 순으로 반환한다.
    @discardableResult
    public mutating func reconcile(currentDeviceIDs: Set<String>) -> [BluetoothDeviceInfo] {
        let removedIDs = Set(knownDevices.keys).subtracting(currentDeviceIDs)
        let removed = removedIDs.compactMap { knownDevices[$0] }.sorted { $0.id < $1.id }
        for id in removedIDs {
            knownDevices.removeValue(forKey: id)
        }
        return removed
    }

    /// 현재 baseline으로 알고 있는 기기 식별자(테스트/진단용).
    public var knownIDs: Set<String> {
        Set(knownDevices.keys)
    }

    /// 현재 known 기기 스냅샷(진단/재사용용, id 순).
    public var knownDevicesSnapshot: [BluetoothDeviceInfo] {
        knownDevices.values.sorted { $0.id < $1.id }
    }
}
