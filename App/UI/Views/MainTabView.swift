import MistCore
import SwiftUI

/// 主容器視圖（克制博物館：單一強調色 Tab Bar、淡色選中膠囊、去漸層、Dynamic Type）
public struct MainTabView: View {
    @ObservedObject var viewModel: AppViewModel
    @Environment(\.mistPalette) private var palette
    @Environment(\.mistLanguage) private var lang
    @Namespace private var tabNamespace

    public init(viewModel: AppViewModel) {
        self.viewModel = viewModel
    }

    public var body: some View {
        ZStack(alignment: .bottom) {
            ZStack {
                // Keep ExploreView permanently alive so switching tabs never destroys MKMapView or resets zoom.
                ExploreView(viewModel: viewModel)
                    .opacity(viewModel.selectedTab == .explore ? 1 : 0)
                    .allowsHitTesting(viewModel.selectedTab == .explore)
                    .accessibilityHidden(viewModel.selectedTab != .explore)

                if viewModel.selectedTab == .atlas {
                    HeritageAtlasView(
                        progress: viewModel.progress,
                        landmarks: viewModel.landmarks,
                        hotspots: viewModel.cachedTopRevisitedHotspots,
                        regionReport: viewModel.cachedRegionReport,
                        eraCoverage: viewModel.cachedEraCoverage,
                        timelineSummary: viewModel.cachedTimelineSummary,
                        journeys: viewModel.storedJourneys,
                        initialSection: viewModel.atlasInitialSection,
                        dailyHistoryScope: viewModel.dailyHistoryScope,
                        currentCoordinate: viewModel.locationService.currentCoordinate,
                        onSelectDailyHistoryScope: { scope in
                            viewModel.setDailyHistoryScope(scope)
                        },
                        onSelectLandmark: { landmark in
                            viewModel.openLandmarkStory(landmark)
                        },
                        onFlyToLandmark: { landmark in
                            viewModel.flyToLandmark(landmark)
                        },
                        onFlyToCoordinate: { coordinate in
                            viewModel.flyToCoordinate(coordinate)
                        },
                        onToggleWishlist: { landmark in
                            viewModel.toggleWishlist(landmarkID: landmark.id)
                        },
                        onDeleteJourney: { id in
                            viewModel.deleteStoredJourney(id: id)
                        }
                    )
                } else if viewModel.selectedTab == .achievements {
                    AchievementsView(
                        progress: viewModel.progress,
                        landmarks: viewModel.landmarks,
                        medals: viewModel.medals,
                        recapEntries: viewModel.recapEntries,
                        hasUnreadRecap: viewModel.hasUnreadRecap,
                        onSelectCertificate: { certificate in
                            viewModel.openCertificate(certificate)
                        },
                        onOpenRecap: { entry in
                            viewModel.openRecapExhibition(entry)
                        },
                        onFlyToCoordinate: { coordinate in
                            viewModel.flyToCoordinate(coordinate)
                        },
                        onOpenPoster: {
                            viewModel.isFootprintPosterPresented = true
                        },
                        onOpenFlightLog: {
                            viewModel.isFlightLogPresented = true
                        }
                    )
                } else if viewModel.selectedTab == .settings {
                    DataManagementSheet(viewModel: viewModel, isEmbeddedInTab: true)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            floatingTabBar
                .padding(.horizontal, Space.l)
                .padding(.bottom, Space.s)

            if let origin = viewModel.activePlaceOriginToast {
                placeOriginDiscoveredToast(origin)
                    .padding(.horizontal, Space.l)
                    .padding(.bottom, placeOriginToastBottomPadding)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                    .zIndex(19)
            }

            if let medal = viewModel.activeMedalToast {
                medalEarnedToast(medal)
                    .padding(.horizontal, Space.l)
                    .padding(.bottom, viewModel.persistenceErrorMessage == nil ? 80 : 148)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                    .zIndex(20)
            }

            if let errorMessage = viewModel.persistenceErrorMessage {
                persistenceErrorBanner(errorMessage)
                    .padding(.horizontal, Space.l)
                    .padding(.bottom, 80)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                    .zIndex(22)
            }

            if let item = viewModel.currentUnlockItem {
                LandmarkUnlockOverlay(
                    landmark: item.landmark,
                    certificate: item.certificate,
                    queueIndex: viewModel.currentUnlockQueueIndex,
                    queueTotal: max(1, viewModel.currentBatchTotal),
                    onReadStory: {
                        viewModel.readStoryFromCurrentUnlock()
                    },
                    onViewCertificate: {
                        viewModel.viewCertificateFromCurrentUnlock()
                    },
                    onDismiss: {
                        withAnimation(.easeOut(duration: 0.22)) {
                            viewModel.dismissCurrentUnlock()
                        }
                    }
                )
                .id(item.id)
                .transition(.opacity)
                .zIndex(30)
            }
        }
        .sheet(item: $viewModel.selectedStoryLandmark) { landmark in
            LandmarkStorySheet(
                landmark: landmark,
                unlockRecord: viewModel.progress.unlockedLandmarks[landmark.id],
                unlockStage: viewModel.unlockStage(for: landmark.id),
                visitCount: viewModel.visitCount(for: landmark.id),
                certificate: viewModel.certificate(forLandmarkID: landmark.id),
                isWishlisted: viewModel.isWishlisted(landmark.id),
                existingNote: viewModel.note(for: landmark.id),
                isSpeechSpeakingThisLandmark: viewModel.speechService.isSpeaking && viewModel.speechService.speakingLandmarkID == landmark.id,
                isSpeechPaused: viewModel.speechService.isPaused,
                onToggleWishlist: {
                    viewModel.toggleWishlist(landmarkID: landmark.id)
                },
                onSaveNote: { content, mood in
                    viewModel.saveNote(for: landmark.id, content: content, mood: mood)
                },
                onDeleteNote: {
                    viewModel.deleteNote(for: landmark.id)
                },
                onSpeakStory: {
                    let includeFull = viewModel.unlockStage(for: landmark.id).unlocksFullContent
                        || viewModel.progress.unlockedLandmarks[landmark.id] != nil
                    viewModel.speechService.speak(landmark: landmark, includeFullStory: includeFull)
                },
                onToggleSpeechPause: {
                    viewModel.speechService.togglePause()
                },
                onStopSpeech: {
                    viewModel.speechService.stop()
                },
                onOpenCertificate: { cert in
                    Task { @MainActor in
                        try? await Task.sleep(for: .milliseconds(250))
                        viewModel.openCertificate(cert)
                    }
                },
                onFlyToMap: { target in
                    viewModel.flyToLandmark(target)
                }
            )
            .environment(\.mistPalette, palette)
            .environment(\.mistLanguage, lang)
            .environment(\.locale, lang.locale)
            .preferredColorScheme(viewModel.appearanceMode.colorScheme)
            .tint(palette.accent)
        }
        .sheet(item: $viewModel.selectedCertificate) { certificate in
            CertificateDetailView(
                certificate: certificate,
                explorerNameOverride: viewModel.progress.explorerName,
                onUpdateExplorerName: { newName in
                    viewModel.updateExplorerName(newName)
                }
            )
            .environment(\.mistPalette, palette)
            .environment(\.mistLanguage, lang)
            .environment(\.locale, lang.locale)
            .preferredColorScheme(viewModel.appearanceMode.colorScheme)
            .tint(palette.accent)
        }
        .sheet(isPresented: $viewModel.isDataManagementPresented) {
            DataManagementSheet(viewModel: viewModel)
                .environment(\.mistPalette, palette)
                .environment(\.mistLanguage, lang)
                .environment(\.locale, lang.locale)
                .preferredColorScheme(viewModel.appearanceMode.colorScheme)
                .tint(palette.accent)
        }
        .sheet(isPresented: $viewModel.isThemeStudioPresented) {
            ThemeStudioView(viewModel: viewModel)
                .environment(\.mistPalette, palette)
                .environment(\.mistLanguage, lang)
                .environment(\.locale, lang.locale)
                .preferredColorScheme(viewModel.appearanceMode.colorScheme)
                .tint(palette.accent)
        }
        .sheet(isPresented: $viewModel.isThemedRoutesPresented) {
            ThemedRoutesSheet(
                routes: VirtualRouteCatalog.all,
                progress: viewModel.progress,
                activeGuidedRouteID: viewModel.activeGuidedRoute?.id,
                onStartGuidedRoute: { route in
                    viewModel.selectGuidedThemedRoute(route)
                },
                onFlyToStart: { route in
                    viewModel.flyToThemedRouteStart(route)
                },
                onClearGuidedRoute: {
                    viewModel.selectGuidedThemedRoute(nil)
                }
            )
            .environment(\.mistPalette, palette)
            .environment(\.mistLanguage, lang)
            .environment(\.locale, lang.locale)
            .preferredColorScheme(viewModel.appearanceMode.colorScheme)
            .tint(palette.accent)
        }
        .sheet(isPresented: $viewModel.isFootprintPosterPresented) {
            FootprintPosterSheet(
                progress: viewModel.progress,
                totalLandmarksCount: viewModel.landmarks.count
            )
            .environment(\.mistPalette, palette)
            .environment(\.mistLanguage, lang)
            .environment(\.locale, lang.locale)
            .preferredColorScheme(viewModel.appearanceMode.colorScheme)
            .tint(palette.accent)
        }
        .sheet(isPresented: $viewModel.isFlightLogPresented) {
            FlightLogSheet(viewModel: viewModel)
                .environment(\.mistPalette, palette)
                .environment(\.mistLanguage, lang)
                .environment(\.locale, lang.locale)
                .preferredColorScheme(viewModel.appearanceMode.colorScheme)
                .tint(palette.accent)
        }
        .fullScreenCover(item: $viewModel.presentedRecapEntry) { entry in
            RecapExhibitionView(
                summary: entry.summary,
                explorerName: viewModel.progress.explorerName,
                progress: viewModel.progress,
                landmarksCatalog: viewModel.landmarks,
                initialGalleryKind: viewModel.recapInitialGalleryNumber.flatMap(RecapExhibitionView.GalleryKind.init(rawValue:))
            )
            .environment(\.mistPalette, palette)
            .environment(\.mistLanguage, lang)
            .environment(\.locale, lang.locale)
            .preferredColorScheme(viewModel.appearanceMode.colorScheme)
            .tint(palette.accent)
        }
    }

    // MARK: - Restrained Floating Tab Bar

    private var floatingTabBar: some View {
        HStack(spacing: Space.xs) {
            ForEach(AppTab.allCases) { tab in
                let isSelected = viewModel.selectedTab == tab
                Button {
                    MistTheme.Haptics.lightTap()
                    withAnimation(.spring(response: 0.32, dampingFraction: 0.82)) {
                        viewModel.selectedTab = tab
                    }
                } label: {
                    VStack(spacing: 3) {
                        ZStack(alignment: .topTrailing) {
                            Image(systemName: tab.iconName)
                                .font(MistType.body)
                            if tab == .achievements && !viewModel.progress.certificates.isEmpty {
                                Circle()
                                    .fill(palette.accent)
                                    .frame(width: 6, height: 6)
                                    .offset(x: 5, y: -2)
                            }
                        }
                        Text(tab.title(for: lang))
                            .font(.caption2)
                            .fontWeight(isSelected ? .semibold : .regular)
                            .lineLimit(1)
                            .minimumScaleFactor(0.82)
                    }
                    .foregroundStyle(isSelected ? palette.accent : palette.secondaryText)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, Space.s)
                    .background {
                        if isSelected {
                            RoundedRectangle(cornerRadius: Radius.control, style: .continuous)
                                .fill(palette.accent.opacity(0.12))
                                .matchedGeometryEffect(id: "activeTabPill", in: tabNamespace)
                        }
                    }
                }
                .accessibilityIdentifier("tab_\(tab.rawValue)")
            }
        }
        .padding(Space.xs)
        .cartographyGlass(cornerRadius: Radius.card)
    }

    private var placeOriginToastBottomPadding: CGFloat {
        var offset: CGFloat = 80
        if viewModel.persistenceErrorMessage != nil { offset += 68 }
        if viewModel.activeMedalToast != nil { offset += 68 }
        return offset
    }

    private func placeOriginDiscoveredToast(_ origin: PlaceNameOrigin) -> some View {
        Button {
            MistTheme.Haptics.lightTap()
            viewModel.activePlaceOriginToast = nil
            viewModel.atlasInitialSection = .compendium
            viewModel.selectedTab = .atlas
        } label: {
            HStack(spacing: Space.m) {
                Image(systemName: "seal.fill")
                    .font(MistType.title)
                    .foregroundStyle(palette.sealColor)
                    .frame(width: 36, height: 36)
                    .background(Circle().fill(palette.sealColor.opacity(0.12)))

                VStack(alignment: .leading, spacing: 2) {
                    Text(L10n.fmt("解鎖地名由來印記 · %@", lang: lang, origin.city))
                        .font(MistType.caption)
                        .foregroundStyle(palette.sealColor)
                    Text("\(origin.name) · \(origin.oldName)")
                        .font(MistType.headline)
                        .foregroundStyle(palette.primaryText)
                        .lineLimit(1)
                }

                Spacer()

                Image(systemName: "chevron.right")
                    .font(MistType.caption)
                    .foregroundStyle(palette.mutedText)
            }
            .padding(.horizontal, Space.l)
            .padding(.vertical, Space.m)
            .cartographyGlass(cornerRadius: Radius.card)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(L10n.fmt("已解鎖地名由來印記 %@，點擊前往史蹟誌閱讀", lang: lang, origin.name))
        .accessibilityIdentifier("place_origin_toast")
    }

    private func medalEarnedToast(_ medal: Medal) -> some View {
        Button {
            viewModel.activeMedalToast = nil
            viewModel.selectedTab = .achievements
        } label: {
            HStack(spacing: Space.m) {
                Image(systemName: medal.iconName)
                    .font(MistType.title)
                    .foregroundStyle(palette.accent)
                    .frame(width: 36, height: 36)
                    .background(Circle().fill(palette.accent.opacity(0.12)))

                VStack(alignment: .leading, spacing: 2) {
                    Text(L10n.fmt("榮獲%@獎章", lang: lang, medal.tier.displayName(for: lang)))
                        .font(MistType.caption)
                        .foregroundStyle(palette.accent)
                    Text(medal.localizedTitle(for: lang))
                        .font(MistType.headline)
                        .foregroundStyle(palette.primaryText)
                }

                Spacer()

                Image(systemName: "chevron.right")
                    .font(MistType.caption)
                    .foregroundStyle(palette.mutedText)
            }
            .padding(.horizontal, Space.l)
            .padding(.vertical, Space.m)
            .cartographyGlass(cornerRadius: Radius.card)
        }
        .buttonStyle(.plain)
    }

    private func persistenceErrorBanner(_ message: String) -> some View {
        HStack(spacing: Space.m) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(MistType.headline)
                .foregroundStyle(palette.sealColor)

            VStack(alignment: .leading, spacing: 2) {
                Text(L10n.tr("存檔異常提醒", lang: lang))
                    .font(MistType.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.sealColor)
                Text(message)
                    .font(MistType.caption)
                    .foregroundStyle(palette.primaryText)
                    .lineLimit(2)
            }

            Spacer(minLength: Space.xs)

            Button(L10n.tr("重試", lang: lang)) {
                MistTheme.Haptics.lightTap()
                viewModel.retrySaveProgress()
            }
            .font(MistType.caption)
            .fontWeight(.semibold)
            .foregroundStyle(Color.white)
            .padding(.horizontal, Space.m)
            .padding(.vertical, Space.xs + 2)
            .background(Capsule().fill(palette.sealColor))

            Button {
                viewModel.dismissPersistenceError()
            } label: {
                Image(systemName: "xmark")
                    .font(MistType.caption)
                    .foregroundStyle(palette.mutedText)
                    .padding(Space.xs)
            }
            .accessibilityLabel(L10n.tr("關閉存檔提醒", lang: lang))
        }
        .padding(.horizontal, Space.l)
        .padding(.vertical, Space.m)
        .cartographyGlass(cornerRadius: Radius.card)
        .accessibilityIdentifier("persistence_error_banner")
    }
}
