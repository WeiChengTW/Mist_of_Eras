import type { Access, CollectionConfig } from 'payload'
import { isLoggedIn } from './Users'

// 管理員看全部；作者只看自己的投稿
const adminOrOwn: Access = ({ req }) =>
  req.user?.role === 'admin' || (req.user ? { author: { equals: req.user.id } } : false)

const adminOnly = ({ req }: { req: { user?: { role?: string | null } | null } }) =>
  req.user?.role === 'admin'

/**
 * 投稿：作者像寫部落格一樣提出修正、新故事、感想、彩蛋。
 * 不會直接進 App；管理員採用後，手動整理進「古蹟」。
 */
export const Submissions: CollectionConfig = {
  slug: 'submissions',
  labels: { singular: '投稿', plural: '投稿' },
  admin: {
    useAsTitle: 'title',
    defaultColumns: ['title', 'kind', 'landmark', 'status', 'author', 'updatedAt'],
  },
  access: {
    read: adminOrOwn,
    create: isLoggedIn,
    update: adminOrOwn,
    delete: adminOrOwn,
  },
  hooks: {
    beforeChange: [
      ({ req, data, operation }) => {
        if (operation === 'create' && req.user) data.author = req.user.id
        return data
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
        { label: '感想', value: 'reflection' },
        { label: '彩蛋', value: 'easterEgg' },
      ],
    },
    {
      name: 'landmark',
      label: '相關古蹟',
      type: 'relationship',
      relationTo: 'landmarks',
      admin: { description: '可不選，例如新古蹟的故事' },
    },
    { name: 'title', label: '標題', type: 'text', required: true },
    { name: 'body', label: '內文', type: 'richText', required: true },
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
      admin: { position: 'sidebar' },
    },
    {
      name: 'reviewNote',
      label: '審核回覆',
      type: 'textarea',
      access: { create: adminOnly, update: adminOnly },
      admin: { position: 'sidebar' },
    },
    {
      name: 'author',
      label: '作者',
      type: 'relationship',
      relationTo: 'users',
      access: { update: adminOnly },
      admin: { position: 'sidebar', readOnly: true },
    },
  ],
}
