# 時代迷霧 Mist of Eras — 美學與設計系統文件

> 本文件為「時代迷霧（Mist of Eras）」之設計系統單一事實來源（Single Source of Truth），所有色票、衍生公式、字級、間距、圓角、印章形制與品質門檻皆以實際程式碼 [`App/UI/Theme/MistTheme.swift`](../App/UI/Theme/MistTheme.swift)、[`App/UI/Components/CinnabarSealView.swift`](../App/UI/Components/CinnabarSealView.swift) 及 [`Sources/MistCore/Models/SealGrade.swift`](../Sources/MistCore/Models/SealGrade.swift) 為準。

---

## 1. 核心設計哲學：克制博物館（Restrained Museum）

「時代迷霧」捨棄常見於遊戲或 AI 生成介面中的鍍金漸層、高飽和發光與多層重疊浮動卡片，採用 **「古典製圖學 × 克制博物館（Restrained Museum）」** 視覺語言，並以 **Apple Human Interface Guidelines（Color / Typography / Materials）** 與 **Refactoring UI** 作為實作依據：

| 設計原則 | 具體規範 | 程式碼落實 |
|---|---|---|
| **單一強調色（Single Accent）** | 每個畫面僅以單一 `accent` 負責互動、選中態與核心指標，杜絕金、綠、紅三色同台搶戲。 | `ThemePalette.accent` 為唯一互動色；`secondaryAccent`（`#3E8E6A`）僅限小型成功／已解鎖狀態圓點；`sealColor`（`#B23A2E`）僅限破壞性操作、錯誤橫幅與朱砂印章。 |
| **全面去鍍金漸層（Flat Fills）** | 移除流光按鈕與漸層外框，以純色、字重與細線建立層級。 | `backgroundGradient`、`accentButtonGradient`、`accentShimmerGradient`、`sealGradient` 均回傳純色（`backgroundMid` / `accent` / `sealColor`）；`parchmentGradient` 僅保留予認證獎狀。 |
| **單層卡片結構（No Nested Cards）** | 卡片最多一層，不允許「卡片內再包卡片」，內部區塊一律以 `Divider` ＋ 間距分隔。 | 全專案統一使用 `palette.surface` 搭配 `0.5pt` `subtleBorder` 與 `Space.m`／`Space.l` 分隔。 |
| **地圖優先（Map-First）** | 探索頁（`ExploreView`）必須保留 **≥ 70%（最低底線 ≥ 60%）** 地圖可視面積；玻璃材質（`.regularMaterial`）僅用於浮在地圖上方的單層控制項。 | 探索頁預設自動開啟真實 GPS 記錄（暫停與所有設定統一置於獨立第 4 分頁「設定」），移除底部佔空間大按鈕，僅保留「頂部精簡狀態膠囊 ＋ 右側單一直立工具列（定位縮放對標 Google Maps Zoom ~17 之 `380m` 街區尺度）＋ 底部極簡詳細膠囊（或模擬搖桿面板）」。 |
| **空狀態與收藏優先（Collection-First Empty States）** | 典藏與統計畫面優先呈現使用者已擁有內容，不以滿螢幕鎖頭或全 0 列表製造壓迫感。 | 遺跡圖鑑預設分頁為「已解鎖（已擁有）」（順序：`已解鎖 / 精選故事 / 全部 / 想去`），0 解鎖時呈現單層克制空狀態卡片與一鍵跳轉精選／全部；區域統計頁預設僅顯示有進度項目。 |
| **儀式感留白（Reserved Ornament）** | 裝飾性元素僅於具儀式意義的時刻出現，避免日常畫面視覺疲勞。 | `GoldenParticlesView` 僅保留於古蹟解鎖慶祝（`LandmarkUnlockOverlay`）；`CornerFiligreeOverlay` 四角飾線僅用於認證獎狀（`CertificateCanvasView`）。 |

---

## 2. 色彩系統：6 套主題 × 8 色源碼與自動衍生架構

全專案提供 **6 套主題預設（`AppThemePreset`） × 淺色／深色（12 組 `ThemePalette`）**，加上 `AppearanceMode`（`.system` / `.light` / `.dark`），透過 SwiftUI `EnvironmentValues.mistPalette` 注入整棵視圖樹。

### 2.1 8 色結構（4 核心色票 ＋ 固定衍生規則）

每套主題在淺色與深色模式下各定義 **4 個核心色票**（合稱單一主題的 **8 色源碼**）：`backgroundMid`（底色）、`surface`（卡片底色）、`primaryText`（主文字）、`accent`（唯一強調色）。其餘所有語意色與地圖色彩皆由固定數學公式確定性衍生，確保 6 套主題行為一致且不會走鐘。

| 主題預設 (`AppThemePreset`) | 風格副標 (`tagline`) | 模式 | `backgroundMid` | `surface` (卡片) | `primaryText` | `accent` (唯一強調色) |
|---|---|---|---:|---:|---:|---:|
| **古捲鎏金** (`archivalGold`) | 暖灰羊皮 × 古典金銅 | Light | `#F5F1E8` | `#FFFDF8` | `#1F1A14` | `#86662C` *(註 1)* |
| **古捲鎏金** (`archivalGold`) | 暖灰羊皮 × 古典金銅 | Dark | `#14161A` | `#1D2026` | `#EDE6D8` | `#C9A45C` |
| **翡翠古韻** (`imperialJade`) | 淡青瓷灰 × 翡翠松綠 | Light | `#F1F4F1` | `#FFFFFF` | `#17201C` | `#2F6B57` |
| **翡翠古韻** (`imperialJade`) | 淡青瓷灰 × 翡翠松綠 | Dark | `#111816` | `#19221F` | `#E4ECE7` | `#6FB59A` |
| **大航海海圖** (`maritimeCartography`) | 海圖冷灰 × 深海羅盤藍 | Light | `#F2F4F6` | `#FFFFFF` | `#15202B` | `#1F4E79` |
| **大航海海圖** (`maritimeCartography`) | 海圖冷灰 × 深海羅盤藍 | Dark | `#0F1620` | `#17212D` | `#E3E9F0` | `#7FA8D1` |
| **古都朱漆** (`kyotoVermilion`) | 和紙微暖 × 古都朱漆 | Light | `#F7F2EE` | `#FFFCFA` | `#221816` | `#A8352A` |
| **古都朱漆** (`kyotoVermilion`) | 和紙微暖 × 古都朱漆 | Dark | `#171212` | `#211A19` | `#EFE5E0` | `#E07A66` |
| **羅馬大理石** (`classicalMarble`) | 洞石溫灰 × 羅馬陶土 | Light | `#F4F2EF` | `#FFFFFF` | `#1E1C1A` | `#9A5233` |
| **羅馬大理石** (`classicalMarble`) | 洞石溫灰 × 羅馬陶土 | Dark | `#161514` | `#201F1D` | `#ECE8E2` | `#D48E6A` |
| **極夜銀霧** (`nordicMist`) | 峽灣冷灰 × 北境銀藍 | Light | `#F1F3F6` | `#FFFFFF` | `#161B24` | `#3D5A80` |
| **極夜銀霧** (`nordicMist`) | 峽灣冷灰 × 北境銀藍 | Dark | `#0E1116` | `#171B22` | `#E6EAF0` | `#9DB4D3` |

> **註 1**：`archivalGoldLight` 原強調色 `#8A6A2F` 在暖灰底 `#F5F1E8` 上對比度不足 4.5:1，已精調為 `#86662C`，使 `accent / backgroundMid` 對比度達 **4.72:1**（`accent / surface` 達 **5.23:1**），全數通過 WCAG AA。

### 2.2 固定語意色與自動衍生公式（`ThemePalette`）

#### 全主題共用常數色
| Token | 色碼 / RGB | 嚴格使用範圍 |
|---|---|---|
| `secondaryAccent` (`MistTheme.jadeEmerald`) | `#3E8E6A` `(0.243, 0.557, 0.416)` | 僅限小型「成功／已解鎖／定位中」狀態圓點，禁止用於按鈕或標題。 |
| `sealColor` (`MistTheme.cinnabar`) | `#B23A2E` `(0.698, 0.227, 0.180)` | 僅限破壞性操作、錯誤橫幅、五階朱砂印章。 |
| `sealDeepColor` (`MistTheme.deepCinnabar`) | `#8B251D` `(0.545, 0.145, 0.114)` | 朱砂印章深色對照與特殊強調。 |
| `parchmentLight` / `Mid` / `Aged` | `#FAF5E9` / `#F4ECDA` / `#E6D9C0` | **僅限認證獎狀羊皮紙底紋**（`parchmentGradient`）。 |
| `parchmentInk` / `parchmentSepia` | `#1F1A14` / `#5D4D3C` | 認證獎狀內文主墨色與副標棕褐色。 |

#### 自動衍生公式（跨 6 套主題一致）
| Token | 衍生公式 | 備註 |
|---|---|---|
| `secondaryText` | `primaryText.opacity(0.70)` | 副標與說明文字（WCAG AA ≥ 6.11:1） |
| `mutedText` | `primaryText.opacity(0.65)` | 輔助標籤與次要時間戳（WCAG AA ≥ 4.96:1） |
| `elevatedSurface` | `primaryText.opacity(isDark ? 0.07 : 0.05)` | 卡片內輕微層次區塊、進度條底槽 |
| `mistVeil` | `primaryText.opacity(isDark ? 0.22 : 0.18)` | 未點亮進度段、細緻分隔遮罩 |
| `border` / `subtleBorder` | `primaryText.opacity(0.10)` | 卡片與控制項 `0.5pt` 細框線 |
| `cardShadow` | `Color.black.opacity(0.10)` | 柔和無髒污陰影 |
| `accentForeground` | Dark: `RGB(0.078, 0.078, 0.078)` (`#141414`)<br>Light: `#FFFFFF` | 實心 `accent` 按鈕上的高對比前景字色（WCAG AA ≥ 5.32:1） |
| `glassTint` / `glassTintOpacity` | `surface` / Dark `0.72`, Light `0.85` | 浮動控制層輔助底色參數 |
| `swatchColors` | `[backgroundMid, surface, accent]` | 主題工作室 3 色克制預覽色票 |
| `mapFogUIColor` | `UIColor(backgroundRGB, alpha: 0.82)` | 地圖迷霧遮罩色，隨主題自動同步 |
| `mapTrailUIColor` | `UIColor(accentRGB, alpha: 0.94)` | 探索足跡軌跡線 |
| `mapHeatTintUIColor` / `mapAccentUIColor` | `UIColor(accentRGB, alpha: 1.0)` | 重訪熱度基底色（峰值色由 `ExplorationMapView.derivedPeakHeatColor` 衍生）與古蹟標記強調色 |

### 2.3 WCAG AA 對比度完整驗算表

以下對比度依 W3C WCAG 2.1 相對亮度公式（Alpha 疊合採實際不透明度混合於對應底色）對全部 12 組色票實算，**全數通過 WCAG AA 一般文字 ≥ 4.5:1 標準**：

| 主題與模式 | `primaryText` / `bg` | `primaryText` / `card` | `secondaryText (0.70)` / `card` | `mutedText (0.65)` / `bg` | `mutedText (0.65)` / `card` | `accent` / `bg` | `accent` / `card` | `accentFg` / `accent` |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| **古捲鎏金 Light** | 15.32:1 | 16.99:1 | 6.32:1 | 5.11:1 | 5.33:1 | **4.72:1** | 5.23:1 | 5.32:1 |
| **古捲鎏金 Dark** | 14.59:1 | 13.14:1 | 7.10:1 | 6.72:1 | 6.31:1 | 7.72:1 | 6.95:1 | 7.86:1 |
| **翡翠古韻 Light** | 15.04:1 | 16.67:1 | 6.16:1 | 4.99:1 | 5.20:1 | 5.64:1 | 6.25:1 | 6.25:1 |
| **翡翠古韻 Dark** | 14.97:1 | 13.53:1 | 7.28:1 | 6.88:1 | 6.47:1 | 7.51:1 | 6.78:1 | 7.69:1 |
| **大航海海圖 Light** | 14.96:1 | 16.49:1 | 6.11:1 | **4.96:1** | 5.16:1 | 7.86:1 | 8.66:1 | 8.66:1 |
| **大航海海圖 Dark** | 14.86:1 | 13.30:1 | 7.17:1 | 6.82:1 | 6.38:1 | 7.29:1 | 6.52:1 | 7.40:1 |
| **古都朱漆 Light** | 15.61:1 | 16.99:1 | 6.35:1 | 5.17:1 | 5.35:1 | 5.89:1 | 6.41:1 | 6.55:1 |
| **古都朱漆 Dark** | 14.98:1 | 13.82:1 | 7.36:1 | 6.82:1 | 6.52:1 | 6.31:1 | 5.83:1 | 6.27:1 |
| **羅馬大理石 Light** | 15.20:1 | 16.99:1 | 6.26:1 | 5.05:1 | 5.28:1 | 5.18:1 | 5.79:1 | 5.79:1 |
| **羅馬大理石 Dark** | 14.94:1 | 13.49:1 | 7.26:1 | 6.85:1 | 6.45:1 | 6.84:1 | 6.18:1 | 6.92:1 |
| **極夜銀霧 Light** | 15.53:1 | 17.26:1 | 6.37:1 | 5.14:1 | 5.36:1 | 6.36:1 | 7.06:1 | 7.06:1 |
| **極夜銀霧 Dark** | 15.66:1 | 14.30:1 | 7.56:1 | 7.03:1 | 6.70:1 | 8.92:1 | 8.14:1 | 8.70:1 |

- **全體最低值檢查**：`mutedText / bg` 最低為 **4.96:1**（大航海海圖 Light）；`accent / bg` 最低為 **4.72:1**（古捲鎏金 Light）；`accentForeground / accent` 最低為 **5.32:1**（古捲鎏金 Light），全面高於 WCAG AA 4.5:1 下限。

---

## 3. 字體、間距、圓角與玻璃材質規範

### 3.1 字體系統 `MistType`

專案於 [`App/Resources/Fonts/NotoSerifCJKtc-SemiBold.otf`](../App/Resources/Fonts/NotoSerifCJKtc-SemiBold.otf)（24 MB，SIL Open Font License 1.1，見 [`OFL.txt`](../App/Resources/Fonts/OFL.txt)）內嵌思源宋體繁體中文 SemiBold，並於 [`App/Info.plist`](../App/Info.plist) `UIAppFonts` 註冊。**襯線字體僅用於標題與典藏年份，內文一律採用系統蘋方（PingFang TC）／SF Pro**，全面透過 Dynamic Type 縮放：

| Token (`MistType`) | 實作定義 | 字體家族 | 使用場景 |
|---|---|---|---|
| `MistType.display` | `.custom("NotoSerifCJKtc-SemiBold", size: 30, relativeTo: .largeTitle)`<br>*(備援 `.system(.largeTitle, design: .serif, weight: .bold)`)* | 思源宋體 SemiBold | 頁面大標、特展封面、解鎖慶祝主標 |
| `MistType.title` | `.custom("NotoSerifCJKtc-SemiBold", size: 20, relativeTo: .title3)`<br>*(備援 `.system(.title3, design: .serif, weight: .semibold)`)* | 思源宋體 SemiBold | 卡片標題、古蹟名稱、獎狀主標 |
| `MistType.headline` | `.headline` | 系統蘋方 / SF Pro | 區塊小標、設定項名稱、清單主標 |
| `MistType.body` | `.subheadline` | 系統蘋方 / SF Pro | 故事內文、說明段落、描述文字 |
| `MistType.caption` | `.caption` | 系統蘋方 / SF Pro | 標籤、次要狀態、圖註、印章刻字 |
| `MistType.metric` | `.title2.weight(.semibold).monospacedDigit()` | SF Pro 等寬數字 | 核心數據（探索面積、里程、古蹟數），防 HUD 跳動 |
| `MistType.metricCompact` | `.subheadline.weight(.semibold).monospacedDigit()` | SF Pro 等寬數字 | 狀態膠囊與精簡統計數字 |
| `MistType.editorialNumber` | `.system(.subheadline, design: .serif)` | Apple New York 襯線 | 年份、經緯度典藏編碼與古典英數 |
| `MistType.mono` | `.system(.caption, design: .monospaced)` | SF Mono | 獎狀編號、座標、展廳頁碼 `1 / 11` |

> **數字不換行規範**：所有 `MistType.metric` 數據顯示皆建議搭配 `.lineLimit(1).minimumScaleFactor(0.6)`，並配合 `StatFormat`（`Measurement<UnitArea>` 與 `.formatted(.number.notation(.compactName))`）確保在 Dynamic Type 超大字級與百萬格數下不破版。

### 3.2 間距常數 `Space`（4/8pt 基準格網）

| Token | 數值 (`CGFloat`) | 典型用途 |
|---|---:|---|
| `Space.xs` | `4` | 緊密元素內距、圖示與微標籤間距 |
| `Space.s` | `8` | 同組文字行距、膠囊內元素間距 |
| `Space.m` | `12` | 控制項間距、卡片內區塊次要間距 |
| `Space.l` | `16` | 頁面水平安全邊距、標準卡片內邊距 |
| `Space.xl` | `24` | 主區塊之間的垂直留白 |

### 3.3 圓角常數 `Radius`（全專案僅兩種圓角）

| Token | 數值 (`CGFloat`) | 樣式 | 用途 |
|---|---:|---|---|
| `Radius.card` | `16` | `.continuous` | 卡片、浮動面板、玻璃容器 |
| `Radius.control` | `12` | `.continuous` | 按鈕、分段控制項、輸入框、內部小塊 |

### 3.4 地圖浮動玻璃 `cartographyGlass`

定義於 `CartographyGlassModifier`（`View.cartographyGlass(cornerRadius: CGFloat = Radius.card)`），僅限浮在地圖上方的單層元件使用：
- **底層材質**：`RoundedRectangle(cornerRadius: cornerRadius, style: .continuous).fill(.regularMaterial)`
- **邊框**：`0.5pt` `palette.subtleBorder`（`primaryText.opacity(0.10)`），**禁止漸層邊框**
- **陰影**：`Color.black.opacity(0.10)`、`radius: 8`、`x: 0, y: 3`
- **不接受自訂 `borderOpacity` 或 `shadowRadius` 參數**，保證所有浮層玻璃外觀完全一致。

### 3.5 觸覺回饋 `MistTheme.Haptics`

| 方法 | 系統回饋 | 使用時機 |
|---|---|---|
| `lightTap()` | `UIImpactFeedbackGenerator(.light)` | 分頁切換、篩選條件、地圖樣式、願望清單 |
| `mediumImpact()` | `UIImpactFeedbackGenerator(.medium)` | 橡皮擦模式切換、復原、新增航線、重置 |
| `sealStamp()` | `UIImpactFeedbackGenerator(.heavy, intensity: 0.95)` | 朱砂印章落印瞬間 |
| `celebration()` | `UINotificationFeedbackGenerator(.success)` | 匯入完成、備份還原成功、示範巡禮完成 |

---

## 4. 五階統一風格差異化朱砂印章規範

為了在維持「統一克制朱砂印泥（`MistTheme.cinnabar` `#B23A2E`）、思源／宋體刻字、柔和紙紋斑駁（`weatheredGrain` 8 點羊皮紙微缺口）」視覺家族感的前提下，清楚區分不同等級文化資產與旅人紀錄的份量，系統於 [`Sources/MistCore/Models/SealGrade.swift`](../Sources/MistCore/Models/SealGrade.swift) 與 [`App/UI/Components/CinnabarSealView.swift`](../App/UI/Components/CinnabarSealView.swift) 定義五階印章形制：

| 階級 (`SealGrade`) | 顯示名稱 | 印章形制 (`formTitle`) | 幾何構造細節 | 落印傾角 | 適用對象 (`HistoricalLandmark.sealGrade` / 獎狀) |
|---|---|---|---|---:|---|
| `.worldHeritage` | 世界遺產 | **八角御璽印** | 正八角形（`OctagonShape`，切角 `0.2929`）厚外框 ＋ 細內八角框 ＋ `globe.asia.australia.fill` 徽記 ＋ 中央橫隔線 | `-4°` | `era == .worldWonders`、`grade == .worldHeritage` 或含「世界遺產／UNESCO」 |
| `.nationalMonument` | 國定古蹟 | **重框大方印** | 圓角方框（`Radius.control * 0.55`）厚外框 ＋ 細內方框 ＋ Canvas 四角幾何折線角飾 ＋ 中央橫隔線 | `-6°` | `grade == .national` 或類別含「國定」 |
| `.municipalMonument` | 市定古蹟 | **點陣古典圓印** | 實心厚外圓 ＋ 內圈虛線點陣圓環（`dash: [2.2, 2.2]`，呼應點陣迷霧）＋ `building.columns.fill` 徽記 | `-3°` | `grade == .municipal` 或類別含「古蹟」 |
| `.historicBuilding` | 歷史建築 | **書卷橢圓藏書印** | 直立長橢圓膠囊（寬 `0.82×size`、高 `1.0×size`）雙框 ＋ 中央細線，呈現典雅藏書引首章比例 | `-5°` | 其餘歷史建築、紀念建築、聚落建築群等登錄文資 |
| `.passportStamp` | 旅人戳記 | **雙環旅人郵戳印** | 實線雙同心圓 ＋ 雙平行橫向郵戳日期帶線 ＋ 等寬體副標（`.caption2.monospaced()`） | `-7°` | 國家足跡護照印章、臺灣古地名由來印記、成就／獎章認證獎狀 |

### 熟客進階角飾（`patronFlourishDots`）、三語刻字與落印動效
- **初訪（1 次）**：完整呈現印章本體，無額外角點。
- **熟客（2 次，`.storyUnlocked`）**：於印章右上角點綴 **1 枚** 朱砂小圓點（直徑 `max(3.0, size * 0.055)`）。
- **守護者（3+ 次，`.mastered`）**：於印章右上與左上角各點綴 **1 枚（共 2 枚）** 朱砂小圓點，克制辨識重訪榮譽。
- **三語（繁中／English／日本語）刻字適配**：`CinnabarSealView` 讀取 `@Environment(\.mistLanguage)`，所有印章上下刻字與 VoiceOver 標籤均經 `L10n.tr(..., lang: lang)` 即時轉換；英文模式自動套用緊湊字距（`tracking = -0.35`）搭配 `.minimumScaleFactor(0.42)`，確保五種印章框線內皆工整置中、不溢框不斷行。
- **落印動畫**：支援 `animateDrop`（預設延遲 `0.28s`，自 `scale 2.1` 彈性落至 `1.0`，觸發 `Haptics.sealStamp()` 與淡出擴散環）；當開啟 `accessibilityReduceMotion` 時自動降級為 `0.15s` 純淡入且不縮放。

---

## 5. App Icon 視覺規範（方案 C1：柔霧點陣雙層）

資產位於 [`App/Assets.xcassets/AppIcon.appiconset/AppIcon.png`](../App/Assets.xcassets/AppIcon.appiconset/AppIcon.png)（1024×1024 PNG，1.2 MB），以「方案 C1 柔霧點陣雙層」定稿，直接濃縮整個 App 的核心意象：

1. **基底畫布**：深邃石墨黑底（呼應預設主題「古捲鎏金 Dark」`#14161A`），在主畫面與深色模式圖示皆具博物館沉靜氣質。
2. **雙層迷霧轉譯**：左側以半透明**柔霧煙嵐**疊合由密漸疏的**點陣圓弧（Halftone Stipple Arc）**，同時視覺化 App 內建的 `.softFeathered` 與 `.stippledDotMatrix` 兩種迷霧筆觸。
3. **古典建築主體**：中央為三拱古典柱廊剪影（古金 `#C9A45C`），右半清晰立體、左柱融入點陣半色調，象徵「走出門、撥開迷霧、讓歷史建築浮現」。
4. **雙環羅盤框與朱砂落款**：外圍雙重細金圓環呼應古典製圖羅盤；右下方獨立落一枚極簡**朱砂紅方印（`#B23A2E`）**，作為全圖唯一紅色簽名點綴，與「克制博物館」單一強調色規範一脈相承。

---

## 6. 社群多格式分享與透明貼紙視覺規範

實作於 [`App/UI/Services/SocialShareService.swift`](../App/UI/Services/SocialShareService.swift)，統一供足跡海報、典藏認證獎狀與回顧特展第 11 展廳使用，延續「克制博物館」原則：

| 格式 (`SocialShareFormat`) | 邏輯畫布 (`pt`) | 3x 輸出解析度 (`px`) | 背景與安全區規範 |
|---|---:|---:|---|
| `9:16 限動` (`.story9x16`) | `360 × 640` | `1080 × 1920` | 實心 `palette.backgroundMid`，上下預留 `56pt / 64pt` 安全區避開 IG 限動頂部帳號列與底部回覆框 |
| `4:5 貼文` (`.post4x5`) | `360 × 450` | `1080 × 1350` | 實心 `palette.backgroundMid`，四周 `Space.l`（`16pt`）留白 |
| `1:1 方卡` (`.square1x1`) | `360 × 360` | `1080 × 1080` | 實心 `palette.backgroundMid`，四周 `Space.l`（`16pt`）留白 |
| `透明貼紙` (`.transparentSticker`) | `360 × 360` | `1080 × 1080` | 透明底（`isOpaque = false`，保留 Alpha PNG），四周 `Space.m`（`12pt`）；預覽區襯以低調棋盤格 `TransparencyCheckerboardBackground` 辨識透明區域 |

- **共用克制控制列**：`SocialShareFormatPicker` 採 4 段單層膠囊（僅以單一 `palette.accent` 標示選中項）；`SocialShareActionButtons` 採「單一 `accent` 實心主按鈕（分享至 IG 限動）＋ `surface` 細框次按鈕（分享至其他社群）」，全數遵循 Dynamic Type 與 `0` 寫死字級規範。

---

## 7. 無障礙（Accessibility）與設計品質底線

### 7.1 無障礙實作標準
- **Dynamic Type**：所有文字皆採 `MistType.*` 或系統語意字級（`.caption2` 等），嚴禁寫死固定點數字體；數據容器搭配 `.lineLimit(1).minimumScaleFactor(0.6)` 防止 XL/AX 字級擠爆版面。
- **Reduce Motion（減少動態效果）**：讀取 `@Environment(\.accessibilityReduceMotion)`，於 `CinnabarSealView`、`LandmarkUnlockOverlay`、`RecapExhibitionView` 等處停用縮放／粒子／位移彈跳動畫，改為靜態或微淡入呈現。
- **VoiceOver**：所有自訂圖形元件（如 `CinnabarSealView`、`RecapExhibitionView` 左右翻頁區、地圖工具列與設定切換）皆提供語意化 `.accessibilityLabel` 與穩定 `.accessibilityIdentifier`（供自動化驗證腳本使用）。

### 7.2 不可退讓的靜態檢查門檻

任何新增或修改 `App/UI/` 的 PR 合併前，均須通過以下自動化驗證：

```bash
# 1. 禁止寫死系統點數（須嚴格為 0）
grep -rn 'font(\.system(size:' App/UI/ | wc -l
# 預期結果：0

# 2. 嚴控漸層數量（須嚴格 < 10；目前僅 2 處：MistTheme.parchmentGradient 與 LandmarkStorySheet）
grep -rnE '(LinearGradient|RadialGradient|AngularGradient)\(' App/UI/ | wc -l
# 預期結果：< 10（現況：2）
```
