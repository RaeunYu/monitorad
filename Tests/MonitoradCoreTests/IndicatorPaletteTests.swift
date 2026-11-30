import MonitoradCore
import XCTest

/// 메뉴바 인디케이터 색 정책: 링은 단일 초록, 글리프는 흰색.
final class IndicatorPaletteTests: XCTestCase {
    func testRingGreenIsIOSBatteryGreen() {
        XCTAssertEqual(
            IndicatorPalette.ringGreen,
            MetricColor(red: 48.0 / 255.0, green: 209.0 / 255.0, blue: 88.0 / 255.0)
        )
    }

    func testGlyphColorIsWhite() {
        XCTAssertEqual(IndicatorPalette.glyphWhite, MetricColor(red: 1.0, green: 1.0, blue: 1.0))
    }

    func testPaletteIsIndependentFromPerMetricColors() {
        // 팝오버 체크리스트는 기존 지표별 색을 유지하므로 Metric 정의는 그대로 남는다.
        XCTAssertNotEqual(IndicatorPalette.ringGreen, MetricColor.volumeBlue)
        XCTAssertNotEqual(IndicatorPalette.ringGreen, MetricColor.brightnessOrange)
    }
}
