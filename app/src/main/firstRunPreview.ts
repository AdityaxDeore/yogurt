import { mkdtempSync, rmSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { join } from 'node:path'

/**
 * --first-run-preview: the first run as a new person sees it, beside the Yogurt that is really in use and without
 * touching anything of theirs. It is test mode in a profile of its own: the Mac asks nothing, System Settings is not
 * opened (what would be turned on there turns on by itself a moment later), the download is acted out, and nothing
 * is registered at login or as a shortcut (systemShortcut.ts). The profile is a new folder in the temporary folder,
 * removed on the way out. index.ts imports this first: the rest of the main process reads these as it loads.
 */
export function firstRunPreview(argv: readonly string[], env: NodeJS.ProcessEnv): string | undefined {
  if (!argv.includes('--first-run-preview')) return undefined
  const profile = mkdtempSync(join(tmpdir(), 'yogurt-preview-'))
  // never a real models folder: the acted-out download writes its stand-in files, and they go in the profile
  delete env.YOGURT_MODELS_DIR
  Object.assign(env, {
    YOGURT_FAKE: '1', YOGURT_PREVIEW: '1', YOGURT_USER_DATA: profile,
    YOGURT_FAKE_PERMISSIONS: 'unknown', YOGURT_FAKE_CALENDAR: 'notDetermined', YOGURT_FAKE_SETTINGS_MS: '2000', YOGURT_FAKE_STEP_MS: '700',
  })
  return profile
}

const profile = firstRunPreview(process.argv, process.env)
if (profile) process.on('exit', () => rmSync(profile, { recursive: true, force: true }))
