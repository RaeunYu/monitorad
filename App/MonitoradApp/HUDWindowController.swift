import AppKit
import MonitoradCore
import MonitoradUI
import SwiftUI

/// legacy HUD 오버레이 패널 컨트롤러.
///
/// `NSPanel` 하나를 재사용해 같은 지표의 연속 입력에는 값과 타이머만 갱신한다.
/// 표시 시간이 끝나면 페이드 후 `orderOut` 하고, 다음 입력에서 다시 보여 준다.
/// 시스템 HUD는 건드리지 않는 companion 동작이며, 마우스 이벤트는 무시한다.
final class HUDWindowController {
    private let stateMachine: HUDStateMachine
    private let durationProvider: () -> TimeInterval
    private let model = LegacyHUDModel()
    private let hostingController: NSHostingController<LegacyHUDView>
    private var panel: NSPanel?
    private var tickTimer: Timer?

    init(
        stateMachine: HUDStateMachine = HUDStateMachine(),
        durationProvider: @escaping () -> TimeInterval
    ) {
        self.stateMachine = stateMachine
        self.durationProvider = durationProvider
        self.hostingController = NSHostingController(rootView: LegacyHUDView(model: model))
    }

    deinit {
        tickTimer?.invalidate()
    }

    /// 관측된 지표 변화를 HUD로 표시한다.
    /// 같은 지표가 표시 중이면 패널을 새로 만들지 않고 값만 갱신하고 타이머를 리셋한다.
    /// `value`는 0...1 정규화 계약이며 여기서 clamp해 비정상 입력이 글리프/미터로 새지 않게 한다.
    func show(metricID: String, value: Double, isMuted: Bool) {
        let clampedValue = min(max(value, 0), 1)
        show(
            content: .metric(metricID: metricID, value: clampedValue, isMuted: isMuted),
            screen: targetScreen()
        )
    }

    /// 블루투스 기기 연결 HUD를 표시한다.
    /// 연결 이벤트에는 화면 정보가 없으므로 주 디스플레이(없으면 첫 화면)에 표시한다.
    func show(device: BluetoothDeviceInfo) {
        show(content: .deviceConnection(device), screen: primaryScreen())
    }

    /// 블루투스 기기 연결 해제 HUD를 표시한다(같은 단일 패널·hudDuration 재사용).
    func show(disconnectedDevice: BluetoothDeviceInfo) {
        show(content: .deviceDisconnection(disconnectedDevice), screen: primaryScreen())
    }

    private func show(content: HUDContent, screen: NSScreen?) {
        stateMachine.show(content: content, duration: durationProvider())
        model.update(content: content, opacity: 1)
        presentPanelIfNeeded()
        if let screen {
            let layout = HUDLayout.resolve(visibleFrame: screen.visibleFrame)
            panel?.setFrame(layout.cardFrame, display: false)
        }
        panel?.orderFrontRegardless()
        startTickTimerIfNeeded()
    }

    /// 앱 종료 시 타이머를 멈추고 패널을 정리한다.
    func stop() {
        tickTimer?.invalidate()
        tickTimer = nil
        panel?.orderOut(nil)
        panel?.close()
        panel = nil
        stateMachine.hide()
    }

    // MARK: - 패널

    private func presentPanelIfNeeded() {
        guard panel == nil else { return }
        let panel = NSPanel(
            contentRect: CGRect(origin: .zero, size: HUDLayout.cardSize),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.isOpaque = false
        panel.backgroundColor = .clear
        // 카드 경계에 그림자/광晕이 남아 테두리처럼 보이는 문제를 막기 위해 그림자를 끈다.
        panel.hasShadow = false
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        panel.ignoresMouseEvents = true
        panel.hidesOnDeactivate = false
        panel.isMovable = false
        panel.contentViewController = hostingController
        self.panel = panel
    }

    /// 마우스가 위치한 화면. 없으면 주 디스플레이.
    private func targetScreen() -> NSScreen? {
        let screens = NSScreen.screens
        guard let fallback = NSScreen.main ?? screens.first else { return nil }
        let selectedFrame = HUDDisplaySelection.screenFrame(
            containing: NSEvent.mouseLocation,
            screenFrames: screens.map(\.frame),
            fallback: fallback.frame
        )
        return screens.first { $0.frame == selectedFrame } ?? fallback
    }

    /// 주 디스플레이(연결 이벤트는 화면 정보가 없어 주 디스플레이 휴리스틱을 쓴다).
    private func primaryScreen() -> NSScreen? {
        NSScreen.main ?? NSScreen.screens.first
    }

    // MARK: - 표시 타이머

    private func startTickTimerIfNeeded() {
        guard tickTimer == nil else { return }
        let timer = Timer(timeInterval: 1.0 / 30.0, repeats: true) { [weak self] _ in
            self?.tick()
        }
        RunLoop.main.add(timer, forMode: .common)
        tickTimer = timer
    }

    private func tick() {
        stateMachine.tick()
        let state = stateMachine.state
        guard state.visibility != .hidden else {
            tickTimer?.invalidate()
            tickTimer = nil
            panel?.orderOut(nil)
            model.update(content: state.content, opacity: 0)
            return
        }
        model.update(content: state.content, opacity: 1 - state.fadeProgress)
    }
}
