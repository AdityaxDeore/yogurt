import { createElement } from 'react'
import { renderToStaticMarkup } from 'react-dom/server'
import { expect, it, vi } from 'vitest'
import { nextMeterTurn, ScreenArt } from '../src/renderer/src/components/OnboardingArt'
import { LevelBars } from '../src/renderer/src/components/LevelBars'

vi.mock('../src/renderer/src/components/LevelBars', { spy: true })

it.each(['mic', 'systemAudio'] as const)('alternates continuously after %s speaks, stopping when only one source is allowed', first => {
  const other = first === 'mic' ? 'systemAudio' : 'mic'
  const both = [first, other] as const
  expect(nextMeterTurn([first], first)).toBeUndefined()
  let turn = nextMeterTurn(both, first)
  for (const speaker of [other, first, other, first, other, first] as const) {
    expect(turn).toBe(speaker)
    turn = nextMeterTurn(both, speaker)
  }
  expect(nextMeterTurn([other], other)).toBeUndefined()
  expect(nextMeterTurn(both, other)).toBe(first)
  expect(nextMeterTurn([], first)).toBeUndefined()
})

it.each(['mic', 'systemAudio'] as const)('illustrates only the %s channel', kind => {
  const meters = vi.mocked(LevelBars).mockClear()
  const html = renderToStaticMarkup(createElement(ScreenArt, { kind }))
  const lanes = Array.from(html.matchAll(/class="ob-lane" data-active="(\w+)" data-channel="(\w+)"/g), m => m.slice(1))
  expect(lanes).toEqual(['mic', 'systemAudio'].map(channel => [String(channel === kind), channel]))
  expect(meters.mock.calls.map(([meter]) => [meter.source, meter.paused])).toEqual([
    ['illustration', kind !== 'mic'], ['illustration', kind !== 'systemAudio'],
  ])
  expect(html).not.toMatch(/ob-lane-state|data-on=|data-icon="Check"/)
})
