import SwiftUI

/// Mist of Eras（時代迷霧）iOS App 入口（支援即時深色／淺色／跟隨系統與 6 套成套主題配色）
@main
public struct MistOfErasApp: App {
    @StateObject private var viewModel = AppViewModel()

    public init() {}

    public var body: some Scene {
        WindowGroup {
            ThemeRootContainer(viewModel: viewModel)
                .onAppear {
                    viewModel.applyLaunchArguments()
                }
        }
    }
}

/// 依系統外觀與使用者偏好動態解析 `ThemePalette` 並注入整棵 SwiftUI 視圖樹
private struct ThemeRootContainer: View {
    @ObservedObject var viewModel: AppViewModel
    @Environment(\.colorScheme) private var systemColorScheme
    @Environment(\.scenePhase) private var scenePhase

    private var activePalette: ThemePalette {
        viewModel.resolvedPalette(for: systemColorScheme)
    }

    var body: some View {
        MainTabView(viewModel: viewModel)
            .environment(\.mistPalette, activePalette)
            .environment(\.mistLanguage, viewModel.resolvedLanguage)
            .environment(\.locale, viewModel.resolvedLanguage.locale)
            .preferredColorScheme(viewModel.appearanceMode.colorScheme)
            .tint(activePalette.accent)
            .onChange(of: scenePhase) { _, newPhase in
                if newPhase == .background {
                    viewModel.flushPersistenceNow()
                }
            }
    }
}
