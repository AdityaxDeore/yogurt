import { expect, it, vi } from 'vitest'
import { createElement, type ReactNode } from 'react'
import { renderToStaticMarkup } from 'react-dom/server'
import type { MeetingCard } from '../src/shared/types'
import { PastCard } from '../src/renderer/src/screens/Home'
import { timeOf } from '../src/shared/dates'
import { meetingStatus } from '../src/shared/meetingStatus'

vi.mock('../src/renderer/src/components/FolderPicker', () => ({
  FolderPicker: () => null,
  FolderChip: ({ rowFolders, children }: { rowFolders: MeetingCard['folders']; children: ReactNode }) => rowFolders?.length ? children : createElement('button', { 'data-testid': 'row-suggestion' }, 'Suggested folder'),
}))
const meeting: MeetingCard = { id: 'meeting', title: 'Planning', state: 'done', startedAt: 1, endedAt: 60001, attendees: [], folders: [], preview: '', eventId: null, app: null, language: null, titleSource: 'user' }
const render = (props: Partial<Parameters<typeof PastCard>[0]> = {}) => renderToStaticMarkup(createElement(PastCard, { c: meeting, me: '', onOpen() {}, ...props }))

it('shows an empty prepared note with Personal notes and no recording duration', () => {
  const html = render({ c: { ...meeting, state: 'prepared', endedAt: null } })
  expect(html).toContain('data-meeting-id="meeting"')
  expect(html).toContain('>Planning</strong>')
  expect(html).toContain('>Personal notes</span>')
  expect(html).not.toContain('past-note-duration')
})

it('places the suggestion beside the meeting button without nesting interactive controls', () => {
  const html = render()
  expect(html).toContain('data-testid="row-suggestion"')
  expect(html.indexOf('</button>')).toBeLessThan(html.indexOf('data-testid="row-suggestion"'))
  let depth = 0
  for (const [tag] of html.matchAll(/<\/?button\b[^>]*>/g)) {
    depth += tag.startsWith('</') ? -1 : 1
    expect(depth).toBeLessThanOrEqual(1)
  }
  expect(depth).toBe(0)
})

it('does not offer suggestions for filed meetings, trash, loading rows or lists without folder pills', () => {
  const folder = { id: 'folder', name: 'Planning', icon: 'folder' as const, color: 'violet' as const, count: 1 }
  for (const props of [{ c: { ...meeting, folders: [folder] } }, { fixed: true }, { loading: true }, { showFolders: false }]) {
    expect(render(props)).not.toContain('data-testid="row-suggestion"')
  }
  expect(render({ c: { ...meeting, folders: [folder] } })).toContain('data-testid="past-note-folder"')
})

it('keeps private note text out of loading placeholders and trash rows', () => {
  const c = { ...meeting, preview: 'Unpublished draft' }
  expect(render({ c, loading: true }).replace(/<[^>]+>/g, '')).not.toContain(c.preview)
  expect(render({ c, fixed: true }).replace(/<[^>]+>/g, '')).not.toContain(c.preview)
})

it('keeps people before every status in the accessible reading order, replacing the time', () => {
  const variants: Partial<MeetingCard>[] = [
    { state: 'recording' }, { state: 'recording', paused: true },
    ...(['preparing', 'queued', 'transcribing', 'waiting-model', 'waiting-recording', 'manual', 'stopped', 'error'] as const).map(transcriptionState => ({ transcriptionState })),
    ...(['transcribing', 'waiting', 'writing', 'failed'] as const).map(summaryStatus => ({ summaryStatus })),
  ]
  for (const attendees of [[], [{ name: 'Mina Park', email: null }]]) for (const variant of variants) {
    const c = { ...meeting, ...variant, attendees }
    const html = render({ c, showFolders: false })
    const label = renderToStaticMarkup(createElement('span', null, meetingStatus(c)!.label))
    const people = attendees.length ? 'Mina' : 'Personal notes'
    expect(html.indexOf('>Planning<')).toBeLessThan(html.indexOf(`>${people}`))
    expect(html.indexOf(`>${people}`)).toBeLessThan(html.indexOf(label.slice(6, -7)))
    expect(html).not.toContain('<time>')
    expect(html).not.toContain('past-note-duration')
    expect(html).toContain('meeting-meta row-swap-meta')
    if (meetingStatus(c)!.kind === 'needs-you') expect(html.match(/meeting-meta[\s\S]*$/)?.[0]).not.toContain('<svg')
  }
})

it.each([false, true])('keeps the start time and a preview without a duration (selected %s)', selected => {
  const c = { ...meeting, durationMs: 42 * 60_000, preview: 'Review the proposal.' }
  const html = render({ c, selected })
  expect(html).toContain(`<time>${timeOf(c.startedAt)}</time>`)
  expect(html.replace(/<[^>]+>/g, '')).toContain(c.preview)
  expect(html).not.toContain('42 min')
  expect(html).not.toContain('past-note-duration')
  expect(render({ c, fixed: true }).replace(/<[^>]+>/g, '')).not.toContain(c.preview)
  expect(render({ c: { ...c, state: 'recording' } }).replace(/<[^>]+>/g, '')).not.toContain(c.preview)
})

it('keeps the full preview text in reading order for short, long and mixed-script notes', () => {
  for (const preview of ['Send the final draft by Friday.', '共有の設定を確認しました。 Review the access list.', 'Review the details. '.repeat(10)]) {
    const html = render({ c: { ...meeting, preview } })
    expect(html.match(/<bdi>(.*?)<\/bdi>/)?.[1].replace(/<[^>]+>/g, '')).toBe(preview)
  }
})

it.each([1, 2, 5])('offers every folder by name and groups multiple links behind one reveal button (%i folders)', count => {
  const names = ['Studio', 'Launch', 'Research', 'Customer interviews and follow-ups', '1:1'].slice(0, count)
  const folders = names.map((name, i) => ({
    name, id: String(i), icon: 'star' as const, color: 'violet' as const,
  }))
  const html = render({ c: { ...meeting, folders }, openFolder() {} })
  const trigger = html.match(/<button\b[^>]*data-testid="folder-stack"[^>]*>/)?.[0]
  if (count === 1) {
    expect(trigger).toBeUndefined()
  } else {
    expect(trigger).toContain(`aria-label="${names.join(', ')}"`)
    expect(trigger).toContain('aria-expanded="false"')
    const panel = trigger?.match(/aria-controls="([^"]+)"/)?.[1]
    expect(panel).toBeTruthy()
    expect(html).toContain(`id="${panel}" popover="manual"`)
    expect(html).toContain(`<bdi>${count}</bdi>`)
  }
  const links = html.match(/<button\b[^>]*data-testid="past-note-folder"[^>]*>.*?<\/button>/g) ?? []
  expect(links.map(link => link.replace(/<[^>]*>/g, ''))).toEqual(names)
  for (const link of links) {
    expect(link).toContain('data-opens="true"')
    expect(link).toContain('class="meeting-folder-dot" aria-hidden="true"')
  }
  expect(html).not.toContain('data-folder-icon')
  expect(render({ c: { ...meeting, folders }, loading: true })).not.toContain('data-testid="folder-stack"')
})

it('keeps statuses out of loading placeholders', () => {
  expect(render({ loading: true, c: { ...meeting, transcriptionState: 'manual' } })).not.toContain('Not transcribed')
})
