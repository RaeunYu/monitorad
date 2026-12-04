import MonitoradCore
import XCTest

/// 배터리 read-only 표시 계층(ADR-0002): 식별자·가용성·링 진행률·선택 규칙·메뉴바 링.
final class BatteryMetricTests: XCTestCase {
    private func device(
        id: String = "04-69-f8-d4-2e-8a",
        name: String = "R's Magic Keyboard 2",
        kind: BluetoothDeviceKind = .keyboard,
        batteryPercent: Int? = 63,
        isConnected: Bool = true
    ) -> BluetoothDeviceInfo {
        BluetoothDeviceInfo(
            id: id,
            name: name,
            kind: kind,
            batteryPercent: batteryPercent,
            isConnected: isConnected
        )
    }

    // MARK: - 식별자

    func testBatteryMetricIDRoundTrip() {
        let metricID = BatteryMetricID.id(deviceID: "04-69-f8-d4-2e-8a")
        XCTAssertEqual(metricID, "battery:04-69-f8-d4-2e-8a")
        XCTAssertEqual(BatteryMetricID.deviceID(from: metricID), "04-69-f8-d4-2e-8a")
        XCTAssertTrue(BatteryMetricID.isBatteryMetric(metricID))
    }

    func testBatteryMetricIDRejectsNonBatteryIDs() {
        XCTAssertNil(BatteryMetricID.deviceID(from: MetricID.volume))
        XCTAssertNil(BatteryMetricID.deviceID(from: "battery:"))
        XCTAssertFalse(BatteryMetricID.isBatteryMetric("display-brightness"))
    }

    func testBatteryMetricIDValidatesDeviceAddressFormat() {
        XCTAssertTrue(BatteryMetricID.isValidDeviceAddress("04-69-f8-d4-2e-8a"))
        XCTAssertTrue(BatteryMetricID.isValidDeviceAddress("AA-BB-CC-DD-EE-01"))
        XCTAssertTrue(BatteryMetricID.isBatteryMetric("battery:04-69-f8-d4-2e-8a"))

        // `battery:` + DeviceAddress 형식이 아니면 오염 ID로 보고 거부한다.
        XCTAssertFalse(BatteryMetricID.isBatteryMetric("battery:garbage"))
        XCTAssertFalse(BatteryMetricID.isBatteryMetric("battery:04-69"))
        XCTAssertFalse(BatteryMetricID.isBatteryMetric("battery:04:69:f8:d4:2e:8a"))
        XCTAssertFalse(BatteryMetricID.isBatteryMetric("battery:04-69-f8-d4-2e-8g"))
        XCTAssertFalse(BatteryMetricID.isBatteryMetric("battery:04-69-f8-d4-2e"))
    }

    // MARK: - BatteryReading

    func testConnectedBatteryReadingShowsPercentAndProgress() {
        let reading = BatteryReading(device: device())

        XCTAssertEqual(reading.availability, .available)
        XCTAssertEqual(reading.percent, 63)
        XCTAssertEqual(reading.ringProgress, 0.63, accuracy: 0.0001)
        XCTAssertEqual(reading.symbolName, "keyboard")
        XCTAssertEqual(reading.name, "R's Magic Keyboard 2")
        XCTAssertEqual(reading.batteryText, "63%")
        XCTAssertEqual(reading.metricID, BatteryMetricID.id(deviceID: "04-69-f8-d4-2e-8a"))
    }

    func testConnectedWithoutBatteryIsUnavailable() {
        let reading = BatteryReading(device: device(batteryPercent: nil))

        XCTAssertFalse(reading.availability.isAvailable)
        XCTAssertEqual(reading.availability.unavailableReason, "배터리 값을 읽을 수 없습니다")
        XCTAssertEqual(reading.ringProgress, 0)
        XCTAssertNil(reading.batteryText)
    }

    func testDisconnectedReadingIsUnavailable() {
        let reading = BatteryReading(device: device(isConnected: false))

        XCTAssertFalse(reading.availability.isAvailable)
        XCTAssertEqual(reading.availability.unavailableReason, "기기가 연결되지 않았습니다")
    }

    func testRingProgressIsClampedToUnitRange() {
        XCTAssertEqual(BatteryReading(device: device(batteryPercent: 130)).ringProgress, 1.0, accuracy: 0.0001)
        XCTAssertEqual(BatteryReading(device: device(batteryPercent: -5)).ringProgress, 0.0, accuracy: 0.0001)
    }

    func testReadingsFromDevicesPreservesOrder() {
        let readings = BatteryReading.readings(from: [
            device(),
            device(id: "94-f6-d6-bf-07-ad", name: "왈랭's Mouse", kind: .mouse, batteryPercent: 89),
        ])

        XCTAssertEqual(readings.map(\.name), ["R's Magic Keyboard 2", "왈랭's Mouse"])
        XCTAssertEqual(readings.map(\.ringProgress), [0.63, 0.89])
        XCTAssertEqual(readings.map(\.symbolName), ["keyboard", "computermouse"])
    }

    // MARK: - 설정 선택 보정(배터리 ID 유지·중복·최대 3개)

    func testNormalizedSelectionKeepsBatteryIDsAcrossDisconnect() {
        let batteryID = BatteryMetricID.id(deviceID: "04-69-f8-d4-2e-8a")
        let normalized = MonitoradSettings.normalizedSelection(
            [batteryID, MetricID.volume, "unknown-metric"],
            knownMetricIDs: MetricID.builtIn
        )

        // 미연결 상태에서도 DeviceAddress 기반 배터리 선택은 유지되고, 미지 ID는 버린다.
        XCTAssertEqual(normalized, [batteryID, MetricID.volume])
    }

    func testNormalizedSelectionDedupesBatteryIDs() {
        let batteryID = BatteryMetricID.id(deviceID: "aa-bb-cc-dd-ee-01")
        let normalized = MonitoradSettings.normalizedSelection(
            [batteryID, batteryID, MetricID.volume],
            knownMetricIDs: MetricID.builtIn
        )

        XCTAssertEqual(normalized, [batteryID, MetricID.volume])
    }

    func testNormalizedSelectionDropsPollutedBatteryIDs() {
        let valid = BatteryMetricID.id(deviceID: "aa-bb-cc-dd-ee-01")
        let normalized = MonitoradSettings.normalizedSelection(
            ["battery:garbage", valid, "battery:04-69", MetricID.volume],
            knownMetricIDs: MetricID.builtIn
        )

        XCTAssertEqual(normalized, [valid, MetricID.volume])
    }

    func testSettingsStorePersistsBatterySelectionRoundTrip() {
        let suiteName = "monitorad.battery-tests.\(UUID().uuidString)"
        guard let defaults = UserDefaults(suiteName: suiteName) else {
            return XCTFail("UserDefaults suite 생성 실패")
        }
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let batteryID = BatteryMetricID.id(deviceID: "aa-bb-cc-dd-ee-01")
        let order = [MetricID.volume, batteryID, MetricID.displayBrightness]
        let store = SettingsStore(defaults: defaults, knownMetricIDs: MetricID.builtIn)
        store.mutate { $0.selectedMetricIDs = order }

        // 저장 후 새 인스턴스로 reload해도 배터리 ID와 순서가 유지된다(재연결 복원 기반).
        let reloaded = SettingsStore(defaults: defaults, knownMetricIDs: MetricID.builtIn)
        XCTAssertEqual(reloaded.settings.selectedMetricIDs, order)

        // 같은 인스턴스의 reload()도 동일하다.
        store.reload()
        XCTAssertEqual(store.settings.selectedMetricIDs, order)
    }

    func testNormalizedSelectionMaxThreeIncludesBattery() {
        let batteryA = BatteryMetricID.id(deviceID: "aa-bb-cc-dd-ee-01")
        let batteryB = BatteryMetricID.id(deviceID: "aa-bb-cc-dd-ee-02")
        let normalized = MonitoradSettings.normalizedSelection(
            [MetricID.volume, MetricID.displayBrightness, batteryA, batteryB],
            knownMetricIDs: MetricID.builtIn
        )

        XCTAssertEqual(normalized, [MetricID.volume, MetricID.displayBrightness, batteryA])
    }

    // MARK: - 선택 정책(최대 3개에 배터리 포함)

    func testSelectionPolicyCountsBatteryTowardThree() {
        let batteryA = BatteryMetricID.id(deviceID: "aa-bb-cc-dd-ee-01")
        let batteryB = BatteryMetricID.id(deviceID: "aa-bb-cc-dd-ee-02")
        let known = MetricID.builtIn + [batteryA, batteryB]

        // 볼륨+밝기(2개) 상태에서 배터리를 선택하면 3개가 된다.
        XCTAssertTrue(
            MetricSelectionPolicy.canSelect(
                batteryA,
                selectedIDs: MetricID.builtIn,
                knownMetricIDs: known
            )
        )
        let three = MetricSelectionPolicy.toggling(
            batteryA,
            selectedIDs: MetricID.builtIn,
            knownMetricIDs: known
        )
        XCTAssertEqual(three, [MetricID.volume, MetricID.displayBrightness, batteryA])

        // 3개를 채운 뒤에는 다른 배터리를 추가할 수 없다.
        XCTAssertFalse(MetricSelectionPolicy.canSelect(batteryB, selectedIDs: three, knownMetricIDs: known))
        XCTAssertEqual(
            MetricSelectionPolicy.toggling(batteryB, selectedIDs: three, knownMetricIDs: known),
            three
        )

        // 배터리를 해제하면 링이 줄고 다시 선택할 수 있다.
        XCTAssertTrue(MetricSelectionPolicy.canDeselect(batteryA, selectedIDs: three))
        let afterDeselect = MetricSelectionPolicy.toggling(batteryA, selectedIDs: three, knownMetricIDs: known)
        XCTAssertEqual(afterDeselect, [MetricID.volume, MetricID.displayBrightness])
    }

    // MARK: - 메뉴바 인디케이터 프레젠테이션

    private func makeMetrics() -> [MockAdjustableMetric] {
        [
            MockAdjustableMetric(id: MetricID.volume, displayName: "볼륨", symbolName: "speaker.wave.2.fill", value: 0.4),
            MockAdjustableMetric(
                id: MetricID.displayBrightness,
                displayName: "디스플레이 밝기",
                symbolName: "sun.max.fill",
                value: 0.8
            ),
        ]
    }

    func testPresentationIncludesBatteryRingWithDeviceSymbolAndProgress() {
        let keyboard = BatteryReading(device: device())
        let presentation = IndicatorPresentation.resolve(
            metrics: makeMetrics(),
            batteryReadings: [keyboard],
            selectedIDs: [keyboard.metricID, MetricID.volume]
        )

        XCTAssertEqual(presentation.rings.map(\.id), [keyboard.metricID, MetricID.volume])
        XCTAssertEqual(presentation.rings[0].value, 0.63, accuracy: 0.0001)
        XCTAssertEqual(presentation.rings[0].symbolName, "keyboard")
        XCTAssertEqual(presentation.rings[0].name, "R's Magic Keyboard 2")
        XCTAssertEqual(presentation.rings[0].tint, IndicatorPalette.ringGreen)
        // 볼륨은 기존 값 구간 심볼 매핑 유지.
        XCTAssertEqual(presentation.rings[1].symbolName, "speaker.wave.2.fill")
        XCTAssertEqual(presentation.layout?.metricCount, 2)
    }

    func testPresentationExcludesUnavailableBatteryAndKeepsOrder() {
        let connected = BatteryReading(device: device())
        let unreadable = BatteryReading(device: device(id: "unreadable", batteryPercent: nil))
        let presentation = IndicatorPresentation.resolve(
            metrics: makeMetrics(),
            batteryReadings: [connected, unreadable],
            selectedIDs: [unreadable.metricID, connected.metricID, MetricID.volume]
        )

        // 잔량을 읽을 수 없는 기기는 링에서 제외(마지막 값 유지 안 함).
        XCTAssertEqual(presentation.rings.map(\.id), [connected.metricID, MetricID.volume])
    }

    func testPresentationPlaceholderReasonForDisconnectedBattery() {
        let batteryID = BatteryMetricID.id(deviceID: "aa-bb-cc-dd-ee-03")
        let presentation = IndicatorPresentation.resolve(
            metrics: makeMetrics(),
            batteryReadings: [],
            selectedIDs: [batteryID]
        )

        XCTAssertTrue(presentation.rings.isEmpty)
        XCTAssertEqual(presentation.layout, nil)
        XCTAssertEqual(presentation.placeholderReason, "기기가 연결되지 않았습니다")
    }

    func testPresentationShowsAtMostThreeRingsWithSmallLayout() {
        let keyboard = BatteryReading(device: device())
        let mouse = BatteryReading(
            device: device(id: "94-f6-d6-bf-07-ad", name: "왈랭's Mouse", kind: .mouse, batteryPercent: 89)
        )
        let presentation = IndicatorPresentation.resolve(
            metrics: makeMetrics(),
            batteryReadings: [keyboard, mouse],
            selectedIDs: [MetricID.volume, MetricID.displayBrightness, keyboard.metricID, mouse.metricID]
        )

        XCTAssertEqual(presentation.rings.count, 3)
        XCTAssertEqual(presentation.rings.map(\.id), [MetricID.volume, MetricID.displayBrightness, keyboard.metricID])
        XCTAssertEqual(presentation.layout?.ringSize, .small)
        XCTAssertEqual(presentation.layout?.metricCount, 3)
    }
}
