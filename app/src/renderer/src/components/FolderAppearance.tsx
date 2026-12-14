import { ActionTooltip } from './ActionTooltip'
import { useEffect, useLayoutEffect, useRef, useState, type ComponentProps, type KeyboardEvent, type ReactElement } from 'react'
import { Folder, Star, Heart, Flag, Bookmark, BriefcaseBusiness, FolderPeople, Handshake, FolderChat, Video, CalendarDays, Clock, Target, Lightbulb, Rocket, Code, Palette, Megaphone, GraduationCap, BookOpen, FlaskConical, Coffee, House, Plane } from './Icons'
import { FOLDER_ICONS, FOLDER_COLORS, type FolderAppearance, type FolderIconId, type FolderColor } from '../../../shared/folderAppearance'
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
export function FolderStack({ folders, reduced, ...picker }: ComponentProps<'button'> & { folders: (FolderAppearance & { id: string; name: string })[]; reduced: boolean }) {
  const group = useRef<HTMLSpanElement>(null)
  const fan = useRef<HTMLSpanElement>(null)
  const [expanded, setExpanded] = useState(false)
  const [crowded, setCrowded] = useState(false)
  const empty = folders.length === 0, multiple = folders.length > 1
  const reveal = !empty && (multiple || crowded)
  const label = empty ? t('Add to folder') : folders.map(f => f.name).reduce((a, b) => t('{a}, {b}', { a, b }))
  const membership = folders.map(f => f.id).join(',')
  // Measure the actual localized name. The hidden single pill keeps its layout
  // when replaced by a count, so resizing can also restore it without flicker.
  useLayoutEffect(() => {
    if (empty || multiple) return
    const name = group.current?.querySelector<HTMLElement>('[data-testid=note-folders-summary] .meeting-folder-name')
    if (!name) return
    const measure = () => setCrowded(name.scrollWidth > name.clientWidth)
    const observer = new ResizeObserver(measure)
    observer.observe(name)
    measure()
    return () => observer.disconnect()
  }, [empty, multiple, membership, label])
  const editing = picker['aria-expanded'] === true
  useLayoutEffect(() => {
    if (expanded && reveal && !editing) fan.current?.showPopover()
    else {
      fan.current?.hidePopover()
      setExpanded(false)
    }
  }, [expanded, reveal, editing])
  useEffect(() => {
    if (!expanded) return
    const dismiss = (event: globalThis.KeyboardEvent) => {
      if (event.key !== 'Escape' || document.querySelector('[role="tooltip"]:not([aria-hidden="true"])')) return
      event.preventDefault(); event.stopPropagation()
      setExpanded(false)
    }
    document.addEventListener('keydown', dismiss, true)
    return () => document.removeEventListener('keydown', dismiss, true)
  }, [expanded])
  const count = <span className="meeting-folder-pill folder-count" aria-hidden="true">
    <span className="folder-dots">{folders.slice(0, 3).map(f => <span key={f.id} className="meeting-folder-dot" data-folder-color={f.color} />)}</span>
    <bdi>{folders.length}</bdi>
  </span>
  return <span className="folder-stack" ref={group}
    onPointerEnter={() => { if (reveal && !editing) setExpanded(true) }}
    onPointerLeave={e => { if (!e.currentTarget.matches(':focus-within')) setExpanded(false) }}
    onFocus={() => { if (reveal && !editing) setExpanded(true) }}
    onBlur={e => { if (!e.currentTarget.contains(e.relatedTarget)) setExpanded(false) }}>
    <button {...picker} className="note-chip" data-empty={empty || undefined} data-pills={!empty || undefined} aria-label={label} title={empty ? label : undefined}>
      <FolderValue reduced={reduced}>
        <span key={membership} className="note-folder-value" data-crowded={crowded && !multiple && !empty || undefined}>
          {empty ? <><Folder size={14} aria-hidden="true" className="folder-glyph" /><span className="truncate">{label}</span></>
            : !multiple && <FolderPill folder={folders[0]} />}
          {reveal && count}
        </span>
      </FolderValue>
      {reveal && <span ref={fan} popover="manual" className="folder-fan" aria-hidden="true">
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
