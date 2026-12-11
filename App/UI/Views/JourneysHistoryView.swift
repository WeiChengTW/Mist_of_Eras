import MistCore
import SwiftUI

/// SwiftData 完整旅程足跡紀錄視圖（展示每趟自動標註之時代統計、經過古蹟、里程、爬升與來源）
public struct JourneysHistoryView: View {
    @Environment(\.mistPalette) private var palette

    let journeys: [StoredJourneySnapshot]
    let landmarks: [HistoricalLandmark]
    let onTapLandmark: (HistoricalLandmark) -> Void
    let onDeleteJourney: ((UUID) -> Void)?

    public init(
        journeys: [StoredJourneySnapshot],
        landmarks: [HistoricalLandmark],
        onTapLandmark: @escaping (HistoricalLandmark) -> Void,
        onDeleteJourney: ((UUID) -> Void)? = nil
    ) {
        self.journeys = journeys
        self.landmarks = landmarks
        self.onTapLandmark = onTapLandmark
        self.onDeleteJourney = onDeleteJourney
    }

    private static let dateFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_Hant_TW")
        f.dateFormat = "yyyy/MM/dd HH:mm"
        return f
    }()

    public var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if journeys.isEmpty {
                emptyStateCard
            } else {
                HStack(spacing: 7) {
                    Image(systemName: "point.topleft.down.curvedto.point.bottomright.up")
                        .font(.system(size: 13.5, weight: .bold))
                        .foregroundStyle(palette.accent)
                    Text("歷史足跡旅程（共 \(journeys.count) 趟）")
                        .font(MistTheme.serifTitle(16.5, weight: .bold))
                        .foregroundStyle(palette.primaryText)
                    Spacer()
                    Text("SwiftData 原生完整封存")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(palette.mutedText)
                }

                LazyVStack(spacing: 12) {
                    ForEach(journeys) { journey in
                        journeyCard(journey)
                    }
                }
            }
        }
    }

    private var emptyStateCard: some View {
        VStack(spacing: 12) {
            CompassRoseView(
                primaryColor: palette.accent,
                secondaryColor: palette.accentDeep,
                opacity: 0.45
            )
            .frame(width: 72, height: 72)

            Text("尚未封存任何旅程紀錄")
                .font(MistTheme.serifTitle(16.5, weight: .bold))
                .foregroundStyle(palette.primaryText)

            Text("完成一趟虛擬漫步、即時探索，或在設定中匯入 GPX / CSV 軌跡後，系統會自動標註沿途經過的各時代古蹟並以 SwiftData 完整封存。")
                .font(.system(size: 13))
                .foregroundStyle(palette.secondaryText)
                .multilineTextAlignment(.center)
                .lineSpacing(4)
                .padding(.horizontal, 14)
        }
        .padding(.vertical, 36)
        .frame(maxWidth: .infinity)
        .cartographyGlass(cornerRadius: 20, borderOpacity: 0.30)
    }

    private func journeyCard(_ journey: StoredJourneySnapshot) -> some View {
        let matchedLandmarks = journey.visitedLandmarkIDs.compactMap { id in
            landmarks.first(where: { $0.id == id })
        }

        return VStack(alignment: .leading, spacing: 11) {
            HStack(alignment: .top, spacing: 8) {
                EraPillBadge(
                    title: journey.sourceDisplayName,
                    color: palette.accent,
                    icon: journey.sourceSymbolName
                )
                Text(Self.dateFormatter.string(from: journey.endedAt))
                    .font(MistTheme.mono(10.5))
                    .foregroundStyle(palette.mutedText)
                Spacer()
                if let onDeleteJourney {
                    Button(role: .destructive) {
                        MistTheme.Haptics.lightTap()
                        onDeleteJourney(journey.id)
                    } label: {
                        Image(systemName: "trash")
                            .font(.system(size: 12))
                            .foregroundStyle(palette.mutedText)
                    }
                    .buttonStyle(.plain)
                }
            }

            Text(journey.title)
                .font(MistTheme.serifTitle(16.5, weight: .bold))
                .foregroundStyle(palette.primaryText)

            // Auto-tagged historical summary highlight
            if !journey.autoSummary.isEmpty {
                HStack(spacing: 6) {
                    Image(systemName: "sparkles")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(palette.accent)
                    Text(journey.autoSummary)
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(palette.primaryText)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(palette.accent.opacity(palette.isDark ? 0.14 : 0.10))
                )
            }

            // Metrics strip
            HStack(spacing: 12) {
                Label(CoordinateConverter.formatDistance(journey.distanceMeters), systemImage: "figure.walk")
                Label("+\(Int(journey.elevationGainMeters.rounded()))m", systemImage: "mountain.2.fill")
                Label("\(journey.newlyClearedCellCount) 格", systemImage: "aqi.medium")
                Spacer()
                Text("\(journey.routePointCount) 點")
                    .font(MistTheme.mono(10.5))
                    .foregroundStyle(palette.mutedText)
            }
            .font(MistTheme.metric(11.5, weight: .semibold))
            .foregroundStyle(palette.secondaryText)

            // Visited landmarks interactive chips
            if !matchedLandmarks.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(matchedLandmarks) { landmark in
                            Button {
                                MistTheme.Haptics.lightTap()
                                onTapLandmark(landmark)
                            } label: {
                                HStack(spacing: 4) {
                                    Image(systemName: landmark.badgeIconName)
                                        .font(.system(size: 10, weight: .bold))
                                    Text(landmark.name)
                                        .font(.system(size: 11.5, weight: .semibold))
                                        .lineLimit(1)
                                }
                                .foregroundStyle(palette.primaryText)
                                .padding(.horizontal, 9)
                                .padding(.vertical, 5)
                                .background(Capsule().fill(palette.elevatedSurface))
                                .overlay(Capsule().strokeBorder(palette.border.opacity(0.35), lineWidth: 1))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
        }
        .padding(15)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(palette.surface))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(palette.border.opacity(0.36), lineWidth: 1))
        .shadow(color: palette.cardShadow.opacity(0.5), radius: 8, y: 4)
    }
}
