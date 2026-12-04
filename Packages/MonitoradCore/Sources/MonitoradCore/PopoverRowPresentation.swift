import Foundation

/// 팝오버 지표 행 하나의 표시 모델(순수 Core, SwiftUI 비의존).
public struct MetricRowDescriptor: Equatable {
    /// 지표 식별자(조작 지표 또는 `battery:<DeviceAddress>`).
    public let id: String
    public let displayName: String
    public let isSelected: Bool
    /// 배터리(비조작) 행인지. UI는 배터리 행에 링 초록 tint를 쓴다.
    public let isBattery: Bool
    /// 조작 지표의 tint. 배터리 행이면 nil.
    public let metricTint: MetricColor?
    /// 지금 값을 읽을 수 없는 사유(별도 텍스트로 표시). 선택 여부와 무관하게 표시한다.
    public let unavailableReason: String?
    /// 체크 비활성 사유(최소 1개·최대 3개·미지원 또는 미선택 unavailable).
    public let selectionDisabledReason: String?

    public init(
        id: String,
        displayName: String,
        isSelected: Bool,
        isBattery: Bool,
        metricTint: MetricColor?,
        unavailableReason: String?,
        selectionDisabledReason: String?
    ) {
        self.id = id
        self.displayName = displayName
        self.isSelected = isSelected
        self.isBattery = isBattery
        self.metricTint = metricTint
        self.unavailableReason = unavailableReason
        self.selectionDisabledReason = selectionDisabledReason
    }

    /// 체크를 바꿀 수 있는지(불가 사유가 없으면 가능).
    public var isSelectable: Bool {
        selectionDisabledReason == nil
    }
}

/// 팝오버 지표 행 목록 생성(순수).
///
/// 선택 순서 → 나머지 조작 지표 → 나머지 연결된 배터리 기기 순으로 만들고,
/// 배터리 가용성·선택 정책 사유를 한 곳에서 계산해 App/UI의 불일치를 막는다.
public enum PopoverRowPresentation {
    public static func rows(
        selectedIDs: [String],
        metrics: [AdjustableMetric],
        batteryReadings: [BatteryReading],
        batteryDeviceCache: [String: BluetoothDeviceInfo],
        knownMetricIDs: [String]
    ) -> [MetricRowDescriptor] {
        let selectedSet = Set(selectedIDs)
        let metricsByID = Dictionary(metrics.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let readingsByID = Dictionary(
            batteryReadings.map { ($0.metricID, $0) },
            uniquingKeysWith: { first, _ in first }
        )

        var orderedIDs: [String] = selectedIDs
        orderedIDs += metrics.map(\.id).filter { !selectedSet.contains($0) }
        orderedIDs += batteryReadings.map(\.metricID).filter { !selectedSet.contains($0) }

        var rows: [MetricRowDescriptor] = []
        var seen = Set<String>()
        for id in orderedIDs {
            guard seen.insert(id).inserted else { continue }
            guard let row = row(
                for: id,
                isSelected: selectedSet.contains(id),
                selectedIDs: selectedIDs,
                knownMetricIDs: knownMetricIDs,
                metricsByID: metricsByID,
                readingsByID: readingsByID,
                batteryDeviceCache: batteryDeviceCache
            ) else { continue }
            rows.append(row)
        }
        return rows
    }

    private static func row(
        for id: String,
        isSelected: Bool,
        selectedIDs: [String],
        knownMetricIDs: [String],
        metricsByID: [String: AdjustableMetric],
        readingsByID: [String: BatteryReading],
        batteryDeviceCache: [String: BluetoothDeviceInfo]
    ) -> MetricRowDescriptor? {
        let policyReason = MetricSelectionPolicy.selectionDisabledReason(
            id,
            selectedIDs: selectedIDs,
            knownMetricIDs: knownMetricIDs
        )

        if let metric = metricsByID[id] {
            let unavailableReason = metric.availability.unavailableReason
            let selectionDisabledReason = MetricRowPolicy.selectionDisabledReason(
                isSelected: isSelected,
                unavailableReason: unavailableReason,
                policyReason: policyReason
            )
            return MetricRowDescriptor(
                id: id,
                displayName: metric.displayName,
                isSelected: isSelected,
                isBattery: false,
                metricTint: metric.tint,
                unavailableReason: unavailableReason,
                selectionDisabledReason: selectionDisabledReason
            )
        }

        guard BatteryMetricID.isBatteryMetric(id) else { return nil }
        let reading = readingsByID[id]
        let cachedDevice = BatteryMetricID.deviceID(from: id).flatMap { batteryDeviceCache[$0] }
        let displayName = reading?.name
            ?? cachedDevice?.name
            ?? LocalizedStrings.localized("bluetooth.device.fallbackName", fallback: "블루투스 기기")
        // 주의: 가용한 reading의 unavailableReason은 nil이다. `?? disconnected`로 뭉뚱그리면
        // 연결된 기기가 미연결로 오판된다. reading 존재 여부와 사유(nil)를 구분한다.
        let unavailableReason: String?
        if let reading {
            unavailableReason = reading.availability.unavailableReason
        } else {
            unavailableReason = LocalizedStrings.localized(
                "battery.unavailable.disconnected",
                fallback: "기기가 연결되지 않았습니다"
            )
        }
        let selectionDisabledReason = MetricRowPolicy.selectionDisabledReason(
            isSelected: isSelected,
            unavailableReason: unavailableReason,
            policyReason: policyReason
        )
        return MetricRowDescriptor(
            id: id,
            displayName: displayName,
            isSelected: isSelected,
            isBattery: true,
            metricTint: nil,
            unavailableReason: unavailableReason,
            selectionDisabledReason: selectionDisabledReason
        )
    }
}
