import MonitoradCore
import XCTest

/// NX_SYSDEFINED 미디어 키 파서.
final class MediaKeyCommandTests: XCTestCase {
    private func data1(keyCode: Int, state: Int, repeatFlag: Int = 0) -> Int {
        (keyCode << 16) | (state << 8) | repeatFlag
    }

    private func parse(keyCode: Int, state: Int = MediaKeyParser.keyDownState, repeatFlag: Int = 0) -> MediaKeyCommand? {
        MediaKeyParser.parse(
            type: MediaKeyParser.systemDefinedEventType,
            subtype: MediaKeyParser.auxControlSubtype,
            data1: data1(keyCode: keyCode, state: state, repeatFlag: repeatFlag)
        )
    }

    func testVolumeKeysParse() {
        XCTAssertEqual(parse(keyCode: 0)?.key, .volumeUp)
        XCTAssertEqual(parse(keyCode: 1)?.key, .volumeDown)
    }

    func testBrightnessKeysParse() {
        XCTAssertEqual(parse(keyCode: 2)?.key, .brightnessUp)
        XCTAssertEqual(parse(keyCode: 3)?.key, .brightnessDown)
    }

    /// Apple `ev_keymap.h`(IOKit hidsystem) 상수와 매핑이 일치해야 한다.
    /// NX_KEYTYPE_SOUND_UP=0, SOUND_DOWN=1, BRIGHTNESS_UP=2, BRIGHTNESS_DOWN=3, MUTE=7.
    /// 방향이 뒤집히면 볼륨 다운(fn+F11)이 볼륨 업으로 처리되는 치명 버그가 된다.
    func testKeyCodesMatchIOKitConstants() {
        XCTAssertEqual(MediaKeyParser.volumeUpKeyCode, 0)
        XCTAssertEqual(MediaKeyParser.volumeDownKeyCode, 1)
        XCTAssertEqual(MediaKeyParser.brightnessUpKeyCode, 2)
        XCTAssertEqual(MediaKeyParser.brightnessDownKeyCode, 3)
        XCTAssertEqual(MediaKeyParser.muteKeyCode, 7)

        XCTAssertEqual(parse(keyCode: MediaKeyParser.volumeUpKeyCode)?.key, .volumeUp)
        XCTAssertEqual(parse(keyCode: MediaKeyParser.volumeDownKeyCode)?.key, .volumeDown)
        XCTAssertEqual(parse(keyCode: MediaKeyParser.brightnessUpKeyCode)?.key, .brightnessUp)
        XCTAssertEqual(parse(keyCode: MediaKeyParser.brightnessDownKeyCode)?.key, .brightnessDown)
        XCTAssertEqual(parse(keyCode: MediaKeyParser.muteKeyCode)?.key, .mute)
    }

    func testMuteKeyParses() {
        XCTAssertEqual(parse(keyCode: 7)?.key, .mute)
    }

    func testKeyDownAndKeyUpPhases() {
        XCTAssertEqual(parse(keyCode: 0, state: MediaKeyParser.keyDownState)?.phase, .keyDown)
        XCTAssertEqual(parse(keyCode: 0, state: MediaKeyParser.keyUpState)?.phase, .keyUp)
    }

    func testRepeatFlagParses() {
        // 볼륨 업(0) 반복 입력.
        let command = parse(keyCode: MediaKeyParser.volumeUpKeyCode, repeatFlag: 1)
        XCTAssertEqual(command?.key, .volumeUp)
        XCTAssertEqual(command?.isRepeat, true)
        XCTAssertEqual(parse(keyCode: MediaKeyParser.volumeUpKeyCode)?.isRepeat, false)
    }

    func testUnknownKeyCodeReturnsNil() {
        XCTAssertNil(parse(keyCode: 9))
        XCTAssertNil(parse(keyCode: 11))
    }

    func testUnknownStateReturnsNil() {
        XCTAssertNil(parse(keyCode: 1, state: 0x00))
        XCTAssertNil(parse(keyCode: 1, state: 0x0C))
    }

    func testWrongEventTypeOrSubtypeReturnsNil() {
        let payload = data1(keyCode: 1, state: MediaKeyParser.keyDownState)
        XCTAssertNil(MediaKeyParser.parse(type: 10, subtype: 8, data1: payload))
        XCTAssertNil(MediaKeyParser.parse(type: 14, subtype: 7, data1: payload))
    }
}
