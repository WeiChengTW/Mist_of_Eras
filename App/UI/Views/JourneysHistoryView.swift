import MistCore
import SwiftUI

/// SwiftData 完整旅程足跡紀錄視圖（克制博物館：扁平單層卡片＋Divider 分隔、單一強調色、Dynamic Type）
public struct JourneysHistoryView: View {
    @Environment(\.mistPalette) private var palette
    @Environment(\.mistLanguage) private var lang

    let journeys: [StoredJourneySnapshot]
    let landmarks: [HistoricalLandmark]
    let onTapLandmark: (HistoricalLandmark) -> Void
    let onDeleteJourney: ((UUID) -> Void)?

    @State private var journeyPendingDeletion: StoredJourneySnapshot?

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

    private func formattedDate(_ date: Date) -> String {
        let f = DateFormatter()
        f.locale = lang.locale
        f.dateFormat = "yyyy/MM/dd HH:mm"
        return f.string(from: date)
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: Space.m) {
            if journeys.isEmpty {
                emptyStateCard
            } else {
                HStack {
                    Text(L10n.fmt("歷史足跡旅程（共 %d 趟）", lang: lang, journeys.count))
                        .font(MistType.title)
                        .foregroundStyle(palette.primaryText)
                    Spacer()
                    Text(L10n.tr("SwiftData 封存", lang: lang))
                        .font(MistType.caption)
                        .foregroundStyle(palette.mutedText)
                }

                LazyVStack(spacing: Space.m) {
                    ForEach(journeys) { journey in
                        journeyCard(journey)
                    }
                }
            }
        }
        .confirmationDialog(
            L10n.tr("刪除此筆旅程紀錄？", lang: lang),
            isPresented: Binding(
                get: { journeyPendingDeletion != nil },
                set: { if !$0 { journeyPendingDeletion = nil } }
            ),
            titleVisibility: .visible,
            presenting: journeyPendingDeletion
        ) { target in
            Button(L10n.tr("刪除旅程", lang: lang), role: .destructive) {
                onDeleteJourney?(target.id)
                journeyPendingDeletion = nil
            }
            Button(L10n.tr("取消", lang: lang), role: .cancel) {
                journeyPendingDeletion = nil
            }
        } message: { target in
            Text(L10n.fmt("「%@」將從 SwiftData 旅程封存中永久移除（不影響已撥開的地圖迷霧）。", lang: lang, target.title))
        }
    }

    private var emptyStateCard: some View {
        VStack(spacing: Space.m) {
            Image(systemName: "figure.walk")
                .font(MistType.display)
                .foregroundStyle(palette.mutedText)

            Text(L10n.tr("尚未封存任何旅程紀錄", lang: lang))
                .font(MistType.title)
                .foregroundStyle(palette.primaryText)

            Text(L10n.tr("完成一趟虛擬漫步、即時探索，或在設定中匯入 GPX / CSV 軌跡後，系統會自動標註沿途經過的各時代古蹟並以 SwiftData 完整封存。", lang: lang))
                .font(MistType.body)
                .foregroundStyle(palette.secondaryText)
                .multilineTextAlignment(.center)
        }
        .padding(Space.xl)
        .frame(maxWidth: .infinity)
        .background(RoundedRectangle(cornerRadius: Radius.card, style: .continuous).fill(palette.surface))
        .overlay(RoundedRectangle(cornerRadius: Radius.card, style: .continuous).strokeBorder(palette.subtleBorder, lineWidth: 0.5))
    }

    private func journeyCard(_ journey: StoredJourneySnapshot) -> some View {
        let matchedLandmarks = journey.visitedLandmarkIDs.compactMap { id in
            landmarks.first(where: { $0.id == id })
        }

        return VStack(alignment: .leading, spacing: Space.m) {
            HStack(spacing: Space.s) {
                Text(journey.sourceDisplayName(for: lang))
                    .font(MistType.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.accent)
                Text("·")
                    .foregroundStyle(palette.mutedText)
                Text(formattedDate(journey.endedAt))
                    .font(MistType.mono)
                    .foregroundStyle(palette.mutedText)
                Spacer()
                if onDeleteJourney != nil {
                    Button(role: .destructive) {
                        MistTheme.Haptics.lightTap()
                        journeyPendingDeletion = journey
                    } label: {
                        Image(systemName: "trash")
                            .font(MistType.caption)
                            .foregroundStyle(palette.sealColor)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(L10n.tr("刪除旅程", lang: lang))
                }
            }

            Text(journey.title)
                .font(MistType.title)
                .foregroundStyle(palette.primaryText)

            if !journey.autoSummary.isEmpty {
                Text(journey.autoSummary)
                    .font(MistType.body)
                    .foregroundStyle(palette.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Divider()

            HStack(spacing: Space.m) {
                Label(CoordinateConverter.formatDistance(journey.distanceMeters), systemImage: "figure.walk")
                Label("+\(Int(journey.elevationGainMeters.rounded()))m", systemImage: "mountain.2")
                Label(L10n.fmt("%d 格", lang: lang, journey.newlyClearedCellCount), systemImage: "aqi.medium")
                Spacer()
                Text(L10n.fmt("%d 點", lang: lang, journey.routePointCount))
                    .font(MistType.mono)
                    .foregroundStyle(palette.mutedText)
            }
            .font(MistType.caption)
            .foregroundStyle(palette.secondaryText)

            if !matchedLandmarks.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: Space.s) {
                        ForEach(matchedLandmarks) { landmark in
                            Button {
                                MistTheme.Haptics.lightTap()
                                onTapLandmark(landmark)
                            } label: {
                                Text(landmark.localizedName(for: lang))
                                    .font(MistType.caption)
                                    .foregroundStyle(palette.accent)
                                    .padding(.horizontal, Space.m)
                                    .padding(.vertical, Space.xs + 2)
                                    .background(Capsule().fill(palette.accent.opacity(0.10)))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
        }
        .padding(Space.l)
        .background(RoundedRectangle(cornerRadius: Radius.card, style: .continuous).fill(palette.surface))
        .overlay(RoundedRectangle(cornerRadius: Radius.card, style: .continuous).strokeBorder(palette.subtleBorder, lineWidth: 0.5))
    }
}
