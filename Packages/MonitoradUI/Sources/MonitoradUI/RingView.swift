import MonitoradCore
import SwiftUI

/// 지표 하나를 표현하는 진행률 링. 진행률 arc와 가운데 글리프를 그린다.
///
/// 링 표시 모델(`RingModel`)과 레이아웃·색 정책은 Core의 ``IndicatorPresentation``이 계산하고,
/// 이 뷰는 그 결과를 그리기만 한다. 링 색과 글리프 색은 분리되어 있어
/// 메뉴바 인디케이터는 초록 링 + 흰 글리프로 그려진다.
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
                .strokeBorder(Color.primary.opacity(0.22), lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: clampedProgress)
                .stroke(
                    tint,
                    style: StrokeStyle(lineWidth: lineWidth, lineCap: .round)
                )
                .rotationEffect(.degrees(-90))
            Image(systemName: symbolName)
                .font(.system(size: diameter * 0.40, weight: .semibold))
                // 메뉴바 밝기에 적응하는 색(라이트=검정, 다크=흰색). 링 색은 #30D158 유지.
                .foregroundStyle(resolvedGlyphTint)
        }
        .frame(width: diameter, height: diameter)
        .animation(.easeOut(duration: 0.12), value: clampedProgress)
    }
}
