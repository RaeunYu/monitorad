import Foundation
import IOKit
import MonitoradCore
import os

/// Apple HID 블루투스 기기 연결을 IOKit 레지스트리 알림으로 감지하는 어댑터.
///
/// 공개 IOKit API만 사용하며 별도 권한이 필요 없다.
/// - 시작 시 이미 연결된 기기는 baseline으로 등록하고 HUD를 띄우지 않는다.
/// - 이후 새로 추가된 `AppleDeviceManagementHIDEventService` 중 Transport=Bluetooth + HasBattery
///   기기만 `onDeviceConnected`로 전달한다.
/// - terminated 알림은 알려진 목록에서 제거하고 `onDeviceDisconnected`로 전달한다(해제 HUD는 1차 보류).
/// - 슬립/웨이크 후에는 ``restart()``로 재구독한다(baseline 재등록).
final class BluetoothDeviceMonitor {
    typealias DeviceHandler = (BluetoothDeviceInfo) -> Void

    private static let logger = Logger(subsystem: "com.raeunyu.monitorad", category: "bluetooth")
    private static let serviceClass = BluetoothDevicePropertyParser.deviceManagementHIDEventServiceClass

    private let onDeviceConnected: DeviceHandler
    private let onDeviceDisconnected: DeviceHandler

    private var notificationPort: IONotificationPortRef?
    private var addedIterator: io_iterator_t = 0
    private var removedIterator: io_iterator_t = 0
    private var reducer = BluetoothDeviceEventReducer()
    private var started = false

    init(
        onDeviceConnected: @escaping DeviceHandler,
        onDeviceDisconnected: @escaping DeviceHandler
    ) {
        self.onDeviceConnected = onDeviceConnected
        self.onDeviceDisconnected = onDeviceDisconnected
    }

    deinit {
        stop()
    }

    /// 현재 구독 중인지(진단/테스트용).
    var isRunning: Bool {
        started
    }

    /// IOKit 매칭 알림을 구독하고, 기존 연결 기기를 baseline으로 등록한다.
    func start() {
        guard !started else { return }
        reducer = BluetoothDeviceEventReducer()

        guard let port = IONotificationPortCreate(kIOMainPortDefault) else {
            Self.logger.error("블루투스 기기 모니터: IONotificationPortCreate 실패")
            return
        }
        notificationPort = port
        IONotificationPortSetDispatchQueue(port, DispatchQueue.main)
        let refcon = Unmanaged.passUnretained(self).toOpaque()

        guard let addedMatching = IOServiceMatching(Self.serviceClass) else {
            Self.logger.error("블루투스 기기 모니터: IOServiceMatching 실패")
            stop()
            return
        }
        guard IOServiceAddMatchingNotification(
            port,
            kIOFirstMatchNotification,
            addedMatching,
            Self.addedCallback,
            refcon,
            &addedIterator
        ) == KERN_SUCCESS else {
            Self.logger.error("블루투스 기기 모니터: first match 알림 등록 실패")
            stop()
            return
        }

        guard let removedMatching = IOServiceMatching(Self.serviceClass) else {
            Self.logger.error("블루투스 기기 모니터: IOServiceMatching(terminated) 실패")
            stop()
            return
        }
        guard IOServiceAddMatchingNotification(
            port,
            kIOTerminatedNotification,
            removedMatching,
            Self.removedCallback,
            refcon,
            &removedIterator
        ) == KERN_SUCCESS else {
            Self.logger.error("블루투스 기기 모니터: terminated 알림 등록 실패")
            stop()
            return
        }

        started = true
        // 등록 직후 iterator를 비우며 기존 연결을 baseline으로 등록한다(HUD 없음).
        drainAdded(addedIterator, emitEvents: false)
        drainRemoved(removedIterator, emitEvents: false)
        Self.logger.info("블루투스 기기 모니터 시작(baseline=\(self.reducer.knownIDs.count)대)")
    }

    /// 구독을 해제하고 알림 포트/iterator를 정리한다.
    func stop() {
        started = false
        if let notificationPort {
            IONotificationPortDestroy(notificationPort)
        }
        notificationPort = nil
        if addedIterator != 0 {
            IOObjectRelease(addedIterator)
            addedIterator = 0
        }
        if removedIterator != 0 {
            IOObjectRelease(removedIterator)
            removedIterator = 0
        }
        reducer = BluetoothDeviceEventReducer()
    }

    /// 슬립/웨이크 후 재구독. 기존 연결은 baseline으로 다시 등록되어 HUD가 뜨지 않는다.
    func restart() {
        stop()
        start()
    }

    // MARK: - IOKit 알림 콜백

    private static let addedCallback: IOServiceMatchingCallback = { refcon, iterator in
        guard let refcon else { return }
        Unmanaged<BluetoothDeviceMonitor>.fromOpaque(refcon)
            .takeUnretainedValue()
            .drainAdded(iterator, emitEvents: true)
    }

    private static let removedCallback: IOServiceMatchingCallback = { refcon, iterator in
        guard let refcon else { return }
        Unmanaged<BluetoothDeviceMonitor>.fromOpaque(refcon)
            .takeUnretainedValue()
            .drainRemoved(iterator, emitEvents: true)
    }

    /// first match iterator를 비운다. `emitEvents`가 false면 baseline 등록만 한다(시작 시).
    private func drainAdded(_ iterator: io_iterator_t, emitEvents: Bool) {
        var service = IOIteratorNext(iterator)
        while service != 0 {
            defer {
                IOObjectRelease(service)
                service = IOIteratorNext(iterator)
            }
            guard let properties = Self.readProperties(service),
                  let device = BluetoothDevicePropertyParser.info(from: properties)
            else { continue }

            if emitEvents {
                guard let newDevice = reducer.connected(device) else { continue }
                let batteryDescription = newDevice.batteryPercent.map(String.init) ?? "nil"
                Self.logger.info(
                    "블루투스 기기 연결 감지 kind=\(newDevice.kind.rawValue, privacy: .public) battery=\(batteryDescription, privacy: .public)"
                )
                onDeviceConnected(newDevice)
            } else {
                reducer.seedBaseline([device])
            }
        }
    }

    /// terminated 알림을 비운 뒤 현재 레지스트리 스냅샷과 known 기기를 reconcile한다.
    ///
    /// 종료된 서비스의 속성은 read에 실패할 수 있어, ID 스냅샷에서 사라진 기기를 해제로 판정한다.
    /// 이렇게 하면 known이 남아 재연결이 중복으로 무시되는 문제를 막는다.
    private func drainRemoved(_ iterator: io_iterator_t, emitEvents: Bool) {
        var service = IOIteratorNext(iterator)
        while service != 0 {
            IOObjectRelease(service)
            service = IOIteratorNext(iterator)
        }
        guard emitEvents else { return }
        reconcileKnownDevices()
    }

    /// 현재 레지스트리에서 BT HID 기기를 다시 읽어 사라진 기기를 해제 처리한다.
    private func reconcileKnownDevices() {
        let currentIDs = Set(currentBluetoothDeviceIDs())
        let removedDevices = reducer.reconcile(currentDeviceIDs: currentIDs)
        for device in removedDevices {
            Self.logger.info("블루투스 기기 해제 감지(reconcile) id=\(device.id, privacy: .public) (해제 HUD 1차 보류)")
            onDeviceDisconnected(device)
        }
    }

    /// 현재 연결된 BT HID 기기 ID 스냅샷.
    /// terminated 서비스 속성 read 실패와 무관하게 ID만 수집한다(필터는 파서가 담당).
    private func currentBluetoothDeviceIDs() -> [String] {
        guard let matching = IOServiceMatching(Self.serviceClass) else { return [] }
        var iterator: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, matching, &iterator) == KERN_SUCCESS else {
            return []
        }
        defer { IOObjectRelease(iterator) }

        var ids: [String] = []
        var service = IOIteratorNext(iterator)
        while service != 0 {
            defer {
                IOObjectRelease(service)
                service = IOIteratorNext(iterator)
            }
            guard let properties = Self.readProperties(service),
                  let device = BluetoothDevicePropertyParser.info(from: properties)
            else { continue }
            ids.append(device.id)
        }
        return ids
    }

    // MARK: - 속성 읽기

    private static func readProperties(_ service: io_service_t) -> [String: Any]? {
        var properties: Unmanaged<CFMutableDictionary>?
        guard IORegistryEntryCreateCFProperties(
            service,
            &properties,
            kCFAllocatorDefault,
            0
        ) == KERN_SUCCESS,
            let dictionary = properties?.takeRetainedValue() as? [String: Any]
        else { return nil }
        return dictionary
    }

}
