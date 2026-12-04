import Foundation

/// 메뉴바 인디케이터 전용 색 정책.
///
/// 링 색은 지표와 무관하게 단일 밝은 초록(#30D158)으로 유지하고, 링 안 글리프는 고정 흰색이 아니라
/// 메뉴바 밝기에 적응하는 시스템 primary 색(라이트=검정, 다크=흰색)으로 그린다.
/// 팝오버 체크리스트 등 인디케이터 밖 UI는 지표별 색(``MetricColor/volumeBlue``,
/// ``MetricColor/brightnessOrange``)을 그대로 사용한다.
public enum IndicatorPalette {
    /// 링 진행 arc 색: iOS 배터리 "충분" 계열의 밝은 초록(#30D158).
    public static let ringGreen = MetricColor(
        red: 48.0 / 255.0,
        green: 209.0 / 255.0,
        blue: 88.0 / 255.0
    )

    // 링 안 글리프는 고정색 대신 시스템 primary 색을 쓴다(라이트 메뉴바=검정, 다크=흰색).
    // RingModel.glyphTint가 nil이면 UI가 Color.primary로 그린다.
}
