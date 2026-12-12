import { useEffect, useId, useRef, useState } from 'react'
import { t } from '../../../shared/i18n'
import { dictionaryError, dictionaryText, type DictionaryEntry, type DictionaryProblem } from '../../../shared/dictionary'
import { MAX_TERM, MAX_TERMS } from '../../../shared/jargon'
import { SettingsActions, SettingsInfo, SettingsLabel, SettingsStatus } from './SettingsKit'
import { Pencil, Trash2 } from './Icons'

const problemText = (problem: DictionaryProblem) => problem === 'duplicate' ? t('That word or spelling is already in the dictionary.')
  : problem === 'full' ? t('The list is full.') : t('Use words or phrases of up to {limit} characters.', { limit: MAX_TERM })

export function Dictionary() {
  const [entries, setEntries] = useState<DictionaryEntry[]>()
  const [draft, setDraft] = useState<{ original?: string; word: string; heardAs: string; kind: 'words' | 'replacements' }>()
  const [error, setError] = useState('')
  const [busy, setBusy] = useState(false)
  const word = useRef<HTMLInputElement>(null)
  const heard = useRef<HTMLTextAreaElement>(null)
  const add = useRef<Partial<Record<'words' | 'replacements', HTMLButtonElement | null>>>({})
  const restoreFocus = useRef<'words' | 'replacements' | undefined>(undefined)
  const id = useId()
  const load = () => window.yogurt.settings.get().then(p => { setEntries(p.dictionary); setError('') }, () => setError(t("Couldn't load settings.")))
  useEffect(() => {
    let current = true
    const off = window.yogurt.settings.onDictionary(next => { current = false; setEntries(next) })
    void window.yogurt.settings.get().then(p => { if (current) setEntries(p.dictionary) }, () => { if (current) setError(t("Couldn't load settings.")) })
    return () => { current = false; off() }
  }, [])
  useEffect(() => { if (draft) (draft.kind === 'words' ? word.current : heard.current)?.focus() }, [draft?.original, draft?.kind])
  useEffect(() => { if (!draft && !busy && restoreFocus.current) { add.current[restoreFocus.current]?.focus(); restoreFocus.current = undefined } }, [draft, busy])
  const close = (kind = draft?.kind) => { restoreFocus.current = kind; setDraft(undefined); setError('') }
  const save = async (next: DictionaryEntry[], kind = draft?.kind) => {
    const problem = dictionaryError(next)
    if (problem) { setError(problemText(problem)); return }
    setBusy(true); setError('')
    try {
      const result = await window.yogurt.settings.setDictionary(next)
      if (result.error) { setError(problemText(result.error)); return }
      setEntries(result.entries); close(kind)
    } catch { setError(t("Couldn't save your changes")) }
    finally { setBusy(false) }
  }
  const submit = () => {
    if (!draft || !entries) return
    const entry = { word: dictionaryText(draft.word), heardAs: draft.heardAs.split('\n').map(dictionaryText).filter(Boolean) }
    if (draft.kind === 'replacements' && !entry.heardAs.length) { setError(problemText('invalid')); return }
    if (draft.original && !entries.some(entry => entry.word === draft.original)) { setError(t("Couldn't save your changes")); return }
    void save(draft.original ? entries.map(previous => previous.word === draft.original ? entry : previous) : [...entries, entry])
  }
  const addButton = (kind: 'words' | 'replacements') => <button ref={element => { add.current[kind] = element }} className="workspace-button" disabled={busy || !!draft || (entries?.length ?? 0) >= MAX_TERMS} data-testid={`dictionary-add-${kind}`} onClick={() => { setError(''); setDraft({ word: '', heardAs: '', kind }) }}>{kind === 'words' ? t('Add word') : t('Add replacement')}</button>
  return <div data-testid="dictionary">
    {!entries ? <SettingsStatus>{error || t('Loading…')}{error && <button className="text-action" onClick={() => void load()}>{t('Try again')}</button>}</SettingsStatus> : <>
      {(['words', 'replacements'] as const).map(kind => {
        const items = entries.filter(entry => (entry.heardAs.length > 0) === (kind === 'replacements'))
        const title = kind === 'words' ? t('Words') : t('Replacements')
        return <section key={kind} data-testid={`dictionary-${kind}`} aria-labelledby={`${id}-${kind}`}>
          <h3 id={`${id}-${kind}`} className="settings-section-heading" data-settings-keywords={kind === 'words' ? t('Custom words') : `${t('Heard as')} ${t('Write as')}`}>
            {title} <SettingsInfo>{kind === 'words' ? t('Words and names to spell correctly.') : t('Replace heard spellings in new transcripts and dictations.')}</SettingsInfo>
          </h3>
          {!items.length && draft?.kind !== kind && <div className="empty-state"><div className="empty-state-content">
            <p className="settings-description">{kind === 'words' ? t('No words yet.') : t('No replacements yet.')}</p>
            <SettingsActions className="justify-center">{addButton(kind)}</SettingsActions>
          </div></div>}
          <ul className="settings-group" aria-label={title}>
            {items.map(entry => <li key={entry.word} className="settings-row settings-row-inline" data-testid="dictionary-entry">
              <div className="settings-row-copy dictionary-entry-text">
                {kind === 'replacements' && <><p className="settings-label truncate" title={entry.heardAs.join(', ')}><span className="sr-only">{t('Heard as')} </span><bdi>{entry.heardAs.join(', ')}</bdi></p><span aria-hidden="true" className="text-muted">→</span></>}
                <p className="settings-label truncate" title={entry.word}>{kind === 'replacements' && <span className="sr-only">{t('Write as')} </span>}<bdi>{entry.word}</bdi></p>
              </div>
              <div className="dictation-actions">
                <button className="ghost-btn" disabled={busy || !!draft} aria-label={t('Edit {name}', { name: entry.word })} onClick={() => { setError(''); setDraft({ original: entry.word, word: entry.word, heardAs: entry.heardAs.join('\n'), kind }) }}><Pencil size={14} aria-hidden="true" /></button>
                <button className="ghost-btn" disabled={busy || !!draft} aria-label={t('Remove {name}', { name: entry.word })} onClick={() => void save(entries.filter(previous => previous.word !== entry.word), kind)}><Trash2 size={14} aria-hidden="true" /></button>
              </div>
            </li>)}
          </ul>
          {draft?.kind === kind && <form className="settings-group dictionary-form" data-testid="dictionary-form" onSubmit={event => { event.preventDefault(); if (!busy) submit() }}>
            {kind === 'replacements' && <div className="settings-row">
              <div className="settings-row-copy">
                <SettingsLabel htmlFor={`${id}-heard`} className="settings-label">{t('Heard as')}</SettingsLabel>
                <p id={`${id}-hint`} className="settings-description">{t('One spelling per line.')}</p>
              </div>
              <textarea ref={heard} id={`${id}-heard`} aria-labelledby={`${id}-heard-label`} data-testid="dictionary-heard" className="settings-name-field" dir="auto" spellCheck={false} rows={3} required disabled={busy} value={draft.heardAs}
                aria-describedby={`${id}-hint${error ? ` ${id}-error` : ''}`} aria-invalid={!!error} onChange={event => { setError(''); setDraft({ ...draft, heardAs: event.target.value }) }} />
            </div>}
            <div className="settings-row">
              <SettingsLabel htmlFor={`${id}-word`} className="settings-label settings-row-copy">{kind === 'words' ? t('Word') : t('Write as')}</SettingsLabel>
              <input ref={word} id={`${id}-word`} aria-labelledby={`${id}-word-label`} data-testid="dictionary-word" className="settings-name-field" dir="auto" autoComplete="off" spellCheck={false} maxLength={MAX_TERM} required disabled={busy} value={draft.word}
                aria-describedby={error ? `${id}-error` : undefined} aria-invalid={!!error} onChange={event => { setError(''); setDraft({ ...draft, word: event.target.value }) }} />
            </div>
            <SettingsActions>
              <button type="submit" className="workspace-button primary" disabled={busy} data-testid="dictionary-save">{t('Save')}</button>
              <button type="button" className="ghost-btn" disabled={busy} onClick={() => close()}>{t('Cancel')}</button>
            </SettingsActions>
          </form>}
          {error && draft?.kind === kind && <SettingsStatus role="alert" id={`${id}-error`} data-testid="dictionary-error">{error}</SettingsStatus>}
          {!draft && items.length > 0 && <SettingsActions>{addButton(kind)}</SettingsActions>}
        </section>
      })}
      {error && !draft && <SettingsStatus role="alert" data-testid="dictionary-error">{error}</SettingsStatus>}
    </>}
  </div>
}
