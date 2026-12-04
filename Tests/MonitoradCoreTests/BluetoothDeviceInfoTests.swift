import MonitoradCore
import XCTest

/// 블루투스 기기 속성 파싱·종류 매핑·배터리 clamp.
final class BluetoothDeviceInfoTests: XCTestCase {
    private func keyboardProperties(overrides: [String: Any] = [:]) -> [String: Any] {
        var properties: [String: Any] = [
            "Product": "R's Magic Keyboard 2",
            "Transport": "Bluetooth",
            "HasBattery": true,
            "BatteryPercent": 63,
            "DeviceAddress": "04-69-f8-d4-2e-8a",
            "ProductID": 0x0267,
            "VendorID": 0x004C,
            "PrimaryUsage": 11,
        ]
        for (key, value) in overrides { properties[key] = value }
        return properties
    }

    func testParsesAppleBluetoothKeyboard() {
        let device = BluetoothDevicePropertyParser.info(from: keyboardProperties())

        XCTAssertEqual(device?.id, "04-69-f8-d4-2e-8a")
        XCTAssertEqual(device?.name, "R's Magic Keyboard 2")
        XCTAssertEqual(device?.kind, .keyboard)
        XCTAssertEqual(device?.batteryPercent, 63)
        XCTAssertEqual(device?.isConnected, true)
        XCTAssertEqual(device?.batteryValue ?? 0, 0.63, accuracy: 0.0001)
    }

    func testExcludesNonBluetoothAndBatteryLessServices() {
        // 내장 SPI 키보드/트랙패드.
        XCTAssertNil(BluetoothDevicePropertyParser.info(from: keyboardProperties(overrides: [
            "Transport": "SPI",
            "HasBattery": NSNull(),
            "BatteryPercent": NSNull(),
        ])))
        // HasBattery 없음/거짓.
        XCTAssertNil(BluetoothDevicePropertyParser.info(from: keyboardProperties(overrides: ["HasBattery": false])))
        var noBatteryKey = keyboardProperties()
        noBatteryKey.removeValue(forKey: "HasBattery")
        XCTAssertNil(BluetoothDevicePropertyParser.info(from: noBatteryKey))
    }

    func testBatteryIsClampedAndMissingBatteryIsNil() {
        XCTAssertEqual(
            BluetoothDevicePropertyParser.info(from: keyboardProperties(overrides: ["BatteryPercent": 130]))?.batteryPercent,
            100
        )
        XCTAssertEqual(
            BluetoothDevicePropertyParser.info(from: keyboardProperties(overrides: ["BatteryPercent": -5]))?.batteryPercent,
            0
        )
        // 숫자가 아니면 읽지 않는다(크래시 금지).
        XCTAssertNil(
            BluetoothDevicePropertyParser.info(from: keyboardProperties(overrides: ["BatteryPercent": "unknown"]))?.batteryPercent
        )
    }

    func testMissingProductFallsBackToLocalizedDeviceName() {
        let device = BluetoothDevicePropertyParser.info(from: keyboardProperties(overrides: ["Product": " "]))

        XCTAssertEqual(device?.name, "블루투스 기기")
    }

    func testMissingDeviceAddressUsesStableFallbackID() {
        var properties = keyboardProperties()
        properties.removeValue(forKey: "DeviceAddress")

        let device = BluetoothDevicePropertyParser.info(from: properties)

        XCTAssertEqual(device?.id, "76-615-R's Magic Keyboard 2")
    }

    func testKindResolutionByAppleProductID() {
        XCTAssertEqual(
            BluetoothDeviceKindResolver.resolve(vendorID: 0x004C, productID: 0x0267, name: "unknown"),
            .keyboard
        )
        XCTAssertEqual(
            BluetoothDeviceKindResolver.resolve(vendorID: 0x004C, productID: 0x0265, name: "unknown"),
            .trackpad
        )
        XCTAssertEqual(
            BluetoothDeviceKindResolver.resolve(vendorID: 0x004C, productID: 0x0269, name: "unknown"),
            .mouse
        )
    }

    func testKindResolutionFallsBackToNameKeywords() {
        XCTAssertEqual(
            BluetoothDeviceKindResolver.resolve(vendorID: 0x004C, productID: 0x9999, name: "Magic Mouse"),
            .mouse
        )
        XCTAssertEqual(
            BluetoothDeviceKindResolver.resolve(vendorID: 0x1234, productID: 1, name: "Bluetooth Keyboard"),
            .keyboard
        )
        XCTAssertEqual(
            BluetoothDeviceKindResolver.resolve(vendorID: nil, productID: nil, name: "Trackpad"),
            .trackpad
        )
        XCTAssertEqual(
            BluetoothDeviceKindResolver.resolve(vendorID: 0x1234, productID: 2, name: "Gamepad"),
            .other
        )
    }

    func testKindSymbolNames() {
        XCTAssertEqual(BluetoothDeviceKind.keyboard.symbolName, "keyboard")
        XCTAssertEqual(BluetoothDeviceKind.mouse.symbolName, "computermouse")
        XCTAssertEqual(BluetoothDeviceKind.trackpad.symbolName, "rectangle.and.hand.point.up.left")
        XCTAssertEqual(BluetoothDeviceKind.other.symbolName, "dot.radiowaves.left.and.right")
    }

    func testParsesMultipleServicesAndSkipsIneligible() {
        let devices = BluetoothDevicePropertyParser.infos(from: [
            keyboardProperties(),
            ["Product": "Apple Internal Keyboard / Trackpad", "Transport": "SPI", "ProductID": 835],
            keyboardProperties(overrides: [
                "Product": "왈랭's Mouse",
                "ProductID": 0x0269,
                "BatteryPercent": 89,
                "DeviceAddress": "94-f6-d6-bf-07-ad",
            ]),
        ])

        XCTAssertEqual(devices.count, 2)
        XCTAssertEqual(devices.last?.kind, .mouse)
        XCTAssertEqual(devices.last?.batteryPercent, 89)
    }
}

/// 기기 연결 HUD 표시 모델과 새 연결 이벤트 리듀서.
final class BluetoothDeviceHUDPresentationTests: XCTestCase {
    private func device(
        kind: BluetoothDeviceKind = .keyboard,
        batteryPercent: Int? = 63
    ) -> BluetoothDeviceInfo {
        BluetoothDeviceInfo(
            id: "04-69-f8-d4-2e-8a",
            name: "R's Magic Keyboard 2",
            kind: kind,
            batteryPercent: batteryPercent,
            isConnected: true
        )
    }

    func testDevicePresentationUsesKindSymbolAndBatteryText() {
        let presentation = DeviceHUDPresentation(device: device())

        XCTAssertEqual(presentation.name, "R's Magic Keyboard 2")
        XCTAssertEqual(presentation.symbolName, "keyboard")
        XCTAssertEqual(presentation.batteryPercent, 63)
        XCTAssertEqual(presentation.batteryText, "63%")
    }

    func testDevicePresentationOmitsBatteryWhenUnavailable() {
        let presentation = DeviceHUDPresentation(device: device(batteryPercent: nil))

        XCTAssertNil(presentation.batteryPercent)
        XCTAssertNil(presentation.batteryText)
    }

    func testDisconnectedPresentationShowsStatusAndHidesBattery() {
        let presentation = DeviceHUDPresentation(device: device(), connectionState: .disconnected)

        XCTAssertEqual(presentation.connectionState, .disconnected)
        // 해제 시점 배터리 값은 stale이므로 % 텍스트·미터를 표시하지 않는다.
        XCTAssertNil(presentation.batteryText)
        XCTAssertFalse(presentation.showsBattery)
        // 상태 텍스트는 로컬라이즈 키 기반(ko 폴백)으로 "연결 해제됨".
        XCTAssertEqual(presentation.statusText, "연결 해제됨")
        // 아이콘 종류는 연결 때와 동일하다.
        XCTAssertEqual(presentation.symbolName, "keyboard")
    }

    func testConnectedPresentationHasNoStatusText() {
        let presentation = DeviceHUDPresentation(device: device(), connectionState: .connected)

        XCTAssertEqual(presentation.connectionState, .connected)
        XCTAssertNil(presentation.statusText)
        XCTAssertTrue(presentation.showsBattery)
        XCTAssertEqual(presentation.batteryText, "63%")
    }

    func testDisconnectedPresentationWithoutBatteryStillShowsStatus() {
        let presentation = DeviceHUDPresentation(device: device(batteryPercent: nil), connectionState: .disconnected)

        XCTAssertNil(presentation.batteryText)
        XCTAssertNotNil(presentation.statusText)
        XCTAssertFalse(presentation.showsBattery)
    }

    func testHUDContentMeterValues() {
        XCTAssertEqual(HUDContent.metric(metricID: MetricID.volume, value: 1.7, isMuted: false).meterValue, 1.0)
        XCTAssertEqual(HUDContent.deviceConnection(device(batteryPercent: 50)).meterValue ?? -1, 0.5, accuracy: 0.0001)
        XCTAssertNil(HUDContent.deviceConnection(device(batteryPercent: nil)).meterValue)
        // 연결 해제는 배터리·미터를 표시하지 않는다.
        XCTAssertNil(HUDContent.deviceDisconnection(device()).meterValue)
        XCTAssertEqual(HUDContent.deviceDisconnection(device()).deviceInfo?.id, "04-69-f8-d4-2e-8a")
        XCTAssertNil(HUDContent.metric(metricID: MetricID.volume, value: 0.5, isMuted: false).deviceInfo)
    }

    func testReducerSeedDeduplicatesByDeviceID() {
        var reducer = BluetoothDeviceEventReducer(seedDevices: [device(), device()])

        XCTAssertEqual(reducer.knownIDs, ["04-69-f8-d4-2e-8a"])
        XCTAssertNil(reducer.connected(device()))
    }

    func testReconcileRemovesDisappearedDeviceAndAllowsReconnect() {
        // terminated 서비스 속성 read가 실패한 상황을 흉내낸다: 현재 스냅샷에 기기가 없음.
        var reducer = BluetoothDeviceEventReducer(seedDevices: [device()])
        let removed = reducer.reconcile(currentDeviceIDs: [])

        XCTAssertEqual(removed.map(\.id), ["04-69-f8-d4-2e-8a"])
        XCTAssertTrue(reducer.knownIDs.isEmpty)
        // 해제로 판정됐으므로 같은 기기 재연결은 새 연결 이벤트로 표시된다.
        XCTAssertEqual(reducer.connected(device())?.id, "04-69-f8-d4-2e-8a")
    }

    func testReconcileKeepsStillConnectedDevices() {
        let mouse = BluetoothDeviceInfo(
            id: "94-f6-d6-bf-07-ad",
            name: "왈랭's Mouse",
            kind: .mouse,
            batteryPercent: 89,
            isConnected: true
        )
        var reducer = BluetoothDeviceEventReducer(seedDevices: [device(), mouse])

        let removed = reducer.reconcile(currentDeviceIDs: [device().id, mouse.id])

        XCTAssertTrue(removed.isEmpty)
        XCTAssertEqual(reducer.knownIDs, [device().id, mouse.id])
        XCTAssertNil(reducer.connected(device()))
    }

    func testReconcileReturnsOnlyDisappearedDevices() {
        let mouse = BluetoothDeviceInfo(
            id: "94-f6-d6-bf-07-ad",
            name: "왈랭's Mouse",
            kind: .mouse,
            batteryPercent: 89,
            isConnected: true
        )
        var reducer = BluetoothDeviceEventReducer(seedDevices: [device(), mouse])

        let removed = reducer.reconcile(currentDeviceIDs: [device().id])

        XCTAssertEqual(removed.map(\.id), [mouse.id])
        XCTAssertEqual(reducer.knownIDs, [device().id])
        XCTAssertEqual(reducer.connected(mouse)?.id, mouse.id)
    }

    func testReducerEmitsOnlyNewConnections() {
        var reducer = BluetoothDeviceEventReducer(seedDevices: [device()])
        XCTAssertEqual(reducer.knownIDs, ["04-69-f8-d4-2e-8a"])

        // baseline 기기의 중복 알림은 무시.
        XCTAssertNil(reducer.connected(device()))

        let mouse = BluetoothDeviceInfo(
            id: "94-f6-d6-bf-07-ad",
            name: "왈랭's Mouse",
            kind: .mouse,
            batteryPercent: 89,
            isConnected: true
        )
        XCTAssertEqual(reducer.connected(mouse)?.id, "94-f6-d6-bf-07-ad")
        // 같은 기기 재알림도 무시.
        XCTAssertNil(reducer.connected(mouse))

        // 해제 후 재연결은 새 연결로 표시한다.
        reducer.disconnected(mouse.id)
        XCTAssertEqual(reducer.connected(mouse)?.id, "94-f6-d6-bf-07-ad")
    }
}
