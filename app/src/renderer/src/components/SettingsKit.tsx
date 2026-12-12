import { Fragment, useId, useRef, useState, type ComponentProps, type ReactNode, type RefObject } from 'react'
import { Select } from '@base-ui/react/select'
import { Tooltip } from '@base-ui/react/tooltip'
import { DirectionProvider } from '@base-ui/react/direction-provider'
import { dirOf, language, t } from '../../../shared/i18n'
import { Check, ChevronDown, Info } from './Icons'
import { ActionTooltipPopup } from './ActionTooltipPopup'
import { settingsDetailRoute, type SettingsSection, type SettingsDetail } from '../../../shared/routes'

// Rows, titles and groups share the settings-* styles; these keep repeated state and action markup consistent.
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
  return <fieldset {...props} id={id} aria-labelledby={`${id}-label`} className="settings-choices" data-preview={preview}
    onFocus={event => { if (event.target === event.currentTarget) event.currentTarget.querySelector<HTMLInputElement>('input:checked')?.focus() }}>
    {items.map(item => <label key={item.value}>
      <input type="radio" className="sr-only" name={name} value={item.value} checked={item.value === value} onChange={() => onValueChange(item.value)} />
      <span className="settings-choice-preview" data-value={item.value} aria-hidden="true"><span /></span>
      <span>{item.label}</span>
    </label>)}
  </fieldset>
}

export function SettingsDetailLink({ section, detail, label, description, value }: { section: SettingsSection; detail: SettingsDetail; label: string; description: string; value: string | null | undefined }) {
  const id = `settings-${section}-${detail}`
  const current = value === null ? null : value ?? t('Loading…')
  return <SettingsDisclosure className="settings-detail-link" aria-label={label} aria-describedby={`${id}-description${current === null ? '' : ` ${id}-value`}`} data-settings-open={detail} data-testid={`settings-open-${detail}`} onClick={() => window.yogurt.nav.go(settingsDetailRoute(section, detail))}>
    <span className="settings-row-copy"><span className="settings-label block truncate" title={label}>{label}</span><span id={`${id}-description`} className="settings-description block">{description}</span></span>
    {current !== null && <span id={`${id}-value`} className="settings-detail-value" title={current}><bdi>{current}</bdi></span>}
  </SettingsDisclosure>
}
