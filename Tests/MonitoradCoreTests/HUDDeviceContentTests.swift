import MonitoradCore
import XCTest

/// HUD content 기반 확장: 기기 연결 전환과 상태 머신·레이아웃.
final class HUDDeviceContentTests: XCTestCase {
    private let device = BluetoothDeviceInfo(
        id: "04-69-f8-d4-2e-8a",
        name: "R's Magic Keyboard 2",
        kind: .keyboard,
        batteryPercent: 63,
        isConnected: true
    )

    func testStateMachineShowsDeviceContent() {
        let machine = HUDStateMachine(clock: { 100 }, fadeDuration: 0.25)
        machine.show(device: device, duration: 1.0)

        XCTAssertEqual(machine.state.visibility, .visible)
        XCTAssertEqual(machine.state.content, .deviceConnection(device))
        // 기기 표시에는 지표 ID가 없고, 미터 값은 배터리 비율이다.
        XCTAssertNil(machine.state.metricID)
        XCTAssertEqual(machine.state.value, 0.63, accuracy: 0.0001)
        XCTAssertFalse(machine.state.isMuted)
    }

    func testMetricAndDeviceContentTransitionResetsTimer() {
        var now: TimeInterval = 100
        let machine = HUDStateMachine(clock: { now }, fadeDuration: 0.25)

        machine.show(metricID: MetricID.volume, value: 0.4, duration: 1.0)
        now += 0.8
        machine.show(device: device, duration: 1.0)

        XCTAssertEqual(machine.state.content, .deviceConnection(device))
        now += 0.9
        machine.tick()
        XCTAssertEqual(machine.state.visibility, .visible)
        now += 0.1
        machine.tick()
        XCTAssertEqual(machine.state.visibility, .fading)

        // 기기 → 메트릭 전환도 같은 패널에서 내용만 바뀐다.
        machine.show(metricID: MetricID.volume, value: 0.6, duration: 1.0)
        XCTAssertEqual(machine.state.visibility, .visible)
        XCTAssertEqual(machine.state.metricID, MetricID.volume)
        XCTAssertEqual(machine.state.value, 0.6, accuracy: 0.0001)
    }

    func testStateMachineShowsDisconnectedDeviceContent() {
        let machine = HUDStateMachine(clock: { 100 }, fadeDuration: 0.25)
        machine.show(disconnectedDevice: device, duration: 1.0)

        XCTAssertEqual(machine.state.visibility, .visible)
        XCTAssertEqual(machine.state.content, .deviceDisconnection(device))
        XCTAssertNil(machine.state.metricID)
        XCTAssertEqual(machine.state.value, 0)
        XCTAssertFalse(machine.state.isMuted)
        XCTAssertNil(machine.state.content?.meterValue)
    }

    func testConnectedToDisconnectedTransitionResetsTimer() {
        var now: TimeInterval = 100
        let machine = HUDStateMachine(clock: { now }, fadeDuration: 0.25)

        machine.show(device: device, duration: 1.0)
        now += 0.8
        machine.show(disconnectedDevice: device, duration: 1.0)

        XCTAssertEqual(machine.state.content, .deviceDisconnection(device))
        now += 0.9
        machine.tick()
        XCTAssertEqual(machine.state.visibility, .visible)
        now += 0.1
        machine.tick()
        XCTAssertEqual(machine.state.visibility, .fading)

        // 해제 → 재연결도 같은 패널에서 내용만 바뀐다.
        machine.show(device: device, duration: 1.0)
        XCTAssertEqual(machine.state.visibility, .visible)
        XCTAssertEqual(machine.state.content, .deviceConnection(device))
        XCTAssertEqual(machine.state.value, 0.63, accuracy: 0.0001)
    }

    func testDeviceWithoutBatteryHasZeroMeterValue() {
        let noBattery = BluetoothDeviceInfo(
            id: "id",
            name: "기기",
            kind: .other,
            batteryPercent: nil,
            isConnected: true
        )
        let machine = HUDStateMachine(clock: { 100 })
        machine.show(device: noBattery, duration: 1.0)

        XCTAssertEqual(machine.state.value, 0)
        XCTAssertNil(machine.state.content?.meterValue)
    }

    func testLayoutProvidesDeviceFramesInsideCard() {
        let layout = HUDLayout.cardContent
        let card = CGRect(origin: .zero, size: HUDLayout.cardSize)

        XCTAssertTrue(card.contains(layout.deviceIconFrame))
        XCTAssertTrue(card.contains(layout.deviceNameFrame))
        XCTAssertTrue(card.contains(layout.batteryPercentFrame))
        // 아이콘 → 이름 → 배터리 % 순서로 겹치지 않는다.
        XCTAssertLessThanOrEqual(layout.deviceIconFrame.maxY, layout.deviceNameFrame.minY)
        XCTAssertLessThanOrEqual(layout.deviceNameFrame.maxY, layout.batteryPercentFrame.minY)
        // 기존 볼륨/밝기 HUD의 블록 존과 겹치지 않는다.
        XCTAssertLessThanOrEqual(layout.batteryPercentFrame.maxY, layout.barZoneFrame.minY)
        // 기존 메트릭 글리프 프레임은 그대로다.
        XCTAssertEqual(layout.iconFrame.size, CGSize(width: HUDLayout.iconSize, height: HUDLayout.iconSize))

        // 연결 해제 상태 텍스트 프레임: 카드 내부이며 기존 기기 프레임/블록과 겹치지 않는다.
        let statusFrame = layout.deviceStatusFrame
        XCTAssertTrue(card.contains(statusFrame))
        XCTAssertFalse(statusFrame.intersects(layout.deviceIconFrame))
        XCTAssertFalse(statusFrame.intersects(layout.deviceNameFrame))
        XCTAssertFalse(statusFrame.intersects(layout.batteryPercentFrame))
        XCTAssertTrue(layout.blockFrames.allSatisfy { !statusFrame.intersects($0) })
        // 연결 해제 상태 텍스트는 배터리 % 프레임 아래, 블록 위의 빈 영역에 온다.
        XCTAssertGreaterThan(statusFrame.minY, layout.batteryPercentFrame.maxY)
        XCTAssertLessThan(statusFrame.maxY, layout.blockFrames[0].minY)
    }
}
