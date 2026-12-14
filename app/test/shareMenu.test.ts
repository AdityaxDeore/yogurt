import { afterEach, beforeEach, expect, it, vi } from 'vitest'
import { isValidElement, type ReactElement, type ReactNode } from 'react'
import { Menu } from '@base-ui/react/menu'
import { ShareMenu } from '../src/renderer/src/components/ShareMenu'
import { Check, CircleAlert, Copy } from '../src/renderer/src/components/Icons'
import { retryToast, toasts } from '../src/renderer/src/components/TrashToast'
import { flushOpenNotes } from '../src/renderer/src/noteAutosave'
import { LOCALES, setLanguage } from '../src/shared/i18n'
import type { SharedLink } from '../src/shared/sharing'

const hooks = vi.hoisted(() => ({ values: [] as unknown[], refs: [] as { current: unknown }[], state: 0, ref: 0, effect: 0,
  effects: [] as { deps?: unknown[]; run: () => void | (() => void); cleanup?: () => void; pending: boolean }[] }))
vi.mock('react', async original => ({ ...await original<typeof import('react')>(),
  useState: (initial: unknown) => {
    const i = hooks.state++
    if (!(i in hooks.values)) hooks.values[i] = typeof initial === 'function' ? initial() : initial
    return [hooks.values[i], (next: unknown) => { hooks.values[i] = typeof next === 'function' ? next(hooks.values[i]) : next }]
  },
  useRef: (initial: unknown) => hooks.refs[hooks.ref++] ?? (hooks.refs[hooks.ref - 1] = { current: initial }),
  useCallback: (fn: unknown) => fn,
  useEffect: (run: () => void | (() => void), deps?: unknown[]) => {
    const i = hooks.effect++, prev = hooks.effects[i]
    hooks.effects[i] = { run, deps, cleanup: prev?.cleanup, pending: !prev || !deps || deps.some((dep, n) => dep !== prev.deps?.[n]) }
  },
}))
vi.mock('../src/renderer/src/components/TrashToast', () => ({ toasts: { add: vi.fn(), close: vi.fn() }, retryToast: vi.fn() }))
vi.mock('../src/renderer/src/noteAutosave', () => ({ flushOpenNotes: vi.fn() }))
vi.mock('react-dom', async original => ({ ...await original<typeof import('react-dom')>(), createPortal: (children: ReactNode) => children }))

const live: SharedLink = { id: 'link', meetingId: 'note', title: 'Planning', startedAt: 1, createdAt: 2, expiresAt: 2000, transcript: false, status: 'live', meetingDeleted: false }
const list = vi.fn(), copyLink = vi.fn(), copy = vi.fn(), save = vi.fn(), beforeUse = vi.fn()
let props: Parameters<typeof ShareMenu>[0], changed: () => void
let tree: ReactNode
function draw() {
  hooks.state = 0; hooks.ref = 0; hooks.effect = 0
  tree = ShareMenu(props)
  for (const effect of hooks.effects) if (effect.pending) {
    effect.cleanup?.(); effect.cleanup = effect.run() || undefined; effect.pending = false
  }
  return tree
}
const settle = async () => { for (let i = 0; i < 4; i++) await Promise.resolve(); draw() }
type Element = ReactElement<Record<string, any>>
const elements = (node: ReactNode): Element[] => Array.isArray(node) ? node.flatMap(elements) : isValidElement<Record<string, any>>(node) ? [node, ...elements(node.props.children)] : []
const find = (id: string) => elements(tree).find(el => el.props['data-testid'] === id)!
const root = () => elements(tree).find(el => el.type === Menu.Root)!.props
const rows = () => elements(find('share-menu')).filter(el => el.type === Menu.Item)
const open = async () => { draw(); await settle(); if (!root().open) root().onOpenChange(true); draw(); await settle() }
const choose = async (id: string) => { find(id).props.onClick(); root().onOpenChange(false); draw(); root().onOpenChangeComplete(false); await settle() }
beforeEach(() => {
  vi.useFakeTimers(); vi.setSystemTime(1000); vi.clearAllMocks()
  hooks.values = []; hooks.refs = []; hooks.effects = []
  props = { id: 'note', shown: 'enhanced', status: 'done', hasEnhanced: true, hasNotes: true, hasTranscript: true, trashed: false, beforeUse }
  list.mockResolvedValue([]); beforeUse.mockResolvedValue(true); copy.mockResolvedValue('copied'); save.mockResolvedValue('saved')
  vi.mocked(flushOpenNotes).mockResolvedValue(true)
  copyLink.mockResolvedValue({ meetingId: 'note', share: live, copied: true })
  vi.stubGlobal('window', { addEventListener: vi.fn(), removeEventListener: vi.fn(), yogurt: { platform: 'darwin', notes: { get: vi.fn(async () => ({ status: 'done', enhanced: 'Saved summary' })) }, share: { list, copyLink, copy, save, onChange: (fn: () => void) => { changed = fn; return vi.fn() } } } })
  vi.stubGlobal('document', { addEventListener: vi.fn(), removeEventListener: vi.fn(), activeElement: null })
})
afterEach(() => { hooks.effects.forEach(effect => effect.cleanup?.()); setLanguage('en'); vi.useRealTimers(); vi.unstubAllGlobals() })

it.each([false, true])('puts link, copy and export in one Share menu (live link=%s)', async linked => {
  list.mockResolvedValue(linked ? [live] : [])
  await open()
  expect(find('share-export-menu')).toBeUndefined()
  expect(find('share-button').props).toMatchObject({ 'aria-haspopup': 'menu', 'aria-expanded': true })
  expect(rows().map(row => row.props['data-testid'])).toEqual([
    ...(linked ? ['share-copy-link', 'share-link-settings'] : ['share-create-link']),
    'share-copy-summary', 'share-copy-notes', 'share-copy-transcript', 'share-export',
  ])
  expect(copyLink).not.toHaveBeenCalled()
  expect(beforeUse).not.toHaveBeenCalled()
})

it.each([false, true])('opens the existing dialog only after saving succeeds (%s)', async saved => {
  beforeUse.mockResolvedValue(saved)
  await open()
  await choose('share-create-link')
  expect(beforeUse).toHaveBeenCalledOnce()
  expect(elements(tree).some(el => typeof el.type === 'function' && el.type.name === 'ShareDialog')).toBe(saved)
  if (!saved) expect(find('share-said').props['data-tone']).toBe('error')
})

it('copies the existing link with Copied feedback and opens settings through the same save guard', async () => {
  list.mockResolvedValue([live]); await open()
  await choose('share-copy-link')
  expect(copyLink).toHaveBeenCalledExactlyOnceWith('note')
  expect(beforeUse).not.toHaveBeenCalled()
  expect(find('share-said').props['data-tone']).toBe('copied')
  expect(find('share-success')).toBeDefined()
  await open(); await choose('share-link-settings')
  expect(beforeUse).toHaveBeenCalledOnce()
  expect(elements(tree).some(el => typeof el.type === 'function' && el.type.name === 'ShareDialog')).toBe(true)
})

it('reports a failed copy without claiming the link was copied', async () => {
  list.mockResolvedValue([live]); copyLink.mockRejectedValueOnce(new Error('clipboard'))
  await open(); await choose('share-copy-link')
  expect(find('share-said').props['data-tone']).toBe('error')
  expect(find('share-success')).toBeUndefined()
})

it('updates from share changes, ignores an older response, and switches back at expiry', async () => {
  await open()
  let reply!: (value: SharedLink[]) => void
  list.mockImplementationOnce(() => new Promise(resolve => { reply = resolve }))
  changed()
  list.mockResolvedValue([live]); changed(); await settle()
  reply([]); await settle()
  expect(find('share-copy-link')).toBeDefined()
  await vi.advanceTimersByTimeAsync(1000); draw()
  expect(find('share-copy-link')).toBeUndefined()
  expect(find('share-create-link').props.disabled).toBe(false)
})

it('ignores a previous note response and allows the existing dialog to handle a metadata read failure', async () => {
  let reply!: (value: SharedLink[]) => void
  list.mockImplementationOnce(() => new Promise(resolve => { reply = resolve }))
  draw(); props = { ...props, id: 'second' }; list.mockRejectedValue(new Error('read')); draw(); await settle()
  reply([live]); await settle(); await open()
  expect(find('share-copy-link')).toBeUndefined()
  expect(find('share-create-link').props.disabled).toBe(false)
  await choose('share-create-link')
  const dialog = elements(tree).find(el => typeof el.type === 'function' && el.type.name === 'ShareDialog')!
  expect(dialog.props.id).toBe('second')
})

it.each(['waiting', 'writing'] as const)('keeps Create link available while summary copy/export wait during %s', async status => {
  props = { ...props, status }; await open()
  expect(find('share-create-link').props).toMatchObject({ disabled: false, 'aria-description': undefined })
  expect(JSON.stringify(find('share-create-link').props.children)).not.toContain('Summarizing…')
  for (const id of ['share-copy-summary', 'share-export']) {
    expect(find(id).props).toMatchObject({ disabled: true, 'aria-description': 'Summarizing…' })
  }
  expect(find('share-copy-notes').props.disabled).toBe(false)
  expect(find('share-copy-transcript').props.disabled).toBe(false)
  expect(copy).not.toHaveBeenCalled(); expect(save).not.toHaveBeenCalled()
  props = { ...props, shown: 'mine' }; draw()
  expect(find('share-export').props.disabled).toBe(true)
  await choose('share-create-link')
  expect(beforeUse).toHaveBeenCalledOnce()
  expect(elements(tree).some(el => typeof el.type === 'function' && el.type.name === 'ShareDialog')).toBe(true)
})

it('disables empty copy choices and leaves existing link settings usable for an unavailable note', async () => {
  props = { ...props, hasEnhanced: false, hasNotes: false, hasTranscript: false, trashed: true }; await open()
  for (const id of ['share-copy-summary', 'share-copy-notes', 'share-copy-transcript']) {
    expect(find(id).props.disabled).toBe(true)
    expect(find(id).props['aria-description']).toBeUndefined()
    expect(elements(find(id)).some(el => el.type === 'small')).toBe(false)
  }
  expect(find('share-create-link').props.disabled).toBe(true)
  list.mockResolvedValue([{ ...live, problem: 'storage' }]); changed(); await settle()
  expect(find('share-copy-link').props).toMatchObject({ disabled: true, 'aria-description': 'Unavailable' })
  expect(find('share-link-settings').props.disabled).toBeUndefined()
})

it('preserves copy targets, the save guard, transcript copying and the copy shortcut', async () => {
  await open(); await choose('share-copy-summary')
  expect(copy).toHaveBeenLastCalledWith('note', 'notes', 'enhanced')
  await open(); await choose('share-copy-notes')
  expect(copy).toHaveBeenLastCalledWith('note', 'notes', 'mine')
  beforeUse.mockClear()
  await open(); await choose('share-copy-transcript')
  expect(copy).toHaveBeenLastCalledWith('note', 'transcript', 'enhanced')
  expect(beforeUse).not.toHaveBeenCalled()
  const key = vi.mocked(window.addEventListener).mock.calls.filter(([name]) => name === 'keydown').at(-1)![1] as (e: unknown) => void
  key({ key: 'C', shiftKey: true, metaKey: true, ctrlKey: false, altKey: false, repeat: false, preventDefault() {} }); await settle()
  expect(copy).toHaveBeenLastCalledWith('note', 'notes', 'enhanced')
  expect(beforeUse).toHaveBeenCalledOnce()
})

it.each(['enhanced', 'mine'] as const)('confirms a %s copy on its button, announces it once, then restores the label', async shown => {
  props = { ...props, shown, copySlot: {} as HTMLElement }
  draw(); await settle()
  const label = find('note-copy').props['aria-label']
  find('note-copy').props.onClick(); await settle()
  expect(copy).toHaveBeenCalledExactlyOnceWith('note', 'notes', shown)
  expect(find('note-copy').props['aria-label']).toBe('Copied')
  expect(find('note-copy').props.children[0].type).toBe(Check)
  expect(find('note-copy').props.children[1].props).toMatchObject({ text: 'Copied', widest: label })
  expect(find('share-said').props.children).toBeFalsy()
  expect(find('share-button').props['data-state']).toBe('idle')
  expect(elements(tree).filter(el => el.props.role === 'status').map(el => el.props.children)).toEqual(['Copied'])
  vi.runOnlyPendingTimers(); draw()
  expect(find('note-copy').props['aria-label']).toBe(label)
  expect(find('note-copy').props.children[0].type).toBe(Copy)
  expect(find('note-copy').props.children[1].props.text).toBe(label)
})

it.each([
  ['failed', "Couldn't copy. Try again."], ['nothing', 'Nothing to copy yet'], ['rejected', "Couldn't copy. Try again."],
  ['unsaved', "Couldn't save your latest changes. Try again before copying."], ['save rejected', "Couldn't save your latest changes. Try again before copying."],
])('keeps the %s copy outcome on the button with an error tone', async (result, text) => {
  props = { ...props, copySlot: {} as HTMLElement }
  if (result === 'unsaved') beforeUse.mockResolvedValue(false)
  else if (result === 'save rejected') beforeUse.mockRejectedValue(new Error('save'))
  else if (result === 'rejected') copy.mockRejectedValue(new Error('clipboard'))
  else copy.mockResolvedValue(result)
  draw(); await settle(); find('note-copy').props.onClick(); await settle()
  expect(find('note-copy').props).toMatchObject({ 'aria-label': text, 'data-tone': 'error' })
  expect(find('note-copy').props.children[0].type).toBe(CircleAlert)
  expect(find('share-said').props.children).toBeFalsy()
  expect(elements(tree).filter(el => el.props.role === 'status').map(el => el.props.children)).toEqual([text])
  if (result === 'unsaved' || result === 'save rejected') expect(copy).not.toHaveBeenCalled()
})

it('names the personal-notes fallback on the copy button', async () => {
  props = { ...props, status: 'empty', copySlot: {} as HTMLElement }
  draw(); await settle(); find('note-copy').props.onClick(); await settle()
  expect(copy).toHaveBeenCalledExactlyOnceWith('note', 'notes', 'mine')
  expect(find('note-copy').props['aria-label']).toBe('Copied your notes')
  expect(find('note-copy').props.children[0].type).toBe(Check)
  expect(find('share-said').props.children).toBeFalsy()
})

it.each(['visible', 'offscreen', 'absent'])('puts shortcut feedback at the copy button only when it is %s', async location => {
  props = { ...props, copySlot: location === 'absent' ? null : {} as HTMLElement }
  Object.assign(window, { innerWidth: 1100, innerHeight: 900 })
  draw(); await settle()
  if (location !== 'absent') find('note-copy').props.ref.current = { getBoundingClientRect: () => ({ width: 120, height: 28, left: 300, right: 420, top: location === 'visible' ? 120 : 1000, bottom: location === 'visible' ? 148 : 1028 }) }
  const key = vi.mocked(window.addEventListener).mock.calls.filter(([name]) => name === 'keydown').at(-1)![1] as (e: unknown) => void
  key({ key: 'C', shiftKey: true, metaKey: true, ctrlKey: false, altKey: false, repeat: false, preventDefault() {} }); await settle()
  expect(copy).toHaveBeenCalledExactlyOnceWith('note', 'notes', 'enhanced')
  if (location === 'visible') {
    expect(find('note-copy').props['aria-label']).toBe('Copied')
    expect(find('share-said').props.children).toBeFalsy()
  } else expect(find('share-success')).toBeDefined()
  expect(elements(tree).filter(el => el.props.role === 'status').map(el => el.props.children)).toEqual(['Copied'])
})

it.each(['share-copy-summary', 'share-copy-link'])('keeps %s menu feedback under Share even with a visible copy button', async action => {
  props = { ...props, copySlot: {} as HTMLElement }; list.mockResolvedValue([live])
  await open(); await choose(action)
  expect(find('share-said').props['data-tone']).toBe('copied')
  expect(find('share-success')).toBeDefined()
  expect(find('note-copy').props['aria-label']).toBe('Copy summary')
  expect(find('share-said').props['aria-hidden']).toBe('true')
  expect(elements(tree).filter(el => el.props.role === 'status').map(el => el.props.children)).toEqual(['Copied'])
})

it('uses Base UI focus and delays the dialog until the menu releases focus', async () => {
  await open()
  const focus = vi.fn()
  find('share-button').props.ref.current = { focus }
  expect(find('share-button').type).toBe(Menu.Trigger)
  expect(find('share-menu').type).toBe(Menu.Popup)
  expect(root().modal).toBe(false)
  find('share-create-link').props.onClick(); draw()
  expect(root().open).toBe(false)
  expect(find('share-menu').props.finalFocus).toBe(false)
  root().onOpenChangeComplete(true)
  expect(beforeUse).not.toHaveBeenCalled()
  root().onOpenChangeComplete(false); root().onOpenChangeComplete(false); await settle()
  expect(focus).toHaveBeenCalledExactlyOnceWith({ preventScroll: true })
  expect(beforeUse).toHaveBeenCalledOnce()
  expect(elements(tree).some(el => typeof el.type === 'function' && el.type.name === 'ShareDialog')).toBe(true)
})

it.each([false, true])('suppresses hover until the shared entry motion settles or the pointer moves (%s)', async moved => {
  await open()
  expect(root().highlightItemOnHover).toBe(false)
  expect(find('share-menu').props['data-suppress-hover']).toBe(true)
  find('share-menu').props.onPointerMove({ movementX: 0, movementY: 0 }); draw()
  expect(root().highlightItemOnHover).toBe(false)
  if (moved) find('share-menu').props.onPointerMove({ movementX: 1, movementY: 0 })
  else root().onOpenChangeComplete(true)
  draw()
  expect(root().highlightItemOnHover).toBe(true)
  expect(find('share-menu').props['data-suppress-hover']).toBeUndefined()
})

it.each(['darwin', 'win32', 'linux'])('shows only the existing copy shortcut on its actual target on %s', async os => {
  Object.assign(window.yogurt, { os }); await open()
  const hinted = () => rows().filter(row => elements(row).some(el => el.type === 'kbd')).map(row => row.props['data-testid'])
  expect(hinted()).toEqual(['share-copy-summary'])
  const hint = () => elements(tree).find(el => el.type === 'kbd')!.props.children
  expect(hint()).toBe(os === 'darwin' ? '⌘⇧C' : 'Ctrl+Shift+C')
  props = { ...props, shown: 'mine' }; draw()
  expect(hinted()).toEqual(['share-copy-notes'])
  props = { ...props, shown: 'enhanced', status: 'failed', hasEnhanced: false }; draw()
  expect(hinted()).toEqual(['share-copy-notes'])
})

it('translates both new link actions in every locale', async () => {
  for (const locale of LOCALES) {
    setLanguage(locale.id); await open()
    const text = JSON.stringify(find('share-create-link').props.children)
    expect(text).not.toContain('undefined')
    if (locale.id !== 'en') expect(text).not.toContain('Create link…')
    list.mockResolvedValue([live]); changed(); await settle()
    if (locale.id !== 'en') expect(find('share-link-settings').props.label).not.toBe('Link settings…')
    list.mockResolvedValue([]); changed(); await settle()
  }
})


it('keeps Download a copy on one line and exposes the writing reason separately', async () => {
  await open()
  expect(find('share-export').props).toMatchObject({ label: 'Download a copy…', 'aria-description': undefined, disabled: false })
  expect(JSON.stringify(find('share-export').props.children)).not.toContain('Summary, notes and transcript')
  props = { ...props, status: 'writing' }; draw()
  expect(find('share-export').props).toMatchObject({ label: 'Download a copy…', 'aria-description': 'Summarizing…', disabled: true })
  expect(JSON.stringify(find('share-export').props.children)).not.toContain('Summary, notes and transcript')
})

it('leaves one failed note save to its inline message instead of adding an export toast', async () => {
  beforeUse.mockResolvedValue(false)
  await open()
  find('share-button').props.ref.current = { isConnected: true }
  await choose('share-export')
  expect(beforeUse).toHaveBeenCalledOnce()
  expect(save).not.toHaveBeenCalled()
  expect(retryToast).not.toHaveBeenCalled()
  expect(toasts.add).not.toHaveBeenCalled()
  expect(toasts.close).toHaveBeenCalledWith('share-export-error-note')
  expect(find('share-said').props.children).toBeUndefined()
})

it('keeps the fallback toast when the person leaves the note before its save fails', async () => {
  let finish!: (saved: boolean) => void
  beforeUse.mockImplementationOnce(() => new Promise(resolve => { finish = resolve }))
  await open()
  const button = find('share-button').props.ref
  button.current = { isConnected: true }
  await choose('share-export')
  button.current = null
  finish(false); await settle()
  expect(save).not.toHaveBeenCalled()
  expect(retryToast).toHaveBeenCalledExactlyOnceWith('share-export-error-note', "Couldn't save your latest changes.", 'share-export-retry', expect.any(Function), 'share-export-error')
})

it.each(['failed', 'rejected'] as const)('keeps a %s file export retryable', async result => {
  if (result === 'failed') save.mockResolvedValueOnce('failed')
  else save.mockRejectedValueOnce(new Error('write failed'))
  await open()
  find('share-button').props.ref.current = { isConnected: true }
  await choose('share-export')
  expect(retryToast).toHaveBeenCalledExactlyOnceWith('share-export-error-note', "Couldn't save the file", 'share-export-retry', expect.any(Function), 'share-export-error')
  await vi.mocked(retryToast).mock.calls[0][3](); await settle()
  expect(flushOpenNotes).toHaveBeenCalledOnce()
  expect(save).toHaveBeenCalledTimes(2)
  expect(find('share-said').props['data-tone']).toBe('saved')
})

it('keeps the retry fallback for another editor whose save error is not on this note', async () => {
  save.mockResolvedValueOnce('failed')
  await open()
  find('share-button').props.ref.current = { isConnected: true }
  await choose('share-export')
  vi.mocked(flushOpenNotes).mockResolvedValueOnce(false)
  await vi.mocked(retryToast).mock.calls[0][3](); await settle()
  expect(beforeUse).toHaveBeenCalledTimes(2)
  expect(save).toHaveBeenCalledOnce()
  expect(retryToast).toHaveBeenLastCalledWith('share-export-error-note', "Couldn't save your latest changes.", 'share-export-retry', expect.any(Function), 'share-export-error')
})

it('retains the export fallback if the save guard unexpectedly rejects', async () => {
  beforeUse.mockRejectedValueOnce(new Error('save guard failed'))
  await open()
  find('share-button').props.ref.current = { isConnected: true }
  await choose('share-export')
  expect(save).not.toHaveBeenCalled()
  expect(retryToast).toHaveBeenCalledExactlyOnceWith('share-export-error-note', "Couldn't save the file", 'share-export-retry', expect.any(Function), 'share-export-error')
})
