'use client'
import { FieldDescription, FieldLabel, useField } from '@payloadcms/ui'
import type { TextFieldClientComponent } from 'payload'
import { useEffect, useMemo, useState } from 'react'

// 用瀏覽器原生 datalist 做搜尋：3,550 筆不卡，也不用額外套件
export const LandmarkPicker: TextFieldClientComponent = ({ path, field }) => {
  const { value, setValue } = useField<string>({ path })
  const [options, setOptions] = useState<[string, string][]>([])
  const [text, setText] = useState('')

  useEffect(() => {
    fetch('/api/submissions/landmark-options', { credentials: 'include' })
      .then((r) => (r.ok ? r.json() : []))
      .then(setOptions)
  }, [])

  const labelById = useMemo(() => new Map(options), [options])
  const idByLabel = useMemo(() => new Map(options.map(([id, label]) => [label, id])), [options])

  useEffect(() => {
    if (value && labelById.has(value)) setText(labelById.get(value)!)
  }, [value, labelById])

  return (
    <div className="field-type text" style={{ marginBottom: 'var(--base)' }}>
      <FieldLabel label={field.label} path={path} />
      <input
        list={`${path}-options`}
        value={text}
        placeholder="輸入古蹟名稱…"
        onChange={(e) => {
          setText(e.target.value)
          setValue(idByLabel.get(e.target.value) ?? (e.target.value === '' ? null : value))
        }}
        style={{ width: '100%' }}
      />
      <datalist id={`${path}-options`}>
        {options.map(([id, label]) => (
          <option key={id} value={label} />
        ))}
      </datalist>
      <FieldDescription description={field.admin?.description} path={path} />
    </div>
  )
}
