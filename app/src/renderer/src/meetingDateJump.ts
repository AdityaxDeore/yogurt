import { useLayoutEffect, useRef } from 'react'
import { daysAgo, meetingListTime, type MeetingTime } from '../../shared/dates'
import type { MeetingCursor } from '../../shared/types'
import { glide, motion, scrollBehavior } from './motion'

type Destination = { kind: 'top' | 'page' | 'empty' } | { kind: 'day' | 'bottom'; key: string }
type ListedMeeting = MeetingTime & { id?: string }

export function resolveMeetingDate(at: number, cards: ListedMeeting[], more: boolean, now = Date.now(), id?: string): Destination {
  if (id) {
    // A page can end in the middle of a day, even between meetings with identical times.
    const meeting = cards.find(card => card.id === id)
    if (meeting) return { kind: 'day', key: new Date(meetingListTime(meeting)).toDateString() }
    const last = cards.at(-1)
    if (more && (!last || meetingListTime(last) >= at)) return { kind: 'page' }
    // The meeting disappeared during the jump. Fall back to its date.
  }
  const start = new Date(at).setHours(0, 0, 0, 0)
  if (start > now) return { kind: 'top' }
  const end = new Date(at).setHours(24, 0, 0, 0)
  // Newest first. Page until we have the requested day, both neighbors, or the end of history.
  const i = cards.findIndex(card => meetingListTime(card) < end)
  if (i < 0) {
    if (more) return { kind: 'page' }
    const oldest = cards.at(-1)
    return oldest ? { kind: 'bottom', key: new Date(meetingListTime(oldest)).toDateString() } : { kind: 'empty' }
  }
  let closest = meetingListTime(cards[i])
  const later = i > 0 ? meetingListTime(cards[i - 1]) : undefined
  if (closest < start && later != null && daysAgo(at, later) < daysAgo(closest, at)) {
    closest = later
  }
  return { kind: 'day', key: new Date(closest).toDateString() }
}

/** Glide to dates within two screens unless reduced motion is on. */
export function railTravel(distance: number, screen: number, reduced: boolean): 'glide' | 'instant' {
  return reduced || Math.abs(distance) > 2 * screen ? 'instant' : 'glide'
}

/** Show the new month immediately and briefly highlight the day that received focus. */
function markLanded(root: HTMLElement, heading: HTMLElement) {
  heading.dataset.landed = ''
  const timer = setTimeout(() => { delete heading.dataset.landed }, 1000)
  let frame = requestAnimationFrame(() => {
    frame = requestAnimationFrame(() => { delete root.dataset.landing })
  })
  return () => {
    cancelAnimationFrame(frame)
    clearTimeout(timer)
    delete root.dataset.landing
    delete heading.dataset.landed
  }
}

export function landOnHeading(root: HTMLElement, heading: HTMLElement, top: number, direct = false, meeting?: HTMLElement | null, replaced = false) {
  const distance = top - root.scrollTop
  const smooth = scrollBehavior() === 'smooth'
  const instant = direct && (replaced || railTravel(distance, root.clientHeight, !smooth) === 'instant')
  if (instant) {
    root.dataset.landing = ''
    root.scrollTop = top
  } else if (!direct && Math.abs(distance) > root.clientHeight && smooth) {
    root.scrollTop = top - Math.sign(distance) * root.clientHeight
  }
  heading.tabIndex = -1
  const target = meeting ?? heading
  target.focus({ preventScroll: true })
  if (instant) return markLanded(root, heading)
  const listeners = new AbortController()
  const stop = glide(root, top, () => listeners.abort(), direct ? motion.surface : 300)
  const interrupt = () => { listeners.abort(); stop() }
  for (const event of ['wheel', 'touchstart', 'pointerdown', 'keydown']) {
    root.addEventListener(event, interrupt, { passive: true, signal: listeners.signal })
  }
  return interrupt
}

/** The rail jumps directly to distant dates. The command bar still glides over the last screen. */
export function useMeetingDateJump(request: { at: number; id?: string; anchor?: MeetingCursor; direct?: boolean } | undefined, past: {
  cards?: ListedMeeting[]; root: HTMLElement | null; more: boolean; failed?: string; next: () => void
  newer?: boolean; previous?: () => void; landed?: MeetingCursor; seek?: (anchor: MeetingCursor) => () => void
}, ready: boolean) {
  const { cards, root, more, failed, next, newer, previous, seek, landed } = past
  const anchor = request?.anchor
  useLayoutEffect(() => {
    if (anchor && anchor !== landed) return seek?.(anchor)
  }, [anchor, seek, landed])
  const handled = useRef<typeof request>(undefined)
  const cleanup = useRef<(() => void) | undefined>(undefined)
  // A rail period refers to an existing day, even for a note prepared ahead of its calendar event.
  const target = request && cards && resolveMeetingDate(request.at, cards, more, request.direct ? request.at : undefined, request.id)
  const key = target && 'key' in target ? target.key : undefined
  const kind = target?.kind
  // Paging and live refreshes can rerender Home during the glide. A new command replaces it.
  useLayoutEffect(() => () => { cleanup.current?.(); handled.current = undefined }, [request])
  useLayoutEffect(() => {
    if (!request || handled.current === request || (anchor && landed !== anchor) || !ready || !root || !kind || kind === 'empty' || (failed && kind !== 'top')) return
    // A nearby tick or command may refer to a day cut off at the start of this slice.
    const upper = request.direct ? request.at : new Date(request.at).setHours(24, 0, 0, 0) - 1
    if (!anchor && newer && cards?.length && (kind === 'top' || upper >= meetingListTime(cards[0]))) {
      previous?.()
      return
    }
    if (kind === 'page') { next(); return }
    if (kind === 'top' && root.scrollTop === 0) { handled.current = request; return }
    const heading = root.querySelector<HTMLElement>(kind === 'top' ? 'h1' : `[data-row-heading="${key}"]`)
    if (!heading) return
    const meeting = request.id ? root.querySelector<HTMLButtonElement>(`[data-meeting-id="${CSS.escape(request.id)}"]`) : null
    const max = root.scrollHeight - root.clientHeight
    let top = 0, pin = false
    if (kind === 'bottom') top = max
    if (kind === 'day') {
      // The heading lands clear of the month fixed at the top of the list.
      const style = getComputedStyle(root)
      const inset = parseFloat(style.scrollPaddingTop) || parseFloat(style.paddingTop)
      const day = heading.getBoundingClientRect()
      const origin = root.scrollTop - root.getBoundingClientRect().top - inset
      top = origin + day.top
      const row = meeting?.closest('[data-row-id]')?.getBoundingClientRect()
      if (row && row.bottom - day.top > root.clientHeight - inset) {
        // On a very busy day, keep the day in view directly above the chosen row.
        pin = true
        top = origin + row.top - day.height - parseFloat(getComputedStyle(heading).marginBottom)
      }
      // Load enough rows below the heading to align it with the top of the pane.
      if (more && top > max) { next(); return }
    }
    handled.current = request
    if (pin) heading.dataset.pinned = ''
    const stop = landOnHeading(root, heading, Math.max(0, Math.min(max, top)), request.direct, meeting, !!anchor)
    if (request.direct) root.dispatchEvent(new Event('meetingjump'))
    const unpin = () => { delete heading.dataset.pinned }
    if (pin) meeting?.addEventListener('blur', unpin, { once: true })
    cleanup.current = () => {
      stop()
      if (pin) { meeting?.removeEventListener('blur', unpin); unpin() }
    }
  }, [request, ready, root, failed, kind, key, more, next, anchor, landed, newer, previous, cards])
}
