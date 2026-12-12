import Foundation

/// Snapshot combining a `Medal` with the explorer's live unlock and progress state.
public struct MedalProgressItem: Sendable, Hashable, Identifiable {
    public var id: String { medal.id }
    public let medal: Medal
    public let isUnlocked: Bool
    public let progressFraction: Double
    public let earnedAt: Date?
    public let currentValueText: String

    public init(
        medal: Medal,
        isUnlocked: Bool,
        progressFraction: Double,
        earnedAt: Date?,
        currentValueText: String
    ) {
        self.medal = medal
        self.isUnlocked = isUnlocked
        self.progressFraction = progressFraction
        self.earnedAt = earnedAt
        self.currentValueText = currentValueText
    }
}

/// Pure evaluator responsible for issuing landmark certificates, checking medal conditions,
/// sorting achievements, and computing per-medal unlock progress.
public enum AchievementEvaluator {

    /// Checks whether `medal` is currently satisfied by `progress` against `landmarks`.
    public static func isSatisfied(
        _ medal: Medal,
        progress: ExplorerProgress,
        landmarks: [HistoricalLandmark]
    ) -> Bool {
        switch medal.condition {
        case .exploredAreaSquareMeters(let targetArea):
            return progress.exploredAreaSquareMeters >= targetArea
        case .totalDistanceMeters(let targetDistance):
            return progress.totalDistanceMeters >= targetDistance
        case .unlockedLandmarkCount(let targetCount):
            return progress.unlockedLandmarks.count >= targetCount
        case .unlockedLandmarks(let era, let grade, let region, let target):
            let counts = landmarkCounts(era: era, grade: grade, region: region, target: target, progress: progress, landmarks: landmarks)
            return counts.required > 0 && counts.unlocked >= counts.required
        case .singleSessionDistanceMeters(let targetDistance):
            return progress.currentSessionDistanceMeters >= targetDistance
        case .maxCellVisitCount(let targetVisits):
            return progress.maxVisitCount >= targetVisits
        case .revisitedCellCount(let minVisits, let targetCellCount):
            let matching = progress.exploredCells.values.filter { $0.visitCount >= minVisits }.count
            return matching >= targetCellCount
        case .visitedCountryCount(let targetCountries):
            return progress.visitedCountryCount >= targetCountries
        case .visitedCityCount(let targetCities):
            return progress.visitedCityCount >= targetCities
        case .taiwanCitiesCompleted(let targetCount):
            return progress.taiwanVisitedCityCount >= targetCount
        case .maxSingleCityVisitDays(let targetDays):
            return progress.maxSingleCityVisitDays >= targetDays
        case .heritageDayVisit(let month, let startDay, let endDay):
            let unlockedMatch = progress.unlockedLandmarks.values.contains {
                matchesDateWindow($0.unlockedAt, month: month, startDay: startDay, endDay: endDay)
            }
            if unlockedMatch { return true }
            return progress.landmarkLastVisitedAt.values.contains {
                matchesDateWindow($0, month: month, startDay: startDay, endDay: endDay)
            }
        }
    }

    /// 符合條件的古蹟中已解鎖幾座、需要幾座。目標超過現有數量時以現有數量為準。
    static func landmarkCounts(
        era: HistoricalEra?,
        grade: LandmarkGrade?,
        region: String?,
        target: Int?,
        progress: ExplorerProgress,
        landmarks: [HistoricalLandmark]
    ) -> (unlocked: Int, required: Int) {
        let matches: (HistoricalLandmark) -> Bool = {
            (era == nil || $0.era == era)
                && (grade == nil || $0.grade == grade)
                && (region.map($0.region.hasPrefix) ?? true)
        }
        // 每走一步都會判斷勳章：已解鎖的只有幾十筆，從那邊查；符合條件的總數則快取，不必每次掃描數千筆古蹟
        let index = LandmarkSpatialIndex.resolved(for: landmarks)
        let unlocked = progress.unlockedLandmarks.keys.reduce(0) { count, id in
            count + ((index.landmark(id: id).map(matches) ?? false) ? 1 : 0)
        }
        let key = "\(era?.rawValue ?? "")|\(grade?.rawValue ?? "")|\(region ?? "")|\(landmarks.count)|\(landmarks.first?.id ?? "")|\(landmarks.last?.id ?? "")"
        let total = matchingCountCache.value(for: key) { landmarks.filter(matches).count }
        return (unlocked, min(target ?? total, total))
    }

    // ponytail: 以 count + 首尾 id 當 key，同樣長度、同樣首尾但內容不同的清單會撞 key；目前只有內建目錄和測試用的小清單
    private static let matchingCountCache = CountCache()

    private final class CountCache: @unchecked Sendable {
        private let lock = NSLock()
        private var storage: [String: Int] = [:]

        func value(for key: String, compute: () -> Int) -> Int {
            lock.lock()
            defer { lock.unlock() }
            if let hit = storage[key] { return hit }
            let value = compute()
            storage[key] = value
            return value
        }
    }

    private static func matchesDateWindow(_ date: Date, month: Int, startDay: Int, endDay: Int) -> Bool {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        let comps = calendar.dateComponents([.month, .day], from: date)
        guard let m = comps.month, let d = comps.day else { return false }
        return m == month && (startDay...endDay).contains(d)
    }

    /// Computes normalized progress (`0.0...1.0`) toward unlocking `medal`.
    public static func progressFraction(
        for medal: Medal,
        progress: ExplorerProgress,
        landmarks: [HistoricalLandmark]
    ) -> Double {
        if progress.earnedMedals[medal.id] != nil {
            return 1.0
        }
        let raw: Double
        switch medal.condition {
        case .exploredAreaSquareMeters(let targetArea):
            raw = progress.exploredAreaSquareMeters / max(1.0, targetArea)
        case .totalDistanceMeters(let targetDistance):
            raw = progress.totalDistanceMeters / max(1.0, targetDistance)
        case .unlockedLandmarkCount(let targetCount):
            raw = Double(progress.unlockedLandmarks.count) / Double(max(1, targetCount))
        case .unlockedLandmarks(let era, let grade, let region, let target):
            let counts = landmarkCounts(era: era, grade: grade, region: region, target: target, progress: progress, landmarks: landmarks)
            guard counts.required > 0 else { return 0.0 }
            raw = Double(counts.unlocked) / Double(counts.required)
        case .singleSessionDistanceMeters(let targetDistance):
            raw = progress.currentSessionDistanceMeters / max(1.0, targetDistance)
        case .maxCellVisitCount(let targetVisits):
            raw = Double(progress.maxVisitCount) / Double(max(1, targetVisits))
        case .revisitedCellCount(let minVisits, let targetCellCount):
            let matching = progress.exploredCells.values.filter { $0.visitCount >= minVisits }.count
            raw = Double(matching) / Double(max(1, targetCellCount))
        case .visitedCountryCount(let targetCountries):
            raw = Double(progress.visitedCountryCount) / Double(max(1, targetCountries))
        case .visitedCityCount(let targetCities):
            raw = Double(progress.visitedCityCount) / Double(max(1, targetCities))
        case .taiwanCitiesCompleted(let targetCount):
            raw = Double(progress.taiwanVisitedCityCount) / Double(max(1, targetCount))
        case .maxSingleCityVisitDays(let targetDays):
            raw = Double(progress.maxSingleCityVisitDays) / Double(max(1, targetDays))
        case .heritageDayVisit:
            raw = isSatisfied(medal, progress: progress, landmarks: landmarks) ? 1.0 : 0.0
        }
        return min(1.0, max(0.0, raw))
    }

    /// Human-readable progress summary string (e.g., `"2 / 3 座"` or `"65%"`).
    public static func currentValueText(
        for medal: Medal,
        progress: ExplorerProgress,
        landmarks: [HistoricalLandmark]
    ) -> String {
        switch medal.condition {
        case .exploredAreaSquareMeters(let targetArea):
            let current = Int(progress.exploredAreaSquareMeters.rounded())
            let target = Int(targetArea.rounded())
            return "\(current) / \(target) m²"
        case .totalDistanceMeters(let targetDistance):
            return String(format: "%.2f / %.2f km", progress.totalDistanceMeters / 1_000.0, targetDistance / 1_000.0)
        case .unlockedLandmarkCount(let targetCount):
            return "\(min(progress.unlockedLandmarks.count, targetCount)) / \(targetCount) 座"
        case .unlockedLandmarks(let era, let grade, let region, let target):
            let counts = landmarkCounts(era: era, grade: grade, region: region, target: target, progress: progress, landmarks: landmarks)
            return "\(min(counts.unlocked, counts.required)) / \(counts.required) 座"
        case .singleSessionDistanceMeters(let targetDistance):
            return String(format: "%.2f / %.2f km", progress.currentSessionDistanceMeters / 1_000.0, targetDistance / 1_000.0)
        case .maxCellVisitCount(let targetVisits):
            return "\(min(progress.maxVisitCount, targetVisits)) / \(targetVisits) 次"
        case .revisitedCellCount(let minVisits, let targetCellCount):
            let matching = progress.exploredCells.values.filter { $0.visitCount >= minVisits }.count
            return "\(min(matching, targetCellCount)) / \(targetCellCount) 格"
        case .visitedCountryCount(let targetCountries):
            return "\(min(progress.visitedCountryCount, targetCountries)) / \(targetCountries) 國"
        case .visitedCityCount(let targetCities):
            return "\(min(progress.visitedCityCount, targetCities)) / \(targetCities) 城"
        case .taiwanCitiesCompleted(let targetCount):
            return "\(min(progress.taiwanVisitedCityCount, targetCount)) / \(targetCount) 縣市"
        case .maxSingleCityVisitDays(let targetDays):
            return "\(min(progress.maxSingleCityVisitDays, targetDays)) / \(targetDays) 天"
        case .heritageDayVisit(let month, let startDay, let endDay):
            let unlocked = progress.earnedMedals[medal.id] != nil
            return unlocked ? "已完成 \(month)/\(startDay)–\(month)/\(endDay) 古蹟日踏查" : "限期 \(month)/\(startDay)–\(month)/\(endDay)"
        }
    }

    /// Builds `MedalProgressItem` entries sorted according to `option`.
    public static func sortedMedalItems(
        _ medals: [Medal] = MedalCatalog.all,
        by option: MedalSortOption,
        progress: ExplorerProgress,
        landmarks: [HistoricalLandmark] = LandmarkCatalog.all
    ) -> [MedalProgressItem] {
        let items = medals.map { medal -> MedalProgressItem in
            let earned = progress.earnedMedals[medal.id]
            let fraction = progressFraction(for: medal, progress: progress, landmarks: landmarks)
            let valueText = currentValueText(for: medal, progress: progress, landmarks: landmarks)
            return MedalProgressItem(
                medal: medal,
                isUnlocked: earned != nil,
                progressFraction: fraction,
                earnedAt: earned?.earnedAt,
                currentValueText: valueText
            )
        }

        return items.sorted { lhs, rhs in
            switch option {
            case .completionDescending:
                if abs(lhs.progressFraction - rhs.progressFraction) > 0.0001 {
                    return lhs.progressFraction > rhs.progressFraction
                }
                if lhs.isUnlocked != rhs.isUnlocked {
                    return lhs.isUnlocked
                }
                return lhs.medal.tier.rank < rhs.medal.tier.rank
            case .unlockedFirst:
                if lhs.isUnlocked != rhs.isUnlocked {
                    return lhs.isUnlocked
                }
                if abs(lhs.progressFraction - rhs.progressFraction) > 0.0001 {
                    return lhs.progressFraction > rhs.progressFraction
                }
                return lhs.medal.tier.rank > rhs.medal.tier.rank
            case .tierDescending:
                if lhs.medal.tier.rank != rhs.medal.tier.rank {
                    return lhs.medal.tier.rank > rhs.medal.tier.rank
                }
                if lhs.isUnlocked != rhs.isUnlocked {
                    return lhs.isUnlocked
                }
                return lhs.progressFraction > rhs.progressFraction
            case .category:
                if lhs.medal.category.sortRank != rhs.medal.category.sortRank {
                    return lhs.medal.category.sortRank < rhs.medal.category.sortRank
                }
                return lhs.medal.tier.rank < rhs.medal.tier.rank
            }
        }
    }

    /// Convenience wrapper returning sorted `Medal`s.
    public static func sortedMedals(
        _ medals: [Medal] = MedalCatalog.all,
        by option: MedalSortOption,
        progress: ExplorerProgress,
        landmarks: [HistoricalLandmark] = LandmarkCatalog.all
    ) -> [Medal] {
        sortedMedalItems(medals, by: option, progress: progress, landmarks: landmarks).map(\.medal)
    }

    /// Returns the top `limit` locked medals closest to completion for the main HUD progress bar.
    public static func topUpcomingMedals(
        from medals: [Medal] = MedalCatalog.all,
        progress: ExplorerProgress,
        landmarks: [HistoricalLandmark] = LandmarkCatalog.all,
        limit: Int = 2
    ) -> [MedalProgressItem] {
        guard limit > 0 else { return [] }
        let locked = sortedMedalItems(medals, by: .completionDescending, progress: progress, landmarks: landmarks)
            .filter { !$0.isUnlocked }
        return Array(locked.prefix(limit))
    }

    /// Issues an archival certificate for discovering `landmark`, mutating `progress` sequence counter.
    public static func issueLandmarkCertificate(
        for landmark: HistoricalLandmark,
        into progress: inout ExplorerProgress,
        at coordinate: GeoCoordinate,
        timestamp: Date
    ) -> Certificate {
        let serial = Certificate.makeSerialNumber(sequence: progress.nextCertificateSequence, date: timestamp)
        progress.nextCertificateSequence += 1

        let sealStyle: SealStyle
        switch landmark.era {
        case .prehistoricAndAncient, .worldWonders:
            sealStyle = .imperialGold
        case .dutchAndSpanish:
            sealStyle = .bronzeCompass
        case .mingQing:
            sealStyle = .cinnabarClassic
        case .japaneseEra, .modernHeritage:
            sealStyle = .verdantHeritage
        }

        let certificate = Certificate(
            certificateNumber: serial,
            kind: .landmarkDiscovery,
            explorerName: progress.explorerName,
            title: landmark.certificateTitle,
            subjectName: landmark.name,
            landmarkID: landmark.id,
            medalID: nil,
            issuedAt: timestamp,
            coordinate: coordinate,
            historicalCommentary: "\(landmark.yearBuilt)．\(landmark.summary)",
            sealStyle: sealStyle,
            sealGrade: landmark.sealGrade
        )
        progress.certificates.append(certificate)
        return certificate
    }

    /// Evaluates all unearned medals against `progress` and records newly earned medals + certificates.
    public static func evaluateMedals(
        into progress: inout ExplorerProgress,
        landmarks: [HistoricalLandmark],
        medals: [Medal],
        triggerCoordinate: GeoCoordinate,
        timestamp: Date
    ) -> (medals: [Medal], certificates: [Certificate]) {
        var newlyEarned: [Medal] = []
        var issuedCertificates: [Certificate] = []

        for medal in medals {
            guard progress.earnedMedals[medal.id] == nil else { continue }
            guard isSatisfied(medal, progress: progress, landmarks: landmarks) else { continue }

            progress.earnedMedals[medal.id] = EarnedMedalRecord(medalID: medal.id, earnedAt: timestamp)
            newlyEarned.append(medal)

            let serial = Certificate.makeSerialNumber(sequence: progress.nextCertificateSequence, date: timestamp)
            progress.nextCertificateSequence += 1

            let sealStyle: SealStyle
            switch medal.tier {
            case .bronze: sealStyle = .bronzeCompass
            case .silver: sealStyle = .verdantHeritage
            case .gold: sealStyle = .cinnabarClassic
            case .legendary: sealStyle = .imperialGold
            }

            let certificate = Certificate(
                certificateNumber: serial,
                kind: .medalHonor,
                explorerName: progress.explorerName,
                title: medal.issuedCertificateTitle,
                subjectName: "\(medal.tier.displayName)獎章：\(medal.title)",
                landmarkID: nil,
                medalID: medal.id,
                issuedAt: timestamp,
                coordinate: triggerCoordinate,
                historicalCommentary: medal.description,
                sealStyle: sealStyle,
                sealGrade: .passportStamp
            )
            progress.certificates.append(certificate)
            issuedCertificates.append(certificate)
        }

        return (newlyEarned, issuedCertificates)
    }
}
