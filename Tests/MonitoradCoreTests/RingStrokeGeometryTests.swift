import MonitoradCore
import XCTest

/// 메뉴바 링 스트로크 내부 정렬(클리핑 방지) 계산.
final class RingStrokeGeometryTests: XCTestCase {
    func testLargeRingPaintedExtentFitsMenuBarHeight() {
        // 큰 링 22pt, 진행 arc 두께 2.86pt(=22*0.13, 최소 2pt), 여백 0.5pt.
        let diameter = 22.0
        let lineWidth = 2.86
        let centerline = (diameter - RingStrokeGeometry.edgeMargin * 2 - lineWidth) / 2

        XCTAssertEqual(RingStrokeGeometry.strokeInset(lineWidth: lineWidth), 0.5 + 1.43, accuracy: 0.0001)
        XCTAssertEqual(
            RingStrokeGeometry.centerlineRadius(diameter: diameter, lineWidth: lineWidth),
            centerline,
            accuracy: 0.0001
        )
        // painted extent는 지름(22pt)보다 2*여백만큼 작아 상하 클리핑이 없다.
        XCTAssertEqual(
            RingStrokeGeometry.paintedDiameter(diameter: diameter, lineWidth: lineWidth),
            22.0 - RingStrokeGeometry.edgeMargin * 2,
            accuracy: 0.0001
        )
        XCTAssertLessThan(RingStrokeGeometry.paintedDiameter(diameter: diameter, lineWidth: lineWidth), 22.0)
    }

    func testSmallRingUsesSameInnerAlignmentRule() {
        let diameter = 17.0
        let lineWidth = 2.21 // max(2, 17*0.13)
        let centerline = (diameter - RingStrokeGeometry.edgeMargin * 2 - lineWidth) / 2

        XCTAssertEqual(
            RingStrokeGeometry.centerlineRadius(diameter: diameter, lineWidth: lineWidth),
            centerline,
            accuracy: 0.0001
        )
        XCTAssertEqual(
            RingStrokeGeometry.paintedDiameter(diameter: diameter, lineWidth: lineWidth),
            17.0 - RingStrokeGeometry.edgeMargin * 2,
            accuracy: 0.0001
        )
        XCTAssertLessThan(RingStrokeGeometry.paintedDiameter(diameter: diameter, lineWidth: lineWidth), 17.0)
    }

    func testTrackAndProgressShareCenterline() {
        // 트랙(strokeBorder) 중심선 = (d - 2m)/2 - w/2, 진행 arc 중심선 = (d - 2m - w)/2로 동일해야
        // 초록 arc가 회색 트랙 안에 정확히 겹친다.
        for diameter in [22.0, 17.0] {
            let lineWidth = max(2.0, diameter * 0.13)
            let trackCenterline = (diameter - RingStrokeGeometry.edgeMargin * 2) / 2 - lineWidth / 2
            XCTAssertEqual(
                RingStrokeGeometry.centerlineRadius(diameter: diameter, lineWidth: lineWidth),
                trackCenterline,
                accuracy: 0.0001
            )
        }
    }

    func testDegenerateLineWidthDoesNotProduceNegativeRadius() {
        XCTAssertEqual(RingStrokeGeometry.centerlineRadius(diameter: 10, lineWidth: 20), 0)
        XCTAssertEqual(RingStrokeGeometry.strokeInset(lineWidth: -1), 0)
    }
}
