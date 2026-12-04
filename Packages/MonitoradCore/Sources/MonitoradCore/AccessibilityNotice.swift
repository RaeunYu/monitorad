import Foundation

/// Accessibility 권한 안내 문구와 노출 규칙.
public enum AccessibilityNotice {
    /// 팝오버의 안내 행 문구. replacement 모드의 권한 요구와 companion 폴백을 알린다.
    public static var message: String {
        LocalizedStrings.localized(
            "accessibility.notice",
            fallback: "HUD 대체를 켜면 키 가로채기에 Accessibility 권한이 필요합니다. 권한이 없으면 시스템 HUD를 유지하는 companion 모드로 동작합니다."
        )
    }

    /// 권한이 없을 때만 안내 행을 노출한다. 권한이 있으면 숨긴다.
    public static func shouldShow(isTrusted: Bool) -> Bool {
        !isTrusted
    }
}
