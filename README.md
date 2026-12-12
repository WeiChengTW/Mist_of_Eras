# 時代迷霧 Mist of Eras

走出門，撥開地圖上的迷霧。抵達歷史遺跡時，自動解鎖它的故事並頒發認證獎狀。

一款以「迷霧探索」為核心的 iOS 步行／跑步 App：你走過的地方會從地圖迷霧中顯露出來，散落在台灣與世界各地的 56 處歷史遺跡，等著你親自到訪。

## 功能

**探索地圖**
- 迷霧引擎：依 GPS 軌跡即時撥開迷霧，快速移動時自動插值補點，不留空隙
- 重訪熱度：同一區域重複造訪會加深顯示（原地停留不灌水）
- 迷霧邊緣樣式：點描 (`stippledDotMatrix`)、柔邊 (`softFeathered`)
- GPS 飄移橡皮擦：擦掉錯誤軌跡，支援復原
- 三種定位模式：精準跑步、日常平衡、長途省電
- 海拔爬升與即時速度記錄
- 中國大陸地區自動 GCJ-02 座標轉換

**遺跡圖鑑**
- 56 處遺跡，分屬 6 個時代：史前與古文明、大航海荷西時期、明清史蹟、日治時期、近現代遺跡、世界古蹟
- 時代時間軸與篩選、願望清單、個人筆記
- 漸進式解鎖：多次造訪同一遺跡可解開更多故事章節
- 地理圍欄：接近遺跡時提醒（受 iOS 20 區域上限限制，動態挑選最近的 20 處）

**獎章獎狀**
- 時代、地區、重訪等獎章
- 每處遺跡的認證獎狀，可匯出高解析度圖片分享
- 旅程紀錄與地區探索統計

**資料管理**
- GPX 匯入／匯出、CSV 軌跡匯入
- 含校驗碼的備份與還原（覆蓋或安全合併）
- 迷霧資料以 LZFSE 壓縮儲存

**外觀**
- 6 套主題配色（皆符合 WCAG AA 對比），深色／淺色／跟隨系統
- 標題字型 Noto Serif CJK TC SemiBold

## 專案結構

```
Sources/MistCore/      純 Swift 套件，不依賴 UIKit／MapKit，可在 macOS 上測試
  Engine/              迷霧引擎、成就判定、進度存取
  Models/              座標、遺跡、時代、獎章、獎狀、旅程等資料模型
  IO/                  GPX、CSV、開放資料匯入、備份、二進位迷霧儲存
  Simulation/          虛擬路線與虛擬玩家（測試與示範用）
  Resources/           landmarks.json 遺跡資料
App/                   iOS App（SwiftUI + MapKit + SwiftData）
  Map/                 地圖、迷霧圖層渲染、定位、地理圍欄、座標轉換
  UI/                  ViewModel、畫面、元件、主題
Tests/MistCoreTests/   MistCore 單元測試
```

## 環境需求

- Xcode 16 以上（Swift 6）
- iOS 17 以上

## 建置與測試

```bash
# 執行核心邏輯測試
swift test
```

App 本體：用 Xcode 開啟 `MistOfEras.xcodeproj`，選擇 `MistOfEras` scheme 執行。實機安裝前請在 Signing 設定中填入自己的 Team。

### 示範用啟動參數

在 scheme 的 Arguments Passed On Launch 加入：

| 參數 | 作用 |
|---|---|
| `-resetProgress` | 清除所有進度 |
| `-demoShowcase` | 載入示範探索資料 |
| `-importSampleGPX` | 匯入台北範例 GPX 軌跡 |
| `-visitDepthShowcase` | 示範重訪熱度 |
| `-dismissUnlock` | 略過解鎖動畫（搭配上兩項示範） |
| `-openStory` | 直接開啟北門的故事頁（搭配 `-demoShowcase`） |
| `-speed10x` | 虛擬模式 10 倍速 |
| `-fogStyle <樣式>` | 指定迷霧邊緣樣式，如 `softFeathered` |

## 權限

| 權限 | 用途 |
|---|---|
| 使用 App 期間定位 | 撥開迷霧、偵測抵達遺跡 |
| 始終允許定位 | 鎖定螢幕時持續記錄、遺跡地理圍欄 |
| 相簿寫入 | 儲存認證獎狀圖片 |

## 授權

- 字型 Noto Serif CJK TC 依 SIL Open Font License 1.1 授權，見 [App/Resources/Fonts/OFL.txt](App/Resources/Fonts/OFL.txt)
