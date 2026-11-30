import CoreGraphics
import MonitoradCore
import XCTest

/// legacy HUD 글리프 실측 상수와 CGPath bounds.
final class LegacyGlyphGeometryTests: XCTestCase {
    func testMeasuredConstants() {
        XCTAssertEqual(LegacyGlyphGeometry.speakerSize, CGSize(width: 37.0, height: 53.8))
        XCTAssertEqual(LegacyGlyphGeometry.speakerBodySize, CGSize(width: 18.3, height: 27.0))
        XCTAssertEqual(LegacyGlyphGeometry.speakerBodyCornerRadius, 4.7, accuracy: 0.0001)
        XCTAssertEqual(LegacyGlyphGeometry.waveChords, [72.8, 53.9, 34.6])
        XCTAssertEqual(LegacyGlyphGeometry.waveSagittas, [18.0, 16.5, 12.1])
        XCTAssertEqual(LegacyGlyphGeometry.waveStrokeWidth, 3.34, accuracy: 0.0001)

        XCTAssertEqual(LegacyGlyphGeometry.brightnessRingOuterRadius, 24.0, accuracy: 0.0001)
        XCTAssertEqual(LegacyGlyphGeometry.brightnessRingInnerRadius, 18.0, accuracy: 0.0001)
        XCTAssertEqual(
            LegacyGlyphGeometry.brightnessRingOuterRadius - LegacyGlyphGeometry.brightnessRingInnerRadius,
            LegacyGlyphGeometry.brightnessRingStrokeWidth,
            accuracy: 0.0001
        )
        XCTAssertEqual(LegacyGlyphGeometry.brightnessRayCount, 8)
        XCTAssertEqual(LegacyGlyphGeometry.brightnessRaySize, CGSize(width: 6.0, height: 24.0))
        XCTAssertEqual(LegacyGlyphGeometry.brightnessRayRadiusRange, 32.0...56.0)
        XCTAssertEqual(LegacyGlyphGeometry.brightnessRaySpacingDegrees, 45.0, accuracy: 0.0001)
    }

    func testGlyphMappingByMetricID() {
        XCTAssertEqual(LegacyGlyphGeometry.glyph(forMetricID: MetricID.volume)?.kind, .volume)
        XCTAssertEqual(LegacyGlyphGeometry.glyph(forMetricID: MetricID.displayBrightness)?.kind, .brightness)
        XCTAssertNil(LegacyGlyphGeometry.glyph(forMetricID: "unknown-metric"))
    }

    func testMutedVolumeSelectsSlashGlyph() {
        XCTAssertEqual(LegacyGlyphGeometry.glyph(forMetricID: MetricID.volume, isMuted: false)?.kind, .volume)
        XCTAssertEqual(LegacyGlyphGeometry.glyph(forMetricID: MetricID.volume, isMuted: true)?.kind, .volumeMuted)
        // 밝기는 음소거 개념이 없어 항상 일반 글리프.
        XCTAssertEqual(LegacyGlyphGeometry.glyph(forMetricID: MetricID.displayBrightness, isMuted: true)?.kind, .brightness)
    }

    func testMutedGlyphHasSpeakerFillAndDiagonalSlash() {
        let glyph = LegacyGlyphGeometry.volumeMutedGlyph

        let fillBounds = glyph.fillPaths.reduce(CGRect.null) { $0.union($1.boundingBox) }
        XCTAssertEqual(fillBounds.width, LegacyGlyphGeometry.speakerSize.width, accuracy: 0.5)
        XCTAssertEqual(fillBounds.height, LegacyGlyphGeometry.speakerSize.height, accuracy: 0.5)

        // 웨이브 대신 슬래시 스트로크 하나.
        XCTAssertEqual(glyph.strokePaths.count, 1)
        let slashBounds = glyph.strokePaths[0].boundingBox
        XCTAssertEqual(slashBounds.width, slashBounds.height, accuracy: 1.0, "45도 대각선이어야 한다")
        XCTAssertEqual(glyph.strokeWidth, LegacyGlyphGeometry.muteSlashStrokeWidth, accuracy: 0.0001)
        XCTAssertEqual(glyph.kind, .volumeMuted)
    }

    func testSpeakerFillMatchesMeasuredSize() {
        let glyph = LegacyGlyphGeometry.volumeGlyph
        let fillBounds = glyph.fillPaths
            .reduce(CGRect.null) { $0.union($1.boundingBox) }

        XCTAssertEqual(fillBounds.width, LegacyGlyphGeometry.speakerSize.width, accuracy: 0.5)
        XCTAssertEqual(fillBounds.height, LegacyGlyphGeometry.speakerSize.height, accuracy: 0.5)
        XCTAssertEqual(glyph.strokePaths.count, 3)
        XCTAssertEqual(glyph.strokeWidth, LegacyGlyphGeometry.waveStrokeWidth, accuracy: 0.0001)
    }

    func testWaveArcsMatchChordAndSagitta() {
        let glyph = LegacyGlyphGeometry.volumeGlyph

        for (index, stroke) in glyph.strokePaths.enumerated() {
            let bounds = stroke.boundingBox
            XCTAssertEqual(bounds.width, LegacyGlyphGeometry.waveSagittas[index], accuracy: 0.5)
            XCTAssertEqual(bounds.height, LegacyGlyphGeometry.waveChords[index], accuracy: 0.5)
        }
    }

    func testBrightnessRingAndRays() {
        let glyph = LegacyGlyphGeometry.brightnessGlyph

        XCTAssertEqual(glyph.strokePaths.count, 1, "링은 스트로크 도형 하나")
        let ringBounds = glyph.strokePaths[0].boundingBox
        let ringRadius = (LegacyGlyphGeometry.brightnessRingOuterRadius + LegacyGlyphGeometry.brightnessRingInnerRadius) / 2
        XCTAssertEqual(ringBounds.width, ringRadius * 2, accuracy: 0.5)
        XCTAssertEqual(ringBounds.height, ringRadius * 2, accuracy: 0.5)
        XCTAssertEqual(glyph.strokeWidth, 6.0, accuracy: 0.0001)

        XCTAssertEqual(glyph.fillPaths.count, LegacyGlyphGeometry.brightnessRayCount)
        // 첫 광선은 오른쪽(0°)이라 긴 축이 가로로 놓인다.
        let firstRay = glyph.fillPaths[0].boundingBox
        XCTAssertEqual(firstRay.width, LegacyGlyphGeometry.brightnessRaySize.height, accuracy: 0.5)
        XCTAssertEqual(firstRay.height, LegacyGlyphGeometry.brightnessRaySize.width, accuracy: 0.5)

        XCTAssertEqual(glyph.designBounds.width, 112.0, accuracy: 0.5)
        XCTAssertEqual(glyph.designBounds.height, 112.0, accuracy: 0.5)
    }

    func testScaledGlyphFitsAndCentersInIconRect() {
        let rect = CGRect(x: 12, y: 20, width: 80, height: 80)

        for glyph in [
            LegacyGlyphGeometry.volumeGlyph,
            LegacyGlyphGeometry.volumeMutedGlyph,
            LegacyGlyphGeometry.brightnessGlyph,
        ] {
            let scaled = LegacyGlyphGeometry.scaled(glyph, toFit: rect)
            XCTAssertGreaterThanOrEqual(scaled.designBounds.minX, rect.minX - 0.001)
            XCTAssertGreaterThanOrEqual(scaled.designBounds.minY, rect.minY - 0.001)
            XCTAssertLessThanOrEqual(scaled.designBounds.maxX, rect.maxX + 0.001)
            XCTAssertLessThanOrEqual(scaled.designBounds.maxY, rect.maxY + 0.001)
            XCTAssertEqual(scaled.designBounds.midX, rect.midX, accuracy: 0.5)
            XCTAssertEqual(scaled.designBounds.midY, rect.midY, accuracy: 0.5)
        }
    }

    func testScaledVolumeFillsWidth() {
        let scaled = LegacyGlyphGeometry.scaled(
            LegacyGlyphGeometry.volumeGlyph,
            toFit: CGRect(x: 0, y: 0, width: 80, height: 80)
        )

        XCTAssertEqual(scaled.designBounds.width, 80, accuracy: 0.5)
        XCTAssertEqual(scaled.strokeWidth, LegacyGlyphGeometry.waveStrokeWidth * 80 / LegacyGlyphGeometry.volumeGlyph.designBounds.width, accuracy: 0.05)
    }
}
