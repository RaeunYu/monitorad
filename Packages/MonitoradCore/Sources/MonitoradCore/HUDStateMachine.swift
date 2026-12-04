import Foundation

/// legacy HUD 오버레이의 표시 상태 머신(순수 로직).
///
/// 표시·값 갱신·페이드·숨김 전이를 관리한다. 시간은 주입 가능한 clock으로 읽어
/// 단위 테스트에서 시간을 임의로 진행시킬 수 있다.
/// 표시 시간은 ``MonitoradSettings``의 범위(0.5~2.0초, 0.1초 단위)로 clamp한다.
public final class HUDStateMachine {
    /// HUD 표시 단계.
    public enum Visibility: Equatable {
        /// 화면에 표시되지 않음.
        case hidden
        /// 전체 불투명으로 표시 중.
        case visible
        /// 표시 시간 만료 후 페이드 아웃 중.
        case fading
    }

    /// 현재 HUD 표시 상태 스냅샷.
    public struct State: Equatable {
        public let visibility: Visibility
        /// 표시 중인 내용(지표 또는 기기 연결).
        public let content: HUDContent?
        /// 페이드 진행률(0...1). `visible`이면 0.
        public let fadeProgress: Double

        public static let hidden = State(visibility: .hidden, content: nil, fadeProgress: 0)

        /// 메트릭 표시일 때의 지표 ID(기존 호출부 호환).
        public var metricID: String? {
            guard case let .metric(metricID, _, _) = content else { return nil }
            return metricID
        }

        /// 16블록 미터에 쓰는 값. 기기 연결이면 배터리 값(없으면 0)이다.
        public var value: Double {
            content?.meterValue ?? 0
        }

        /// 음소거 상태(볼륨 HUD 글리프 선택). 기기 연결이면 false.
        public var isMuted: Bool {
            guard case let .metric(_, _, isMuted) = content else { return false }
            return isMuted
        }
    }

    /// 기본 페이드 시간(초).
    public static let defaultFadeDuration: TimeInterval = 0.25

    public private(set) var state: State

    private let clock: () -> TimeInterval
    private let fadeDuration: TimeInterval
    private var expiresAt: TimeInterval = 0
    private var fadeStartAt: TimeInterval?

    public init(
        clock: @escaping () -> TimeInterval = { ProcessInfo.processInfo.systemUptime },
        fadeDuration: TimeInterval = HUDStateMachine.defaultFadeDuration
    ) {
        self.clock = clock
        self.fadeDuration = fadeDuration
        self.state = .hidden
    }

    /// HUD가 화면에 떠 있는 상태인지(페이드 중 포함).
    public var isVisible: Bool {
        state.visibility != .hidden
    }

    /// HUD를 표시한다(메트릭 편의 API).
    public func show(metricID: String, value: Double, isMuted: Bool = false, duration: TimeInterval) {
        show(
            content: .metric(metricID: metricID, value: Self.clampedValue(value), isMuted: isMuted),
            duration: duration
        )
    }

    /// 블루투스 기기 연결 HUD를 표시한다.
    public func show(device: BluetoothDeviceInfo, duration: TimeInterval) {
        show(content: .deviceConnection(device), duration: duration)
    }

    /// 블루투스 기기 연결 해제 HUD를 표시한다.
    public func show(disconnectedDevice: BluetoothDeviceInfo, duration: TimeInterval) {
        show(content: .deviceDisconnection(disconnectedDevice), duration: duration)
    }

    /// 임의 content를 표시한다.
    ///
    /// 같은 content가 이미 표시 중이면 같은 패널에서 값만 갱신하고 표시 시간을 리셋한다.
    /// 다른 content로 바뀌면 내용을 전환하고 타이머를 리셋한다(새 HUD를 만들지 않는다).
    public func show(content: HUDContent, duration: TimeInterval) {
        let clampedDuration = MonitoradSettings.clampedHUDDuration(duration)
        expiresAt = clock() + clampedDuration
        fadeStartAt = nil
        state = State(visibility: .visible, content: content, fadeProgress: 0)
    }

    /// 시간 경과를 반영한다.
    /// 표시 시간이 지나면 `fading`으로 전환하고, 페이드가 끝나면 `hidden`이 된다.
    public func tick() {
        let now = clock()
        switch state.visibility {
        case .hidden:
            return
        case .visible:
            guard now >= expiresAt else { return }
            fadeStartAt = now
            state = State(
                visibility: .fading,
                content: state.content,
                fadeProgress: 0
            )
        case .fading:
            let start = fadeStartAt ?? now
            let progress = fadeDuration <= 0
                ? 1
                : min(max((now - start) / fadeDuration, 0), 1)
            if progress >= 1 {
                fadeStartAt = nil
                state = .hidden
            } else {
                state = State(
                    visibility: .fading,
                    content: state.content,
                    fadeProgress: progress
                )
            }
        }
    }

    /// 즉시 숨긴다(페이드 없음).
    public func hide() {
        fadeStartAt = nil
        state = .hidden
    }

    private static func clampedValue(_ value: Double) -> Double {
        guard value.isFinite else { return 0 }
        return min(max(value, 0), 1)
    }
}
