import type { Access, CollectionConfig } from 'payload'
import { isLoggedIn } from './Users'
import { categoryOptions, continents, eraOptions } from './Landmarks'
import { resolveCoords } from '../lib/coords'
import { landmarkById, landmarkIndex, nearbyLandmarks } from '../lib/landmarkIndex'

// 管理員看全部；其他人只看自己的投稿
const adminOrOwn: Access = ({ req }) =>
  req.user?.role === 'admin' || (req.user ? { author: { equals: req.user.id } } : false)

const adminOnly = ({ req }: { req: { user?: { role?: string | null } | null } }) =>
  req.user?.role === 'admin'

type LexicalNode = { text?: string; type?: string; children?: LexicalNode[] }
const plainText = (node?: LexicalNode): string =>
  !node
    ? ''
    : node.text ??
      (node.children ?? []).map(plainText).join(node.type === 'root' ? '\n\n' : '')

const idOf = (v: unknown) => (v && typeof v === 'object' ? (v as { id: number | string }).id : v) as number | string | undefined

/**
 * 投稿：任何帳號都能像寫部落格一樣提出修正、新故事、新景點、感想、彩蛋。
 * 不會直接進 App。管理員標成「採用」時，自動建立（或連到）一筆古蹟草稿，再補齊欄位後發布。
 */
export const Submissions: CollectionConfig = {
  slug: 'submissions',
  labels: { singular: '投稿', plural: '投稿' },
  admin: {
    useAsTitle: 'title',
    defaultColumns: ['title', 'kind', 'status', 'author', 'updatedAt'],
    description: '想補充或修正古蹟故事、推薦新景點、分享感想或彩蛋，都從這裡投稿。',
  },
  access: {
    read: adminOrOwn,
    create: isLoggedIn,
    update: adminOrOwn,
    delete: adminOrOwn,
  },
  endpoints: [
    {
      // 給「相關古蹟」選單用的 App 內建古蹟清單
      path: '/landmark-options',
      method: 'get',
      handler: (req) =>
        req.user
          ? Response.json(landmarkIndex.map((l) => [l.id, `${l.name}（${l.city ?? ''}）`]))
          : Response.json({ message: '請先登入' }, { status: 401 }),
    },
  ],
  hooks: {
    beforeChange: [
      async ({ req, data, operation, originalDoc }) => {
        if (operation === 'create' && req.user) data.author = req.user.id
        // 地圖連結有變才重新解析座標
        if (data.mapLink && data.mapLink !== originalDoc?.mapLink) {
          const c = await resolveCoords(data.mapLink)
          data.latitude = c?.latitude ?? null
          data.longitude = c?.longitude ?? null
        }
        return data
      },
    ],
    afterChange: [
      async ({ doc, previousDoc, req, context }) => {
        if (context.skipConvert || doc.status !== 'accepted' || previousDoc?.status === 'accepted' || doc.landmark) return doc
        const { payload } = req
        const ref: string | undefined = doc.landmarkRef || undefined
        const authorId = idOf(doc.author)
        const existing = ref
          ? (await payload.find({ collection: 'landmarks', where: { landmarkId: { equals: ref } }, limit: 1, draft: true, depth: 0, req })).docs[0]
          : undefined

        let landmarkId: number | string
        if (existing) {
          landmarkId = existing.id
          const ids = (existing.contributors ?? []).map(idOf)
          if (authorId && !ids.includes(authorId))
            await payload.update({ collection: 'landmarks', id: existing.id, draft: true, req, data: { contributors: [...ids, authorId] as number[] } })
        } else {
          // 從 App 內建資料帶入已知欄位，只留故事給管理員補
          const base = ref ? landmarkById.get(ref) : undefined
          const pick = <T,>(v: unknown, allowed: T[]) => (allowed.includes(v as T) ? (v as T) : undefined)
          const text = plainText(doc.body?.root)
          const lat = base?.lat ?? doc.latitude
          const lng = base?.lng ?? doc.longitude
          const created = await payload.create({
            collection: 'landmarks',
            draft: true,
            req,
            data: {
              _status: 'draft',
              landmarkId: ref ?? `cms-${doc.id}`,
              name: (base?.name as string) ?? doc.title,
              subtitle: base?.subtitle as string,
              era: pick(base?.era, eraOptions.map((o) => o.value)),
              category: pick(base?.category, categoryOptions.map((o) => o.value)),
              yearBuilt: base?.yearBuilt as string,
              yearBuiltNumeric: base?.yearBuiltNumeric as number,
              region: base?.region as string,
              city: base?.city as string,
              country: (base?.country as string) ?? undefined,
              continent: pick(base?.continent, continents),
              address: base?.address as string,
              unlockRadiusMeters: (base?.unlockRadiusMeters as number) ?? 80,
              sourceAttribution: base?.sourceAttribution as string,
              coordinate: lat != null && lng != null ? { latitude: lat, longitude: lng } : undefined,
              fullStory: doc.kind === 'story' || doc.kind === 'newPlace' ? text : undefined,
              funFact: doc.kind === 'easterEgg' ? text : undefined,
              coverImage: idOf(doc.photos?.[0]) as number | undefined,
              contributors: authorId ? [authorId as number] : [],
            } as never,
          })
          landmarkId = created.id
        }
        await payload.update({ collection: 'submissions', id: doc.id, req, context: { skipConvert: true }, data: { landmark: landmarkId as number } })
        return { ...doc, landmark: landmarkId }
      },
    ],
  },
  fields: [
    {
      name: 'kind',
      label: '類型',
      type: 'select',
      required: true,
      defaultValue: 'story',
      options: [
        { label: '修正', value: 'correction' },
        { label: '新故事', value: 'story' },
        { label: '新景點', value: 'newPlace' },
        { label: '感想', value: 'reflection' },
        { label: '彩蛋', value: 'easterEgg' },
      ],
    },
    {
      name: 'landmarkRef',
      label: '相關古蹟',
      type: 'text',
      admin: {
        description: '輸入名稱搜尋 App 裡的古蹟；新景點不用選',
        condition: (data) => data?.kind !== 'newPlace',
        components: { Field: '/components/LandmarkPicker#LandmarkPicker' },
      },
    },
    {
      name: 'mapLink',
      label: '位置',
      type: 'text',
      admin: {
        description: '貼上 Google 地圖的分享連結，或直接輸入「緯度, 經度」',
        condition: (data) => data?.kind === 'newPlace',
      },
    },
    {
      type: 'row',
      admin: { condition: (data) => data?.kind === 'newPlace' },
      fields: [
        { name: 'latitude', label: '緯度（自動）', type: 'number', admin: { readOnly: true } },
        { name: 'longitude', label: '經度（自動）', type: 'number', admin: { readOnly: true } },
      ],
    },
    {
      name: 'nearby',
      label: '200 公尺內已有古蹟',
      type: 'text',
      virtual: true,
      admin: { readOnly: true, condition: (data) => data?.kind === 'newPlace' && data?.latitude != null },
      hooks: {
        afterRead: [
          ({ data }) =>
            data?.latitude == null
              ? ''
              : nearbyLandmarks(data.latitude, data.longitude)
                  .slice(0, 5)
                  .map((l) => `${l.name}（${l.distance}m）`)
                  .join('、') || '沒有，應該是新地點',
        ],
      },
    },
    { name: 'title', label: '標題', type: 'text', required: true },
    { name: 'body', label: '內文', type: 'richText', required: true },
    {
      name: 'photos',
      label: '照片',
      type: 'upload',
      relationTo: 'media',
      hasMany: true,
      admin: { description: '自己拍的或可公開使用的照片；上傳時要填來源與授權' },
    },
    {
      name: 'status',
      label: '狀態',
      type: 'select',
      required: true,
      defaultValue: 'pending',
      options: [
        { label: '待審', value: 'pending' },
        { label: '採用', value: 'accepted' },
        { label: '不採用', value: 'rejected' },
      ],
      access: { create: adminOnly, update: adminOnly },
      admin: { position: 'sidebar', description: '標成「採用」會自動建立古蹟草稿' },
    },
    {
      name: 'reviewNote',
      label: '審核回覆',
      type: 'textarea',
      access: { create: adminOnly, update: adminOnly },
      admin: { position: 'sidebar', description: '投稿者看得到，可寫採用或不採用的原因' },
    },
    {
      name: 'landmark',
      label: '已轉成古蹟',
      type: 'relationship',
      relationTo: 'landmarks',
      access: { create: adminOnly, update: adminOnly },
      admin: { position: 'sidebar', readOnly: true },
    },
    {
      name: 'author',
      label: '投稿者',
      type: 'relationship',
      relationTo: 'users',
      access: { update: adminOnly },
      admin: { position: 'sidebar', readOnly: true },
    },
  ],
}
