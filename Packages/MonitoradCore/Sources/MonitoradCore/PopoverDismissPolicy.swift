import CoreGraphics

/// 팝오버 바깥 클릭 닫힘 판정(순수 함수).
///
/// 화면 좌표계 기준 클릭 위치가 팝오버·status item 영역 밖이면 닫는다.
/// `LSUIElement` 앱은 활성 상태가 아닐 수 있으므로, 앱은 전역/로컬 마우스 다운 모니터에서
/// 이 판정을 호출한다.
public enum PopoverDismissPolicy {
    /// 클릭 시 팝오버를 닫아야 하는지 판정한다.
    /// - 팝오버가 닫혀 있으면 아무것도 하지 않는다(`false`).
    /// - 클릭이 팝오버 영역 안이면 닫지 않는다.
    /// - 클릭이 status item 영역 안이면 기존 토글 동작에 맡기고 닫지 않는다.
    /// - 그 밖의 영역(바탕화면·다른 앱 창 등)이면 닫는다.
    public static func shouldDismissOnClick(
        point: CGPoint,
        popoverFrame: CGRect,
        statusItemFrame: CGRect,
        isShown: Bool
    ) -> Bool {
        guard isShown else { return false }
        if popoverFrame.contains(point) { return false }
        if statusItemFrame.contains(point) { return false }
        return true
    }
}
