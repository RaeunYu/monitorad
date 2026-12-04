import Foundation

/// replacement tap이 설치된 레벨(진단·상태 표시용).
public enum ReplacementTapLevel: String, Equatable {
    /// HID 레벨 tap. 시스템 HUD보다 먼저 미디어 키를 소비한다.
    case hid
    /// session 레벨 tap. HID 생성 실패 시 폴백.
    case session
}

/// 팝오버에 한 줄로 표시하는 replacement 상태.
///
/// replacement 판정·소비 로직과 무관한 표시 전용 순수 모델이다.
/// 토글이 꺼져 있으면 nil(행 숨김).
public enum ReplacementStatus: Equatable {
    /// HID tap으로 동작 중.
    case hidTapActive
    /// 토글은 켰지만 Accessibility 권한이 없어 companion으로 동작 중.
    case needsAccessibilityPermission
    /// HID tap 생성 실패로 session tap으로 폴백 중(시스템 HUD가 함께 보일 수 있음).
    case sessionFallback
    /// 권한은 있지만 tap이 설치되지 않음.
    case tapNotInstalled

    /// 현재 설정·권한·tap 레벨로 표시 상태를 결정한다.
    public static func resolve(
        replacementEnabled: Bool,
        accessibilityTrusted: Bool,
        tapLevel: ReplacementTapLevel?
    ) -> ReplacementStatus? {
        guard replacementEnabled else { return nil }
        guard accessibilityTrusted else { return .needsAccessibilityPermission }
        switch tapLevel {
        case .hid:
            return .hidTapActive
        case .session:
            return .sessionFallback
        case nil:
            return .tapNotInstalled
        }
    }

    /// 로컬라이제이션 키(하드코딩 문구 금지).
    public var localizationKey: String {
        switch self {
        case .hidTapActive:
            return "popover.replacementStatus.hidActive"
        case .needsAccessibilityPermission:
            return "popover.replacementStatus.needsPermission"
        case .sessionFallback:
            return "popover.replacementStatus.sessionFallback"
        case .tapNotInstalled:
            return "popover.replacementStatus.notInstalled"
        }
    }

    /// 사용자 노출 문구. 키가 없을 때를 위한 한국어 폴백을 포함한다.
    public var message: String {
        switch self {
        case .hidTapActive:
            return LocalizedStrings.localized(localizationKey, fallback: "replacement: HID tap 활성")
        case .needsAccessibilityPermission:
            return LocalizedStrings.localized(localizationKey, fallback: "replacement: Accessibility 권한 필요")
        case .sessionFallback:
            return LocalizedStrings.localized(
                localizationKey,
                fallback: "replacement: HID tap 실패 — session 폴백으로 동작 중"
            )
        case .tapNotInstalled:
            return LocalizedStrings.localized(localizationKey, fallback: "replacement: tap 미설치")
        }
    }
}
