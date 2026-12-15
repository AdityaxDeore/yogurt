import { createElement } from 'react'
import { renderToStaticMarkup } from 'react-dom/server'
import { afterEach, expect, it, vi } from 'vitest'
import { LevelBars } from '../src/renderer/src/components/LevelBars'
import { RecordingPill } from '../src/renderer/src/components/RecordingPill'
import { DictationArt, RecordArt, SpeakerNamesArt, WelcomeArt } from '../src/renderer/src/components/OnboardingArt'
import { AccessibilityPanel } from '../src/renderer/src/windows/AccessibilityPanel'

afterEach(() => { vi.unstubAllGlobals() })

it('asks to turn on Yogurt first, offers dragging only if missing and keeps Close outside the drag target', () => {
  vi.stubGlobal('window', { yogurt: { os: 'darwin' } })
  const html = renderToStaticMarkup(createElement(AccessibilityPanel))
  const drag = html.match(/<div[^>]*draggable="true"[^>]*>(.*?)<\/div><button[^>]*aria-label="Close".*<\/button><\/div>$/)?.[1]
  expect(drag).toContain('<img ')
  expect(drag?.replace(/<[^>]*>/g, ' ').replace(/\s+/g, ' ').trim()).toBe('Turn on Yogurt If it’s missing, drag the icon into the list.')
})

it('holds a single meter frame on the welcome illustration and uses the live meter on the recorder', () => {
  const render = (illustration: boolean, expanded = false) => renderToStaticMarkup(createElement(RecordingPill, { time: '0:24', illustration, expanded }))
  const sample = render(true)
  expect(sample).toMatch(/<svg data-testid="widget-wave"/)
  expect(sample.match(/<rect /g)).toHaveLength(5)
  expect([...sample.matchAll(/<rect[^>]*width="1.75" height="(\d+)"/g)].map(match => Number(match[1]))).toEqual([8, 10, 12, 10, 8])
  expect(sample).not.toContain('non-scaling-stroke')
  expect(sample).toContain('data-testid="logo"')
  expect(sample).toContain('widget-time')
  expect(sample).toContain('width="15" height="16"')
  const live = renderToStaticMarkup(createElement(LevelBars, { height: 16, testId: 'widget-wave', className: 'text-[var(--pill-accent)]' }))
  expect(render(false)).toContain(live)
  expect(render(false)).toContain('data-testid="logo"')
  expect(render(false)).toContain('widget-time')
  const expanded = render(false, true)
  expect(expanded).toContain('data-testid="logo"')
  expect(expanded).toContain(live)
  expect(live.match(/non-scaling-stroke/g)).toHaveLength(5)
})

it('identifies both sources and gives the first allowed speaker the only turn', () => {
  for (const active of [[], ['mic'], ['systemAudio'], ['mic', 'systemAudio'], ['systemAudio', 'mic']] as const) {
    const html = renderToStaticMarkup(createElement(RecordArt, { active }))
    expect(html.replace(/<[^>]*>/g, ' ').replace(/\s+/g, ' ').trim()).toBe('Microphone You Call audio Everyone else')
    const speaking = [...html.matchAll(/data-channel="(\w+)" data-speaking="true"/g)].map(match => match[1])
    expect(speaking).toEqual(active.slice(0, 1))
  }
})

it('keeps the welcome pill in the static illustration layout, without native morph positioning', () => {
  vi.stubGlobal('window', { matchMedia: () => ({ matches: false }) })
  const html = renderToStaticMarkup(createElement(WelcomeArt))
  expect(html).toContain(renderToStaticMarkup(createElement(RecordingPill, { illustration: true, time: '0:24' })))
  expect(html).not.toContain('widget-morph')
})

it('shows the original call photos and completed dictation under reduced motion', () => {
  vi.stubGlobal('window', { matchMedia: () => ({ matches: true }) })
  for (const [art, count] of [[WelcomeArt, 2], [SpeakerNamesArt, 3]] as const) {
    const call = renderToStaticMarkup(createElement(art))
    expect(call).not.toContain('<video')
    expect(call.match(/<img /g)).toHaveLength(count)
  }
  const dictation = renderToStaticMarkup(createElement(DictationArt, { shortcut: 'Fn' }))
  expect(dictation).toContain('Fn')
  expect(dictation).toContain('send a draft by Friday.')
  expect(dictation).toContain('data-testid="dictation-pill"')
})
