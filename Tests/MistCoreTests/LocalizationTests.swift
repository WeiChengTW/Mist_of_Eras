import Foundation
import Testing
@testable import MistCore

@Suite("Localization & Multi-Language Support")
struct LocalizationTests {
    @Test func appLanguageResolution() {
        #expect(AppLanguage.resolve(preferredLanguages: ["ja-JP", "en-US"]) == .japanese)
        #expect(AppLanguage.resolve(preferredLanguages: ["zh-Hant-TW", "en-US"]) == .traditionalChinese)
        #expect(AppLanguage.resolve(preferredLanguages: ["zh-Hans-CN"]) == .traditionalChinese)
        #expect(AppLanguage.resolve(preferredLanguages: ["en-GB", "ja-JP"]) == .english)
        #expect(AppLanguage.resolve(preferredLanguages: ["fr-FR"]) == .english)
        #expect(AppLanguage.resolve(preferredLanguages: []) == .english)
    }

    @Test func l10nTablesLoadedWithParityAndNonEmptyValues() {
        let tables = L10n.allKeys
        #expect(tables.en.count >= 900)
        #expect(tables.en == tables.ja)

        for key in tables.en {
            let en = L10n.tr(key, lang: .english)
            let ja = L10n.tr(key, lang: .japanese)
            #expect(!en.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, "Empty EN value for key: \(key)")
            #expect(!ja.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, "Empty JA value for key: \(key)")
        }
    }

    @Test func coreEnumsAndCatalogsTranslateCleanly() {
        for lang in [AppLanguage.english, .japanese] {
            for era in HistoricalEra.allCases {
                #expect(!era.displayName(for: lang).isEmpty)
                #expect(era.displayName(for: lang) != era.displayName)
                #expect(!era.shortTitle(for: lang).isEmpty)
            }
            for grade in LandmarkGrade.allCases {
                #expect(grade.displayName(for: lang) != grade.displayName)
            }
            for tier in LandmarkContentTier.allCases {
                #expect(!tier.displayName(for: lang).isEmpty)
            }
            for stage in [LandmarkUnlockStage.locked, .summaryOnly, .storyUnlocked, .mastered] {
                #expect(stage.displayName(for: lang) != stage.displayName)
                #expect(!stage.sealTitle(for: lang).isEmpty)
                if lang == .english {
                    #expect(stage.sealTitle(for: lang) != stage.sealTitle)
                }
            }
            for profile in TrackingPowerProfile.allCases {
                #expect(profile.displayName(for: lang) != profile.displayName)
                #expect(profile.subtitle(for: lang) != profile.subtitle)
                #expect(profile.batteryHint(for: lang) != profile.batteryHint)
            }
            for medal in MedalCatalog.all {
                #expect(medal.localizedTitle(for: lang) != medal.title)
                #expect(medal.localizedSubtitle(for: lang) != medal.subtitle)
                #expect(medal.localizedDescription(for: lang) != medal.description)
                #expect(medal.localizedIssuedCertificateTitle(for: lang) != medal.issuedCertificateTitle)
                #expect(medal.condition.requirementText(for: lang) != medal.condition.requirementText)
            }
            for style in SealStyle.allCases {
                #expect(style.displayName(for: lang) != style.displayName)
            }
            for depth in VisitDepthLevel.allCases {
                #expect(!depth.displayName(for: lang).isEmpty)
                if lang == .english {
                    #expect(depth.displayName(for: lang) != depth.displayName)
                }
            }
            for ev in HistoricalEventCatalog.all {
                #expect(ev.localizedTitle(for: lang) != ev.title)
                #expect(ev.localizedSummary(for: lang) != ev.summary)
            }
            for fig in HistoricalFigureCatalog.all {
                #expect(fig.localizedTitle(for: lang) != fig.title)
                #expect(fig.localizedBiography(for: lang) != fig.biography)
            }
            for orig in PlaceNameOriginCatalog.all {
                #expect(!orig.localizedName(for: lang).isEmpty)
                if lang == .english {
                    #expect(orig.localizedName(for: lang) != orig.name)
                }
                #expect(orig.localizedOriginStory(for: lang) != orig.originStory)
            }
            for route in VirtualRouteCatalog.all {
                #expect(route.localizedName(for: lang) != route.name)
                #expect(route.localizedDescription(for: lang) != route.description)
            }
        }
    }

    @Test func landmarksI18nCoversAllWorldHeritageAndFeaturedLandmarks() {
        let all = LandmarkCatalog.all
        let whc = all.filter { $0.id.hasPrefix("whc-") }
        let featured = all.filter { $0.contentTier == .featured }
        #expect(whc.count == 1_237)
        #expect(featured.count == 14)

        for lm in whc + featured {
            for lang in [AppLanguage.english, .japanese] {
                let copy = LandmarkLocalizationStore.shared.entry(for: lm.id, language: lang)
                #expect(copy != nil, "Missing i18n entry for \(lm.id) in \(lang.languageCode)")
                let name = copy?.n?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                let summary = copy?.s?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                #expect(!name.isEmpty, "Empty localized name for \(lm.id) in \(lang.languageCode)")
                #expect(!summary.isEmpty, "Empty localized summary for \(lm.id) in \(lang.languageCode)")
            }
            // Traditional Chinese returns canonical zh-Hant fields directly
            #expect(lm.localizedName(for: .traditionalChinese) == lm.name)
            #expect(lm.localizedSummary(for: .traditionalChinese) == lm.summary)
        }
    }

    @Test func countryContinentYearAndStatFormatting() {
        #expect(L10n.countryName("臺灣", lang: .english) == "Taiwan")
        #expect(L10n.countryName("臺灣", lang: .japanese) == "台湾")
        #expect(L10n.countryName("日本", lang: .english) == "Japan")
        #expect(L10n.countryName("日本", lang: .japanese) == "日本")

        #expect(L10n.continentName("歐洲", lang: .english) == "Europe")
        #expect(L10n.continentName("歐洲", lang: .japanese) == "ヨーロッパ")

        #expect(L10n.formatYearBuilt("2001 年列入世界遺產", numeric: nil, lang: .english) == "Inscribed 2001")
        #expect(L10n.formatYearBuilt("2001 年列入世界遺產", numeric: nil, lang: .japanese) == "2001年世界遺産登録")
        #expect(L10n.formatYearBuilt("西元前447年", numeric: -447, lang: .english) == "447 BCE")
        #expect(L10n.formatYearBuilt("西元前447年", numeric: -447, lang: .japanese) == "紀元前447年")

        #expect(StatFormat.footballFields(83_000, lang: .english) == "Equal to 12 soccer fields")
        #expect(StatFormat.footballFields(83_000, lang: .japanese) == "サッカー場 12面分に相当")
    }
}
