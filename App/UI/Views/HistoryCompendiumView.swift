import MistCore
import SwiftUI

/// 臺灣史蹟誌：整合「歷史上的今天（C7）」、「歷史人物足跡（C6）」與「地名由來印記（C4）」
/// 克制博物館設計規範：單層卡片、單一強調色、MistType 字級、零 hardcoded 字級、完整無障礙標籤。
public struct HistoryCompendiumView: View {
    @Environment(\.mistPalette) private var palette
    @Environment(\.mistLanguage) private var lang

    let progress: ExplorerProgress
    let landmarks: [HistoricalLandmark]
    let currentCoordinate: GeoCoordinate?
    let dailyHistoryScope: DailyHistoryScope
    let onSelectDailyHistoryScope: ((DailyHistoryScope) -> Void)?
    let onSelectLandmark: (HistoricalLandmark) -> Void
    let onFlyToCoordinate: (GeoCoordinate) -> Void

    @State private var landmarksByID: [String: HistoricalLandmark] = [:]
    @State private var localScopeSelection: DailyHistoryScope

    public init(
        progress: ExplorerProgress,
        landmarks: [HistoricalLandmark],
        currentCoordinate: GeoCoordinate?,
        dailyHistoryScope: DailyHistoryScope = .local,
        onSelectDailyHistoryScope: ((DailyHistoryScope) -> Void)? = nil,
        onSelectLandmark: @escaping (HistoricalLandmark) -> Void,
        onFlyToCoordinate: @escaping (GeoCoordinate) -> Void
    ) {
        self.progress = progress
        self.landmarks = landmarks
        self.currentCoordinate = currentCoordinate
        self.dailyHistoryScope = dailyHistoryScope
        self.onSelectDailyHistoryScope = onSelectDailyHistoryScope
        self._localScopeSelection = State(initialValue: dailyHistoryScope)
        self.onSelectLandmark = onSelectLandmark
        self.onFlyToCoordinate = onFlyToCoordinate
    }

    private var activeScope: DailyHistoryScope {
        onSelectDailyHistoryScope != nil ? dailyHistoryScope : localScopeSelection
    }

    private var dailyHistoryMatch: DailyHistoryMatch {
        let currentCountryCode = currentCoordinate.flatMap { CountryResolver.shared.resolve($0)?.isoCode }
        let visitedCodes = Set(progress.visitedCountries.map { $0.countryCode.uppercased() })
        return HistoricalEventCatalog.match(
            for: Date(),
            scope: activeScope,
            currentCountryCode: currentCountryCode,
            visitedCountryCodes: visitedCodes,
            unlockedLandmarkIDs: Set(progress.unlockedLandmarks.keys)
        )
    }

    private var figureProgressItems: [HistoricalFigureProgress] {
        HistoricalFigureCatalog.evaluateAll(in: progress)
    }

    private var sortedPlaceOrigins: [PlaceNameOrigin] {
        let discovered = progress.discoveredPlaceOrigins
        let refCoord = currentCoordinate
        return PlaceNameOriginCatalog.all.sorted { lhs, rhs in
            let lhsFound = discovered[lhs.id] != nil
            let rhsFound = discovered[rhs.id] != nil
            if lhsFound != rhsFound { return lhsFound }
            if let refCoord {
                return refCoord.distance(to: lhs.coordinate) < refCoord.distance(to: rhs.coordinate)
            }
            return lhs.id < rhs.id
        }
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: Space.xl) {
            dailyHistorySection
            historicalFiguresSection
            placeNameOriginsSection
        }
        .onAppear {
            rebuildLookup()
        }
        .onChange(of: landmarks.count) { _, _ in
            rebuildLookup()
        }
    }

    private func rebuildLookup() {
        var dict: [String: HistoricalLandmark] = [:]
        dict.reserveCapacity(landmarks.count)
        for landmark in landmarks {
            dict[landmark.id] = landmark
        }
        landmarksByID = dict
    }

    // MARK: - C7: On This Day in History

    private var dailyHistorySection: some View {
        let match = dailyHistoryMatch
        let event = match.event
        let relatedLandmark = event.relatedLandmarkID.flatMap { landmarksByID[$0] }

        return VStack(alignment: .leading, spacing: Space.m) {
            HStack(spacing: Space.s) {
                Text(L10n.tr("歷史上的今天", lang: lang))
                    .font(MistType.title)
                    .foregroundStyle(palette.primaryText)
                Spacer()
                // Compact 2-segment scope toggle: Local/Visited vs Global
                HStack(spacing: 2) {
                    ForEach(DailyHistoryScope.allCases) { scope in
                        let isSelected = activeScope == scope
                        Button {
                            MistTheme.Haptics.lightTap()
                            localScopeSelection = scope
                            onSelectDailyHistoryScope?(scope)
                        } label: {
                            Text(scope == .local ? L10n.tr("本地／已訪", lang: lang) : L10n.tr("全球", lang: lang))
                                .font(MistType.caption.weight(isSelected ? .semibold : .regular))
                                .foregroundStyle(isSelected ? palette.accentForeground : palette.secondaryText)
                                .padding(.horizontal, Space.s)
                                .padding(.vertical, 4)
                                .background(
                                    Capsule().fill(isSelected ? palette.accent : Color.clear)
                                )
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(L10n.fmt("切換歷史上的今天範圍：%@", lang: lang, scope.displayName(for: lang)))
                        .accessibilityIdentifier("daily_history_scope_\(scope.rawValue)")
                    }
                }
                .padding(2)
                .background(Capsule().fill(palette.surface))
                .overlay(Capsule().strokeBorder(palette.subtleBorder, lineWidth: 0.5))
            }

            VStack(alignment: .leading, spacing: Space.m) {
                HStack(spacing: Space.s) {
                    Image(systemName: "calendar")
                        .font(MistType.caption)
                        .foregroundStyle(palette.accent)
                    Text(event.dateLabel(for: lang))
                        .font(MistType.editorialNumber)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.accent)
                    Text("· \(event.era.shortTitle(for: lang))")
                        .font(MistType.caption)
                        .foregroundStyle(palette.mutedText)
                    Spacer(minLength: Space.xs)
                    Text(match.localizedMatchedScopeLabel(for: lang))
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(palette.accent)
                        .padding(.horizontal, Space.s)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(palette.accent.opacity(0.12)))
                        .accessibilityIdentifier("daily_history_region_badge")
                }

                Text(event.localizedTitle(for: lang))
                    .font(MistType.title)
                    .foregroundStyle(palette.primaryText)
                    .fixedSize(horizontal: false, vertical: true)

                Text(event.localizedSummary(for: lang))
                    .font(MistType.body)
                    .foregroundStyle(palette.secondaryText)
                    .lineSpacing(5)
                    .fixedSize(horizontal: false, vertical: true)

                if match.didFallbackToGlobal {
                    Text(L10n.tr("所在地區尚無對應史蹟事件，已自動呈現全球精選史蹟。", lang: lang))
                        .font(MistType.caption)
                        .foregroundStyle(palette.mutedText)
                }

                if let relatedLandmark {
                    Divider()
                    Button {
                        MistTheme.Haptics.lightTap()
                        onSelectLandmark(relatedLandmark)
                    } label: {
                        HStack(spacing: Space.s) {
                            Image(systemName: "building.columns")
                                .font(MistType.caption)
                                .foregroundStyle(palette.accent)
                            Text(L10n.fmt("關聯古蹟：%@", lang: lang, relatedLandmark.localizedName(for: lang)))
                                .font(MistType.body.weight(.medium))
                                .foregroundStyle(palette.primaryText)
                                .lineLimit(1)
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(MistType.caption)
                                .foregroundStyle(palette.mutedText)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(L10n.fmt("前往關聯古蹟：%@", lang: lang, relatedLandmark.localizedName(for: lang)))
                    .accessibilityIdentifier("compendium_daily_event_landmark")
                }
            }
            .padding(Space.l)
            .background(RoundedRectangle(cornerRadius: Radius.card, style: .continuous).fill(palette.surface))
            .overlay(RoundedRectangle(cornerRadius: Radius.card, style: .continuous).strokeBorder(palette.subtleBorder, lineWidth: 0.5))
        }
        .accessibilityIdentifier("compendium_daily_history_section")
    }

    // MARK: - C6: Historical Figures Footprints

    private var historicalFiguresSection: some View {
        let items = figureProgressItems
        let completedCount = items.filter(\.isCompleted).count

        return VStack(alignment: .leading, spacing: Space.m) {
            HStack {
                Text(L10n.tr("歷史人物足跡", lang: lang))
                    .font(MistType.title)
                    .foregroundStyle(palette.primaryText)
                Spacer()
                Text(L10n.fmt("圓滿 %d / %d 位", lang: lang, completedCount, items.count))
                    .font(MistType.caption.monospacedDigit())
                    .foregroundStyle(palette.accent)
            }

            VStack(spacing: Space.m) {
                ForEach(items) { item in
                    figureCard(item)
                }
            }
        }
        .accessibilityIdentifier("compendium_figures_section")
    }

    private func figureCard(_ item: HistoricalFigureProgress) -> some View {
        let figure = item.figure
        let unlockedSet = Set(item.unlockedLandmarkIDs)

        return VStack(alignment: .leading, spacing: Space.m) {
            HStack(alignment: .firstTextBaseline, spacing: Space.s) {
                Text(figure.localizedName(for: lang))
                    .font(MistType.title)
                    .foregroundStyle(palette.primaryText)
                Text(figure.localizedLifespan(for: lang))
                    .font(MistType.editorialNumber)
                    .foregroundStyle(palette.mutedText)
                Spacer()
                Text(item.isCompleted ? L10n.tr("足跡圓滿", lang: lang) : L10n.fmt("%d / %d 座", lang: lang, item.unlockedCount, item.totalCount))
                    .font(MistType.caption.weight(.semibold))
                    .foregroundStyle(item.isCompleted ? palette.accentForeground : palette.accent)
                    .padding(.horizontal, Space.s)
                    .padding(.vertical, 3)
                    .background(
                        Capsule().fill(item.isCompleted ? palette.accent : palette.accent.opacity(0.12))
                    )
            }

            Text(figure.localizedTitle(for: lang))
                .font(MistType.caption.weight(.semibold))
                .foregroundStyle(palette.accent)

            Text(figure.localizedBiography(for: lang))
                .font(MistType.body)
                .foregroundStyle(palette.secondaryText)
                .lineSpacing(4)
                .fixedSize(horizontal: false, vertical: true)

            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Capsule().fill(palette.mistVeil)
                    Capsule()
                        .fill(palette.accent)
                        .frame(width: max(item.unlockedCount > 0 ? 6 : 0, proxy.size.width * item.completionFraction))
                }
            }
            .frame(height: 4)

            Divider()

            VStack(spacing: Space.xs) {
                ForEach(figure.relatedLandmarkIDs, id: \.self) { landmarkID in
                    if let landmark = landmarksByID[landmarkID] {
                        let isUnlocked = unlockedSet.contains(landmarkID)
                        Button {
                            MistTheme.Haptics.lightTap()
                            onSelectLandmark(landmark)
                        } label: {
                            HStack(spacing: Space.s) {
                                Image(systemName: isUnlocked ? "checkmark.seal.fill" : "circle")
                                    .font(MistType.caption)
                                    .foregroundStyle(isUnlocked ? palette.accent : palette.mutedText)
                                Text(landmark.localizedName(for: lang))
                                    .font(MistType.caption.weight(isUnlocked ? .semibold : .regular))
                                    .foregroundStyle(isUnlocked ? palette.primaryText : palette.secondaryText)
                                    .lineLimit(1)
                                Spacer()
                                Text(L10n.tr(landmark.city, lang: lang))
                                    .font(MistType.caption)
                                    .foregroundStyle(palette.mutedText)
                                Image(systemName: "chevron.right")
                                    .font(MistType.caption)
                                    .foregroundStyle(palette.mutedText)
                            }
                            .padding(.vertical, 3)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("\(landmark.localizedName(for: lang))，\(L10n.tr(isUnlocked ? "已造訪" : "尚未造訪", lang: lang))")
                    }
                }
            }
        }
        .padding(Space.l)
        .background(RoundedRectangle(cornerRadius: Radius.card, style: .continuous).fill(palette.surface))
        .overlay(RoundedRectangle(cornerRadius: Radius.card, style: .continuous).strokeBorder(palette.subtleBorder, lineWidth: 0.5))
    }

    // MARK: - C4: Place Name Origin Seals

    private var placeNameOriginsSection: some View {
        let origins = sortedPlaceOrigins
        let discoveredCount = progress.discoveredPlaceOrigins.count

        return VStack(alignment: .leading, spacing: Space.m) {
            HStack {
                Text(L10n.tr("地名由來印記", lang: lang))
                    .font(MistType.title)
                    .foregroundStyle(palette.primaryText)
                Spacer()
                Text(L10n.fmt("%d / %d 枚", lang: lang, discoveredCount, PlaceNameOriginCatalog.all.count))
                    .font(MistType.caption.monospacedDigit())
                    .foregroundStyle(palette.accent)
            }

            VStack(spacing: 0) {
                ForEach(Array(origins.enumerated()), id: \.element.id) { index, origin in
                    let isDiscovered = progress.discoveredPlaceOrigins[origin.id] != nil
                    let distanceMeters = currentCoordinate?.distance(to: origin.coordinate)

                    Button {
                        MistTheme.Haptics.lightTap()
                        onFlyToCoordinate(origin.coordinate)
                    } label: {
                        VStack(alignment: .leading, spacing: Space.s) {
                            HStack(alignment: .center, spacing: Space.s) {
                                Image(systemName: isDiscovered ? "seal.fill" : "seal")
                                    .font(MistType.body)
                                    .foregroundStyle(isDiscovered ? palette.sealColor : palette.mutedText)

                                VStack(alignment: .leading, spacing: 2) {
                                    Text(origin.localizedName(for: lang))
                                        .font(MistType.headline)
                                        .foregroundStyle(palette.primaryText)
                                    Text("\(origin.localizedCity(for: lang)) · \(origin.localizedEraTag(for: lang))")
                                        .font(MistType.caption)
                                        .foregroundStyle(palette.mutedText)
                                }

                                Spacer()

                                if isDiscovered {
                                    Text(L10n.tr("已落印", lang: lang))
                                        .font(MistType.caption.weight(.semibold))
                                        .foregroundStyle(palette.sealColor)
                                        .padding(.horizontal, Space.s)
                                        .padding(.vertical, 2)
                                        .background(Capsule().fill(palette.sealColor.opacity(0.12)))
                                } else if let distanceMeters {
                                    Text(CoordinateConverter.formatDistance(distanceMeters))
                                        .font(MistType.caption.monospacedDigit())
                                        .foregroundStyle(palette.secondaryText)
                                }
                            }

                            if isDiscovered {
                                Text(L10n.fmt("古稱：%@", lang: lang, origin.localizedOldName(for: lang)))
                                    .font(MistType.caption.weight(.semibold))
                                    .foregroundStyle(palette.accent)
                                Text(origin.localizedOriginStory(for: lang))
                                    .font(MistType.body)
                                    .foregroundStyle(palette.secondaryText)
                                    .lineSpacing(4)
                                    .fixedSize(horizontal: false, vertical: true)
                            } else {
                                Text(L10n.fmt("走進%@舊地名範圍（半徑 %d 公尺）即可揭開「%@」的歷史由來。點擊於地圖定位。", lang: lang, origin.localizedCity(for: lang), Int(origin.radiusMeters), origin.localizedOldName(for: lang)))
                                    .font(MistType.caption)
                                    .foregroundStyle(palette.mutedText)
                                    .lineSpacing(3)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                        .padding(.vertical, Space.m)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("\(origin.localizedName(for: lang))，\(L10n.tr(isDiscovered ? "已解鎖地名由來" : "尚未解鎖，點擊前往地圖定位", lang: lang))")

                    if index < origins.count - 1 {
                        Divider()
                    }
                }
            }
            .padding(.horizontal, Space.l)
            .background(RoundedRectangle(cornerRadius: Radius.card, style: .continuous).fill(palette.surface))
            .overlay(RoundedRectangle(cornerRadius: Radius.card, style: .continuous).strokeBorder(palette.subtleBorder, lineWidth: 0.5))
        }
        .accessibilityIdentifier("compendium_place_origins_section")
    }
}
