import CoreGraphics

/// legacy HUD 오버레이의 카드·미터·존 배치 계산(순수 값).
///
/// 카드는 화면 `visibleFrame` 기준 하단 중앙에 놓는다. 카드 안 콘텐츠 좌표는
/// SwiftUI와 같은 y-down 좌표계이고, `cardFrame`만 화면(AppKit, y-up) 좌표계다.
public struct HUDLayout: Equatable {
    /// 카드 크기(pt).
    public static let cardSize = CGSize(width: 200, height: 200)
    /// 카드 코너 반경(pt).
    public static let cornerRadius: CGFloat = 16
    /// 16블록 미터의 블록 수.
    public static let blockCount = 16
    /// 블록 한 칸 크기(pt).
    public static let blockSize: CGFloat = 7.5
    /// 블록 사이 간격(pt).
    public static let blockSpacing: CGFloat = 2
    /// 미터 좌우 최소 여백(pt).
    public static let horizontalInset: CGFloat = 20
    /// 카드 상단 아이콘 존 높이(pt).
    public static let iconZoneHeight: CGFloat = 100
    /// 하단 미터 존 높이(pt).
    public static let barZoneHeight: CGFloat = 80
    /// 글리프 아이콘 크기(pt).
    public static let iconSize: CGFloat = 80
    /// 글리프 불투명도(0...1).
    public static let iconOpacity: Double = 0.7
    /// 화면 visibleFrame 하단에서 카드까지의 여백(pt). 메뉴바 기준 약 2칸(≈40pt) 상향한 값.
    public static let bottomMargin: CGFloat = 100

    /// 화면 좌표계(AppKit, y-up)의 카드 프레임.
    public let cardFrame: CGRect
    /// 카드 로컬(y-down) 좌표계의 아이콘 존.
    public let iconZoneFrame: CGRect
    /// 카드 로컬 좌표계의 미터 존.
    public let barZoneFrame: CGRect
    /// 카드 로컬 좌표계의 글리프 프레임(80×80, 아이콘 존 세로 중앙).
    public let iconFrame: CGRect
    /// 카드 로컬 좌표계의 16개 블록 프레임(왼쪽부터).
    public let blockFrames: [CGRect]
    /// 기기 연결 HUD의 아이콘 프레임(카드 로컬 좌표계).
    public let deviceIconFrame: CGRect
    /// 기기 연결 HUD의 이름 텍스트 프레임(카드 로컬 좌표계).
    public let deviceNameFrame: CGRect
    /// 기기 연결 HUD의 배터리 % 텍스트 프레임(카드 로컬 좌표계).
    public let batteryPercentFrame: CGRect
    /// 기기 연결 해제 HUD의 상태 텍스트 프레임(카드 로컬 좌표계, 기존 프레임과 비중첩).
    public let deviceStatusFrame: CGRect

    public init(
        cardFrame: CGRect,
        iconZoneFrame: CGRect,
        barZoneFrame: CGRect,
        iconFrame: CGRect,
        blockFrames: [CGRect],
        deviceIconFrame: CGRect,
        deviceNameFrame: CGRect,
        batteryPercentFrame: CGRect,
        deviceStatusFrame: CGRect
    ) {
        self.cardFrame = cardFrame
        self.iconZoneFrame = iconZoneFrame
        self.barZoneFrame = barZoneFrame
        self.iconFrame = iconFrame
        self.blockFrames = blockFrames
        self.deviceIconFrame = deviceIconFrame
        self.deviceNameFrame = deviceNameFrame
        self.batteryPercentFrame = batteryPercentFrame
        self.deviceStatusFrame = deviceStatusFrame
    }

    /// 화면 `visibleFrame` 기준 하단 중앙에 카드를 배치한 레이아웃.
    public static func resolve(visibleFrame: CGRect) -> HUDLayout {
        let cardFrame = CGRect(
            x: visibleFrame.midX - cardSize.width / 2,
            y: visibleFrame.minY + bottomMargin,
            width: cardSize.width,
            height: cardSize.height
        )
        return HUDLayout(cardFrame: cardFrame, contentOf: cardSize)
    }

    /// 화면 위치와 무관한 카드 콘텐츠 레이아웃(UI가 바로 쓰는 값).
    public static var cardContent: HUDLayout {
        HUDLayout(cardFrame: .zero, contentOf: cardSize)
    }

    /// 값(0...1)에 따라 채울 블록 수를 반올림으로 계산한다(0...16).
    public static func filledBlockCount(for value: Double) -> Int {
        guard value.isFinite else { return 0 }
        let clamped = min(max(value, 0), 1)
        return Int((clamped * Double(blockCount)).rounded())
    }

    /// 카드 콘텐츠 배치를 계산한다.
    /// 카드 상단 여백 20pt + 아이콘 존 100pt + 미터 존 80pt = 카드 200pt.
    /// 아이콘은 아이콘 존(하단 미터 존 제외)의 세로 중앙에 놓는다.
    private init(cardFrame: CGRect, contentOf size: CGSize) {
        let verticalPadding: CGFloat = 20
        let iconZone = CGRect(
            x: 0,
            y: verticalPadding,
            width: size.width,
            height: Self.iconZoneHeight
        )
        let barZone = CGRect(
            x: 0,
            y: verticalPadding + Self.iconZoneHeight,
            width: size.width,
            height: Self.barZoneHeight
        )
        let iconFrame = CGRect(
            x: (size.width - Self.iconSize) / 2,
            y: iconZone.midY - Self.iconSize / 2,
            width: Self.iconSize,
            height: Self.iconSize
        )

        // 기기 연결 HUD: 아이콘 → 이름 → 배터리 % 순으로 아이콘 존 안에 배치한다.
        let deviceIconSize = CGSize(width: 64, height: 56)
        let deviceIconFrame = CGRect(
            x: (size.width - deviceIconSize.width) / 2,
            y: verticalPadding + 4,
            width: deviceIconSize.width,
            height: deviceIconSize.height
        )
        let deviceNameFrame = CGRect(x: 10, y: verticalPadding + 66, width: size.width - 20, height: 18)
        let batteryPercentFrame = CGRect(x: 10, y: verticalPadding + 86, width: size.width - 20, height: 14)
        // 연결 해제 상태 텍스트: 아이콘 존(~120)과 블록(≈156) 사이의 빈 영역에 둔다.
        let deviceStatusFrame = CGRect(x: 10, y: verticalPadding + 102, width: size.width - 20, height: 16)

        let rowWidth = CGFloat(Self.blockCount) * Self.blockSize
            + CGFloat(Self.blockCount - 1) * Self.blockSpacing
        let startX = max(Self.horizontalInset, (size.width - rowWidth) / 2)
        let startY = barZone.midY - Self.blockSize / 2
        let blocks = (0..<Self.blockCount).map { index in
            CGRect(
                x: startX + CGFloat(index) * (Self.blockSize + Self.blockSpacing),
                y: startY,
                width: Self.blockSize,
                height: Self.blockSize
            )
        }

        self.init(
            cardFrame: cardFrame,
            iconZoneFrame: iconZone,
            barZoneFrame: barZone,
            iconFrame: iconFrame,
            blockFrames: blocks,
            deviceIconFrame: deviceIconFrame,
            deviceNameFrame: deviceNameFrame,
            batteryPercentFrame: batteryPercentFrame,
            deviceStatusFrame: deviceStatusFrame
        )
    }
}
