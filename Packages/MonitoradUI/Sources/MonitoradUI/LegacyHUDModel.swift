import SwiftUI

/// legacy HUD 패널이 관찰하는 표시 상태.
/// 값 갱신은 즉시 반영하고, 페이드는 `opacity`로 처리한다(애니메이션 없는 즉시 갱신).
public final class LegacyHUDModel: ObservableObject {
    @Published public private(set) var metricID: String
    @Published public private(set) var value: Double
    /// 음소거 상태. 볼륨 HUD가 빗금친 스피커 글리프를 그릴 때 쓴다.
    @Published public private(set) var isMuted: Bool
    @Published public private(set) var opacity: Double

    public init(metricID: String = "", value: Double = 0, isMuted: Bool = false, opacity: Double = 1) {
        self.metricID = metricID
        self.value = value
        self.isMuted = isMuted
        self.opacity = min(max(opacity, 0), 1)
    }

    public func update(metricID: String, value: Double, isMuted: Bool, opacity: Double) {
        self.metricID = metricID
        self.value = min(max(value, 0), 1)
        self.isMuted = isMuted
        self.opacity = min(max(opacity, 0), 1)
    }
}
