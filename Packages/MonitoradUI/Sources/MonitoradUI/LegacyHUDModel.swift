import MonitoradCore
import SwiftUI

/// legacy HUD 패널이 관찰하는 표시 상태.
/// 값 갱신은 즉시 반영하고, 페이드는 `opacity`로 처리한다(애니메이션 없는 즉시 갱신).
public final class LegacyHUDModel: ObservableObject {
    /// 표시 중인 내용(지표 또는 기기 연결). nil이면 그릴 것이 없다.
    @Published public private(set) var content: HUDContent?
    @Published public private(set) var opacity: Double

    public init(content: HUDContent? = nil, opacity: Double = 1) {
        self.content = content
        self.opacity = min(max(opacity, 0), 1)
    }

    public func update(content: HUDContent?, opacity: Double) {
        self.content = content
        self.opacity = min(max(opacity, 0), 1)
    }

    /// 기존 메트릭 호출부 호환 API.
    public func update(metricID: String, value: Double, isMuted: Bool, opacity: Double) {
        update(
            content: .metric(metricID: metricID, value: min(max(value, 0), 1), isMuted: isMuted),
            opacity: opacity
        )
    }
}
