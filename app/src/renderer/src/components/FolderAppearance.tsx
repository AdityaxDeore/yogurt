import { useEffect, useId, useLayoutEffect, useRef, useState, type ComponentProps, type KeyboardEvent } from 'react'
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

type StackProps = { folders: (FolderAppearance & { id: string; name: string })[] } & (
  | { picker: ComponentProps<'button'>; navigate?: never }
  | { picker?: never; navigate: (id: string) => void }
)

/** Keep the label anchored while revealing every membership outside the clipped row.
 * The note still has one picker button. In the list each revealed pill is a link. */
export function FolderStack({ folders, picker, navigate }: StackProps) {
  const group = useRef<HTMLSpanElement>(null)
  const fan = useRef<HTMLSpanElement>(null)
  const id = useId()
  const [expanded, setExpanded] = useState(false)
  const [crowded, setCrowded] = useState(false)
  const multiple = folders.length > 1
  const reveal = multiple || crowded
  const label = folders.map(f => f.name).reduce((a, b) => t('{a}, {b}', { a, b }))
  // Measure the actual localized name. The hidden single pill keeps its layout
  // when replaced by a count, so resizing can also restore it without flicker.
  useLayoutEffect(() => {
    if (multiple) return
    const name = group.current?.querySelector<HTMLElement>('.meeting-folder-name')
    if (!name) return
    const measure = () => setCrowded(name.scrollWidth > name.clientWidth)
    const observer = new ResizeObserver(measure)
    observer.observe(name)
    measure()
    return () => observer.disconnect()
  }, [multiple, label])
  const editing = picker?.['aria-expanded'] === true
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
      if (event.key !== 'Escape') return
      event.preventDefault(); event.stopPropagation()
      if (fan.current?.contains(document.activeElement)) group.current?.querySelector('button')?.focus({ preventScroll: true })
      setExpanded(false)
    }
    document.addEventListener('keydown', dismiss, true)
    return () => document.removeEventListener('keydown', dismiss, true)
  }, [expanded])
  const panel = reveal && <span ref={fan} id={id} popover="manual" className="folder-fan" aria-hidden={picker ? true : undefined}>
    {folders.map(f => <FolderPill key={f.id} folder={f} data-testid={navigate ? 'past-note-folder' : undefined} data-opens={!!navigate}
      onClick={navigate ? e => { e.stopPropagation(); navigate(f.id) } : undefined} />)}
  </span>
  const count = <span className="meeting-folder-pill folder-count" aria-hidden="true">
    <span className="folder-dots">{folders.slice(0, 3).map(f => <span key={f.id} className="meeting-folder-dot" data-folder-color={f.color} />)}</span>
    <bdi>{folders.length}</bdi>
  </span>
  return <span className="folder-stack" ref={group}
    onPointerEnter={() => { if (reveal && !editing) setExpanded(true) }}
    onPointerLeave={e => { if (!e.currentTarget.matches(':focus-within')) setExpanded(false) }}
    onFocus={() => { if (reveal && !editing) setExpanded(true) }}
    onBlur={e => { if (!e.currentTarget.contains(e.relatedTarget)) setExpanded(false) }}>
    {picker ? <button {...picker} data-pills data-testid="note-folders" aria-label={label}>
      <span data-testid="note-folders-summary" data-crowded={crowded && !multiple || undefined}>
        {!multiple && <FolderPill folder={folders[0]} />}
        {reveal && count}
      </span>
      {panel}
    </button> : <>
      <button data-testid="folder-stack" aria-label={label} aria-expanded={expanded} aria-controls={id}
        onClick={e => {
          e.stopPropagation()
          setExpanded(true)
          requestAnimationFrame(() => fan.current?.querySelector('button')?.focus({ preventScroll: true }))
        }}>{count}</button>
      {panel}
    </>}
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
      {(Object.keys(FOLDER_ICONS) as FolderIconId[]).map((icon) => <button key={icon} type="button" role="radio" aria-checked={icon === value.icon}
        data-dialog-focus={icon === value.icon ? true : undefined} aria-label={t(FOLDER_ICONS[icon])} title={t(FOLDER_ICONS[icon])} tabIndex={icon === value.icon ? 0 : -1} disabled={disabled}
        data-testid={`folder-icon-${icon}`} onClick={() => onChange({ ...value, icon })}>
        <FolderGlyph appearance={{ icon, color: value.color }} size={20} />
      </button>)}
    </div>
    <div className="folder-choice-label">{t('Color')}</div>
    <div className="folder-color-grid" role="radiogroup" aria-label={t('Color')} onKeyDown={(e) => arrowChoice(e, 1)}>
      {(Object.keys(FOLDER_COLORS) as FolderColor[]).map((color) => <button key={color} type="button" role="radio" aria-checked={color === value.color}
        aria-label={t(FOLDER_COLORS[color])} title={t(FOLDER_COLORS[color])} tabIndex={color === value.color ? 0 : -1} disabled={disabled}
        data-testid={`folder-color-${color}`} data-folder-color={color} onClick={() => onChange({ ...value, color })}><span /></button>)}
    </div>
  </div>
}
