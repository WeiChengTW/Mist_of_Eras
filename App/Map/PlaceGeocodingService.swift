import Combine
import CoreLocation
import Foundation
import MistCore

/// Rate-limited, offline-resilient city reverse geocoding queue with Taiwan 22-county normalization
/// and user privacy opt-out.
///
/// Enforces at most 1 Apple `CLGeocoder` request per `minIntervalSeconds` (default 60s),
/// preserves unresolved coarse tiles across restarts, and never blocks offline country tracking.
@MainActor
public final class PlaceGeocodingService: ObservableObject {

    public static let defaultMinIntervalSeconds: TimeInterval = 60.0
    private static let enabledPreferenceKey = "MistOfEras.isCityGeocodingEnabled"
    private static let pendingQueueStorageKey = "MistOfEras.pendingGeocodeQueue"

    public struct PendingGeocodeItem: Codable, Hashable, Sendable {
        public let tileKey: String
        public let coordinate: GeoCoordinate
        public let enqueuedAt: Date

        public init(tileKey: String, coordinate: GeoCoordinate, enqueuedAt: Date = Date()) {
            self.tileKey = tileKey
            self.coordinate = coordinate
            self.enqueuedAt = enqueuedAt
        }
    }

    // MARK: - Published State

    /// Privacy toggle: when `false`, coordinates are never sent to Apple's online geocoder.
    @Published public var isCityGeocodingEnabled: Bool {
        didSet {
            userDefaults.set(isCityGeocodingEnabled, forKey: Self.enabledPreferenceKey)
            if isCityGeocodingEnabled {
                scheduleNextIfNeeded()
            } else {
                cancelScheduledTask()
            }
        }
    }

    @Published public private(set) var pendingCount: Int = 0
    @Published public private(set) var isGeocodingInFlight: Bool = false
    @Published public private(set) var lastResolvedCityName: String?
    @Published public private(set) var lastErrorMessage: String?

    // MARK: - Callback

    /// Invoked on `@MainActor` when a tile resolves: `(tileKey, countryCode, adminArea, city, coordinate)`.
    public var onResolvedPlace: ((String, String, String?, String, GeoCoordinate) -> Void)?

    // MARK: - Configuration & Internal Queue

    public let minIntervalSeconds: TimeInterval

    private let userDefaults: UserDefaults
    private let locale = Locale(identifier: "zh-Hant")
    private var queue: [PendingGeocodeItem] = []
    private var queuedKeys: Set<String> = []
    private var lastRequestDate: Date?
    private nonisolated(unsafe) var scheduledTask: Task<Void, Never>?

    // MARK: - Initialization

    public init(
        minIntervalSeconds: TimeInterval = PlaceGeocodingService.defaultMinIntervalSeconds,
        userDefaults: UserDefaults = .standard
    ) {
        self.minIntervalSeconds = max(1.0, minIntervalSeconds)
        self.userDefaults = userDefaults

        if userDefaults.object(forKey: Self.enabledPreferenceKey) != nil {
            self.isCityGeocodingEnabled = userDefaults.bool(forKey: Self.enabledPreferenceKey)
        } else {
            self.isCityGeocodingEnabled = true
        }

        restoreQueueFromDisk()
    }

    deinit {
        scheduledTask?.cancel()
    }

    // MARK: - Queue Management

    /// Enqueues a single unresolved coarse tile if not already queued.
    public func enqueueTile(key: String, coordinate: GeoCoordinate) {
        guard !queuedKeys.contains(key) else { return }
        queuedKeys.insert(key)
        queue.append(PendingGeocodeItem(tileKey: key, coordinate: coordinate))
        pendingCount = queue.count
        persistQueueToDisk()
        scheduleNextIfNeeded()
    }

    /// Synchronizes unresolved tiles (e.g. from `ExplorerProgress.pendingGeocodeTiles`) into the queue.
    public func enqueuePendingTiles(_ tiles: [String: GeoCoordinate]) {
        guard !tiles.isEmpty else { return }
        var addedAny = false
        for (key, coord) in tiles.sorted(by: { $0.key < $1.key }) where !queuedKeys.contains(key) {
            queuedKeys.insert(key)
            queue.append(PendingGeocodeItem(tileKey: key, coordinate: coord))
            addedAny = true
        }
        if addedAny {
            pendingCount = queue.count
            persistQueueToDisk()
            scheduleNextIfNeeded()
        }
    }

    /// Removes a tile key from the pending queue (e.g. if resolved externally or cleared).
    public func markTileResolved(_ tileKey: String) {
        guard queuedKeys.remove(tileKey) != nil else { return }
        queue.removeAll { $0.tileKey == tileKey }
        pendingCount = queue.count
        persistQueueToDisk()
    }

    /// Clears all pending items from memory and persisted storage.
    public func clearPendingQueue() {
        cancelScheduledTask()
        queue.removeAll()
        queuedKeys.removeAll()
        pendingCount = 0
        lastErrorMessage = nil
        persistQueueToDisk()
    }

    // MARK: - Scheduling & Rate Limiting

    private func scheduleNextIfNeeded() {
        guard isCityGeocodingEnabled, !queue.isEmpty, scheduledTask == nil, !isGeocodingInFlight else {
            return
        }

        let delaySeconds: TimeInterval
        if let lastRequestDate {
            let elapsed = Date().timeIntervalSince(lastRequestDate)
            delaySeconds = max(0, minIntervalSeconds - elapsed)
        } else {
            delaySeconds = 0.5
        }

        scheduledTask = Task { @MainActor [weak self] in
            if delaySeconds > 0 {
                try? await Task.sleep(for: .seconds(delaySeconds))
            }
            guard let self, !Task.isCancelled else { return }
            self.scheduledTask = nil
            await self.processNextItem()
        }
    }

    private func cancelScheduledTask() {
        scheduledTask?.cancel()
        scheduledTask = nil
    }

    private func processNextItem() async {
        guard isCityGeocodingEnabled, !isGeocodingInFlight, let item = queue.first else {
            return
        }

        isGeocodingInFlight = true
        lastRequestDate = Date()
        defer {
            isGeocodingInFlight = false
            scheduleNextIfNeeded()
        }

        let location = CLLocation(
            latitude: item.coordinate.latitude,
            longitude: item.coordinate.longitude
        )

        do {
            let resolved = try await reverseGeocode(location: location)
            // Dequeue only on completion (even if ocean/nil placemark, avoid infinite retry on non-land).
            removeFirstMatching(item.tileKey)
            if let resolved {
                lastErrorMessage = nil
                lastResolvedCityName = resolved.city
                onResolvedPlace?(
                    item.tileKey,
                    resolved.countryCode,
                    resolved.adminArea,
                    resolved.city,
                    item.coordinate
                )
            }
        } catch {
            // Preserve item for retry after cooldown on network or transient geocoder errors.
            lastErrorMessage = error.localizedDescription
            if queue.count > 1, let failed = queue.first, failed.tileKey == item.tileKey {
                queue.removeFirst()
                queue.append(failed)
                persistQueueToDisk()
            }
        }
    }

    private func removeFirstMatching(_ tileKey: String) {
        queuedKeys.remove(tileKey)
        queue.removeAll { $0.tileKey == tileKey }
        pendingCount = queue.count
        persistQueueToDisk()
    }

    // MARK: - CLGeocoder Execution & Extraction

    private struct ResolvedPlace {
        let countryCode: String
        let adminArea: String?
        let city: String
    }

    private func reverseGeocode(location: CLLocation) async throws -> ResolvedPlace? {
        let geocoder = CLGeocoder()
        let placemarks = try await geocoder.reverseGeocodeLocation(location, preferredLocale: locale)
        guard let placemark = placemarks.first else { return nil }

        let countryCode = (placemark.isoCountryCode ?? "").uppercased()
        guard !countryCode.isEmpty else { return nil }

        let rawLocality = placemark.locality?.trimmingCharacters(in: .whitespacesAndNewlines)
        let rawSubAdmin = placemark.subAdministrativeArea?.trimmingCharacters(in: .whitespacesAndNewlines)
        let rawAdmin = placemark.administrativeArea?.trimmingCharacters(in: .whitespacesAndNewlines)

        let extracted = Self.extractCityAndAdmin(
            countryCode: countryCode,
            locality: rawLocality,
            subAdministrativeArea: rawSubAdmin,
            administrativeArea: rawAdmin
        )
        guard let city = extracted.city, !city.isEmpty else {
            return nil
        }

        return ResolvedPlace(
            countryCode: countryCode,
            adminArea: extracted.adminArea,
            city: city
        )
    }

    /// Extracts canonical city and admin area names, normalizing Taiwan's 22 counties/cities
    /// and standardizing Simplified/variant「台」to Traditional「臺」.
    public static func extractCityAndAdmin(
        countryCode: String,
        locality: String?,
        subAdministrativeArea: String?,
        administrativeArea: String?
    ) -> (city: String?, adminArea: String?) {
        let cleanLocality = nonEmpty(locality)
        let cleanSubAdmin = nonEmpty(subAdministrativeArea)
        let cleanAdmin = nonEmpty(administrativeArea)

        if countryCode.uppercased() == "TW" {
            let candidates = [cleanLocality, cleanSubAdmin, cleanAdmin].compactMap { $0 }
            // Check canonical 22 Taiwan city/county match first (avoids picking district names like "中正區").
            for candidate in candidates {
                if let canonical = canonicalTaiwanCityOrCounty(from: candidate) {
                    return (city: canonical, adminArea: canonical)
                }
            }
            let fallback = cleanLocality ?? cleanSubAdmin ?? cleanAdmin
            let normalized = fallback.map(normalizeTraditionalTaiwanCharacters)
            return (city: normalized, adminArea: cleanAdmin.map(normalizeTraditionalTaiwanCharacters))
        }

        let city = cleanLocality ?? cleanSubAdmin ?? cleanAdmin
        return (city: city, adminArea: cleanAdmin)
    }

    private static func nonEmpty(_ value: String?) -> String? {
        guard let trimmed = value?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty else {
            return nil
        }
        return trimmed
    }

    /// Normalizes Taiwan's 22 counties/cities across `台`/`臺`, legacy county names, and English names.
    public static func canonicalTaiwanCityOrCounty(from raw: String) -> String? {
        let normalized = normalizeTraditionalTaiwanCharacters(raw)
        let lower = normalized.lowercased()

        let mappings: [(tokens: [String], canonical: String)] = [
            (["新北市", "臺北縣", "new taipei"], "新北市"),
            (["臺北市", "台北市", "台北", "taipei city", "taipei"], "臺北市"),
            (["桃園市", "桃園縣", "桃園", "taoyuan"], "桃園市"),
            (["臺中市", "台中市", "臺中縣", "台中", "taichung"], "臺中市"),
            (["臺南市", "台南市", "臺南縣", "台南", "tainan"], "臺南市"),
            (["高雄市", "高雄縣", "高雄", "kaohsiung"], "高雄市"),
            (["基隆市", "基隆", "keelung"], "基隆市"),
            (["新竹市", "hsinchu city"], "新竹市"),
            (["新竹縣", "hsinchu county", "新竹", "hsinchu"], "新竹縣"),
            (["苗栗縣", "苗栗", "miaoli"], "苗栗縣"),
            (["彰化縣", "彰化", "changhua"], "彰化縣"),
            (["南投縣", "南投", "nantou"], "南投縣"),
            (["雲林縣", "雲林", "yunlin"], "雲林縣"),
            (["嘉義市", "chiayi city"], "嘉義市"),
            (["嘉義縣", "chiayi county", "嘉義", "chiayi"], "嘉義縣"),
            (["屏東縣", "屏東", "pingtung"], "屏東縣"),
            (["宜蘭縣", "宜蘭", "yilan"], "宜蘭縣"),
            (["花蓮縣", "花蓮", "hualien"], "花蓮縣"),
            (["臺東縣", "台東縣", "臺東", "台東", "taitung"], "臺東縣"),
            (["澎湖縣", "澎湖", "penghu"], "澎湖縣"),
            (["金門縣", "金門", "kinmen"], "金門縣"),
            (["連江縣", "馬祖", "lienchiang", "matsu"], "連江縣")
        ]

        // Prefer exact canonical match first.
        for entry in mappings where entry.canonical == normalized {
            return entry.canonical
        }
        // Check exact or substring matches (specific city/county before generic).
        for entry in mappings {
            for token in entry.tokens {
                if lower == token.lowercased() || lower.contains(token.lowercased()) {
                    return entry.canonical
                }
            }
        }
        return nil
    }

    private static func normalizeTraditionalTaiwanCharacters(_ text: String) -> String {
        text
            .replacingOccurrences(of: "台", with: "臺")
            .replacingOccurrences(of: "县", with: "縣")
            .replacingOccurrences(of: "湾", with: "灣")
            .replacingOccurrences(of: "东", with: "東")
            .replacingOccurrences(of: "门", with: "門")
            .replacingOccurrences(of: "连", with: "連")
            .replacingOccurrences(of: "兰", with: "蘭")
            .replacingOccurrences(of: "莲", with: "蓮")
    }

    // MARK: - Persistence

    private func persistQueueToDisk() {
        if queue.isEmpty {
            userDefaults.removeObject(forKey: Self.pendingQueueStorageKey)
            return
        }
        if let data = try? JSONEncoder().encode(queue) {
            userDefaults.set(data, forKey: Self.pendingQueueStorageKey)
        }
    }

    private func restoreQueueFromDisk() {
        guard let data = userDefaults.data(forKey: Self.pendingQueueStorageKey),
              let saved = try? JSONDecoder().decode([PendingGeocodeItem].self, from: data) else {
            return
        }
        for item in saved where !queuedKeys.contains(item.tileKey) {
            queuedKeys.insert(item.tileKey)
            queue.append(item)
        }
        pendingCount = queue.count
        scheduleNextIfNeeded()
    }
}
