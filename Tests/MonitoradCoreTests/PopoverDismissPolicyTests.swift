import CoreGraphics
import MonitoradCore
import XCTest

/// 팝오버 바깥 클릭 닫힘 판정(순수 함수).
final class PopoverDismissPolicyTests: XCTestCase {
    private let popoverFrame = CGRect(x: 900, y: 500, width: 320, height: 360)
    private let statusItemFrame = CGRect(x: 1180, y: 960, width: 64, height: 22)

    func testHiddenPopoverNeverDismisses() {
        // 닫힌 상태에서는 어떤 클릭도 no-op.
        XCTAssertFalse(
            PopoverDismissPolicy.shouldDismissOnClick(
                point: CGPoint(x: 10, y: 10),
                popoverFrame: popoverFrame,
                statusItemFrame: statusItemFrame,
                isShown: false
            )
        )
    }

    func testClickInsidePopoverDoesNotDismiss() {
        XCTAssertFalse(
            PopoverDismissPolicy.shouldDismissOnClick(
                point: CGPoint(x: 1000, y: 600),
                popoverFrame: popoverFrame,
                statusItemFrame: statusItemFrame,
                isShown: true
            )
        )
    }

    func testClickOnStatusItemDoesNotDismiss() {
        // status item 클릭은 기존 토글 동작이 처리한다.
        XCTAssertFalse(
            PopoverDismissPolicy.shouldDismissOnClick(
                point: CGPoint(x: 1200, y: 970),
                popoverFrame: popoverFrame,
                statusItemFrame: statusItemFrame,
                isShown: true
            )
        )
    }

    func testClickOutsideDismisses() {
        // 바탕화면·다른 앱 창 클릭.
        XCTAssertTrue(
            PopoverDismissPolicy.shouldDismissOnClick(
                point: CGPoint(x: 200, y: 300),
                popoverFrame: popoverFrame,
                statusItemFrame: statusItemFrame,
                isShown: true
            )
        )
    }

    func testClickOnMenuBarOutsideStatusItemDismisses() {
        XCTAssertTrue(
            PopoverDismissPolicy.shouldDismissOnClick(
                point: CGPoint(x: 400, y: 970),
                popoverFrame: popoverFrame,
                statusItemFrame: statusItemFrame,
                isShown: true
            )
        )
    }

    func testNullStatusItemFrameStillDismissesOutsidePopover() {
        // status item 프레임을 얻지 못한 경우에도 팝오버 밖 클릭이면 닫는다.
        XCTAssertTrue(
            PopoverDismissPolicy.shouldDismissOnClick(
                point: CGPoint(x: 10, y: 10),
                popoverFrame: popoverFrame,
                statusItemFrame: .null,
                isShown: true
            )
        )
        // 팝오버 안 클릭은 프레임을 얻지 못해도 닫지 않는다.
        XCTAssertFalse(
            PopoverDismissPolicy.shouldDismissOnClick(
                point: CGPoint(x: 1000, y: 600),
                popoverFrame: popoverFrame,
                statusItemFrame: .null,
                isShown: true
            )
        )
    }
}
