import MonitoradCore
import XCTest

/// 팝오버 행 체크 비활성 정책: 선택된 unavailable 지표도 해제할 수 있어야 한다(회귀 방지).
final class MetricRowPolicyTests: XCTestCase {
    func testSelectedUnavailableMetricStaysDeselectable() {
        // 클램쉘 밝기처럼 선택된 unavailable 지표: 가용성 사유로 체크를 막지 않는다.
        XCTAssertNil(
            MetricRowPolicy.selectionDisabledReason(
                isSelected: true,
                unavailableReason: "내장 디스플레이가 없어 밝기를 읽을 수 없습니다",
                policyReason: nil
            )
        )
    }

    func testSelectedMetricUsesPolicyReasonOnly() {
        XCTAssertEqual(
            MetricRowPolicy.selectionDisabledReason(
                isSelected: true,
                unavailableReason: "가용성 사유",
                policyReason: "최소 1개는 표시해야 합니다"
            ),
            "최소 1개는 표시해야 합니다"
        )
    }

    func testUnselectedUnavailableMetricIsBlockedWithReason() {
        XCTAssertEqual(
            MetricRowPolicy.selectionDisabledReason(
                isSelected: false,
                unavailableReason: "가용성 사유",
                policyReason: "최대 3개까지 표시할 수 있습니다"
            ),
            "가용성 사유"
        )
    }

    func testUnselectedAvailableMetricUsesPolicyReason() {
        XCTAssertEqual(
            MetricRowPolicy.selectionDisabledReason(
                isSelected: false,
                unavailableReason: nil,
                policyReason: "최대 3개까지 표시할 수 있습니다"
            ),
            "최대 3개까지 표시할 수 있습니다"
        )
    }

    func testUnselectedAvailableMetricWithNoPolicyIsEnabled() {
        XCTAssertNil(
            MetricRowPolicy.selectionDisabledReason(
                isSelected: false,
                unavailableReason: nil,
                policyReason: nil
            )
        )
    }
}
