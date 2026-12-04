import Foundation

/// NX_SYSDEFINED 미디어 키의 키 종류.
public enum MediaKey: Equatable {
    case volumeUp
    case volumeDown
    case mute
    case brightnessUp
    case brightnessDown
}

/// 미디어 키 눌림/뗌 상태.
public enum MediaKeyPhase: Equatable {
    case keyDown
    case keyUp
}

/// 파싱된 미디어 키 명령.
public struct MediaKeyCommand: Equatable {
    public let key: MediaKey
    public let phase: MediaKeyPhase
    public let isRepeat: Bool

    public init(key: MediaKey, phase: MediaKeyPhase, isRepeat: Bool = false) {
        self.key = key
        self.phase = phase
        self.isRepeat = isRepeat
    }
}

/// NX_SYSDEFINED(NX_SUBTYPE_AUX_CONTROL_BUTTONS, subtype 8) 이벤트 파서(순수 함수).
///
/// - keyCode: `(data1 & 0xFFFF0000) >> 16`
/// - 눌림 상태: data1 하위 16비트의 상태 바이트. keyDown 0x0A, keyUp 0x0B.
/// - keyCode 매핑(Apple `ev_keymap.h`/IOKit hidsystem 기준):
///   볼륨 업 0(NX_KEYTYPE_SOUND_UP), 볼륨 다운 1(NX_KEYTYPE_SOUND_DOWN),
///   밝기 업 2(NX_KEYTYPE_BRIGHTNESS_UP), 밝기 다운 3(NX_KEYTYPE_BRIGHTNESS_DOWN),
///   음소거 7(NX_KEYTYPE_MUTE). 그 외는 nil(시스템에 통과).
public enum MediaKeyParser {
    /// NX_SYSDEFINED의 CGEventType rawValue.
    public static let systemDefinedEventType: UInt32 = 14
    /// NX_SUBTYPE_AUX_CONTROL_BUTTONS.
    public static let auxControlSubtype: Int16 = 8

    public static let keyDownState: Int = 0x0A
    public static let keyUpState: Int = 0x0B

    // Apple `ev_keymap.h`(IOKit hidsystem) 상수와 일치해야 한다. 방향이 뒤집히면
    // 볼륨 다운 키가 볼륨 업으로 처리되는 치명 버그가 되므로 회귀 테스트로 고정한다.
    public static let volumeUpKeyCode = 0 // NX_KEYTYPE_SOUND_UP
    public static let volumeDownKeyCode = 1 // NX_KEYTYPE_SOUND_DOWN
    public static let brightnessUpKeyCode = 2 // NX_KEYTYPE_BRIGHTNESS_UP
    public static let brightnessDownKeyCode = 3 // NX_KEYTYPE_BRIGHTNESS_DOWN
    public static let muteKeyCode = 7 // NX_KEYTYPE_MUTE

    /// NX_SYSDEFINED 이벤트인지.
    public static func isSystemDefinedEvent(type: UInt32) -> Bool {
        type == systemDefinedEventType
    }

    /// 시스템 정의 이벤트의 type/subtype/data1에서 미디어 키 명령을 파싱한다.
    /// 미디어 키가 아니거나 알 수 없는 키/상태면 nil.
    public static func parse(type: UInt32, subtype: Int16, data1: Int) -> MediaKeyCommand? {
        guard isSystemDefinedEvent(type: type), subtype == auxControlSubtype else {
            return nil
        }

        let keyCode = (data1 & 0xFFFF0000) >> 16
        let flags = data1 & 0x0000FFFF
        let state = (flags >> 8) & 0xFF
        let phase: MediaKeyPhase
        switch state {
        case keyDownState:
            phase = .keyDown
        case keyUpState:
            phase = .keyUp
        default:
            return nil
        }

        let key: MediaKey
        switch keyCode {
        case volumeUpKeyCode:
            key = .volumeUp
        case volumeDownKeyCode:
            key = .volumeDown
        case muteKeyCode:
            key = .mute
        case brightnessUpKeyCode:
            key = .brightnessUp
        case brightnessDownKeyCode:
            key = .brightnessDown
        default:
            return nil
        }

        // 반복 입력 표시(하위 비트). 값 변경은 호출자가 매 이벤트마다 적용한다.
        let isRepeat = (flags & 0x1) != 0
        return MediaKeyCommand(key: key, phase: phase, isRepeat: isRepeat)
    }
}
