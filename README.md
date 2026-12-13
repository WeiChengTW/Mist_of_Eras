# 時代迷霧 Mist of Eras

走出門，撥開地圖上的迷霧。抵達歷史遺跡時，自動解鎖它的故事、時代地層與專屬認證獎狀。

一款以「古典製圖學 × 克制博物館」美學打造的 iOS 歷史迷霧探索 App：你走過的每一條路都會從地圖迷霧中顯露出來，散落在全臺 22 縣市與世界各地的 **3,550 處歷史遺跡**（2,304 處臺灣文化資產 ＋ 1,246 處世界遺產與經典名勝），搭配百年歷史古地圖疊圖、五階差異化朱砂印章、飛行大圓航線、足跡護照、11 展廳回顧特展與繁中／英文／日文即時切換，記錄你穿梭時空的足跡。

## 專案文件導覽

欲快速接手開發、設計或維運，請直接查閱以下文件庫（全數與現行程式碼同步）：

| 文件 | 說明 |
|---|---|
| [美學與設計系統 (`docs/DESIGN_SYSTEM.md`)](docs/DESIGN_SYSTEM.md) | 「克制博物館」原則、6 套主題 × 深淺色 8 色源碼與 WCAG AA 驗算表、`MistType`／`Space`／`Radius`／`cartographyGlass`、五階朱砂印章形制、App Icon 方案 C1 與靜態品質門檻 |
| [系統架構與演算法 (`docs/ARCHITECTURE.md`)](docs/ARCHITECTURE.md) | 三層模組邊界、Zoom-21 迷霧與 70 m/s 跳點防呆、4 階重訪 Transparency Layer 渲染、≤ 35m 古蹟解鎖雙重檢核、O(1) 空間索引、智慧 LOD、LZFSE＋SwiftData V2 存檔、242 國離線國界與飛行大圓航弧 |
| [產品功能規格與交接指南 (`docs/PRODUCT_SPEC.md`)](docs/PRODUCT_SPEC.md) | 四分頁資訊架構與完整功能規格、環境建置與 `swift test`／`xcodebuild` 指令、全部模擬器啟動參數清單、上架前人工檢查重點 |
| [里程碑演進與架構決策 (`docs/CHANGELOG.md`)](docs/CHANGELOG.md) | 依 `git log` 整理之各階段里程碑與核心產品／技術取捨（ADR） |
| [上架前人工待辦 (`docs/RELEASE_CHECKLIST.md`)](docs/RELEASE_CHECKLIST.md) | Apple Developer Signing、HealthKit／iCloud／App Group Capabilities、中研院古地圖授權與實機檢核清單 |

## 實機畫面預覽

<table>
  <tr>
    <td align="center">
      <img src="docs/screenshots/01-explore-zh.png" width="250" alt="探索地圖與迷霧引擎" /><br />
      <sub>探索地圖與迷霧引擎</sub>
    </td>
    <td align="center">
      <img src="docs/screenshots/02-historical-map.png" width="250" alt="1904 臺灣堡圖疊圖" /><br />
      <sub>1904 臺灣堡圖疊圖</sub>
    </td>
    <td align="center">
      <img src="docs/screenshots/03-atlas-zh.png" width="250" alt="3,550 處雙層遺跡圖鑑" /><br />
      <sub>3,550 處雙層遺跡圖鑑</sub>
    </td>
  </tr>
  <tr>
    <td align="center">
      <img src="docs/screenshots/04-story-zh.png" width="250" alt="典藏故事與語音導覽" /><br />
      <sub>典藏故事與語音導覽</sub>
    </td>
    <td align="center">
      <img src="docs/screenshots/05-certificate-zh.png" width="250" alt="朱砂落印認證獎狀" /><br />
      <sub>朱砂落印認證獎狀</sub>
    </td>
    <td align="center">
      <img src="docs/screenshots/06-recap-zh.png" width="250" alt="11 展廳年度探索特展" /><br />
      <sub>11 展廳年度探索特展</sub>
    </td>
  </tr>
  <tr>
    <td align="center">
      <img src="docs/screenshots/07-theme-studio.png" width="250" alt="主題工作室與迷霧筆觸" /><br />
      <sub>主題工作室與迷霧筆觸</sub>
    </td>
    <td align="center">
      <img src="docs/screenshots/08-settings-language.png" width="250" alt="多國語言設定・English" /><br />
      <sub>多國語言設定・English</sub>
    </td>
    <td align="center">
      <img src="docs/screenshots/09-story-ja.png" width="250" alt="日本語介面與史蹟故事" /><br />
      <sub>日本語介面與史蹟故事</sub>
    </td>
  </tr>
</table>

### 年度與季度探索特展

<table>
  <tr>
    <td align="center">
      <img src="docs/screenshots/recap-01-entrance.png" width="250" alt="特展入口與典藏室" /><br />
      <sub>特展入口與典藏室</sub>
    </td>
    <td align="center">
      <img src="docs/screenshots/recap-02-quarterly-cover.png" width="250" alt="季度探索特展序幕" /><br />
      <sub>季度探索特展序幕</sub>
    </td>
    <td align="center">
      <img src="docs/screenshots/recap-03-footprint.png" width="250" alt="第二展廳・足跡尺度" /><br />
      <sub>第二展廳・足跡尺度</sub>
    </td>
  </tr>
  <tr>
    <td align="center">
      <img src="docs/screenshots/recap-04-new-places.png" width="250" alt="第四展廳・新國家與城市" /><br />
      <sub>第四展廳・新國家與城市</sub>
    </td>
    <td align="center">
      <img src="docs/screenshots/recap-05-rhythm.png" width="250" alt="第七展廳・7×4 探索節奏" /><br />
      <sub>第七展廳・7×4 探索節奏</sub>
    </td>
    <td align="center">
      <img src="docs/screenshots/recap-06-poster.png" width="250" alt="第十一展廳・9:16 紀念海報" /><br />
      <sub>第十一展廳・9:16 紀念海報</sub>
    </td>
  </tr>
</table>

## 核心功能

**探索地圖與百年古地圖疊圖**
- **預設自動記錄、智慧分段歸檔與四分頁架構**：開啟 App 即自動透過真實 GPS 撥開迷霧（預設 380m 街區視野、切分頁保留鏡頭不跳遠、地圖露出 ≥ 70%），停留 30 分鐘或跨日自動切段封存旅程；需暫停記錄、管理通知開關或調整設定時切至獨立第 4 分頁「設定」一鍵管理
- **迷霧引擎與緊密解鎖**：依 GPS 軌跡即時撥開迷霧（Zoom-21 網格、70 m/s 跳點防呆與動態插值補點），支援點描 (`stippledDotMatrix`) 與柔邊 (`softFeathered`) 兩種迷霧筆觸；古蹟解鎖半徑嚴格收緊至 `≤ 35m` 且須確認古蹟中心迷霧已撥開，避免隔街誤解鎖
- **百年古地圖疊圖（C2）**：支援切換現代底圖、1904 臺灣堡圖（明治版）、1921 日治地形圖與 1945 美軍繪製臺灣城市地圖（中研院臺灣百年歷史地圖 WMTS），掛載於迷霧圖層正下方，實現「走到哪、撥開迷霧就露出百年前街廓」的獨特體驗，並支援即時透明度滑桿
- **重訪熱度與防灌水**：同一區域重複造訪加深 4 階熱度（累積 Transparency Layer 無斑駁渲染），原地停留不灌水
- **智慧縮放分級 LOD 與飛行大圓航弧**：14 處精選與已解鎖古蹟常駐不聚合，其餘依遠／中／近景動態裁剪；支援記錄與 CSV 匯入跨國飛行大圓航線（僅點亮起訖國與機場城市，不清除地面迷霧、不灌水步行面積）
- **真實步行主題路線與附近導引**：內建 5 條真實主題步行路線（臺北府城古蹟、大稻埕老街、淡水河岸、萬華艋舺、府城雙堡）支援 GPS 跟走預覽，以及 8 方位最近未解鎖古蹟導引
- **GPS 飄移橡皮擦**：單指塗抹擦除漂移迷霧與軌跡，支援最多 20 步復原並同步回寫已封存旅程
- **虛擬漫步搖桿沙盒隔離**：於設定開啟模擬探索模式後，在隔離沙盒內透過虛擬搖桿與 5 段調速面板（4–120 km/h）試走，絕不污染正式 GPS 探索紀錄
- **專業定位體驗**：精準跑步／日常平衡／長途省電三種定位檔位、海拔爬升與即時速度記錄、中國大陸自動 GCJ-02 座標轉換、鎖定螢幕背景定位與精確位置關閉提示

**3,550 座雙層歷史遺跡圖鑑與史蹟誌**
- **雙層文化資產資料庫**：收錄 **3,550 處**歷史遺跡——包含全臺 22 縣市 **2,304 處**文化資產（文化部文資局開放資料 ＋ 精選深度故事）與全球 **1,246 處** UNESCO 世界遺產及名勝（共 14 處 `.featured` 深度典藏 ＋ 3,536 處 `.standard` 史蹟登錄），全數補齊真實繁體中文名稱、簡介與歷史年代，搭配 O(1) 網格空間索引 (`LandmarkSpatialIndex`) 與智慧縮放分級 LOD，千筆資料流暢瀏覽與分批載入
- **初訪即全解鎖 ＋ 熟客三階印記**：第 1 次親臨現場即完整解鎖歷史故事、建築亮點與冷知識，重訪累積「初訪 1 次 → 熟客 2 次 → 守護者 3+ 次」印記
- **時代地層剖面（C3）**：精選古蹟故事頁內建垂直「時代地層」時間線，對照同一地點自荷西、明清、日治到戰後的歷史演變
- **史蹟誌 — 地名由來・歷史人物・本地／全球歷史上的今天（C4 / C6 / C7）**：
  - **本地／全球歷史上的今天**：收錄 38 則涵蓋全 12 個月之臺灣與世界遺產史蹟大事，支援切換「所在／已訪地區」與「全球史蹟」並一鍵前往關聯古蹟
  - **地名由來印記**：走進艋舺、大稻埕、打狗、雞籠、諸羅、竹塹、府城、鹿港、滬尾、大員、蛤仔難、卑南等 12 座古地名範圍，自動解鎖古名典故印記
  - **歷史人物足跡**：追蹤鄭成功、劉銘傳、八田與一、沈葆楨等歷史人物關聯古蹟集齊進度與生平
- **臺灣與世界對照年表（C8）**：個人歷史時間軸為每座解鎖古蹟自動配上同時期世界大事（如 1624 熱蘭遮城 ↔ 日本江戶幕府與歐洲三十年戰爭、1884 臺北北門 ↔ 自由女神像巴黎竣工）
- **多國語言語音導覽**：內建 `AVSpeechSynthesizer`，依目前介面語言自動切換 `zh-TW` / `en-US` / `ja-JP` 朗讀古蹟故事，自動輕壓背景音樂（`.duckOthers`），並支援抵達自動播報開關
- **低耗電地理圍欄**：接近未解鎖古蹟時背景提醒（動態維護最近的 20 處區域）

**獎章、獎狀、足跡護照與 11 展廳回顧特展**
- **榮譽獎章與全國古蹟日限定章（C9）**：涵蓋時代、地區、重訪、城市足跡與每年 9/15–9/25「全國古蹟日限定章」
- **五階差異化朱砂落印認證獎狀**：依文資等級呈現統一朱砂風格的五種印章形制（世界遺產八角御璽、國定重框方印、市定點陣圓印、歷史建築書卷橢圓印、護照雙環郵戳印），搭配熟客／守護者框角朱點飾，支援自訂署名並以 3x 解析度匯出分享
- **足跡護照（Passport）**：純離線國家多邊形判定 (`CountryResolver`) ＋ 節流背景城市逆地理編碼（含隱私開關），繪製世界足跡畫布、國家朱砂印章牆、臺灣 22 縣市探索熱度網格與城市清單
- **11 展廳季度／年度回顧特展**：全螢幕互動式博物館特展（點擊左右翻頁、長按暫停、自動略過空展廳、7×4 活動熱度矩陣與 9:16 典藏海報匯出），列出近四季與今年、去年的年度特展，每季第一天 09:00 本地開展提醒
- **社群多格式分享與一鍵 IG 限動直連**：足跡海報、認證獎狀與回顧特展第 11 展廳全面支援 **9:16 限動（1080×1920）／4:5 貼文（1080×1350）／1:1 方卡（1080×1080）／透明底貼紙（Alpha PNG）** 四種格式，支援一鍵直開 Instagram 限時動態（未安裝時自動降級原生系統分享表）

**資料管理、同步與小工具快照**
- **Google Maps 時間軸匯入（JSON / KML）**：自動偵測 2024+ 手機本機 `semanticSegments` JSON、舊版 Takeout `Records.json`、`Semantic Location History` 與 `.kml`，智慧分離 `FLYING`／跨海高速航段為地圖大圓航弧（不清海洋迷霧、不灌水步行面積），地面軌跡自動撥開迷霧、補解鎖沿途古蹟並封存至 SwiftData
- **Apple 健康 App（HealthKit）匯入**：一鍵匯入近 90 天步行／跑步／健行／單車路線，自動撥開迷霧並封存旅程
- **GPX／CSV 匯入與匯出**：支援單段／多段軌跡匯入與完整 GPX 匯出
- **iCloud Drive 同步與本地加密校驗備份**：支援 `BackupManager` 安全合併（`.mergeSafely`）或覆寫還原，並完整納入 SwiftData 旅程紀錄
- **LZFSE 二進位迷霧儲存 ＋ SwiftData V2 遷移**：背景執行緒序列寫入，支援 `UIBackgroundTask` 確保退背景零掉檔
- **桌面小工具共享快照 (`WidgetSnapshotStore`)**：自動同步最新探索數據與最近未解鎖古蹟至共享容器，供 Widget Extension 即時讀取

**多國語言、克制博物館視覺與無障礙**
- **即時多國語言切換**：支援「跟隨系統 / 繁體中文 / English / 日本語」，於設定分頁即可免重啟即時切換全介面（1,152 組 UI 詞條全站 0 漏翻）、五階朱砂印章刻字、1,251 處世界遺產與精選故事古蹟內容、匯出獎狀／海報與語音導覽
- 12 套配色主題（6 組風格 × 深色／淺色，全數符合 WCAG AA ≥ 4.5:1 對比）
- 標題採用內嵌字型 Noto Serif CJK TC SemiBold，內文全面支援 Dynamic Type
- 完整支援「減少動態效果 (`Reduce Motion`)」與 VoiceOver 無障礙標籤

## 專案結構

```text
Sources/MistCore/      純 Swift 套件（Swift 6，不依賴 UIKit／MapKit，可在 macOS 上測試）
  Engine/              迷霧引擎、成就判定、空間索引、離線國家解析、回顧特展建構、進度存取
  Models/              座標、遺跡與時代地層、地名由來、歷史人物、歷史上的今天、獎章、獎狀、
                       旅程、對照年表、足跡紀錄、小工具快照
  IO/                  Google 時間軸匯入（JSON/KML）、GPX、CSV、文資開放資料匯入、備份合併、LZFSE 二進位迷霧儲存
  Localization/        即時多語系管理（AppLocalization）與地標多語系資料載入（LandmarkLocalizationStore）
  Simulation/          5 條主題步行路線目錄與虛擬玩家引擎
  Resources/           landmarks.json（3,550 處：臺灣 2,304、全球世界遺產與名勝 1,246）、
                       l10n.json（1,152 組英／日介面詞條）、landmarks_i18n.json（1,251 處英／日地標譯文）、
                       countries.geojson（242 國離線國界）
App/                   iOS App（SwiftUI + MapKit + SwiftData + HealthKit + AVSpeech）
  Map/                 地圖、迷霧渲染、百年古地圖疊圖、定位、地理圍欄、HealthKit 匯入、座標轉換
  UI/                  AppViewModel、主題系統、SwiftData 儲存、iCloud 同步、語音導覽與各功能畫面
  Resources/Fonts/     Noto Serif CJK TC SemiBold 與 SIL OFL 授權檔
Tests/MistCoreTests/   MistCore 單元測試套件（79 項測試 / 17 套件）
cms/                   精選故事內容後台（Payload CMS，部署於 Vercel + Supabase），見 cms/README.md
scripts/               build_landmark_packs.py（世界遺產資料建置）、sync_cms_stories.py（後台故事同步）、
                       capture_screenshots.sh（模擬器實機截圖腳本）
docs/                  DESIGN_SYSTEM.md、ARCHITECTURE.md、PRODUCT_SPEC.md、CHANGELOG.md、
                       RELEASE_CHECKLIST.md、screenshots/（README 實機畫面截圖）
```

## 環境需求

- Xcode 16 以上（Swift 6 嚴格併發模式）
- iOS 17 以上

## 建置與測試

```bash
# 執行核心邏輯單元測試
swift test
```

App 本體：用 Xcode 開啟 `MistOfEras.xcodeproj`，選擇 `MistOfEras` scheme 執行。實機安裝前請在 Signing 設定中填入自己的 Team；若需啟用 iCloud Drive 同步與 HealthKit 實機能力，請於 Signing & Capabilities 加入對應項目。

### 示範與自動化驗證啟動參數

在 scheme 的 Arguments Passed On Launch 加入：

| 參數 | 作用 |
|---|---|
| `-resetProgress` | 清除所有進度 |
| `-demoShowcase` | 載入臺北古蹟巡禮示範資料 |
| `-recapShowcase` | 載入多月份旅程並直接開啟 11 展廳回顧特展 |
| `-recapPeriod <期間>` | 指定特展期間：`annual`（年度）或 `quarter`（季度，搭配 `-recapShowcase`） |
| `-recapGallery <編號>` | 指定特展起始展廳編號 `1`–`11`（搭配 `-recapShowcase`） |
| `-recapEntranceOnly` | 載入特展資料後停在獎章與護照館特展入口頁（搭配 `-recapShowcase`） |
| `-visitDepthShowcase` | 示範四階道路重訪熱度 |
| `-importSampleGPX` | 匯入臺北範例 GPX 軌跡 |
| `-dismissUnlock` | 略過解鎖慶祝動畫（搭配示範參數） |
| `-openStory` | 直接開啟臺北府城北門故事頁（搭配 `-demoShowcase`） |
| `-historicalMap <圖層>` | 啟動時疊加歷史古地圖，如 `taiwan1904FortMap`、`taiwan1921Topographic`、`taiwan1945CityPlan` |
| `-fogStyle <樣式>` | 指定迷霧邊緣樣式，如 `softFeathered`、`stippledDotMatrix` |
| `-atlasSection <分頁>` | 指定圖鑑初始分頁，如 `catalog`、`compendium`、`regions`、`journeys` |
| `-openTab <分頁>` | 指定啟動初始分頁，如 `explore`、`atlas`、`achievements`、`settings` |
| `-enableSimulation` | 啟動時開啟模擬探索模式（進入虛擬沙盒並顯示搖桿） |
| `-landmarkDensity <密度>` | 指定地圖古蹟標記 LOD 密度：`smart`、`featuredAndUnlockedOnly`、`allClustered` |
| `-importSampleFlights` | 匯入範例飛行大圓航線（`TPE→NRT→CDG→FCO`） |
| `-importSampleGoogleTimeline` | 匯入範例 Google 時間軸（臺北步行＋`FLYING TPE→NRT`＋東京漫步） |
| `-openFlightLog` | 直接開啟飛行航線日誌頁 |
| `-appLanguage <語言>` | 指定介面顯示語言，如 `system`、`zh-Hant`、`en`、`ja` |
| `-openCertificate` | 直接開啟認證獎狀預覽（搭配 `-demoShowcase`） |
| `-openDataSheet` | 直接切換至「設定」分頁 |
| `-openThemeStudio` | 直接開啟外觀與主題工作室 |
| `-appearance <模式>` | 指定深淺色模式，如 `system`、`light`、`dark` |
| `-theme <主題>` | 指定主題風格，如 `archivalGold`、`imperialJade`、`maritimeCartography`、`kyotoVermilion`、`classicalMarble`、`nordicMist` |
| `-speed10x` | 虛擬模式 10 倍速 |

> 完整 31 項啟動參數與細部說明請參閱 [docs/PRODUCT_SPEC.md](docs/PRODUCT_SPEC.md#4-模擬器啟動測試參數完整清單)。

## 權限說明

| 權限 | 用途 |
|---|---|
| 使用 App 期間定位 | 撥開迷霧、偵測抵達古蹟與地名印記 |
| 始終允許定位 | 鎖定螢幕持續記錄軌跡、古蹟地理圍欄提醒 |
| 健康資料讀取（HealthKit） | 匯入既有步行／跑步／健行／單車路線並消除迷霧 |
| 通知 | 每季第一天 09:00 回顧特展開展提醒與地理圍欄通知 |
| 相簿寫入 | 儲存認證獎狀與 9:16 博物館足跡海報 |

## 資料來源與授權

- **古蹟文化資產資料**：文化部文化資產局國家文化資產網開放資料（政府資料開放授權條款）
- **世界遺產**：UNESCO World Heritage Centre（CC BY-SA 4.0）、Wikidata（CC0）與 Wikipedia（CC BY-SA 4.0），由 `scripts/build_landmark_packs.py` 建置並補齊多語系與歷史資料
- **國界**：Natural Earth（公有領域）
- **百年歷史古地圖圖磚**：中央研究院人文社會科學研究中心地理資訊科學研究專題中心「臺灣百年歷史地圖」WMTS（授權確認前僅開發版顯示）
- **內嵌字型**：Noto Serif CJK TC 依 SIL Open Font License 1.1 授權，見 [App/Resources/Fonts/OFL.txt](App/Resources/Fonts/OFL.txt)
