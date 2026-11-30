import MonitoradCore
import XCTest

/// replacement 동작 결정(활성화·권한·가용성 조합)과 값 스텝 계산.
final class ReplacementDecisionTests: XCTestCase {
    private func command(_ key: MediaKey, phase: MediaKeyPhase = .keyDown) -> MediaKeyCommand {
        MediaKeyCommand(key: key, phase: phase)
    }

    private func context(
        enabled: Bool = true,
        trusted: Bool = true,
        volume: Bool = true,
        brightness: Bool = true
    ) -> ReplacementDecision.Context {
        ReplacementDecision.Context(
            replacementEnabled: enabled,
            accessibilityTrusted: trusted,
            volumeAdjustable: volume,
            brightnessAdjustable: brightness
        )
    }

    func testReplacementDisabledPassesThrough() {
        let action = ReplacementDecision.action(
            for: command(.volumeUp),
            context: context(enabled: false)
        )
        XCTAssertEqual(action, .passThrough)
        XCTAssertFalse(action.shouldConsume)
    }

    func testMissingAccessibilityPassesThrough() {
        XCTAssertEqual(
            ReplacementDecision.action(for: command(.volumeUp), context: context(trusted: false)),
            .passThrough
        )
        XCTAssertEqual(
            ReplacementDecision.action(for: command(.brightnessUp), context: context(trusted: false)),
            .passThrough
        )
    }

    func testVolumeKeysConsumeWithSixteenthStep() {
        XCTAssertEqual(
            ReplacementDecision.action(for: command(.volumeUp), context: context()),
            .consume(operation: .adjust(metricID: MetricID.volume, delta: MetricValueStep.step))
        )
        XCTAssertEqual(
            ReplacementDecision.action(for: command(.volumeDown), context: context()),
            .consume(operation: .adjust(metricID: MetricID.volume, delta: -MetricValueStep.step))
        )
    }

    func testMuteConsumesToggle() {
        XCTAssertEqual(
            ReplacementDecision.action(for: command(.mute), context: context()),
            .consume(operation: .toggleMute(metricID: MetricID.volume))
        )
    }

    func testBrightnessKeysConsumeWithSixteenthStep() {
        XCTAssertEqual(
            ReplacementDecision.action(for: command(.brightnessUp), context: context()),
            .consume(operation: .adjust(metricID: MetricID.displayBrightness, delta: MetricValueStep.step))
        )
        XCTAssertEqual(
            ReplacementDecision.action(for: command(.brightnessDown), context: context()),
            .consume(operation: .adjust(metricID: MetricID.displayBrightness, delta: -MetricValueStep.step))
        )
    }

    func testUnavailableMetricPassesThrough() {
        XCTAssertEqual(
            ReplacementDecision.action(for: command(.volumeUp), context: context(volume: false)),
            .passThrough
        )
        XCTAssertEqual(
            ReplacementDecision.action(for: command(.brightnessUp), context: context(brightness: false)),
            .passThrough
        )
        // 볼륨 키는 볼륨만, 밝기 키는 밝기만 본다.
        XCTAssertEqual(
            ReplacementDecision.action(for: command(.volumeUp), context: context(brightness: false)),
            .consume(operation: .adjust(metricID: MetricID.volume, delta: MetricValueStep.step))
        )
    }

    func testKeyUpConsumesWithoutValueChangeWhenActive() {
        XCTAssertEqual(
            ReplacementDecision.action(for: command(.volumeUp, phase: .keyUp), context: context()),
            .consumeOnly
        )
        // replacement가 꺼져 있으면 keyUp도 통과.
        XCTAssertEqual(
            ReplacementDecision.action(for: command(.volumeUp, phase: .keyUp), context: context(enabled: false)),
            .passThrough
        )
        // 대상 지표를 조절할 수 없으면 keyUp도 통과(시스템 HUD 유지).
        XCTAssertEqual(
            ReplacementDecision.action(for: command(.volumeUp, phase: .keyUp), context: context(volume: false)),
            .passThrough
        )
    }

    func testStepIsOneSixteenth() {
        XCTAssertEqual(MetricValueStep.step, 1.0 / 16.0, accuracy: 0.0000001)
    }

    func testAdjustedClampsToUnitRange() {
        XCTAssertEqual(MetricValueStep.adjusted(0.0, delta: -MetricValueStep.step), 0, accuracy: 0.0001)
        XCTAssertEqual(MetricValueStep.adjusted(1.0, delta: MetricValueStep.step), 1, accuracy: 0.0001)
        XCTAssertEqual(MetricValueStep.adjusted(0.5, delta: MetricValueStep.step), 0.5625, accuracy: 0.0001)
        XCTAssertEqual(MetricValueStep.adjusted(0.5, delta: -MetricValueStep.step), 0.4375, accuracy: 0.0001)
    }

    func testAdjustedHandlesNonFiniteValues() {
        XCTAssertEqual(MetricValueStep.adjusted(.nan, delta: MetricValueStep.step), MetricValueStep.step, accuracy: 0.0001)
        XCTAssertEqual(MetricValueStep.adjusted(.infinity, delta: 0), 0, accuracy: 0.0001)
    }

    func testToggleMute() {
        XCTAssertTrue(MetricValueStep.toggledMute(false))
        XCTAssertFalse(MetricValueStep.toggledMute(true))
    }
}
