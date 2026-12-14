import { ActionTooltip } from './ActionTooltip'
import { useEffect, useLayoutEffect, useRef, useState, type ComponentProps, type KeyboardEvent, type ReactElement } from 'react'
import { Folder, Star, Heart, Flag, Bookmark, BriefcaseBusiness, FolderPeople, Handshake, FolderChat, Video, CalendarDays, Clock, Target, Lightbulb, Rocket, Code, Palette, Megaphone, GraduationCap, BookOpen, FlaskConical, Coffee, House, Plane } from './Icons'
import { FOLDER_ICONS, FOLDER_COLORS, type FolderAppearance, type FolderIconId, type FolderColor } from '../../../shared/folderAppearance'
import { useOrderedFolders } from '../folders'
import { t } from '../../../shared/i18n'

const icons = { folder: Folder, star: Star, heart: Heart, flag: Flag, bookmark: Bookmark, briefcase: BriefcaseBusiness, users: FolderPeople,
  handshake: Handshake, message: FolderChat, video: Video, calendar: CalendarDays, clock: Clock, target: Target, lightbulb: Lightbulb,
  rocket: Rocket, code: Code, palette: Palette, megaphone: Megaphone, graduation: GraduationCap, book: BookOpen, flask: FlaskConical, coffee: Coffee, house: House, plane: Plane }

export function FolderGlyph({ appearance, size = 16 }: { appearance: FolderAppearance; size?: number }) {
  const Icon = icons[appearance.icon] ?? Folder
  return <span className="folder-glyph" data-folder-icon={appearance.icon} data-folder-color={appearance.color} aria-hidden="true"><Icon size={size} /></span>
}

/** The same filed-folder label in the meeting list and the note's picker button. */
export function FolderPill({ folder, loading = false, ...button }: { folder: FolderAppearance & { name: string }; loading?: boolean } & ComponentProps<'button'>) {
  const props = { className: 'meeting-folder-pill', 'data-folder-color': folder.color, title: folder.name }
  const content = <><span className="meeting-folder-dot" aria-hidden="true" /><span className="meeting-folder-name">{loading ? <span className="loading-bar" style={{ width: 46 }} /> : folder.name}</span></>
  return button.onClick ? <button {...button} {...props} disabled={loading}>{content}</button> : <span {...props}>{content}</span>
}

type FiledFolder = FolderAppearance & { id: string; name: string }

/** Meetings link each pill separately. On a note all the pills share one picker button. */
export function FolderSlots({ folders, children }: { folders: FiledFolder[]; children?: (folder: FiledFolder) => ReactElement }) {
  return folders.map(folder => <span className="meeting-folder-slot" key={folder.id}>
    {children ? children(folder) : <FolderPill folder={folder} />}
  </span>)
}

/** Only the label fades. The picker button, focus and popover anchor stay put. */
function FolderValue({ children, reduced }: { children: ReactElement; reduced: boolean }) {
  const last = useRef(children)
  const [leaving, setLeaving] = useState<ReactElement>()
  useLayoutEffect(() => {
    if (reduced) setLeaving(undefined)
    else if (last.current.key !== children.key) setLeaving(last.current)
    last.current = children
  }, [children, reduced])
  return <>
    <span data-testid="note-folders-summary">{children}</span>
    {leaving && <span key={leaving.key} className="note-folder-leaving" aria-hidden="true" inert onAnimationEnd={() => setLeaving(undefined)}>{leaving}</span>}
  </>
}

/** Preview memberships outside the clipped header, with one trigger even when empty. */
export function FolderStack({ folders: members, reduced, ...picker }: ComponentProps<'button'> & { folders: FiledFolder[]; reduced: boolean }) {
  const folders = useOrderedFolders(members)
  const group = useRef<HTMLSpanElement>(null)
  const fan = useRef<HTMLSpanElement>(null)
  const [expanded, setExpanded] = useState(false)
  const empty = folders.length === 0
  const label = empty ? t('Add to folder') : folders.map(f => f.name).reduce((a, b) => t('{a}, {b}', { a, b }))
  const membership = folders.map(f => f.id).join(',')
  const editing = picker['aria-expanded'] === true
  // Even spread out, a long name can truncate or a full strip can wrap.
  // Only show the wrapping preview when the inline chips cannot show every name.
  useLayoutEffect(() => {
    if (!expanded || editing || empty) { setExpanded(false); return }
    const strip = group.current?.querySelector<HTMLElement>('[data-testid=note-folders-summary] .note-folder-value')
    if (!strip) return
    const names = Array.from(strip.querySelectorAll<HTMLElement>('.meeting-folder-name'))
    const measure = () => {
      if (strip.scrollHeight > strip.clientHeight || names.some(name => name.scrollWidth > name.clientWidth)) fan.current?.showPopover()
      else fan.current?.hidePopover()
    }
    const observer = new ResizeObserver(measure)
    observer.observe(strip)
    names.forEach(name => observer.observe(name))
    measure()
    return () => observer.disconnect()
  }, [expanded, editing, empty, membership, label])
  useEffect(() => {
    if (!expanded) return
    const dismiss = (event: globalThis.KeyboardEvent) => {
      if (event.key !== 'Escape' || !fan.current?.matches(':popover-open') || document.querySelector('[role="tooltip"]:not([aria-hidden="true"])')) return
      event.preventDefault(); event.stopPropagation()
      setExpanded(false)
    }
    document.addEventListener('keydown', dismiss, true)
    return () => document.removeEventListener('keydown', dismiss, true)
  }, [expanded])
  return <span className="folder-stack" ref={group} data-expanded={expanded || undefined}
    onPointerEnter={() => { if (!empty && !editing) setExpanded(true) }}
    onPointerLeave={e => { if (!e.currentTarget.matches(':focus-within')) setExpanded(false) }}
    onFocus={() => { if (!empty && !editing) setExpanded(true) }}
    onBlur={e => { if (!e.currentTarget.contains(e.relatedTarget)) setExpanded(false) }}>
    <button {...picker} className="note-chip" data-empty={empty || undefined} data-pills={!empty || undefined} aria-label={label} title={empty ? label : undefined}>
      <FolderValue reduced={reduced}>
        <span key={membership} className="note-folder-value">
          {empty ? <><Folder size={14} aria-hidden="true" className="folder-glyph" /><span className="truncate">{label}</span></>
            : <FolderSlots folders={folders} />}
        </span>
      </FolderValue>
      {expanded && !editing && <span ref={fan} popover="manual" className="folder-fan" aria-hidden="true">
        {folders.map(f => <FolderPill key={f.id} folder={f} />)}
      </span>}
    </button>
  </span>
}

function arrowChoice(e: KeyboardEvent<HTMLDivElement>, columns: number) {
  const rtl = getComputedStyle(e.currentTarget).direction === 'rtl'
  const delta = e.key === 'ArrowDown' ? columns : e.key === 'ArrowUp' ? -columns : e.key === 'ArrowRight' ? (rtl ? -1 : 1) : e.key === 'ArrowLeft' ? (rtl ? 1 : -1) : 0
  if (!delta && e.key !== 'Home' && e.key !== 'End') return
  const choices = Array.from(e.currentTarget.querySelectorAll<HTMLButtonElement>('[role="radio"]:not(:disabled)'))
  if (!choices.length) return
  e.preventDefault()
  const at = choices.indexOf(document.activeElement as HTMLButtonElement)
  const next = e.key === 'Home' ? 0 : e.key === 'End' ? choices.length - 1 : (at + delta + choices.length) % choices.length
  choices[next].focus(); choices[next].click()
}

export function FolderChoices({ value, onChange, disabled }: { value: FolderAppearance; onChange: (value: FolderAppearance) => void; disabled: boolean }) {
  return <div className="folder-choices">
    <div className="folder-choice-label">{t('Icon')}</div>
    <div className="folder-icon-grid" data-folder-color={value.color} role="radiogroup" aria-label={t('Icon')} onKeyDown={(e) => arrowChoice(e, 6)}>
      {(Object.keys(FOLDER_ICONS) as FolderIconId[]).map((icon) => <ActionTooltip key={icon}><button type="button" role="radio" aria-checked={icon === value.icon}
        data-dialog-focus={icon === value.icon ? true : undefined} aria-label={t(FOLDER_ICONS[icon])} tabIndex={icon === value.icon ? 0 : -1} disabled={disabled}
        data-testid={`folder-icon-${icon}`} onClick={() => onChange({ ...value, icon })}>
        <FolderGlyph appearance={{ icon, color: value.color }} size={20} />
      </button></ActionTooltip>)}
    </div>
    <div className="folder-choice-label">{t('Color')}</div>
    <div className="folder-color-grid" role="radiogroup" aria-label={t('Color')} onKeyDown={(e) => arrowChoice(e, 1)}>
      {(Object.keys(FOLDER_COLORS) as FolderColor[]).map((color) => <ActionTooltip key={color}><button type="button" role="radio" aria-checked={color === value.color}
        aria-label={t(FOLDER_COLORS[color])} tabIndex={color === value.color ? 0 : -1} disabled={disabled}
        data-testid={`folder-color-${color}`} data-folder-color={color} onClick={() => onChange({ ...value, color })}><span /></button></ActionTooltip>)}
    </div>
  </div>
}
