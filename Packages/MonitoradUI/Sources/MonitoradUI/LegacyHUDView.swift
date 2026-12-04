import MonitoradCore
import SwiftUI

/// legacy HUD 카드. 16블록 미터와 자체 Path 글리프를 그리고, 페이드는 opacity로 처리한다.
///
/// 카드·블록·존 배치는 Core의 ``HUDLayout``, 글리프 경로는 ``LegacyGlyphGeometry``가 제공한다.
/// 이 뷰는 정해진 좌표에 그리기만 하며 값 애니메이션은 넣지 않는다(즉시 갱신).
public struct LegacyHUDView: View {
    @ObservedObject private var model: LegacyHUDModel
    @Environment(\.colorScheme) private var colorScheme
    private let layout = HUDLayout.cardContent

    public init(model: LegacyHUDModel) {
        self.model = model
    }

    /// 카드 배경. SwiftUI 재질(Material)의 경계 하이라이트가 테두리 선처럼 보이는 문제가 있어
    /// 블러 없는 반투명 단색을 쓴다. 카드 크롭·모서리·글리프·블록·색 정책은 그대로 유지한다.
    private var cardFill: Color {
        colorScheme == .dark
            ? Color(red: 0.10, green: 0.10, blue: 0.11).opacity(0.82)
            : Color(red: 0.97, green: 0.97, blue: 0.98).opacity(0.88)
    }

    public var body: some View {
        ZStack {
            // 테두리 오버레이 없음(border: none). 반투명 배경만 사용한다.
            RoundedRectangle(cornerRadius: HUDLayout.cornerRadius, style: .continuous)
                .fill(cardFill)
            Canvas { context, _ in
                drawGlyph(in: context)
                drawBlocks(in: context)
            }
        }
        .frame(width: HUDLayout.cardSize.width, height: HUDLayout.cardSize.height)
        .opacity(model.opacity)
        .allowsHitTesting(false)
    }

    private func drawGlyph(in context: GraphicsContext) {
        guard let glyph = LegacyGlyphGeometry.glyph(
            forMetricID: model.metricID,
            isMuted: model.isMuted,
            value: model.value
        ) else {
            return
        }
        // 아이콘 존 세로 중앙에 놓인 프레임(HUDLayout.iconFrame)에 글리프 bbox를 중앙 정렬한다.
        let scaled = LegacyGlyphGeometry.scaled(glyph, toFit: layout.iconFrame)
        let color = Color.primary.opacity(HUDLayout.iconOpacity)

        for path in scaled.fillPaths {
            context.fill(Path(path), with: .color(color))
        }
        if !scaled.strokePaths.isEmpty {
            var strokePath = Path()
            for path in scaled.strokePaths {
                strokePath.addPath(Path(path))
            }
            context.stroke(
                strokePath,
                with: .color(color),
                style: StrokeStyle(lineWidth: scaled.strokeWidth, lineCap: .round, lineJoin: .round)
            )
        }
    }

    private func drawBlocks(in context: GraphicsContext) {
        let filledCount = HUDLayout.filledBlockCount(for: model.value)
        for (index, frame) in layout.blockFrames.enumerated() {
            let color = Color.primary.opacity(index < filledCount ? 0.9 : 0.22)
            let block = Path(roundedRect: frame, cornerRadius: 1.0, style: .continuous)
            context.fill(block, with: .color(color))
        }
    }
}
