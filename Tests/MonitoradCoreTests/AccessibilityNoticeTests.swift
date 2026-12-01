import MonitoradCore
import XCTest

/// Accessibility 권한 안내 노출 규칙과 문구.
final class AccessibilityNoticeTests: XCTestCase {
    func testNoticeIsShownOnlyWhenPermissionIsMissing() {
        XCTAssertTrue(AccessibilityNotice.shouldShow(isTrusted: false))
        XCTAssertFalse(AccessibilityNotice.shouldShow(isTrusted: true))
    }

    func testNoticeMessageExplainsPermissionAndCompanionFallback() {
        // v0.2에서 키 가로채기가 도입됐으므로 "도입 예정" 대신 권한 요구·companion 폴백을 안내한다.
        XCTAssertFalse(AccessibilityNotice.message.contains("v0.2"))
        XCTAssertTrue(AccessibilityNotice.message.contains("Accessibility"))
        XCTAssertTrue(AccessibilityNotice.message.contains("companion"))
        XCTAssertTrue(AccessibilityNotice.message.contains("권한"))
    }
}
