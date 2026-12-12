import Foundation

/// Restore strategy when loading a local backup archive into `FogOfWarEngine`.
public enum BackupRestoreMode: String, Sendable, Codable, Hashable, CaseIterable {
    /// Completely replaces the current explorer progress with the backup contents.
    case overwrite
    /// Safely merges cells (preserving highest visit counts), landmarks, medals, certificates, and wishlist.
    case mergeSafely

    public var displayName: String {
        switch self {
        case .overwrite: return "覆蓋還原"
        case .mergeSafely: return "安全合併還原"
        }
    }
}

/// Summary metadata embedded in a backup archive for quick preview and integrity verification.
public struct BackupSummary: Sendable, Codable, Hashable {
    public let explorerName: String
    public let exploredCellCount: Int
    public let exploredAreaSquareMeters: Double
    public let totalDistanceMeters: Double
    public let unlockedLandmarkCount: Int
    public let earnedMedalCount: Int
    public let certificateCount: Int
    public let wishlistCount: Int
    public let noteCount: Int
    public let journeyCount: Int
    public let checksum: String

    public init(progress: ExplorerProgress, journeys: [JourneyRecord]? = nil) {
        self.explorerName = progress.explorerName
        self.exploredCellCount = progress.exploredCellCount
        self.exploredAreaSquareMeters = progress.exploredAreaSquareMeters
        self.totalDistanceMeters = progress.totalDistanceMeters
        self.unlockedLandmarkCount = progress.unlockedLandmarks.count
        self.earnedMedalCount = progress.earnedMedals.count
        self.certificateCount = progress.certificates.count
        self.wishlistCount = progress.wishlistLandmarkIDs.count
        self.noteCount = progress.landmarkNotes.count
        self.journeyCount = journeys?.count ?? 0
        self.checksum = Self.computeChecksum(for: progress, journeys: journeys)
    }

    private enum CodingKeys: String, CodingKey {
        case explorerName
        case exploredCellCount
        case exploredAreaSquareMeters
        case totalDistanceMeters
        case unlockedLandmarkCount
        case earnedMedalCount
        case certificateCount
        case wishlistCount
        case noteCount
        case journeyCount
        case checksum
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.explorerName = try container.decode(String.self, forKey: .explorerName)
        self.exploredCellCount = try container.decode(Int.self, forKey: .exploredCellCount)
        self.exploredAreaSquareMeters = try container.decode(Double.self, forKey: .exploredAreaSquareMeters)
        self.totalDistanceMeters = try container.decode(Double.self, forKey: .totalDistanceMeters)
        self.unlockedLandmarkCount = try container.decode(Int.self, forKey: .unlockedLandmarkCount)
        self.earnedMedalCount = try container.decode(Int.self, forKey: .earnedMedalCount)
        self.certificateCount = try container.decode(Int.self, forKey: .certificateCount)
        self.wishlistCount = try container.decode(Int.self, forKey: .wishlistCount)
        self.noteCount = try container.decodeIfPresent(Int.self, forKey: .noteCount) ?? 0
        self.journeyCount = try container.decodeIfPresent(Int.self, forKey: .journeyCount) ?? 0
        self.checksum = try container.decode(String.self, forKey: .checksum)
    }

    static func computeChecksum(for progress: ExplorerProgress, journeys: [JourneyRecord]? = nil) -> String {
        // Deterministic FNV-1a 64-bit digest across key counts and canonical metrics.
        var hash: UInt64 = 14_695_981_039_346_656_037
        let prime: UInt64 = 1_099_511_628_211

        func mix(_ value: String) {
            for byte in value.utf8 {
                hash ^= UInt64(byte)
                hash = hash &* prime
            }
        }

        mix(progress.explorerName)
        mix(":\(progress.exploredCellCount)")
        mix(":\(Int(progress.exploredAreaSquareMeters.rounded()))")
        mix(":\(Int(progress.totalDistanceMeters.rounded()))")
        mix(":\(progress.unlockedLandmarks.count)")
        mix(":\(progress.earnedMedals.count)")
        mix(":\(progress.certificates.count)")
        mix(":\(progress.wishlistLandmarkIDs.count)")
        if !progress.landmarkNotes.isEmpty {
            mix(":notes=\(progress.landmarkNotes.count)")
        }
        if !progress.flights.isEmpty {
            mix(":flights=\(progress.flights.count)")
        }
        if let journeys, !journeys.isEmpty {
            mix(":journeys=\(journeys.count)")
        }
        return String(format: "%016llx", hash)
    }
}

/// Versioned local JSON backup envelope.
public struct BackupArchive: Sendable, Codable, Hashable {
    public static let currentSchemaVersion: Int = 1

    public let schemaVersion: Int
    public let appIdentifier: String
    public let exportedAt: Date
    public let summary: BackupSummary
    public let progress: ExplorerProgress
    public let journeys: [JourneyRecord]?

    public init(
        schemaVersion: Int = BackupArchive.currentSchemaVersion,
        appIdentifier: String = "com.mistoferas.app",
        exportedAt: Date = Date(),
        progress: ExplorerProgress,
        journeys: [JourneyRecord]? = nil
    ) {
        self.schemaVersion = schemaVersion
        self.appIdentifier = appIdentifier
        self.exportedAt = exportedAt
        self.summary = BackupSummary(progress: progress, journeys: journeys)
        self.progress = progress
        self.journeys = journeys
    }
}

/// Errors raised during backup verification or restoration.
public enum BackupError: Error, Sendable, LocalizedError, Equatable {
    case unsupportedSchemaVersion(Int)
    case checksumMismatch

    public var errorDescription: String? {
        switch self {
        case .unsupportedSchemaVersion(let version):
            return "不支援的備份檔案版本（v\(version)），請更新應用程式。"
        case .checksumMismatch:
            return "備份檔案摘要校驗失敗，檔案可能已損毀或遭竄改。"
        }
    }
}

/// Result returned after restoring a backup archive.
public struct BackupRestoreResult: Sendable, Hashable {
    public let mode: BackupRestoreMode
    public let archive: BackupArchive
    public let resultingCellCount: Int
    public let resultingLandmarkCount: Int
    public let resultingMedalCount: Int
    public let resultingCertificateCount: Int
    public let resultingJourneys: [JourneyRecord]

    public init(
        mode: BackupRestoreMode,
        archive: BackupArchive,
        resultingCellCount: Int,
        resultingLandmarkCount: Int,
        resultingMedalCount: Int,
        resultingCertificateCount: Int,
        resultingJourneys: [JourneyRecord] = []
    ) {
        self.mode = mode
        self.archive = archive
        self.resultingCellCount = resultingCellCount
        self.resultingLandmarkCount = resultingLandmarkCount
        self.resultingMedalCount = resultingMedalCount
        self.resultingCertificateCount = resultingCertificateCount
        self.resultingJourneys = resultingJourneys
    }
}

/// Manages versioned JSON backup export, verification, overwrite restore, and safe merge restore.
public enum BackupManager {

    public static func exportData(
        from progress: ExplorerProgress,
        journeys: [JourneyRecord]? = nil,
        exportedAt: Date = Date()
    ) throws -> Data {
        let archive = BackupArchive(exportedAt: exportedAt, progress: progress, journeys: journeys)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        return try encoder.encode(archive)
    }

    public static func exportToFile(
        _ progress: ExplorerProgress,
        journeys: [JourneyRecord]? = nil,
        url: URL,
        exportedAt: Date = Date()
    ) throws {
        let directory = url.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let data = try exportData(from: progress, journeys: journeys, exportedAt: exportedAt)
        try data.write(to: url, options: [.atomic])
    }

    public static func decodeArchive(from data: Data) throws -> BackupArchive {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let archive = try decoder.decode(BackupArchive.self, from: data)

        guard archive.schemaVersion <= BackupArchive.currentSchemaVersion else {
            throw BackupError.unsupportedSchemaVersion(archive.schemaVersion)
        }
        let expectedChecksum = BackupSummary.computeChecksum(for: archive.progress, journeys: archive.journeys)
        guard archive.summary.checksum == expectedChecksum else {
            throw BackupError.checksumMismatch
        }
        return archive
    }

    @discardableResult
    public static func restore(
        from data: Data,
        into engine: FogOfWarEngine,
        mode: BackupRestoreMode,
        existingJourneys: [JourneyRecord] = []
    ) throws -> BackupRestoreResult {
        let archive = try decodeArchive(from: data)
        let finalProgress: ExplorerProgress
        let finalJourneys: [JourneyRecord]

        switch mode {
        case .overwrite:
            finalProgress = archive.progress
            finalJourneys = archive.journeys ?? []
            engine.replaceProgress(finalProgress)
        case .mergeSafely:
            finalProgress = mergeProgress(current: engine.progress, incoming: archive.progress)
            finalJourneys = mergeJourneys(current: existingJourneys, incoming: archive.journeys ?? [])
            engine.replaceProgress(finalProgress)
        }

        return BackupRestoreResult(
            mode: mode,
            archive: archive,
            resultingCellCount: finalProgress.exploredCellCount,
            resultingLandmarkCount: finalProgress.unlockedLandmarks.count,
            resultingMedalCount: finalProgress.earnedMedals.count,
            resultingCertificateCount: finalProgress.certificates.count,
            resultingJourneys: finalJourneys
        )
    }

    /// Merges two journey lists deduplicating by `JourneyRecord.id` and sorting chronologically.
    public static func mergeJourneys(
        current: [JourneyRecord],
        incoming: [JourneyRecord]
    ) -> [JourneyRecord] {
        var map: [UUID: JourneyRecord] = [:]
        for journey in current {
            map[journey.id] = journey
        }
        for journey in incoming where map[journey.id] == nil {
            map[journey.id] = journey
        }
        return map.values.sorted { $0.startedAt < $1.startedAt }
    }

    /// Safely merges two `ExplorerProgress` snapshots without losing explored cells,
    /// double-counting ground area, or duplicating landmark/medal certificates.
    public static func mergeProgress(
        current: ExplorerProgress,
        incoming: ExplorerProgress
    ) -> ExplorerProgress {
        var mergedCells = current.exploredCells
        for (key, incomingCell) in incoming.exploredCells {
            if let existing = mergedCells[key] {
                mergedCells[key] = ExploredCell(
                    key: key,
                    firstExploredAt: min(existing.firstExploredAt, incomingCell.firstExploredAt),
                    visitCount: max(existing.visitCount, incomingCell.visitCount),
                    lastVisitedAt: max(existing.lastVisitedAt, incomingCell.lastVisitedAt)
                )
            } else {
                mergedCells[key] = incomingCell
            }
        }

        let recomputedArea = mergedCells.keys.reduce(0.0) { partial, key in
            partial + WebMercatorProjection.cellAreaSquareMeters(for: key)
        }

        // Merge routeHistory keeping each source's segments intact and forcing a segment break
        // before appending newly discovered points from the incoming backup.
        var seenRouteIDs = Set(current.routeHistory.map(\.id))
        var mergedRoute = current.routeHistory
        var isFirstIncomingPoint = !current.routeHistory.isEmpty
        for point in incoming.routeHistory where !seenRouteIDs.contains(point.id) {
            seenRouteIDs.insert(point.id)
            if isFirstIncomingPoint {
                isFirstIncomingPoint = false
                mergedRoute.append(
                    RoutePoint(
                        id: point.id,
                        coordinate: point.coordinate,
                        timestamp: point.timestamp,
                        horizontalAccuracy: point.horizontalAccuracy,
                        startsNewSegment: true
                    )
                )
            } else {
                mergedRoute.append(point)
            }
        }

        // Merge landmarks keeping earliest discovery record.
        var mergedLandmarks = current.unlockedLandmarks
        for (id, record) in incoming.unlockedLandmarks {
            if let existing = mergedLandmarks[id] {
                if record.unlockedAt < existing.unlockedAt {
                    mergedLandmarks[id] = record
                }
            } else {
                mergedLandmarks[id] = record
            }
        }

        // Merge medals keeping earliest earned record.
        var mergedMedals = current.earnedMedals
        for (id, record) in incoming.earnedMedals {
            if let existing = mergedMedals[id] {
                if record.earnedAt < existing.earnedAt {
                    mergedMedals[id] = record
                }
            } else {
                mergedMedals[id] = record
            }
        }

        // Merge certificates deduplicating by landmarkID / medalID / UUID.
        var mergedCertificates: [Certificate] = current.certificates
        var seenLandmarkIDs = Set(current.certificates.compactMap(\.landmarkID))
        var seenMedalIDs = Set(current.certificates.compactMap(\.medalID))
        var seenCertIDs = Set(current.certificates.map(\.id))

        for cert in incoming.certificates {
            if seenCertIDs.contains(cert.id) { continue }
            if let lid = cert.landmarkID, seenLandmarkIDs.contains(lid) { continue }
            if let mid = cert.medalID, seenMedalIDs.contains(mid) { continue }

            mergedCertificates.append(cert)
            seenCertIDs.insert(cert.id)
            if let lid = cert.landmarkID { seenLandmarkIDs.insert(lid) }
            if let mid = cert.medalID { seenMedalIDs.insert(mid) }
        }
        mergedCertificates.sort { $0.issuedAt < $1.issuedAt }

        let mergedWishlist = current.wishlistLandmarkIDs.union(incoming.wishlistLandmarkIDs)
        var mergedNotes = current.landmarkNotes
        for (landmarkID, incomingNote) in incoming.landmarkNotes {
            if let existing = mergedNotes[landmarkID] {
                if incomingNote.updatedAt >= existing.updatedAt {
                    mergedNotes[landmarkID] = incomingNote
                }
            } else {
                mergedNotes[landmarkID] = incomingNote
            }
        }
        var mergedLandmarkVisits = current.landmarkVisitCounts
        for (landmarkID, count) in incoming.landmarkVisitCounts {
            mergedLandmarkVisits[landmarkID] = max(mergedLandmarkVisits[landmarkID] ?? 0, count)
        }
        var mergedLandmarkLastVisited = current.landmarkLastVisitedAt
        for (landmarkID, date) in incoming.landmarkLastVisitedAt {
            if let existing = mergedLandmarkLastVisited[landmarkID] {
                mergedLandmarkLastVisited[landmarkID] = max(existing, date)
            } else {
                mergedLandmarkLastVisited[landmarkID] = date
            }
        }
        var mergedPlaces = current.visitedPlaces
        for (placeID, incomingPlace) in incoming.visitedPlaces {
            if var existing = mergedPlaces[placeID] {
                existing.firstVisitedAt = min(existing.firstVisitedAt, incomingPlace.firstVisitedAt)
                if incomingPlace.lastVisitedAt > existing.lastVisitedAt {
                    existing.lastVisitedAt = incomingPlace.lastVisitedAt
                    existing.sampleCoordinate = incomingPlace.sampleCoordinate
                }
                existing.visitDayKeys.formUnion(incomingPlace.visitDayKeys)
                existing.visitDays = max(existing.visitDays, incomingPlace.visitDays, existing.visitDayKeys.count)
                mergedPlaces[placeID] = existing
            } else {
                mergedPlaces[placeID] = incomingPlace
            }
        }
        let mergedResolvedTiles = current.resolvedGeocodeTiles.union(incoming.resolvedGeocodeTiles)
        var mergedPendingTiles = current.pendingGeocodeTiles
        for (tileKey, coord) in incoming.pendingGeocodeTiles where !mergedResolvedTiles.contains(tileKey) {
            mergedPendingTiles[tileKey] = coord
        }
        for tileKey in mergedResolvedTiles {
            mergedPendingTiles.removeValue(forKey: tileKey)
        }
        var mergedPlaceOrigins = current.discoveredPlaceOrigins
        for (originID, date) in incoming.discoveredPlaceOrigins {
            if let existing = mergedPlaceOrigins[originID] {
                mergedPlaceOrigins[originID] = min(existing, date)
            } else {
                mergedPlaceOrigins[originID] = date
            }
        }
        var flightMap: [UUID: FlightRecord] = [:]
        for flight in current.flights {
            flightMap[flight.id] = flight
        }
        for flight in incoming.flights where flightMap[flight.id] == nil {
            flightMap[flight.id] = flight
        }
        let mergedFlights = flightMap.values.sorted { $0.flightDate < $1.flightDate }
        let nextSeq = max(current.nextCertificateSequence, incoming.nextCertificateSequence, mergedCertificates.count + 1)

        return ExplorerProgress(
            explorerName: current.explorerName,
            exploredCells: mergedCells,
            routeHistory: mergedRoute,
            totalDistanceMeters: max(current.totalDistanceMeters, incoming.totalDistanceMeters),
            totalElevationGainMeters: max(current.totalElevationGainMeters, incoming.totalElevationGainMeters),
            currentSessionDistanceMeters: max(current.currentSessionDistanceMeters, incoming.currentSessionDistanceMeters),
            exploredAreaSquareMeters: recomputedArea,
            referenceAreaSquareMeters: current.referenceAreaSquareMeters,
            unlockedLandmarks: mergedLandmarks,
            earnedMedals: mergedMedals,
            certificates: mergedCertificates,
            wishlistLandmarkIDs: mergedWishlist,
            landmarkNotes: mergedNotes,
            landmarkVisitCounts: mergedLandmarkVisits,
            landmarkLastVisitedAt: mergedLandmarkLastVisited,
            visitedPlaces: mergedPlaces,
            resolvedGeocodeTiles: mergedResolvedTiles,
            pendingGeocodeTiles: mergedPendingTiles,
            discoveredPlaceOrigins: mergedPlaceOrigins,
            flights: mergedFlights,
            nextCertificateSequence: nextSeq,
            lastUpdatedAt: max(current.lastUpdatedAt, incoming.lastUpdatedAt)
        )
    }
}
