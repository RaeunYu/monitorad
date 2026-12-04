import MonitoradCore
import XCTest

/// 팝오버에 표시하는 replacement 상태 한 줄(표시 전용 순수 모델).
final class ReplacementStatusTests: XCTestCase {
    func testDisabledHidesStatusRow() {
        XCTAssertNil(
            ReplacementStatus.resolve(
                replacementEnabled: false,
                accessibilityTrusted: true,
                tapLevel: .hid
            )
        )
    }

    func testMissingPermissionTakesPriorityOverTapState() {
        XCTAssertEqual(
            ReplacementStatus.resolve(
                replacementEnabled: true,
                accessibilityTrusted: false,
                tapLevel: nil
            ),
            .needsAccessibilityPermission
        )
        XCTAssertEqual(
            ReplacementStatus.resolve(
                replacementEnabled: true,
                accessibilityTrusted: false,
                tapLevel: .hid
            ),
            .needsAccessibilityPermission
        )
    }

    func testTrustedTapStates() {
        XCTAssertEqual(
            ReplacementStatus.resolve(
                replacementEnabled: true,
                accessibilityTrusted: true,
                tapLevel: .hid
            ),
            .hidTapActive
        )
        XCTAssertEqual(
            ReplacementStatus.resolve(
                replacementEnabled: true,
                accessibilityTrusted: true,
                tapLevel: .session
            ),
            .sessionFallback
        )
        XCTAssertEqual(
            ReplacementStatus.resolve(
                replacementEnabled: true,
                accessibilityTrusted: true,
                tapLevel: nil
            ),
            .tapNotInstalled
        )
    }

    func testLocalizationKeysAreDistinctAndMessagesNonEmpty() {
        let statuses: [ReplacementStatus] = [
            .hidTapActive,
            .needsAccessibilityPermission,
            .sessionFallback,
            .tapNotInstalled,
        ]
        XCTAssertEqual(Set(statuses.map(\.localizationKey)).count, statuses.count)
        XCTAssertTrue(statuses.allSatisfy { $0.localizationKey.hasPrefix("popover.replacementStatus.") })
        XCTAssertTrue(statuses.allSatisfy { !$0.message.isEmpty })
        XCTAssertTrue(statuses.allSatisfy { $0.message.hasPrefix("replacement:") })
    }
}
