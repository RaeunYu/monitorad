import Foundation

/// 블루투스 입력 기기 종류. Apple HID(Magic) 기기를 우선 식별한다.
public enum BluetoothDeviceKind: String, Equatable, CaseIterable {
    case keyboard
    case mouse
    case trackpad
    case other

    /// HUD에 그릴 SF Symbol 이름. Apple 시스템 알림 자산은 사용하지 않는다.
    public var symbolName: String {
        switch self {
        case .keyboard:
            return "keyboard"
        case .mouse:
            return "computermouse"
        case .trackpad:
            // macOS 26에서 "trackpad" SF Symbol이 없어 손가락+사각형 심볼을 쓴다.
            return "rectangle.and.hand.point.up.left"
        case .other:
            return "dot.radiowaves.left.and.right"
        }
    }
}

/// IOKit 레지스트리(`AppleDeviceManagementHIDEventService`)에서 읽은 블루투스 기기 스냅샷.
public struct BluetoothDeviceInfo: Equatable, Identifiable {
    /// 안정 식별자. DeviceAddress(예: `04-69-f8-d4-2e-8a`)를 쓴다.
    public let id: String
    /// IOKit `Product` 값 그대로(없으면 로컬라이즈된 대체 이름).
    public let name: String
    public let kind: BluetoothDeviceKind
    /// 배터리 잔량 0...100. 읽을 수 없으면 nil(표시 생략).
    public let batteryPercent: Int?
    public let isConnected: Bool

    public init(
        id: String,
        name: String,
        kind: BluetoothDeviceKind,
        batteryPercent: Int?,
        isConnected: Bool
    ) {
        self.id = id
        self.name = name
        self.kind = kind
        self.batteryPercent = batteryPercent.map { min(max($0, 0), 100) }
        self.isConnected = isConnected
    }

    /// HUD 16블록 미터에 쓸 값(0...1). 배터리 %가 없으면 nil.
    public var batteryValue: Double? {
        batteryPercent.map { min(max(Double($0) / 100.0, 0), 1) }
    }
}

/// ProductID/VendorID를 우선하고 실패하면 이름 키워드로 기기 종류를 판별한다.
public enum BluetoothDeviceKindResolver {
    /// Apple VendorID(0x004C).
    public static let appleVendorID = 0x004C
    /// Magic Keyboard 계열 ProductID(0x0267).
    public static let magicKeyboardProductID = 0x0267
    /// Magic Trackpad 계열 ProductID(0x0265).
    public static let magicTrackpadProductID = 0x0265
    /// Magic Mouse 계열 ProductID(0x0269).
    public static let magicMouseProductID = 0x0269

    /// - Parameters:
    ///   - vendorID: IOKit `VendorID`(없으면 nil).
    ///   - productID: IOKit `ProductID`(없으면 nil).
    ///   - name: IOKit `Product`(이름 fallback에 쓴다).
    public static func resolve(vendorID: Int?, productID: Int?, name: String) -> BluetoothDeviceKind {
        if vendorID == appleVendorID, let productID {
            switch productID {
            case magicKeyboardProductID:
                return .keyboard
            case magicTrackpadProductID:
                return .trackpad
            case magicMouseProductID:
                return .mouse
            default:
                break
            }
        }

        // VendorID/ProductID가 없거나 Apple 목록에 없는 경우 이름 키워드로 폴백한다.
        let normalized = name.lowercased()
        if normalized.contains("trackpad") || normalized.contains("트랙패드") {
            return .trackpad
        }
        if normalized.contains("keyboard") || normalized.contains("키보드") {
            return .keyboard
        }
        if normalized.contains("mouse") || normalized.contains("마우스") {
            return .mouse
        }
        return .other
    }
}

/// IOKit 속성 딕셔너리에서 블루투스 기기 정보를 파싱하는 순수 함수 모음.
public enum BluetoothDevicePropertyParser {
    /// IOKit 클래스 이름.
    public static let deviceManagementHIDEventServiceClass = "AppleDeviceManagementHIDEventService"

    /// 블루투스 + 배터리 기기만 HUD 대상으로 삼는다(내장 SPI 키보드/트랙패드 제외).
    public static func info(from properties: [String: Any]) -> BluetoothDeviceInfo? {
        guard string(properties["Transport"]) == "Bluetooth" else { return nil }
        guard bool(properties["HasBattery"]) == true else { return nil }

        let productName = (string(properties["Product"]) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let name = productName.isEmpty
            ? LocalizedStrings.localized("bluetooth.device.fallbackName", fallback: "블루투스 기기")
            : productName

        let vendorID = int(properties["VendorID"])
        let productID = int(properties["ProductID"])
        let kind = BluetoothDeviceKindResolver.resolve(vendorID: vendorID, productID: productID, name: name)

        let batteryPercent = int(properties["BatteryPercent"])

        let deviceAddress = string(properties["DeviceAddress"])
        let id = deviceAddress ?? "\(vendorID ?? 0)-\(productID ?? 0)-\(name)"

        return BluetoothDeviceInfo(
            id: id,
            name: name,
            kind: kind,
            batteryPercent: batteryPercent,
            isConnected: true
        )
    }

    /// 여러 서비스 속성에서 HUD 대상 기기만 골라낸다.
    public static func infos(from propertiesList: [[String: Any]]) -> [BluetoothDeviceInfo] {
        propertiesList.compactMap(info(from:))
    }

    // MARK: - CFType 값 변환

    static func string(_ value: Any?) -> String? {
        switch value {
        case let string as String:
            return string
        case let number as NSNumber:
            return number.stringValue
        default:
            return nil
        }
    }

    static func int(_ value: Any?) -> Int? {
        switch value {
        case let number as NSNumber:
            return number.intValue
        case let string as String:
            return Int(string)
        default:
            return nil
        }
    }

    static func bool(_ value: Any?) -> Bool? {
        switch value {
        case let bool as Bool:
            return bool
        case let number as NSNumber:
            return number.boolValue
        case let string as String:
            switch string.lowercased() {
            case "yes", "true", "1":
                return true
            case "no", "false", "0":
                return false
            default:
                return nil
            }
        default:
            return nil
        }
    }
}
