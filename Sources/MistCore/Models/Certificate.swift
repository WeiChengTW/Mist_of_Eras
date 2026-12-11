import Foundation

/// Visual seal motif stamped onto an issued historical certificate.
public enum SealStyle: String, Sendable, Codable, Hashable, CaseIterable {
    case cinnabarClassic
    case imperialGold
    case bronzeCompass
    case verdantHeritage

    public var displayName: String {
        switch self {
        case .cinnabarClassic: return "時代迷霧朱砂古印"
        case .imperialGold: return "典藏禦賜金璽"
        case .bronzeCompass: return "製圖羅盤青銅印"
        case .verdantHeritage: return "史蹟人文翠玉印"
        }
    }

    public var sealText: String {
        switch self {
        case .cinnabarClassic: return "時代迷霧認證"
        case .imperialGold: return "榮譽典藏金印"
        case .bronzeCompass: return "製圖探勘之章"
        case .verdantHeritage: return "古蹟踏查印信"
        }
    }
}

/// Classification of what triggered a certificate issuance.
public enum CertificateKind: String, Sendable, Codable, Hashable {
    case landmarkDiscovery
    case medalHonor
    case expeditionMilestone
}

/// An archival commemorative certificate awarded upon landmark discovery or medal mastery.
public struct Certificate: Sendable, Codable, Hashable, Identifiable {
    public let id: UUID
    public let certificateNumber: String
    public let kind: CertificateKind
    public let explorerName: String
    public let title: String
    public let subjectName: String
    public let landmarkID: String?
    public let medalID: String?
    public let issuedAt: Date
    public let coordinate: GeoCoordinate
    public let historicalCommentary: String
    public let sealStyle: SealStyle

    public init(
        id: UUID = UUID(),
        certificateNumber: String,
        kind: CertificateKind,
        explorerName: String,
        title: String,
        subjectName: String,
        landmarkID: String? = nil,
        medalID: String? = nil,
        issuedAt: Date = Date(),
        coordinate: GeoCoordinate,
        historicalCommentary: String,
        sealStyle: SealStyle
    ) {
        self.id = id
        self.certificateNumber = certificateNumber
        self.kind = kind
        self.explorerName = explorerName
        self.title = title
        self.subjectName = subjectName
        self.landmarkID = landmarkID
        self.medalID = medalID
        self.issuedAt = issuedAt
        self.coordinate = coordinate
        self.historicalCommentary = historicalCommentary
        self.sealStyle = sealStyle
    }

    /// Formats a certificate serial number such as `MOE-2026-0001`.
    public static func makeSerialNumber(sequence: Int, date: Date = Date()) -> String {
        let calendar = Calendar(identifier: .gregorian)
        let year = calendar.component(.year, from: date)
        return String(format: "MOE-%04d-%04d", year, max(1, sequence))
    }
}
