import type { ServerProps } from 'payload'
import { missingFields } from '../lib/missing'

const STATUS: Record<string, string> = { pending: '⏳ 審核中', accepted: '✅ 已採用', rejected: '✗ 不採用' }

const box: React.CSSProperties = {
  flex: '1 1 200px',
  padding: 'calc(var(--base) * 0.8)',
  border: '1px solid var(--theme-elevation-150)',
  borderRadius: 'var(--style-radius-m)',
  textDecoration: 'none',
  color: 'inherit',
}

/** 後台首頁的待辦：管理員看審稿與待補欄位，其他人看自己的投稿進度。 */
export async function Todo({ payload, user }: ServerProps) {
  if (!user) return null
  const isAdmin = (user as { role?: string }).role === 'admin'
  // 沒填署名名字時，投稿被採用也不會出現在 App 的「故事貢獻」
  const nameReminder = !(user as { name?: string }).name?.trim() && (
    <a
      href="/admin/account"
      style={{ ...box, display: 'block', marginBottom: 'var(--base)', borderColor: 'var(--theme-warning-500)', background: 'var(--theme-warning-50)' }}
    >
      <b>✍️ 先填上你的署名名字</b>
      <br />
      投稿被採用後，名字會顯示在 App 故事頁的「故事貢獻」。沒填的話不會署名。點這裡到帳號頁填寫。
    </a>
  )
  const count = async (status: string) =>
    (await payload.count({ collection: 'submissions', where: { status: { equals: status } }, user, overrideAccess: false })).totalDocs
  const [pending, accepted] = await Promise.all([count('pending'), count('accepted')])

  if (!isAdmin) {
    const recent = (
      await payload.find({ collection: 'submissions', sort: '-updatedAt', limit: 5, depth: 0, user, overrideAccess: false })
    ).docs
    return (
      <div style={{ marginBottom: 'calc(var(--base) * 2)' }}>
        {nameReminder}
        <h2>我的投稿</h2>
        <div style={{ display: 'flex', gap: 'var(--base)', flexWrap: 'wrap' }}>
          <a style={box} href="/admin/collections/submissions/create"><b>＋ 寫一篇投稿</b><br />修正、新故事、新景點、感想、彩蛋</a>
          <a style={box} href="/admin/collections/submissions"><b>{pending}</b> 篇審核中・<b>{accepted}</b> 篇已採用</a>
        </div>
        {recent.length > 0 && (
          <ul style={{ margin: 'var(--base) 0 0', paddingLeft: '1.2em' }}>
            {recent.map((s) => (
              <li key={s.id}>
                <a href={`/admin/collections/submissions/${s.id}`}>{s.title}</a>：{STATUS[s.status] ?? s.status}
                {s.reviewNote ? `（管理員回覆：${s.reviewNote}）` : ''}
              </li>
            ))}
          </ul>
        )}
      </div>
    )
  }

  const drafts = (
    await payload.find({ collection: 'landmarks', draft: true, where: { _status: { equals: 'draft' } }, limit: 200, depth: 0, pagination: false })
  ).docs.map((d) => ({ id: d.id, name: d.name || d.landmarkId, missing: missingFields(d as never) }))
  const ready = drafts.filter((d) => d.missing.length === 0)
  const incomplete = drafts.filter((d) => d.missing.length > 0)

  return (
    <div style={{ marginBottom: 'calc(var(--base) * 2)' }}>
      {nameReminder}
      <h2>待辦</h2>
      <div style={{ display: 'flex', gap: 'var(--base)', flexWrap: 'wrap', marginBottom: 'var(--base)' }}>
        <a style={box} href="/admin/collections/submissions?where[status][equals]=pending"><b>{pending}</b> 篇投稿待審</a>
        <a style={box} href="/admin/collections/landmarks?where[_status][equals]=draft"><b>{incomplete.length}</b> 篇草稿還缺欄位</a>
        <a style={box} href="/admin/collections/landmarks?where[_status][equals]=draft"><b>{ready.length}</b> 篇草稿可以發布</a>
      </div>
      {drafts.length > 0 && (
        <ul style={{ margin: 0, paddingLeft: '1.2em' }}>
          {[...ready, ...incomplete].slice(0, 15).map((d) => (
            <li key={d.id}>
              <a href={`/admin/collections/landmarks/${d.id}`}>{d.name}</a>
              {d.missing.length ? `：缺 ${d.missing.join('、')}` : '：✅ 可以發布'}
            </li>
          ))}
        </ul>
      )}
    </div>
  )
}
