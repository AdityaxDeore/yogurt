import { existsSync, rmSync } from 'node:fs'
import { afterEach, expect, it, vi } from 'vitest'

// Mocks only: a real global shortcut is never registered here
const register = vi.hoisted(() => vi.fn(() => true))
vi.mock('electron', () => ({ default: {}, globalShortcut: { register } }))

afterEach(() => { vi.unstubAllEnvs(); vi.useRealTimers(); vi.resetModules(); vi.clearAllMocks() })

it('a launch without the flag is left as it is', async () => {
  const { firstRunPreview } = await import('../src/main/firstRunPreview')
  const env = { YOGURT_MODELS_DIR: '/models' }
  expect(firstRunPreview(['yogurt', '--hidden'], env)).toBeUndefined()
  expect(env).toEqual({ YOGURT_MODELS_DIR: '/models' })
})

it('--first-run-preview is test mode in a new profile of its own, with every permission still to ask', async () => {
  const { firstRunPreview } = await import('../src/main/firstRunPreview')
  const env: NodeJS.ProcessEnv = { YOGURT_MODELS_DIR: '/models', YOGURT_USER_DATA: '/the/profile/in/use' }
  const profile = firstRunPreview(['yogurt', '--first-run-preview'], env)!
  try {
    expect(existsSync(profile)).toBe(true)
    expect(profile).not.toBe('/the/profile/in/use')
    expect(env).toMatchObject({ YOGURT_FAKE: '1', YOGURT_PREVIEW: '1', YOGURT_USER_DATA: profile, YOGURT_FAKE_PERMISSIONS: 'unknown', YOGURT_FAKE_CALENDAR: 'notDetermined' })
    // the acted-out download never writes into a real models folder
    expect(env.YOGURT_MODELS_DIR).toBeUndefined()
  } finally { rmSync(profile, { recursive: true, force: true }) }
})

it('a preview takes no keys from other apps, and says the shortcut is set', async () => {
  const { registerShortcut } = await import('../src/main/systemShortcut')
  expect(registerShortcut('Alt+K', () => {})).toBe(true)
  expect(register).toHaveBeenCalledTimes(1)
  vi.stubEnv('YOGURT_PREVIEW', '1')
  expect(registerShortcut('Alt+J', () => {})).toBe(true)
  expect(register).toHaveBeenCalledTimes(1)
})

it('System Settings in test mode: what Yogurt opened there turns on by itself only when the run says so', async () => {
  vi.useFakeTimers()
  vi.stubEnv('YOGURT_FAKE_PERMISSIONS', 'unknown')
  const { fakeAccess, fakeSettingsOpened } = await import('../src/main/fake')
  const { SETTINGS_URL } = await import('../src/main/permissions')
  fakeSettingsOpened(SETTINGS_URL.accessibility)
  vi.runAllTimers()
  expect(fakeAccess.accessibility).toBe('unknown')
  vi.stubEnv('YOGURT_FAKE_SETTINGS_MS', '2000')
  fakeSettingsOpened(SETTINGS_URL.accessibility)
  expect(fakeAccess.accessibility).toBe('unknown')
  vi.runAllTimers()
  expect(fakeAccess).toMatchObject({ accessibility: 'granted', mic: 'unknown' })
})
