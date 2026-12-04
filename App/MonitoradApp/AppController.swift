import AppKit
import MonitoradCore
import MonitoradUI
import SwiftUI

/// 앱의 배선 지점. registry·설정·관측·status item·팝오버를 연결한다.
final class AppController {
    private let registry: MetricRegistry
    private let settingsStore: SettingsStore
    private let observationCoordinator: MetricObservationCoordinator
    private let indicatorModel: IndicatorModel
    private let popoverModel: PopoverModel
    private let statusItemController: StatusItemController
    private let popoverController: PopoverController
    private let hudController: HUDWindowController
    private var refreshWorkItem: DispatchWorkItem?
    private var appActivationObserver: NSObjectProtocol?
    private var screenParametersObserver: NSObjectProtocol?
    private var workspaceWakeObserver: NSObjectProtocol?
    /// replacement 모드에서 미디어 키를 가로채는 이벤트 tap. 꺼져 있으면 nil.
    private var mediaKeyTap: MediaKeyEventTap?
    /// 블루투스 기기 연결 HUD를 감지하는 IOKit 모니터.
    private var bluetoothMonitor: BluetoothDeviceMonitor?
    /// 메뉴바 배터리 지표용 최신 배터리 스냅샷(연결된 기기만).
    private var batteryReadings: [BatteryReading] = []
    /// 연결 해제 후에도 팝오버에 이름/사유를 보여 주기 위한 마지막 기기 스냅샷.
    private var batteryDeviceCache: [String: BluetoothDeviceInfo] = [:]
    /// 앱 시작 직후 초기 관측 콜백으로 HUD가 뜨지 않도록 하는 가드.
    private var isHUDReadyForObservation = false

    init() {
        let registry = MetricRegistry.makeDefault()
        let indicatorModel = IndicatorModel()
        let popoverModel = PopoverModel()

        let settingsStore = SettingsStore(knownMetricIDs: registry.ids)

        self.registry = registry
        self.settingsStore = settingsStore
        self.observationCoordinator = MetricObservationCoordinator(registry: registry)
        self.indicatorModel = indicatorModel
        self.popoverModel = popoverModel
        self.statusItemController = StatusItemController(indicatorModel: indicatorModel)
        self.popoverController = PopoverController(model: popoverModel)
        self.hudController = HUDWindowController(durationProvider: { settingsStore.settings.hudDuration })
    }

    // MARK: - 라이프사이클

    func start() {
        configurePopoverCallbacks()
        popoverController.prepareForShow = { [weak self] in
            self?.refreshPopoverState()
        }
        statusItemController.install { [weak self] in
            self?.togglePopover()
        }
        mediaKeyTap = MediaKeyEventTap { [weak self] command in
            self?.handleMediaKeyCommand(command) ?? false
        }
        observationCoordinator.setChangeHandler { [weak self] metricID, value in
            guard let self else { return }
            self.scheduleIndicatorRefresh()
            // 팝오버가 열려 있으면 해제된 지표를 포함한 가용성 사유도 즉시 갱신한다.
            if self.popoverController.isShown {
                self.refreshPopoverRows()
            }
            self.showLegacyHUDIfNeeded(metricID: metricID, value: value)
        }
        // 시스템 설정에서 권한을 바꾸고 돌아오면 replacement tap과 팝오버 안내를 재평가한다.
        appActivationObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didBecomeActiveNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            guard let self else { return }
            self.updateReplacementMode()
            if self.popoverController.isShown {
                self.refreshPopoverState()
            }
        }
        // 디스플레이 구성 변경: HUD 표시 화면·replacement tap을 재평가한다(BT 모니터 재시작 없음).
        // 슬립/웨이크는 아래 workspaceWakeObserver에서 replacement와 BT 모니터를 함께 재구독한다.
        screenParametersObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            guard let self else { return }
            self.updateReplacementMode()
            self.refreshIndicator()
        }
        workspaceWakeObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.updateReplacementMode()
            self?.bluetoothMonitor?.restart()
        }
        reconcileLaunchAtLogin()
        // 표시 여부와 무관하게 registry의 모든 지표를 관측해 availability를 최신으로 유지한다.
        // 시작 직후 초기 값 콜백으로 HUD가 뜨지 않도록 시작 구간만 억제한다.
        isHUDReadyForObservation = false
        observationCoordinator.startObservingAll(selectedMetricIDs: settingsStore.settings.selectedMetricIDs)
        isHUDReadyForObservation = true
        updateReplacementMode()
        startBluetoothMonitor()
        refreshIndicator()
    }

    func stop() {
        refreshWorkItem?.cancel()
        refreshWorkItem = nil
        if let appActivationObserver {
            NotificationCenter.default.removeObserver(appActivationObserver)
            self.appActivationObserver = nil
        }
        if let screenParametersObserver {
            NotificationCenter.default.removeObserver(screenParametersObserver)
            self.screenParametersObserver = nil
        }
        if let workspaceWakeObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(workspaceWakeObserver)
            self.workspaceWakeObserver = nil
        }
        mediaKeyTap?.stop()
        mediaKeyTap = nil
        bluetoothMonitor?.stop()
        bluetoothMonitor = nil
        popoverController.stop()
        hudController.stop()
        observationCoordinator.stopAll()
        statusItemController.uninstall()
    }

    // MARK: - 팝오버 연결

    private func configurePopoverCallbacks() {
        popoverModel.onToggleMetric = { [weak self] metricID in
            self?.toggleMetric(metricID)
        }
        popoverModel.onMoveMetric = { [weak self] movingID, targetID in
            self?.moveMetric(movingID, before: targetID)
        }
        popoverModel.onHUDDurationChange = { [weak self] duration in
            self?.setHUDDuration(duration)
        }
        popoverModel.onLaunchAtLoginChange = { [weak self] enabled in
            self?.setLaunchAtLogin(enabled)
        }
        popoverModel.onReplacementEnabledChange = { [weak self] enabled in
            self?.setReplacementEnabled(enabled)
        }
        popoverModel.onOpenAccessibilitySettings = {
            NSWorkspace.shared.open(AccessibilityPermission.settingsURL)
        }
        popoverModel.onQuit = {
            NSApp.terminate(nil)
        }
    }

    private func togglePopover() {
        popoverController.toggle(relativeTo: statusItemController.button)
    }

    // MARK: - 인디케이터

    private func scheduleIndicatorRefresh() {
        guard refreshWorkItem == nil else { return }
        let work = DispatchWorkItem { [weak self] in
            self?.refreshWorkItem = nil
            self?.refreshIndicator()
        }
        refreshWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0 / 30.0, execute: work)
    }

    private func refreshIndicator() {
        // ADR-0003: 조작 지표와 배터리 지표를 합산해 선택 순서대로 최대 3개 링을 만든다.
        let presentation = IndicatorPresentation.resolve(
            metrics: registry.metrics,
            batteryReadings: batteryReadings,
            selectedIDs: settingsStore.settings.selectedMetricIDs
        )
        statusItemController.update(presentation: presentation)
    }

    // MARK: - legacy HUD

    /// 관측된 지표 변화를 legacy HUD로 표시한다(companion 동작, 시스템 HUD는 그대로).
    private func showLegacyHUDIfNeeded(metricID: String, value: Double) {
        guard isHUDReadyForObservation else { return }
        guard let metric = registry.metric(id: metricID),
              LegacyGlyphGeometry.glyph(forMetricID: metricID, isMuted: metric.isMuted) != nil
        else { return }
        hudController.show(metricID: metricID, value: value, isMuted: metric.isMuted)
    }

    // MARK: - 블루투스 연결 HUD

    /// Apple HID 블루투스 기기 연결 모니터를 시작한다.
    /// 시작 시 기존 연결은 baseline으로 등록되어 HUD가 뜨지 않고, 이후 새 연결만 HUD로 표시한다.
    private func startBluetoothMonitor() {
        let monitor = BluetoothDeviceMonitor(
            onDeviceConnected: { [weak self] device in
                self?.showBluetoothDeviceHUD(device)
            },
            onDeviceDisconnected: { [weak self] device in
                // 예상치 못한 연결 끊김을 알리기 위해 해제도 같은 카드 HUD로 표시한다.
                self?.hudController.show(disconnectedDevice: device)
            }
        )
        monitor.onDevicesChanged = { [weak self] devices in
            self?.updateBatteryReadings(devices)
        }
        monitor.start()
        bluetoothMonitor = monitor
    }

    private func showBluetoothDeviceHUD(_ device: BluetoothDeviceInfo) {
        hudController.show(device: device)
    }

    /// 모니터 스냅샷으로 메뉴바 배터리 지표와 팝오버 사유를 갱신한다.
    /// 연결 해제된 기기는 스냅샷에서 빠져 링이 제거되고, 마지막 이름은 캐시해 사유 표시에 쓴다.
    private func updateBatteryReadings(_ devices: [BluetoothDeviceInfo]) {
        batteryReadings = BatteryReading.readings(from: devices)
        for device in devices {
            batteryDeviceCache[device.id] = device
        }
        refreshIndicator()
        if popoverController.isShown {
            refreshPopoverRows()
        }
    }

    /// 선택 정책에 쓰는 known 지표 ID: 내장 지표 + 현재 연결 배터리 + 마지막으로 본 배터리.
    /// 배터리 ID는 DeviceAddress 기반이라 연결이 끊겨도 유지된다.
    private func knownMetricIDsForSelection() -> [String] {
        var ids = registry.ids
        ids += batteryReadings.map(\.metricID)
        ids += batteryDeviceCache.keys.map(BatteryMetricID.id(deviceID:))
        var seen = Set<String>()
        return ids.filter { seen.insert($0).inserted }
    }

    // MARK: - 설정 변경

    /// 설정을 보정·저장하고 인디케이터를 다시 그린다.
    /// 관측은 모든 지표에 대해 이미 시작되어 있으며, 선택 변경은 폴링 주기 조정에만 반영한다.
    private func updateSettings(_ mutate: (inout MonitoradSettings) -> Void) {
        var updated = settingsStore.settings
        mutate(&updated)
        settingsStore.update(updated)
        observationCoordinator.updateSelectedMetricIDs(settingsStore.settings.selectedMetricIDs)
        refreshIndicator()
    }

    private func toggleMetric(_ metricID: String) {
        let current = settingsStore.settings
        let isSelected = current.selectedMetricIDs.contains(metricID)
        let knownMetricIDs = knownMetricIDsForSelection()

        if !isSelected {
            if let metric = registry.metric(id: metricID), !metric.availability.isAvailable {
                popoverModel.statusMessage = metric.availability.unavailableReason
                return
            }
            if BatteryMetricID.isBatteryMetric(metricID) {
                guard let reading = batteryReadings.first(where: { $0.metricID == metricID }),
                      reading.availability.isAvailable
                else {
                    popoverModel.statusMessage = batteryReadings
                        .first { $0.metricID == metricID }?
                        .availability.unavailableReason
                        ?? NSLocalizedString("battery.unavailable.disconnected", comment: "")
                    return
                }
            }
        }

        let toggled = MetricSelectionPolicy.toggling(
            metricID,
            selectedIDs: current.selectedMetricIDs,
            knownMetricIDs: knownMetricIDs
        )
        guard toggled != current.selectedMetricIDs else {
            popoverModel.statusMessage = MetricSelectionPolicy.selectionDisabledReason(
                metricID,
                selectedIDs: current.selectedMetricIDs,
                knownMetricIDs: knownMetricIDs
            )
            return
        }

        popoverModel.statusMessage = nil
        updateSettings { $0.selectedMetricIDs = toggled }
        refreshPopoverRows()
    }

    private func moveMetric(_ movingID: String, before targetID: String) {
        let current = settingsStore.settings.selectedMetricIDs
        let moved = MetricSelectionPolicy.moving(movingID, before: targetID, selectedIDs: current)
        guard moved != current else { return }
        updateSettings { $0.selectedMetricIDs = moved }
        refreshPopoverRows()
    }

    private func setHUDDuration(_ duration: Double) {
        updateSettings { $0.hudDuration = duration }
        // 0.1초 단위 클램프 결과를 슬라이더 표시에 되돌린다.
        popoverModel.hudDuration = settingsStore.settings.hudDuration
    }

    private func setReplacementEnabled(_ enabled: Bool) {
        ReplacementDiagnostics.info(
            "replacement 토글 변경 enabled=\(enabled) trusted=\(AccessibilityPermission.isTrusted)"
        )
        if enabled, !AccessibilityPermission.isTrusted {
            // 토글 on 시 권한 요청 프롬프트를 띄우고, 허용 전까지는 companion으로 동작한다.
            AccessibilityPermission.requestPrompt()
            popoverModel.statusMessage = AccessibilityNotice.message
        } else {
            popoverModel.statusMessage = nil
        }
        updateSettings { $0.replacementEnabled = enabled }
        popoverModel.replacementEnabled = settingsStore.settings.replacementEnabled
        updateReplacementMode()
    }

    // MARK: - replacement 모드

    /// 설정(replacementEnabled)과 Accessibility 권한에 따라 미디어 키 tap을 시작/중지한다.
    /// 권한이 없거나 tap 생성에 실패하면 companion 모드(시스템 HUD 유지 + 관측 HUD)로 동작한다.
    private func updateReplacementMode() {
        guard let mediaKeyTap else {
            refreshReplacementStatus()
            return
        }
        defer { refreshReplacementStatus() }
        let shouldReplace = settingsStore.settings.replacementEnabled && AccessibilityPermission.isTrusted
        ReplacementDiagnostics.info(
            "replacement 평가 enabled=\(settingsStore.settings.replacementEnabled) "
                + "trusted=\(AccessibilityPermission.isTrusted) running=\(mediaKeyTap.isRunning) "
                + "valid=\(mediaKeyTap.isValid) level=\(mediaKeyTap.installedTapLocation ?? "-")"
        )

        guard shouldReplace else {
            if mediaKeyTap.isRunning {
                mediaKeyTap.stop()
            }
            return
        }

        if mediaKeyTap.isRunning {
            // 무효 포트에 tapEnable(=revalidate)을 호출하지 않도록 유효성 검사를 먼저 한다.
            if mediaKeyTap.isValid {
                mediaKeyTap.revalidate()
            } else {
                ReplacementDiagnostics.notice("tap 무효/비활성 → stop + start 재설치")
                mediaKeyTap.stop()
                if mediaKeyTap.start() {
                    ReplacementDiagnostics.info("tap 재설치 성공 level=\(mediaKeyTap.installedTapLocation ?? "-")")
                } else {
                    popoverModel.statusMessage = String(localized: "popover.replacementFailed")
                }
            }
        } else if mediaKeyTap.start() {
            ReplacementDiagnostics.info("tap 시작 성공 level=\(mediaKeyTap.installedTapLocation ?? "-")")
        } else {
            popoverModel.statusMessage = String(localized: "popover.replacementFailed")
        }
    }

    /// 진단·팝오버 상태 표시용으로 현재 설치된 tap 레벨을 돌려준다.
    private func replacementTapLevel() -> ReplacementTapLevel? {
        guard let mediaKeyTap, mediaKeyTap.isRunning,
              let location = mediaKeyTap.installedTapLocation
        else { return nil }
        return location == "hid" ? .hid : .session
    }

    /// 팝오버의 replacement 상태 한 줄을 갱신한다(토글 off면 nil로 숨김).
    private func refreshReplacementStatus() {
        let status = ReplacementStatus.resolve(
            replacementEnabled: settingsStore.settings.replacementEnabled,
            accessibilityTrusted: AccessibilityPermission.isTrusted,
            tapLevel: replacementTapLevel()
        )
        popoverModel.replacementStatus = status?.message
        if let status {
            ReplacementDiagnostics.debug("replacement 상태 key=\(status.localizationKey)")
        }
    }

    private func replacementContext() -> ReplacementDecision.Context {
        let volumeControl = registry.metric(id: MetricID.volume) as? VolumeControl
        let brightnessControl = registry.metric(id: MetricID.displayBrightness) as? BrightnessControl
        return ReplacementDecision.Context(
            replacementEnabled: settingsStore.settings.replacementEnabled,
            accessibilityTrusted: AccessibilityPermission.isTrusted,
            volumeAdjustable: volumeControl?.isAdjustable ?? false,
            brightnessAdjustable: brightnessControl?.isAdjustable ?? false
        )
    }

    /// CGEventTap 콜백. true를 반환하면 이벤트를 소비해 시스템 HUD가 뜨지 않는다.
    /// 값 쓰기/제어 실패 시에는 false를 반환해 키 이벤트를 시스템에 통과시킨다(시스템 HUD·키 동작 유지).
    private func handleMediaKeyCommand(_ command: MediaKeyCommand) -> Bool {
        let context = replacementContext()
        let action = ReplacementDecision.action(for: command, context: context)
        ReplacementDiagnostics.info(
            "decision key=\(command.key) phase=\(command.phase) action=\(action) "
                + "enabled=\(context.replacementEnabled) trusted=\(context.accessibilityTrusted) "
                + "volumeAdjustable=\(context.volumeAdjustable) brightnessAdjustable=\(context.brightnessAdjustable)"
        )

        switch action {
        case .passThrough:
            return false
        case .consumeOnly:
            return true
        case let .consume(operation):
            let volumeMetric = registry.metric(id: MetricID.volume)
            let brightnessMetric = registry.metric(id: MetricID.displayBrightness)
            let result = ReplacementExecutor.execute(
                operation,
                volumeControl: volumeMetric as? VolumeControl,
                brightnessControl: brightnessMetric as? BrightnessControl,
                cachedVolume: volumeMetric?.value ?? 0,
                cachedBrightness: brightnessMetric?.value ?? 0
            )
            guard result.succeeded, let hudMetricID = result.hudMetricID else {
                // 실패 시 이벤트를 소비하지 않는다 → 시스템이 키를 처리해 HUD/볼륨이 계속 동작.
                ReplacementDiagnostics.error("replacement 실행 실패 → 이벤트 통과(시스템 HUD/키 유지)")
                return false
            }
            ReplacementDiagnostics.info(
                "replacement 실행 성공 metric=\(hudMetricID) value=\(String(format: "%.4f", result.hudValue)) "
                    + "muted=\(result.hudIsMuted) usedCachedValue=\(result.usedCachedValue)"
            )
            hudController.show(
                metricID: hudMetricID,
                value: result.hudValue,
                isMuted: result.hudIsMuted
            )
            return true
        }
    }

    private func setLaunchAtLogin(_ enabled: Bool) {
        do {
            try LaunchAtLogin.setEnabled(enabled)
            let actual = LaunchAtLogin.isEnabled
            updateSettings { $0.launchAtLogin = actual }
            popoverModel.launchAtLogin = actual
            popoverModel.statusMessage = nil
        } catch {
            popoverModel.launchAtLogin = LaunchAtLogin.isEnabled
            popoverModel.statusMessage = String(
                format: String(localized: "popover.loginItem.error"),
                error.localizedDescription
            )
        }
    }

    /// 저장된 값과 실제 SMAppService 상태가 다르면 실제 상태로 맞춘다.
    private func reconcileLaunchAtLogin() {
        let actual = LaunchAtLogin.isEnabled
        guard settingsStore.settings.launchAtLogin != actual else { return }
        settingsStore.mutate { $0.launchAtLogin = actual }
    }

    // MARK: - 팝오버 상태

    private func refreshPopoverState() {
        popoverModel.hudDuration = settingsStore.settings.hudDuration
        popoverModel.replacementEnabled = settingsStore.settings.replacementEnabled
        popoverModel.showsAccessibilityNotice = AccessibilityNotice.shouldShow(
            isTrusted: AccessibilityPermission.isTrusted
        )
        // replacement를 켜 두었지만 권한이 없으면 companion으로 동작 중임을 알린다.
        if settingsStore.settings.replacementEnabled, !AccessibilityPermission.isTrusted {
            popoverModel.statusMessage = AccessibilityNotice.message
        } else {
            popoverModel.statusMessage = nil
        }
        refreshReplacementStatus()

        let actual = LaunchAtLogin.isEnabled
        popoverModel.launchAtLogin = actual
        if settingsStore.settings.launchAtLogin != actual {
            updateSettings { $0.launchAtLogin = actual }
        }
        refreshPopoverRows()
    }

    private func refreshPopoverRows() {
        let settings = settingsStore.settings
        let selected = settings.selectedMetricIDs
        let knownMetricIDs = knownMetricIDsForSelection()

        // 선택 순서 → 나머지 조작 지표 → 나머지 연결된 배터리 기기 순으로 행을 만든다.
        var orderedIDs: [String] = selected
        orderedIDs += registry.metrics.map(\.id).filter { !selected.contains($0) }
        orderedIDs += batteryReadings.map(\.metricID).filter { !selected.contains($0) }

        popoverModel.rows = orderedIDs.compactMap { metricID in
            rowModel(for: metricID, selected: selected, knownMetricIDs: knownMetricIDs)
        }
    }

    private func rowModel(
        for metricID: String,
        selected: [String],
        knownMetricIDs: [String]
    ) -> MetricRowModel? {
        let isSelected = selected.contains(metricID)
        let disabledReason = MetricSelectionPolicy.selectionDisabledReason(
            metricID,
            selectedIDs: selected,
            knownMetricIDs: knownMetricIDs
        )

        if let metric = registry.metric(id: metricID) {
            let unavailableReason = metric.availability.unavailableReason
            // 선택된 행은 정책 사유만으로 비활성한다. 가용성 사유로 체크를 막으면
            // unavailable 지표(예: 클램쉘 밝기)를 팝오버에서 해제할 수 없게 된다.
            let selectionDisabledReason = MetricRowPolicy.selectionDisabledReason(
                isSelected: isSelected,
                unavailableReason: unavailableReason,
                policyReason: disabledReason
            )
            return MetricRowModel(
                id: metric.id,
                displayName: metric.displayName,
                tint: Color(metric.tint),
                isSelected: isSelected,
                unavailableReason: unavailableReason,
                selectionDisabledReason: selectionDisabledReason
            )
        }

        guard BatteryMetricID.isBatteryMetric(metricID) else { return nil }
        let deviceID = BatteryMetricID.deviceID(from: metricID)
        let reading = batteryReadings.first { $0.metricID == metricID }
        let cachedDevice = deviceID.flatMap { batteryDeviceCache[$0] }
        let displayName = reading?.name
            ?? cachedDevice?.name
            ?? NSLocalizedString("bluetooth.device.fallbackName", comment: "")
        let unavailableReason = reading?.availability.unavailableReason
            ?? NSLocalizedString("battery.unavailable.disconnected", comment: "")
        // 배터리 행도 같은 정책: 선택된 미연결 기기는 해제 가능, 미선택 unavailable은 선택 차단.
        let selectionDisabledReason = MetricRowPolicy.selectionDisabledReason(
            isSelected: isSelected,
            unavailableReason: unavailableReason,
            policyReason: disabledReason
        )
        return MetricRowModel(
            id: metricID,
            displayName: displayName,
            tint: Color(IndicatorPalette.ringGreen),
            isSelected: isSelected,
            unavailableReason: unavailableReason,
            selectionDisabledReason: selectionDisabledReason
        )
    }
}
