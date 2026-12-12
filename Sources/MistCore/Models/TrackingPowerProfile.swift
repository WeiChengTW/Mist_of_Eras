import Foundation

/// Power consumption and GPS sampling precision presets shared between core engine and map/location services.
public enum TrackingPowerProfile: String, Sendable, Codable, Hashable, CaseIterable, Identifiable {
    case highAccuracy
    case balanced
    case batterySaver

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .highAccuracy: return "精準跑步"
        case .balanced: return "日常平衡"
        case .batterySaver: return "長途省電"
        }
    }

    public func displayName(for lang: AppLanguage) -> String {
        L10n.tr(displayName, lang: lang)
    }

    public var subtitle: String {
        switch self {
        case .highAccuracy: return "高頻定位・適合慢跑與密集街巷探索"
        case .balanced: return "兼顧路徑精準與日常電量表現"
        case .batterySaver: return "拉大採樣間距並自動插值補點，延長續航"
        }
    }

    public func subtitle(for lang: AppLanguage) -> String {
        L10n.tr(subtitle, lang: lang)
    }

    public var batteryHint: String {
        switch self {
        case .highAccuracy: return "電量消耗：高（每 5m 採樣）"
        case .balanced: return "電量消耗：中（每 15m 採樣）"
        case .batterySaver: return "電量消耗：低（每 40m 採樣・自動補點）"
        }
    }

    public func batteryHint(for lang: AppLanguage) -> String {
        L10n.tr(batteryHint, lang: lang)
    }

    /// Suggested `CLLocationManager.distanceFilter` in meters.
    public var distanceFilterMeters: Double {
        switch self {
        case .highAccuracy: return 5.0
        case .balanced: return 15.0
        case .batterySaver: return 40.0
        }
    }

    /// Target horizontal accuracy in meters (`5.0` ~ best, `10.0` ~ 10m, `50.0` ~ 100m).
    public var desiredAccuracyMeters: Double {
        switch self {
        case .highAccuracy: return 5.0
        case .balanced: return 10.0
        case .batterySaver: return 50.0
        }
    }

    /// Maximum horizontal accuracy threshold above which noisy GPS readings are discarded.
    public var maxAcceptableHorizontalAccuracyMeters: Double {
        switch self {
        case .highAccuracy: return 35.0
        case .balanced: return 65.0
        case .batterySaver: return 120.0
        }
    }

    /// Recommended interpolation step distance so battery-saver sampling still clears continuous paths.
    public var interpolationStepMeters: Double {
        switch self {
        case .highAccuracy: return 10.0
        case .balanced: return 12.0
        case .batterySaver: return 15.0
        }
    }

    /// Whether OS automatic pause optimization is recommended for this profile.
    public var pausesLocationUpdatesAutomatically: Bool {
        switch self {
        case .highAccuracy: return false
        case .balanced, .batterySaver: return true
        }
    }

    public var symbolName: String {
        switch self {
        case .highAccuracy: return "figure.run.circle.fill"
        case .balanced: return "location.circle.fill"
        case .batterySaver: return "battery.100.bolt"
        }
    }
}
