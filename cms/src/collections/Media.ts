import type { CollectionConfig } from 'payload'
import { isAdmin, isLoggedIn } from './Users'

export const Media: CollectionConfig = {
  slug: 'media',
  labels: { singular: '圖片', plural: '圖片' },
  access: {
    read: () => true,
    create: isLoggedIn,
    update: isLoggedIn,
    delete: isAdmin,
  },
  fields: [
    { name: 'alt', label: '圖片說明', type: 'text', required: true },
    { name: 'credit', label: '來源與授權', type: 'text', required: true, admin: { description: '例如：Wikimedia Commons, CC BY-SA 4.0' } },
  ],
  upload: { mimeTypes: ['image/*'] },
}
