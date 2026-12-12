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

    public func displayName(for lang: AppLanguage) -> String {
        L10n.tr(displayName, lang: lang)
    }

    public func sealTexts(for lang: AppLanguage) -> (top: String, bottom: String) {
        switch lang.resolved {
        case .traditionalChinese, .system:
            switch self {
            case .cinnabarClassic: return ("時代迷霧", "古蹟認證")
            case .imperialGold: return ("榮譽典藏", "禦賜金印")
            case .bronzeCompass: return ("製圖探勘", "羅盤之章")
            case .verdantHeritage: return ("史蹟人文", "踏查印信")
            }
        case .english:
            switch self {
            case .cinnabarClassic: return ("MIST ERAS", "HERITAGE")
            case .imperialGold: return ("IMPERIAL", "ARCHIVE")
            case .bronzeCompass: return ("SURVEYOR", "COMPASS")
            case .verdantHeritage: return ("CHRONICLE", "SEAL")
            }
        case .japanese:
            switch self {
            case .cinnabarClassic: return ("時代迷霧", "遺産認定")
            case .imperialGold: return ("栄誉収蔵", "御賜金印")
            case .bronzeCompass: return ("製図探査", "羅針之章")
            case .verdantHeritage: return ("史跡人文", "踏査印信")
            }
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
    public let sealGrade: SealGrade?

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
        sealStyle: SealStyle,
        sealGrade: SealGrade? = nil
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
        self.sealGrade = sealGrade
    }

    private enum CodingKeys: String, CodingKey {
        case id
        case certificateNumber
        case kind
        case explorerName
        case title
        case subjectName
        case landmarkID
        case medalID
        case issuedAt
        case coordinate
        case historicalCommentary
        case sealStyle
        case sealGrade
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try container.decode(UUID.self, forKey: .id)
        self.certificateNumber = try container.decode(String.self, forKey: .certificateNumber)
        self.kind = try container.decode(CertificateKind.self, forKey: .kind)
        self.explorerName = try container.decode(String.self, forKey: .explorerName)
        self.title = try container.decode(String.self, forKey: .title)
        self.subjectName = try container.decode(String.self, forKey: .subjectName)
        self.landmarkID = try container.decodeIfPresent(String.self, forKey: .landmarkID)
        self.medalID = try container.decodeIfPresent(String.self, forKey: .medalID)
        self.issuedAt = try container.decode(Date.self, forKey: .issuedAt)
        self.coordinate = try container.decode(GeoCoordinate.self, forKey: .coordinate)
        self.historicalCommentary = try container.decode(String.self, forKey: .historicalCommentary)
        self.sealStyle = try container.decode(SealStyle.self, forKey: .sealStyle)
        self.sealGrade = try container.decodeIfPresent(SealGrade.self, forKey: .sealGrade)
    }

    /// Formats a certificate serial number such as `MOE-2026-0001`.
    public static func makeSerialNumber(sequence: Int, date: Date = Date()) -> String {
        let calendar = Calendar(identifier: .gregorian)
        let year = calendar.component(.year, from: date)
        return String(format: "MOE-%04d-%04d", year, max(1, sequence))
    }

    public func localizedTitle(for lang: AppLanguage, landmarks: [HistoricalLandmark] = [], medals: [Medal] = MedalCatalog.all) -> String {
        if lang.resolved == .traditionalChinese { return title }
        if let landmarkID,
           let landmark = landmarks.first(where: { $0.id == landmarkID }) {
            return landmark.localizedCertificateTitle(for: lang)
        }
        if let landmarkID,
           let copy = LandmarkLocalizationStore.shared.entry(for: landmarkID, language: lang),
           let name = copy.n, !name.isEmpty {
            return lang.resolved == .japanese ? "\(name) 歴史遺産認定書" : "\(name) Heritage Certification"
        }
        if let medalID, let medal = medals.first(where: { $0.id == medalID }) {
            return medal.localizedIssuedCertificateTitle(for: lang)
        }
        return L10n.tr(title, lang: lang)
    }

    public func localizedSubjectName(for lang: AppLanguage, landmarks: [HistoricalLandmark] = [], medals: [Medal] = MedalCatalog.all) -> String {
        if lang.resolved == .traditionalChinese { return subjectName }
        if let landmarkID {
            if let landmark = landmarks.first(where: { $0.id == landmarkID }) {
                return landmark.localizedName(for: lang)
            }
            if let copy = LandmarkLocalizationStore.shared.entry(for: landmarkID, language: lang),
               let name = copy.n, !name.isEmpty {
                return name
            }
        }
        if let medalID, let medal = medals.first(where: { $0.id == medalID }) {
            let tierName = medal.tier.displayName(for: lang)
            let medalTitle = medal.localizedTitle(for: lang)
            return L10n.fmt("%@獎章：%@", lang: lang, tierName, medalTitle)
        }
        return subjectName
    }

    public func localizedCommentary(for lang: AppLanguage, landmarks: [HistoricalLandmark] = [], medals: [Medal] = MedalCatalog.all) -> String {
        if lang.resolved == .traditionalChinese { return historicalCommentary }
        if let landmarkID {
            if let landmark = landmarks.first(where: { $0.id == landmarkID }) {
                let yb = landmark.localizedYearBuilt(for: lang)
                let sm = landmark.localizedSummary(for: lang)
                return yb.isEmpty ? sm : (lang.resolved == .japanese ? "\(yb)・\(sm)" : "\(yb) — \(sm)")
            }
            if let copy = LandmarkLocalizationStore.shared.entry(for: landmarkID, language: lang),
               let s = copy.s, !s.isEmpty {
                return s
            }
        }
        if let medalID, let medal = medals.first(where: { $0.id == medalID }) {
            return medal.localizedDescription(for: lang)
        }
        return historicalCommentary
    }
}
