# 時代迷霧 Mist of Eras — 產品功能規格與開發交接指南

> 本文件供新進工程師、設計師與 QA 快速掌握「時代迷霧（Mist of Eras）」的完整產品功能、四分頁資訊架構、本機建置／測試指令、全部模擬器啟動參數以及上架前人工核對項目。所有規格皆以專案現行程式碼為準。

---

## 1. 資訊架構：四個頂層主分頁（`AppTab`）

主容器 [`App/UI/Views/MainTabView.swift`](../App/UI/Views/MainTabView.swift) 採用精簡四分頁浮動底欄（單一 `accent` 選中淡膠囊）：

| 分頁 (`AppTab`) | 標題 | SF Symbol | 主畫面與核心職責 |
|---|---|---|---|
| `.explore` | 探索地圖 | `map.fill` | [`ExploreView`](../App/UI/Views/ExploreView.swift)：全螢幕迷霧探索地圖、百年古地圖疊圖、年代時間軸、GPS 漂移橡皮擦、主題路線導引、飛行大圓航線；模擬模式開啟時於底部呈現虛擬搖桿與調速面板。 |
| `.atlas` | 遺跡圖鑑 | `books.vertical.fill` | [`HeritageAtlasView`](../App/UI/Views/HeritageAtlasView.swift)：內含 4 子分頁——**遺跡目錄（3,550 處雙層文資庫）**、**史蹟誌（歷史上的今天／地名由來／歷史人物）**、**區域統計與臺灣世界對照年表**、**封存旅程紀錄（SwiftData）**。 |
| `.achievements` | 獎章護照 | `medal.fill` | [`AchievementsView`](../App/UI/Views/AchievementsView.swift)：**足跡護照（242 國世界地圖與臺灣 22 縣市網格）**、**11 展廳季度／年度回顧特展入口**、**24 枚榮譽獎章（含全國古蹟日限定章）**、**精裝朱砂認證獎狀牆**、**飛行航線日誌** 與 **9:16 博物館足跡海報**。 |
| `.settings` | 設定 | `gearshape.fill` | [`DataManagementSheet(isEmbeddedInTab: true)`](../App/UI/Views/DataManagementSheet.swift)：一鍵直達設定中樞——依使用頻率排列：探索記錄總開關 → 定位省電精度 → 外觀與主題工坊 → 即時多國語言 → 模擬探索模式 → 語音導覽／地理圍欄／城市反查隱私 → 飛行航線與軌跡匯入 → iCloud 同步 → 備份還原與資料來源授權。 |

---

## 2. 完整功能規格藍圖

### 2.1 探索地圖與預設自動記錄
- **預設自動開啟真實記錄與智慧自動分段歸檔（`AppViewModel.isAutoExplorationEnabled`，預設 `true`）**：
  - 正常啟動且未開啟模擬模式時，App 取得定位權限後即自動啟動真實 GPS 迷霧記錄（**絕不自動啟動虛擬玩家亂走路**）；停留 **≥ 30 分鐘**、跨當地午夜且間隔 **≥ 10 分鐘**，或跨城位移 **> 5 km** 時，引擎會自動將前段軌跡封存為獨立 SwiftData 旅程（`autoArchivedJourney`），無需手動開關即可整理每一趟出門足跡。
  - 探索地圖移除了底部佔空間的大型「開始探索」按鈕，維持 **≥ 70%** 地圖露出面積，僅於右下保留極簡「詳細」膠囊（展開省電檔位、最近 3 處未解鎖古蹟 8 方位導引、主題路線與地圖顯示密度）。
  - 需要暫停記錄時，使用者前往「設定」分頁最上方關閉 **「自動探索記錄」**，系統立即暫停 GPS 並自動將本趟軌跡封存為 SwiftData 旅程；此時探索地圖頂部膠囊與底部會顯示「已暫停記錄」提示並提供一鍵跳轉設定。
- **街區初始視野、定位箭頭縮放與切分頁記憶（對標 Google Maps Zoom ~17）**：地圖初始開啟與點擊定位箭頭 `recenterOnPlayer()` 皆採用 **`spanMeters = 380m`**（`MapCameraCommand.focusPlayer` 預設 `380m`、`flyToLandmark` 預設 `350m`、啟動模擬搖桿聚焦 `420m`）；`MainTabView` 常駐保留 `ExploreView` 並記憶 `lastMapRegion`，切換其他分頁再返回探索地圖時鏡頭縮放完全不重置。
- **迷霧筆觸與重訪熱度**：支援點陣（`.stippledDotMatrix`，預設）與柔邊（`.softFeathered`）兩種筆觸；重訪 4 階熱度（初探 1x／熟悉 2–3x／熟門熟路 4–7x／傳奇常客 8+x）具防停留灌水保護。
- **緊密古蹟解鎖**：古蹟解鎖上限嚴格收緊至 **`≤ 35m`**（`FogConfiguration.maxLandmarkUnlockRadiusMeters = 35.0`），且須同時確認該古蹟中心格點迷霧已撥開才解鎖，杜絕隔街誤解鎖。
- **GPS 漂移橡皮擦**：右側工具列可切入橡皮擦模式（單指塗抹擦除漂移迷霧與軌跡，雙指正常平移縮放），支援最多 **20 步復原**，並同步更新已封存的 SwiftData 旅程里程與統計。

### 2.2 模擬探索沙盒（虛擬搖桿 ＋ 調速面板）
- 入口位於「設定 → 模擬探索模式（預設關閉）」。
- 開啟後自動進入隔離的虛擬沙盒（`enterVirtualSandbox()`），探索頁底部浮現 `VirtualJoystickView` 虛擬搖桿、定速巡航鎖定（Cruise Lock）與 5 段調速面板（`VirtualSpeedPreset`）：
  - **散步** `4 km/h` / **慢跑** `9 km/h`（預設）/ **單車** `20 km/h` / **車行** `60 km/h` / **快速** `120 km/h`（均安全低於 70 m/s ≈ 252 km/h 跳點防呆門檻）。
- 進入模擬模式時搖桿初始油門 `throttle = 0` 原地待命，不主動移動；關閉模擬模式後自動退出沙盒並依 `isAutoExplorationEnabled` 恢復真實 GPS 記錄，正式進度零污染。

### 2.3 百年古地圖疊圖（C2）
- 實作於 [`App/Map/HistoricalMapOverlay.swift`](../App/Map/HistoricalMapOverlay.swift)，提供 4 種圖層（`HistoricalMapLayer`）：
  1. `modern`：Apple MapKit 現代底圖
  2. `taiwan1904FortMap`：1904 明治版二萬分之一臺灣堡圖（`JM20K_1904`）
  3. `taiwan1921Topographic`：1921 大正二萬五千分之一日治地形圖（`JM25K_1921`）
  4. `taiwan1945CityPlan`：1945 美軍繪製臺灣城市平面圖（`AMCityPlan_1945`）
- 掛載於 `FogOverlay` 正下方（`insertOverlay(..., below: fogOverlay)`），達成「未探索處覆蓋迷霧，走到哪才露出百年前街廓」效果，並支援 `0.25–1.0` 即時透明度滑桿。
- **授權保護**：目前以 `#if DEBUG` 控制 `HistoricalMapLayer.isAvailable`，正式上架取得中研院 GIS 中心書面授權前於 Release 關閉。

### 2.4 3,550 座雙層文資圖鑑、預設「已解鎖」典藏視角、初訪全解鎖與時代地層（C3）
- 內建 **3,550 座**歷史遺跡（臺灣 2,304 處 ＋ 全球 UNESCO 世界遺產與名勝 1,246 處；14 處 `.featured` 深度典藏 ＋ 3,536 處 `.standard` 史蹟登錄）。
- **遺跡圖鑑預設優先顯示「已解鎖（已擁有）」**：快速篩選膠囊順序為 **`已解鎖`（預設） / `精選故事` / `全部` / `想去`**，讓使用者一進圖鑑即欣賞自身收藏而不會直接撞見大量鎖頭；當尚未解鎖任何古蹟時，顯示克制博物館空狀態卡片並提供一鍵跳轉至 **「精選故事（14 座）」** 與 **「瀏覽全部古蹟」** 按鈕。
- **初訪即全解鎖 ＋ 熟客三階印記（4 小時嚴格重訪防灌水）**：第 1 次親臨現場即完整解鎖全部歷史故事、建築亮點與冷知識（絕不將內容鎖在多次重訪之後），並可記錄個人旅行手札與心情標籤；重訪須實際離開古蹟半徑**且**間隔滿 **4 小時**（`landmarkRevisitCooldownSeconds = 14,400s`）才累積「初訪 1 次 → 熟客 2 次 → 守護者 3+ 次」印記與朱砂印章角飾。
- **時代地層剖面（`LandmarkEraLayer`）**：於精選古蹟故事頁呈現同一地點跨時代的垂直演變時間軸（如大員／荷西 → 明清 → 日治 → 戰後當代）。
- **CMS 貢獻者署名**：由後台同步的故事於故事頁底部呈現撰稿／校對貢獻者名單（`contributors`）。

### 2.5 史蹟誌：本地／全球歷史上的今天、地名由來、歷史人物、對照年表（C4 / C6 / C7 / C8）
- **本地／全球歷史上的今天（[`HistoricalDailyEvent.swift`](../Sources/MistCore/Models/HistoricalDailyEvent.swift)）**：
  - 內建 **38 則**涵蓋全 12 個月之真實史蹟事件（18 則臺灣史蹟 ＋ 20 則橫跨日、義、希、法、英、土、秘、美、埃、印、柬、約的全球世界遺產大事）。
  - 支援使用者即時切換 `DailyHistoryScope`：
    - `.local`（所在／已訪地區・預設）：優先比對目前所在國家（透過 `CountryResolver` 離線解析）→ 已造訪國家 → 預設臺灣，若該地區尚無典藏事件則優雅降級至全球並標示來源標籤。
    - `.global`（全球史蹟）：直接於全部 38 則全球事件中配對今日或最接近日期（同日優先呈現已解鎖關聯古蹟）。
- **臺灣古地名由來印記（[`PlaceNameOrigin.swift`](../Sources/MistCore/Models/PlaceNameOrigin.swift)）**：收錄 **12 座**經典古地名（萬華艋舺、大稻埕、高雄打狗、基隆雞籠、嘉義諸羅、新竹竹塹、臺南府城、鹿港鹿仔港、淡水滬尾、安平大員、宜蘭蛤仔難、臺東卑南），走進 800–1,500m 範圍自動觸發浮動印記並永久收藏。
- **歷史人物足跡（[`HistoricalFigure.swift`](../Sources/MistCore/Models/HistoricalFigure.swift)）**：串聯 **鄭成功、沈葆楨、劉銘傳、八田與一** 4 位關鍵人物與其實際關聯古蹟，即時追蹤集齊進度。
- **臺灣與世界對照年表（`WorldChronicleCatalog`）**：內建 **20 組**跨越西元前 447 年至 1980 年之世界歷史座標，於個人歷史時間軸為每座解鎖古蹟自動配對同時期世界大事。

### 2.6 足跡護照、11 展廳回顧特展、飛行航線、獎章與 9:16 海報
- **足跡護照（[`FootprintPassportView.swift`](../App/UI/Views/FootprintPassportView.swift)）**：以 242 國離線多邊形繪製世界足跡畫布（點亮國家著以主題強調色），搭配國家雙環郵戳朱砂印章牆、臺灣 22 縣市探索網格與已造訪城市清單。
- **11 展廳季度／年度回顧特展（[`RecapExhibitionView.swift`](../App/UI/Views/RecapExhibitionView.swift) ＋ [`RecapBuilder.swift`](../Sources/MistCore/Engine/RecapBuilder.swift)）**：
  - 自動列示 **近 4 季**（當季＋前三季）與 **今年、去年年度特展**（確保跨年後仍可完整回顧去年年度特展）；期間內具 ≥ 3 趟真實旅程（嚴格排除模擬漫步）即達開展資格。
  - 點擊左側 30% 上一廳、右側 70% 下一廳、長按暫停、自動略過無資料之空展廳、每季首日 09:00 本地開展通知。
  - **11 展廳完整清單**：
    1. 第一展廳 · 序幕（期間封面與總覽）
    2. 第二展廳 · 足跡尺度（里程與爬升趣味比喻：400m 操場／半馬／環島％／臺北 101／玉山高度 ＋ 飛行航程獨立摘要）
    3. 第三展廳 · 點亮版圖（期間新撥開迷霧格點地圖預覽）
    4. 第四展廳 · 新國家與城市（期間首度踏足之國家與城市）
    5. 第五展廳 · 時代長廊（各歷史時期探索分布）
    6. 第六展廳 · 古蹟典藏（期間解鎖古蹟清單）
    7. 第七展廳 · 探索節奏（依各旅程原始時區計算之 **7 星期 × 4 時段** 熱度矩陣與最活躍出征時段）
    8. 第八展廳 · 榮譽印記（期間獲頒獎章與認證獎狀）
    9. 第九展廳 · 手札摘句（期間撰寫之旅行筆記精選）
    10. 第十展廳 · 下檔預告（依最近足跡推薦下一座未解鎖古蹟）
    11. 第十一展廳 · 典藏紀念海報（4 格式社群海報／透明貼紙匯出與 IG 限動直連）
- **榮譽獎章與全國古蹟日限定章（[`Medal.swift`](../Sources/MistCore/Models/Medal.swift)）**：共 **24 枚** 獎章，涵蓋迷霧面積、累計／單次里程、時代／文資等級門檻收集、重訪深耕、國家／城市／臺灣 22 縣市全制霸，以及每年 **9/15–9/25「全國古蹟日限定章」**（`heritageDayVisit(month: 9, startDay: 15, endDay: 25)`）。
- **五階朱砂落印認證獎狀**：每解鎖古蹟或獲得獎章皆頒發對應五階形制（八角御璽／重框方印／點陣圓印／書卷橢圓／雙環郵戳）之羊皮紙獎狀，支援自訂署名、4 種社群比例（含透明朱砂認證貼紙）與 IG 限動直連／系統分享。
- **飛行大圓航線日誌（[`FlightLogSheet.swift`](../App/UI/Views/FlightLogSheet.swift)）**：手動挑選 41 座內建機場或透過 CSV（IATA 代碼／經緯度）批次匯入飛行紀錄；地圖上繪製跨換日線不劈圖的球面大圓航弧，點亮護照起訖國與機場城市，**零清除迷霧、零灌水步行距離與面積**。
- **5 條真實主題步行路線（[`ThemedRoutesSheet.swift`](../App/UI/Views/ThemedRoutesSheet.swift)）**：臺北府城古蹟巡禮、北門大稻埕老街漫步、淡水河岸洋樓夕照、萬華艋舺百年寺街、府城雙堡古道縱走，支援於真實地圖上預覽引導並追蹤沿線解鎖進度。
- **社群多格式分享與一鍵 IG 限動直連（[`SocialShareService.swift`](../App/UI/Services/SocialShareService.swift)）**：全面套用於 **足跡海報（[`FootprintPosterSheet.swift`](../App/UI/Views/FootprintPosterSheet.swift)）**、**典藏獎狀（[`CertificateDetailView.swift`](../App/UI/Views/CertificateDetailView.swift)）** 與 **回顧特展第 11 展廳（[`RecapExhibitionView.swift`](../App/UI/Views/RecapExhibitionView.swift)）**：
  - **4 種輸出格式（`SocialShareFormat`，3x 精準渲染）**：
    1. `9:16 限動`（`.story9x16`，`1080 × 1920 px`，預留上下安全區 `56pt / 64pt` 避開限動介面遮擋）
    2. `4:5 貼文`（`.post4x5`，`1080 × 1350 px`）
    3. `1:1 方卡`（`.square1x1`，`1080 × 1080 px`）
    4. `透明貼紙`（`.transparentSticker`，`1080 × 1080 px` 保留 Alpha 透明通道 PNG，可直接疊加於現場實景照上使用）
  - **一鍵 IG 限動直連與優雅降級**：於 [`App/Info.plist`](../App/Info.plist) 宣告 `LSApplicationQueriesSchemes`（`instagram-stories`、`facebook-stories`、`line`、`barcelona`）與 `MistMetaAppID`；已安裝 Instagram 時以 5 分鐘自動過期 `UIPasteboard`（`.transparentSticker` 傳 `stickerImage`、其餘傳 `backgroundImage` ＋ 上下底色）直開 `instagram-stories://share`；未安裝 IG 或於模擬器時自動提示並降級為原生 `UIActivityViewController` 系統分享表（保留透明底 `.png` 暫存檔與三語文案，支援 Threads／LINE／X／儲存相簿）。

### 2.7 跨服務整合：Google 時間軸、HealthKit、iCloud、多語系與語音導覽
- **Google Maps 時間軸匯入（`GoogleTimelineImporter`）**：於「設定 → 時間軸、GPX 與軌跡匯入」一鍵匯入 4 種真實匯出格式——2024+ 手機本機 `semanticSegments` JSON（匯出路徑：`Google Maps › 你的時間軸 › 位置與隱私設定 › 匯出時間軸資料`）、舊版 Takeout `Records.json`、`Semantic Location History` JSON 與 `.kml`。自動分離 `FLYING` 或跨海高速（`> 150 km` 且 `> 300 km/h`）航段為大圓飛行航弧（60 km 內吸附機場代碼），地面段落則補撥迷霧、依 ≤ 35m 規則補解鎖古蹟並寫入 SwiftData（`JourneySource.googleTimeline`）；另提供「匯入範例 Google 時間軸（臺北步行＋飛往東京）」一鍵體驗。
- **HealthKit 匯入（`HealthKitWorkoutImporter`）**：唯讀最近 90 天步行／跑步／健行／單車路線，依 `workout.uuid` 去重避免重複匯入，自動撥開迷霧並封存旅程。
- **iCloud Drive 同步（`CloudSyncManager`）**：以 `.mergeSafely` 雙向合併本機與雲端紀錄，並透過 `NSUbiquitousKeyValueStore` 同步探索者姓名與主題偏好。
- **GPX／CSV 軌跡匯入匯出**：支援單段／多段 GPX 匯入與完整 GPX 匯出、`CSVTrackImporter` 與本機校驗備份（`BackupManager`）。
- **獨立「通知設定」區塊（預設雙開關皆開啟）**：於「設定」分頁集中管理本機推播偏好與系統通知權限狀態（系統層關閉時提供一鍵「前往系統設定開啟」）：
  - **路過古蹟提醒**（`isLandmarkNotificationEnabled`，預設 `true`）：雙向同步 `HeritageGeofenceManager.isArrivalNotificationEnabled` 並涵蓋背景解鎖新古蹟提醒；關閉後仍照常在背景記錄足跡與解鎖古蹟，但不再彈出通知。
  - **季度與年度回顧開幕通知**（`isRecapNotificationEnabled`，預設 `true`）：管理每季首日 09:00 特展開幕提醒；關閉時立即清除所有待發之 `mist_of_eras.recap_opening.*` 排程通知。
- **即時三語切換 ＋ 語音導覽**：支援「跟隨系統／繁體中文／English／日本語」免重啟全介面切換（1,152 組 UI 詞條全站 0 漏翻 ＋ 五階朱砂印章三語刻字 ＋ 1,251 處地標譯文）；[`StorySpeechService`](../App/UI/Services/StorySpeechService.swift) 自動依現行語言切換 `zh-TW` / `en-US` / `ja-JP` 語音朗讀故事，設定 `.playback` + `.duckOthers` 溫柔壓低背景音樂，並支援「抵達自動播報」開關。
- **桌面小工具快照（`WidgetSnapshotStore`）**：每次存檔同步輸出輕量 `widget_snapshot.json`（預設容器 `group.com.mistoferas.app`，尚未建立 Widget Extension Target 前自動降級寫入 `Application Support/MistOfEras/`）。

---

## 3. 新開發者環境建置與測試指令

### 3.1 環境需求
- **macOS 14+**
- **Xcode 16+**（Swift 6.0 工具鏈，支援 iOS 17+ SDK）
- **Python 3**（僅執行文資資料建置 `scripts/build_landmark_packs.py` 或 CMS 同步 `scripts/sync_cms_stories.py` 時需要）

### 3.2 常用建置與驗證指令

```bash
# 1. 執行純 Swift 核心引擎單元測試（目前 79 項測試 / 17 套件，秒級完成）
swift test

# 2. 靜態檢查 Xcode 專案檔與 Info.plist 語法
plutil -lint MistOfEras.xcodeproj/project.pbxproj App/Info.plist

# 3. 檢查設計系統品質門檻（寫死字級須為 0、漸層須 < 10）
grep -rn 'font(\.system(size:' App/UI/ | wc -l
grep -rnE '(LinearGradient|RadialGradient|AngularGradient)\(' App/UI/ | wc -l

# 4. 查詢可用 iOS 模擬器並執行無簽章 Debug 編譯驗證
xcrun simctl list devices available
xcodebuild -project MistOfEras.xcodeproj \
  -scheme MistOfEras \
  -configuration Debug \
  -destination 'platform=iOS Simulator,name=iPhone 16 Pro' \
  CODE_SIGNING_ALLOWED=NO \
  clean build
```

> **實機除錯小提示**：Debug Build Configuration 已預設指向 [`App/MistOfEras-Debug.entitlements`](../App/MistOfEras-Debug.entitlements)（僅含 HealthKit、排除 iCloud），因此使用免費 Personal Team Apple ID 也能直接安裝到實機測試；Release 則使用完整的 [`App/MistOfEras.entitlements`](../App/MistOfEras.entitlements)（含 HealthKit ＋ iCloud）。

---

## 4. 模擬器啟動測試參數完整清單

所有參數定義於 [`App/UI/ViewModel/AppViewModel.swift`](../App/UI/ViewModel/AppViewModel.swift) 的 `applyLaunchArguments(_:)`，可於 Xcode Scheme → Run → Arguments Passed On Launch 或 `xcrun simctl launch` 傳入組合使用：

| 啟動參數 | 參數值範例 | 實際作用 |
|---|---|---|
| `-resetProgress` | *(無)* | 啟動時先清除所有本機迷霧、進度、SwiftData 旅程與待查地理編碼佇列 |
| `-demoShowcase` | *(無)* | 執行臺北古蹟巡禮 10x 快速模擬（撥開迷霧、解鎖北門與撫臺街洋樓並封存示範旅程） |
| `-visitDepthShowcase` | *(無)* | 於北門周邊建立 4 條平行測試廊道（1x / 3x / 6x / 10x）展示四階重訪熱度 |
| `-recapShowcase` | *(無)* | 產生跨多月份、多時區（臺北／京都／巴黎）之豐富示範資料並開啟 11 展廳特展 |
| `-recapPeriod` | `annual` \| `quarter` | 搭配 `-recapShowcase` 指定展示年度特展或第一季季度特展 |
| `-recapGallery` | `1`–`11` | 搭配 `-recapShowcase` 直接跳至指定展廳編號 |
| `-recapEntranceOnly` | *(無)* | 搭配 `-recapShowcase` 停留在獎章護照館的特展入口頁而不直接彈出全螢幕特展 |
| `-importSampleGPX` | *(無)* | 匯入內建臺北範例 GPX 軌跡並聚焦北門 |
| `-dismissUnlock` | *(無)* | 搭配 `-demoShowcase` 或 `-importSampleGPX` 略過解鎖慶祝遮罩 |
| `-openStory` | *(無)* | 搭配 `-demoShowcase` 直接開啟「臺北府城北門」故事頁 |
| `-revisitNorthGate` | *(無)* | 搭配 `-demoShowcase -openStory` 模擬重訪北門達守護者階段並寫入範例手札 |
| `-openCertificate` | *(無)* | 搭配 `-demoShowcase` 直接開啟首張頒發之朱砂認證獎狀 |
| `-autoStartVirtual` | *(無)* | 啟動時自動進入虛擬路線巡禮並開始移動（未帶此參數時真實模式絕不自動亂走） |
| `-enableSimulation` | *(無)* | 啟動時開啟模擬探索模式（進入虛擬沙盒並顯示搖桿，初始原地待命） |
| `-speed10x` | *(無)* | 將虛擬路線倍速設為 10 倍速 |
| `-openEraserDemo` | *(無)* | 開啟橡皮擦模式並於撫臺街預先擦除一點以展示復原就緒狀態 |
| `-eraFilter` | `prehistoricAndAncient` \| `dutchAndSpanish` \| `mingQing` \| `japaneseEra` \| `modernHeritage` \| `worldWonders` | 展開年代時間軸並套用指定歷史時期篩選 |
| `-historicalMap` | `modern` \| `taiwan1904FortMap` \| `taiwan1921Topographic` \| `taiwan1945CityPlan` | 啟動時直接套用百年古地圖疊圖（限 `HistoricalMapLayer.isAvailable == true`） |
| `-fogStyle` | `stippledDotMatrix` \| `softFeathered` | 指定迷霧邊緣筆觸風格 |
| `-landmarkDensity` | `smart` \| `featuredAndUnlockedOnly` \| `allClustered` | 指定地圖古蹟標記 LOD 密度模式 |
| `-importSampleFlights` | *(無)* | 匯入內建 3 條範例飛行航線（`TPE→NRT`、`NRT→CDG`、`CDG→FCO`） |
| `-importSampleGoogleTimeline` | *(無)* | 匯入內建 Google 時間軸範例 JSON（臺北北門步行 ＋ `FLYING TPE→NRT` 大圓航弧 ＋ 東京淺草漫步） |
| `-openFlightLog` | *(無)* | 啟動時直接開啟飛行航線日誌頁 |
| `-enableGeofence` | *(無)* | 啟動時開啟低耗電地理圍欄監測 |
| `-openDataSheet` | *(無)* | 啟動時直接切換至第 4 分頁「設定」（`.settings`） |
| `-openThemeStudio` | *(無)* | 啟動時直接開啟外觀與主題工作室 |
| `-appLanguage` | `system` \| `zh-Hant` \| `en` \| `ja` | 指定 App 顯示語言與語音導覽語言 |
| `-appearance` | `system` \| `light` \| `dark` | 指定深淺色外觀模式 |
| `-theme` | `archivalGold` \| `imperialJade` \| `maritimeCartography` \| `kyotoVermilion` \| `classicalMarble` \| `nordicMist` | 指定 6 套主題預設之一 |
| `-atlasSection` | `catalog` \| `compendium` \| `regions` \| `journeys` | 指定遺跡圖鑑分頁初始子區塊（亦接受別名 `history`、`stats`、`timeline`） |
| `-openTab` | `explore` \| `atlas` \| `achievements` \| `settings` | 指定啟動時預設開啟之頂層分頁 |

---

## 5. 上架前人工檢查清單（Pre-Release Checklist）

完整可勾選版本維護於 [`docs/RELEASE_CHECKLIST.md`](./RELEASE_CHECKLIST.md)，上架 App Store 前必須由人工完成以下關鍵項目：

### 5.1 帳號、Signing 與 Capabilities
- [ ] **加入付費 Apple Developer Program**，並於 Xcode `MistOfEras` Target → Signing & Capabilities 填入正式 `DEVELOPMENT_TEAM`，確認 Bundle ID `com.mistoferas.app` 不再異動。
- [ ] **確認 HealthKit Capability**：核對 `App/MistOfEras.entitlements` 已於 Signing & Capabilities 生效，並於實機授權匯入一筆 Apple 健康步行／跑步紀錄。
- [ ] **建立並啟用 iCloud Capability**：於 Apple Developer Portal 建立容器 `iCloud.com.mistoferas.app`，勾選 **iCloud Documents** 與 **Key-value storage**；若需於 Debug 測 iCloud，將 Debug Build Configuration 的 `CODE_SIGN_ENTITLEMENTS` 切回 `App/MistOfEras.entitlements`，並在兩台實機驗證雙向合併還原。
- [ ] **App Group 與 Widget Extension（如需正式推出小工具）**：新增 Widget Extension Target，於主 App 與小工具同時開啟 App Group `group.com.mistoferas.app`，對接 `WidgetSnapshotStore`。
- [ ] **填入 Meta App ID（`MistMetaAppID`）**：於 Meta for Developers 建立 App 後，將正式 App ID 填入 [`App/Info.plist`](../App/Info.plist) 的 `MistMetaAppID` 鍵（目前為空字串佔位），讓 `instagram-stories://share?source_application=...` 攜帶正確來源歸因，並於實機驗證已安裝 Instagram 與未安裝降級系統分享兩種路徑。

### 5.2 中研院百年古地圖授權確認
- [ ] 正式去信**中央研究院人社中心 GIS 專題中心**確認「臺灣百年歷史地圖（1904 臺灣堡圖、1921 日治地形圖、1945 美軍城市圖）」WMTS 圖磚之 App 商用／上架授權。
- [ ] 若獲書面授權：將 [`App/Map/HistoricalMapOverlay.swift`](../App/Map/HistoricalMapOverlay.swift) 中 `#else` 分支的 `isAvailable = false` 改為 `true`，並依授權條款於 `DataManagementSheet.swift` 的「資料來源與授權」補齊指定出處。
- [ ] 若尚未取得授權：維持現狀，Release 自動隱藏古地圖圖層，不致違反圖磚授權。

### 5.3 實機鎖屏定位、效能與營運收尾
- [ ] **實機鎖屏背景定位測試**：於實體 iPhone 授予「永遠允許」定位權限，鎖屏實際步行 ≥ 500 公尺並經過至少一座古蹟，驗證：
  1. 鎖屏期間迷霧持續撥開且無 70 m/s 誤殺或直線跳點；
  2. 隔街（> 35m、迷霧未覆蓋古蹟）絕不誤解鎖，實際靠近 ≤ 35m 精準解鎖；
  3. 退至背景與重開 App 後零掉檔，關閉「自動探索記錄」即自動封存 SwiftData 旅程。
- [ ] **啟動效能實機量測**：以 Instruments（App Launch）量測首次解碼 `landmarks.json`（3,550 處）之主執行緒耗時；若超過 300ms 改採啟動背景預載。
- [ ] **資料同步與 CMS 安全**：改版前執行 `python3 scripts/build_landmark_packs.py` 與 `python3 scripts/sync_cms_stories.py pull` 後重跑 `swift test`；正式上線前輪替測試期所有 CMS API Key 與 Supabase 密碼，並設定 App Store 隱私權政策網址與隱私標籤。
