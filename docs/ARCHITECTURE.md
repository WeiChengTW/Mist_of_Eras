# 時代迷霧 Mist of Eras — 系統架構與核心演算法文件

> 本文件說明「時代迷霧（Mist of Eras）」的模組邊界、核心演算法、資料存檔管道、隱私保護機制與外部資料整合方式。所有數值與符號皆核對自專案實際 Swift 6 程式碼。

---

## 1. 模組分層與依賴規則

專案以 **Swift 6 嚴格併發模式（Strict Concurrency）** 與 **iOS 17+ / macOS 14+（Core 單元測試）** 建構，嚴格劃分三層架構，確保核心領域邏輯可脫離 UIKit／MapKit 在 macOS 上以 `swift test` 秒級驗證：

```mermaid
flowchart TD
    UI["App/UI (SwiftUI + SwiftData + AVSpeech + CloudSync)"]
    MAP["App/Map (MapKit + CoreLocation + HealthKit + CGContext)"]
    CORE["Sources/MistCore (純 Foundation / Swift 6 Package)"]
    RES["MistCore/Resources (landmarks.json, countries.geojson, l10n.json, landmarks_i18n.json)"]

    UI --> MAP
    UI --> CORE
    MAP --> CORE
    CORE --> RES
```

| 層級 / 路徑 | 允許匯入框架 | 職責範圍 | 不可違反的邊界 |
|---|---|---|---|
| **核心引擎層**<br>[`Sources/MistCore/`](../Sources/MistCore/) | **僅限 `Foundation`** | 迷霧網格演算、古蹟空間索引、離線國界解析、成就／獎章／特展建構、LZFSE 二進位讀寫、GPX／CSV／備份、多語系引擎、虛擬玩家、飛行大圓航線模型。 | **嚴禁** `import UIKit`、`SwiftUI`、`MapKit`、`CoreLocation`、`SwiftData`、`HealthKit`。 |
| **地圖與感測層**<br>[`App/Map/`](../App/Map/) | `MistCore`, `MapKit`, `CoreLocation`, `CoreGraphics`, `UIKit`, `HealthKit`, `Combine`, `UserNotifications` | `ExplorationMapView`（`MKMapView` 包裝與 LOD）、`FogOverlay` / `FogOverlayRenderer`、百年古地圖圖磚、`LocationTrackingService`、`HeritageGeofenceManager`、`PlaceGeocodingService`、`HealthKitWorkoutImporter`、`CoordinateConverter`。 | 透過回呼與 Combine 向上層通報結果，不直接持有 SwiftUI 畫面狀態。 |
| **介面與狀態層**<br>[`App/UI/`](../App/UI/) | `MistCore`, `SwiftUI`, `SwiftData`, `AVFoundation`, `Combine`, `os`, `UIKit` | `@MainActor AppViewModel` 狀態中樞、`MistTheme` 設計系統、`JourneySwiftDataStore`、`CloudSyncManager`、`StorySpeechService` 與所有畫面／元件。 | 不在 SwiftUI `body` 內執行 O(N) 統計運算（一律透過 `AppViewModel` 快取）。 |
| **Xcode 專案封裝**<br>[`MistOfEras.xcodeproj/`](../MistOfEras.xcodeproj/) | App Target (`com.mistoferas.app`) | 以本地 Swift Package 連結 `MistCore`，綁定 `Info.plist`、內嵌字型、Release／Debug 分離 `.entitlements` 與 Shared Scheme。 | 新增任何 `App/` 下 `.swift` 檔案必須同步收錄至 `project.pbxproj`。 |

---

## 2. 核心演算法詳解

### 2.1 Web Mercator Zoom-21 迷霧格網與清除

實作於 [`Sources/MistCore/Models/FogTileKey.swift`](../Sources/MistCore/Models/FogTileKey.swift) 與 [`Sources/MistCore/Engine/FogOfWarEngine.swift`](../Sources/MistCore/Engine/FogOfWarEngine.swift)：

- **座標投影**：採用標準 Web Mercator（EPSG:3857），正規化範圍 `(x, y) ∈ [0, 1)`，與 Apple `MKMapPoint / MKMapSize.world` 1:1 對齊；緯度夾限於 `±85.05112877980659°`，經度自動環繞 `[-180°, 180°)`。
- **預設解析度**：`WebMercatorProjection.defaultZoom = 21`（單軸 `2²¹ = 2,097,152` 格），單格地面邊長依緯度縮放：
  $$\text{cellSide}(\phi) = \frac{2\pi R_{\text{earth}}}{2^{21}} \cdot \cos(\phi)$$
  赤道約 **19.1 m**，臺北（25°N）約 **17.3 m**（單格面積約 `299 m²`）。
- **圓形清除**：預設 `FogConfiguration.clearRadiusMeters = 45.0m`。`tileKeysInCircle(center:radiusMeters:)` 以中心格點向四周展開 `spanTiles = ceil(radius / cellSide) + 2`，經度索引使用模數環繞（防止跨越 ±180° 換日線時展開全地球寬度），並以 Haversine 球面距離判定格心是否在半徑內。
- **去重面積統計**：僅於 `_progress.exploredCells[key] == nil` 首次清除時累加 `WebMercatorProjection.cellAreaSquareMeters(for: key)`，重複走過絕不重複計面積。

### 2.2 路徑插值、70 m/s 跳點防呆與軌跡壓縮

`FogOfWarEngine.processLocation(...)` 的安全防護鏈如下：

1. **70 m/s 區域跳點防呆**：若連續兩筆定位距離 `<= maxTrackJumpMeters`（5 km）、時間間隔 `dt >= 0.1s` 且計算速度 `segmentDistance / dt > 70.0 m/s`（約 **252 km/h**，由 `FogOfWarEngine.maxPlausibleSpeedMetersPerSecond` 定義），視為異常 GPS 跳點，直接回傳空 `FogRevealResult()`——不插值、不加距離、不撥迷霧。
2. **智慧自動分段歸檔（Auto-Split Journeys）與長距斷點**：`FogConfiguration` 定義 `journeyAutoSplitIdleSeconds = 30 * 60`（30 分鐘靜止）與 `journeyAutoSplitMidnightGapSeconds = 10 * 60`（跨當地午夜且間隔 ≥ 10 分鐘）。於非虛擬沙盒且目前旅程已有 `>= 2` 點時，只要新點滿足 ① 距上點 `>= 30 分鐘`、② 跨過當地日曆日且間隔 `>= 10 分鐘`、或 ③ 距離超過 `maxTrackJumpMeters`（`5,000.0m` 跨城位移），引擎會先自動將前一段軌跡封存為 `JourneyRecord`（`source: .liveGPS`）回傳於 `FogRevealResult.autoArchivedJourney`（由 `AppViewModel` 即時寫入 SwiftData），同時標記 `startsNewSegment = true` 不拉出假直線，並以新點自動展開下一趟旅程，讓使用者常駐開啟「自動探索記錄」即可無感分段歸檔。
3. **動態步距插值**：正常連續移動時，依 `configuration.interpolationStepMeters`（預設 `10.0m`，會隨 `TrackingPowerProfile` 切換為精準 `10m`／平衡 `12m`／省電 `15m`）等距插值，確保慢跑、騎車或長途省電採樣下迷霧軌跡完全連貫無斷點。
4. **海拔爬升過濾**：僅於前後兩點皆含海拔且單段正爬升 `0 < Δalt ≤ 300.0m` 時累加 `totalElevationGainMeters`，過濾氣壓／GPS 高度雜訊。
5. **麵包屑壓縮**：當 `routeHistory.count > 5,000` 時，僅針對「目前進行中旅程起點之前」的舊點做 2:1 隔點降採樣（保留起點與所有 `startsNewSegment` 斷點），同時維持已完成旅程存於 SwiftData 的完整未壓縮軌跡。

### 2.3 重訪 4 階深淺防灌水與分層 Transparency Layer 渲染

- **4 階熟悉度模型**（`VisitDepthLevel`，定義於 `FogTileKey.swift`）：
  | 階級 | 次數門檻 | 顯示名稱 | 累積熱度視覺層級 |
  |---|---:|---|---|
  | `.firstVisit` (1) | `1` 次 | 初探 | `0%`（純淨露出底圖） |
  | `.familiar` (2) | `2–3` 次 | 熟悉 | 第一層 Transparency Layer（`alpha = 0.22`，基底色） |
  | `.wellTrodden` (3) | `4–7` 次 | 熟門熟路 | 疊加第二層（`alpha = 0.24`，混合色 `blend 0.48`；累積 ~`41%`） |
  | `.legendaryRegular` (4) | `8+` 次 | 傳奇常客 | 疊加第三層（`alpha = 0.30`，衍生峰值色；累積 ~`58%`） |

- **防灌水機制（Anti-Farming）**：每次 `processLocation` 紀錄當前覆蓋格集合 `_activeFootprintTiles`。對已存在且非本步新建的格點，**唯有「離開該格後再次踏入（`!_activeFootprintTiles.contains(key)`）」或「距上次造訪滿 `revisitCooldownSeconds = 60.0s`」** 才遞增 `visitCount`。原地停留不動不會把熱度灌滿。
- **無斑駁累積渲染（[`App/Map/FogOverlayRenderer.swift`](../App/Map/FogOverlayRenderer.swift)）**：
  - 迷霧開孔使用 `CGContext` `.destinationOut` 混色模式，支援兩種筆觸：
    - `.stippledDotMatrix`（預設）：於放大至 `tileScreenWidth >= 10pt` 時啟用，核心填圓＋外環世界座標鎖定格點（`subdivisions = 4` 或 `2`）搭配 `deterministicJitter` 確定性雜湊微擾半色調圓點，確保縮放平移無閃爍、無摩爾紋。
    - `.softFeathered`：徑向漸層羽化；極遠景（`outerRadiusScreenPoints < 2.5pt`）自動啟用螢幕像素分桶聚合（`visitedScreenBuckets`）避免重複繪製。
  - 重訪熱度採 **Per-Tier `beginTransparencyLayer`**：同一階級內所有格點以 100% 不透明度漸層繪製於離屏透明層，合併成均勻無接縫的色帶後，再整層以該階級 `alpha` 合成回畫面，徹底消除傳統逐格疊加產生的「點狀深淺斑駁（Blotching）」。
  - 增量重繪：引擎回傳 `FogRevealResult.updatedCells`，`AppViewModel` 透過 `fogIncrementalRevision` 驅動 `FogOverlay.upsertExploredCells`，僅對受影響格點的 `dirtyMapRect` 呼叫 `setNeedsDisplay(dirtyRect)`，達成 O(delta) 渲染。

### 2.4 緊密古蹟解鎖半徑與雙重檢核（不跨街誤解鎖）

實作於 `FogOfWarEngine.swift`、`LandmarkSpatialIndex.swift` 與 `JourneyRecord.swift`：

- **解鎖半徑上限**：`FogConfiguration.maxLandmarkUnlockRadiusMeters` 預設 **`35.0m`**，嚴格小於迷霧清除半徑 `45.0m`（`setPowerProfile` 切換省電檔位時完整保留此上限，並具 Codable `decodeIfPresent` 向下相容）。
- **雙重防呆檢核**：於每個插值樣本點透過 `landmarkIndex.landmarksContaining(sample, maxRadiusMeters: 35.0)` 檢索候選古蹟時，須**同時滿足兩項條件**才允許解鎖或累積重訪：
  1. 球面距離 `<= min(landmark.unlockRadiusMeters, configuration.maxLandmarkUnlockRadiusMeters)`（至多 `35m`，確保實際行經該路段，絕不隔一條街 60–90m 誤解鎖）。
  2. 古蹟中心所在的迷霧格點 `WebMercatorProjection.tileKey(for: landmark.coordinate, zoom: configuration.zoomLevel)` **已存在於 `_progress.exploredCells`**，保證「迷霧確實已撥開到該古蹟身上」。
- **古蹟重複參觀嚴格防灌水**：`FogConfiguration` 獨立定義 **`landmarkRevisitCooldownSeconds = 4 * 3600`（4 小時）**（與路面格點 `revisitCooldownSeconds = 60.0s` 分開），且判定條件嚴格要求 **`leftAndReturned && landmarkCooldownElapsed`**——探索者必須實際離開古蹟解鎖半徑**且**間隔滿 4 小時後重返，才會遞增 `landmarkVisitCounts`（原地久站或短時間反覆進出絕不灌水進階）。
- **全域一致**：`topRevisitedHotspots` 聚合半徑、`JourneyAnalyzer.buildJourneyRecord` 與 `GPXCodec.importGPX` 的沿途古蹟比對皆統一套用 `min(landmark.unlockRadiusMeters, 35.0)`。

### 2.5 O(1) 空間索引 `LandmarkSpatialIndex`

實作於 [`Sources/MistCore/Engine/LandmarkSpatialIndex.swift`](../Sources/MistCore/Engine/LandmarkSpatialIndex.swift)：

- 將 3,550 座古蹟預建為 **0.01° × 0.01°（約 1.11 km）** 的二維經緯度雜湊網格字典 `buckets: [GridKey: [Int]]` 與 `landmarksByID: [String: HistoricalLandmark]`，同時支援經度 `±180°` 環繞（`wrappedLonBucket`）。
- 預建全域單例 `LandmarkSpatialIndex.catalog`，每次定位、插值解鎖、最近未解鎖查詢（`nearestLockedLandmarks`）與地圖視口裁剪皆先在 O(1) 取得視口涵蓋的少數桶，再對候選集執行精確 Haversine 距離過濾，避免對數千筆資料做全表掃描。

### 2.6 地圖智慧縮放分級 LOD（`ExplorationMapView`）

實作於 [`App/Map/ExplorationMapView.swift`](../App/Map/ExplorationMapView.swift) 的 `LandmarkDisplayDensity` 與 `computeDesiredLandmarks`：

提供三種使用者可切換密度：`.smart`（智慧分級・預設）、`.featuredAndUnlockedOnly`（僅精選與已解鎖）、`.allClustered`（全量 MapKit 聚合圓點）。在預設 `.smart` 模式下：

- **常駐且永不聚合**：全部 **14 座典藏精選（`.featured`）** 與 **所有已解鎖古蹟** 隨時顯示於地圖上，且 `allowsClustering = false`。
- **三級視口動態裁剪（依 `mapView.region.span.latitudeDelta`）**：
  | 視口距離 | `latitudeDelta` 條件 | 標準古蹟呈現上限 | 最小螢幕間距去重 | 優先排序權重 |
  |---|---|---:|---|---|
  | **遠景**（> ~9 km） | `> 0.08°` | **0 座**（僅留精選與已解鎖，畫面零雜點） | — | — |
  | **中景**（~2.2–9 km） | `0.02° < Δ ≤ 0.08°` | 最多 **18 座** | `latDelta × 0.13` | 篩選年代符合優先 → 國定／世界遺產 (3) > 市定古蹟 (2) > 歷史建築 (1) |
  | **近景**（≤ ~2.2 km） | `≤ 0.02°` | 最多 **65 座** | `0.00032°`（約 35 m） | 同上，細密呈現街區文資 |
- 標記更新採用集合差異比對（`toRemove` / `toAdd` 增量 diff），避免移動鏡頭時全量移除重建造成閃爍。
- **預設街區初始視野與分頁常駐鏡頭保留**：`ExplorationMapView.makeUIView` 預設初始視野對標 Google Maps Zoom ~17（**`380m × 380m`**，與定位箭頭 `focusPlayer(spanMeters: 380)` 一致），並提供 `initialRegion` / `onRegionDidChange` 雙向回報至 `AppViewModel.lastMapRegion`；搭配 `MainTabView` 常駐 `ZStack`（切換分頁時以 `.opacity(0)`＋`.allowsHitTesting(false)`＋`.accessibilityHidden(true)` 隱藏而不銷毀 `MKMapView`），確保切回探索頁時縮放與視角完全保留不跳遠。

---

## 3. 資料與存檔架構

### 3.1 單一來源雙檔持久化（JSON 元資料 ＋ LZFSE 二進位迷霧）

為解決上萬格迷霧寫入 JSON 造成檔案膨脹與主執行緒卡頓，進度檔拆分為兩支檔案，統一存放於 `Application Support/MistOfEras/`：

1. **迷霧格點唯一來源 — `fog_cells.bin`**（[`Sources/MistCore/IO/FogBinaryStore.swift`](../Sources/MistCore/IO/FogBinaryStore.swift)）：
   - 二進位結構（Little-Endian）：
     - `Header`（10 bytes）：4B Magic `"MFOG"` (`0x4D 0x46 0x4F 0x47`) ＋ 2B Format Version (`UInt16 = 1`) ＋ 4B Cell Count (`UInt32`)
     - `Record`（每格固定 29 bytes，依 `(zoom, x, y)` 排序提升壓縮率）：`zoom (UInt8)` ＋ `x (Int32)` ＋ `y (Int32)` ＋ `visitCount (UInt32)` ＋ `firstExploredAt (Float64)` ＋ `lastVisitedAt (Float64)`
   - 透過純 `Foundation` 的 `NSData.compressed(using: .lzfse)` 壓縮後以 `.atomic` 原子寫入。
2. **緊湊元資料 — `explorer_progress.json`**（[`Sources/MistCore/Engine/ProgressPersistence.swift`](../Sources/MistCore/Engine/ProgressPersistence.swift)）：
   - 寫入時呼叫 `persistence.save(snapshot, stripExploredCells: true)`，將 `exploredCells` 清空不重複寫入 JSON（保留 `exploredAreaSquareMeters`、路線、古蹟、獎章、獎狀、手札、足跡、航線等），且不 pretty-print 節省空間與序列化時間。
   - 啟動時透過 `persistence.loadMerged(with: binaryStore)` 載入；若偵測到舊版 JSON 仍內嵌 `exploredCells`，自動以「較早初訪時間、較大重訪次數、較晚末訪時間」安全合併，並觸發單一來源遷移存檔。

### 3.2 寫入節流、壞檔防護與背景保底

實作於 [`App/UI/ViewModel/AppViewModel.swift`](../App/UI/ViewModel/AppViewModel.swift) 與 [`App/MistOfErasApp.swift`](../App/MistOfErasApp.swift)：

- **序列背景 Actor（`PersistenceWriter`）**：所有磁碟寫入（JSON ＋ LZFSE bin ＋ `WidgetSnapshotStore`）均在獨立 `actor` 上序列執行，不阻塞 `@MainActor`，也不會發生併發寫檔競態。
- **800ms 節流存檔**：連續定位更新透過 `schedulePersistenceSave()` 節流為每 **800ms** 最多落盤一次，既不會每秒狂寫磁碟，也不會因持續移動而被無限延後（debounce starvation）。
- **切背景強制落盤**：`ThemeRootContainer` 監聽 `scenePhase == .background` 立即呼叫 `flushPersistenceNow()`，向 UIKit 申請 `UIBackgroundTaskIdentifier`（具 `NSLock` 防重複 `endBackgroundTask`），確保鎖屏或退背景零掉檔。
- **壞檔保留與錯誤回報**：啟動讀檔若拋錯，`preserveCorruptProgressFile` 將原檔改名備份為 `explorer_progress.corrupt-yyyyMMdd-HHmmss.json` 並於介面顯示醒目錯誤橫幅，絕不靜默清空使用者紀錄。
- **未正常封存旅程補救**：開啟正式探索時於 `UserDefaults` 標記起始時間；若 App 異常閃退重開，`archiveUnfinishedFormalJourneyOnLaunchIfNeeded` 會自動從 `routeHistory` 回收尚未歸檔的軌跡段並封存至 SwiftData。

### 3.3 SwiftData `VersionedSchema` V1 → V2 遷移

實作於 [`App/UI/Persistence/JourneySwiftDataStore.swift`](../App/UI/Persistence/JourneySwiftDataStore.swift)：

- 完整未壓縮的歷史旅程紀錄（含 `routePointsData`、`eraCountsData`、爬升、經過古蹟）存放於 SwiftData `SDJourneyRecord`。
- 透過 `JourneyMigrationPlan` 定義 `.lightweight` 自動遷移：
  - **`JourneySchemaV1` (1.0.0)**：基礎旅程欄位。
  - **`JourneySchemaV2` (2.0.0)**：新增可選欄位 `timeZoneIdentifier: String?`（確保跨時區旅行的 7×4 探索節奏矩陣按當地時間計算）與 `activeDurationSeconds: Double?`。
- **橡皮擦雙向同步**：使用者在地圖上擦除漂移點時，`AppViewModel.eraseFog` 會同步呼叫 `journeyStore.applyErasure(...)`（內部委派 `JourneyAnalyzer.applyErasure`），將對應封存旅程內的漂移點一併切除並重算里程與摘要。

### 3.4 虛擬沙盒隔離（Virtual Sandbox）

實作於 `FogOfWarEngine.enterVirtualSandbox()` / `exitVirtualSandbox()`：

- 進入模擬探索模式（搖桿漫遊或主題路線模擬）前，先呼叫 `flushPersistenceNow()` 保護正式進度，再將正式 `_progress` 暫存於 `_formalProgressBeforeSandbox` 並切換至隔離的沙盒 `ExplorerProgress`。
- 沙盒期間：**禁止磁碟寫入**、**禁止寫入 SwiftData 正式旅程**、**禁止推送地理編碼佇列與點亮正式護照國家**，且 `RecapBuilder` 亦額外過濾 `journey.source == .virtualWalk`，徹底保證模擬漫步零污染真實足跡。
- 關閉模擬模式時，`exitVirtualSandbox()` 完整還原正式進度並觸發 `fogFullRefreshRevision` 重繪地圖。

### 3.5 加密校驗備份與 iCloud 雙向合併

- **本地版本化備份（[`Sources/MistCore/IO/BackupManager.swift`](../Sources/MistCore/IO/BackupManager.swift)）**：`BackupArchive`（`schemaVersion = 1`）整合完整 `ExplorerProgress`（含手札、地名印記、飛行航線）與 SwiftData `journeys`，以確定性 **FNV-1a 64-bit** 校驗和防損毀篡改；支援 `.overwrite` 與 `.mergeSafely`（取較高重訪次數、合併古蹟／獎章／獎狀／旅程聯集）。
- **iCloud 同步（[`App/UI/Persistence/CloudSyncManager.swift`](../App/UI/Persistence/CloudSyncManager.swift)）**：透過 `FileManager.url(forUbiquityContainerIdentifier: nil)` 讀寫 `Documents/MistOfEras_CloudSync.json` 並執行 `.mergeSafely` 雙向合併，同時以 `NSUbiquitousKeyValueStore` 同步探索者署名與主題偏好；無容器環境（模擬器或未啟用 Capability）安全降級提示而不崩潰。

---

## 4. 外部資料來源、感測服務與隱私設計

### 4.1 3,550 座雙層文化資產資料庫與多語系資產

所有內建資料打包於 [`Sources/MistCore/Resources/`](../Sources/MistCore/Resources/)，透過 SwiftPM `.process("Resources")` 與 Xcode Bundle 載入：

| 檔案 | 規模 | 構成與授權 |
|---|---:|---|
| `landmarks.json` | **3,550 處**（173 國／地區） | 採雙層分級（`LandmarkContentTier`）：**14 處 `.featured` 典藏精選**（含完整深度故事、建築亮點、冷知識與時代地層）＋ **3,536 處 `.standard` 史蹟登錄**。<br>依來源區分：臺灣文化資產 **2,304 處**（其中 `boch-*` 2,257 處來自**文化部文資局開放資料 OGDL 1.0**）＋ 全球 **1,246 處**（UNESCO 世界遺產 1,237 處與精選世界名勝，取自 UNESCO WHC / Wikidata CC0 / Wikipedia CC BY-SA 4.0，由 `scripts/build_landmark_packs.py` 建置）。 |
| `landmarks_i18n.json` | **1,251 筆** | 14 處精選故事古蹟與 1,237 處世界遺產之英文／日文譯文，由 `LandmarkLocalizationStore` 載入。 |
| `l10n.json` | **1,152 組詞條 × 2 語系** | 完整 `en` / `ja` UI 與領域文本對照表（全專案 0 漏翻），由 `AppLocalization`（`L10n`）支援免重啟即時切換。 |
| `countries.geojson` | **242 國／地區** | Natural Earth 公有領域國界多邊形，供 `CountryResolver` 純離線判定與足跡護照世界地圖繪製。 |

> **內容管理後台（`cms/`）**：專案另備有部署於 Vercel ＋ Supabase 的 Payload CMS 後台（詳見 [`cms/README.md`](../cms/README.md)），支援投稿與審核精選故事，透過 [`scripts/sync_cms_stories.py`](../scripts/sync_cms_stories.py) 雙向同步並自動寫入 `HistoricalLandmark.contributors` 貢獻者署名。

### 4.2 離線國界解析與隱私優先城市反查

1. **純離線國家判定（[`Sources/MistCore/Engine/CountryResolver.swift`](../Sources/MistCore/Engine/CountryResolver.swift)）**：
   - 載入 242 組 Natural Earth `Polygon` / `MultiPolygon`（含外環與內洞 `holes`），先比對國家級與單多邊形 Bounding Box，再執行 Ray-Casting 點在多邊形演算法。
   - **完全離線運作、零網路傳輸**，每次定位與回填（`backfillVisitedCountries`）皆可直接點亮護照國家。
2. **60 秒限流城市反查與隱私開關（[`App/Map/PlaceGeocodingService.swift`](../App/Map/PlaceGeocodingService.swift)）**：
   - 座標先離散化為 **5 km 粗網格（`CoarsePlaceGrid`）**，同一 5 km 區塊僅反查一次，避免重複呼叫 Apple `CLGeocoder`。
   - 嚴格強制 **每 60 秒最多 1 次請求**（`defaultMinIntervalSeconds = 60.0`），離線失敗時保留並持久化佇列至 `UserDefaults`，恢復連線後自動補查；內建臺灣 22 縣市正規化（統一 `台`→`臺`、排除區名覆蓋縣市名）。
   - **隱私開關（`isCityGeocodingEnabled`）**：使用者於設定關閉後，立即取消排程，**絕不傳送任何座標給 Apple 線上地理編碼服務**，且完全不影響離線國家護照統計。

### 4.3 低耗電地理圍欄（嚴守 iOS 20 圍欄上限）

實作於 [`App/Map/HeritageGeofenceManager.swift`](../App/Map/HeritageGeofenceManager.swift)：

- 嚴格遵守 iOS CoreLocation 單一 App 同時監測上限 **`maxMonitoredRegions = 20`**（並扣除任何非本 App 註冊的系統圍欄名額）。
- 使用 O(N) 平方等距預選 ＋ 精確 Haversine 決選（`selectNearestLandmarks`），優先挑選尚未達守護者（`visitCount < 3`）的最近 20 座古蹟，增量 diff 新增／移除 `CLCircularRegion`（半徑下限 80m 以配合系統蜂巢／Wi-Fi 圍欄靈敏度）。
- 結合 `startMonitoringSignificantLocationChanges()`，當使用者位移超過 **`1,000m`**（`defaultRefreshDistanceMeters`）時自動輪替最近的 20 座古蹟圍欄；進入圍欄時觸發 `handleGeofenceLandmarkEntry`（先插 `markTrackBreak()` 再解鎖），並依 `isArrivalNotificationEnabled`（預設 `true`，持久化於 `UserDefaults`）決定是否發送本地靠近提醒通知（關閉時仍照常完成解鎖與紀錄，不打擾使用者）。

### 4.4 飛行大圓航弧（與地面迷霧嚴格分離）

實作於 [`Sources/MistCore/Models/FlightRecord.swift`](../Sources/MistCore/Models/FlightRecord.swift)、`FogOfWarEngine.addFlights` 與 `ExplorationMapView.syncFlightArcs`：

- **球面大圓演算法**：`FlightRecord.greatCircleSegments(steps: 64)` 將起訖經緯度轉為三維單位球面直角座標執行 SLERP（球面線性插值），偵測相鄰點經度跨距 `> 180°` 時，以線性交點精準切分於 `±180°` 換日線，避免跨太平洋航線橫劈整張地圖。
- **機場與匯入**：內建 **41 座** 臺灣與全球主要機場（`AirportCatalog`），並提供 `FlightCSVImporter` 支援 IATA 機場代碼與經緯度雙模式匯入。
- **防灌水隔離原則**：航線於地圖繪製在 `FogOverlay` 上方（`FlightArcPolyline`），僅在足跡護照中點亮起飛／降落國家與機場城市，並獨立呈現於回顧特展飛行統計——**絕對不清除任何地面迷霧、不計入探索面積、不計入步行／探索總里程**。

### 4.5 定位省電檔位與中國大陸 GCJ-02 轉換

- **三段定位精度（`TrackingPowerProfile` + `LocationTrackingService`）**：
  | 檔位 | `distanceFilter` | 目標精度 | 雜訊拋棄門檻 | 迷霧插值步距 | 系統自動暫停 |
  |---|---:|---:|---:|---:|---|
  | **精準跑步** (`highAccuracy`) | `5m` | `Best` (5m) | `35m` | `10m` | 關閉 |
  | **日常平衡** (`balanced`) | `15m` | `10m` | `65m` | `12m` | 開啟 |
  | **長途省電** (`batterySaver`) | `40m` | `100m` | `120m` | `15m` | 開啟 |
- **座標基準轉換（`CoordinateConverter.DatumConversionMode`）**：支援標準 WGS-84 與中國大陸境內自動 GCJ-02 偏移校正，確保實地軌跡與底圖街道吻合。

### 4.6 Google Maps 時間軸匯入器（4 種格式自動偵測與空地分離）

實作於純 `Foundation` 模組 [`Sources/MistCore/IO/GoogleTimelineImporter.swift`](../Sources/MistCore/IO/GoogleTimelineImporter.swift)：

- **四格式自動偵測（`GoogleTimelineFormat`）**：
  1. `.semanticSegmentsJSON`：2024+ 手機本機匯出 JSON（頂層 `semanticSegments`，支援 `timelinePath` 內 `"25.0476°, 121.5111°"` 與 `"geo:lat,lon"`、`visit.topCandidate.placeLocation.latLng`、`activity.start`/`end` 與活動類型）。
  2. `.takeoutRecordsJSON`：舊版 Google Takeout `Records.json` / `Location History.json`（頂層 `locations`，`latitudeE7`/`longitudeE7 ÷ 1e7`、`timestamp` / `timestampMs`，自動過濾 `accuracy > 500m` 或非 finite 值）。
  3. `.semanticHistoryJSON`：舊版 Takeout `Semantic Location History/*.json`（頂層 `timelineObjects`，解析 `placeVisit` 與 `activitySegment` 之 `waypointPath` / `simplifiedRawPath`）。
  4. `.kml`：Google Maps 時間軸 `.kml`（透過 `XMLParser` 解析 `<gx:Track>`、`<LineString>` 與 `<Point>`）。
- **飛行與地面智慧分離演算法**：
  - 凡活動類型為 `FLYING`（不分大小寫），或相鄰點距離 **`> 150 km`** 且估算時速 **`> 300 km/h`**，自動轉為 `FlightRecord`（起降點在 `AirportCatalog` 任一機場 **`60 km`** 內時自動吸附 IATA 代碼與機場名稱，否則透過離線 `CountryResolver` 對應國碼與地區名），經 `engine.addFlights(...)` 繪製為大圓航弧並點亮起降護照國籍，**絕不清除海洋迷霧、絕不灌水步行面積與距離**。
  - 其餘地面軌跡與停留點逐段執行 `engine.markTrackBreak()` → `engine.processLocation(...)`（函式尾端以 `defer { engine.markTrackBreak() }` 保護不與後續即時 GPS 誤連），沿用 `≤ 35m` 緊密半徑＋中心迷霧格雙重檢核補解鎖古蹟，並封存為 `JourneySource.googleTimeline` 旅程寫入 SwiftData。
