import MonitoradCore
import XCTest

/// 팝오버 행 생성 순수 함수: 연결된 배터리 행이 미연결로 오판되지 않는지(회귀 방지).
final class PopoverRowPresentationTests: XCTestCase {
    private func device(
        id: String = "04-69-f8-d4-2e-8a",
        name: String = "R's Magic Keyboard 2",
        kind: BluetoothDeviceKind = .keyboard,
        batteryPercent: Int? = 63,
        isConnected: Bool = true
    ) -> BluetoothDeviceInfo {
        BluetoothDeviceInfo(id: id, name: name, kind: kind, batteryPercent: batteryPercent, isConnected: isConnected)
    }

    private func makeMetrics() -> [MockAdjustableMetric] {
        [
            MockAdjustableMetric(id: MetricID.volume, displayName: "볼륨", value: 0.4),
            MockAdjustableMetric(
                id: MetricID.displayBrightness,
                displayName: "디스플레이 밝기",
                value: 0.5,
                availability: .unavailable(reason: "내장 디스플레이가 없어 밝기를 읽을 수 없습니다")
            ),
        ]
    }

    private func makeRows(selected: [String] = [MetricID.volume, MetricID.displayBrightness]) -> [MetricRowDescriptor] {
        let keyboard = device()
        let mouse = device(
            id: "94-f6-d6-bf-07-ad",
            name: "왈랭's Mouse",
            kind: .mouse,
            batteryPercent: 88
        )
        let readings = BatteryReading.readings(from: [keyboard, mouse])
        return PopoverRowPresentation.rows(
            selectedIDs: selected,
            metrics: makeMetrics(),
            batteryReadings: readings,
            batteryDeviceCache: [keyboard.id: keyboard, mouse.id: mouse],
            knownMetricIDs: [MetricID.volume, MetricID.displayBrightness] + readings.map(\.metricID)
        )
    }

    func testConnectedBatteryRowsAreAvailableAndSelectable() {
        let rows = makeRows()
        let batteryRows = rows.filter(\.isBattery)

        XCTAssertEqual(batteryRows.map(\.displayName), ["R's Magic Keyboard 2", "왈랭's Mouse"])
        // [회귀] 연결된 기기는 unavailable 사유가 없고 선택(체크) 가능해야 한다.
        XCTAssertTrue(batteryRows.allSatisfy { $0.unavailableReason == nil })
        XCTAssertTrue(batteryRows.allSatisfy { $0.isSelectable })
        XCTAssertTrue(batteryRows.allSatisfy { !$0.isSelected })
    }

    func testSelectedUnavailableAdjustableRowRemainsDeselectable() {
        let rows = makeRows()
        let brightness = rows.first { $0.id == MetricID.displayBrightness }

        XCTAssertEqual(brightness?.isSelected, true)
        // 선택된 unavailable 지표는 해제 가능(정책 사유만 비활성 사유로 쓴다).
        XCTAssertNil(brightness?.selectionDisabledReason)
        XCTAssertEqual(brightness?.unavailableReason, "내장 디스플레이가 없어 밝기를 읽을 수 없습니다")
    }

    func testSelectedDisconnectedBatteryRowShowsReasonButStaysDeselectable() {
        let keyboard = device()
        let batteryID = BatteryMetricID.id(deviceID: keyboard.id)
        let rows = PopoverRowPresentation.rows(
            selectedIDs: [MetricID.volume, batteryID],
            metrics: makeMetrics(),
            batteryReadings: [],  // 현재 연결 스냅샷 없음(미연결)
            batteryDeviceCache: [keyboard.id: keyboard],
            knownMetricIDs: [MetricID.volume, MetricID.displayBrightness, batteryID]
        )
        let row = rows.first { $0.id == batteryID }

        XCTAssertEqual(row?.displayName, "R's Magic Keyboard 2")
        XCTAssertEqual(row?.unavailableReason, "기기가 연결되지 않았습니다")
        // 선택된 행은 해제할 수 있어야 한다.
        XCTAssertNil(row?.selectionDisabledReason)
        XCTAssertEqual(row?.isSelectable, true)
    }

    func testUnselectedUnavailableBatteryRowIsBlockedWithReason() {
        let keyboard = device()
        let batteryID = BatteryMetricID.id(deviceID: keyboard.id)
        let unreadable = BluetoothDeviceInfo(
            id: keyboard.id,
            name: keyboard.name,
            kind: .keyboard,
            batteryPercent: nil,
            isConnected: true
        )
        let rows = PopoverRowPresentation.rows(
            selectedIDs: [MetricID.volume],
            metrics: makeMetrics(),
            batteryReadings: BatteryReading.readings(from: [unreadable]),
            batteryDeviceCache: [keyboard.id: keyboard],
            knownMetricIDs: [MetricID.volume, MetricID.displayBrightness, batteryID]
        )
        let row = rows.first { $0.id == batteryID }

        XCTAssertEqual(row?.unavailableReason, "배터리 값을 읽을 수 없습니다")
        XCTAssertNotNil(row?.selectionDisabledReason)
        XCTAssertEqual(row?.isSelectable, false)
    }

    func testRowOrderSelectedThenMetricsThenBatteries() {
        let rows = makeRows()

        XCTAssertEqual(
            rows.map(\.id),
            [
                MetricID.volume,
                MetricID.displayBrightness,
                BatteryMetricID.id(deviceID: "04-69-f8-d4-2e-8a"),
                BatteryMetricID.id(deviceID: "94-f6-d6-bf-07-ad"),
            ]
        )
    }
}
