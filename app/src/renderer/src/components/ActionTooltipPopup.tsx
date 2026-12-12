import { Tooltip } from '@base-ui/react/tooltip'

export function ActionTooltipPopup({ label, align = 'center', multiline = false }: { label: string; align?: 'start' | 'center'; multiline?: boolean }) {
  return <Tooltip.Portal>
    <Tooltip.Positioner side="top" align={align} sideOffset={6} className={multiline ? 'z-[110]' : 'z-[80]'}>
      <Tooltip.Popup role="tooltip" render={(props, { open }) => <div {...props} aria-hidden={!open} inert={!open} />}
        className={`rounded-md border border-line bg-float px-2 py-1 text-xs text-ink shadow-[var(--shadow)] ${multiline ? 'max-w-72 whitespace-normal leading-relaxed' : 'whitespace-nowrap'}`}>{label}</Tooltip.Popup>
    </Tooltip.Positioner>
  </Tooltip.Portal>
}
