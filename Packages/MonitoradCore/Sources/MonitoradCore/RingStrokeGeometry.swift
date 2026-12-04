import Foundation

/// 메뉴바 링 스트로크의 내부 정렬 계산(순수).
///
/// SwiftUI `Circle().stroke(...)`는 중심선 기준 스트로크라 선 두께의 절반이 지름 밖으로 나간다.
/// 22pt 메뉴바 높이의 큰 링(22pt)에서는 painted extent가 22pt를 넘어 위아래가 잘리므로,
/// 트랙(`strokeBorder`)과 진행 arc 모두 바깥 여백(`edgeMargin`) + 스트로크 두께의 절반만큼
/// 인셋한 경로에 그려 painted extent ≤ 링 지름을 보장한다(가장자리 안티에일리어싱까지 여유).
public enum RingStrokeGeometry {
    /// 메뉴바 가장자리와 링 사이 안전 여백(pt). self-capture에서 상하 경계 픽셀을 비운다.
    public static let edgeMargin: Double = 0.5

    /// 스트로크가 지름 안쪽에만 그려지도록 경로를 인셋해야 하는 거리(여백 + 두께/2).
    public static func strokeInset(lineWidth: Double) -> Double {
        max(edgeMargin + lineWidth / 2, 0)
    }

    /// 트랙/진행 arc가 공유하는 스트로크 중심선 반지름. (d - 2*margin - w) / 2.
    public static func centerlineRadius(diameter: Double, lineWidth: Double) -> Double {
        max((diameter - edgeMargin * 2 - lineWidth) / 2, 0)
    }

    /// 스트로크가 차지하는 바깥 지름(중심선 반지름 + 두께/2의 2배).
    /// 정상 구성(두께 + 2*margin ≤ 지름)에서는 지름보다 작아 클리핑이 없다.
    public static func paintedDiameter(diameter: Double, lineWidth: Double) -> Double {
        centerlineRadius(diameter: diameter, lineWidth: lineWidth) * 2 + lineWidth
    }
}
