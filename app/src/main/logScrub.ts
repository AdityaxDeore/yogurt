import { existsSync, readFileSync, writeFileSync } from 'node:fs'
import { dirname, join } from 'node:path'
import { redact } from './callNames/parse'
import { oldLogFile } from './log'

/** a log line of its own starts with its time; a window dump's lines after its first do not */
const STAMPED = /^\d{4}-\d\d-\d\dT\d\d:\d\d:\d\d/
const QUOTED = /"((?:[^"\\]|\\.)*)"/g

/**
 * Versions before 0.3.37 wrote a call window's dump into main.log with names and Zoom's captions in it, and main.log
 * gets attached to public issues. Each quoted string in a dump is masked the way later versions write it: the app's own
 * words kept, anything else shown only by its length. A string that is already masked (‹7›) was written that way.
 */
export function scrubLog(text: string): string {
  let inDump = false
  return text.split('\n').map((line) => {
    if (STAMPED.test(line)) { inDump = line.endsWith('its window in short:'); return line }
    if (!inDump) return line
    return line.replace(QUOTED, (whole, inner: string) => {
      if (inner.includes('‹')) return whole
      let said: string
      try { said = JSON.parse(whole) } catch { said = inner }
      return JSON.stringify(redact(said))
    })
  }).join('\n')
}

/** Once per profile, before anything is logged: main.log and main.old.log, each rewritten only if it changed */
export function scrubLogFiles(file: string): void {
  const done = join(dirname(file), '.scrubbed-1')
  if (existsSync(done)) return
  for (const f of [file, oldLogFile(file)]) {
    if (!existsSync(f)) continue
    const text = readFileSync(f, 'utf8')
    const clean = scrubLog(text)
    if (clean !== text) writeFileSync(f, clean)
  }
  if (existsSync(dirname(file))) writeFileSync(done, '')
}
