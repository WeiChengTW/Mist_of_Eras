/** 從 Google 地圖連結或「緯度, 經度」文字取出座標。 */
export function parseCoords(text: string): { latitude: number; longitude: number } | null {
  const s = decodeURIComponent(text)
  const patterns = [
    /!3d(-?\d+\.\d+)!4d(-?\d+\.\d+)/, // 地點頁的精確座標，優先
    /@(-?\d+\.\d+),(-?\d+\.\d+)/, // 地圖中心
    /[?&](?:q|query|ll|destination)=(-?\d+\.\d+),\s*(-?\d+\.\d+)/,
    /^\s*(-?\d+\.\d+)\s*,\s*(-?\d+\.\d+)\s*$/, // 直接貼座標
  ]
  for (const p of patterns) {
    const m = s.match(p)
    if (!m) continue
    const latitude = Number(m[1])
    const longitude = Number(m[2])
    if (Math.abs(latitude) <= 90 && Math.abs(longitude) <= 180) return { latitude, longitude }
  }
  return null
}

/** 短網址（maps.app.goo.gl、goo.gl/maps）先追到原始網址再解析。 */
export async function resolveCoords(text: string) {
  const direct = parseCoords(text)
  if (direct || !/^https:\/\/(maps\.app\.goo\.gl|goo\.gl\/maps)\//.test(text.trim())) return direct
  try {
    let url = text.trim()
    for (let i = 0; i < 5; i++) {
      const res = await fetch(url, { redirect: 'manual' })
      const next = res.headers.get('location')
      if (!next) break
      url = new URL(next, url).toString()
      const found = parseCoords(url)
      if (found) return found
    }
  } catch {
    // 網路失敗就當作解析不到，由管理員手動補座標
  }
  return null
}

/** 兩點距離（公尺）。 */
export function distanceMeters(a: { lat: number; lng: number }, b: { lat: number; lng: number }) {
  const r = Math.PI / 180
  const x = (b.lng - a.lng) * r * Math.cos(((a.lat + b.lat) / 2) * r)
  const y = (b.lat - a.lat) * r
  return Math.sqrt(x * x + y * y) * 6371000
}
