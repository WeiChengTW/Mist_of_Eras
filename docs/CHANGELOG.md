# 時代迷霧 Mist of Eras — 里程碑演進與架構決策紀錄

> 本文件依據實際 `git log` 演進脈絡整理專案自初版核心至現行完整架構的各階段里程碑，並記錄重要產品與技術取捨（Architecture Decision Records, ADR），供後續維護與迭代團隊理解每個設計背後的「為什麼」。

---

## 一、里程碑演進歷程（依 `git log` 實錄）

### 階段 0：純核心引擎與初版 iOS App（`7068af9` – `cc594b0`）
- **`ce2f3fc`** 建立純 `Foundation` Swift 6 套件 `MistCore`：Web Mercator Zoom-21 迷霧清除引擎、路徑插值、古蹟解鎖、GPX／CSV／備份 I/O 與首波單元測試。
- **`b948b7c`** 建立 `App/Map`：MapKit 迷霧渲染器、重訪熱度、定位省電檔位、中國大陸 GCJ-02 座標轉換與地圖主題色。
- **`acb4a97` / `cc594b0`** 建置多主題博物館 SwiftUI 介面、認證獎狀、資料管理與 `MistOfEras.xcodeproj` Shared Scheme。

### 階段 1：Milestone 2 深度互動與效能硬化（`9fe0947` – `e21dc06`）
- **`9fe0947` / `ccd39d7` / `4aaa7a6`** 導入 JSON 古蹟目錄、點陣半色調迷霧邊緣（`.stippledDotMatrix`）、單指 GPS 漂移橡皮擦＋20 步復原、年代時間軸、海拔爬升、個人手札、SwiftData 旅程歸檔、LZFSE 二進位迷霧儲存（`FogBinaryStore`）與 iOS 20 圍欄上限地理圍欄（`HeritageGeofenceManager`）。
- **`3301186`（Phase 1 正確性修復）** 修正資料遺失風險、壞檔備份、70 m/s 跳點防呆、虛擬沙盒隔離與防重複計分。
- **`3219dd5`（Phase 2 效能優化）** 單一來源雙檔存檔（剝離 JSON cells ＋ LZFSE 唯一來源）、800ms 節流序列背景 Actor 寫入、O(delta) 增量迷霧重繪與 `AppViewModel` 衍生統計快取。
- **`e21dc06`（Phase 3 打磨）** 地理圍欄自動解鎖整合、無障礙完善與死碼清理。

### 階段 2：「克制博物館」視覺重塑與重訪體驗改革（`72e1327` – `54e976f`）
- **`72e1327` / `fd978ef`** 全面翻新為 **Restrained Museum（克制博物館）** 設計系統：去鍍金漸層（117 處漸層壓至 `< 10`）、6 套主題 8 色 WCAG AA（≥ 4.72:1）重調、內嵌 SIL OFL 思源宋體 SemiBold、建立 `MistType`（0 處寫死字級）與 `Space`／`Radius`／單層 `cartographyGlass`，探索頁改採地圖優先佈局。
- **`062d828` / `7b50bea`** 產品體驗轉向：**初訪即全解鎖全部歷史故事與冷知識**，原三階解鎖改為榮譽性質的「初訪 → 熟客 → 古蹟守護者」印記。
- **`6d59367`** 重訪 4 階熱度改採 `CGContext.beginTransparencyLayer` 累積分層渲染與衍生峰值色，消除逐格疊加斑駁感。
- **`54e976f`** 定稿 **方案 C1（柔霧點陣雙層）** 1024×1024 App Icon。

### 階段 3：M1–M6 文化厚度、全球化與特展系統（`e453357` – `f03a58b`）
- **`e453357`（M1）** Natural Earth 242 國離線國界解析（`CountryResolver`）、60 秒限流城市反查佇列與隱私開關（`PlaceGeocodingService`）、SwiftData `VersionedSchema` V1→V2 遷移、無狀態 `RecapBuilder`。
- **`450efd0`（M2）** 匯入文化部文資局開放資料逾 2,200 處臺灣文資、建立 O(1) `LandmarkSpatialIndex` 與地圖聚合標記。
- **`5455e15`（M4）** 足跡護照（世界畫布、國家郵戳、臺灣 22 縣市網格）與全螢幕 **11 展廳季度／年度回顧特展**。
- **`6af3906`（M3）** Apple HealthKit 近 90 天路線匯入、iCloud Drive 雙向合併同步＋KVS、`AVSpeechSynthesizer` 故事語音導覽。
- **`8ea6963`（M5）** 5 條真實主題步行路線、最近未解鎖古蹟 8 方位導引、3x 9:16 博物館足跡海報與 `WidgetSnapshotStore`。
- **`a86f79b`（M6）** 百年歷史古地圖疊圖（1904 臺灣堡圖／1921 日治地形圖／1945 美軍城市圖）、時代地層剖面、12 座臺灣古地名由來、4 位歷史人物足跡、歷史上的今天、臺灣世界對照年表與 9/15–9/25 全國古蹟日限定章。
- **`4f8e228` / `79d5b6d` / `904c80b` / `b10f1c8`** 新增 Release/Debug 分離 `.entitlements`、古地圖授權前限 `#if DEBUG`、統計頁精簡（僅顯示有進度項目 ＋ `StatFormat` 簡寫）、整合 **1,237 處 UNESCO 世界遺產**（總數達 3,550 處）、統一文資等級並將獎章改為門檻制。
- **`a1949d9` – `8af57c8`** 建置 Payload CMS 精選故事後台（Vercel ＋ Supabase）與 `sync_cms_stories.py`、補齊全數 3,550 處繁中資料與貢獻者署名、導入 **繁中／English／日本語** 即時多語系引擎（`AppLocalization` ＋ `LandmarkLocalizationStore`）、跨年後保留去年年度特展（`f03a58b`）。

### 階段 4：探索手感精煉、五階印章、飛行航線、四分頁與 Google 時間軸匯入（`82de0cb` – 現況）
- **`82de0cb`** 設定開關式虛擬搖桿與 5 段調速面板、地圖智慧三級縮放 LOD（遠／中／近景動態裁剪，精選與已解鎖永不聚合）。
- **`80d3fa7`（M7 文化與體驗升級）**：
  - **五階統一風格差異化朱砂印章**（`SealGrade`：世界遺產八角御璽／國定重框方印／市定點陣圓印／歷史建築書卷橢圓／護照雙環郵戳）＋ 熟客／守護者框角朱點飾。
  - **飛行大圓航弧（`FlightRecord` ＋ `FlightLogSheet`）**：球面 SLERP 64 步跨換日線切分、41 座機場與 CSV 匯入，僅點亮起訖國／城市而不灌水地面迷霧與步行面積。
  - **本地／全球歷史上的今天**：擴充至 38 則臺灣＋全球 12 個月史蹟事件，支援 `DailyHistoryScope`（`.local` / `.global`）智慧切換。
  - **緊密古蹟解鎖半徑（`≤ 35m`）與迷霧中心格雙重檢核**：移除 `max(..., 95m)`，確保實際走近同路段且迷霧確實撥開覆蓋古蹟才解鎖（`JourneyAnalyzer` 與 `GPXCodec` 一致同步）。
  - **獨立第 4 分頁「設定」與預設自動記錄**：將設定由右上彈窗升格為頂層第 4 分頁；真實探索改為預設自動開啟記錄（移除底部佔空間「開始探索」大按鈕，暫停統一移至設定並自動封存旅程），並確保非模擬模式絕不自動移動虛擬玩家。
  - **遺跡圖鑑「已解鎖」優先與街區縮放對標 Zoom 17**：圖鑑快速篩選改預設顯示「已解鎖（已擁有）」（順序：`已解鎖 / 精選故事 / 全部 / 想去`）並附克制空狀態一鍵引導；定位箭頭與古蹟聚焦縮放收緊至 `380m` / `350m`（模擬搖桿 `420m`），對標 Google Maps Zoom ~17 街區尺度。
- **`a5a8a8c`（完整專案交接文件庫）**：新增 `docs/DESIGN_SYSTEM.md`、`docs/ARCHITECTURE.md`、`docs/PRODUCT_SPEC.md`、`docs/CHANGELOG.md` 並更新 `README.md` 導覽。
- **`7a1f0b1` / `11725a5`（Google Maps 時間軸匯入器 ＋ CMS Vercel 忽略規則）**：新增純 `Foundation` `GoogleTimelineImporter.swift` 與 `GoogleTimelineImporterTests.swift`，自動偵測 2024+ `semanticSegments` JSON、Takeout `Records.json`、`Semantic Location History` 與 `.kml`；智慧分離 `FLYING`／跨海高速段為大圓飛行航弧（不清海洋迷霧、不灌水步行面積），地面段落補撥迷霧與解鎖古蹟並以 `JourneySource.googleTimeline` 寫入 SwiftData；同步設定 `cms/vercel.json` `ignoreCommand` 避免非 CMS 變動觸發建置。
- **`5afbb70`（實機體驗硬化五連修，79/79 測試）**：
  - **全站多語 0 漏翻 ＋ 三語朱砂印章**：`l10n.json` 補齊至 1,138 組詞條（EN/JA 0 漏翻），`CinnabarSealView` 全面接入 `mistLanguage` 並套用英文緊湊字距防溢框。
  - **自動探索智慧分段歸檔**：`FogConfiguration` 新增 30 分鐘靜止／跨日 10 分鐘／跨城 5 km 自動切段封存至 `FogRevealResult.autoArchivedJourney`，由 `AppViewModel` 即時歸檔至 SwiftData。
  - **獨立「通知設定」雙開關**：設定頁新增「路過古蹟提醒」與「季度與年度回顧開幕通知」（預設皆開啟，附系統權限導引與即時取消排程）。
  - **380m 初始視野 ＋ 切分頁保留鏡頭**：`ExplorationMapView` 初始視野對齊 `380m × 380m`（Zoom ~17），`MainTabView` 常駐保留 `ExploreView` 並記憶 `lastMapRegion`。
  - **古蹟重複參觀 4 小時嚴格防灌水**：獨立 `landmarkRevisitCooldownSeconds = 4 小時` 且強制「離開半徑 **且** 滿 4 小時」才累計重訪次數。
- **社群多格式分享與一鍵 IG 限動直連（現行變更集）**：新增 `App/UI/Services/SocialShareService.swift` 與 `Info.plist` `LSApplicationQueriesSchemes`（`instagram-stories`, `facebook-stories`, `line`, `barcelona`）／`MistMetaAppID`，為足跡海報、典藏獎狀與 11 展廳回顧特展全面導入 `9:16 限動`（`1080×1920`）／`4:5 貼文`（`1080×1350`）／`1:1 方卡`（`1080×1080`）／`透明貼紙`（Alpha PNG）4 格式輸出，支援 5 分鐘過期剪貼簿直開 IG 限動與自動降級原生系統分享表；`l10n.json` 擴充至 **1,152 組詞條**（EN/JA 0 漏翻）。

---

## 二、核心架構與產品決策紀錄（ADR）

### ADR-01：為何堅持單人沉浸探索，不做社群、排行榜或公開打卡？
- **脈絡**：市面上多數運動或地圖收集 App 傾向加入好友排行、全球點亮百分比競賽或公開打卡牆。
- **決策**：完全不建置社群動態、排行榜、公開足跡分享伺服器或強制登入帳號，所有位置資料與探索進度預設僅存本機（可選透過個人 iCloud Drive 跨裝置同步）。
- **理由**：
  1. **隱私敏感度極高**：迷霧地圖忠實反映使用者的住家、通勤路線與生活作息，一旦上雲或公開即帶來嚴重跟蹤與隱私風險。
  2. **產品氣質一致**：「克制博物館」強調靜謐的個人時空漫步與自我回顧，排行榜會誘導刷里程、開模擬器灌水，反而破壞散步閱讀歷史的初衷。

### ADR-02：為何採「雙層古蹟架構」（14 處精選深度故事 ＋ 3,536 處開放資料／世界遺產）？
- **脈絡**：若只收錄人工撰寫的精選古蹟，全臺與全球覆蓋點位太稀少，出門常走好幾公里沒東西可解鎖；若只放開放資料，文字單薄缺乏閱讀魅力。
- **決策**：以 `LandmarkContentTier` 明確分為 `.featured`（14 處完整深度故事、建築亮點、冷知識、時代地層，並支援 CMS 持續擴充）與 `.standard`（文化部 OGDL 1.0 臺灣文資 ＋ Wikidata CC0 / UNESCO 世界遺產），同時在地圖 LOD 與圖鑑中賦予精選常駐權重。
- **放棄選項**：不採用 OpenStreetMap `historic=*`，因其 ODbL 授權要求衍生資料庫以相同條款開放，不利日後製作原創付費地區故事包。

### ADR-03：為何改為「初訪即全解鎖故事」，而非原本的三次造訪漸進解鎖？
- **脈絡**：早期版本曾將完整故事與冷知識鎖在「重訪第 2 次、第 3 次」後才開放。
- **決策**（`062d828`）：第 1 次抵達現場即 100% 解鎖完整故事、建築亮點、冷知識與語音導覽；重訪次數（1 → 2 → 3+ 次）改為榮譽性的「初訪 → 熟客 → 古蹟守護者」印記與印章角飾。
- **理由**：旅人專程遠行造訪臺南安平、京都清水寺或海外世界遺產，往往一生只去一次；把最精彩的故事鎖在「再來一次」會造成強烈挫折感，改為初訪慷慨給滿、重訪給予儀式榮譽，兩類使用者皆受惠。

### ADR-04：為何將「飛行航線」與「地面迷霧／步行面積」嚴格分離？
- **脈絡**：跨國旅行者希望在世界護照與地圖上看到飛越太平洋或歐亞大陸的足跡，但若用一般 GPS 軌跡記錄飛行，會拉出上萬公里直線把整片海洋與未踏足國土的迷霧全數撥開，也會讓步行里程嚴重失真。
- **決策**：建立獨立的 `FlightRecord` 資料模型與球面 SLERP 大圓渲染層（置於迷霧上方），記錄飛行僅在護照中點亮起飛／降落國家與機場城市，並於回顧特展獨立列示航段與飛行公里數——**絕不清除任何地面迷霧，絕不計入探索面積與步行總里程**。

### ADR-05：為何將古蹟解鎖半徑嚴格收緊至 `≤ 35m` 並加驗迷霧中心格？
- **脈絡**：先前實作曾於熱點或較大半徑古蹟套用 `max(unlockRadiusMeters, 95m)`，實機步行測試發現站在隔一條街（60–90m 外）或迷霧尚未覆蓋古蹟建築時，就提前跳出解鎖慶祝，削弱「親身走近撥開迷霧」的真實感。
- **決策**：新增 `FogConfiguration.maxLandmarkUnlockRadiusMeters = 35.0`（嚴格小於迷霧清除半徑 `45.0m`），並要求古蹟中心 Web Mercator Zoom-21 格點已存在於 `exploredCells` 才允許解鎖，同步套用於 `JourneyAnalyzer` 與 `GPXCodec`。

### ADR-06：為何將真實探索改為「預設自動開啟記錄」並獨立「設定」為第 4 分頁？
- **脈絡**：實機測試顯示，使用者打開迷霧地圖 App 的直覺預期是「拿著手機出門走就自動撥迷霧」，而非每次都要記得先按一顆佔滿底部的「開始探索」按鈕；同時原先設定藏在右上角選單多層彈窗內，找尋模擬開關、語言、省電或備份過於曲折。
- **決策**：將設定升格為頂層第 4 分頁（`AppTab.settings`），並引入預設開啟的 `isAutoExplorationEnabled = true`；移除探索地圖底部大按鈕釋放地圖視野，欲暫停記錄時至設定最上方一鍵關閉並自動封存當趟旅程。
