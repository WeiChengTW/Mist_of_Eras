import Foundation

/// Compact, LZFSE-compressed binary persistence store for `[FogTileKey: ExploredCell]`.
///
/// Format:
/// - 4 bytes magic `"MFOG"`
/// - 2 bytes version (`UInt16` little-endian = 1)
/// - 4 bytes cell count (`UInt32` little-endian)
/// - Per cell (29 bytes little-endian): `zoom (UInt8)` + `x (Int32)` + `y (Int32)` + `visitCount (UInt32)`
///   + `firstExploredAt (Float64)` + `lastVisitedAt (Float64)`
/// Compressed using `NSData.compressed(using: .lzfse)` from pure `Foundation`.
public final class FogBinaryStore: Sendable {
    public enum StoreError: Error, Sendable, LocalizedError, Equatable {
        case invalidHeader
        case unsupportedVersion(UInt16)
        case truncatedPayload

        public var errorDescription: String? {
            switch self {
            case .invalidHeader:
                return "迷霧二進位檔案標頭無效。"
            case .unsupportedVersion(let version):
                return "不支援的迷霧二進位格式版本（v\(version)）。"
            case .truncatedPayload:
                return "迷霧二進位資料不完整或已損毀。"
            }
        }
    }

    public let fileURL: URL

    public init(fileURL: URL = FogBinaryStore.defaultFileURL) {
        self.fileURL = fileURL
    }

    public func save(_ cells: [FogTileKey: ExploredCell]) throws {
        try Self.save(cells, to: fileURL)
    }

    public func load() throws -> [FogTileKey: ExploredCell]? {
        try Self.load(from: fileURL)
    }

    public func delete() throws {
        guard FileManager.default.fileExists(atPath: fileURL.path) else {
            return
        }
        try FileManager.default.removeItem(at: fileURL)
    }

    private static let magic: [UInt8] = [0x4D, 0x46, 0x4F, 0x47] // "MFOG"
    private static let formatVersion: UInt16 = 1
    private static let headerSize = 10
    private static let recordSize = 29

    public static var defaultFileURL: URL {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        return appSupport
            .appendingPathComponent("MistOfEras", isDirectory: true)
            .appendingPathComponent("fog_cells.bin", isDirectory: false)
    }

    /// Encodes and LZFSE-compresses `cells` into compact binary `Data`.
    public static func encode(_ cells: [FogTileKey: ExploredCell]) throws -> Data {
        var raw = Data()
        raw.reserveCapacity(headerSize + cells.count * recordSize)

        raw.append(contentsOf: magic)
        appendLittleEndian(formatVersion, to: &raw)
        appendLittleEndian(UInt32(cells.count), to: &raw)

        let sortedCells = cells.values.sorted {
            if $0.key.zoom != $1.key.zoom { return $0.key.zoom < $1.key.zoom }
            if $0.key.x != $1.key.x { return $0.key.x < $1.key.x }
            return $0.key.y < $1.key.y
        }

        for cell in sortedCells {
            raw.append(UInt8(clamping: cell.key.zoom))
            appendLittleEndian(Int32(cell.key.x), to: &raw)
            appendLittleEndian(Int32(cell.key.y), to: &raw)
            appendLittleEndian(UInt32(max(1, cell.visitCount)), to: &raw)
            appendLittleEndian(cell.firstExploredAt.timeIntervalSince1970.bitPattern, to: &raw)
            appendLittleEndian(cell.lastVisitedAt.timeIntervalSince1970.bitPattern, to: &raw)
        }

        let compressed = try (raw as NSData).compressed(using: .lzfse)
        return compressed as Data
    }

    /// Decompresses and decodes `Data` back into `[FogTileKey: ExploredCell]`.
    public static func decode(_ data: Data) throws -> [FogTileKey: ExploredCell] {
        let rawNSData = try (data as NSData).decompressed(using: .lzfse)
        let raw = rawNSData as Data

        guard raw.count >= headerSize else {
            throw StoreError.truncatedPayload
        }
        guard Array(raw.prefix(4)) == magic else {
            throw StoreError.invalidHeader
        }

        let version = readLittleEndian(UInt16.self, from: raw, at: 4)
        guard version == formatVersion else {
            throw StoreError.unsupportedVersion(version)
        }

        let count = Int(readLittleEndian(UInt32.self, from: raw, at: 6))
        guard raw.count == headerSize + count * recordSize else {
            throw StoreError.truncatedPayload
        }

        var result: [FogTileKey: ExploredCell] = [:]
        result.reserveCapacity(count)

        var offset = headerSize
        for _ in 0..<count {
            let zoom = Int(raw[offset])
            let x = Int(readLittleEndian(Int32.self, from: raw, at: offset + 1))
            let y = Int(readLittleEndian(Int32.self, from: raw, at: offset + 5))
            let visitCount = Int(readLittleEndian(UInt32.self, from: raw, at: offset + 9))
            let firstBits = readLittleEndian(UInt64.self, from: raw, at: offset + 13)
            let lastBits = readLittleEndian(UInt64.self, from: raw, at: offset + 21)

            let key = FogTileKey(zoom: zoom, x: x, y: y)
            let cell = ExploredCell(
                key: key,
                firstExploredAt: Date(timeIntervalSince1970: Double(bitPattern: firstBits)),
                visitCount: visitCount,
                lastVisitedAt: Date(timeIntervalSince1970: Double(bitPattern: lastBits))
            )
            result[key] = cell
            offset += recordSize
        }
        return result
    }

    /// Atomically saves compressed cell binary to `url`.
    public static func save(_ cells: [FogTileKey: ExploredCell], to url: URL = defaultFileURL) throws {
        let directory = url.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let encoded = try encode(cells)
        try encoded.write(to: url, options: [.atomic])
    }

    /// Loads compressed cell binary from `url`, returning `nil` if no file exists.
    public static func load(from url: URL = defaultFileURL) throws -> [FogTileKey: ExploredCell]? {
        guard FileManager.default.fileExists(atPath: url.path) else {
            return nil
        }
        let data = try Data(contentsOf: url)
        return try decode(data)
    }

    // MARK: - Little-Endian Binary Helpers

    private static func appendLittleEndian<T: FixedWidthInteger>(_ value: T, to data: inout Data) {
        var le = value.littleEndian
        withUnsafeBytes(of: &le) { bytes in
            data.append(contentsOf: bytes)
        }
    }

    private static func readLittleEndian<T: FixedWidthInteger>(_ type: T.Type, from data: Data, at offset: Int) -> T {
        var value: T = 0
        _ = withUnsafeMutableBytes(of: &value) { target in
            data.copyBytes(to: target, from: offset..<(offset + MemoryLayout<T>.size))
        }
        return T(littleEndian: value)
    }
}
