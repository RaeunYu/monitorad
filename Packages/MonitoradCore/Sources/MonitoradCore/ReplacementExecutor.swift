import Foundation

/// replacement 동작 실행 결과.
public struct ReplacementExecutionResult: Equatable {
    /// 동작이 성공했는지. false면 호출자가 키 이벤트를 시스템에 통과시켜야 한다.
    public let succeeded: Bool
    /// HUD에 표시할 지표 식별자(성공 시).
    public let hudMetricID: String?
    /// HUD에 표시할 값(성공 시).
    public let hudValue: Double
    /// HUD에 표시할 음소거 상태(성공 시).
    public let hudIsMuted: Bool
    /// live 값 읽기에 실패해 캐시 값으로 계산했는지(성공 시).
    /// 진단용 필드다. 현재 소비 경로(AppController)는 이 값을 분기/로그에 쓰지 않는다.
    public let usedCachedValue: Bool

    public init(
        succeeded: Bool,
        hudMetricID: String?,
        hudValue: Double,
        hudIsMuted: Bool,
        usedCachedValue: Bool
    ) {
        self.succeeded = succeeded
        self.hudMetricID = hudMetricID
        self.hudValue = hudValue
        self.hudIsMuted = hudIsMuted
        self.usedCachedValue = usedCachedValue
    }

    public static let failure = ReplacementExecutionResult(
        succeeded: false,
        hudMetricID: nil,
        hudValue: 0,
        hudIsMuted: false,
        usedCachedValue: false
    )
}

/// replacement 동작 실행기(순수 로직 + 제어 프로토콜 주입).
///
/// 연타 시 캐시된 `metric.value` 대신 control의 live 값을 읽어 1/16 스텝을 계산한다.
/// live 값이 없으면 호출자가 넘긴 캐시 값으로 폴백한다. 쓰기/제어 실패 시 실패를 반환해
/// 호출자가 키 이벤트를 시스템에 통과시킬 수 있게 한다(시스템 HUD 유지).
public enum ReplacementExecutor {
    /// - Parameters:
    ///   - operation: 수행할 동작.
    ///   - volumeControl: 볼륨 제어(없으면 실패).
    ///   - brightnessControl: 밝기 제어(없으면 실패).
    ///   - cachedVolume: live 볼륨 읽기 실패 시 사용할 캐시 값.
    ///   - cachedBrightness: live 밝기 읽기 실패 시 사용할 캐시 값.
    public static func execute(
        _ operation: ReplacementDecision.Operation,
        volumeControl: VolumeControl?,
        brightnessControl: BrightnessControl?,
        cachedVolume: Double,
        cachedBrightness: Double
    ) -> ReplacementExecutionResult {
        switch operation {
        case let .adjust(metricID, delta):
            if metricID == MetricID.volume {
                return adjustVolume(delta: delta, control: volumeControl, cachedVolume: cachedVolume)
            }
            if metricID == MetricID.displayBrightness {
                return adjustBrightness(delta: delta, control: brightnessControl, cachedBrightness: cachedBrightness)
            }
            return .failure

        case let .toggleMute(metricID):
            guard metricID == MetricID.volume, let control = volumeControl else {
                return .failure
            }
            // 리스너 갱신 지연으로 캐시(isMuted)가 stale일 수 있으므로 live mute 상태를 우선한다.
            let liveMuted = control.currentMuteState()
            let wasMuted = liveMuted ?? control.isMuted
            let newMuted = MetricValueStep.toggledMute(wasMuted)
            guard control.setMuted(newMuted) else { return .failure }
            if newMuted {
                return ReplacementExecutionResult(
                    succeeded: true,
                    hudMetricID: metricID,
                    hudValue: 0,
                    hudIsMuted: true,
                    usedCachedValue: liveMuted == nil
                )
            }
            let liveVolume = control.currentVolume()
            let volume = liveVolume ?? MetricValueStep.adjusted(cachedVolume, delta: 0)
            return ReplacementExecutionResult(
                succeeded: true,
                hudMetricID: metricID,
                hudValue: volume,
                hudIsMuted: false,
                usedCachedValue: liveMuted == nil || liveVolume == nil
            )
        }
    }

    private static func adjustVolume(
        delta: Double,
        control: VolumeControl?,
        cachedVolume: Double
    ) -> ReplacementExecutionResult {
        guard let control else { return .failure }
        let wasMuted = control.isMuted
        if wasMuted {
            // 볼륨 조절은 음소거 해제가 먼저다. 해제 실패 시 시스템으로 통과시킨다.
            guard control.setMuted(false) else { return .failure }
        }
        let live = control.currentVolume()
        let current = live ?? MetricValueStep.adjusted(cachedVolume, delta: 0)
        let target = MetricValueStep.adjusted(current, delta: delta)
        guard control.setVolume(target) else { return .failure }
        return ReplacementExecutionResult(
            succeeded: true,
            hudMetricID: MetricID.volume,
            hudValue: target,
            hudIsMuted: false,
            usedCachedValue: live == nil
        )
    }

    private static func adjustBrightness(
        delta: Double,
        control: BrightnessControl?,
        cachedBrightness: Double
    ) -> ReplacementExecutionResult {
        guard let control else { return .failure }
        let live = control.currentBrightness()
        let current = live ?? MetricValueStep.adjusted(cachedBrightness, delta: 0)
        let target = MetricValueStep.adjusted(current, delta: delta)
        guard control.setBrightness(target) else { return .failure }
        return ReplacementExecutionResult(
            succeeded: true,
            hudMetricID: MetricID.displayBrightness,
            hudValue: target,
            hudIsMuted: false,
            usedCachedValue: live == nil
        )
    }
}
