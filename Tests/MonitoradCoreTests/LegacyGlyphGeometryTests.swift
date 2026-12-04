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

    private func paintedBounds(_ glyph: LegacyGlyphGeometry.Glyph) -> CGRect {
        var union = CGRect.null
        for path in glyph.fillPaths {
            union = union.union(path.boundingBox)
        }
        for path in glyph.strokePaths {
            union = union.union(path.boundingBox.insetBy(
                dx: -glyph.strokeWidth / 2,
                dy: -glyph.strokeWidth / 2
            ))
        }
        return union
    }

    func testMutedSpeakerKeepsUnmutedSize() {
        let iconFrame = CGRect(x: 0, y: 0, width: 80, height: 80)
        let scaledUnmuted = LegacyGlyphGeometry.scaled(LegacyGlyphGeometry.volumeGlyph, toFit: iconFrame)
        let scaledMuted = LegacyGlyphGeometry.scaled(LegacyGlyphGeometry.volumeMutedGlyph, toFit: iconFrame)
        let unmutedFill = scaledUnmuted.fillPaths.reduce(CGRect.null) { $0.union($1.boundingBox) }
        let mutedFill = scaledMuted.fillPaths.reduce(CGRect.null) { $0.union($1.boundingBox) }

        // 같은 designBounds를 써서 fit 스케일이 같고, 스피커 크기는 변하지 않는다.
        XCTAssertEqual(scaledMuted.designBounds, scaledUnmuted.designBounds)
        XCTAssertEqual(unmutedFill.width, mutedFill.width, accuracy: 0.5)
        XCTAssertEqual(unmutedFill.height, mutedFill.height, accuracy: 0.5)
        // 비음소거 기준 스피커 렌더 크기(약 35×51pt).
        XCTAssertEqual(unmutedFill.width, 35.0, accuracy: 1.0)
        XCTAssertEqual(unmutedFill.height, 51.0, accuracy: 1.0)
    }

    func testGlyphPaintedCenterMatchesIconFrameCenter() {
        let iconFrame = CGRect(x: 0, y: 0, width: 80, height: 80)

        // 음소거(빗금 스피커)는 파형이 빠져도 그린 내용 중심이 아이콘 중앙에 와야 한다.
        let muted = LegacyGlyphGeometry.scaled(LegacyGlyphGeometry.volumeMutedGlyph, toFit: iconFrame)
        let mutedBounds = paintedBounds(muted)
        XCTAssertEqual(mutedBounds.midX, iconFrame.midX, accuracy: 0.5)
        XCTAssertEqual(mutedBounds.midY, iconFrame.midY, accuracy: 0.5)

        // 웨이브 1~3날개 변형도 모두 중심이 같다.
        for waveCount in 1...3 {
            let glyph = LegacyGlyphGeometry.volumeGlyph(waveCount: waveCount)
            let scaled = LegacyGlyphGeometry.scaled(glyph, toFit: iconFrame)
            let bounds = paintedBounds(scaled)
            XCTAssertEqual(bounds.midX, iconFrame.midX, accuracy: 0.5)
            XCTAssertEqual(bounds.midY, iconFrame.midY, accuracy: 0.5)
        }
    }

    func testVolumeWaveCountBands() {
        XCTAssertEqual(LegacyGlyphGeometry.volumeWaveCount(for: 0), 1)
        XCTAssertEqual(LegacyGlyphGeometry.volumeWaveCount(for: 0.32), 1)
        XCTAssertEqual(LegacyGlyphGeometry.volumeWaveCount(for: 1.0 / 3.0), 2)
        XCTAssertEqual(LegacyGlyphGeometry.volumeWaveCount(for: 0.5), 2)
        XCTAssertEqual(LegacyGlyphGeometry.volumeWaveCount(for: 0.66), 2)
        XCTAssertEqual(LegacyGlyphGeometry.volumeWaveCount(for: 2.0 / 3.0), 3)
        XCTAssertEqual(LegacyGlyphGeometry.volumeWaveCount(for: 1.0), 3)
        XCTAssertEqual(LegacyGlyphGeometry.volumeWaveCount(for: .nan), 1)
    }

    func testVolumeWaveSymbolNames() {
        XCTAssertEqual(LegacyGlyphGeometry.volumeWaveSymbolName(for: 0.1), "speaker.wave.1.fill")
        XCTAssertEqual(LegacyGlyphGeometry.volumeWaveSymbolName(for: 1.0 / 3.0), "speaker.wave.2.fill")
        XCTAssertEqual(LegacyGlyphGeometry.volumeWaveSymbolName(for: 2.0 / 3.0), "speaker.wave.3.fill")
    }

    func testGlyphWaveCountFollowsValue() {
        XCTAssertEqual(LegacyGlyphGeometry.glyph(forMetricID: MetricID.volume, value: 0.2)?.strokePaths.count, 1)
        XCTAssertEqual(LegacyGlyphGeometry.glyph(forMetricID: MetricID.volume, value: 0.5)?.strokePaths.count, 2)
        XCTAssertEqual(LegacyGlyphGeometry.glyph(forMetricID: MetricID.volume, value: 0.8)?.strokePaths.count, 3)

        // 음소거는 값과 무관하게 슬래시 1개.
        let muted = LegacyGlyphGeometry.glyph(forMetricID: MetricID.volume, isMuted: true, value: 0.8)
        XCTAssertEqual(muted?.kind, .volumeMuted)
        XCTAssertEqual(muted?.strokePaths.count, 1)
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
