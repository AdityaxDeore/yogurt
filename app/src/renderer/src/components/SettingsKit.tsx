import { Fragment, useEffect, useId, useRef, useState, type ComponentProps, type ReactNode, type RefObject } from 'react'
import { Select } from '@base-ui/react/select'
import { Tooltip } from '@base-ui/react/tooltip'
import { DirectionProvider } from '@base-ui/react/direction-provider'
import { dirOf, language, t } from '../../../shared/i18n'
import { Check, ChevronDown, Info } from './Icons'
import { ActionTooltipPopup } from './ActionTooltipPopup'
import { RecordingPill } from './RecordingPill'
import { settingsDetailRoute, type SettingsSection, type SettingsDetail } from '../../../shared/routes'

// Rows, titles and groups share the settings-* styles; these keep repeated state and action markup consistent.
export function titleOnOverflow({ currentTarget }: { currentTarget: HTMLElement }, text = currentTarget.textContent?.trim() ?? '') {
  if (currentTarget.scrollWidth > currentTarget.clientWidth) currentTarget.title = text
  else currentTarget.removeAttribute('title')
}

export function SettingsLabel({ htmlFor, children, className = 'settings-label', ...props }: ComponentProps<'span'> & { htmlFor?: string }) {
  // Name the control without making the label or the space beside it another click target.
  return <span id={htmlFor ? `${htmlFor}-label` : undefined} data-settings-control={htmlFor} {...props} className={className}>{children}</span>
}

export function SettingsInfo({ children, id }: { children: string; id?: string }) {
  const [open, setOpen] = useState(false)
  const clicked = useRef(false)
  const triggerId = useId()
  const descriptionId = id ?? `${triggerId}-description`
  return <><Tooltip.Root open={open} triggerId={triggerId} onOpenChange={(next, event) => {
    if (!next && clicked.current && event.reason === 'trigger-focus') { event.cancel(); return }
    // Escape also reaches Settings, which closes on the same press.
    if (event.reason === 'escape-key') event.allowPropagation()
    if (!next) clicked.current = false
    setOpen(next)
  }}>
    <Tooltip.Trigger id={triggerId} className="settings-info" aria-label={t('Learn more')} aria-describedby={descriptionId}
      delay={150} closeDelay={0} closeOnClick={false} onClick={() => { clicked.current = true; setOpen(true) }} onMouseLeave={() => { clicked.current = false; setOpen(false) }}>
      <Info size={14} aria-hidden="true" />
    </Tooltip.Trigger>
    <ActionTooltipPopup label={children} multiline />
  </Tooltip.Root><span id={descriptionId} className="sr-only">{children}</span></>
}

export function SettingsStatus({ className = '', ...props }: ComponentProps<'div'>) {
  return <div role="status" {...props} className={`settings-status ${className}`} />
}

export function SettingsActions({ className = '', ...props }: ComponentProps<'div'>) {
  return <div {...props} className={`settings-actions ${className}`} />
}

export function SettingsDisclosure({ children, className = '', ...props }: ComponentProps<'button'>) {
  return <button type="button" {...props} className={`settings-row settings-disclosure ${className}`}>
    {children}<span className="settings-row-arrow"><ChevronDown size={16} aria-hidden="true" /></span>
  </button>
}

export function SettingsSelect({ value, items, onValueChange, display, triggerRef, onOpenChange, onClosed, finalFocus, ...props }: {
  value: string
  items: { value: string; label: ReactNode; disabled?: boolean; lang?: string; divider?: boolean }[]
  onValueChange(value: string): void
  display?: ReactNode
  triggerRef?: RefObject<HTMLButtonElement | null>
  onOpenChange?(open: boolean): void
  onClosed?(): void
  finalFocus?: ComponentProps<typeof Select.Popup>['finalFocus']
} & Omit<ComponentProps<'button'>, 'value' | 'onChange' | 'children'>) {
  return <DirectionProvider direction={dirOf(language())}>
    <Select.Root value={items.some(item => item.value === value) ? value : null} items={items} disabled={props.disabled}
      onValueChange={next => { if (next !== null) onValueChange(next) }} onOpenChange={onOpenChange} onOpenChangeComplete={open => { if (!open) onClosed?.() }}>
      <span className="settings-select-wrap">
        <Select.Trigger aria-labelledby={props.id ? `${props.id}-label` : undefined} {...props} ref={triggerRef} className="settings-select">
          <Select.Value>{display}</Select.Value><ChevronDown size={14} aria-hidden="true" />
        </Select.Trigger>
      </span>
      <Select.Portal>
        <Select.Positioner sideOffset={4} align="end" alignItemWithTrigger={false} collisionPadding={16} className="settings-select-positioner">
          <Select.Popup className="settings-dropdown-popup" finalFocus={finalFocus}>
            <Select.List>
              {items.map(item => <Fragment key={item.value}>
                {item.divider && <div role="separator" className="settings-select-divider" />}
                <Select.Item value={item.value} disabled={item.disabled} className="settings-select-option" lang={item.lang}>
                  <Select.ItemText>{item.label}</Select.ItemText>
                  <Select.ItemIndicator><Check size={14} aria-hidden="true" /></Select.ItemIndicator>
                </Select.Item>
              </Fragment>)}
            </Select.List>
          </Select.Popup>
        </Select.Positioner>
      </Select.Portal>
    </Select.Root>
  </DirectionProvider>
}

export function SettingsChoices({ id, value, items, onValueChange, preview, ...props }: {
  id: string; value: string; items: { value: string; label: string }[]; onValueChange(value: string): void; preview: 'appearance' | 'indicator'
} & Omit<ComponentProps<'fieldset'>, 'onChange'>) {
  const name = useId()
  const root = useRef<HTMLFieldSetElement>(null), hadFocus = useRef(false)
  // Saving disables the choices for a moment, and a disabled field gives up the keyboard's focus to the page: the
  // arrow keys then did nothing after the first change. Focus goes back to the chosen one once the save is done.
  useEffect(() => {
    if (props.disabled || !hadFocus.current) return
    hadFocus.current = false
    root.current?.querySelector<HTMLInputElement>('input:checked')?.focus()
  }, [props.disabled, value])
  return <fieldset {...props} ref={root} id={id} aria-labelledby={`${id}-label`} className="settings-choices" data-preview={preview}
    onFocus={event => { if (event.target === event.currentTarget) event.currentTarget.querySelector<HTMLInputElement>('input:checked')?.focus() }}>
    {items.map(item => <label key={item.value}>
      <input type="radio" className="sr-only" name={name} value={item.value} checked={item.value === value} onChange={() => { hadFocus.current = !!root.current?.contains(root.current.ownerDocument.activeElement); onValueChange(item.value) }} />
      <span className="settings-choice-preview" data-value={item.value} aria-hidden="true">
        {preview === 'appearance' ? ['light', 'dark'].map(tone => <svg key={tone} className="settings-appearance-window" data-tone={tone} viewBox="0 0 180 92" preserveAspectRatio="xMidYMin slice" fill="none">
          <rect width="180" height="92" fill="var(--preview-desktop)" />
          <rect x="16" y="13" width="148" height="97" rx="7" fill="var(--preview-window)" stroke="var(--preview-line)" />
          <path d="M17 20q0-6 6-6h31v78H17Z" fill="var(--preview-sidebar)" />
          <g fill="var(--preview-mark)">{[24,29,34].map(x => <circle key={x} cx={x} cy="21" r="1.5" />)}</g>
          <rect x="22" y="31" width="27" height="6" rx="2" fill="var(--preview-window)" />
          <path d="M25 44h17m-17 7h12m-12 14h15m-15 7h19" stroke="var(--preview-mark)" strokeWidth="2" strokeLinecap="round" />
          <rect x="132" y="19" width="22" height="7" rx="3" fill="var(--primary)" />
          <text x="65" y="43" fontSize="17" fontWeight="600" fill="var(--preview-ink)" direction="ltr">Aa</text>
          <path d="M65 49h88" stroke="var(--preview-line)" />
          <path d="M66 58h46m-46 17h33" stroke="var(--preview-ink)" strokeWidth="3" strokeLinecap="round" />
          <path d="M66 65h79M66 82h68" stroke="var(--preview-mark)" strokeWidth="2" strokeLinecap="round" />
        </svg>) : item.value === 'pill' ? <RecordingPill time="" illustration /> : item.value === 'notch' ? <span className="settings-notch-preview" /> : null}
      </span>
      <span>{item.label}</span>
    </label>)}
  </fieldset>
}

export function SettingsDetailLink({ section, detail, label, description, value }: { section: SettingsSection; detail: SettingsDetail; label: string; description: string; value: string | null | undefined }) {
  const id = `settings-${section}-${detail}`
  const current = value === null ? null : value ?? t('Loading…')
  return <SettingsDisclosure className="settings-detail-link" aria-label={label} aria-describedby={`${id}-description${current === null ? '' : ` ${id}-value`}`} data-settings-open={detail} data-testid={`settings-open-${detail}`} onClick={() => window.yogurt.nav.go(settingsDetailRoute(section, detail))}>
    <span className="settings-row-copy"><span className="settings-label block truncate" onMouseEnter={titleOnOverflow}>{label}</span><span id={`${id}-description`} className="settings-description block">{description}</span></span>
    {current !== null && <span id={`${id}-value`} className="settings-detail-value" onMouseEnter={titleOnOverflow}><bdi>{current}</bdi></span>}
  </SettingsDisclosure>
}
