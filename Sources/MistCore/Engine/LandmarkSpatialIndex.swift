import Foundation

/// Lightweight 2D degree-grid spatial index (`0.01°` ≈ 1.11 km) for O(1) candidate lookup
/// across thousands of `HistoricalLandmark` entries during live tracking and route analysis.
public struct LandmarkSpatialIndex: Sendable {
    private struct GridKey: Hashable, Sendable {
        let latBucket: Int
        let lonBucket: Int
    }

    public let landmarks: [HistoricalLandmark]
    public let cellSizeDegrees: Double
    public let maxUnlockRadiusMeters: Double

    /// Pre-built spatial index over the bundled `LandmarkCatalog.all`.
    public static let catalog = LandmarkSpatialIndex(landmarks: LandmarkCatalog.all)

    /// Returns `catalog` when `landmarks` matches `LandmarkCatalog.all`, otherwise builds a scoped index.
    public static func resolved(for landmarks: [HistoricalLandmark]) -> LandmarkSpatialIndex {
        if landmarks.count == LandmarkCatalog.all.count,
           landmarks.first?.id == LandmarkCatalog.all.first?.id,
           landmarks.last?.id == LandmarkCatalog.all.last?.id {
            return catalog
        }
        return LandmarkSpatialIndex(landmarks: landmarks)
    }

    private let buckets: [GridKey: [Int]]
    private let landmarksByID: [String: HistoricalLandmark]
    private let lonBucketCount: Int

    public init(landmarks: [HistoricalLandmark], cellSizeDegrees: Double = 0.01) {
        let safeCellSize = max(0.001, cellSizeDegrees)
        self.landmarks = landmarks
        self.cellSizeDegrees = safeCellSize
        self.lonBucketCount = max(1, Int((360.0 / safeCellSize).rounded()))

        var builtBuckets: [GridKey: [Int]] = [:]
        var byID: [String: HistoricalLandmark] = [:]
        byID.reserveCapacity(landmarks.count)
        var maxRadius: Double = 80.0

        for (index, landmark) in landmarks.enumerated() {
            byID[landmark.id] = landmark
            if landmark.unlockRadiusMeters > maxRadius {
                maxRadius = landmark.unlockRadiusMeters
            }
            let key = Self.gridKey(
                for: landmark.coordinate,
                cellSizeDegrees: safeCellSize,
                lonBucketCount: lonBucketCount
            )
            builtBuckets[key, default: []].append(index)
        }

        self.buckets = builtBuckets
        self.landmarksByID = byID
        self.maxUnlockRadiusMeters = maxRadius
    }

    /// O(1) lookup of a landmark by identifier.
    public func landmark(id: String) -> HistoricalLandmark? {
        landmarksByID[id]
    }

    /// Returns all landmarks in grid buckets intersecting the bounding box of `(coordinate, radiusMeters)`.
    /// Exact Haversine distance filtering should still be applied by callers when strict circle membership is needed.
    public func candidates(near coordinate: GeoCoordinate, radiusMeters: Double) -> [HistoricalLandmark] {
        guard !landmarks.isEmpty else { return [] }
        let safeRadius = max(0, radiusMeters)
        let latDelta = safeRadius / 111_000.0 + 0.0005
        let cosLat = max(0.05, abs(cos(coordinate.latitude * .pi / 180.0)))
        let lonDelta = safeRadius / (111_000.0 * cosLat) + 0.0005

        if lonDelta >= 179.0 {
            return landmarks
        }

        let minLatBucket = Int(floor(max(-90.0, coordinate.latitude - latDelta) / cellSizeDegrees))
        let maxLatBucket = Int(floor(min(90.0, coordinate.latitude + latDelta) / cellSizeDegrees))

        let minLonBucket = Int(floor((coordinate.longitude - lonDelta) / cellSizeDegrees))
        let maxLonBucket = Int(floor((coordinate.longitude + lonDelta) / cellSizeDegrees))

        var results: [HistoricalLandmark] = []
        results.reserveCapacity(16)

        for latB in minLatBucket...maxLatBucket {
            for rawLonB in minLonBucket...maxLonBucket {
                let wrappedLonB = Self.wrappedLonBucket(rawLonB, lonBucketCount: lonBucketCount)
                let key = GridKey(latBucket: latB, lonBucket: wrappedLonB)
                if let indices = buckets[key] {
                    for idx in indices {
                        results.append(landmarks[idx])
                    }
                }
            }
        }
        return results
    }

    /// Returns every landmark whose effective unlock radius (`min(landmark.unlockRadiusMeters, maxRadiusMeters ?? .infinity)` + optional `extraMarginMeters`)
    /// contains `coordinate`.
    public func landmarksContaining(
        _ coordinate: GeoCoordinate,
        extraMarginMeters: Double = 0,
        maxRadiusMeters: Double? = nil
    ) -> [HistoricalLandmark] {
        let cap = maxRadiusMeters.map { max(1.0, $0) } ?? maxUnlockRadiusMeters
        let searchRadius = min(maxUnlockRadiusMeters, cap) + max(0, extraMarginMeters)
        let nearby = candidates(near: coordinate, radiusMeters: searchRadius)
        var hits: [HistoricalLandmark] = []
        for landmark in nearby {
            let effectiveRadius = min(landmark.unlockRadiusMeters, cap) + max(0, extraMarginMeters)
            if coordinate.distance(to: landmark.coordinate) <= effectiveRadius {
                hits.append(landmark)
            }
        }
        return hits
    }

    /// Returns all landmarks within `radiusMeters` of `coordinate`, sorted by ascending distance.
    public func landmarks(withinMeters radiusMeters: Double, of coordinate: GeoCoordinate) -> [HistoricalLandmark] {
        let nearby = candidates(near: coordinate, radiusMeters: radiusMeters)
        var matches: [(HistoricalLandmark, Double)] = []
        for landmark in nearby {
            let d = coordinate.distance(to: landmark.coordinate)
            if d <= radiusMeters {
                matches.append((landmark, d))
            }
        }
        return matches.sorted { $0.1 < $1.1 }.map(\.0)
    }

    /// Finds the nearest landmark within `maxSearchRadiusMeters` matching an optional predicate.
    public func nearestLandmark(
        to coordinate: GeoCoordinate,
        maxSearchRadiusMeters: Double,
        excluding excludedIDs: Set<String> = [],
        matching predicate: ((HistoricalLandmark) -> Bool)? = nil
    ) -> (landmark: HistoricalLandmark, distanceMeters: Double)? {
        let nearby = candidates(near: coordinate, radiusMeters: maxSearchRadiusMeters)
        var best: (HistoricalLandmark, Double)?
        for landmark in nearby where !excludedIDs.contains(landmark.id) {
            if let predicate, !predicate(landmark) {
                continue
            }
            let d = coordinate.distance(to: landmark.coordinate)
            guard d <= maxSearchRadiusMeters else { continue }
            if let current = best {
                if d < current.1 {
                    best = (landmark, d)
                }
            } else {
                best = (landmark, d)
            }
        }
        return best
    }

    private static func gridKey(
        for coordinate: GeoCoordinate,
        cellSizeDegrees: Double,
        lonBucketCount: Int
    ) -> GridKey {
        let clampedLat = min(90.0, max(-90.0, coordinate.latitude))
        let latBucket = Int(floor(clampedLat / cellSizeDegrees))
        let rawLon = Int(floor(coordinate.longitude / cellSizeDegrees))
        return GridKey(
            latBucket: latBucket,
            lonBucket: wrappedLonBucket(rawLon, lonBucketCount: lonBucketCount)
        )
    }

    private static func wrappedLonBucket(_ bucket: Int, lonBucketCount: Int) -> Int {
        let half = lonBucketCount / 2
        let shifted = bucket + half
        let mod = ((shifted % lonBucketCount) + lonBucketCount) % lonBucketCount
        return mod - half
    }
}
