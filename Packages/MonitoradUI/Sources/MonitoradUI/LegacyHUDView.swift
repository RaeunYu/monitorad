import AppKit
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
                switch model.content {
                case let .metric(metricID, value, isMuted):
                    drawGlyph(in: context, metricID: metricID, value: value, isMuted: isMuted)
                    // 메트릭 HUD 블록 색은 기존(primary) 그대로 유지한다.
                    drawBlocks(
                        in: context,
                        value: value,
                        filledColor: Color.primary.opacity(0.9),
                        unfilledColor: Color.primary.opacity(0.22)
                    )
                case let .deviceConnection(device):
                    // 배터리를 읽을 수 있을 때만 16블록 미터를 그린다. 기기 블록은 메뉴바 링과 같은 초록.
                    if device.batteryValue != nil {
                        drawBlocks(
                            in: context,
                            value: device.batteryValue ?? 0,
                            filledColor: Color(IndicatorPalette.ringGreen),
                            unfilledColor: Color(IndicatorPalette.ringGreen).opacity(0.22)
                        )
                    }
                case .deviceDisconnection:
                    // 연결 해제: 배터리 %·16블록은 표시하지 않는다(stale 값).
                    break
                case nil:
                    break
                }
            }
            switch model.content {
            case let .deviceConnection(device):
                deviceOverlay(presentation: DeviceHUDPresentation(device: device, connectionState: .connected))
            case let .deviceDisconnection(device):
                deviceOverlay(presentation: DeviceHUDPresentation(device: device, connectionState: .disconnected))
            case .metric, nil:
                EmptyView()
            }
        }
        .frame(width: HUDLayout.cardSize.width, height: HUDLayout.cardSize.height)
        .opacity(model.opacity)
        .allowsHitTesting(false)
    }

    /// 기기 HUD: 아이콘·이름·(연결 시)배터리 %/(해제 시)상태 텍스트를 같은 카드 안에 그린다.
    private func deviceOverlay(presentation: DeviceHUDPresentation) -> some View {
        // 연결 해제 시 아이콘을 약간 흐리게 해 상태 텍스트와 함께 시각적으로 구분한다.
        let iconOpacity = presentation.connectionState == .disconnected
            ? HUDLayout.iconOpacity * 0.55
            : HUDLayout.iconOpacity
        return ZStack {
            Image(systemName: availableSymbolName(fallback: presentation.symbolName))
                .font(.system(size: 40, weight: .regular))
                .foregroundStyle(Color.primary.opacity(iconOpacity))
                .frame(width: layout.deviceIconFrame.width, height: layout.deviceIconFrame.height)
                .position(x: layout.deviceIconFrame.midX, y: layout.deviceIconFrame.midY)

            Text(presentation.name)
                // 사용자 요청: 기기 카드 텍스트만 13→15pt(+2)로 확대한다(메트릭 HUD 폰트는 그대로).
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Color.primary.opacity(0.9))
                .lineLimit(1)
                .truncationMode(.middle)
                .frame(width: layout.deviceNameFrame.width, height: layout.deviceNameFrame.height)
                .position(x: layout.deviceNameFrame.midX, y: layout.deviceNameFrame.midY)

            if presentation.showsBattery, let batteryText = presentation.batteryText {
                Text(batteryText)
                    .font(.system(size: 12, weight: .medium).monospacedDigit())
                    .foregroundStyle(Color.primary.opacity(0.6))
                    .frame(width: layout.batteryPercentFrame.width, height: layout.batteryPercentFrame.height)
                    .position(x: layout.batteryPercentFrame.midX, y: layout.batteryPercentFrame.midY)
            }

            if let statusText = presentation.statusText {
                Text(statusText)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Color.primary.opacity(0.72))
                    .frame(width: layout.deviceStatusFrame.width, height: layout.deviceStatusFrame.height)
                    .position(x: layout.deviceStatusFrame.midX, y: layout.deviceStatusFrame.midY)
            }
        }
        .frame(width: HUDLayout.cardSize.width, height: HUDLayout.cardSize.height)
    }

    /// SF Symbol이 이 macOS에 없으면 일반 블루투스 기기 아이콘으로 폴백한다(빈 아이콘 방지).
    private func availableSymbolName(fallback symbolName: String) -> String {
        guard NSImage(systemSymbolName: symbolName, accessibilityDescription: nil) == nil else {
            return symbolName
        }
        let fallbackName = BluetoothDeviceKind.other.symbolName
        return NSImage(systemSymbolName: fallbackName, accessibilityDescription: nil) == nil
            ? "circle.dashed"
            : fallbackName
    }

    private func drawGlyph(in context: GraphicsContext, metricID: String, value: Double, isMuted: Bool) {
        guard let glyph = LegacyGlyphGeometry.glyph(
            forMetricID: metricID,
            isMuted: isMuted,
            value: value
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

    private func drawBlocks(
        in context: GraphicsContext,
        value: Double,
        filledColor: Color,
        unfilledColor: Color
    ) {
        let filledCount = HUDLayout.filledBlockCount(for: value)
        for (index, frame) in layout.blockFrames.enumerated() {
            let color = index < filledCount ? filledColor : unfilledColor
            let block = Path(roundedRect: frame, cornerRadius: 1.0, style: .continuous)
            context.fill(block, with: .color(color))
        }
    }
}
