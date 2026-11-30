import MonitoradCore
import XCTest

/// legacy HUD 표시 상태 머신: 표시/값 갱신/만료/페이드/숨김, 타이머 리셋, 지표 전환, 표시 시간 clamp.
final class HUDStateMachineTests: XCTestCase {
    private final class TestClock {
        var now: TimeInterval = 100
        func advance(by interval: TimeInterval) {
            now += interval
        }
    }

    private var clock: TestClock!
    private var machine: HUDStateMachine!

    override func setUp() {
        super.setUp()
        clock = TestClock()
        machine = HUDStateMachine(clock: { [unowned self] in self.clock.now }, fadeDuration: 0.25)
    }

    func testShowMakesVisibleWithValue() {
        machine.show(metricID: "volume", value: 0.4, duration: 1.0)

        XCTAssertEqual(machine.state.visibility, .visible)
        XCTAssertEqual(machine.state.metricID, "volume")
        XCTAssertEqual(machine.state.value, 0.4, accuracy: 0.0001)
        XCTAssertEqual(machine.state.fadeProgress, 0)
        XCTAssertTrue(machine.isVisible)
    }

    func testTickBeforeExpiryKeepsVisible() {
        machine.show(metricID: "volume", value: 0.4, duration: 1.0)
        clock.advance(by: 0.9)
        machine.tick()

        XCTAssertEqual(machine.state.visibility, .visible)
    }

    func testExpiryStartsFadeThenHides() {
        machine.show(metricID: "volume", value: 0.4, duration: 1.0)
        clock.advance(by: 1.0)
        machine.tick()
        XCTAssertEqual(machine.state.visibility, .fading)
        XCTAssertEqual(machine.state.fadeProgress, 0, accuracy: 0.0001)

        clock.advance(by: 0.125)
        machine.tick()
        XCTAssertEqual(machine.state.visibility, .fading)
        XCTAssertEqual(machine.state.fadeProgress, 0.5, accuracy: 0.0001)

        clock.advance(by: 0.125)
        machine.tick()
        XCTAssertEqual(machine.state.visibility, .hidden)
        XCTAssertFalse(machine.isVisible)
    }

    func testContinuousInputResetsTimerWithoutChangingVisibility() {
        machine.show(metricID: "volume", value: 0.2, duration: 1.0)
        clock.advance(by: 0.8)
        machine.show(metricID: "volume", value: 0.6, duration: 1.0)

        XCTAssertEqual(machine.state.value, 0.6, accuracy: 0.0001)
        XCTAssertEqual(machine.state.visibility, .visible)

        // 갱신 시점부터 1초가 다시 흐른 뒤 만료된다.
        clock.advance(by: 0.9)
        machine.tick()
        XCTAssertEqual(machine.state.visibility, .visible)
        clock.advance(by: 0.1)
        machine.tick()
        XCTAssertEqual(machine.state.visibility, .fading)
    }

    func testMetricTransitionResetsTimerAndKeepsPanelState() {
        machine.show(metricID: "volume", value: 0.2, duration: 1.0)
        clock.advance(by: 0.6)
        machine.show(metricID: "display-brightness", value: 0.7, duration: 1.0)

        XCTAssertEqual(machine.state.metricID, "display-brightness")
        XCTAssertEqual(machine.state.value, 0.7, accuracy: 0.0001)
        XCTAssertEqual(machine.state.visibility, .visible)

        clock.advance(by: 0.9)
        machine.tick()
        XCTAssertEqual(machine.state.visibility, .visible)
        clock.advance(by: 0.1)
        machine.tick()
        XCTAssertEqual(machine.state.visibility, .fading)
    }

    func testDisplayDurationIsClampedBySettingsRange() {
        // 0.1초 → 0.5초로 clamp.
        machine.show(metricID: "volume", value: 0.5, duration: 0.1)
        clock.advance(by: 0.4)
        machine.tick()
        XCTAssertEqual(machine.state.visibility, .visible)
        clock.advance(by: 0.1)
        machine.tick()
        XCTAssertEqual(machine.state.visibility, .fading)

        // 5초 → 2.0초로 clamp.
        machine.show(metricID: "volume", value: 0.5, duration: 5.0)
        clock.advance(by: 1.9)
        machine.tick()
        XCTAssertEqual(machine.state.visibility, .visible)
        clock.advance(by: 0.1)
        machine.tick()
        XCTAssertEqual(machine.state.visibility, .fading)
    }

    func testShowWhileFadingReturnsToVisible() {
        machine.show(metricID: "volume", value: 0.5, duration: 1.0)
        clock.advance(by: 1.0)
        machine.tick()
        XCTAssertEqual(machine.state.visibility, .fading)

        machine.show(metricID: "volume", value: 0.8, duration: 1.0)
        XCTAssertEqual(machine.state.visibility, .visible)
        XCTAssertEqual(machine.state.fadeProgress, 0)
    }

    func testHideIsImmediate() {
        machine.show(metricID: "volume", value: 0.5, duration: 1.0)
        machine.hide()

        XCTAssertEqual(machine.state.visibility, .hidden)
        XCTAssertFalse(machine.isVisible)

        // 숨김 상태의 tick은 no-op.
        clock.advance(by: 10)
        machine.tick()
        XCTAssertEqual(machine.state.visibility, .hidden)
    }

    func testMuteStateIsTrackedAcrossUpdatesAndFade() {
        machine.show(metricID: "volume", value: 0, isMuted: true, duration: 1.0)
        XCTAssertEqual(machine.state.visibility, .visible)
        XCTAssertTrue(machine.state.isMuted)
        XCTAssertEqual(machine.state.value, 0, accuracy: 0.0001)

        // 음소거 해제 입력은 같은 패널에서 값과 mute 상태만 갱신한다.
        machine.show(metricID: "volume", value: 0.4, isMuted: false, duration: 1.0)
        XCTAssertEqual(machine.state.visibility, .visible)
        XCTAssertFalse(machine.state.isMuted)
        XCTAssertEqual(machine.state.value, 0.4, accuracy: 0.0001)

        clock.advance(by: 1.0)
        machine.tick()
        XCTAssertEqual(machine.state.visibility, .fading)
        XCTAssertFalse(machine.state.isMuted)

        clock.advance(by: 0.25)
        machine.tick()
        XCTAssertEqual(machine.state.visibility, .hidden)
        XCTAssertFalse(machine.state.isMuted)
    }

    func testValueIsClampedToUnitRange() {
        machine.show(metricID: "volume", value: 1.7, duration: 1.0)
        XCTAssertEqual(machine.state.value, 1.0, accuracy: 0.0001)

        machine.show(metricID: "volume", value: -0.3, duration: 1.0)
        XCTAssertEqual(machine.state.value, 0, accuracy: 0.0001)
    }
}
