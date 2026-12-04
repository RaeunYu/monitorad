import Foundation

/// 팝오버 지표 행의 체크 비활성 사유 계산(순수).
///
/// 선택된 행은 **해제가 가능해야** 하므로 가용성 사유(unavailable)로 체크를 막지 않는다.
/// 가용성 사유는 행의 별도 텍스트로 보여 주고, 체크 비활성은 정책 사유(최소 1개·최대 3개·미지원)만 쓴다.
/// 선택되지 않은 행은 가용성 사유가 있으면 선택 자체를 막는다.
public enum MetricRowPolicy {
    public static func selectionDisabledReason(
        isSelected: Bool,
        unavailableReason: String?,
        policyReason: String?
    ) -> String? {
        if isSelected {
            return policyReason
        }
        return unavailableReason ?? policyReason
    }
}
