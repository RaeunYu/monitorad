import AppKit
import ApplicationServices
import CoreGraphics
import MonitoradCore

/// CGEventTap으로 NX_SYSDEFINED 미디어 키를 가로채는 래퍼.
///
/// 콜백이 true를 반환하면 이벤트를 소비해(반환 nil) 시스템 HUD가 뜨지 않게 한다.
/// tap 생성 실패·비활성화 시 이벤트는 그대로 통과시켜 시스템 HUD가 계속 동작한다.
///
/// 알려진 한계(동작 변경 없음): 일부 환경/보안 설정에서는 session tap(또는 HID 폴백)이
/// 생성에 성공해도 미디어 키 이벤트가 전달되지 않는 "조용한 실패"가 있을 수 있다.
/// 이 경우를 코드로 감지할 수 없으므로 실제 미디어 키 수신 여부는 실기기에서 확인해야 한다.
/// (수용 기준: 권한 허용 후 실키 검증 절차로 확인)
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

    /// 마지막으로 설치된 tap 레벨("hid"/"session"). 진단 로그용.
    private(set) var installedTapLocation: String?

    /// tap 포트가 유효하고 활성인지. 슬립/웨이크·디스플레이 변경 후 재설치 판단에 쓴다.
    var isValid: Bool {
        guard let eventTap else { return false }
        return CFMachPortIsValid(eventTap) && CGEvent.tapIsEnabled(tap: eventTap)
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

        // Tahoe 시스템 HUD를 억제하려면 시스템보다 먼저 키 이벤트를 소비해야 한다.
        // HID 레벨(.cghidEventTap)을 우선하고, 생성 실패 시 session 레벨로 폴백한다.
        let hidTap = CGEvent.tapCreate(
            tap: .cghidEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: mask,
            callback: callback,
            userInfo: userInfo
        )
        let location = hidTap == nil ? "session" : "hid"
        let tap = hidTap ?? CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: mask,
            callback: callback,
            userInfo: userInfo
        )

        guard let tap else {
            installedTapLocation = nil
            ReplacementDiagnostics.error("tap 생성 실패(HID/session 모두). Accessibility 권한/시스템 상태 확인 필요")
            return false
        }
        eventTap = tap
        installedTapLocation = location
        let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
        runLoopSource = source
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
        ReplacementDiagnostics.notice("tap 설치됨(level=\(location))")
        if location == "session" {
            ReplacementDiagnostics.error("HID tap 없이 session tap으로 동작 중 — Tahoe 시스템 HUD가 함께 표시될 수 있다")
        }
        return true
    }

    /// tap을 해제한다. 중복 호출에 안전하다.
    func stop() {
        if let runLoopSource {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), runLoopSource, .commonModes)
            // 소스도 무효화해 run loop가 해제된 소스를 참조하지 않게 한다.
            CFRunLoopSourceInvalidate(runLoopSource)
        }
        runLoopSource = nil
        if let eventTap {
            CGEvent.tapEnable(tap: eventTap, enable: false)
            // 포트를 무효화한 뒤 참조를 놓아 누수를 막는다.
            CFMachPortInvalidate(eventTap)
        }
        eventTap = nil
        if installedTapLocation != nil {
            ReplacementDiagnostics.notice("tap 해제(level=\(installedTapLocation ?? "-"))")
        }
        installedTapLocation = nil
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
            ReplacementDiagnostics.error("tap 비활성화됨(type=\(type.rawValue)) → 재활성화 시도")
            if let eventTap {
                CGEvent.tapEnable(tap: eventTap, enable: true)
            }
            return Unmanaged.passUnretained(event)
        }

        guard let nsEvent = NSEvent(cgEvent: event),
              nsEvent.type == .systemDefined
        else {
            return Unmanaged.passUnretained(event)
        }

        let subtype = nsEvent.subtype.rawValue
        let data1 = nsEvent.data1
        guard subtype == MediaKeyParser.auxControlSubtype,
              let command = MediaKeyParser.parse(
                  type: UInt32(nsEvent.type.rawValue),
                  subtype: subtype,
                  data1: data1
              )
        else {
            // subtype/keyCode가 미디어 키가 아니면 그대로 통과시킨다.
            ReplacementDiagnostics.debug(
                "시스템 정의 이벤트 무시 subtype=\(subtype) data1=\(data1) keyCode=\((data1 & 0xFFFF0000) >> 16)"
            )
            return Unmanaged.passUnretained(event)
        }

        ReplacementDiagnostics.info(
            "미디어 키 수신 key=\(command.key) phase=\(command.phase) repeat=\(command.isRepeat) "
                + "subtype=\(subtype) keyCode=\((data1 & 0xFFFF0000) >> 16)"
        )
        let consume = handler(command)
        ReplacementDiagnostics.info("replacement 판정 key=\(command.key) consume=\(consume)")
        return consume ? nil : Unmanaged.passUnretained(event)
    }
}
