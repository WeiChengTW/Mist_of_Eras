import MistCore
import SwiftUI

/// 足跡護照頁（克制博物館風：世界國界填色地圖、國家朱印牆、臺灣 22 縣市制霸圖、依國家分組城市清單）
public struct FootprintPassportView: View {
    @Environment(\.mistPalette) private var palette
    @Environment(\.mistLanguage) private var lang

    let progress: ExplorerProgress
    let onFlyToCoordinate: ((GeoCoordinate) -> Void)?
    let onOpenPoster: (() -> Void)?
    let onOpenFlightLog: (() -> Void)?

    private func shortDateText(_ date: Date) -> String {
        let f = DateFormatter()
        f.locale = lang.locale
        f.dateFormat = "yyyy/MM/dd"
        return f.string(from: date)
    }

    public init(
        progress: ExplorerProgress,
        onFlyToCoordinate: ((GeoCoordinate) -> Void)? = nil,
        onOpenPoster: (() -> Void)? = nil,
        onOpenFlightLog: (() -> Void)? = nil
    ) {
        self.progress = progress
        self.onFlyToCoordinate = onFlyToCoordinate
        self.onOpenPoster = onOpenPoster
        self.onOpenFlightLog = onOpenFlightLog
    }

    private var visitedCountryCodes: Set<String> {
        Set(progress.visitedCountries.map { $0.countryCode.uppercased() })
    }

    private var citiesGroupedByCountry: [(countryCode: String, countryName: String, cities: [PlaceVisitRecord])] {
        let grouped = Dictionary(grouping: progress.visitedCities) { $0.countryCode.uppercased() }
        return grouped
            .map { code, records in
                (
                    countryCode: code,
                    countryName: CountryResolver.localizedCountryName(for: code, language: lang),
                    cities: records.sorted {
                        if $0.visitDays != $1.visitDays { return $0.visitDays > $1.visitDays }
                        return $0.firstVisitedAt < $1.firstVisitedAt
                    }
                )
            }
            .sorted { lhs, rhs in
                if lhs.cities.count != rhs.cities.count { return lhs.cities.count > rhs.cities.count }
                return lhs.countryName < rhs.countryName
            }
    }

    private var taiwanCityLookup: [String: PlaceVisitRecord] {
        var map: [String: PlaceVisitRecord] = [:]
        for record in progress.visitedPlaces.values where record.countryCode.uppercased() == "TW" {
            if record.level == .city || record.level == .adminArea {
                let normalized = record.name.replacingOccurrences(of: "台", with: "臺")
                if let existing = map[normalized] {
                    if record.visitDays > existing.visitDays {
                        map[normalized] = record
                    }
                } else {
                    map[normalized] = record
                }
            }
        }
        return map
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: Space.xl) {
            worldMapCard
            flightSummaryCard
            countryStampWallSection
            taiwan22CitiesSection
            citiesByCountrySection
        }
        .accessibilityIdentifier("footprint_passport_view")
    }

    // MARK: - 1.5 Great-Circle Flight Summary Card

    private var flightSummaryCard: some View {
        let flightCount = progress.flights.count
        let totalKm = progress.totalFlightDistanceMeters / 1_000.0
        let formattedKm = totalKm >= 100
            ? String(format: "%.0f km", totalKm)
            : String(format: "%.1f km", totalKm)

        return VStack(alignment: .leading, spacing: Space.m) {
            HStack {
                HStack(spacing: Space.xs) {
                    Image(systemName: "airplane")
                        .font(MistType.caption)
                        .foregroundStyle(palette.accent)
                    Text(L10n.tr("跨海飛行航線", lang: lang))
                        .font(MistType.title)
                        .foregroundStyle(palette.primaryText)
                }
                Spacer()
                if let onOpenFlightLog {
                    Button {
                        MistTheme.Haptics.lightTap()
                        onOpenFlightLog()
                    } label: {
                        HStack(spacing: Space.xs) {
                            Text(L10n.tr(flightCount > 0 ? "管理航線" : "新增航線", lang: lang))
                                .font(MistType.caption.weight(.semibold))
                            Image(systemName: "chevron.right")
                                .font(.caption2.weight(.semibold))
                        }
                        .foregroundStyle(palette.accent)
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("passport_open_flight_log_button")
                }
            }

            if flightCount == 0 {
                Text(L10n.tr("手動新增或匯入飛行 CSV，即可於地圖迷霧上方繪製大圓虛線航弧，並自動點亮出發與抵達國家護照（不計入步行距離與消霧面積）。", lang: lang))
                    .font(MistType.caption)
                    .foregroundStyle(palette.secondaryText)
                    .lineSpacing(3)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                HStack(alignment: .firstTextBaseline, spacing: Space.m) {
                    Text(L10n.fmt("跨海航線 %d 趟", lang: lang, flightCount))
                        .font(MistType.headline)
                        .foregroundStyle(palette.primaryText)
                    Text("·")
                        .foregroundStyle(palette.mutedText)
                    Text(formattedKm)
                        .font(MistType.metricCompact)
                        .foregroundStyle(palette.accent)
                    Spacer()
                }

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: Space.s) {
                        ForEach(progress.flights.prefix(6)) { flight in
                            Text(flight.routeLabel)
                                .font(MistType.mono)
                                .foregroundStyle(palette.primaryText)
                                .padding(.horizontal, Space.s)
                                .padding(.vertical, 4)
                                .background(
                                    Capsule().fill(palette.elevatedSurface)
                                )
                                .overlay(
                                    Capsule().strokeBorder(palette.subtleBorder, lineWidth: 0.5)
                                )
                        }
                    }
                }
            }
        }
        .padding(Space.l)
        .background(RoundedRectangle(cornerRadius: Radius.card, style: .continuous).fill(palette.surface))
        .overlay(RoundedRectangle(cornerRadius: Radius.card, style: .continuous).strokeBorder(palette.subtleBorder, lineWidth: 0.5))
        .accessibilityIdentifier("passport_flight_summary_card")
    }

    // MARK: - 1. World Footprint Coloring Map

    private var worldMapCard: some View {
        let totalCountries = max(1, CountryResolver.shared.totalCountryCount)
        let visitedCount = progress.visitedCountryCount
        let cityCount = progress.visitedCityCount

        return VStack(alignment: .leading, spacing: Space.m) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: Space.xs) {
                    Text(L10n.tr("世界足跡地圖", lang: lang))
                        .font(MistType.title)
                        .foregroundStyle(palette.primaryText)
                    Text(L10n.tr("離線國界邊界精準判定，點亮走過的國度", lang: lang))
                        .font(MistType.caption)
                        .foregroundStyle(palette.mutedText)
                }
                Spacer(minLength: Space.xs)
                VStack(alignment: .trailing, spacing: 2) {
                    Text(L10n.fmt("%d 國", lang: lang, visitedCount))
                        .font(MistType.metric)
                        .foregroundStyle(palette.accent)
                    Text(L10n.fmt("%d 城", lang: lang, cityCount))
                        .font(MistType.caption.monospacedDigit())
                        .foregroundStyle(palette.secondaryText)
                }
                .accessibilityElement(children: .combine)
                .accessibilityLabel(L10n.fmt("已造訪 %d 個國家與地區，共 %d 座城市", lang: lang, visitedCount, cityCount))
            }

            WorldFootprintCanvas(
                shapes: CountryResolver.shared.allShapes,
                visitedISOCodes: visitedCountryCodes,
                visitedFill: palette.accent,
                unvisitedFill: palette.elevatedSurface,
                borderColor: palette.subtleBorder
            )
            .frame(maxWidth: .infinity)
            .aspectRatio(1.9, contentMode: .fit)
            .clipShape(RoundedRectangle(cornerRadius: Radius.control, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: Radius.control, style: .continuous)
                    .strokeBorder(palette.subtleBorder, lineWidth: 0.5)
            )
            .accessibilityLabel(L10n.fmt("世界足跡填色地圖，已點亮 %d 個國家，佔收錄 %d 個國家地區", lang: lang, visitedCount, totalCountries))

            HStack(spacing: Space.l) {
                HStack(spacing: Space.xs) {
                    RoundedRectangle(cornerRadius: 3)
                        .fill(palette.accent)
                        .frame(width: 12, height: 8)
                    Text(L10n.fmt("已踏足（%d）", lang: lang, visitedCount))
                        .font(MistType.caption)
                        .foregroundStyle(palette.secondaryText)
                }

                HStack(spacing: Space.xs) {
                    RoundedRectangle(cornerRadius: 3)
                        .fill(palette.elevatedSurface)
                        .overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(palette.subtleBorder, lineWidth: 0.5))
                        .frame(width: 12, height: 8)
                    Text(L10n.tr("迷霧未訪", lang: lang))
                        .font(MistType.caption)
                        .foregroundStyle(palette.mutedText)
                }
                Spacer()

                if let onOpenPoster {
                    Button {
                        MistTheme.Haptics.lightTap()
                        onOpenPoster()
                    } label: {
                        HStack(spacing: Space.xs) {
                            Image(systemName: "photo.artframe")
                                .font(MistType.caption)
                            Text(L10n.tr("9:16 足跡海報", lang: lang))
                                .font(MistType.caption.weight(.semibold))
                        }
                        .foregroundStyle(palette.accent)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(L10n.tr("開啟 9 比 16 足跡海報分享", lang: lang))
                    .accessibilityIdentifier("passport_open_poster_button")
                }
            }
        }
        .padding(Space.l)
        .background(RoundedRectangle(cornerRadius: Radius.card, style: .continuous).fill(palette.surface))
        .overlay(RoundedRectangle(cornerRadius: Radius.card, style: .continuous).strokeBorder(palette.subtleBorder, lineWidth: 0.5))
    }

    // MARK: - 2. Country Cinnabar Seal Wall

    private var countryStampWallSection: some View {
        VStack(alignment: .leading, spacing: Space.m) {
            HStack {
                Text(L10n.tr("國家朱印牆", lang: lang))
                    .font(MistType.title)
                    .foregroundStyle(palette.primaryText)
                Spacer()
                Text(L10n.fmt("%d 枚印章", lang: lang, progress.visitedCountries.count))
                    .font(MistType.metricCompact)
                    .foregroundStyle(palette.accent)
            }

            if progress.visitedCountries.isEmpty {
                emptyPassportCard(
                    icon: "seal",
                    title: L10n.tr("尚未蓋下第一枚國家朱印", lang: lang),
                    message: L10n.tr("開啟真實探索或匯入 GPX／CSV 軌跡，系統將以離線國界資料自動落印您造訪過的每個國家。", lang: lang)
                )
            } else {
                LazyVGrid(
                    columns: [
                        GridItem(.flexible(), spacing: Space.m),
                        GridItem(.flexible(), spacing: Space.m),
                        GridItem(.flexible(), spacing: Space.m)
                    ],
                    spacing: Space.m
                ) {
                    ForEach(progress.visitedCountries) { country in
                        let locCountry = CountryResolver.localizedCountryName(for: country.countryCode, language: lang)
                        let dateStr = shortDateText(country.firstVisitedAt)
                        Button {
                            MistTheme.Haptics.lightTap()
                            onFlyToCoordinate?(country.sampleCoordinate)
                        } label: {
                            VStack(spacing: Space.s) {
                                CinnabarSealView(
                                    titleTop: String(locCountry.prefix(4)),
                                    titleBottom: country.countryCode,
                                    grade: .passportStamp,
                                    size: 56,
                                    animateDrop: false
                                )

                                Text(locCountry)
                                    .font(MistType.headline)
                                    .foregroundStyle(palette.primaryText)
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.8)

                                Text(dateStr)
                                    .font(MistType.mono)
                                    .foregroundStyle(palette.mutedText)
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.8)

                                Text(L10n.fmt("造訪 %d 天", lang: lang, country.visitDays))
                                    .font(MistType.caption.monospacedDigit())
                                    .foregroundStyle(palette.accent)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, Space.m)
                            .padding(.horizontal, Space.s)
                            .background(RoundedRectangle(cornerRadius: Radius.card, style: .continuous).fill(palette.surface))
                            .overlay(RoundedRectangle(cornerRadius: Radius.card, style: .continuous).strokeBorder(palette.subtleBorder, lineWidth: 0.5))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(L10n.fmt("%@國家朱印，首訪於 %@，累計造訪 %d 天", lang: lang, locCountry, dateStr, country.visitDays))
                    }
                }
            }
        }
    }

    // MARK: - 3. Taiwan 22 Counties/Cities Mastery Grid

    private var taiwan22CitiesSection: some View {
        let lookup = taiwanCityLookup
        let visitedCount = progress.taiwanVisitedCityCount
        let total = ExplorerProgress.taiwan22Cities.count
        let ratio = total > 0 ? Double(visitedCount) / Double(total) : 0

        return VStack(alignment: .leading, spacing: Space.m) {
            HStack {
                Text(L10n.tr("臺灣 22 縣市制霸", lang: lang))
                    .font(MistType.title)
                    .foregroundStyle(palette.primaryText)
                Spacer()
                Text("\(visitedCount) / \(total)")
                    .font(MistType.metricCompact)
                    .foregroundStyle(palette.accent)
                    .accessibilityLabel(L10n.fmt("臺灣已造訪 %d 個縣市，共 %d 個", lang: lang, visitedCount, total))
            }

            VStack(alignment: .leading, spacing: Space.m) {
                GeometryReader { proxy in
                    ZStack(alignment: .leading) {
                        Capsule().fill(palette.mistVeil)
                        Capsule()
                            .fill(palette.accent)
                            .frame(width: max(visitedCount > 0 ? 6 : 0, proxy.size.width * ratio))
                    }
                }
                .frame(height: 5)

                LazyVGrid(
                    columns: [
                        GridItem(.flexible(), spacing: Space.s),
                        GridItem(.flexible(), spacing: Space.s),
                        GridItem(.flexible(), spacing: Space.s)
                    ],
                    spacing: Space.s
                ) {
                    ForEach(ExplorerProgress.taiwan22Cities, id: \.self) { cityName in
                        let record = lookup[cityName]
                        let isVisited = record != nil
                        let displayCity = L10n.tr(cityName, lang: lang)
                        Button {
                            if let record {
                                MistTheme.Haptics.lightTap()
                                onFlyToCoordinate?(record.sampleCoordinate)
                            }
                        } label: {
                            HStack(spacing: Space.xs) {
                                Circle()
                                    .fill(isVisited ? palette.secondaryAccent : palette.mistVeil)
                                    .frame(width: 6, height: 6)
                                Text(displayCity)
                                    .font(MistType.caption.weight(isVisited ? .semibold : .regular))
                                    .foregroundStyle(isVisited ? palette.primaryText : palette.mutedText)
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.8)
                                Spacer(minLength: 0)
                                if let record {
                                    Text(L10n.fmt("%d天", lang: lang, record.visitDays))
                                        .font(MistType.caption.monospacedDigit())
                                        .foregroundStyle(palette.accent)
                                }
                            }
                            .padding(.horizontal, Space.s)
                            .padding(.vertical, Space.s)
                            .background(
                                RoundedRectangle(cornerRadius: Radius.control, style: .continuous)
                                    .fill(isVisited ? palette.accent.opacity(0.10) : palette.elevatedSurface)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: Radius.control, style: .continuous)
                                    .strokeBorder(isVisited ? palette.accent.opacity(0.40) : palette.subtleBorder, lineWidth: 0.5)
                            )
                        }
                        .buttonStyle(.plain)
                        .disabled(!isVisited)
                        .accessibilityLabel(isVisited ? L10n.fmt("%@，已造訪 %d 天", lang: lang, displayCity, record?.visitDays ?? 1) : L10n.fmt("%@，尚未踏足", lang: lang, displayCity))
                    }
                }
            }
            .padding(Space.l)
            .background(RoundedRectangle(cornerRadius: Radius.card, style: .continuous).fill(palette.surface))
            .overlay(RoundedRectangle(cornerRadius: Radius.card, style: .continuous).strokeBorder(palette.subtleBorder, lineWidth: 0.5))
        }
    }

    // MARK: - 4. Visited Cities Grouped by Country

    private var citiesByCountrySection: some View {
        let groups = citiesGroupedByCountry

        return VStack(alignment: .leading, spacing: Space.m) {
            HStack {
                Text(L10n.tr("城市足跡清單", lang: lang))
                    .font(MistType.title)
                    .foregroundStyle(palette.primaryText)
                Spacer()
                Text(L10n.fmt("%d 座城市", lang: lang, progress.visitedCityCount))
                    .font(MistType.metricCompact)
                    .foregroundStyle(palette.accent)
            }

            if groups.isEmpty {
                emptyPassportCard(
                    icon: "building.2",
                    title: L10n.tr("尚未辨識造訪城市", lang: lang),
                    message: L10n.tr("保持「設定 → 城市反查定位」開啟，走入新區域時系統會在背景限流反查並歸納每一座您到訪的城市。", lang: lang)
                )
            } else {
                VStack(spacing: Space.m) {
                    ForEach(groups, id: \.countryCode) { group in
                        VStack(alignment: .leading, spacing: 0) {
                            HStack {
                                Text(group.countryName)
                                    .font(MistType.headline)
                                    .foregroundStyle(palette.primaryText)
                                Spacer()
                                Text(L10n.fmt("%d 座城市", lang: lang, group.cities.count))
                                    .font(MistType.caption)
                                    .foregroundStyle(palette.accent)
                            }
                            .padding(.vertical, Space.m)

                            ForEach(Array(group.cities.enumerated()), id: \.element.id) { idx, city in
                                let dateStr = shortDateText(city.firstVisitedAt)
                                let displayCityName = city.countryCode.uppercased() == "TW" ? L10n.tr(city.name, lang: lang) : city.name
                                Divider().overlay(palette.subtleBorder)
                                Button {
                                    MistTheme.Haptics.lightTap()
                                    onFlyToCoordinate?(city.sampleCoordinate)
                                } label: {
                                    HStack(spacing: Space.m) {
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(displayCityName)
                                                .font(MistType.body.weight(.medium))
                                                .foregroundStyle(palette.primaryText)
                                            Text(L10n.fmt("首訪 %@", lang: lang, dateStr))
                                                .font(MistType.mono)
                                                .foregroundStyle(palette.mutedText)
                                        }
                                        Spacer()
                                        Text(L10n.fmt("%d 天", lang: lang, city.visitDays))
                                            .font(MistType.metricCompact)
                                            .foregroundStyle(palette.accent)
                                        Image(systemName: "chevron.right")
                                            .font(MistType.caption)
                                            .foregroundStyle(palette.mutedText)
                                    }
                                    .padding(.vertical, Space.m)
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel(L10n.fmt("%@ %@，首訪於 %@，累計造訪 %d 天", lang: lang, group.countryName, displayCityName, dateStr, city.visitDays))
                            }
                        }
                        .padding(.horizontal, Space.l)
                        .background(RoundedRectangle(cornerRadius: Radius.card, style: .continuous).fill(palette.surface))
                        .overlay(RoundedRectangle(cornerRadius: Radius.card, style: .continuous).strokeBorder(palette.subtleBorder, lineWidth: 0.5))
                    }
                }
            }
        }
    }

    private func emptyPassportCard(icon: String, title: String, message: String) -> some View {
        VStack(spacing: Space.m) {
            Image(systemName: icon)
                .font(MistType.display)
                .foregroundStyle(palette.mutedText)
            Text(title)
                .font(MistType.title)
                .foregroundStyle(palette.primaryText)
            Text(message)
                .font(MistType.body)
                .foregroundStyle(palette.secondaryText)
                .multilineTextAlignment(.center)
                .lineSpacing(4)
        }
        .padding(Space.xl)
        .frame(maxWidth: .infinity)
        .background(RoundedRectangle(cornerRadius: Radius.card, style: .continuous).fill(palette.surface))
        .overlay(RoundedRectangle(cornerRadius: Radius.card, style: .continuous).strokeBorder(palette.subtleBorder, lineWidth: 0.5))
    }
}

/// 離線世界國界填色地圖畫布（使用 `CountryResolver.shared.allShapes` 簡化多邊形）
public struct WorldFootprintCanvas: View {
    public let shapes: [CountryPolygonShape]
    public let visitedISOCodes: Set<String>
    public let visitedFill: Color
    public let unvisitedFill: Color
    public let borderColor: Color

    public init(
        shapes: [CountryPolygonShape],
        visitedISOCodes: Set<String>,
        visitedFill: Color,
        unvisitedFill: Color,
        borderColor: Color
    ) {
        self.shapes = shapes
        self.visitedISOCodes = visitedISOCodes
        self.visitedFill = visitedFill
        self.unvisitedFill = unvisitedFill
        self.borderColor = borderColor
    }

    public var body: some View {
        Canvas { context, size in
            // Crop below -58°S (Antarctica) so inhabited continents occupy the frame generously.
            let minLat = -58.0
            let maxLat = 84.0
            let latSpan = maxLat - minLat

            func project(_ coord: GeoCoordinate) -> CGPoint {
                let clampedLat = min(maxLat, max(minLat, coord.latitude))
                let x = ((coord.longitude + 180.0) / 360.0) * size.width
                let y = ((maxLat - clampedLat) / latSpan) * size.height
                return CGPoint(x: x, y: y)
            }

            for shape in shapes {
                let isVisited = visitedISOCodes.contains(shape.isoCode.uppercased())
                var compoundPath = Path()
                for polygon in shape.polygons {
                    for ring in polygon where ring.count >= 3 {
                        var ringPath = Path()
                        var prevLon = ring[0].longitude
                        ringPath.move(to: project(ring[0]))
                        for pt in ring.dropFirst() {
                            // Break lines across the antimeridian (±180°) to prevent horizontal artifacts.
                            if abs(pt.longitude - prevLon) > 180.0 {
                                ringPath.move(to: project(pt))
                            } else {
                                ringPath.addLine(to: project(pt))
                            }
                            prevLon = pt.longitude
                        }
                        ringPath.closeSubpath()
                        compoundPath.addPath(ringPath)
                    }
                }

                context.fill(
                    compoundPath,
                    with: .color(isVisited ? visitedFill : unvisitedFill),
                    style: FillStyle(eoFill: true)
                )
                context.stroke(
                    compoundPath,
                    with: .color(borderColor),
                    lineWidth: 0.5
                )
            }
        }
    }
}
