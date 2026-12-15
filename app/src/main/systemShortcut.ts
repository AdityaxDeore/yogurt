import { globalShortcut } from 'electron'

/**
 * A shortcut that works from any app; false when another app holds the keys. A preview of the first run
 * (firstRunPreview.ts) registers nothing and says it did: it runs beside the Yogurt that is really in use, and must
 * not take that one's keys.
 */
export const registerShortcut = (keys: string, pressed: () => void): boolean => process.env.YOGURT_PREVIEW === '1' || globalShortcut.register(keys, pressed)
