import MonitoradCore
import XCTest

private final class FakeVolumeControl: VolumeControl {
    var isMuted: Bool
    var isAdjustable = true
    var liveVolume: Double?
    var liveMuteState: Bool?
    /// true면 리스너 갱신 지연을 흉내내 캐시(isMuted)를 live와 별개로 stale하게 둔다.
    var keepCachedMutedStale = false
    var setVolumeSucceeds = true
    var setMutedSucceeds = true
    private(set) var writtenVolumes: [Double] = []
    private(set) var writtenMutes: [Bool] = []

    init(isMuted: Bool = false, liveVolume: Double? = 0.5) {
        self.isMuted = isMuted
        self.liveVolume = liveVolume
        self.liveMuteState = isMuted
    }

    func currentVolume() -> Double? {
        liveVolume
    }

    func currentMuteState() -> Bool? {
        liveMuteState
    }

    func setVolume(_ value: Double) -> Bool {
        writtenVolumes.append(value)
        guard setVolumeSucceeds else { return false }
        liveVolume = value
        return true
    }

    func setMuted(_ muted: Bool) -> Bool {
        writtenMutes.append(muted)
        guard setMutedSucceeds else { return false }
        liveMuteState = muted
        if !keepCachedMutedStale {
            isMuted = muted
        }
        return true
    }
}

private final class FakeBrightnessControl: BrightnessControl {
    var isAdjustable = true
    var liveBrightness: Double?
    var setBrightnessSucceeds = true
    private(set) var writtenBrightness: [Double] = []

    init(liveBrightness: Double? = 0.4) {
        self.liveBrightness = liveBrightness
    }

    func currentBrightness() -> Double? {
        liveBrightness
    }

    func setBrightness(_ value: Double) -> Bool {
        writtenBrightness.append(value)
        guard setBrightnessSucceeds else { return false }
        liveBrightness = value
        return true
    }
}

/// replacement 실행기: 실패 시 pass-through 신호, live 값 기반 연타, mute 토글.
final class ReplacementExecutorTests: XCTestCase {
    private func executeVolumeUp(_ control: VolumeControl?, cachedVolume: Double = 0.1) -> ReplacementExecutionResult {
        ReplacementExecutor.execute(
            .adjust(metricID: MetricID.volume, delta: MetricValueStep.step),
            volumeControl: control,
            brightnessControl: nil,
            cachedVolume: cachedVolume,
            cachedBrightness: 0
        )
    }

    func testConsecutiveVolumePressesUseLiveValue() {
        let control = FakeVolumeControl(liveVolume: 0.5)

        var results: [ReplacementExecutionResult] = []
        for _ in 0..<3 {
            results.append(executeVolumeUp(control, cachedVolume: 0.1))
        }

        // 캐시(0.1)가 아니라 live(0.5→0.5625→0.625) 기준으로 스텝이 누적된다.
        XCTAssertEqual(control.writtenVolumes, [0.5625, 0.625, 0.6875])
        XCTAssertTrue(results.allSatisfy { $0.succeeded })
        XCTAssertTrue(results.allSatisfy { !$0.usedCachedValue })
        XCTAssertEqual(results.last?.hudValue ?? 0, 0.6875, accuracy: 0.0001)
    }

    func testVolumeAdjustFallsBackToCachedValueWhenLiveReadFails() {
        let control = FakeVolumeControl(liveVolume: nil)

        let result = executeVolumeUp(control, cachedVolume: 0.5)

        XCTAssertTrue(result.succeeded)
        XCTAssertTrue(result.usedCachedValue)
        XCTAssertEqual(control.writtenVolumes, [0.5625])
        XCTAssertEqual(result.hudValue, 0.5625, accuracy: 0.0001)
    }

    func testVolumeSetFailureReturnsFailureForPassThrough() {
        let control = FakeVolumeControl(liveVolume: 0.5)
        control.setVolumeSucceeds = false

        let result = executeVolumeUp(control)

        XCTAssertFalse(result.succeeded)
        XCTAssertNil(result.hudMetricID)
    }

    func testMutedVolumeAdjustUnmutesFirst() {
        let control = FakeVolumeControl(isMuted: true, liveVolume: 0.3)

        let result = executeVolumeUp(control)

        XCTAssertEqual(control.writtenMutes, [false])
        XCTAssertEqual(control.writtenVolumes, [0.3625])
        XCTAssertTrue(result.succeeded)
        XCTAssertFalse(result.hudIsMuted)
    }

    func testUnmuteFailureReturnsFailure() {
        let control = FakeVolumeControl(isMuted: true, liveVolume: 0.3)
        control.setMutedSucceeds = false

        let result = executeVolumeUp(control)

        XCTAssertFalse(result.succeeded)
        XCTAssertTrue(control.writtenVolumes.isEmpty)
    }

    func testMissingVolumeControlReturnsFailure() {
        let result = executeVolumeUp(nil)
        XCTAssertFalse(result.succeeded)
    }

    func testUnknownMetricReturnsFailure() {
        let result = ReplacementExecutor.execute(
            .adjust(metricID: "unknown", delta: MetricValueStep.step),
            volumeControl: FakeVolumeControl(),
            brightnessControl: FakeBrightnessControl(),
            cachedVolume: 0.5,
            cachedBrightness: 0.5
        )
        XCTAssertFalse(result.succeeded)
    }

    func testConsecutiveMuteTogglesUseLiveMuteState() {
        let control = FakeVolumeControl(isMuted: false, liveVolume: 0.4)

        let first = ReplacementExecutor.execute(
            .toggleMute(metricID: MetricID.volume),
            volumeControl: control,
            brightnessControl: nil,
            cachedVolume: 0.4,
            cachedBrightness: 0
        )
        XCTAssertTrue(first.succeeded)
        XCTAssertTrue(first.hudIsMuted)
        XCTAssertEqual(first.hudValue, 0, accuracy: 0.0001)

        let second = ReplacementExecutor.execute(
            .toggleMute(metricID: MetricID.volume),
            volumeControl: control,
            brightnessControl: nil,
            cachedVolume: 0.4,
            cachedBrightness: 0
        )
        XCTAssertTrue(second.succeeded)
        XCTAssertFalse(second.hudIsMuted)
        XCTAssertEqual(second.hudValue, 0.4, accuracy: 0.0001)
        XCTAssertEqual(control.writtenMutes, [true, false])
    }

    func testConsecutiveMuteTogglesUseLiveStateWhenCachedIsStale() {
        // 리스너 갱신 지연: 캐시(isMuted)는 false로 stale하지만 live mute만 정확히 바뀌는 fake.
        let control = FakeVolumeControl(isMuted: false, liveVolume: 0.4)
        control.keepCachedMutedStale = true

        let first = ReplacementExecutor.execute(
            .toggleMute(metricID: MetricID.volume),
            volumeControl: control,
            brightnessControl: nil,
            cachedVolume: 0.4,
            cachedBrightness: 0
        )
        // stale 캐시(false)가 아니라 live(false)에서 시작해 mute(true)가 된다.
        XCTAssertTrue(first.succeeded)
        XCTAssertTrue(first.hudIsMuted)
        XCTAssertFalse(first.usedCachedValue)
        XCTAssertFalse(control.isMuted, "캐시는 리스너 지연으로 stale이어야 한다")

        let second = ReplacementExecutor.execute(
            .toggleMute(metricID: MetricID.volume),
            volumeControl: control,
            brightnessControl: nil,
            cachedVolume: 0.4,
            cachedBrightness: 0
        )
        // 두 번째 연타는 live(true)에서 시작해 unmute(false)가 된다.
        XCTAssertTrue(second.succeeded)
        XCTAssertFalse(second.hudIsMuted)
        XCTAssertEqual(control.writtenMutes, [true, false])
    }

    func testMuteToggleFallsBackToCachedStateWhenLiveReadFails() {
        let control = FakeVolumeControl(isMuted: false, liveVolume: 0.4)
        control.liveMuteState = nil

        let result = ReplacementExecutor.execute(
            .toggleMute(metricID: MetricID.volume),
            volumeControl: control,
            brightnessControl: nil,
            cachedVolume: 0.4,
            cachedBrightness: 0
        )

        XCTAssertTrue(result.succeeded)
        XCTAssertTrue(result.hudIsMuted)
        XCTAssertTrue(result.usedCachedValue)
        XCTAssertEqual(control.writtenMutes, [true])
    }

    func testMuteSetFailureReturnsFailure() {
        let control = FakeVolumeControl(isMuted: false, liveVolume: 0.4)
        control.setMutedSucceeds = false

        let result = ReplacementExecutor.execute(
            .toggleMute(metricID: MetricID.volume),
            volumeControl: control,
            brightnessControl: nil,
            cachedVolume: 0.4,
            cachedBrightness: 0
        )
        XCTAssertFalse(result.succeeded)
    }

    func testBrightnessAdjustUsesLiveValue() {
        let control = FakeBrightnessControl(liveBrightness: 0.4)

        let first = ReplacementExecutor.execute(
            .adjust(metricID: MetricID.displayBrightness, delta: MetricValueStep.step),
            volumeControl: nil,
            brightnessControl: control,
            cachedVolume: 0,
            cachedBrightness: 0.1
        )
        let second = ReplacementExecutor.execute(
            .adjust(metricID: MetricID.displayBrightness, delta: MetricValueStep.step),
            volumeControl: nil,
            brightnessControl: control,
            cachedVolume: 0,
            cachedBrightness: 0.1
        )

        XCTAssertEqual(control.writtenBrightness, [0.4625, 0.525])
        XCTAssertTrue(first.succeeded)
        XCTAssertTrue(second.succeeded)
        XCTAssertFalse(first.usedCachedValue)
        XCTAssertEqual(second.hudValue, 0.525, accuracy: 0.0001)
    }

    func testBrightnessFailureReturnsFailure() {
        let control = FakeBrightnessControl(liveBrightness: 0.4)
        control.setBrightnessSucceeds = false

        let result = ReplacementExecutor.execute(
            .adjust(metricID: MetricID.displayBrightness, delta: -MetricValueStep.step),
            volumeControl: nil,
            brightnessControl: control,
            cachedVolume: 0,
            cachedBrightness: 0.4
        )
        XCTAssertFalse(result.succeeded)
    }

    func testMissingBrightnessControlReturnsFailure() {
        let result = ReplacementExecutor.execute(
            .adjust(metricID: MetricID.displayBrightness, delta: MetricValueStep.step),
            volumeControl: nil,
            brightnessControl: nil,
            cachedVolume: 0,
            cachedBrightness: 0.4
        )
        XCTAssertFalse(result.succeeded)
    }
}
