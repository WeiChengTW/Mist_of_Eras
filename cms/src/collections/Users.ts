import type { Access, CollectionConfig } from 'payload'

export const isAdmin: Access = ({ req }) => req.user?.role === 'admin'
export const isLoggedIn: Access = ({ req }) => Boolean(req.user)

/**
 * 角色：
 * - admin：管理帳號、刪除故事、發布
 * - editor：撰寫與修改故事、上傳圖片，送出草稿
 * API Key 給同步腳本（scripts/sync_cms_stories.py）讀取已發布的故事。
 */
export const Users: CollectionConfig = {
  slug: 'users',
  labels: { singular: '帳號', plural: '帳號' },
  admin: { useAsTitle: 'email' },
  auth: { useAPIKey: true },
  access: {
    create: isAdmin,
    delete: isAdmin,
    // 作者只看得到自己的帳號
    read: ({ req }) =>
      req.user?.role === 'admin' || (req.user ? { id: { equals: req.user.id } } : false),
    update: ({ req, id }) => req.user?.role === 'admin' || req.user?.id === id,
  },
  fields: [
    { name: 'name', label: '名稱', type: 'text' },
    {
      name: 'role',
      label: '角色',
      type: 'select',
      required: true,
      defaultValue: 'editor',
      options: [
        { label: '管理員', value: 'admin' },
        { label: '作者', value: 'editor' },
      ],
      access: { update: ({ req }) => req.user?.role === 'admin' },
    },
  ],
}
