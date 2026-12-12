import SwiftUI
import MistCore

/// 外觀與主題工坊（克制博物館：保留 6 套主題，色票預覽精簡為 3 色 [背景, 表面, 主強調色]，零漸層）
public struct ThemeStudioView: View {
    @ObservedObject var viewModel: AppViewModel
    @Environment(\.mistPalette) private var palette
    @Environment(\.mistLanguage) private var lang
    @Environment(\.dismiss) private var dismiss

    public init(viewModel: AppViewModel) {
        self.viewModel = viewModel
    }

    public var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Space.xl) {
                    appearanceModeSection
                    fogBrushStyleSection
                    themePresetGridSection
                }
                .padding(.horizontal, Space.l)
                .padding(.top, Space.m)
                .padding(.bottom, Space.xl)
            }
            .background(palette.backgroundMid.ignoresSafeArea())
            .navigationTitle(L10n.tr("外觀與主題", lang: lang))
            .navigationBarTitleDisplayMode(.inline)
            .toolbarColorScheme(palette.isDark ? .dark : .light, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(L10n.tr("完成", lang: lang)) { dismiss() }
                        .foregroundStyle(palette.accent)
                        .fontWeight(.semibold)
                        .accessibilityIdentifier("theme_studio_done_button")
                }
            }
        }
    }

    // MARK: - Appearance Mode Selector

    private var appearanceModeSection: some View {
        VStack(alignment: .leading, spacing: Space.m) {
            Text(L10n.tr("顯示模式", lang: lang))
                .font(MistType.title)
                .foregroundStyle(palette.primaryText)

            HStack(spacing: Space.s) {
                ForEach(AppearanceMode.allCases) { mode in
                    let isSelected = viewModel.appearanceMode == mode
                    Button {
                        MistTheme.Haptics.lightTap()
                        withAnimation(.snappy(duration: 0.24)) {
                            viewModel.setAppearanceMode(mode)
                        }
                    } label: {
                        VStack(spacing: Space.xs) {
                            Image(systemName: mode.symbolName)
                                .font(MistType.headline)
                            Text(mode.displayName(for: lang))
                                .font(MistType.caption)
                                .fontWeight(.semibold)
                        }
                        .foregroundStyle(isSelected ? palette.accentForeground : palette.secondaryText)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, Space.m)
                        .background(
                            RoundedRectangle(cornerRadius: Radius.control, style: .continuous)
                                .fill(isSelected ? palette.accent : palette.surface)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: Radius.control, style: .continuous)
                                .strokeBorder(isSelected ? Color.clear : palette.subtleBorder.opacity(0.35), lineWidth: 0.5)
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
        VStack(alignment: .leading, spacing: Space.m) {
            Text(L10n.tr("迷霧筆觸風格", lang: lang))
                .font(MistType.title)
                .foregroundStyle(palette.primaryText)

            HStack(spacing: Space.m) {
                ForEach(FogEdgeStyle.allCases) { style in
                    let isSelected = viewModel.fogEdgeStyle == style
                    Button {
                        withAnimation(.snappy) {
                            viewModel.setFogEdgeStyle(style)
                        }
                    } label: {
                        VStack(alignment: .leading, spacing: Space.xs) {
                            HStack {
                                Image(systemName: style == .stippledDotMatrix ? "circle.grid.3x3.fill" : "aqi.medium")
                                    .font(MistType.headline)
                                Spacer()
                                if isSelected {
                                    Image(systemName: "checkmark")
                                        .font(MistType.caption)
                                        .fontWeight(.bold)
                                }
                            }
                            Text(style.displayName(for: lang))
                                .font(MistType.headline)
                            Text(style.subtitle(for: lang))
                                .font(MistType.caption)
                                .opacity(0.82)
                                .lineLimit(2)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .foregroundStyle(isSelected ? palette.accentForeground : palette.primaryText)
                        .padding(Space.m)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(
                            RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
                                .fill(isSelected ? palette.accent : palette.surface)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
                                .strokeBorder(isSelected ? Color.clear : palette.subtleBorder.opacity(0.35), lineWidth: 0.5)
                        )
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("fog_edge_style_\(style.rawValue)")
                }
            }
        }
    }

    // MARK: - 6 Curated Theme Cards Grid (3-swatch preview: background, surface, accent)

    private var themePresetGridSection: some View {
        VStack(alignment: .leading, spacing: Space.m) {
            Text(L10n.tr("成套配色主題", lang: lang))
                .font(MistType.title)
                .foregroundStyle(palette.primaryText)

            LazyVGrid(columns: [GridItem(.flexible(), spacing: Space.m), GridItem(.flexible(), spacing: Space.m)], spacing: Space.m) {
                ForEach(AppThemePreset.allCases) { preset in
                    let preview = preset.palette(isDark: palette.isDark)
                    let isSelected = viewModel.themePreset == preset
                    Button {
                        MistTheme.Haptics.mediumImpact()
                        withAnimation(.snappy(duration: 0.25)) {
                            viewModel.setThemePreset(preset)
                        }
                    } label: {
                        VStack(alignment: .leading, spacing: Space.m) {
                            // Clean 3-swatch strip [backgroundMid, surface, accent]
                            HStack(spacing: Space.xs) {
                                ForEach(Array(preview.swatchColors.enumerated()), id: \.offset) { _, swatch in
                                    RoundedRectangle(cornerRadius: Radius.control * 0.5, style: .continuous)
                                        .fill(swatch)
                                        .frame(height: 28)
                                        .overlay(
                                            RoundedRectangle(cornerRadius: Radius.control * 0.5, style: .continuous)
                                                .strokeBorder(palette.subtleBorder.opacity(0.35), lineWidth: 0.5)
                                        )
                                }
                            }

                            VStack(alignment: .leading, spacing: Space.xs) {
                                HStack {
                                    Text(preset.displayName(for: lang))
                                        .font(MistType.headline)
                                        .foregroundStyle(palette.primaryText)
                                    Spacer()
                                    if isSelected {
                                        Image(systemName: "checkmark.circle.fill")
                                            .font(MistType.body)
                                            .foregroundStyle(palette.accent)
                                    }
                                }

                                Text(preset.englishName)
                                    .font(MistType.caption)
                                    .foregroundStyle(palette.accent)

                                Text(preset.tagline(for: lang))
                                    .font(MistType.caption)
                                    .foregroundStyle(palette.mutedText)
                                    .lineLimit(2)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                        .padding(Space.m)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(
                            RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
                                .fill(palette.surface)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
                                .strokeBorder(
                                    isSelected ? palette.accent : palette.subtleBorder.opacity(0.35),
                                    lineWidth: isSelected ? 1.5 : 0.5
                                )
                        )
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("theme_preset_\(preset.rawValue)")
                }
            }
        }
    }
}
