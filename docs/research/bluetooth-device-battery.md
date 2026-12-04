# 블루투스 기기 배터리·연결 HUD 조사

조사일: 2026-12-04. macOS 26.x, arm64에서 로컬 검증한 사실과 인용을 정리한다. 구현은 이슈 #20(블루투스 기기 연결 HUD)이며, #7(메뉴바 배터리 지표)이 이 경로를 재사용한다.

## 핵심 사실

- **레지스트리 경로**: IOKit 클래스 `AppleDeviceManagementHIDEventService`에 Apple HID(Magic) 블루투스 기기 정보가 있다. 공개 IOKit API로 읽을 수 있고 **별도 권한(TCC)이 필요 없다**.
- **실측 키**(이 Mac, 연결된 Magic 기기 2대):

  | 키 | Magic Keyboard 2 | Magic Mouse | 의미 |
  |---|---|---|---|
  | `IOClass` | `AppleDeviceManagementHIDEventService` | 같은 값 | 레지스트리 서비스 클래스 |
  | `Product` | `R's Magic Keyboard 2` | `왈랭's Mouse` | 표시 이름(사용자 지정 가능) |
  | `Transport` | `Bluetooth` | `Bluetooth` | 블루투스 여부 판별 |
  | `HasBattery` | `Yes`(=1) | `Yes`(=1) | 배터리 속성 유무 |
  | `BatteryPercent` | `63` | `89` | 잔량 %(0...100) |
  | `DeviceAddress` | `04-69-f8-d4-2e-8a` | `94-f6-d6-bf-07-ad` | 안정 식별자 |
  | `VendorID` | `76`(0x004C, Apple) | `76` | Apple HID 판별 |
  | `ProductID` | `615`(0x0267) | `617`(0x0269) | 기기 종류 판별(키보드/트랙패드/마우스) |
  | `PrimaryUsage` | `11` | `11` | 키보드/포인터 계열 usage |
  | `ConnectionNotificationType` | `KBConnected` | `MOConnected` | 연결 알림 종류(참고용) |
  | `ReportInterval` | `8000` | `8000` | HID 리포트 주기(참고용) |

  같은 클래스에 **내장 SPI 키보드/트랙패드**(`Transport = SPI`, `VendorID = 1452`, `Product = Apple Internal Keyboard / Trackpad`)도 있으므로 `Transport == "Bluetooth"` 필터가 필요하다. 내장 기기에는 `HasBattery`·`BatteryPercent`·`DeviceAddress` 키가 없다.
- **기기 종류 매핑**(Apple VendorID `0x004C` 기준):

  | ProductID | 기기 | HUD 아이콘(SF Symbol) |
  |---|---|---|
  | `0x0267`(615) | Magic Keyboard 계열 | `keyboard` |
  | `0x0265`(613) | Magic Trackpad 계열 | `rectangle.and.hand.point.up.left` (macOS 26에 `trackpad` 심볼 없음) |
  | `0x0269`(617) | Magic Mouse 계열 | `computermouse` |
  | 그 외 | 일반 기기 | `dot.radiowaves.left.and.right` |

  `Product` 이름은 사용자가 바꿀 수 있으므로(실측: `왈랭's Mouse`) ProductID를 우선하고, VendorID/ProductID가 없거나 Apple 목록에 없을 때만 이름 키워드(keyboard/mouse/trackpad)로 폴백한다.
- **연결/해제 알림**: `IOServiceMatching("AppleDeviceManagementHIDEventService")` +
  `IONotificationPortCreate(kIOMainPortDefault)` + `IONotificationPortSetDispatchQueue(port, .main)` +
  `IOServiceAddMatchingNotification(port, kIOFirstMatchNotification, ...)`로 새 연결을,
  `kIOTerminatedNotification`으로 해제를 받는다. 등록 직후 iterator를 비워 기존 연결을 **baseline**으로 기록하면
  "앱 시작 후 새로 연결된 기기"만 HUD로 표시할 수 있다.
- **속성 읽기**: `IORegistryEntryCreateCFProperties(service, &props, kCFAllocatorDefault, 0)`로 딕셔너리 일괄 조회(키별 조회보다 간단). Swift에서는 `as? [String: Any]` 후 `NSNumber`/`String`으로 캐스팅한다.
- **배터리 갱신 주기**: 이 레지스트리 값은 연결 시점 스냅샷에 가깝고, **배터리 변화 알림은 제공되지 않는다.** 실시간 % 갱신이 필요하면 주기적 재조회(폴링) 또는 별도 경로가 필요하다. #20은 "연결 시점 배터리"만 표시한다.
- **한계**:
  - iPhone·iPad·Apple Watch·AirPods는 이 레지스트리에 없다 → #7 후속 조사 범위.
  - 클래스/키 이름과 `HasBattery` 타입(Bool/NSNumber/"Yes")은 macOS 버전에 따라 달라질 수 있다 → 타입 유연 파싱·nil 허용.
  - `Product`가 비어 있거나 사용자 지정 이름일 수 있다 → 종류는 ProductID 우선, 표시 이름은 IOKit 값 그대로.
  - `BatteryPercent`가 없으면 % 표시를 생략하고 16블록 미터도 숨긴다(크래시 금지).
  - 기기 연결 이벤트에는 "어느 화면에서 연결됐는지" 정보가 없어 HUD는 주 디스플레이에 표시한다.
  - **서드파티(Logitech 등) 블루투스 기기**는 이 `AppleDeviceManagementHIDEventService` 레지스트리에
    Apple HID로 등록되지 않거나 VendorID/ProductID·속성 구조가 달라 #20 범위에서 표시되지 않을 수 있다.
    이 경로는 Apple HID(Magic) 기기 우선이며, 서드파티 매칭 확대는 #7 후속 조사 범위다.
  - HUD 아이콘은 SF Symbols를 쓰고, 해당 macOS에 심볼이 없으면 일반 기기 아이콘으로 런타임 폴백한다.

## 검증 명령 (로컬)

```bash
# 1) 레지스트리 원본 확인(내장 SPI + 블루투스 Magic 기기 모두 나온다)
ioreg -r -c AppleDeviceManagementHIDEventService -l | grep -E '"Product"|"Transport"|"HasBattery"|"BatteryPercent"|"DeviceAddress"|"ProductID"|"VendorID"'

# 2) 공개 IOKit 읽기 확인(Swift)
cat > /tmp/iokit_probe.swift <<'SWIFT'
import Foundation
import IOKit

func readProperties(_ service: io_service_t) -> [String: Any]? {
    var properties: Unmanaged<CFMutableDictionary>?
    guard IORegistryEntryCreateCFProperties(service, &properties, kCFAllocatorDefault, 0) == KERN_SUCCESS,
          let dict = properties?.takeRetainedValue() as? [String: Any] else { return nil }
    return dict
}
var iterator: io_iterator_t = 0
guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("AppleDeviceManagementHIDEventService"), &iterator) == KERN_SUCCESS else { exit(1) }
var service = IOIteratorNext(iterator)
while service != 0 {
    if let props = readProperties(service) { print(props["Product"] ?? "-", props["Transport"] ?? "-", props["BatteryPercent"] ?? "-") }
    IOObjectRelease(service)
    service = IOIteratorNext(iterator)
}
IOObjectRelease(iterator)
SWIFT
swiftc -framework IOKit -framework CoreFoundation /tmp/iokit_probe.swift -o /tmp/iokit_probe && /tmp/iokit_probe
```

실측 출력 예시:

```
Apple Internal Keyboard / Trackpad SPI -
왈랭's Mouse Bluetooth 89
R's Magic Keyboard 2 Bluetooth 63
```

## 재사용 경로 (#7 메뉴바 배터리 지표)

- Core: `BluetoothDevicePropertyParser`(속성 → ``BluetoothDeviceInfo``), `BluetoothDeviceKindResolver`(종류 매핑), `BluetoothDeviceEventReducer`(새 연결만 승격)를 그대로 재사용할 수 있다.
- App: ``BluetoothDeviceMonitor``가 IOKit 알림·baseline·슬립/웨이크 재구독을 담당한다. #7은 주기적 재조회(폴링)와 메뉴바 표시를 추가로 얹으면 된다.
- #7 범위: 메뉴바 배터리 % 표시, iPhone/Watch/AirPods 등 비-HID 기기 경로 조사, 배터리 변화 폴링 주기.

## 인용

- 로컬: `ioreg -r -c AppleDeviceManagementHIDEventService -l` 출력(위 표), macOS SDK `IOKit.framework`(`IOServiceAddMatchingNotification`, `IONotificationPortCreate`, `IORegistryEntryCreateCFProperties`).
- 관련 이슈: #20(블루투스 기기 연결 HUD), #7(블루투스 배터리 메뉴바 지표), #4(legacy HUD 기반).

## 비-HID 기기(iPhone·Apple Watch·AirPods) 배터리 조사 (#7)

조사일: 2026-12-04. 결론: **현재 macOS 26에서 공개 API로 비-HID 블루투스 기기의 배터리를 안정적으로 읽는 경로가 없다.** #7은 Apple HID(Magic) 기기 배터리를 메뉴바 지표로 구현하고, 비-HID 실제 구현은 후속 스파이크로 남긴다(이슈 범위: 조사만).

### 확인 결과

1. **공개 IOBluetooth 헤더에 배터리 API 없음**

   ```bash
   SDK=$(xcrun --show-sdk-path)
   grep -rn "Battery" "$SDK/System/Library/Frameworks/IOBluetooth.framework/Headers"
   # 출력 없음(exit 1)
   ```

   `IOBluetoothDevice`는 이름/주소/RSSI/서비스 등만 노출하고 배터리 프로퍼티가 없다.

2. **`system_profiler SPBluetoothDataType`의 Battery Level 필드 없음(연결 시에도)**

   ```bash
   system_profiler SPBluetoothDataType | grep -in battery
   # 출력 없음(exit 1)
   ```

   연결된 Magic Keyboard 2·Magic Mouse 출력에는 `Address`, `Vendor ID`, `Product ID`,
   `Firmware Version`, `Minor Type`, `Services`만 있고 **Battery Level 필드가 없다**.
   Not Connected 목록(iPhoneR, 알랭워치, QCY 이어폰 등)은 `Address`/`RSSI` 정도만 나온다.
   일부 macOS 버전/기기에서 `Battery Level`이 보인다는 보고가 있으나, 이 Mac(macOS 26)에서는
   연결 HID 기기에도 노출되지 않아 신뢰할 수 있는 경로로 쓰기 어렵다(버전 의존).

3. **레지스트리 경로는 Apple HID 전용**: ``AppleDeviceManagementHIDEventService``에는 Apple HID
   (Magic Keyboard/Mouse/Trackpad)만 나타났고 iPhone/Watch/AirPods는 없었다(위 표 참고).

4. **private 경로의 취약성**: bluetoothd·IOBluetooth 내부 배터리 필드, ControlCenter/SystemBanner
   내부 알림은 공개 API가 아니며 entitlement/서명·OS 업데이트에 취약하다. App Store/notarization
   배포와 장기 유지보수 리스크가 커서 v2에서는 채택하지 않는다.

5. **권한·갱신 주기**:
   - 공개 IOKit 경로: 추가 권한 불필요, 연결 시점 스냅샷 + 30초 폴링(#7 구현).
   - `system_profiler`: 추가 권한은 없지만 프로세스 실행 비용(수 초)과 알림 부재로 상시 갱신에 부적합.
   - private API/알림: 권한·entitlement 요구가 불투명하고 OS별로 깨지기 쉽다.

### 권장안

- Apple HID 기기: #20의 ``BluetoothDevicePropertyParser``/``BluetoothDeviceMonitor`` 경로 재사용
  (연결/해제 알림 + 30초 폴링). 배터리 읽기 실패·미연결 기기는 링을 제거하고 팝오버에 사유 표시.
- 비-HID 기기: 실제 구현은 후속(차기) 스파이크로 분리한다. 후보는 (a) macOS 버전별
  `system_profiler` Battery Level 필드 재확인, (b) Apple이 공개 API를 제공하는지 재조사,
  (c) private API 채택 시 배포·유지보수 비용 검토. 그때까지 팝오버에서 "지원하지 않는 기기"로 안내한다.
