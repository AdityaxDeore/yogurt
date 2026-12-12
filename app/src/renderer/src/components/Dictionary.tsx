import { useEffect, useId, useRef, useState } from 'react'
import { t } from '../../../shared/i18n'
import { dictionaryError, dictionaryText, type DictionaryEntry, type DictionaryProblem } from '../../../shared/dictionary'
import { MAX_TERM, MAX_TERMS } from '../../../shared/jargon'
import { SettingsActions, SettingsStatus } from './SettingsKit'
import { Pencil, Trash2 } from './Icons'

const problemText = (problem: DictionaryProblem) => problem === 'duplicate' ? t('That word or spelling is already in the dictionary.')
  : problem === 'full' ? t('The list is full.') : t('Use words or phrases of up to {limit} characters.', { limit: MAX_TERM })

export function Dictionary() {
  const [entries, setEntries] = useState<DictionaryEntry[]>()
  const [draft, setDraft] = useState<{ original?: string; word: string; heardAs: string }>()
  const [error, setError] = useState('')
  const [busy, setBusy] = useState(false)
  const word = useRef<HTMLInputElement>(null)
  const add = useRef<HTMLButtonElement>(null)
  const restoreFocus = useRef(false)
  const id = useId()
  const load = () => window.yogurt.settings.get().then(p => { setEntries(p.dictionary); setError('') }, () => setError(t("Couldn't load settings.")))
  useEffect(() => {
    let current = true
    const off = window.yogurt.settings.onDictionary(next => { current = false; setEntries(next) })
    void window.yogurt.settings.get().then(p => { if (current) setEntries(p.dictionary) }, () => { if (current) setError(t("Couldn't load settings.")) })
    return () => { current = false; off() }
  }, [])
  useEffect(() => { if (draft) word.current?.focus() }, [draft?.original, !!draft])
  useEffect(() => { if (!draft && !busy && restoreFocus.current) { restoreFocus.current = false; add.current?.focus() } }, [draft, busy])
  const close = () => { restoreFocus.current = true; setDraft(undefined); setError('') }
  const save = async (next: DictionaryEntry[]) => {
    const problem = dictionaryError(next)
    if (problem) { setError(problemText(problem)); return }
    setBusy(true); setError('')
    try {
      const result = await window.yogurt.settings.setDictionary(next)
      if (result.error) { setError(problemText(result.error)); return }
      setEntries(result.entries); close()
    } catch { setError(t("Couldn't save your changes")) }
    finally { setBusy(false) }
  }
  const submit = () => {
    if (!draft || !entries) return
    const entry = { word: dictionaryText(draft.word), heardAs: draft.heardAs.split('\n').map(dictionaryText).filter(Boolean) }
    if (draft.original && !entries.some(entry => entry.word === draft.original)) { setError(t("Couldn't save your changes")); return }
    void save(draft.original ? entries.map(previous => previous.word === draft.original ? entry : previous) : [...entries, entry])
  }
  const addWord = <button ref={add} className="workspace-button" disabled={busy || (entries?.length ?? 0) >= MAX_TERMS} data-testid="dictionary-add" onClick={() => { setError(''); setDraft({ word: '', heardAs: '' }) }}>{t('Add word')}</button>
  return <div data-testid="dictionary">
    <p className="settings-description">{t('Words and spellings for new meeting transcripts and dictations.')}</p>
    {!entries ? <SettingsStatus>{error || t('Loading…')}{error && <button className="text-action" onClick={() => void load()}>{t('Try again')}</button>}</SettingsStatus> : <>
      {!entries.length && !draft && <div className="empty-state"><div className="empty-state-content">
        <p className="settings-description">{t('You can add words and the spellings Yogurt hears instead.')}</p>
        <SettingsActions className="justify-center">{addWord}</SettingsActions>
      </div></div>}
      <ul className="settings-group" aria-label={t('Dictionary')}>
        {entries.map(entry => <li key={entry.word} className="settings-row settings-row-inline" data-testid="dictionary-entry">
          <div className="settings-row-copy">
            <p className="settings-label truncate" title={entry.word}><bdi>{entry.word}</bdi></p>
            {entry.heardAs.length > 0 && <p className="settings-description">{t('Heard as')} <bdi>{entry.heardAs.join(', ')}</bdi></p>}
          </div>
          <div className="dictation-actions">
            <button className="ghost-btn" disabled={busy || !!draft} aria-label={t('Edit {name}', { name: entry.word })} onClick={() => { setError(''); setDraft({ original: entry.word, word: entry.word, heardAs: entry.heardAs.join('\n') }) }}><Pencil size={14} aria-hidden="true" /></button>
            <button className="ghost-btn" disabled={busy || !!draft} aria-label={t('Remove {name}', { name: entry.word })} onClick={() => void save(entries.filter(previous => previous.word !== entry.word))}><Trash2 size={14} aria-hidden="true" /></button>
          </div>
        </li>)}
      </ul>
      {draft && <form className="settings-group dictionary-form" data-testid="dictionary-form" onSubmit={event => { event.preventDefault(); if (!busy) submit() }}>
        <div className="settings-row">
          <label htmlFor={`${id}-word`} className="settings-label settings-row-copy">{t('Write as')}</label>
          <input ref={word} id={`${id}-word`} data-testid="dictionary-word" className="settings-name-field" dir="auto" autoComplete="off" spellCheck={false} maxLength={MAX_TERM} required disabled={busy} value={draft.word}
            aria-describedby={error ? `${id}-error` : undefined} aria-invalid={!!error} onChange={event => { setError(''); setDraft({ ...draft, word: event.target.value }) }} />
        </div>
        <div className="settings-row">
          <div className="settings-row-copy">
            <label htmlFor={`${id}-heard`} className="settings-label">{t('Heard as')}</label>
            <p id={`${id}-hint`} className="settings-description">{t('Optional, one spelling per line.')}</p>
          </div>
          <textarea id={`${id}-heard`} data-testid="dictionary-heard" className="settings-name-field" dir="auto" spellCheck={false} rows={3} disabled={busy} value={draft.heardAs}
            aria-describedby={`${id}-hint${error ? ` ${id}-error` : ''}`} aria-invalid={!!error} onChange={event => { setError(''); setDraft({ ...draft, heardAs: event.target.value }) }} />
        </div>
        <SettingsActions>
          <button type="submit" className="workspace-button primary" disabled={busy} data-testid="dictionary-save">{t('Save')}</button>
          <button type="button" className="ghost-btn" disabled={busy} onClick={close}>{t('Cancel')}</button>
        </SettingsActions>
      </form>}
      {error && <SettingsStatus role="alert" id={`${id}-error`} data-testid="dictionary-error">{error}</SettingsStatus>}
      {!draft && entries.length > 0 && <SettingsActions>{addWord}</SettingsActions>}
    </>}
  </div>
}
