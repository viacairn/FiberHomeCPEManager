import Foundation

/// General categories available when a user chooses a device's icon manually.
public enum DeviceGlyph: String, CaseIterable, Codable, Sendable {
    case vacuum, camera, airConditioner, airPurifier, washer, dryer, refrigerator
    case microwave, dishwasher, waterHeater, hood, router, tv, speaker, gamepad
    case laptop, desktop, phone, androidPhone, watch

    public var title: String {
        switch self {
        case .vacuum: L10n.t("扫地机器人", "Robot Vacuum")
        case .camera: L10n.t("摄像头", "Camera")
        case .airConditioner: L10n.t("空调", "Air Conditioner")
        case .airPurifier: L10n.t("空气净化器", "Air Purifier")
        case .washer: L10n.t("洗衣机", "Washer")
        case .dryer: L10n.t("烘干机", "Dryer")
        case .refrigerator: L10n.t("冰箱", "Refrigerator")
        case .microwave: L10n.t("微波炉", "Microwave")
        case .dishwasher: L10n.t("洗碗机", "Dishwasher")
        case .waterHeater: L10n.t("燃气热水器", "Water Heater")
        case .hood: L10n.t("油烟机", "Range Hood")
        case .router: L10n.t("路由器", "Router")
        case .tv: L10n.t("电视", "TV")
        case .speaker: L10n.t("音箱", "Speaker")
        case .gamepad: L10n.t("游戏机", "Game Console")
        case .laptop: L10n.t("笔记本电脑", "Laptop")
        case .desktop: L10n.t("台式电脑", "Desktop")
        case .phone: L10n.t("手机", "Phone")
        case .androidPhone: L10n.t("安卓手机", "Android Phone")
        case .watch: L10n.t("手表", "Watch")
        }
    }

    public var symbol: String {
        switch self {
        case .vacuum: "fan.floor"
        case .camera: "web.camera"
        case .airConditioner: "air.conditioner.horizontal"
        case .airPurifier: "air.purifier"
        case .washer: "washer"
        case .dryer: "dryer"
        case .refrigerator: "refrigerator"
        case .microwave: "microwave"
        case .dishwasher: "dishwasher"
        case .waterHeater: "flame"
        case .hood: "wind"
        case .router: "wifi.router"
        case .tv: "tv"
        case .speaker: "hifispeaker"
        case .gamepad: "gamecontroller"
        case .laptop: "laptopcomputer"
        case .desktop: "desktopcomputer"
        case .phone: "iphone"
        case .androidPhone: "smartphone"
        case .watch: "applewatch"
        }
    }
}

/// User-selected device icons, keyed by a normalized MAC or the device identifier.
@MainActor
public struct DeviceGlyphStore {
    private let storageKey = "deviceGlyphOverrides"
    private let defaults: UserDefaults

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    public static func identity(of device: ConnectedDevice) -> String {
        if let rawMAC = device.mac {
            let mac = rawMAC.trimmingCharacters(in: .whitespacesAndNewlines)
            if !mac.isEmpty { return mac.uppercased().replacingOccurrences(of: "-", with: ":") }
        }
        return device.id
    }

    public func all() -> [String: DeviceGlyph] {
        guard let data = defaults.data(forKey: storageKey),
              let entries = try? JSONDecoder().decode([String: DeviceGlyph].self, from: data)
        else { return [:] }
        return entries
    }

    public func glyph(for device: ConnectedDevice) -> DeviceGlyph? {
        glyph(for: device, in: all())
    }

    public func glyph(for device: ConnectedDevice, in entries: [String: DeviceGlyph]) -> DeviceGlyph? {
        entries[Self.identity(of: device)]
    }

    public func assign(_ glyph: DeviceGlyph?, to device: ConnectedDevice) {
        var entries = all()
        entries[Self.identity(of: device)] = glyph
        guard let data = try? JSONEncoder().encode(entries) else { return }
        defaults.set(data, forKey: storageKey)
    }
}
