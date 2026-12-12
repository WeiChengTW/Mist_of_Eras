import Foundation

/// Local JSON persistence manager for `ExplorerProgress`, supporting custom file URLs for testing
/// and single-source migration with `FogBinaryStore`.
public final class ProgressPersistence: Sendable {
    public let fileURL: URL

    public init(fileURL: URL? = nil) {
        if let fileURL {
            self.fileURL = fileURL
        } else {
            let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
                ?? FileManager.default.temporaryDirectory
            self.fileURL = appSupport
                .appendingPathComponent("MistOfEras", isDirectory: true)
                .appendingPathComponent("explorer_progress.json", isDirectory: false)
        }
    }

    /// Saves `progress` as compact JSON (without pretty-printing or sorted keys).
    /// When `stripExploredCells` is `true`, `exploredCells` are omitted from JSON so `FogBinaryStore`
    /// remains the single source of truth for fog cells while keeping all summary metrics intact.
    public func save(_ progress: ExplorerProgress, stripExploredCells: Bool = false) throws {
        let directory = fileURL.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)

        var payload = progress
        if stripExploredCells && !payload.exploredCells.isEmpty {
            payload.exploredCells = [:]
        }

        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let data = try encoder.encode(payload)
        try data.write(to: fileURL, options: [.atomic])
    }

    public func load() throws -> ExplorerProgress? {
        guard FileManager.default.fileExists(atPath: fileURL.path) else {
            return nil
        }
        let data = try Data(contentsOf: fileURL)
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode(ExplorerProgress.self, from: data)
    }

    /// Loads JSON progress and merges/attaches explored cells from `binaryStore`.
    /// If legacy JSON still embeds non-empty `exploredCells`, merges both sources safely and returns
    /// `didMigrateLegacyCells = true` so the caller can perform a single-source migration save.
    public func loadMerged(
        with binaryStore: FogBinaryStore = FogBinaryStore()
    ) throws -> (progress: ExplorerProgress?, didMigrateLegacyCells: Bool) {
        let jsonProgress = try load()
        let binaryCells = try binaryStore.load()

        guard var progress = jsonProgress else {
            if let binaryCells, !binaryCells.isEmpty {
                let area = binaryCells.keys.reduce(0.0) { $0 + WebMercatorProjection.cellAreaSquareMeters(for: $1) }
                let reconstructed = ExplorerProgress(
                    exploredCells: binaryCells,
                    exploredAreaSquareMeters: area
                )
                return (reconstructed, false)
            }
            return (nil, false)
        }

        let legacyCells = progress.exploredCells
        if !legacyCells.isEmpty {
            var merged = binaryCells ?? [:]
            for (key, cell) in legacyCells {
                if let existing = merged[key] {
                    merged[key] = ExploredCell(
                        key: key,
                        firstExploredAt: min(existing.firstExploredAt, cell.firstExploredAt),
                        visitCount: max(existing.visitCount, cell.visitCount),
                        lastVisitedAt: max(existing.lastVisitedAt, cell.lastVisitedAt)
                    )
                } else {
                    merged[key] = cell
                }
            }
            progress.exploredCells = merged
            progress.exploredAreaSquareMeters = merged.keys.reduce(0.0) {
                $0 + WebMercatorProjection.cellAreaSquareMeters(for: $1)
            }
            return (progress, true)
        }

        if let binaryCells, !binaryCells.isEmpty {
            progress.exploredCells = binaryCells
            progress.exploredAreaSquareMeters = binaryCells.keys.reduce(0.0) {
                $0 + WebMercatorProjection.cellAreaSquareMeters(for: $1)
            }
        }
        return (progress, false)
    }

    public func delete() throws {
        guard FileManager.default.fileExists(atPath: fileURL.path) else {
            return
        }
        try FileManager.default.removeItem(at: fileURL)
    }
}
