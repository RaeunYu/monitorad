import AppKit
import MonitoradCore
import MonitoradUI
import SwiftUI

/// 팝오버 컨트롤러. SwiftUI 팝오버를 status item 버튼에 붙이고 transient로 동작시킨다.
///
/// `LSUIElement` 메뉴바 앱은 활성 상태가 아닐 수 있어 `.transient`만으로는 바깥 클릭 닫힘이
/// 보장되지 않는다. 그래서 전역/로컬 마우스 다운 모니터로 바깥 클릭을 감지해 닫는다.
/// 닫힘 판정은 Core의 순수 함수 ``PopoverDismissPolicy``가 담당한다.
final class PopoverController: NSObject, NSPopoverDelegate {
    private let popover = NSPopover()
    private let hostingController: NSHostingController<PopoverView>

    /// 팝오버를 띄운 status item 버튼. status item 영역 판정에 쓴다.
    private weak var anchorButton: NSStatusBarButton?

    /// 바깥 클릭 감지용 이벤트 모니터. 열려 있는 동안만 유지하고 닫힘·종료 시 반드시 해제한다.
    private var globalMouseMonitor: Any?
    private var localMouseMonitor: Any?

    /// 팝오버를 열기 직전에 호출된다. 앱이 최신 상태로 모델을 채운다.
    var prepareForShow: (() -> Void)?

    /// transient 팝오버가 닫힌 직후 status item 클릭으로 곧바로 다시 열리는 것을 막는 간격.
    private static let reopenSuppressionInterval: TimeInterval = 0.3
    private var suppressToggleUntil = Date.distantPast

    init(model: PopoverModel) {
        hostingController = NSHostingController(rootView: PopoverView(model: model))
        super.init()
        hostingController.sizingOptions = [.preferredContentSize]
        popover.contentViewController = hostingController
        popover.behavior = .transient
        popover.animates = true
        popover.delegate = self
    }

    deinit {
        removeMouseMonitors()
    }

    var isShown: Bool {
        popover.isShown
    }

    /// 열려 있으면 닫고, 닫혀 있으면 연다. 방금 닫힌 직후의 재열기는 무시한다.
    func toggle(relativeTo button: NSStatusBarButton?) {
        if popover.isShown {
            close()
            return
        }
        guard Date() >= suppressToggleUntil, let button else { return }
        anchorButton = button
        prepareForShow?()
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        installMouseMonitors()

        // 메뉴바 아이콘으로 열면 앱이 비활성 상태라 SwiftUI Toggle이 회색(비활성)으로 렌더된다.
        // 팝오버를 표시하는 동안 앱/팝오버 창을 활성화해 활성 색(파란 토글)으로 그린다.
        // LSUIElement 앱이라 Dock 아이콘은 생기지 않는다.
        NSApp.activate(ignoringOtherApps: true)
        popover.contentViewController?.view.window?.makeKeyAndOrderFront(nil)
    }

    func close() {
        popover.performClose(nil)
        removeMouseMonitors()
        suppressToggleUntil = Date().addingTimeInterval(Self.reopenSuppressionInterval)
    }

    /// 앱 종료 시 이벤트 모니터를 확실히 해제한다.
    func stop() {
        close()
        removeMouseMonitors()
        anchorButton = nil
    }

    // MARK: - NSPopoverDelegate

    func popoverDidClose(_ notification: Notification) {
        removeMouseMonitors()
        anchorButton = nil
        suppressToggleUntil = Date().addingTimeInterval(Self.reopenSuppressionInterval)
    }

    // MARK: - 바깥 클릭 닫힘

    private func installMouseMonitors() {
        // 중복 설치 방지.
        guard globalMouseMonitor == nil, localMouseMonitor == nil else { return }
        let mask: NSEvent.EventTypeMask = [.leftMouseDown, .rightMouseDown, .otherMouseDown]

        // 다른 앱·바탕화면 클릭: 이벤트가 우리 앱으로 오지 않으므로 전역 모니터가 필요하다.
        globalMouseMonitor = NSEvent.addGlobalMonitorForEvents(matching: mask) { [weak self] _ in
            DispatchQueue.main.async {
                self?.dismissIfClickOutsidePopover()
            }
        }
        // 우리 앱 창(팝오버·status item) 클릭: 로컬 모니터에서 판정하고 이벤트는 그대로 넘긴다.
        localMouseMonitor = NSEvent.addLocalMonitorForEvents(matching: mask) { [weak self] event in
            self?.dismissIfClickOutsidePopover()
            return event
        }
    }

    private func removeMouseMonitors() {
        if let globalMouseMonitor {
            NSEvent.removeMonitor(globalMouseMonitor)
            self.globalMouseMonitor = nil
        }
        if let localMouseMonitor {
            NSEvent.removeMonitor(localMouseMonitor)
            self.localMouseMonitor = nil
        }
    }

    private func dismissIfClickOutsidePopover() {
        guard popover.isShown,
              let popoverWindow = popover.contentViewController?.view.window
        else { return }

        let statusItemFrame = anchorButton?.window?.frame ?? .null
        let shouldDismiss = PopoverDismissPolicy.shouldDismissOnClick(
            point: NSEvent.mouseLocation,
            popoverFrame: popoverWindow.frame,
            statusItemFrame: statusItemFrame,
            isShown: popover.isShown
        )
        if shouldDismiss {
            close()
        }
    }
}
