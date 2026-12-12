import MistCore
import SwiftUI
import UniformTypeIdentifiers

/// 跨海飛行大圓航線管理 Sheet（克制博物館風：手動選擇全球 41 座機場、CSV 匯入、範例跨洲航線、安全確認刪除）
public struct FlightLogSheet: View {
    private enum PickerTarget: Identifiable {
        case departure
        case arrival

        var id: Int { self == .departure ? 0 : 1 }
    }

    @ObservedObject var viewModel: AppViewModel
    @Environment(\.mistPalette) private var palette
    @Environment(\.mistLanguage) private var lang
    @Environment(\.dismiss) private var dismiss

    @State private var departureAirport: Airport = AirportCatalog.airport(code: "TPE") ?? AirportCatalog.all[0]
    @State private var arrivalAirport: Airport = AirportCatalog.airport(code: "NRT") ?? AirportCatalog.all[min(7, AirportCatalog.all.count - 1)]
    @State private var flightDate: Date = Date()
    @State private var flightNumber: String = ""
    @State private var activeAirportPicker: PickerTarget?
    @State private var isImportingCSV: Bool = false
    @State private var statusBanner: (message: String, isError: Bool)?
    @State private var pendingDeleteFlight: FlightRecord?

    public init(viewModel: AppViewModel) {
        self.viewModel = viewModel
    }

    private func formattedDate(_ date: Date) -> String {
        let f = DateFormatter()
        f.locale = lang.locale
        f.dateFormat = "yyyy/MM/dd"
        return f.string(from: date)
    }

    private var sortedFlights: [FlightRecord] {
        viewModel.progress.flights.sorted { $0.flightDate > $1.flightDate }
    }

    private var totalKmText: String {
        let km = viewModel.progress.totalFlightDistanceMeters / 1_000.0
        return km >= 100 ? String(format: "%.0f km", km) : String(format: "%.1f km", km)
    }

    public var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Space.xl) {
                    overviewCard
                    manualAddSection
                    csvImportSection
                    recordedFlightsSection
                }
                .padding(.horizontal, Space.l)
                .padding(.top, Space.m)
                .padding(.bottom, Space.xl)
            }
            .background(palette.backgroundMid.ignoresSafeArea())
            .navigationTitle(L10n.tr("飛行大圓航線", lang: lang))
            .navigationBarTitleDisplayMode(.inline)
            .toolbarColorScheme(palette.isDark ? .dark : .light, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(L10n.tr("完成", lang: lang)) { dismiss() }
                        .foregroundStyle(palette.accent)
                        .fontWeight(.semibold)
                        .accessibilityIdentifier("flight_log_done_button")
                }
            }
            .sheet(item: $activeAirportPicker) { target in
                AirportSearchPickerSheet(
                    title: target == .departure ? L10n.tr("選擇出發機場", lang: lang) : L10n.tr("選擇抵達機場", lang: lang),
                    selectedCode: target == .departure ? departureAirport.code : arrivalAirport.code,
                    onSelect: { airport in
                        if target == .departure {
                            departureAirport = airport
                        } else {
                            arrivalAirport = airport
                        }
                    }
                )
                .environment(\.mistPalette, palette)
                .environment(\.mistLanguage, lang)
                .environment(\.locale, lang.locale)
                .preferredColorScheme(viewModel.appearanceMode.colorScheme)
                .tint(palette.accent)
            }
            .fileImporter(
                isPresented: $isImportingCSV,
                allowedContentTypes: [.commaSeparatedText, .plainText, .data],
                allowsMultipleSelection: false
            ) { result in
                handleCSVImport(result)
            }
            .confirmationDialog(
                L10n.tr("確定刪除此筆飛行航線？", lang: lang),
                isPresented: Binding(
                    get: { pendingDeleteFlight != nil },
                    set: { if !$0 { pendingDeleteFlight = nil } }
                ),
                titleVisibility: .visible
            ) {
                if let target = pendingDeleteFlight {
                    Button(L10n.fmt("刪除 %@", lang: lang, target.routeLabel), role: .destructive) {
                        viewModel.deleteFlight(id: target.id)
                        pendingDeleteFlight = nil
                    }
                }
                Button(L10n.tr("取消", lang: lang), role: .cancel) {
                    pendingDeleteFlight = nil
                }
            } message: {
                Text(L10n.tr("刪除後將自地圖移除此段大圓航弧（不影響已消除的地面迷霧與步行紀錄）。", lang: lang))
            }
        }
    }

    // MARK: - Overview Card

    private var overviewCard: some View {
        VStack(alignment: .leading, spacing: Space.m) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: Space.xs) {
                    Text(L10n.tr("累計跨海飛行", lang: lang))
                        .font(MistType.caption)
                        .foregroundStyle(palette.secondaryText)
                    HStack(alignment: .firstTextBaseline, spacing: Space.s) {
                        Text(L10n.fmt("%d 趟", lang: lang, viewModel.progress.flights.count))
                            .font(MistType.metric)
                            .foregroundStyle(palette.primaryText)
                        Text("·")
                            .foregroundStyle(palette.mutedText)
                        Text(totalKmText)
                            .font(MistType.metric)
                            .foregroundStyle(palette.accent)
                    }
                }
                Spacer()
                Image(systemName: "airplane")
                    .font(MistType.title)
                    .foregroundStyle(palette.accent)
            }

            Text(L10n.tr("飛行航線以球面大圓虛線繪製於迷霧層上方，並自動點亮出發與抵達國家護照；不會清除地面迷霧或灌水步行里程。", lang: lang))
                .font(MistType.caption)
                .foregroundStyle(palette.mutedText)
                .lineSpacing(3.5)
                .fixedSize(horizontal: false, vertical: true)

            if let statusBanner {
                Divider().overlay(palette.subtleBorder)
                HStack(spacing: Space.s) {
                    Image(systemName: statusBanner.isError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                        .font(MistType.caption)
                        .foregroundStyle(statusBanner.isError ? palette.sealColor : palette.accent)
                    Text(statusBanner.message)
                        .font(MistType.caption)
                        .foregroundStyle(palette.primaryText)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .padding(Space.l)
        .background(RoundedRectangle(cornerRadius: Radius.card, style: .continuous).fill(palette.surface))
        .overlay(RoundedRectangle(cornerRadius: Radius.card, style: .continuous).strokeBorder(palette.subtleBorder, lineWidth: 0.5))
    }

    // MARK: - Manual Entry Section

    private var manualAddSection: some View {
        let previewKm = departureAirport.coordinate.distance(to: arrivalAirport.coordinate) / 1_000.0
        let isSameAirport = departureAirport.code == arrivalAirport.code

        return VStack(alignment: .leading, spacing: Space.s) {
            Text(L10n.tr("手動新增航線", lang: lang))
                .font(MistType.title)
                .foregroundStyle(palette.primaryText)

            VStack(alignment: .leading, spacing: Space.m) {
                HStack(spacing: Space.s) {
                    airportTileButton(
                        label: L10n.tr("出發", lang: lang),
                        airport: departureAirport,
                        identifier: "flight_departure_picker_button"
                    ) {
                        activeAirportPicker = .departure
                    }

                    Button {
                        MistTheme.Haptics.lightTap()
                        let temp = departureAirport
                        departureAirport = arrivalAirport
                        arrivalAirport = temp
                    } label: {
                        Image(systemName: "arrow.left.arrow.right")
                            .font(MistType.caption.weight(.semibold))
                            .foregroundStyle(palette.accent)
                            .frame(width: 34, height: 34)
                            .background(Circle().fill(palette.elevatedSurface))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(L10n.tr("對調出發與抵達機場", lang: lang))

                    airportTileButton(
                        label: L10n.tr("抵達", lang: lang),
                        airport: arrivalAirport,
                        identifier: "flight_arrival_picker_button"
                    ) {
                        activeAirportPicker = .arrival
                    }
                }

                Divider().overlay(palette.subtleBorder)

                DatePicker(
                    L10n.tr("搭乘日期", lang: lang),
                    selection: $flightDate,
                    displayedComponents: .date
                )
                .font(MistType.body)
                .foregroundStyle(palette.primaryText)
                .tint(palette.accent)

                TextField(
                    L10n.tr("航班編號（選填，例如 JX802）", lang: lang),
                    text: $flightNumber
                )
                .font(MistType.body)
                .textInputAutocapitalization(.characters)
                .padding(.horizontal, Space.m)
                .padding(.vertical, Space.s + 2)
                .background(
                    RoundedRectangle(cornerRadius: Radius.control, style: .continuous)
                        .fill(palette.elevatedSurface)
                )

                HStack {
                    Text(L10n.fmt("大圓航距約 %.0f km", lang: lang, previewKm))
                        .font(MistType.caption.monospacedDigit())
                        .foregroundStyle(palette.secondaryText)
                    Spacer()
                }

                Button {
                    let trimmedNum = flightNumber.trimmingCharacters(in: .whitespacesAndNewlines)
                    viewModel.addFlight(
                        from: departureAirport,
                        to: arrivalAirport,
                        date: flightDate,
                        flightNumber: trimmedNum.isEmpty ? nil : trimmedNum
                    )
                    flightNumber = ""
                    statusBanner = (
                        L10n.fmt("已新增 %1$@ ✈ %2$@（%.0f km）並點亮起降護照。", lang: lang, departureAirport.code, arrivalAirport.code, previewKm),
                        false
                    )
                } label: {
                    HStack(spacing: Space.s) {
                        Image(systemName: "plus.circle.fill")
                            .font(MistType.headline)
                        Text(L10n.tr("新增飛行航線", lang: lang))
                            .font(MistType.headline)
                    }
                    .foregroundStyle(palette.accentForeground)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, Space.m)
                    .background(
                        RoundedRectangle(cornerRadius: Radius.control, style: .continuous)
                            .fill(isSameAirport ? palette.mutedText : palette.accent)
                    )
                }
                .buttonStyle(.plain)
                .disabled(isSameAirport)
                .accessibilityIdentifier("flight_add_confirm_button")
            }
            .padding(Space.l)
            .background(RoundedRectangle(cornerRadius: Radius.card, style: .continuous).fill(palette.surface))
            .overlay(RoundedRectangle(cornerRadius: Radius.card, style: .continuous).strokeBorder(palette.subtleBorder, lineWidth: 0.5))
        }
    }

    private func airportTileButton(
        label: String,
        airport: Airport,
        identifier: String,
        action: @escaping () -> Void
    ) -> some View {
        Button {
            MistTheme.Haptics.lightTap()
            action()
        } label: {
            VStack(alignment: .leading, spacing: 2) {
                Text(label)
                    .font(MistType.caption)
                    .foregroundStyle(palette.mutedText)
                Text(airport.code)
                    .font(MistType.metric)
                    .foregroundStyle(palette.accent)
                Text(airport.city)
                    .font(MistType.caption)
                    .foregroundStyle(palette.primaryText)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(Space.m)
            .background(
                RoundedRectangle(cornerRadius: Radius.control, style: .continuous)
                    .fill(palette.elevatedSurface)
            )
            .overlay(
                RoundedRectangle(cornerRadius: Radius.control, style: .continuous)
                    .strokeBorder(palette.subtleBorder, lineWidth: 0.5)
            )
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(label) \(airport.code) \(airport.name)")
        .accessibilityIdentifier(identifier)
    }

    // MARK: - CSV Import Section

    private var csvImportSection: some View {
        VStack(alignment: .leading, spacing: Space.s) {
            Text(L10n.tr("匯入飛行 CSV", lang: lang))
                .font(MistType.title)
                .foregroundStyle(palette.primaryText)

            VStack(spacing: Space.m) {
                Button {
                    MistTheme.Haptics.lightTap()
                    isImportingCSV = true
                } label: {
                    HStack(spacing: Space.s) {
                        Image(systemName: "doc.badge.plus")
                            .foregroundStyle(palette.accent)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(L10n.tr("從檔案匯入飛行 CSV", lang: lang))
                                .font(MistType.body.weight(.semibold))
                                .foregroundStyle(palette.primaryText)
                            Text(L10n.tr("支援 IATA 代碼（departure,arrival,date）或起降經緯度欄位", lang: lang))
                                .font(MistType.caption)
                                .foregroundStyle(palette.secondaryText)
                        }
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(MistType.caption)
                            .foregroundStyle(palette.mutedText)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("flight_import_csv_button")

                Divider().overlay(palette.subtleBorder)

                Button {
                    let added = viewModel.importSampleFlightsCSV()
                    statusBanner = (
                        L10n.fmt("已匯入 %d 趟範例跨國航線（TPE → NRT → CDG → FCO），已於地圖繪製大圓虛線航弧。", lang: lang, added),
                        false
                    )
                } label: {
                    HStack(spacing: Space.s) {
                        Image(systemName: "sparkles")
                            .foregroundStyle(palette.accent)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(L10n.tr("匯入範例跨國航線（TPE→NRT→CDG→FCO）", lang: lang))
                                .font(MistType.body.weight(.semibold))
                                .foregroundStyle(palette.accent)
                            Text(L10n.tr("一鍵體驗跨洲大圓虛線航弧與台、日、法、義護照朱印", lang: lang))
                                .font(MistType.caption)
                                .foregroundStyle(palette.secondaryText)
                        }
                        Spacer()
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("flight_import_sample_button")
            }
            .padding(Space.l)
            .background(RoundedRectangle(cornerRadius: Radius.card, style: .continuous).fill(palette.surface))
            .overlay(RoundedRectangle(cornerRadius: Radius.card, style: .continuous).strokeBorder(palette.subtleBorder, lineWidth: 0.5))
        }
    }

    // MARK: - Recorded Flights List

    private var recordedFlightsSection: some View {
        let items = sortedFlights

        return VStack(alignment: .leading, spacing: Space.s) {
            HStack {
                Text(L10n.tr("已記錄航線", lang: lang))
                    .font(MistType.title)
                    .foregroundStyle(palette.primaryText)
                Spacer()
                Text(L10n.fmt("%d 趟", lang: lang, items.count))
                    .font(MistType.caption.monospacedDigit())
                    .foregroundStyle(palette.accent)
            }

            if items.isEmpty {
                VStack(spacing: Space.s) {
                    Image(systemName: "airplane.circle")
                        .font(MistType.title)
                        .foregroundStyle(palette.mutedText)
                    Text(L10n.tr("尚未記錄任何飛行航線", lang: lang))
                        .font(MistType.body)
                        .foregroundStyle(palette.secondaryText)
                }
                .frame(maxWidth: .infinity)
                .padding(Space.xl)
                .background(RoundedRectangle(cornerRadius: Radius.card, style: .continuous).fill(palette.surface))
                .overlay(RoundedRectangle(cornerRadius: Radius.card, style: .continuous).strokeBorder(palette.subtleBorder, lineWidth: 0.5))
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(items.enumerated()), id: \.element.id) { index, flight in
                        HStack(spacing: Space.m) {
                            Button {
                                MistTheme.Haptics.lightTap()
                                dismiss()
                                viewModel.flyToCoordinate(flight.arrivalCoordinate)
                            } label: {
                                VStack(alignment: .leading, spacing: 3) {
                                    HStack(spacing: Space.s) {
                                        Text(flight.routeLabel)
                                            .font(MistType.headline.monospaced())
                                            .foregroundStyle(palette.primaryText)
                                        if let num = flight.flightNumber, !num.isEmpty {
                                            Text(num)
                                                .font(MistType.caption)
                                                .foregroundStyle(palette.accent)
                                                .padding(.horizontal, 6)
                                                .padding(.vertical, 1)
                                                .background(Capsule().fill(palette.accent.opacity(0.12)))
                                        }
                                    }

                                    Text("\(flight.departureName) → \(flight.arrivalName)")
                                        .font(MistType.caption)
                                        .foregroundStyle(palette.secondaryText)
                                        .lineLimit(1)

                                    HStack(spacing: Space.s) {
                                        Text(formattedDate(flight.flightDate))
                                            .font(MistType.mono)
                                            .foregroundStyle(palette.mutedText)
                                        Text("·")
                                            .foregroundStyle(palette.mutedText)
                                        Text(String(format: "%.0f km", flight.greatCircleDistanceMeters / 1_000.0))
                                            .font(MistType.caption.monospacedDigit())
                                            .foregroundStyle(palette.accent)
                                    }
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)

                            Button {
                                MistTheme.Haptics.lightTap()
                                pendingDeleteFlight = flight
                            } label: {
                                Image(systemName: "trash")
                                    .font(MistType.caption)
                                    .foregroundStyle(palette.mutedText)
                                    .frame(width: 32, height: 32)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(L10n.fmt("刪除航線 %@", lang: lang, flight.routeLabel))
                        }
                        .padding(.vertical, Space.m)

                        if index < items.count - 1 {
                            Divider().overlay(palette.subtleBorder)
                        }
                    }
                }
                .padding(.horizontal, Space.l)
                .background(RoundedRectangle(cornerRadius: Radius.card, style: .continuous).fill(palette.surface))
                .overlay(RoundedRectangle(cornerRadius: Radius.card, style: .continuous).strokeBorder(palette.subtleBorder, lineWidth: 0.5))
            }
        }
    }

    private func handleCSVImport(_ result: Result<[URL], Error>) {
        switch result {
        case .failure(let error):
            statusBanner = (error.localizedDescription, true)
        case .success(let urls):
            guard let url = urls.first else { return }
            let accessed = url.startAccessingSecurityScopedResource()
            defer { if accessed { url.stopAccessingSecurityScopedResource() } }
            do {
                let data = try Data(contentsOf: url)
                let count = try viewModel.importFlightCSVData(data)
                statusBanner = (L10n.fmt("成功匯入 %d 趟飛行航線並同步點亮護照。", lang: lang, count), false)
            } catch {
                statusBanner = (error.localizedDescription, true)
            }
        }
    }
}

// MARK: - Searchable Global Airport Picker Sheet

private struct AirportSearchPickerSheet: View {
    @Environment(\.mistPalette) private var palette
    @Environment(\.mistLanguage) private var lang
    @Environment(\.dismiss) private var dismiss

    let title: String
    let selectedCode: String
    let onSelect: (Airport) -> Void

    @State private var searchText: String = ""

    private var filteredAirports: [Airport] {
        AirportCatalog.search(searchText)
    }

    var body: some View {
        NavigationStack {
            List {
                ForEach(filteredAirports) { airport in
                    Button {
                        MistTheme.Haptics.lightTap()
                        onSelect(airport)
                        dismiss()
                    } label: {
                        HStack(spacing: Space.m) {
                            Text(airport.code)
                                .font(MistType.metricCompact.monospaced())
                                .foregroundStyle(palette.accent)
                                .frame(width: 46, alignment: .leading)

                            VStack(alignment: .leading, spacing: 2) {
                                Text(airport.name)
                                    .font(MistType.body.weight(.medium))
                                    .foregroundStyle(palette.primaryText)
                                Text("\(airport.city) · \(airport.countryCode)")
                                    .font(MistType.caption)
                                    .foregroundStyle(palette.secondaryText)
                            }

                            Spacer()

                            if airport.code == selectedCode {
                                Image(systemName: "checkmark")
                                    .font(MistType.caption.weight(.bold))
                                    .foregroundStyle(palette.accent)
                            }
                        }
                    }
                    .listRowBackground(palette.surface)
                }
            }
            .listStyle(.insetGrouped)
            .scrollContentBackground(.hidden)
            .background(palette.backgroundMid.ignoresSafeArea())
            .searchable(text: $searchText, prompt: L10n.tr("搜尋機場代碼、城市或國家（如 TPE、東京）", lang: lang))
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbarColorScheme(palette.isDark ? .dark : .light, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(L10n.tr("關閉", lang: lang)) { dismiss() }
                        .foregroundStyle(palette.accent)
                }
            }
        }
    }
}
