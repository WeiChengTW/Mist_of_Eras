# 時代迷霧 內容後台

給作者撰寫「精選古蹟故事」的網頁後台，使用 [Payload CMS](https://payloadcms.com)。

- **部署**：後台放在 Vercel，資料庫和圖片放在 Supabase。
- **怎麼進到 App**：故事寫好、發布後，用 `scripts/sync_cms_stories.py pull` 寫回 App 的 `landmarks.json`，再隨 App 改版上架。
- **App 不連線後台**：App 本身不需要連網讀取後台。

## 角色與流程

| 角色 | 適合誰 | 可以做的事 |
|---|---|---|
| 投稿者（contributor，新帳號預設） | 熱心民眾、部落客 | 寫「投稿」、上傳照片；只看得到自己的投稿和審核回覆 |
| 作者（editor） | 長期合作的寫手 | 另外可以新增、修改古蹟故事（只能存草稿） |
| 管理員（admin） | 核心成員 | 審稿、補齊欄位、發布、刪除、管理帳號 |

**加入**：管理員在「帳號」新增，密碼隨意填，系統會寄「設定密碼」信給對方（要先設定 `RESEND_API_KEY`，見下方）。第一個註冊的帳號自動成為管理員。

**一篇內容從投稿到 App：**
1. **投稿**：任何人到「投稿」寫一篇，類型選修正／新故事／新景點／感想／彩蛋。
   - 相關古蹟：輸入名稱就能從 App 內建的 3,550 座古蹟裡挑。
   - 新景點：貼 Google 地圖分享連結即可，座標自動解析，並列出 200 公尺內已有的古蹟，避免重複。
2. **審稿**：管理員在首頁「待辦」看到待審投稿，打開後在右側寫「審核回覆」，狀態改成「採用」或「不採用」。
3. **自動轉草稿**：標成「採用」時，後台自動建立古蹟草稿並連回投稿：
   - 挑了 App 內建古蹟：帶入名稱、座標、時代、地址等已知資料，ID 沿用（發布後會覆蓋 App 裡那一筆，升級成精選故事）。
   - 新景點：帶入標題、座標、照片。
   - 內文放進「完整故事」；彩蛋放進「冷知識」；投稿者加進「貢獻者」。
   - 後台已經有這座古蹟的故事時，不會新建，只把投稿者加進貢獻者，內容由管理員手動整理。
4. **補齊**：古蹟列表和首頁都會顯示「發布前待補」的欄位，補到空白就能發布。
5. **進 App**：GitHub Action 每天把已發布的故事拉回 `landmarks.json` 並開 PR，合併前跑 `swift test`。

**要點**
- **覆蓋現有古蹟**：古蹟 ID 填一樣的 ID 就會覆蓋，例如在文化部資料裡的古蹟上加寫完整故事。
- **新增古蹟**：填新的 ID 即可。
- **草稿不檢查欄位**：必填欄位要到「發布」時才檢查。同步腳本也會再檢查一次，只要有一筆不完整，整批都不寫入。
- **版本紀錄**：每篇保留最近 50 個版本，可在「版本」分頁比對或還原。

## 寄信（邀請、忘記密碼）

用 [Resend](https://resend.com)（免費每天 100 封）：
1. 註冊後建立 API key，在 Vercel 加環境變數 `RESEND_API_KEY`。
2. 在 Resend 驗證你的網域，Vercel 再加 `EMAIL_FROM`（例如 `noreply@你的網域`）。沒驗證網域時只能寄給 Resend 帳號本人的信箱。
3. 沒設定時不會寄信，信件內容只印在 Vercel 的 Logs；可以先手動把臨時密碼告訴對方。

## 本機試用（不需要 Supabase）

```bash
cd cms
cp .env.example .env
# 把 .env 的 DATABASE_URL 改成 file:./local.db，PAYLOAD_SECRET 填 openssl rand -hex 32 的結果；S3_* 留空
npm install
npm run dev
```

開啟 http://localhost:3000/admin 建立第一個帳號，這個帳號就是管理員。本機模式的圖片存在 `cms/media/`。

## 部署：Supabase + Vercel

### 1. Supabase

1. **建立專案**：地區建議選 Tokyo（ap-northeast-1）。
2. **資料庫連線字串**
   - 位置：Project Settings → Database → Connection string，選 **Transaction pooler**（port 6543）。
   - 填進 `DATABASE_URL`。
3. **圖片空間**
   - 到 Storage 建立 bucket `media`，設成 Public。
   - 到 Storage → S3 Connection 建立 access key。
   - 把以下值填進 `S3_*`：endpoint，格式像 `https://<project>.supabase.co/storage/v1/s3`；region；access key；secret key。

### 2. 建立資料表（第一次，以及之後每次改欄位）

正式環境用 migration 管理資料表結構。把 `.env` 的 `DATABASE_URL` 指向 Supabase，然後執行：

```bash
npm run migrate:create   # 依欄位設定產生 src/migrations/*，請 commit
```

### 3. Vercel

1. **匯入專案**：New Project → 匯入這個 repo，**Root Directory 設成 `cms`**。
2. **Build Command**：設成 `npm run ci`。部署時會先跑 `payload migrate` 建立或更新資料表，再建置。
3. **Environment Variables**：填入 `.env.example` 裡列出的所有變數。
4. **建立管理員**：部署完成後開啟 `https://<你的網址>/admin`，建立第一個管理員帳號。
5. **建立作者帳號**：到「帳號」新增作者，角色選「作者」。

## 同步腳本

同步腳本用帳號的 API Key 存取後台。到「帳號」頁勾選 **Enable API Key** 就會產生；`push` 需要用管理員帳號的 Key。

```bash
export CMS_URL=https://<你的網址>
export CMS_API_KEY=<API Key>

python3 scripts/sync_cms_stories.py push   # 第一次：把 App 現有的 14 篇精選故事搬上後台
python3 scripts/sync_cms_stories.py pull   # 之後每次改版前：把已發布的故事寫回 App
python3 scripts/sync_cms_stories.py index  # landmarks.json 增減古蹟後：更新後台的古蹟清單（cms/src/data/），commit 後重新部署
```

### 每天自動同步（GitHub Action）
`.github/workflows/sync-cms.yml` 每天臺灣時間 02:00 執行 `pull`，有變動就開一個 `cms-sync` 分支的 PR。也可以在 GitHub 的 Actions 頁手動執行。第一次要設定：
1. 後台新增一個「投稿者」帳號（例如 sync-bot），開啟 API Key。投稿者權限最低，外流也改不了資料。
2. GitHub repo → Settings → Secrets and variables → Actions，新增 `CMS_URL` 和 `CMS_API_KEY`。
3. Settings → Actions → General，勾選「Allow GitHub Actions to create and approve pull requests」。

## 免費方案的限制

正式使用前請到官網確認最新條款。

- **Vercel Hobby**：只能非商業使用。App 開始收費後要改用 Pro 方案。
- **Supabase Free**：專案一週沒有存取會自動暫停，到 Supabase 後台按一下就能恢復；資料庫上限 500 MB。

## 欄位對照

- **欄位名稱**：和 App 的 `landmarks.json` 相同，只有 `landmarkId` 對應 App 的 `id`。
- **時代**：選項來自 `Sources/MistCore/Models/HistoricalEra.swift`。
- **文資等級**：選項對應 App 的 `LandmarkGrade`，等級會影響勳章判斷。
- **封面圖**：App 目前還不會顯示，先在後台收集素材。上傳時要填「來源與授權」。
