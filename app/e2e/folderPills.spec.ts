import { _electron as electron, expect, test } from '@playwright/test'
import { mkdtempSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { join } from 'node:path'

for (const theme of ['light', 'dark'] as const) test(`folder labels stay usable alongside the meeting title and time in a narrow window (${theme})`, async () => {
  const app = await electron.launch({ colorScheme: null, args: [join(import.meta.dirname, '../out/main/index.js')], env: {
    ...process.env, YOGURT_FAKE: '1', YOGURT_USER_DATA: mkdtempSync(join(tmpdir(), 'yogurt-e2e-')),
  } })
  try {
    const page = await app.firstWindow()
    await expect(page.getByTestId('home')).toBeVisible()
    await app.evaluate(() => (globalThis as unknown as { __fake__: { manyMeetings(o: unknown): void } }).__fake__.manyMeetings({ n: 1, clean: true }))
    await page.evaluate(async theme => {
      await window.yogurt.settings.setTheme(theme)
      const [meeting] = await window.yogurt.meetings.cards({ limit: 1 })
      for (const [name, color] of [['Customers', 'violet'], ['Fundraise', 'amber']] as const) {
        const folder = await window.yogurt.folders.create(name, { icon: 'star', color })
        if (!folder) throw new Error('Could not create fixture folder')
        await window.yogurt.folders.add(folder.id, meeting.id)
      }
    }, theme)
    await app.evaluate(({ BrowserWindow }) => BrowserWindow.getAllWindows().find(w => !w.webContents.getURL().includes('#'))!.setContentSize(1280, 800))
    await page.reload()
    const row = page.getByTestId('past-note'), pills = row.getByTestId('past-note-folder')
    const stack = row.getByTestId('folder-stack')
    await expect(stack).toHaveAccessibleName('Customers, Fundraise')
    await expect(stack).toHaveText('2')
    await expect(stack).toHaveAttribute('aria-expanded', 'false')
    await expect(pills.first()).toBeHidden()
    await stack.hover()
    await expect(stack).toHaveAttribute('aria-expanded', 'true')
    await expect(pills).toHaveText(['Customers', 'Fundraise'])
    for (const [index, color] of ['violet', 'amber'].entries()) {
      await expect(pills.nth(index)).toHaveAttribute('data-folder-color', color)
      await expect(pills.nth(index).locator('.meeting-folder-dot')).toBeVisible()
      await expect(pills.nth(index).locator('svg')).toHaveCount(0)
    }
    await page.getByTestId('nav-home').hover()
    await expect(stack).toHaveAttribute('aria-expanded', 'false')
    await expect(pills.last()).toBeHidden()
    const time = row.locator('time')
    await expect(time).toBeVisible()
    const start = await time.textContent()
    await expect(row.locator('.meeting-identity[data-folder-color], .meeting-identity .folder-glyph')).toHaveCount(0)
    const drag = page.evaluate(() => new Promise<{ text: string | null; folderTile: boolean; identity: boolean }>(resolve => {
      const original = DataTransfer.prototype.setDragImage
      DataTransfer.prototype.setDragImage = function (el, x, y) {
        resolve({ text: el.textContent, folderTile: !!el.querySelector('[data-folder-color]'), identity: !!el.querySelector('.meeting-identity') })
        DataTransfer.prototype.setDragImage = original
        original.call(this, el, x, y)
      }
    }))
    await row.dragTo(page.getByTestId('sidebar-folder-open').filter({ hasText: 'Customers' }))
    expect(await drag).toEqual({ text: `${start}Budget review`, folderTile: false, identity: true })
    await stack.click()
    await expect(pills.first()).toBeFocused()
    await pills.last().click()
    await expect(page.getByTestId('sidebar-folder-open').filter({ hasText: 'Fundraise' })).toHaveAttribute('aria-current', 'page')
    await expect(page.getByTestId('past-note-folder')).toHaveCount(0)
    await page.getByTestId('nav-home').click()
    await expect(pills).toHaveCount(2)
    await page.getByTestId('sidebar-folder-open').filter({ hasText: 'Customers' }).click()
    await expect(page.getByTestId('past-note-folder')).toHaveCount(0)
    await expect(row.locator('.meeting-identity[data-folder-color], .meeting-identity .folder-glyph')).toHaveCount(0)
    await page.getByTestId('nav-home').click()
    await app.evaluate(({ BrowserWindow }) => BrowserWindow.getAllWindows().find(w => !w.webContents.getURL().includes('#'))!.setContentSize(720, 520))
    await page.emulateMedia({ reducedMotion: 'reduce' })
    await expect(page.getByTestId('workspace')).toHaveClass(/sidebar-collapsed/)
    await expect(row.getByTestId('past-note-folders')).toBeVisible()
    await stack.focus()
    await expect(stack).toHaveAttribute('aria-expanded', 'true')
    await expect(pills).toHaveText(['Customers', 'Fundraise'])
    await expect(pills.first()).toHaveAttribute('title', 'Customers')
    await expect(time).toBeInViewport()
    await expect(row.getByText('Budget review', { exact: true })).toBeInViewport()
    for (const pill of await pills.all()) {
      await expect(pill).toBeInViewport()
      await pill.click({ trial: true })
    }
    await stack.press('Enter')
    await expect(pills.first()).toBeFocused()
    await page.keyboard.press('Tab')
    await expect(pills.last()).toBeFocused()
    await page.keyboard.press('Escape')
    await expect(stack).toBeFocused()
    await expect(stack).toHaveAttribute('aria-expanded', 'false')
    await expect(pills.first()).toBeHidden()
    await page.keyboard.press('Enter')
    await expect(pills.first()).toBeFocused()
    await page.keyboard.press('Enter')
    await expect(page.getByTestId('folder-title')).toHaveText('Customers')
    await expect(page.getByTestId('past-note-folder')).toHaveCount(0)
    await expect(row).toContainText('Budget review')
    await page.getByTestId('nav-back').click()
    await expect(stack).toHaveAccessibleName('Customers, Fundraise')
    await expect(pills).toHaveText(['Customers', 'Fundraise'])
  } finally { await app.close() }
})
