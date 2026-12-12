import type { Access, CollectionConfig } from 'payload'

export const isAdmin: Access = ({ req }) => req.user?.role === 'admin'
export const isLoggedIn: Access = ({ req }) => Boolean(req.user)
export const canEditLandmarks = (user: unknown) =>
  ['admin', 'editor'].includes((user as { role?: string } | null)?.role ?? '')

const serverURL = () =>
  process.env.SERVER_URL ||
  (process.env.VERCEL_PROJECT_PRODUCTION_URL ? `https://${process.env.VERCEL_PROJECT_PRODUCTION_URL}` : 'http://localhost:3000')

/**
 * 角色（權限由低到高）：
 * - contributor 投稿者：只能寫「投稿」
 * - editor 作者：另外可以編輯古蹟草稿
 * - admin 管理員：發布、刪除、管理帳號
 * API Key 給同步腳本（scripts/sync_cms_stories.py）讀取已發布的故事。
 */
export const Users: CollectionConfig = {
  slug: 'users',
  labels: { singular: '帳號', plural: '帳號' },
  admin: {
    useAsTitle: 'email',
    defaultColumns: ['email', 'name', 'role', 'updatedAt'],
    description: '新增帳號時密碼隨意填；系統會寄一封「設定密碼」信給對方（需設定 RESEND_API_KEY）。',
  },
  auth: {
    useAPIKey: true,
    forgotPassword: {
      generateEmailSubject: () => '時代迷霧內容後台：設定你的密碼',
      generateEmailHTML: (args) =>
        `<p>你好，</p><p>請點下面的連結設定（或重設）你在「時代迷霧內容後台」的密碼：</p>
         <p><a href="${serverURL()}/admin/reset/${args?.token}">設定密碼</a></p>
         <p>連結一小時內有效。如果不是你提出的，請忽略這封信。</p>`,
    },
  },
  access: {
    create: isAdmin,
    delete: isAdmin,
    // 非管理員只看得到自己的帳號
    read: ({ req }) =>
      req.user?.role === 'admin' || (req.user ? { id: { equals: req.user.id } } : false),
    update: ({ req, id }) => req.user?.role === 'admin' || req.user?.id === id,
  },
  hooks: {
    beforeChange: [
      // 第一位使用者一定是管理員，避免建成投稿者後沒人能管理
      async ({ req, data, operation }) => {
        if (operation === 'create' && (await req.payload.count({ collection: 'users', req })).totalDocs === 0)
          data.role = 'admin'
        return data
      },
    ],
    afterChange: [
      // 管理員新增帳號後，寄「設定密碼」信當作邀請
      async ({ req, doc, operation }) => {
        if (operation !== 'create' || !req.user) return doc // 第一位使用者自己註冊，不寄
        try {
          await req.payload.forgotPassword({ collection: 'users', data: { email: doc.email }, req })
        } catch (err) {
          req.payload.logger.error({ err, msg: '邀請信寄送失敗' })
        }
        return doc
      },
    ],
  },
  fields: [
    {
      name: 'name',
      label: '署名名字',
      type: 'text',
      admin: { description: '會顯示在 App 故事頁的「故事貢獻」，可用筆名；沒填就不會署名' },
    },
    {
      name: 'role',
      label: '角色',
      type: 'select',
      required: true,
      defaultValue: 'contributor',
      options: [
        { label: '管理員', value: 'admin' },
        { label: '作者', value: 'editor' },
        { label: '投稿者', value: 'contributor' },
      ],
      access: { update: ({ req }) => req.user?.role === 'admin' },
    },
  ],
}
