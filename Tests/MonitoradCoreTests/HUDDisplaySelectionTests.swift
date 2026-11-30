import CoreGraphics
import MonitoradCore
import XCTest

/// HUD 표시 화면 선택(마우스 위치 → 화면, 없으면 주 디스플레이 fallback).
final class HUDDisplaySelectionTests: XCTestCase {
    private let mainFrame = CGRect(x: 0, y: 0, width: 1440, height: 900)
    private let secondaryFrame = CGRect(x: 1440, y: 0, width: 1920, height: 1080)

    func testPointOnMainScreenSelectsMain() {
        let selected = HUDDisplaySelection.screenFrame(
            containing: CGPoint(x: 100, y: 200),
            screenFrames: [mainFrame, secondaryFrame],
            fallback: mainFrame
        )
        XCTAssertEqual(selected, mainFrame)
    }

    func testPointOnSecondaryScreenSelectsSecondary() {
        let selected = HUDDisplaySelection.screenFrame(
            containing: CGPoint(x: 2000, y: 500),
            screenFrames: [mainFrame, secondaryFrame],
            fallback: mainFrame
        )
        XCTAssertEqual(selected, secondaryFrame)
    }

    func testPointOutsideEveryScreenUsesFallback() {
        let selected = HUDDisplaySelection.screenFrame(
            containing: CGPoint(x: 5000, y: 5000),
            screenFrames: [mainFrame, secondaryFrame],
            fallback: mainFrame
        )
        XCTAssertEqual(selected, mainFrame)
    }

    func testEmptyScreenListUsesFallback() {
        let selected = HUDDisplaySelection.screenFrame(
            containing: CGPoint(x: 0, y: 0),
            screenFrames: [],
            fallback: secondaryFrame
        )
        XCTAssertEqual(selected, secondaryFrame)
    }
}
