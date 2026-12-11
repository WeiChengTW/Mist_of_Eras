import MistCore
import SwiftUI

/// 主容器視圖：整合底部浮動製圖學風格 Tab Bar、遺跡解鎖慶祝覆蓋層、獎章捷報與所有主題化 Sheet
public struct MainTabView: View {
    @ObservedObject var viewModel: AppViewModel
    @Environment(\.mistPalette) private var palette
    @Namespace private var tabNamespace

    public init(viewModel: AppViewModel) {
        self.viewModel = viewModel
    }

    public var body: some View {
        ZStack(alignment: .bottom) {
            Group {
                switch viewModel.selectedTab {
                case .explore:
                    ExploreView(viewModel: viewModel)
                case .atlas:
                    HeritageAtlasView(
                        progress: viewModel.progress,
                        landmarks: viewModel.landmarks,
                        currentCoordinate: viewModel.locationService.currentCoordinate,
                        onSelectLandmark: { landmark in
                            viewModel.openLandmarkStory(landmark)
                        },
                        onFlyToLandmark: { landmark in
                            viewModel.flyToLandmark(landmark)
                        },
                        onToggleWishlist: { landmark in
                            viewModel.toggleWishlist(landmarkID: landmark.id)
                        }
                    )
                case .achievements:
                    AchievementsView(
                        progress: viewModel.progress,
                        landmarks: viewModel.landmarks,
                        medals: viewModel.medals,
                        onSelectCertificate: { certificate in
                            viewModel.openCertificate(certificate)
                        }
                    )
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            floatingTabBar
                .padding(.horizontal, 18)
                .padding(.bottom, 8)

            if let medal = viewModel.activeMedalToast {
                VStack {
                    medalEarnedToast(medal)
                        .padding(.horizontal, 16)
                        .padding(.top, 10)
                    Spacer()
                }
                .transition(.move(edge: .top).combined(with: .opacity))
                .zIndex(20)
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
                certificate: viewModel.certificate(forLandmarkID: landmark.id),
                isWishlisted: viewModel.isWishlisted(landmark.id),
                onToggleWishlist: {
                    viewModel.toggleWishlist(landmarkID: landmark.id)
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
            .preferredColorScheme(viewModel.appearanceMode.colorScheme)
            .tint(palette.accent)
        }
        .sheet(isPresented: $viewModel.isDataManagementPresented) {
            DataManagementSheet(viewModel: viewModel)
                .environment(\.mistPalette, palette)
                .preferredColorScheme(viewModel.appearanceMode.colorScheme)
                .tint(palette.accent)
        }
        .sheet(isPresented: $viewModel.isThemeStudioPresented) {
            ThemeStudioView(viewModel: viewModel)
                .environment(\.mistPalette, palette)
                .preferredColorScheme(viewModel.appearanceMode.colorScheme)
                .tint(palette.accent)
        }
    }

    // MARK: - Floating Cartography Tab Bar

    private var floatingTabBar: some View {
        HStack(spacing: 6) {
            ForEach(AppTab.allCases) { tab in
                let isSelected = viewModel.selectedTab == tab
                Button {
                    MistTheme.Haptics.lightTap()
                    withAnimation(.spring(response: 0.36, dampingFraction: 0.78)) {
                        viewModel.selectedTab = tab
                    }
                } label: {
                    HStack(spacing: 7) {
                        Image(systemName: tab.iconName)
                            .font(.system(size: 16, weight: .semibold))
                        Text(tab.title)
                            .font(.system(size: 13, weight: isSelected ? .bold : .medium))
                            .lineLimit(1)

                        if tab == .achievements && !viewModel.progress.certificates.isEmpty {
                            Text("\(viewModel.progress.certificates.count)")
                                .font(MistTheme.metric(10.5, weight: .bold))
                                .foregroundStyle(isSelected ? palette.accentForeground : Color.white)
                                .padding(.horizontal, 5.5)
                                .padding(.vertical, 1.5)
                                .background(
                                    Capsule().fill(isSelected ? palette.accentForeground.opacity(0.18) : palette.sealColor)
                                )
                        }
                    }
                    .foregroundStyle(isSelected ? palette.accentForeground : palette.secondaryText)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 11.5)
                    .background {
                        if isSelected {
                            Capsule()
                                .fill(palette.accentButtonGradient)
                                .matchedGeometryEffect(id: "activeTabPill", in: tabNamespace)
                        }
                    }
                }
                .accessibilityIdentifier("tab_\(tab.rawValue)")
            }
        }
        .padding(6)
        .cartographyGlass(cornerRadius: 28, borderOpacity: 0.44, shadowRadius: 20)
    }

    private func medalEarnedToast(_ medal: Medal) -> some View {
        Button {
            viewModel.activeMedalToast = nil
            viewModel.selectedTab = .achievements
        } label: {
            HStack(spacing: 12) {
                ZStack {
                    Circle()
                        .fill(palette.accentButtonGradient)
                        .frame(width: 40, height: 40)
                    Image(systemName: medal.iconName)
                        .font(.system(size: 18, weight: .bold))
                        .foregroundStyle(palette.accentForeground)
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text("榮獲\(medal.tier.displayName)獎章！")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(palette.accent)
                    Text(medal.title)
                        .font(MistTheme.serifTitle(15, weight: .bold))
                        .foregroundStyle(palette.primaryText)
                }

                Spacer()

                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(palette.accent)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 11)
            .cartographyGlass(cornerRadius: 18, borderOpacity: 0.58, shadowRadius: 16)
        }
        .buttonStyle(.plain)
    }
}
