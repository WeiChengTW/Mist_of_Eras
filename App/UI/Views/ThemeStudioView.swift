import SwiftUI

/// 即時主題工坊：深色／淺色／跟隨系統模式切換 ＋ 6 套精選博物館成套配色即時預覽
public struct ThemeStudioView: View {
    @ObservedObject var viewModel: AppViewModel
    @Environment(\.mistPalette) private var palette
    @Environment(\.dismiss) private var dismiss

    public init(viewModel: AppViewModel) {
        self.viewModel = viewModel
    }

    public var body: some View {
        NavigationStack {
            ZStack {
                palette.backgroundGradient.ignoresSafeArea()

                ScrollView {
                    VStack(spacing: 22) {
                        liveThemePreviewCard
                        appearanceModeSection
                        fogBrushStyleSection
                        themePresetGridSection
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 12)
                    .padding(.bottom, 32)
                }
            }
            .navigationTitle("外觀與主題工坊")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarColorScheme(palette.isDark ? .dark : .light, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("完成") { dismiss() }
                        .foregroundStyle(palette.accent)
                        .fontWeight(.bold)
                        .accessibilityIdentifier("theme_studio_done_button")
                }
            }
        }
    }

    // MARK: - Live Miniature Preview Card

    private var liveThemePreviewCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                CompassRoseView(
                    primaryColor: palette.accentBright,
                    secondaryColor: palette.accentDeep,
                    isAnimated: true
                )
                .frame(width: 34, height: 34)

                VStack(alignment: .leading, spacing: 2) {
                    Text("\(viewModel.themePreset.displayName) · \(palette.isDark ? "深色夜霧" : "日間典藏")")
                        .font(MistTheme.serifTitle(17, weight: .bold))
                        .foregroundStyle(palette.primaryText)
                    Text(viewModel.themePreset.tagline)
                        .font(.system(size: 12))
                        .foregroundStyle(palette.secondaryText)
                }
                Spacer()
                CinnabarSealView(
                    titleTop: "時代迷霧",
                    titleBottom: "主題印",
                    shape: .circular,
                    size: 46,
                    animateDrop: false
                )
            }

            // Swatch bar + live buttons preview
            HStack(spacing: 8) {
                ForEach(Array(palette.swatchColors.enumerated()), id: \.offset) { _, swatch in
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(swatch)
                        .frame(height: 22)
                        .overlay(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .strokeBorder(palette.border.opacity(0.45), lineWidth: 1)
                        )
                }
            }

            HStack(spacing: 10) {
                Text("主強調按鈕")
                    .font(.system(size: 12.5, weight: .bold))
                    .foregroundStyle(palette.accentForeground)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(Capsule().fill(palette.accentButtonGradient))

                Text("次級狀態標籤")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(palette.secondaryAccent)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7.5)
                    .background(Capsule().fill(palette.secondaryAccent.opacity(0.16)))
                    .overlay(Capsule().strokeBorder(palette.secondaryAccent.opacity(0.42), lineWidth: 1))

                Spacer()
            }
        }
        .padding(18)
        .cartographyGlass(cornerRadius: 22, borderOpacity: 0.46)
    }

    // MARK: - Appearance Mode Selector

    private var appearanceModeSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 7) {
                Image(systemName: "circle.lefthalf.filled")
                    .foregroundStyle(palette.accent)
                Text("顯示模式（深色／淺色）")
                    .font(MistTheme.serifTitle(16, weight: .bold))
                    .foregroundStyle(palette.primaryText)
            }

            HStack(spacing: 8) {
                ForEach(AppearanceMode.allCases) { mode in
                    let isSelected = viewModel.appearanceMode == mode
                    Button {
                        MistTheme.Haptics.lightTap()
                        withAnimation(.snappy(duration: 0.28)) {
                            viewModel.setAppearanceMode(mode)
                        }
                    } label: {
                        VStack(spacing: 6) {
                            Image(systemName: mode.symbolName)
                                .font(.system(size: 18, weight: .semibold))
                            Text(mode.displayName)
                                .font(.system(size: 13, weight: .bold))
                        }
                        .foregroundStyle(isSelected ? palette.accentForeground : palette.secondaryText)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .fill(isSelected ? AnyShapeStyle(palette.accentButtonGradient) : AnyShapeStyle(palette.surface))
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .strokeBorder(
                                    isSelected ? Color.clear : palette.subtleBorder.opacity(0.45),
                                    lineWidth: 1
                                )
                        )
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("appearance_mode_\(mode.rawValue)")
                }
            }
        }
    }

    // MARK: - Fog Edge Brush Style Selector

    private var fogBrushStyleSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 7) {
                Image(systemName: "circle.grid.3x3.fill")
                    .foregroundStyle(palette.accent)
                Text("迷霧筆觸風格（邊緣渲染）")
                    .font(MistTheme.serifTitle(16, weight: .bold))
                    .foregroundStyle(palette.primaryText)
            }

            HStack(spacing: 10) {
                ForEach(FogEdgeStyle.allCases) { style in
                    let isSelected = viewModel.fogEdgeStyle == style
                    Button {
                        withAnimation(.snappy) {
                            viewModel.setFogEdgeStyle(style)
                        }
                    } label: {
                        VStack(alignment: .leading, spacing: 5) {
                            HStack {
                                Image(systemName: style == .stippledDotMatrix ? "circle.grid.3x3.fill" : "aqi.medium")
                                    .font(.system(size: 16, weight: .bold))
                                Spacer()
                                if isSelected {
                                    Image(systemName: "checkmark.circle.fill")
                                        .font(.system(size: 15))
                                }
                            }
                            Text(style.displayName)
                                .font(MistTheme.serifTitle(14.5, weight: .bold))
                            Text(style.subtitle)
                                .font(.system(size: 11))
                                .opacity(0.85)
                                .lineLimit(2)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .foregroundStyle(isSelected ? palette.accentForeground : palette.primaryText)
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .fill(isSelected ? AnyShapeStyle(palette.accentButtonGradient) : AnyShapeStyle(palette.surface))
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .strokeBorder(isSelected ? Color.clear : palette.subtleBorder.opacity(0.45), lineWidth: 1)
                        )
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("fog_edge_style_\(style.rawValue)")
                }
            }
        }
    }

    // MARK: - 6 Curated Theme Cards Grid

    private var themePresetGridSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 7) {
                Image(systemName: "paintpalette.fill")
                    .foregroundStyle(palette.accent)
                Text("精選成套配色主題（6 款）")
                    .font(MistTheme.serifTitle(16, weight: .bold))
                    .foregroundStyle(palette.primaryText)
            }

            LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                ForEach(AppThemePreset.allCases) { preset in
                    let preview = preset.palette(isDark: palette.isDark)
                    let isSelected = viewModel.themePreset == preset
                    Button {
                        MistTheme.Haptics.mediumImpact()
                        withAnimation(.snappy(duration: 0.30)) {
                            viewModel.setThemePreset(preset)
                        }
                    } label: {
                        VStack(alignment: .leading, spacing: 10) {
                            // Dual mini preview banner (shows actual palette colors)
                            ZStack(alignment: .topTrailing) {
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .fill(preview.backgroundGradient)
                                    .frame(height: 64)
                                    .overlay {
                                        HStack(spacing: 8) {
                                            Circle()
                                                .fill(preview.accentButtonGradient)
                                                .frame(width: 24, height: 24)
                                                .overlay(
                                                    Image(systemName: "safari.fill")
                                                        .font(.system(size: 11, weight: .bold))
                                                        .foregroundStyle(preview.accentForeground)
                                                )
                                            VStack(alignment: .leading, spacing: 4) {
                                                RoundedRectangle(cornerRadius: 3)
                                                    .fill(preview.primaryText.opacity(0.88))
                                                    .frame(width: 58, height: 6)
                                                RoundedRectangle(cornerRadius: 3)
                                                    .fill(preview.secondaryAccent)
                                                    .frame(width: 38, height: 5)
                                            }
                                            Spacer()
                                        }
                                        .padding(.horizontal, 10)
                                    }
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                                            .strokeBorder(preview.border.opacity(0.55), lineWidth: 1)
                                    )

                                if isSelected {
                                    Image(systemName: "checkmark.circle.fill")
                                        .font(.system(size: 18))
                                        .foregroundStyle(palette.accent)
                                        .background(Circle().fill(palette.surface).padding(2))
                                        .offset(x: -6, y: 6)
                                }
                            }

                            // 4 color dots
                            HStack(spacing: 5) {
                                ForEach(Array(preview.swatchColors.enumerated()), id: \.offset) { _, swatch in
                                    Circle()
                                        .fill(swatch)
                                        .frame(width: 12, height: 12)
                                        .overlay(Circle().strokeBorder(palette.subtleBorder.opacity(0.5), lineWidth: 0.8))
                                }
                                Spacer()
                            }

                            VStack(alignment: .leading, spacing: 2) {
                                Text(preset.displayName)
                                    .font(MistTheme.serifTitle(15, weight: .bold))
                                    .foregroundStyle(palette.primaryText)
                                Text(preset.englishName)
                                    .font(.system(size: 10.5, weight: .semibold))
                                    .foregroundStyle(palette.accent)
                                Text(preset.tagline)
                                    .font(.system(size: 11))
                                    .foregroundStyle(palette.mutedText)
                                    .lineLimit(2)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(
                            RoundedRectangle(cornerRadius: 18, style: .continuous)
                                .fill(palette.surface)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 18, style: .continuous)
                                .strokeBorder(
                                    isSelected ? palette.accent : palette.subtleBorder.opacity(0.45),
                                    lineWidth: isSelected ? 2 : 1
                                )
                        )
                        .shadow(color: palette.cardShadow.opacity(isSelected ? 0.9 : 0.45), radius: isSelected ? 10 : 5, y: 4)
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("theme_preset_\(preset.rawValue)")
                }
            }
        }
    }
}
