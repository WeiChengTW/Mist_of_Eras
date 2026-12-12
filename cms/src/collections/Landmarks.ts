import type { Access, CollectionConfig, Field } from 'payload'
import { canEditLandmarks, isAdmin, isLoggedIn } from './Users'
import { nearbyLandmarks } from '../lib/landmarkIndex'
import { missingFields } from '../lib/missing'

// 和 App 的 HistoricalEra 一致（Sources/MistCore/Models/HistoricalEra.swift）
export const eraOptions = [
  { label: '史前與古文明', value: 'prehistoricAndAncient' },
  { label: '大航海荷西時期', value: 'dutchAndSpanish' },
  { label: '明清史蹟', value: 'mingQing' },
  { label: '日治時期', value: 'japaneseEra' },
  { label: '近現代遺跡', value: 'modernHeritage' },
  { label: '世界古蹟', value: 'worldWonders' },
]

// 和 App 的 LandmarkGrade 對應：選這些值才會被算進正確的等級
export const continents = ['亞洲', '歐洲', '非洲', '北美洲', '南美洲', '大洋洲']

export const categoryOptions = ['UNESCO 世界遺產', '國定古蹟', '國定考古遺址', '直轄市定古蹟', '縣(市)定古蹟', '歷史建築', '歷史風貌特定專用區'].map(
  (v) => ({ label: v, value: v }),
)

// 作者只能存草稿；投稿者不能直接改古蹟
const draftsOnlyForEditors: Access = ({ req, data }) =>
  req.user?.role === 'admin' || (canEditLandmarks(req.user) && data?._status !== 'published')

const text = (name: string, label: string, extra: Partial<Field> = {}): Field =>
  ({ name, label, type: 'text', ...extra }) as Field

/**
 * 精選故事。欄位名稱和 App 的 landmarks.json 相同，
 * 同步腳本只需把 landmarkId 改回 id、陣列攤平即可。
 */
export const Landmarks: CollectionConfig = {
  slug: 'landmarks',
  labels: { singular: '古蹟故事', plural: '古蹟故事' },
  admin: {
    useAsTitle: 'name',
    defaultColumns: ['name', 'missing', 'city', '_status', 'contributors', 'updatedAt'],
    hidden: ({ user }) => !canEditLandmarks(user),
    listSearchableFields: ['name', 'landmarkId', 'city', 'region'],
  },
  versions: { drafts: true, maxPerDoc: 50 },
  access: {
    read: isLoggedIn,
    create: draftsOnlyForEditors,
    update: draftsOnlyForEditors,
    delete: isAdmin,
  },
  fields: [
    {
      name: 'missing',
      label: '發布前待補',
      type: 'text',
      virtual: true,
      admin: { readOnly: true, position: 'sidebar', description: '空白代表欄位齊全，可以發布' },
      hooks: { afterRead: [({ data }) => missingFields(data ?? {}).join('、')] },
    },
    {
      name: 'nearby',
      label: '200 公尺內已有古蹟',
      type: 'text',
      virtual: true,
      admin: { readOnly: true, position: 'sidebar', description: '確認不是重複景點' },
      hooks: {
        afterRead: [
          ({ data }) => {
            const c = data?.coordinate
            if (c?.latitude == null || c?.longitude == null) return ''
            return nearbyLandmarks(c.latitude, c.longitude, 200, data?.landmarkId)
              .slice(0, 5)
              .map((l) => `${l.name}（${l.distance}m）`)
              .join('、')
          },
        ],
      },
    },
    {
      name: 'contributors',
      label: '貢獻者',
      type: 'relationship',
      relationTo: 'users',
      hasMany: true,
      admin: { position: 'sidebar', description: '署名用；投稿採用時自動加入' },
    },
    {
      // App 署名用：只輸出帳號的「名字」，沒填名字的不列（不外流 email）
      name: 'credits',
      type: 'text',
      hasMany: true,
      virtual: true,
      admin: { hidden: true },
      hooks: {
        afterRead: [
          async ({ data, req }) => {
            const ids = ((data?.contributors ?? []) as (number | { id: number })[]).map((c) =>
              typeof c === 'object' ? c.id : c,
            )
            if (!ids.length) return []
            // ponytail: 每筆古蹟一次查詢，列表很大時再改批次
            const { docs } = await req.payload.find({
              collection: 'users',
              where: { id: { in: ids } },
              depth: 0,
              pagination: false,
              overrideAccess: true,
              req,
            })
            const names = new Map(docs.map((u) => [u.id, u.name?.trim()]))
            return ids.map((id) => names.get(id)).filter(Boolean)
          },
        ],
      },
    },
    {
      type: 'tabs',
      tabs: [
        {
          label: '基本資料',
          fields: [
            text('landmarkId', '古蹟 ID', {
              required: true,
              unique: true,
              index: true,
              admin: { description: '英數小寫加連字號，例如 taipei-north-gate。要覆蓋現有古蹟時填相同 ID。' },
              validate: (v: unknown) => (typeof v === 'string' && /^[a-z0-9-]+$/.test(v)) || '只能用小寫英文、數字與 -',
            } as Partial<Field>),
            text('name', '名稱', { required: true }),
            text('subtitle', '副標', { required: true }),
            { name: 'era', label: '時代', type: 'select', required: true, options: eraOptions },
            { name: 'category', label: '文資等級', type: 'select', required: true, options: categoryOptions },
            text('yearBuilt', '興建年代（顯示用）', { required: true, admin: { description: '例如：1884年（清光緒十年）' } }),
            {
              name: 'yearBuiltNumeric',
              label: '興建年份（數字）',
              type: 'number',
              admin: { description: '時間軸排序用；西元前請填負數' },
            },
            {
              name: 'coverImage',
              label: '封面圖',
              type: 'upload',
              relationTo: 'media',
              admin: { description: 'App 尚未顯示圖片，先收集素材' },
            },
          ],
        },
        {
          label: '位置',
          fields: [
            {
              name: 'coordinate',
              label: '座標（WGS-84）',
              type: 'group',
              fields: [
                { name: 'latitude', label: '緯度', type: 'number', required: true, min: -90, max: 90 },
                { name: 'longitude', label: '經度', type: 'number', required: true, min: -180, max: 180 },
              ],
            },
            {
              name: 'unlockRadiusMeters',
              label: '解鎖半徑（公尺）',
              type: 'number',
              required: true,
              defaultValue: 80,
              min: 30,
              max: 500,
            },
            text('region', '地區', { required: true, admin: { description: '例如：臺北市中正區' } }),
            text('city', '城市', { required: true, admin: { description: '例如：臺北市' } }),
            text('country', '國家', { required: true, defaultValue: '臺灣' }),
            {
              name: 'continent',
              label: '洲',
              type: 'select',
              required: true,
              defaultValue: '亞洲',
              options: continents.map((v) => ({ label: v, value: v })),
            },
            text('address', '地址'),
          ],
        },
        {
          label: '故事',
          fields: [
            { name: 'summary', label: '摘要', type: 'textarea', required: true, maxLength: 200 },
            { name: 'fullStory', label: '完整故事', type: 'textarea', required: true },
            {
              name: 'architecturalHighlights',
              label: '建築亮點',
              type: 'array',
              labels: { singular: '亮點', plural: '亮點' },
              required: true,
              minRows: 1,
              fields: [text('text', '內容', { required: true })],
            },
            { name: 'funFact', label: '冷知識', type: 'textarea' },
            {
              name: 'eraLayers',
              label: '時代地層',
              type: 'array',
              labels: { singular: '地層', plural: '地層' },
              admin: { description: '同一座古蹟在不同時代的樣貌，依造訪次數逐層解鎖' },
              fields: [
                text('layerId', '地層 ID', { admin: { description: '可留空，同步時自動產生；已有的請勿修改' } }),
                text('periodLabel', '時期標籤', { required: true, admin: { description: '例如：1653 荷治' } }),
                text('title', '標題', { required: true }),
                { name: 'description', label: '說明', type: 'textarea', required: true },
                { name: 'era', label: '時代', type: 'select', required: true, options: eraOptions },
                { name: 'yearNumeric', label: '年份', type: 'number' },
              ],
            },
          ],
        },
        {
          label: '認證與出處',
          fields: [
            text('certificateTitle', '獎狀名稱', { required: true }),
            text('badgeIconName', '圖示（SF Symbol）', { required: true, defaultValue: 'building.columns.fill' }),
            text('sourceAttribution', '資料出處', { required: true }),
          ],
        },
      ],
    },
  ],
}
