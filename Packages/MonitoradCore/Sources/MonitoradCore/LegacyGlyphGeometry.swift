import CoreGraphics
import Foundation

/// legacy HUD 글리프의 실측 비율 상수와 CGPath.
///
/// Apple HUD 자산(OSDUIHelper PDF)을 트레이싱하지 않고, `docs/research/tahoe-hud-feasibility.md`의
/// 실측 비율로 직접 그린다. design 좌표계는 HUD 카드와 같은 y-down이며, 경로는 원점 기준으로
/// 정규화되어 `designBounds`가 (0,0)에서 시작한다.
public enum LegacyGlyphGeometry {
    /// 글리프 종류.
    public enum Kind: Equatable {
        case volume
        case volumeMuted
        case brightness
    }

    /// 글리프 하나의 채움/스트로크 경로 묶음.
    public struct Glyph {
        public let kind: Kind
        /// 채움 도형(스피커 몸체·혼, 밝기 광선 캡슐).
        public let fillPaths: [CGPath]
        /// 스트로크 도형(스피커 웨이브 아크, 밝기 링).
        public let strokePaths: [CGPath]
        /// 스트로크 두께(design 좌표).
        public let strokeWidth: CGFloat
        /// 스트로크 두께를 포함한 전체 경계(design 좌표, 원점 정규화).
        public let designBounds: CGRect

        public var designSize: CGSize {
            designBounds.size
        }
    }

    // MARK: - 실측 상수

    /// 스피커 전체(몸체+혼) 크기.
    public static let speakerSize = CGSize(width: 37.0, height: 53.8)
    /// 스피커 몸체 크기.
    public static let speakerBodySize = CGSize(width: 18.3, height: 27.0)
    /// 스피커 몸체 코너 반경.
    public static let speakerBodyCornerRadius: CGFloat = 4.7
    /// 웨이브 아크 3개의 chord(현 길이) — 안쪽부터가 아니라 바깥쪽부터.
    public static let waveChords: [CGFloat] = [72.8, 53.9, 34.6]
    /// 웨이브 아크 3개의 sagitta(휨 깊이).
    public static let waveSagittas: [CGFloat] = [18.0, 16.5, 12.1]
    /// 웨이브 아크 스트로크 두께.
    public static let waveStrokeWidth: CGFloat = 3.34

    /// 음소거 슬래시 선 두께.
    public static let muteSlashStrokeWidth: CGFloat = 5.0
    /// 음소거 슬래시 시작점. 일반 스피커 글리프(volumeGlyph)와 같은 design 좌표계를 쓴다.
    public static let muteSlashStart = CGPoint(x: 52.0, y: 14.0)
    /// 음소거 슬래시 끝점. 일반 스피커 글리프와 같은 design 좌표계를 쓴다.
    public static let muteSlashEnd = CGPoint(x: 14.0, y: 52.0)

    /// 밝기 링 바깥 반지름.
    public static let brightnessRingOuterRadius: CGFloat = 24.0
    /// 밝기 링 안쪽 반지름.
    public static let brightnessRingInnerRadius: CGFloat = 18.0
    /// 밝기 링 스트로크 두께(바깥-안쪽 반지름 차).
    public static let brightnessRingStrokeWidth: CGFloat = 6.0
    /// 밝기 캡슐 광선 개수.
    public static let brightnessRayCount = 8
    /// 밝기 캡슐 광선 크기(폭×길이).
    public static let brightnessRaySize = CGSize(width: 6.0, height: 24.0)
    /// 밝기 광선이 걸치는 반지름 범위(안쪽...바깥쪽).
    public static let brightnessRayRadiusRange: ClosedRange<CGFloat> = 32.0...56.0
    /// 밝기 광선 간격(도).
    public static let brightnessRaySpacingDegrees: CGFloat = 45.0

    // MARK: - 글리프

    /// 스피커 + 웨이브 3아크 글리프.
    public static var volumeGlyph: Glyph {
        makeVolumeGlyph()
    }

    /// 음소거 스피커 + 대각선 슬래시 글리프.
    public static var volumeMutedGlyph: Glyph {
        makeVolumeMutedGlyph()
    }

    /// 밝기 링 + 캡슐 광선 8개 글리프.
    public static var brightnessGlyph: Glyph {
        makeBrightnessGlyph()
    }

    /// 지표 식별자에 맞는 글리프. 모르는 지표면 nil.
    /// 볼륨이 음소거면 빗금친 스피커 글리프를 돌려준다.
    public static func glyph(forMetricID metricID: String, isMuted: Bool = false) -> Glyph? {
        switch metricID {
        case MetricID.volume:
            return isMuted ? volumeMutedGlyph : volumeGlyph
        case MetricID.displayBrightness:
            return brightnessGlyph
        default:
            return nil
        }
    }

    /// design 좌표 경로를 `rect` 안에 비율 유지로 스케일·중앙 정렬한다.
    public static func scaled(_ glyph: Glyph, toFit rect: CGRect) -> Glyph {
        guard glyph.designBounds.width > 0, glyph.designBounds.height > 0 else { return glyph }
        let scale = min(rect.width / glyph.designBounds.width, rect.height / glyph.designBounds.height)
        var transform = CGAffineTransform(scaleX: scale, y: scale)
        transform.tx = rect.midX - glyph.designBounds.midX * scale
        transform.ty = rect.midY - glyph.designBounds.midY * scale

        let scaledBounds = CGRect(
            x: rect.midX - glyph.designBounds.width * scale / 2,
            y: rect.midY - glyph.designBounds.height * scale / 2,
            width: glyph.designBounds.width * scale,
            height: glyph.designBounds.height * scale
        )
        return Glyph(
            kind: glyph.kind,
            fillPaths: glyph.fillPaths.compactMap { transformed($0, by: transform) },
            strokePaths: glyph.strokePaths.compactMap { transformed($0, by: transform) },
            strokeWidth: glyph.strokeWidth * scale,
            designBounds: scaledBounds
        )
    }

    // MARK: - 생성

    /// 스피커 몸체 + 각진 혼(채움 도형).
    private static func speakerFillPaths() -> [CGPath] {
        let bodyRect = CGRect(
            x: 0,
            y: (speakerSize.height - speakerBodySize.height) / 2,
            width: speakerBodySize.width,
            height: speakerBodySize.height
        )
        let body = CGPath(
            roundedRect: bodyRect,
            cornerWidth: speakerBodyCornerRadius,
            cornerHeight: speakerBodyCornerRadius,
            transform: nil
        )

        // 각진 혼: 몸체 오른쪽에서 퍼지는 사다리꼴.
        let horn = CGMutablePath()
        horn.move(to: CGPoint(x: speakerBodySize.width, y: bodyRect.minY))
        horn.addLine(to: CGPoint(x: speakerSize.width, y: 0))
        horn.addLine(to: CGPoint(x: speakerSize.width, y: speakerSize.height))
        horn.addLine(to: CGPoint(x: speakerBodySize.width, y: bodyRect.maxY))
        horn.closeSubpath()
        return [body, horn]
    }

    private static func makeVolumeGlyph() -> Glyph {
        let waveCenter = CGPoint(x: speakerSize.width, y: speakerSize.height / 2)
        let waves = zip(waveChords, waveSagittas).map { chord, sagitta in
            waveArc(chord: chord, sagitta: sagitta, center: waveCenter)
        }

        return normalized(
            kind: .volume,
            fillPaths: speakerFillPaths(),
            strokePaths: waves,
            strokeWidth: waveStrokeWidth
        )
    }

    private static func makeVolumeMutedGlyph() -> Glyph {
        // 음소거: 스피커 + 대각선 슬래시(웨이브 없음).
        // 웨이브를 빼면 designBounds가 작아져 fit 시 스피커가 확대되는 문제가 있으므로,
        // 일반 볼륨 글리프와 **같은 채움 좌표와 같은 designBounds**를 그대로 쓴다.
        // 그래서 muted/unmuted 스피커의 렌더 크기·중심이 동일하다.
        let volume = makeVolumeGlyph()
        let slash = CGMutablePath()
        slash.move(to: muteSlashStart)
        slash.addLine(to: muteSlashEnd)

        return Glyph(
            kind: .volumeMuted,
            fillPaths: volume.fillPaths,
            strokePaths: [slash],
            strokeWidth: muteSlashStrokeWidth,
            designBounds: volume.designBounds
        )
    }

    private static func makeBrightnessGlyph() -> Glyph {
        let ringRadius = (brightnessRingOuterRadius + brightnessRingInnerRadius) / 2
        let ring = CGMutablePath()
        ring.addEllipse(in: CGRect(
            x: -ringRadius,
            y: -ringRadius,
            width: ringRadius * 2,
            height: ringRadius * 2
        ))

        let rayWidth = brightnessRaySize.width
        let rayLength = brightnessRaySize.height
        let midRadius = (brightnessRayRadiusRange.lowerBound + brightnessRayRadiusRange.upperBound) / 2
        let rays: [CGPath] = (0..<brightnessRayCount).compactMap { index in
            let angle = CGFloat(index) * brightnessRaySpacingDegrees * .pi / 180
            let capsule = CGPath(
                roundedRect: CGRect(
                    x: -rayWidth / 2,
                    y: -rayLength / 2,
                    width: rayWidth,
                    height: rayLength
                ),
                cornerWidth: rayWidth / 2,
                cornerHeight: rayWidth / 2,
                transform: nil
            )
            // 캡슐의 긴 축(local y)을 반지름 방향으로 돌린 뒤 광선 중심에 놓는다.
            var transform = CGAffineTransform(rotationAngle: angle - .pi / 2)
            transform.tx = midRadius * cos(angle)
            transform.ty = midRadius * sin(angle)
            return transformed(capsule, by: transform)
        }

        return normalized(
            kind: .brightness,
            fillPaths: rays,
            strokePaths: [ring],
            strokeWidth: brightnessRingStrokeWidth
        )
    }

    /// chord/sagitta로 원호를 근사한 폴리라인. y-down 좌표에서 오른쪽으로 볼록하다.
    private static func waveArc(chord: CGFloat, sagitta: CGFloat, center: CGPoint) -> CGPath {
        let radius = (chord * chord / 4 + sagitta * sagitta) / (2 * sagitta)
        let halfAngle = asin(min(1, chord / (2 * radius)))
        let path = CGMutablePath()
        let segments = 48
        for index in 0...segments {
            let t = -halfAngle + (2 * halfAngle) * CGFloat(index) / CGFloat(segments)
            let point = CGPoint(
                x: center.x + radius * cos(t),
                y: center.y + radius * sin(t)
            )
            if index == 0 {
                path.move(to: point)
            } else {
                path.addLine(to: point)
            }
        }
        return path
    }

    /// 경로들을 원점 기준으로 평행 이동하고, 스트로크 두께를 포함한 designBounds를 계산한다.
    private static func normalized(
        kind: Kind,
        fillPaths: [CGPath],
        strokePaths: [CGPath],
        strokeWidth: CGFloat
    ) -> Glyph {
        var union = CGRect.null
        for path in fillPaths {
            union = union.union(path.boundingBox)
        }
        for path in strokePaths {
            union = union.union(path.boundingBox.insetBy(dx: -strokeWidth / 2, dy: -strokeWidth / 2))
        }
        guard !union.isNull, union.width > 0, union.height > 0 else {
            return Glyph(kind: kind, fillPaths: [], strokePaths: [], strokeWidth: strokeWidth, designBounds: .zero)
        }

        let transform = CGAffineTransform(translationX: -union.minX, y: -union.minY)
        return Glyph(
            kind: kind,
            fillPaths: fillPaths.compactMap { transformed($0, by: transform) },
            strokePaths: strokePaths.compactMap { transformed($0, by: transform) },
            strokeWidth: strokeWidth,
            designBounds: CGRect(origin: .zero, size: union.size)
        )
    }

    private static func transformed(_ path: CGPath, by transform: CGAffineTransform) -> CGPath? {
        var mutableTransform = transform
        return path.copy(using: &mutableTransform)
    }
}
