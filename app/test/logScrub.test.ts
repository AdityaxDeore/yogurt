import { mkdtempSync, readFileSync, writeFileSync, existsSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { join } from 'node:path'
import { expect, it } from 'vitest'
import { scrubLog, scrubLogFiles } from '../src/main/logScrub'

// before 0.3.37 a call window's dump went into main.log with names and Zoom's captions in it; people attach main.log to
// public issues, so what older versions wrote is masked the way 0.3.37 and later write it
const old = [
  '2026-11-16T18:12:21.779Z info call names: reading us.zoom.xos (zoom), its window in short:',
  'roles: AXRow=21 AXStaticText=8 AXButton=8',
  'window "Zoom Meeting" id=zm.meeting.window.main',
  '  AXTabGroup "Ann Lee, Computer audio unmuted, Video on"',
  '    AXTable "Closed caption subtitles"',
  '        AXCell#CellVoew',
  '          AXStaticText "Ann Lee"',
  '          AXStaticText "We ship the \\"beta\\" on Tuesday, I think."',
  '  AXButton "Mute my audio"',
  '2026-11-16T18:12:22.190Z info LEVEL last 60 s: loudest me 0.63, them 0.00',
].join('\n') + '\n'

it('masks names and captions in window dumps written before 0.3.37, and keeps the app\'s own words', () => {
  const out = scrubLog(old)
  expect(out).not.toContain('Ann Lee')
  expect(out).not.toContain('Tuesday')
  expect(out).toContain('AXTabGroup "‹7›, Computer audio unmuted, Video on"')
  expect(out).toContain('AXStaticText "‹7›"')
  expect(out).toContain('AXButton "Mute my audio"')
  expect(out).toContain('window "Zoom Meeting" id=zm.meeting.window.main')
  // lines outside a dump are never touched
  expect(out).toContain('roles: AXRow=21 AXStaticText=8 AXButton=8')
  expect(out.split('\n').at(-2)).toBe('2026-11-16T18:12:22.190Z info LEVEL last 60 s: loudest me 0.63, them 0.00')
})

it('leaves a log written by 0.3.37 or later as it is', () => {
  const now = [
    '2026-12-14T22:06:18.031Z info call names: reading us.zoom.xos (zoom), its window in short:',
    'window "Zoom Meeting" id=zm.meeting.window.main',
    '  AXTabGroup "‹7›, Computer audio unmuted, Video on, active speaker"',
    '  AXButton "Unmute my audio"',
    '2026-12-14T22:06:25.541Z info CALL gone meeting=m app=Zoom',
  ].join('\n') + '\n'
  expect(scrubLog(now)).toBe(now)
})

it('scrubs main.log and main.old.log once, and only rewrites a file that changed', () => {
  const dir = mkdtempSync(join(tmpdir(), 'yogurt-scrub-'))
  writeFileSync(join(dir, 'main.log'), old)
  writeFileSync(join(dir, 'main.old.log'), old)
  scrubLogFiles(join(dir, 'main.log'))
  for (const f of ['main.log', 'main.old.log']) expect(readFileSync(join(dir, f), 'utf8')).not.toContain('Ann Lee')
  // done once: a later start does not read the files again
  writeFileSync(join(dir, 'main.log'), old)
  scrubLogFiles(join(dir, 'main.log'))
  expect(readFileSync(join(dir, 'main.log'), 'utf8')).toContain('Ann Lee')
  // a profile with no log yet is fine
  const empty = mkdtempSync(join(tmpdir(), 'yogurt-scrub-'))
  scrubLogFiles(join(empty, 'main.log'))
  expect(existsSync(join(empty, 'main.log'))).toBe(false)
})
