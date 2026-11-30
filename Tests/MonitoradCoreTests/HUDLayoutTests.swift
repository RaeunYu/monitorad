import CoreGraphics
import MonitoradCore
import XCTest

/// legacy HUD 카드·미터·존·블록 배치.
final class HUDLayoutTests: XCTestCase {
    func testCardIsCenteredAtBottomOfVisibleFrame() {
        let visibleFrame = CGRect(x: 0, y: 0, width: 1440, height: 900)
        let layout = HUDLayout.resolve(visibleFrame: visibleFrame)

        XCTAssertEqual(layout.cardFrame, CGRect(x: 620, y: 100, width: 200, height: 200))
        XCTAssertEqual(layout.cardFrame.midX, visibleFrame.midX)
        XCTAssertEqual(layout.cardFrame.minY, visibleFrame.minY + HUDLayout.bottomMargin)
    }

    func testCardRespectsDockShrunkVisibleFrame() {
        // Dock이 아래를 차지해 visibleFrame.minY가 올라간 경우.
        let visibleFrame = CGRect(x: 0, y: 50, width: 1440, height: 850)
        let layout = HUDLayout.resolve(visibleFrame: visibleFrame)

        XCTAssertEqual(layout.cardFrame.minY, 150)
        XCTAssertTrue(visibleFrame.contains(layout.cardFrame))
    }

    func testCardStaysInsideVisibleFrameOnSmallScreen() {
        let visibleFrame = CGRect(x: 0, y: 0, width: 800, height: 600)
        let layout = HUDLayout.resolve(visibleFrame: visibleFrame)

        XCTAssertEqual(layout.cardFrame.minX, 300)
        XCTAssertTrue(visibleFrame.contains(layout.cardFrame))
    }

    func testFilledBlockCountRoundsValue() {
        XCTAssertEqual(HUDLayout.filledBlockCount(for: 0.0), 0)
        XCTAssertEqual(HUDLayout.filledBlockCount(for: 0.03), 0)
        XCTAssertEqual(HUDLayout.filledBlockCount(for: 0.04), 1)
        XCTAssertEqual(HUDLayout.filledBlockCount(for: 0.5), 8)
        XCTAssertEqual(HUDLayout.filledBlockCount(for: 0.97), 16)
        XCTAssertEqual(HUDLayout.filledBlockCount(for: 1.0), 16)
        XCTAssertEqual(HUDLayout.filledBlockCount(for: 1.5), 16)
        XCTAssertEqual(HUDLayout.filledBlockCount(for: -0.2), 0)
        XCTAssertEqual(HUDLayout.filledBlockCount(for: .nan), 0)
        XCTAssertEqual(HUDLayout.blockCount, 16)
    }

    func testBlockFramesAreSpacedInsideMeterZone() {
        let layout = HUDLayout.cardContent

        XCTAssertEqual(layout.blockFrames.count, 16)
        for block in layout.blockFrames {
            XCTAssertEqual(block.size, CGSize(width: 7.5, height: 7.5))
            XCTAssertTrue(layout.barZoneFrame.contains(block), "블록이 미터 존 안에 있어야 한다")
        }
        XCTAssertGreaterThanOrEqual(layout.blockFrames[0].minX, HUDLayout.horizontalInset)
        XCTAssertLessThanOrEqual(
            layout.blockFrames[15].maxX,
            HUDLayout.cardSize.width - HUDLayout.horizontalInset
        )
        for index in 1..<layout.blockFrames.count {
            XCTAssertEqual(
                layout.blockFrames[index].minX - layout.blockFrames[index - 1].maxX,
                HUDLayout.blockSpacing,
                accuracy: 0.0001
            )
        }
        XCTAssertEqual(layout.blockFrames[0].midY, layout.barZoneFrame.midY, accuracy: 0.0001)
    }

    func testZonesUseMeasuredHeights() {
        let layout = HUDLayout.cardContent

        XCTAssertEqual(layout.iconZoneFrame.height, 100)
        XCTAssertEqual(layout.barZoneFrame.height, 80)
        XCTAssertEqual(layout.iconZoneFrame.maxY, layout.barZoneFrame.minY, accuracy: 0.0001)
        XCTAssertEqual(HUDLayout.cardSize, CGSize(width: 200, height: 200))
        XCTAssertEqual(HUDLayout.cornerRadius, 16)
        XCTAssertEqual(HUDLayout.iconSize, 80)
        XCTAssertEqual(HUDLayout.iconOpacity, 0.7, accuracy: 0.0001)
    }

    func testBottomMarginIsRaisedAboveMenuBar() {
        // 메뉴바 기준 약 2칸(≈40pt) 상향한 값.
        XCTAssertEqual(HUDLayout.bottomMargin, 100)
    }

    func testIconFrameIsCenteredInIconZone() {
        let layout = HUDLayout.cardContent

        XCTAssertEqual(layout.iconFrame.size, CGSize(width: 80, height: 80))
        XCTAssertEqual(layout.iconFrame.midX, layout.iconZoneFrame.midX, accuracy: 0.5)
        XCTAssertEqual(layout.iconFrame.midY, layout.iconZoneFrame.midY, accuracy: 0.5)
    }

    func testRenderedGlyphBBoxIsCenteredInIconZone() {
        let layout = HUDLayout.cardContent

        for glyph in [
            LegacyGlyphGeometry.volumeGlyph,
            LegacyGlyphGeometry.brightnessGlyph,
        ] {
            let scaled = LegacyGlyphGeometry.scaled(glyph, toFit: layout.iconFrame)

            // 렌더 bbox 중심 = 아이콘 프레임 중심 = 아이콘 존 세로 중앙 (±0.5pt).
            XCTAssertEqual(scaled.designBounds.midX, layout.iconFrame.midX, accuracy: 0.5)
            XCTAssertEqual(scaled.designBounds.midY, layout.iconFrame.midY, accuracy: 0.5)
            XCTAssertEqual(scaled.designBounds.midX, layout.iconZoneFrame.midX, accuracy: 0.5)
            XCTAssertEqual(scaled.designBounds.midY, layout.iconZoneFrame.midY, accuracy: 0.5)
            XCTAssertGreaterThanOrEqual(scaled.designBounds.minY, layout.iconFrame.minY - 0.001)
            XCTAssertLessThanOrEqual(scaled.designBounds.maxY, layout.iconFrame.maxY + 0.001)
        }
    }
}
