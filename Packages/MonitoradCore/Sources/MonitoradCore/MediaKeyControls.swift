import Foundation

/// replacement 모드에서 볼륨을 직접 조절하는 경계(프로덕션: CoreAudio write).
public protocol VolumeControl: AnyObject {
    /// 현재 음소거 여부.
    var isMuted: Bool { get }
    /// 지금 값을 쓸 수 있는지(장치·속성 가용성 포함).
    var isAdjustable: Bool { get }
    /// 현재 볼륨(음소거와 무관한 0...1 스칼라). 읽을 수 없으면 nil.
    /// 연타 시 캐시 대신 live 값을 쓰기 위해 매 이벤트마다 조회한다.
    func currentVolume() -> Double?
    /// 현재 음소거 상태(live). 읽을 수 없으면 nil.
    /// 리스너 갱신 지연으로 캐시(`isMuted`)가 stale일 수 있어 mute 토글 판단에 우선 사용한다.
    func currentMuteState() -> Bool?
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
    /// 현재 밝기(0...1). 읽을 수 없으면 nil. 연타 시 live 값을 쓰기 위해 매 이벤트마다 조회한다.
    func currentBrightness() -> Double?
    /// 지정한 밝기(0...1) 쓰기. 성공 여부를 반환한다.
    @discardableResult
    func setBrightness(_ value: Double) -> Bool
}
