import Foundation

/// replacement 모드에서 볼륨을 직접 조절하는 경계(프로덕션: CoreAudio write).
public protocol VolumeControl: AnyObject {
    /// 현재 음소거 여부.
    var isMuted: Bool { get }
    /// 지금 값을 쓸 수 있는지(장치·속성 가용성 포함).
    var isAdjustable: Bool { get }
    /// 절대 볼륨(0...1) 쓰기. 성공 여부를 반환한다.
    @discardableResult
    func setVolume(_ value: Double) -> Bool
    /// 음소거 상태 쓰기. 성공 여부를 반환한다.
    @discardableResult
    func setMuted(_ muted: Bool) -> Bool
}

/// replacement 모드에서 디스플레이 밝기를 직접 조절하는 경계(프로덕션: DisplayServices write).
public protocol BrightnessControl: AnyObject {
    /// 지금 값을 쓸 수 있는지(프레임워크·내장 디스플레이 가용성 포함).
    var isAdjustable: Bool { get }
    /// 지정한 밝기(0...1) 쓰기. 성공 여부를 반환한다.
    @discardableResult
    func setBrightness(_ value: Double) -> Bool
}
