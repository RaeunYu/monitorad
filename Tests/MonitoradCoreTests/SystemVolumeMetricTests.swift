import MonitoradCore
import XCTest

/// 테스트용 오디오 클라이언트. 상태와 관측 호출을 주입·기록한다.
final class MockAudioOutputClient: AudioOutputClient {
    var state: AudioOutputState
    private(set) var startObservingsCount = 0
    private(set) var stopObservingCount = 0
    private var changeHandler: (() -> Void)?
    /// 쓰기 가능한 클라이언트인지(기본 false).
    var controlAvailable = false
    private(set) var writtenVolumes: [Double] = []
    private(set) var writtenMuteStates: [Bool] = []

    var canControl: Bool { controlAvailable }

    func setVolume(_ value: Double) -> Bool {
        writtenVolumes.append(value)
        return controlAvailable
    }

    func setMuted(_ muted: Bool) -> Bool {
        writtenMuteStates.append(muted)
        guard controlAvailable else { return false }
        if case let .value(volume, _) = state {
            state = .value(volume: volume, isMuted: muted)
        }
        return true
    }

    init(state: AudioOutputState) {
        self.state = state
    }

    func currentState() -> AudioOutputState {
        state
    }

    func startObserving(_ handler: @escaping () -> Void) {
        startObservingsCount += 1
        changeHandler = handler
    }

    func stopObserving() {
        stopObservingCount += 1
        changeHandler = nil
    }

    /// 클라이언트가 외부 변경을 관측했다고 가정하고 상태를 바꿔 알린다.
    func emitChange(to newState: AudioOutputState) {
        state = newState
        changeHandler?()
    }
}

/// 볼륨 어댑터의 값·음소거·미지원 경로와 관측 위임.
final class SystemVolumeMetricTests: XCTestCase {
    func testReadsVolumeAndAvailability() {
        let client = MockAudioOutputClient(state: .value(volume: 0.4, isMuted: false))
        let metric = SystemVolumeMetric(audioClient: client)

        XCTAssertEqual(metric.value, 0.4, accuracy: 0.0001)
        XCTAssertEqual(metric.availability, .available)
    }

    func testMutedVolumeIsReportedAsZero() {
        let client = MockAudioOutputClient(state: .value(volume: 0.4, isMuted: true))
        let metric = SystemVolumeMetric(audioClient: client)

        XCTAssertEqual(metric.value, 0, accuracy: 0.0001)
        XCTAssertEqual(metric.availability, .available)
    }

    func testUnavailableWhenNoOutputDevice() {
        let client = MockAudioOutputClient(state: .noOutputDevice)
        let metric = SystemVolumeMetric(audioClient: client)

        XCTAssertEqual(metric.availability.unavailableReason, "출력 장치를 찾을 수 없습니다")
        XCTAssertEqual(metric.value, 0)
    }

    func testUnavailableWhenVolumeCannotBeRead() {
        let client = MockAudioOutputClient(state: .unreadableVolume)
        let metric = SystemVolumeMetric(audioClient: client)

        XCTAssertEqual(metric.availability.unavailableReason, "이 출력 장치에서 볼륨 값을 읽을 수 없습니다")
    }

    func testStartAndStopObservingAreIdempotent() {
        let client = MockAudioOutputClient(state: .value(volume: 0.2, isMuted: false))
        let metric = SystemVolumeMetric(audioClient: client)

        metric.startObserving()
        metric.startObserving()
        XCTAssertEqual(client.startObservingsCount, 1)

        metric.stopObserving()
        metric.stopObserving()
        XCTAssertEqual(client.stopObservingCount, 1)
    }

    func testMutedStateIsExposedForHUDGlyph() {
        let client = MockAudioOutputClient(state: .value(volume: 0.4, isMuted: true))
        let metric = SystemVolumeMetric(audioClient: client)
        XCTAssertTrue(metric.isMuted)
        XCTAssertEqual(metric.value, 0, accuracy: 0.0001)

        metric.startObserving()
        client.emitChange(to: .value(volume: 0.4, isMuted: false))
        XCTAssertFalse(metric.isMuted)
        XCTAssertEqual(metric.value, 0.4, accuracy: 0.0001)
    }

    func testMuteToggleAtZeroVolumeNotifiesChange() {
        // 볼륨이 0이라 값은 그대로지만 mute 상태가 바뀌므로 HUD 갱신 콜백이 발생해야 한다.
        let client = MockAudioOutputClient(state: .value(volume: 0, isMuted: false))
        let metric = SystemVolumeMetric(audioClient: client)
        metric.startObserving()
        var received: [Double] = []
        metric.onChange = { received.append($0) }

        client.emitChange(to: .value(volume: 0, isMuted: true))
        XCTAssertTrue(metric.isMuted)
        XCTAssertEqual(metric.value, 0, accuracy: 0.0001)
        XCTAssertEqual(received.count, 1)

        client.emitChange(to: .value(volume: 0, isMuted: false))
        XCTAssertFalse(metric.isMuted)
        XCTAssertEqual(received.count, 2)
    }

    func testUnavailableDeviceClearsMutedState() {
        let client = MockAudioOutputClient(state: .noOutputDevice)
        let metric = SystemVolumeMetric(audioClient: client)
        XCTAssertFalse(metric.isMuted)
    }

    func testVolumeControlForwardsWrites() {
        let client = MockAudioOutputClient(state: .value(volume: 0.4, isMuted: false))
        client.controlAvailable = true
        let metric = SystemVolumeMetric(audioClient: client)

        XCTAssertTrue(metric.isAdjustable)
        XCTAssertTrue(metric.setVolume(0.5))
        XCTAssertTrue(metric.setMuted(true))
        XCTAssertEqual(client.writtenVolumes, [0.5])
        XCTAssertEqual(client.writtenMuteStates, [true])
    }

    func testReadOnlyAudioClientIsNotAdjustable() {
        let client = MockAudioOutputClient(state: .value(volume: 0.4, isMuted: false))
        let metric = SystemVolumeMetric(audioClient: client)

        XCTAssertFalse(metric.isAdjustable)
        XCTAssertFalse(metric.setVolume(0.5))
        XCTAssertFalse(metric.setMuted(true))
    }

    func testSetMutedUpdatesCachedMuteStateImmediately() {
        // 리스너 콜백 전에도 연속 mute 토글이 정확하도록 setMuted 성공 시 캐시를 즉시 맞춘다.
        let client = MockAudioOutputClient(state: .value(volume: 0.3, isMuted: false))
        client.controlAvailable = true
        let metric = SystemVolumeMetric(audioClient: client)
        XCTAssertFalse(metric.isMuted)

        XCTAssertTrue(metric.setMuted(true))
        XCTAssertTrue(metric.isMuted)
        XCTAssertEqual(metric.currentMuteState(), true)

        XCTAssertTrue(metric.setMuted(false))
        XCTAssertFalse(metric.isMuted)
        XCTAssertEqual(metric.currentMuteState(), false)
        XCTAssertEqual(client.writtenMuteStates, [true, false])
    }

    func testCurrentMuteStateIsNilWhenDeviceIsUnavailable() {
        let client = MockAudioOutputClient(state: .noOutputDevice)
        client.controlAvailable = true
        let metric = SystemVolumeMetric(audioClient: client)
        XCTAssertNil(metric.currentMuteState())
    }

    func testClientChangeNotifiesMetric() {
        let client = MockAudioOutputClient(state: .value(volume: 0.2, isMuted: false))
        let metric = SystemVolumeMetric(audioClient: client)
        var received: [Double] = []
        metric.onChange = { received.append($0) }

        metric.startObserving()
        client.emitChange(to: .value(volume: 0.7, isMuted: false))

        XCTAssertEqual(metric.value, 0.7, accuracy: 0.0001)
        XCTAssertEqual(received.last ?? 0, 0.7, accuracy: 0.0001)
    }
}
