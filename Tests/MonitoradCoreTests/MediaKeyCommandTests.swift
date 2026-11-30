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
        XCTAssertEqual(parse(keyCode: 0)?.key, .volumeDown)
        XCTAssertEqual(parse(keyCode: 1)?.key, .volumeUp)
    }

    func testBrightnessKeysParse() {
        XCTAssertEqual(parse(keyCode: 2)?.key, .brightnessDown)
        XCTAssertEqual(parse(keyCode: 3)?.key, .brightnessUp)
    }

    func testMuteKeyParses() {
        XCTAssertEqual(parse(keyCode: 7)?.key, .mute)
    }

    func testKeyDownAndKeyUpPhases() {
        XCTAssertEqual(parse(keyCode: 0, state: MediaKeyParser.keyDownState)?.phase, .keyDown)
        XCTAssertEqual(parse(keyCode: 0, state: MediaKeyParser.keyUpState)?.phase, .keyUp)
    }

    func testRepeatFlagParses() {
        let command = parse(keyCode: 1, repeatFlag: 1)
        XCTAssertEqual(command?.key, .volumeUp)
        XCTAssertEqual(command?.isRepeat, true)
        XCTAssertEqual(parse(keyCode: 1)?.isRepeat, false)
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
