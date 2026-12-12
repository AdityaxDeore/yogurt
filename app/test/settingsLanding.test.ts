import { expect, it } from 'vitest'
import { ImportSettings } from '../src/renderer/src/components/GranolaImport'

it('lands directly on one named Granola group with all methods visible', () => {
  const section = ImportSettings(), [heading, methods] = section.props.children
  expect(section.props['aria-labelledby']).toBe(heading.props.id)
  expect(heading.props.children).toBe('Granola')
  expect(heading.props['data-settings-keywords']).toBe('Granola Import CSV API key')
  expect(methods).toBeTruthy()
  expect(methods.props.hidden).not.toBe(true)
})
