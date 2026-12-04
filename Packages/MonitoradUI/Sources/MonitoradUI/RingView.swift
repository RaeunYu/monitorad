import MonitoradCore
import SwiftUI

/// 지표 하나를 표현하는 진행률 링. 진행률 arc와 가운데 글리프를 그린다.
///
/// 링 표시 모델(`RingModel`)과 레이아웃·색 정책은 Core의 ``IndicatorPresentation``이 계산하고,
/// 이 뷰는 그 결과를 그리기만 한다. 메뉴바 인디케이터는 초록 링(#30D158) + 메뉴바 밝기에
/// 적응하는 글리프(primary)로 그려진다.
///
/// 트랙과 진행 arc 모두 **내부 스트로크**(``RingStrokeGeometry``)로 그려 painted extent가
/// 지름(큰 링 22pt / 작은 링 17pt)을 넘지 않게 한다. 22pt 메뉴바에서 상하 클리핑이 없다.
public struct RingView: View {
    public let progress: Double
    public let tint: Color
    /// 글리프 전경색. nil이면 메뉴바 밝기에 적응하는 `Color.primary`를 쓴다.
    public let glyphTint: Color?
    public let symbolName: String
    public let diameter: Double
    public let lineWidth: Double

    public init(
        progress: Double,
        tint: Color,
        glyphTint: Color?,
        symbolName: String,
        diameter: Double,
        lineWidth: Double
    ) {
        self.progress = progress
        self.tint = tint
        self.glyphTint = glyphTint
        self.symbolName = symbolName
        self.diameter = diameter
        self.lineWidth = lineWidth
    }

    /// 글리프 색: 지정색이 있으면 그 색, 없으면 라이트/다크에 적응하는 primary.
    private var resolvedGlyphTint: Color {
        glyphTint ?? Color.primary
    }

    private var clampedProgress: Double {
        min(max(progress, 0), 1)
    }

    public var body: some View {
        ZStack {
            Circle()
                .inset(by: RingStrokeGeometry.edgeMargin)
                .strokeBorder(Color.primary.opacity(0.22), lineWidth: lineWidth)
            // 트랙(strokeBorder)과 같은 중심선을 쓰도록 여백 + 스트로크 두께의 절반만큼
            // 인셋한 경로에 진행 arc를 그린다. 중심선 반지름 = (diameter - 2*margin - lineWidth) / 2.
            Circle()
                .inset(by: RingStrokeGeometry.strokeInset(lineWidth: lineWidth))
                .trim(from: 0, to: clampedProgress)
                .stroke(
                    tint,
                    style: StrokeStyle(lineWidth: lineWidth, lineCap: .round)
                )
                .rotationEffect(.degrees(-90))
            Image(systemName: symbolName)
                // 0.40 → 0.47로 확대(+17.5%)해 메뉴바에서 시인성을 높인다.
                .font(.system(size: diameter * 0.47, weight: .semibold))
                // 메뉴바 밝기에 적응하는 색(라이트=검정, 다크=흰색). 링 색은 #30D158 유지.
                .foregroundStyle(resolvedGlyphTint)
        }
        .frame(width: diameter, height: diameter)
        .animation(.easeOut(duration: 0.12), value: clampedProgress)
    }
}
