# 時代迷霧 內容後台

給作者撰寫「精選古蹟故事」的網頁後台，使用 [Payload CMS](https://payloadcms.com)。

- **部署**：後台放在 Vercel，資料庫和圖片放在 Supabase。
- **怎麼進到 App**：故事寫好、發布後，用 `scripts/sync_cms_stories.py pull` 寫回 App 的 `landmarks.json`，再隨 App 改版上架。
- **App 不連線後台**：App 本身不需要連網讀取後台。

## 角色與流程

| 角色 | 可以做的事 |
|---|---|
| 作者（editor） | 新增、修改故事並存成草稿，上傳圖片 |
| 管理員（admin） | 發布故事、刪除故事與圖片、管理帳號 |

1. **撰寫**：作者新增故事，填完四個分頁（基本資料、位置、故事、認證與出處），存成草稿。
2. **發布**：管理員審稿後按「發布」。
3. **寫回 App**：開發者執行 `pull`，把已發布的故事寫進 `landmarks.json`，跑完 `swift test` 再 commit。

### 投稿（像寫部落格）
不想填座標、時代等欄位時，作者到「投稿」新增一篇：選類型（修正／新故事／感想／彩蛋）、相關古蹟（可不選）、標題、內文（可插圖）就好。
- 作者只看得到自己的投稿；狀態和「審核回覆」只有管理員能改，作者看得到回覆。
- 投稿不會進 App。管理員覺得可用，就把內容整理進「古蹟」再發布，投稿標成「採用」。

**要點**
- **覆蓋現有古蹟**：古蹟 ID 填一樣的 ID 就會覆蓋，例如在文化部資料裡的古蹟上加寫完整故事。
- **新增古蹟**：填新的 ID 即可。
- **草稿不檢查欄位**：必填欄位要到「發布」時才檢查。同步腳本也會再檢查一次，只要有一筆不完整，整批都不寫入。
- **版本紀錄**：每篇保留最近 50 個版本，可在「版本」分頁比對或還原。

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
```

## 免費方案的限制

正式使用前請到官網確認最新條款。

- **Vercel Hobby**：只能非商業使用。App 開始收費後要改用 Pro 方案。
- **Supabase Free**：專案一週沒有存取會自動暫停，到 Supabase 後台按一下就能恢復；資料庫上限 500 MB。

## 欄位對照

- **欄位名稱**：和 App 的 `landmarks.json` 相同，只有 `landmarkId` 對應 App 的 `id`。
- **時代**：選項來自 `Sources/MistCore/Models/HistoricalEra.swift`。
- **文資等級**：選項對應 App 的 `LandmarkGrade`，等級會影響勳章判斷。
- **封面圖**：App 目前還不會顯示，先在後台收集素材。上傳時要填「來源與授權」。
