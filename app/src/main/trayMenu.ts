import { language, t } from '../shared/i18n'
import { dayLabel } from '../shared/dates'
import { formatElapsed } from '../shared/wave'
import { matchesEvent } from '../shared/calendarIdentity'
import type { CalEvent, CalendarSource } from './calendar'
import type { MicsView } from '../shared/types'

export type TrayItem = { id: 'status' | 'warning' | 'open' | 'new' | 'stop' | 'pause' | 'ask' | 'day' | 'next' | 'detail' | 'record' | 'join' | 'join-only' | 'copy-link' | 'open-calendar' | 'calendars' | `calendar:${string}` | 'recent' | 'settings' | 'quit' | 'sep' | 'microphone' | `mic:${string}` | `note:${string}`; label: string; enabled: boolean; eventId?: string; accelerator?: string; submenu?: TrayItem[]; checked?: boolean; toolTip?: string }
export type TrayCalendar = CalendarSource & { enabled: boolean }
type Recent = { id: string; title: string; startedAt: number }

/** Include the full seventh local date so next week's meeting can be seen all day. */
export function trayWindowEnd(now: number): number {
  const end = new Date(now)
  end.setDate(end.getDate() + 8)
  end.setHours(0, 0, 0, 0)
  return end.getTime()
}

export function nextTrayEvent(events: CalEvent[], now = Date.now(), recording?: { eventId: string | null } | null): CalEvent | undefined {
  const end = trayWindowEnd(now)
  const guests = (event: CalEvent) => !event.solo && event.attendees.some(person => !event.ownEmail || person.email?.toLowerCase() !== event.ownEmail.toLowerCase())
  return events.filter(e => !e.allDay && !e.declined && e.end > now && e.start < end)
    .sort((a, b) => (a.start > now || b.start > now ? a.start - b.start : Number(!!b.url?.trim()) - Number(!!a.url?.trim()))
        || Number(matchesEvent(b, recording?.eventId ?? null)) - Number(matchesEvent(a, recording?.eventId ?? null))
        || Number(guests(b)) - Number(guests(a))
        || b.start - a.start || (a.end - a.start) - (b.end - b.start) || a.id.localeCompare(b.id))[0]
}

const MINUTE = 60_000
const TITLE_LIMIT = 22
const graphemes = new Intl.Segmenter()

function shortMeetingTitle(raw: string): string {
  return shortLabel(raw, TITLE_LIMIT) || t('Meeting')
}

function shortLabel(raw: string, limit = 60): string {
  const title = raw.replace(/[\s\p{Cc}]+/gu, ' ').trim()
  let length = 0
  for (const { index, segment } of graphemes.segment(title)) {
    if (++length === limit && index + segment.length < title.length) return title.slice(0, index).trimEnd() + '…'
  }
  return title
}

/** The system's locale can end in keywords, which Intl rejects as a language tag: a Mac with a Region different from its
 * language reports en-US@rg=eszzzz. Keep the language, and take the region the keyword names (Spain here) for the clock and dates. */
function intlLocale(id: string): string {
  const [tag, keywords = ''] = id.split('@')
  const region = /(?:^|;)rg=([a-z]{2})zzzz(?:;|$)/i.exec(keywords)?.[1]
  return region ? new Intl.Locale(tag, { region: region.toUpperCase() }).toString() : tag
}

export function formatTrayTime(start: number, dated: boolean, locale: string = language(), hour12?: boolean): string {
  const date = new Date(start), tag = intlLocale(locale)
  const time = date.toLocaleTimeString(tag, { hour: 'numeric', minute: '2-digit', hour12 })
  return dated ? `${date.toLocaleDateString(tag, { month: 'short', day: 'numeric' })} ${time}` : time
}

export function trayTitle(active: { eventId?: string | null; paused: boolean } | null, next?: CalEvent, now = Date.now(), clock = formatTrayTime, named = true): string {
  if (active?.paused) return t('Paused')
  if (active && (!next || next.start > now)) return ''
  if (!next || next.allDay || next.end <= now) return ''
  const title = shortMeetingTitle(next.title)
  if (next.start <= now) return timeLeft(title, next.end, now, named)
  return startsIn(title, next.start, now, clock, named)
}

function countdown(start: number, now: number, compact = false): string {
  const minutes = Math.ceil((start - now) / MINUTE), hours = Math.floor(minutes / 60)
  const unit = (value: number, name: string) => new Intl.NumberFormat(language(), { style: 'unit', unit: name, unitDisplay: 'narrow' })
    .formatToParts(value).map(part => part.type === 'unit' && !compact ? ` ${part.value}` : part.value).join('').replace(/\s+/g, ' ').trim()
  return [hours ? unit(hours, 'hour') : '', minutes % 60 ? unit(minutes % 60, 'minute') : ''].filter(Boolean).join(' ')
}

function timeLeft(title: string, end: number, now: number, named = true): string {
  const time = countdown(end, now, true)
  return named ? t('{title} · {time} left', { title, time }) : t('{time} left', { time })
}

function startsIn(title: string, start: number, now: number, clock: typeof formatTrayTime, named = true): string {
  if (start - now > 24 * 60 * MINUTE) return named ? `${title} · ${clock(start, true)}` : clock(start, true)
  const time = countdown(start, now)
  return named ? t('{title} · in {time}', { title, time }) : t('in {time}', { time })
}

export function calendarEventUrl(event: CalEvent, os: string): string | undefined {
  if (os !== 'darwin' || !event.calendarItemId) return
  // Calendar uses its reference-date seconds to distinguish recurring occurrences.
  return `ical://ekevent/${event.start / 1000 - 978307200}/${encodeURIComponent(event.calendarItemId)}?method=show&options=more`
}

function eventDetails(event: CalEvent, recording: boolean, now: number, os: string, clock: typeof formatTrayTime): TrayItem[] {
  const detail = (raw: string, full = raw): TrayItem => {
    const label = shortLabel(raw)
    return { id: 'detail', label, toolTip: label !== shortLabel(full, Infinity) ? full : undefined, enabled: false }
  }
  const notes = event.notes?.replace(/-::~[~:-]+[\s\S]*?(?:-::~[~:-]+|$)/g, '\n').trim()
  const reply = { accepted: t('Accepted'), declined: t('Declined'), tentative: t('Tentative'), pending: t('No reply'), delegated: t('Delegated') }
  const action = (id: TrayItem['id'], label: string, enabled = true): TrayItem => ({ id, label, enabled, eventId: event.id })
  const canRecord = !recording && !event.allDay && event.end > now
  const time = event.allDay ? t('All day · {titles}', { titles: new Date(event.start).toDateString() === new Date(event.end - 1).toDateString()
    ? dayLabel(event.start) : `${dayLabel(event.start)} – ${dayLabel(event.end - 1)}` })
    : `${clock(event.start, true)} – ${clock(event.end, new Date(event.start).toDateString() !== new Date(event.end).toDateString())}`
  return [
    detail(event.title || t('Meeting')), detail(time),
    ...event.attendees.map(person => {
      const status = person.reply ? ` · ${reply[person.reply]}` : ''
      return detail(`${shortLabel(person.name, 40)}${status}`, `${person.name}${status}`)
    }),
    ...(event.location?.trim() ? [detail(event.location)] : []),
    ...(notes ? [detail(notes)] : []),
    { id: 'sep', label: '', enabled: true },
    ...(event.url?.trim() ? [action('join', t('Join and record'), canRecord), action('join-only', t('Join without recording'))] : []),
    action('record', t('Record'), canRecord),
    ...(event.url?.trim() ? [action('copy-link', t('Copy link'))] : []),
    action('open-calendar', t('Open in Calendar'), !!calendarEventUrl(event, os)),
  ]
}

/** Keep native and hidden-test menus identical; only the native icon is optional. */
export function trayItems(active: { id?: string; eventId?: string | null; title: string; elapsedMs: number; paused?: boolean; fallingBehind?: boolean } | null, events: CalEvent[] | undefined = undefined, recent: Recent[] = [], now = Date.now(), os = 'darwin', clock = formatTrayTime, mics?: MicsView, calendars?: TrayCalendar[]): TrayItem[] {
  const sep: TrayItem = { id: 'sep', label: '', enabled: true }
  const open: TrayItem = { id: 'open', label: t('Open Yogurt'), enabled: true }
  const ask: TrayItem = { id: 'ask', label: t('Ask Yogurt'), enabled: true }
  const settings: TrayItem = { id: 'settings', label: t('Settings…'), accelerator: os === 'darwin' ? 'Command+,' : 'Ctrl+,', enabled: true }
  const quit: TrayItem = { id: 'quit', label: t('Quit Yogurt'), enabled: true }
  const microphone: TrayItem = { id: 'microphone', label: t('Microphone'), enabled: true, submenu: [
    { id: 'mic:', label: mics?.defaultName ? `${t('Auto')} · ${mics.defaultName}` : t('Auto'),
      checked: !mics?.choice, enabled: !!mics },
    ...(mics?.devices.map(device => ({ id: `mic:${device.id}` as const, label: device.name, checked: mics.choice === device.id, enabled: true })) ?? []),
  ] }
  const history: TrayItem = { id: 'recent', label: t('Recent'), enabled: recent.length > 0, submenu: [...recent].sort((a, b) => b.startedAt - a.startedAt).slice(0, 5)
    .map(m => ({ id: `note:${m.id}`, label: `${m.title || t('Untitled meeting')} · ${dayLabel(m.startedAt)}`, enabled: true })) }
  const meeting: TrayItem[] = []
  const from = new Date(now); from.setHours(0, 0, 0, 0)
  const to = new Date(from); to.setDate(to.getDate() + 1)
  const end = trayWindowEnd(now)
  const available = (events ?? []).filter(event => !event.declined && event.end > now && event.start < end)
    .sort((a, b) => a.start - b.start || a.end - b.end || a.id.localeCompare(b.id))
  if (available[0]?.start >= to.getTime()) {
    from.setTime(available[0].start); from.setHours(0, 0, 0, 0)
    to.setTime(from.getTime()); to.setDate(to.getDate() + 1)
  }
  const shown = available.filter(event => event.start < to.getTime() && event.end > from.getTime())
  const titleOf = (event: CalEvent) => event.title.replace(/[\s\p{Cc}]+/gu, ' ').trim() || t('Meeting')
  const allDay = shown.filter(event => event.allDay)
  const timed = shown.filter(event => !event.allDay)
  if (events) {
    const day = from.toDateString() === new Date(now).toDateString() ? t('Today')
      : from.toLocaleDateString(language(), { weekday: 'short', month: 'short', day: 'numeric' })
    meeting.push({ id: 'day', label: day, enabled: false })
    for (const event of [...timed, ...allDay]) {
      const live = event.start <= now && event.end > now
      const title = shortLabel(titleOf(event), 40)
      const label = event.allDay ? t('All day · {titles}', { titles: title })
        : `${clock(event.start, false)} · ${live ? timeLeft(title, event.end, now) : title}`
      meeting.push({ id: 'next', label, eventId: event.id, enabled: true,
        submenu: eventDetails(event, !!active, now, os, clock) })
    }
    if (!timed.length && !allDay.length) meeting.push({ id: 'day', label: t('No events'), enabled: false })
    meeting.push(sep)
  }
  const recording: TrayItem[] = active ? [
    { id: 'status', label: t('{title} · {time}', { title: active.paused ? t('Paused · {title}', { title: active.title }) : t('Recording · {title}', { title: active.title }), time: formatElapsed(active.elapsedMs) }), enabled: false },
    ...(active.fallingBehind ? [{ id: 'warning' as const, label: t('Yogurt is falling behind. Some lines may be missing.'), enabled: false }] : []),
    { id: 'pause', label: active.paused ? t('Resume recording') : t('Pause recording'), enabled: true },
    { id: 'stop', label: t('Stop recording'), enabled: true },
    sep,
  ] : []
  const selection: TrayItem[] = calendars?.length ? [{ id: 'calendars', label: t('Calendars'), enabled: true,
    submenu: calendars.map(calendar => ({ id: `calendar:${calendar.id}`, label: shortLabel(`${calendar.name}${calendar.source ? ` · ${calendar.source}` : ''}`),
      enabled: true, checked: calendar.enabled, toolTip: `${calendar.name} · ${calendar.source}` })) }] : []
  return [...recording, ...meeting, ...(!active ? [{ id: 'new' as const, label: t('New recording'), enabled: true }] : []),
    ask, history, microphone, ...selection, sep, open, settings, sep, quit]
}

/** macOS keeps elapsed recording time in the tooltip; the title shows the current calendar event's time left or Paused. */
export function trayLook(os: string, active: { paused: boolean; eventId?: string | null } | null, elapsedMs: number, next?: CalEvent, now = Date.now(), clock = formatTrayTime, named = true): { icon: 'tray' | 'tray-titled' | 'tray-color' | 'tray-recording'; template: boolean; title: string | null; tooltip: string } {
  const tooltip = active?.paused ? t('Recording paused') : active ? t('Yogurt is recording') : 'Yogurt'
  const title = trayTitle(active, next, now, clock, named)
  if (os === 'darwin') {
    // The titled template adds 1 pt between the mark and the native title.
    return { icon: title ? 'tray-titled' : 'tray', template: true, title, tooltip: active ? t('{title} · {time}', { title: tooltip, time: formatElapsed(elapsedMs) }) : tooltip }
  }
  const recording = active && !active.paused
  // Linux: a tooltip that changes every second makes Electron send the whole menu again each time, and GNOME redraws an
  // open menu, so it blinked once a second while recording (#265). The recording icon already says it's recording.
  if (recording && os === 'linux') return { icon: 'tray-recording', template: false, title: null, tooltip }
  return { icon: recording ? 'tray-recording' : 'tray-color', template: false, title: null, tooltip: recording ? `● ${formatElapsed(elapsedMs)}` : title || tooltip }
}

/** dbus-send's answer to NameHasOwner org.kde.StatusNotifierWatcher: is there a tray to show an icon in? */
export const hasTrayHost = (stdout: string): boolean => /\bboolean true\b/.test(stdout)
