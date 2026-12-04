import Foundation

/// 메뉴바 인디케이터에 그릴 링 하나(표시 모델).
/// Core는 SwiftUI에 의존하지 않으므로 색은 ``MetricColor``로 둔다.
public struct RingModel: Identifiable, Equatable {
    /// 지표 식별자.
    public let id: String
    /// 접근성 라벨에 쓰는 표시명.
    public let name: String
    /// 0...1로 정규화된 값.
    public let value: Double
    /// 링 진행 arc 색.
    public let tint: MetricColor
    /// 링 안 글리프(SF Symbol) 전경색. nil이면 UI가 적응형 `Color.primary`로 그린다.
    public let glyphTint: MetricColor?
    /// 링 가운데 아이콘(SF Symbol 이름).
    public let symbolName: String

    public init(
        id: String,
        name: String,
        value: Double,
        tint: MetricColor,
        glyphTint: MetricColor?,
        symbolName: String
    ) {
        self.id = id
        self.name = name
        self.value = value
        self.tint = tint
        self.glyphTint = glyphTint
        self.symbolName = symbolName
    }
}

/// 선택된 지표 목록을 메뉴바 인디케이터 표시 상태로 변환한 결과.
///
/// 순수 경계다. 선택·가용성·값·레이아웃·색 정책을 Core에서 한 번에 계산해
/// UI는 이 결과(rings/layout/placeholderReason)만 소비한다.
public struct IndicatorPresentation: Equatable {
    /// 링 배치. 링이 0개면 nil(placeholder).
    public let layout: IndicatorLayout?
    /// 표시할 링 목록(선택 순서 유지, 표시 불가 지표 제외).
    public let rings: [RingModel]
    /// 표시할 지표가 없을 때 placeholder와 함께 보여 줄 사유.
    public let placeholderReason: String?

    public init(layout: IndicatorLayout?, rings: [RingModel], placeholderReason: String?) {
        self.layout = layout
        self.rings = rings
        self.placeholderReason = placeholderReason
    }

    /// 조작 지표와 배터리(비조작) 지표를 합쳐 선택 순서대로 인디케이터 표시 상태를 만든다.
    ///
    /// ADR-0003: volume/brightness와 배터리를 합산해 최대 3개까지 표시한다(별도 슬롯 없음).
    /// 연결 해제·잔량 읽기 실패·미지원 기기는 링에서 제외하고(마지막 값 유지 안 함) 팝오버 사유로 안내한다.
    /// 링 색은 ``IndicatorPalette/ringGreen`` 고정, 글리프는 메뉴바 밝기 적응 primary(nil)를 쓴다.
    public static func resolve(
        metrics: [AdjustableMetric],
        batteryReadings: [BatteryReading],
        selectedIDs: [String]
    ) -> IndicatorPresentation {
        let metricsByID = Dictionary(metrics.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let readingsByID = Dictionary(
            batteryReadings.map { ($0.metricID, $0) },
            uniquingKeysWith: { first, _ in first }
        )

        var rings: [RingModel] = []
        // ADR-0003: 설정이 비정상(3개 초과)이어도 인디케이터는 최대 3개만 그린다.
        for id in selectedIDs.prefix(MonitoradSettings.maximumSelectedMetrics) {
            if let reading = readingsByID[id] {
                guard reading.availability.isAvailable else { continue }
                rings.append(
                    RingModel(
                        id: reading.metricID,
                        name: reading.name,
                        value: reading.ringProgress,
                        tint: IndicatorPalette.ringGreen,
                        glyphTint: nil,
                        symbolName: reading.symbolName
                    )
                )
            } else if let metric = metricsByID[id], metric.availability.isAvailable {
                let value = min(max(metric.value, 0), 1)
                let symbolName = metric.id == MetricID.volume
                    ? LegacyGlyphGeometry.volumeWaveSymbolName(for: value)
                    : metric.symbolName
                rings.append(
                    RingModel(
                        id: metric.id,
                        name: metric.displayName,
                        value: value,
                        tint: IndicatorPalette.ringGreen,
                        glyphTint: nil,
                        symbolName: symbolName
                    )
                )
            }
            // 선택돼 있지만 지금 표시할 수 없는 항목(미연결 배터리 등)은 링에서 제외한다.
        }

        let layout = IndicatorLayout.resolve(metricCount: rings.count)
        let placeholderReason = rings.isEmpty
            ? emptyReason(
                metrics: metrics,
                batteryReadings: batteryReadings,
                selectedIDs: selectedIDs
            )
            : nil
        return IndicatorPresentation(layout: layout, rings: rings, placeholderReason: placeholderReason)
    }

    /// 선택된 지표 목록(설정 순서)을 인디케이터 표시 상태로 변환한다.
    /// 사용 불가 지표는 링에서 제외하고, 전부 제외되면 placeholder 사유를 채운다.
    /// 링은 ``IndicatorPalette/ringGreen`` 고정, 글리프는 메뉴바 밝기에 적응하는 primary 색(nil)을 쓴다.
    /// 볼륨 글리프 심볼은 값 구간(1/3·2/3)에 따라 speaker.wave.1/2/3.fill로 매핑한다.
    public static func resolve(selectedMetrics: [AdjustableMetric]) -> IndicatorPresentation {
        let displayableMetrics = selectedMetrics.filter { $0.availability.isAvailable }
        let rings = displayableMetrics.map { metric in
            let value = min(max(metric.value, 0), 1)
            let symbolName: String
            if metric.id == MetricID.volume {
                symbolName = LegacyGlyphGeometry.volumeWaveSymbolName(for: value)
            } else {
                symbolName = metric.symbolName
            }
            return RingModel(
                id: metric.id,
                name: metric.displayName,
                value: value,
                tint: IndicatorPalette.ringGreen,
                glyphTint: nil,
                symbolName: symbolName
            )
        }
        let layout = IndicatorLayout.resolve(metricCount: rings.count)
        let placeholderReason = rings.isEmpty
            ? IndicatorEmptyState.message(for: selectedMetrics)
            : nil
        return IndicatorPresentation(layout: layout, rings: rings, placeholderReason: placeholderReason)
    }

    /// 선택된 항목이 전부 표시 불가일 때 placeholder 사유를 만든다.
    private static func emptyReason(
        metrics: [AdjustableMetric],
        batteryReadings: [BatteryReading],
        selectedIDs: [String]
    ) -> String {
        let metricsByID = Dictionary(metrics.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let readingsByID = Dictionary(
            batteryReadings.map { ($0.metricID, $0) },
            uniquingKeysWith: { first, _ in first }
        )

        var reasons: [String] = []
        for id in selectedIDs {
            let reason: String?
            if let reading = readingsByID[id] {
                reason = reading.availability.unavailableReason
            } else if let metric = metricsByID[id] {
                reason = metric.availability.unavailableReason
            } else {
                reason = LocalizedStrings.localized(
                    "battery.unavailable.disconnected",
                    fallback: "기기가 연결되지 않았습니다"
                )
            }
            if let reason, !reasons.contains(reason) {
                reasons.append(reason)
            }
        }
        guard !reasons.isEmpty else { return IndicatorEmptyState.defaultMessage }
        return reasons.joined(separator: " ")
    }
}
