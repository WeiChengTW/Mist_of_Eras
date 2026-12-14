#!/usr/bin/env python3
"""內容後台（cms/，Payload CMS）與 App 的 landmarks.json 互相同步。

  拉回 App：python3 scripts/sync_cms_stories.py pull
      把後台「已發布」的古蹟故事寫進 landmarks.json：同 ID 的整筆覆蓋，新 ID 則新增。
  推上後台：python3 scripts/sync_cms_stories.py push
      第一次使用時，把 landmarks.json 裡現有的精選故事上傳到後台（後台已有的 ID 會略過）。
  更新索引：python3 scripts/sync_cms_stories.py index
      從 landmarks.json 產生 cms/src/data/landmark-index.json，供後台挑選古蹟、檢查重複景點。
      landmarks.json 有增減古蹟時重跑並 commit。

環境變數：
  CMS_URL      後台網址，例如 https://mist-cms.vercel.app（預設 http://localhost:3000）
  CMS_API_KEY  後台帳號的 API Key（帳號頁勾選「Enable API Key」後產生；push 需要管理員帳號）

ponytail: 後台刪除的故事不會從 landmarks.json 移除，要下架請在後台改回草稿並手動刪除 App 端資料。
"""
import json, os, re, sys, urllib.error, urllib.parse, urllib.request
from pathlib import Path

LANDMARKS = Path(__file__).resolve().parent.parent / "Sources/MistCore/Resources/landmarks.json"
CMS_URL = (os.environ.get("CMS_URL") or "http://localhost:3000").rstrip("/")
API_KEY = os.environ.get("CMS_API_KEY", "")

REQUIRED = ["id", "name", "subtitle", "era", "coordinate", "unlockRadiusMeters", "region", "city", "country",
            "continent", "category", "yearBuilt", "summary", "fullStory", "architecturalHighlights",
            "certificateTitle", "badgeIconName"]
ERAS = {"prehistoricAndAncient", "dutchAndSpanish", "mingQing", "japaneseEra", "modernHeritage", "worldWonders"}


def api(method, path, body=None):
    req = urllib.request.Request(
        CMS_URL + path,
        data=None if body is None else json.dumps(body).encode(),
        method=method,
        headers={"Content-Type": "application/json", **({"Authorization": f"users API-Key {API_KEY}"} if API_KEY else {})},
    )
    try:
        with urllib.request.urlopen(req, timeout=60) as r:
            return json.load(r)
    except urllib.error.HTTPError as e:
        sys.exit(f"{method} {path} 失敗（HTTP {e.code}）：{e.read().decode(errors='replace')[:500]}")


def fetch_published():
    q = urllib.parse.urlencode({"where[_status][equals]": "published", "limit": 0, "depth": 0})
    return api("GET", f"/api/landmarks?{q}")["docs"]


def to_app(doc):
    """後台文件 → landmarks.json 格式；欄位缺漏時回傳錯誤訊息。"""
    lid = doc.get("landmarkId")
    out = {
        "id": lid,
        "name": doc.get("name"),
        "subtitle": doc.get("subtitle"),
        "era": doc.get("era"),
        "contentTier": "featured",
        "coordinate": {k: (doc.get("coordinate") or {}).get(k) for k in ("latitude", "longitude")},
        "unlockRadiusMeters": doc.get("unlockRadiusMeters"),
        "region": doc.get("region"),
        "city": doc.get("city"),
        "country": doc.get("country"),
        "continent": doc.get("continent"),
        "address": doc.get("address"),
        "category": doc.get("category"),
        "yearBuilt": doc.get("yearBuilt"),
        "yearBuiltNumeric": doc.get("yearBuiltNumeric"),
        "sourceAttribution": doc.get("sourceAttribution"),
        "contributors": doc.get("credits"),
        "summary": doc.get("summary"),
        "fullStory": doc.get("fullStory"),
        "architecturalHighlights": [h["text"] for h in doc.get("architecturalHighlights") or [] if h.get("text")],
        "funFact": doc.get("funFact"),
        "certificateTitle": doc.get("certificateTitle"),
        "badgeIconName": doc.get("badgeIconName"),
        "eraLayers": [
            {
                "id": layer.get("layerId") or f"{lid}-{layer.get('yearNumeric') or i + 1}",
                "periodLabel": layer["periodLabel"],
                "title": layer["title"],
                "description": layer["description"],
                "era": layer["era"],
                **({"yearNumeric": layer["yearNumeric"]} if layer.get("yearNumeric") is not None else {}),
            }
            for i, layer in enumerate(doc.get("eraLayers") or [])
        ],
    }
    out = {k: v for k, v in out.items() if v not in (None, "", [])}
    missing = [k for k in REQUIRED if k not in out] + [f"coordinate.{k}" for k, v in out.get("coordinate", {}).items() if v is None]
    if missing:
        return None, f"{lid or doc.get('id')}: 缺少 {', '.join(missing)}"
    if not re.fullmatch(r"[a-z0-9-]+", out["id"]):  # 後台草稿不檢查欄位，這裡再擋一次
        return None, f"{out['id']}: 古蹟 ID 只能用小寫英文、數字與 -"
    bad_eras = {out["era"], *(l["era"] for l in out.get("eraLayers", []))} - ERAS
    if bad_eras:
        return None, f"{lid}: 不認得的時代 {bad_eras}"
    return out, None


def to_cms(lm):
    """landmarks.json 格式 → 後台文件（push 用）。"""
    doc = {k: v for k, v in lm.items() if k not in ("id", "contentTier", "architecturalHighlights", "eraLayers", "contributors")}
    doc["landmarkId"] = lm["id"]
    doc["architecturalHighlights"] = [{"text": t} for t in lm.get("architecturalHighlights", [])]
    doc["eraLayers"] = [{**{k: v for k, v in l.items() if k != "id"}, "layerId": l["id"]} for l in lm.get("eraLayers") or []]
    doc["_status"] = "published"
    return doc


def pull():
    landmarks = json.loads(LANDMARKS.read_text())
    index = {lm["id"]: i for i, lm in enumerate(landmarks)}
    stories, errors = [], []
    for doc in fetch_published():
        lm, err = to_app(doc)
        (errors.append(err) if err else stories.append(lm))
    if errors:  # 有任何一筆不完整就整批不寫，避免 App 讀到壞資料
        sys.exit("以下故事欄位不完整，未寫入：\n  " + "\n  ".join(errors))
    updated = added = 0
    for lm in stories:
        if lm["id"] in index:
            landmarks[index[lm["id"]]] = lm
            updated += 1
        else:
            landmarks.append(lm)
            added += 1
    LANDMARKS.write_text(json.dumps(landmarks, ensure_ascii=False, separators=(",", ":")))
    print(f"更新 {updated} 筆、新增 {added} 筆。接著執行 swift test 確認資料可讀。")


def push():
    existing = {d["landmarkId"] for d in api("GET", "/api/landmarks?" + urllib.parse.urlencode({"limit": 0, "depth": 0, "draft": "true"}))["docs"]}
    featured = [lm for lm in json.loads(LANDMARKS.read_text()) if lm.get("contentTier") == "featured"]
    created = 0
    for lm in featured:
        if lm["id"] in existing:
            continue
        api("POST", "/api/landmarks", to_cms(lm))
        created += 1
    print(f"上傳 {created} 筆，略過 {len(featured) - created} 筆已存在的故事。")


INDEX = LANDMARKS.parent.parent.parent.parent / "cms/src/data/landmark-index.json"
INDEX_KEYS = ["id", "name", "subtitle", "era", "category", "yearBuilt", "yearBuiltNumeric", "region", "city",
              "country", "continent", "address", "unlockRadiusMeters", "sourceAttribution"]


def index():
    rows = [{**{k: lm[k] for k in INDEX_KEYS if lm.get(k) not in (None, "")},
             "lat": lm["coordinate"]["latitude"], "lng": lm["coordinate"]["longitude"]}
            for lm in json.loads(LANDMARKS.read_text())]
    INDEX.parent.mkdir(exist_ok=True)
    INDEX.write_text(json.dumps(rows, ensure_ascii=False, separators=(",", ":")) + "\n")
    print(f"寫入 {len(rows)} 筆到 {INDEX.relative_to(LANDMARKS.parents[3])}")


if __name__ == "__main__":
    {"pull": pull, "push": push, "index": index}.get(sys.argv[1] if len(sys.argv) > 1 else "", lambda: sys.exit(__doc__))()
