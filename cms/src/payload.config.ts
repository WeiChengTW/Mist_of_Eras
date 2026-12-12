import { postgresAdapter } from '@payloadcms/db-postgres'
import { sqliteAdapter } from '@payloadcms/db-sqlite'
import { s3Storage } from '@payloadcms/storage-s3'
import { lexicalEditor } from '@payloadcms/richtext-lexical'
import path from 'path'
import { buildConfig } from 'payload'
import { fileURLToPath } from 'url'
import sharp from 'sharp'
import { zhTw } from '@payloadcms/translations/languages/zhTw'
import { en } from '@payloadcms/translations/languages/en'

import { Users } from './collections/Users'
import { Media } from './collections/Media'
import { Landmarks } from './collections/Landmarks'
import { Submissions } from './collections/Submissions'

const filename = fileURLToPath(import.meta.url)
const dirname = path.dirname(filename)

export default buildConfig({
  admin: {
    user: Users.slug,
    meta: { titleSuffix: '｜時代迷霧 內容後台' },
    importMap: {
      baseDir: path.resolve(dirname),
    },
  },
  collections: [Submissions, Landmarks, Media, Users],
  // 後台介面預設繁體中文
  i18n: { supportedLanguages: { 'zh-TW': zhTw, en }, fallbackLanguage: 'zh-TW' },
  editor: lexicalEditor(),
  secret: process.env.PAYLOAD_SECRET || '',
  typescript: {
    outputFile: path.resolve(dirname, 'payload-types.ts'),
  },
  // 正式環境用 Supabase Postgres；DATABASE_URL 以 file: 開頭時改用本機 SQLite，方便不連網試用
  db: (process.env.DATABASE_URL || '').startsWith('file:')
    ? sqliteAdapter({ client: { url: process.env.DATABASE_URL || '' } })
    : postgresAdapter({ pool: { connectionString: process.env.DATABASE_URL || '' } }),
  sharp,
  plugins: [
    // 圖片存到 Supabase Storage（S3 相容）；Vercel 本身沒有可寫入的磁碟
    s3Storage({
      enabled: Boolean(process.env.S3_BUCKET),
      collections: { media: true },
      bucket: process.env.S3_BUCKET || '',
      config: {
        endpoint: process.env.S3_ENDPOINT,
        region: process.env.S3_REGION,
        forcePathStyle: true,
        credentials: {
          accessKeyId: process.env.S3_ACCESS_KEY_ID || '',
          secretAccessKey: process.env.S3_SECRET_ACCESS_KEY || '',
        },
      },
    }),
  ],
})
