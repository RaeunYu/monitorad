import Foundation

/// 값 변경 스텝 계산(순수).
public enum MetricValueStep {
    /// 볼륨/밝기 1/16 스텝.
    public static let step: Double = 1.0 / 16.0

    /// 현재 값에 delta를 더한 뒤 0...1로 clamp한다.
    public static func adjusted(_ value: Double, delta: Double) -> Double {
        let base = value.isFinite ? value : 0
        return min(max(base + delta, 0), 1)
    }

    /// 음소거 토글.
    public static func toggledMute(_ isMuted: Bool) -> Bool {
        !isMuted
    }
}

/// replacement 모드에서 미디어 키를 시스템에 넘길지 소비할지 결정하는 순수 로직.
public enum ReplacementDecision {
    /// 판단에 필요한 현재 상태.
    public struct Context: Equatable {
        /// 사용자가 replacement 모드를 켰는지(HUD 대체 토글).
        public let replacementEnabled: Bool
        /// Accessibility 권한이 있는지.
        public let accessibilityTrusted: Bool
        /// 볼륨을 직접 조절할 수 있는지(가용성 + write 경로).
        public let volumeAdjustable: Bool
        /// 밝기를 직접 조절할 수 있는지(가용성 + write 경로).
        public let brightnessAdjustable: Bool

        public init(
            replacementEnabled: Bool,
            accessibilityTrusted: Bool,
            volumeAdjustable: Bool,
            brightnessAdjustable: Bool
        ) {
            self.replacementEnabled = replacementEnabled
            self.accessibilityTrusted = accessibilityTrusted
            self.volumeAdjustable = volumeAdjustable
            self.brightnessAdjustable = brightnessAdjustable
        }
    }

    /// 소비 시 수행할 동작.
    public enum Operation: Equatable {
        /// 지표 값을 delta만큼 조절한다(1/16 스텝).
        case adjust(metricID: String, delta: Double)
        /// 음소거를 토글한다.
        case toggleMute(metricID: String)
    }

    /// 판단 결과.
    public enum Action: Equatable {
        /// 이벤트를 소비하고 동작을 수행한다.
        case consume(operation: Operation)
        /// 값 변경 없이 이벤트만 소비한다(keyUp 등).
        case consumeOnly
        /// 시스템으로 통과시킨다(companion: 시스템 HUD 유지).
        case passThrough

        public var shouldConsume: Bool {
            self != .passThrough
        }
    }

    /// 미디어 키 명령에 대한 replacement 동작을 결정한다.
    /// replacement가 꺼져 있거나 권한이 없거나 대상 지표를 직접 조절할 수 없으면 통과시킨다.
    public static func action(for command: MediaKeyCommand, context: Context) -> Action {
        guard context.replacementEnabled, context.accessibilityTrusted else {
            return .passThrough
        }

        switch command.key {
        case .volumeDown, .volumeUp, .mute:
            guard context.volumeAdjustable else { return .passThrough }
        case .brightnessDown, .brightnessUp:
            guard context.brightnessAdjustable else { return .passThrough }
        }

        // keyUp은 시스템에 넘기지 않고 값 변경 없이 소비만 한다.
        guard command.phase == .keyDown else { return .consumeOnly }

        switch command.key {
        case .volumeDown:
            return .consume(operation: .adjust(metricID: MetricID.volume, delta: -MetricValueStep.step))
        case .volumeUp:
            return .consume(operation: .adjust(metricID: MetricID.volume, delta: MetricValueStep.step))
        case .mute:
            return .consume(operation: .toggleMute(metricID: MetricID.volume))
        case .brightnessDown:
            return .consume(operation: .adjust(metricID: MetricID.displayBrightness, delta: -MetricValueStep.step))
        case .brightnessUp:
            return .consume(operation: .adjust(metricID: MetricID.displayBrightness, delta: MetricValueStep.step))
        }
    }
}
