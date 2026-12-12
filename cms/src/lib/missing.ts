/** 古蹟發布前必填但還沒填的欄位（和 Landmarks 的 required 以及同步腳本 REQUIRED 一致）。 */
const REQUIRED: [string, string][] = [
  ['landmarkId', '古蹟 ID'],
  ['name', '名稱'],
  ['subtitle', '副標'],
  ['era', '時代'],
  ['category', '文資等級'],
  ['yearBuilt', '興建年代'],
  ['coordinate.latitude', '緯度'],
  ['coordinate.longitude', '經度'],
  ['region', '地區'],
  ['city', '城市'],
  ['country', '國家'],
  ['continent', '洲'],
  ['summary', '摘要'],
  ['fullStory', '完整故事'],
  ['architecturalHighlights', '建築亮點'],
  ['certificateTitle', '獎狀名稱'],
  ['badgeIconName', '圖示'],
  ['sourceAttribution', '資料出處'],
]

export function missingFields(doc: Record<string, unknown>): string[] {
  return REQUIRED.filter(([path]) => {
    const v = path.split('.').reduce<unknown>((o, k) => (o as Record<string, unknown> | undefined)?.[k], doc)
    return v == null || v === '' || (Array.isArray(v) && v.length === 0)
  }).map(([, label]) => label)
}
