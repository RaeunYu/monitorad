import AppKit
import ApplicationServices
import CoreGraphics
import MonitoradCore

/// CGEventTap으로 NX_SYSDEFINED 미디어 키를 가로채는 래퍼.
///
/// 콜백이 true를 반환하면 이벤트를 소비해(반환 nil) 시스템 HUD가 뜨지 않게 한다.
/// tap 생성 실패·비활성화 시 이벤트는 그대로 통과시켜 시스템 HUD가 계속 동작한다.
final class MediaKeyEventTap {
    private var eventTap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?
    private let handler: (MediaKeyCommand) -> Bool

    /// - Parameter handler: 미디어 키 명령을 받아 true면 소비, false면 통과.
    init(handler: @escaping (MediaKeyCommand) -> Bool) {
        self.handler = handler
    }

    deinit {
        stop()
    }

    var isRunning: Bool {
        eventTap != nil
    }

    /// tap을 설치한다. 이미 설치돼 있으면 아무것도 하지 않고 true.
    /// 세션 tap 생성에 실패하면 HID tap으로 한 번 더 시도한다.
    @discardableResult
    func start() -> Bool {
        guard eventTap == nil else { return true }

        let mask = CGEventMask(1) << MediaKeyParser.systemDefinedEventType
        let callback: CGEventTapCallBack = { _, type, event, refcon in
            guard let refcon else { return Unmanaged.passUnretained(event) }
            let tap = Unmanaged<MediaKeyEventTap>.fromOpaque(refcon).takeUnretainedValue()
            return tap.handle(type: type, event: event)
        }
        let userInfo = Unmanaged.passUnretained(self).toOpaque()

        let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: mask,
            callback: callback,
            userInfo: userInfo
        ) ?? CGEvent.tapCreate(
            tap: .cghidEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: mask,
            callback: callback,
            userInfo: userInfo
        )

        guard let tap else { return false }
        eventTap = tap
        let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
        runLoopSource = source
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
        return true
    }

    /// tap을 해제한다. 중복 호출에 안전하다.
    func stop() {
        if let runLoopSource {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), runLoopSource, .commonModes)
        }
        runLoopSource = nil
        if let eventTap {
            CGEvent.tapEnable(tap: eventTap, enable: false)
        }
        eventTap = nil
    }

    /// 슬립/웨이크·디스플레이 구성 변경 뒤 tap을 다시 활성화한다.
    /// (시스템이 tap을 비활성화했어도 재활성화를 시도한다.)
    func revalidate() {
        guard let eventTap else { return }
        CGEvent.tapEnable(tap: eventTap, enable: true)
    }

    // MARK: - 이벤트 처리

    private func handle(type: CGEventType, event: CGEvent) -> Unmanaged<CGEvent>? {
        // 시스템이 timeout/사용자 입력으로 tap을 끄면 즉시 복구한다.
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            if let eventTap {
                CGEvent.tapEnable(tap: eventTap, enable: true)
            }
            return Unmanaged.passUnretained(event)
        }

        guard let nsEvent = NSEvent(cgEvent: event),
              nsEvent.type == .systemDefined,
              nsEvent.subtype.rawValue == MediaKeyParser.auxControlSubtype,
              let command = MediaKeyParser.parse(
                  type: UInt32(nsEvent.type.rawValue),
                  subtype: nsEvent.subtype.rawValue,
                  data1: nsEvent.data1
              )
        else {
            return Unmanaged.passUnretained(event)
        }

        return handler(command) ? nil : Unmanaged.passUnretained(event)
    }
}
