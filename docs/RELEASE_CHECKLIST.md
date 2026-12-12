# 上架前待辦

程式改不到、需要手動設定或對外確認的事項。完成一項就打勾。

## 帳號與簽署

- [ ] **加入付費 Apple Developer Program**：iCloud 和上架都需要。
- [ ] **在 Xcode 填上開發者團隊**
  - 位置：MistOfEras target → Signing & Capabilities → Team
  - 現在 `DEVELOPMENT_TEAM` 是空的
- [ ] **確認 Bundle ID**：目前是 `com.mistoferas.app`，上架後就不能再改。

## 健康 App（HealthKit）

權限設定已經寫在 `App/MistOfEras.entitlements`，Info.plist 也已經有 `NSHealthShareUsageDescription`。

- [ ] **確認 HealthKit 權限出現在 Xcode**：填好 Team 後，到 Signing & Capabilities 看是否列出 HealthKit。沒有的話，按「+ Capability」加上。
- [ ] **實機測試**：授權健康 App，匯入一筆步行或跑步紀錄，確認地圖上的迷霧被撥開。

## iCloud

權限設定檔裡寫的容器是 `iCloud.com.mistoferas.app`。

注意：Debug 設定用的是 `App/MistOfEras-Debug.entitlements`（不含 iCloud，讓免費 Apple ID 也能裝到手機）。加入付費開發者計畫後，要在 Debug 測 iCloud，就把 Debug 的 Code Signing Entitlements 改回 `App/MistOfEras.entitlements`。Release 一直都用完整版。

- [ ] **建立 iCloud 容器**：在 Apple Developer 網站的 Identifiers → iCloud Containers 建立同名容器，或在 Xcode 的 iCloud capability 裡勾選後自動建立。
- [ ] **勾選 iCloud 服務**：在 Xcode 的 iCloud capability 勾選 **iCloud Documents** 和 **Key-value storage**。
- [ ] **實機測試**：登入 iCloud，資料管理頁顯示「iCloud 同步就緒」；按「立即同步」後，在另一台裝置還原。

## 古地圖授權（中研院）

- [ ] **取得授權**：寫信向中研院人社中心 GIS 專題中心確認「臺灣百年歷史地圖」圖磚能否用在 App 上，含商業用途。
- [ ] **開放功能**：拿到書面授權後，把 `App/Map/HistoricalMapOverlay.swift` 裡 `#else` 分支的 `isAvailable = false` 改成 `true`（等於拿掉 `#if DEBUG` 限制）。
- [ ] **補上出處**：依授權要求，把出處加到資料管理頁的「資料來源與授權」（`DataManagementSheet.swift` 的 `dataSourcesSection`）。
- [ ] **沒拿到授權時**：維持現狀，正式版不顯示古地圖。

## 小工具

- [ ] **新增 Widget Extension target**：目前只有 `WidgetSnapshot` 資料模型，還沒有小工具本體。
- [ ] **設定 App Group**：主 App 和小工具都要加同一個 App Group，例如 `group.com.mistoferas.app`，主 App 才能把 snapshot 寫進共享容器。

## 效能確認

- [ ] **量測啟動時間**：用實機和 Instruments 的 App Launch 量一次。古蹟資料（約 2.9 MB）是在第一次用到時解碼。如果主執行緒卡超過 0.3 秒，就改成在背景預先載入。

## 資料

- [ ] **更新世界遺產資料**：每次改版前執行 `python3 scripts/build_landmark_packs.py`，確認 `swift test` 通過後再 commit。
- [ ] **修正世界遺產名稱**（選做）：約 340 處沒有中文名稱、部分是簡體字，可以人工修正，或之後做成故事包。
- [ ] **確認出處標示完整**：資料管理頁「資料來源與授權」要列出所有實際用到的資料來源。

## 內容後台（cms/）

詳細步驟見 `cms/README.md`。

- [x] **建立 Supabase 專案**：取得資料庫連線字串（Transaction pooler）；建立 Public bucket `media` 和 S3 access key。
- [x] **建立資料表**：用 Supabase 的連線字串執行 `npm run migrate:create`，把產生的 `src/migrations/` commit 進 repo。
- [x] **部署到 Vercel**：Root Directory 設 `cms`、Build Command 設 `npm run ci`，並填入 `.env.example` 列出的環境變數。
- [x] **建立帳號**：建立第一個管理員帳號和作者帳號。
- [x] **搬移現有故事**：用管理員的 API Key 執行 `python3 scripts/sync_cms_stories.py push`，把現有 14 篇精選故事搬上後台。
- [ ] **寄送邀請信（Resend）**：註冊 Resend 並建立 API key，在 Vercel 加 `RESEND_API_KEY`；驗證網域後再加 `EMAIL_FROM`。沒驗證網域時只能寄到 Resend 帳號本人的信箱；沒設定時不會寄信，邀請時要自己告訴對方密碼。
- [ ] **每日自動同步（GitHub Action）**：在後台建一個投稿者帳號（例如 sync-bot）並開啟 API Key；GitHub repo 的 Secrets 加 `CMS_URL`、`CMS_API_KEY`；Settings → Actions 開啟「Allow GitHub Actions to create and approve pull requests」。
- [ ] **換掉測試用金鑰**：測試期間在對話中出現過的管理員、作者 API Key 和 Supabase 資料庫密碼，正式上線前全部作廢重產，並更新 Vercel 與 `cms/.env`。
- [ ] **改版前同步**：每次改版前執行 `pull`，跑 `swift test` 後 commit。
- [ ] **App 開始收費前**：Vercel 改用 Pro 方案，因為 Hobby 方案限非商業使用。

## App Store 上架資料

- [ ] **隱私權政策網址**：App 會用到位置、健康、iCloud。
- [ ] **App 隱私標籤**：位置資料只存在本機；只有開啟城市反查時，座標會送到 Apple 做地理編碼。
- [ ] **截圖與說明文字**：可以用 `-demoShowcase` 產生展示用畫面。
