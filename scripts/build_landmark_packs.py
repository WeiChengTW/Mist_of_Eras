#!/usr/bin/env python3
"""從 Wikidata（CC0）匯出 UNESCO 世界遺產，合併進 landmarks.json。

用法：python3 scripts/build_landmark_packs.py
可重複執行：每次先移除舊的 whc-* 項目再重新加入。

ponytail: 目前只做內建的世界遺產；各國法定古蹟分包（P1435）等需要時，
把 QUERY 的 P757 條件換成國家過濾、輸出到 packs/<ISO>.json 即可。
"""
import json, math, re, subprocess, sys, time, urllib.error, urllib.parse, urllib.request
from pathlib import Path

RES = Path(__file__).resolve().parent.parent / "Sources/MistCore/Resources"
LANDMARKS = RES / "landmarks.json"
ENDPOINT = "https://query.wikidata.org/sparql"
API = "https://www.wikidata.org/w/api.php"
UA = {"User-Agent": "landmark-build-script/1.0"}
LANGS = ["zh-tw", "zh-hant", "zh-hk", "zh", "en"]
# 不用 label service：整批加標籤會讓查詢逾時，改用 wbgetentities 分批取名稱
QUERY = """
SELECT ?item ?whs ?coord ?inception ?country WHERE {
  ?item wdt:P757 ?whs; wdt:P1435 wd:Q9259; wdt:P625 ?coord.
  OPTIONAL { ?item wdt:P17 ?country. }
  OPTIONAL { ?item wdt:P571 ?inception. }
}
"""
CONTINENT_ZH = {"Asia": "亞洲", "Europe": "歐洲", "Africa": "非洲", "North America": "北美洲",
                "South America": "南美洲", "Oceania": "大洋洲"}


def load_borders():
    """和 App 的 CountryResolver 用同一份 Natural Earth 國界，洲別判斷才會一致。"""
    out = []
    for f in json.loads((RES / "countries.geojson").read_text())["features"]:
        g = f["geometry"]
        polys = g["coordinates"] if g["type"] == "MultiPolygon" else [g["coordinates"]]
        out.append((f["properties"]["ISO_A2"], CONTINENT_ZH.get(f["properties"]["CONTINENT"], ""), polys))
    return out


def zh_hant_country_names(isos):
    """用和 App（CountryResolver.localizedCountryName）相同的 Locale 產生國名，統計才不會出現「南韓／大韓民國」兩筆。"""
    code = 'import Foundation\nlet l = Locale(identifier: "zh-Hant")\n' + "".join(
        f'print("{i}\\t" + (l.localizedString(forRegionCode: "{i}") ?? ""))\n' for i in sorted(isos))
    out = subprocess.run(["swift", "-"], input=code, capture_output=True, text=True, check=True).stdout
    names = dict(line.split("\t", 1) for line in out.splitlines() if "\t" in line)
    return {i: ("臺灣" if i == "TW" else n) for i, n in names.items() if n}


def in_ring(lon, lat, ring):
    inside, j = False, len(ring) - 1
    for i in range(len(ring)):
        (xi, yi), (xj, yj) = ring[i][:2], ring[j][:2]
        if (yi > lat) != (yj > lat) and lon < (xj - xi) * (lat - yi) / (yj - yi) + xi:
            inside = not inside
        j = i
    return inside


def locate(borders, lon, lat):
    for iso, cont, polys in borders:
        for poly in polys:
            if in_ring(lon, lat, poly[0]) and not any(in_ring(lon, lat, h) for h in poly[1:]):
                return iso, cont
    return None, ""


def get_json(url):
    for attempt in range(6):
        try:
            with urllib.request.urlopen(urllib.request.Request(url, headers=UA), timeout=300) as r:
                return json.loads(r.read(), strict=False)
        except urllib.error.HTTPError as e:
            if e.code != 429 or attempt == 5:
                raise
            time.sleep(int(e.headers.get("Retry-After") or 10))


def fetch():
    return get_json(ENDPOINT + "?" + urllib.parse.urlencode({"query": QUERY, "format": "json"}))["results"]["bindings"]


def pick(d):
    for lang in LANGS:
        if lang in d:
            return d[lang]["value"]
    return None


def entities(qids, props="labels|descriptions|claims"):
    out, qids = {}, sorted(set(qids))
    for i in range(0, len(qids), 50):
        q = {"action": "wbgetentities", "ids": "|".join(qids[i:i + 50]), "props": props,
             "languages": "|".join(LANGS), "format": "json"}
        out.update(get_json(API + "?" + urllib.parse.urlencode(q))["entities"])
        time.sleep(1)
    return out


qid = lambda uri: uri.rsplit("/", 1)[-1] if uri else None


def distance_m(a, b):
    la1, lo1, la2, lo2 = map(math.radians, (a[0], a[1], b[0], b[1]))
    h = math.sin((la2 - la1) / 2) ** 2 + math.cos(la1) * math.cos(la2) * math.sin((lo2 - lo1) / 2) ** 2
    return 12_742_000 * math.asin(math.sqrt(h))


def to_landmark(row, names, descs, borders, iso_names, qid_iso, cities):
    v = lambda k: row.get(k, {}).get("value")
    m = re.match(r"Point\(([-\d.eE]+) ([-\d.eE]+)\)", v("coord") or "")
    name = names.get(qid(v("item")))
    if not m or not name or re.fullmatch(r"Q\d+", name):
        return None
    lon, lat = float(m.group(1)), float(m.group(2))
    year = None
    if v("inception"):
        y = re.match(r"(-?)(\d+)-", v("inception"))
        year = int(y.group(2)) * (-1 if y.group(1) else 1) if y else None
    iso, continent = locate(borders, lon, lat)
    if not iso:  # 小島、海岸點落在簡化國界外：改用 Wikidata 的所屬國家
        iso = qid_iso.get(qid(v("country")))
        continent = {i: c for i, c, _ in borders}.get(iso, "")
    country = iso_names.get(iso, "")
    if not country or not continent:  # 定位不到國家的（公海、南極等）不收
        return None
    desc = descs.get(qid(v("item"))) or ""
    if not re.search(r"[\u4e00-\u9fff]", desc):  # 只收中文簡介，英文的改用通用句
        desc = f"位於{country}的 UNESCO 世界遺產。" if country else "UNESCO 世界遺產。"
    year_text = "—" if year is None else (f"西元前 {-year} 年" if year < 0 else f"{year} 年")
    return {
        "id": f"whc-{re.match(r'\d+', v('whs')).group()}",
        "name": name,
        "subtitle": f"UNESCO 世界遺產・{country}" if country else "UNESCO 世界遺產",
        "era": "worldWonders",
        "contentTier": "standard",
        "coordinate": {"latitude": round(lat, 5), "longitude": round(lon, 5)},
        "unlockRadiusMeters": 300,
        "region": country,
        "city": cities.get(qid(v("item"))) or country,
        "country": country,
        "continent": continent,
        "category": "UNESCO 世界遺產",
        "yearBuilt": year_text,
        **({"yearBuiltNumeric": year} if year is not None else {}),
        "sourceAttribution": "Wikidata（CC0）",
        "summary": desc,
        "certificateTitle": f"{name}世界遺產巡禮認證",
        "badgeIconName": "globe.europe.africa.fill",
    }


def main():
    existing = [x for x in json.loads(LANDMARKS.read_text()) if not x["id"].startswith("whc-")]
    curated = [(x["coordinate"]["latitude"], x["coordinate"]["longitude"]) for x in existing if x["country"] != "臺灣"]
    rows = fetch()
    # 每個遺產編號（去掉 bis/rev/-003 等延伸碼）只取一個點，先去重再查名稱；
    # 優先取純數字編號那一筆，通常是遺產本體而不是組成點
    first = {}
    for row in sorted(rows, key=lambda r: (not r["whs"]["value"].isdigit(), r["whs"]["value"])):
        base = re.match(r"\d+", row["whs"]["value"])
        if base:
            first.setdefault(base.group(), row)
    rows = list(first.values())
    items = entities([qid(r["item"]["value"]) for r in rows])
    names = {k: pick(e.get("labels", {})) for k, e in items.items()}
    descs = {k: pick(e.get("descriptions", {})) for k, e in items.items()}
    # 城市欄位：取 P131（所在行政區）的名稱，沒有時退回國名
    admin_of = {}
    for k, e in items.items():
        claims = e.get("claims", {}).get("P131", [])
        a = claims[0]["mainsnak"].get("datavalue", {}).get("value", {}).get("id") if claims else None
        if a:
            admin_of[k] = a
    admin_names = {k: pick(e.get("labels", {})) for k, e in entities(set(admin_of.values()), "labels").items()}
    cities = {k: admin_names.get(a) for k, a in admin_of.items() if admin_names.get(a)}
    ctry = entities([qid(r["country"]["value"]) for r in rows if "country" in r], "claims")
    qid_iso = {}
    for k, e in ctry.items():
        for c in e.get("claims", {}).get("P297", []):
            iso = c["mainsnak"].get("datavalue", {}).get("value")
            if iso:
                qid_iso.setdefault(k, iso)
    borders = load_borders()
    iso_names = zh_hant_country_names({i for i, _, _ in borders} | set(qid_iso.values()))
    seen, added = set(), []
    for row in rows:
        lm = to_landmark(row, names, descs, borders, iso_names, qid_iso, cities)
        if not lm or lm["id"] in seen:  # 同一遺產的多個組成點只取一個
            continue
        seen.add(lm["id"])
        p = (lm["coordinate"]["latitude"], lm["coordinate"]["longitude"])
        if any(distance_m(p, c) < 2_000 for c in curated):  # 已有手寫精選故事
            continue
        added.append(lm)
    added.sort(key=lambda x: x["id"])
    LANDMARKS.write_text(json.dumps(existing + added, ensure_ascii=False, separators=(",", ":")))
    print(f"kept {len(existing)}, added {len(added)} world heritage sites", file=sys.stderr)


if __name__ == "__main__":
    main()
