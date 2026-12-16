import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest'
import { dayLabel, timeOf } from '../src/shared/dates'
import { meetingLayout, meetingAt } from '../src/renderer/src/meetingLayout'
import { railBuckets } from '../src/shared/meetingRail'
import { railCard, railKey, railWindow, tickName, ticksOnScreen } from '../src/renderer/src/meetingRail'

const date = (n: number) => new Date(2026, 8, 14 - n, 10, 15).getTime()
const rows = (n: number, spacing = 1) => Array.from({ length: n }, (_, i) => ({
  id: String(i), title: 'Planning', summary: 'First line\nLater notes', at: date(i * spacing),
}))

describe('the window of meeting dates', () => {
  it('keeps short histories together, wherever the list scrolls', () => {
    const rail = railBuckets(rows(20), 1)
    expect(railWindow(rail, 0, 5)).toEqual({ size: 20, offset: 0, limit: 0 })
    expect(railWindow(rail, 15, 20)).toEqual(railWindow(rail, 0, 5))
  })

  it('centres the visible span between the two ends and follows a partial day', () => {
    const rail = railBuckets(rows(60), 1)
    expect(railWindow(rail, 0, 4)).toEqual({ size: 30, offset: 0, limit: 30 })
    expect(railWindow(rail, 25, 31).offset).toBe(13)
    expect(railWindow(rail, 25.5, 31.5).offset).toBe(13.5)
    expect(railWindow(rail, 57, 60).offset).toBe(30)
  })

  it('uses the meetings in each period to follow progress through it', () => {
    const rail = railBuckets(rows(60).flatMap(r => [r, { ...r, id: r.id + 'b' }]), 1)
    expect(rail.unit).toBe('day')
    expect(railWindow(rail, 40, 48).offset).toBe(7)
    expect(railWindow(rail, 41, 49).offset).toBe(7.5)
  })

  it('limits keyboard navigation to complete ticks in the window, including when both edges are clipped', () => {
    expect(railKey('Home', 15, 30, 5)).toBe(5)
    expect(railKey('End', 15, 30, 5)).toBe(34)
    expect(railKey('Home', 15, 30, 5.5)).toBe(6)
    expect(railKey('End', 15, 30, 5.5)).toBe(34)
    expect(railKey('ArrowUp', 6, 30, 5.5)).toBe(6)
    expect(railKey('ArrowDown', 34, 30, 5.5)).toBe(34)
  })

  it('keeps the highlighted period and travel in sync through a busy day', () => {
    const data = rows(60).flatMap(r => [r, { ...r, id: r.id + 'b' }])
    const { slots } = meetingLayout(data, 800)
    const rail = railBuckets(data, 1)
    const top = meetingAt(slots, slots[61].top)
    const bottom = meetingAt(slots, slots[67].top)
    expect(ticksOnScreen(rail, { first: top.index, last: bottom.index })).toEqual([30, 33])
    expect(railWindow(rail, top.position, bottom.position)).toEqual(railWindow(rail, 61, 67))
  })
})

describe('date previews', () => {
  beforeEach(() => { vi.useFakeTimers(); vi.setSystemTime(date(-35)) })
  afterEach(() => { vi.useRealTimers() })

  it('shows just the title and the list date and time for an individual meeting', () => {
    const meeting = railBuckets(rows(1), 1).buckets[0]
    const detail = [dayLabel(date(0), { weekday: true }), timeOf(date(0))].join(' · ')
    expect(railCard(meeting, 'meeting')).toEqual({ heading: 'Planning', lines: [detail] })
    expect(tickName(meeting, 'meeting')).toBe(`${detail}, 1 meeting`)
  })

  const day = (titles: string[]) => {
    const meetings = titles.map((title, i) => ({ id: 'm' + i, title, at: date(0) - i * 60_000, summary: 'First line\nLater notes' }))
    return railBuckets([...meetings, ...rows(31).slice(1)], 1).buckets[0]
  }

  it('shows one line for one meeting and one per title for two, even when there are notes', () => {
    const single = day(['Planning'])
    expect(railCard(single, 'day')).toEqual({ heading: 'Mon, Sep 14', lines: ['Planning'] })
    expect(tickName(single, 'day')).toBe('Mon, Sep 14, 1 meeting')
    expect(railCard(day(['Review', 'Planning']), 'day')).toEqual({
      heading: 'Mon, Sep 14', count: '2 meetings', lines: ['Review', 'Planning'],
    })
  })

  it('keeps the newest four titles in order, including repeats, and counts only the rest as more', () => {
    const titles = ['Review', 'Planning', 'Review', 'Wrap-up']
    const card = { heading: 'Mon, Sep 14', count: '4 meetings', lines: titles }
    expect(railCard(day(titles), 'day')).toEqual(card)
    expect(railCard(day([...titles, 'Check-in']), 'day')).toEqual({ ...card, count: '5 meetings', more: '+1 more' })
    const busy = day([...titles, 'Check-in', ...titles])
    expect(railCard(busy, 'day')).toEqual({ ...card, count: '9 meetings', more: '+5 more' })
    expect(tickName(busy, 'day')).toBe('Mon, Sep 14, 9 meetings')
  })

  it('keeps default titles and gives a blank title its own line', () => {
    expect(railCard(day(['Meeting', '  ', 'Planning']), 'day').lines).toEqual(['Meeting', 'Untitled meeting', 'Planning'])
    const meeting = railBuckets([{ ...rows(1)[0], title: '' }], 1).buckets[0]
    expect(railCard(meeting, 'meeting').heading).toBe('Untitled meeting')
  })

  it('shows counts for weeks and months only when they cover multiple meetings', () => {
    const week = railBuckets(rows(95, 7), 1)
    expect(railCard(week.buckets[0], week.unit)).toEqual({ heading: 'Week of Sep 14', lines: ['Planning'] })
    const fullWeek = railBuckets(rows(95), 1)
    expect(railCard(fullWeek.buckets[1], fullWeek.unit)).toEqual({
      heading: 'Week of Sep 7', count: '7 meetings', lines: ['Planning', 'Planning', 'Planning', 'Planning'], more: '+3 more',
    })
    const month = railBuckets(rows(170, 7), 1)
    expect(railCard(month.buckets[0], month.unit)).toEqual({ heading: 'September 2026', count: '2 meetings', lines: ['Planning', 'Planning'] })
    const partial = railBuckets(rows(170, 7).slice(1), 1)
    expect(railCard(partial.buckets[0], partial.unit)).toEqual({ heading: 'September 2026', lines: ['Planning'] })
  })
})
