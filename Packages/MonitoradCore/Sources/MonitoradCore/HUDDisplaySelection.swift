import CoreGraphics
import Foundation

/// HUD를 표시할 화면 선택(순수 함수).
///
/// 마우스 위치가 속한 화면 프레임을 고르고, 어느 화면에도 없으면 주 디스플레이를 쓴다.
public enum HUDDisplaySelection {
    /// 클릭/조작 지점이 속한 화면 프레임. 없으면 `fallback`.
    /// - Parameters:
    ///   - point: 화면 좌표계(AppKit, y-up)의 마우스 위치.
    ///   - screenFrames: 연결된 화면들의 화면 프레임.
    ///   - fallback: 어느 화면에도 속하지 않을 때 쓸 주 디스플레이 프레임.
    public static func screenFrame(
        containing point: CGPoint,
        screenFrames: [CGRect],
        fallback: CGRect
    ) -> CGRect {
        screenFrames.first { $0.contains(point) } ?? fallback
    }
}
