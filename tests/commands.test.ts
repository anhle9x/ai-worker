import { expect, mock, test } from 'claude-code/testing'
import { buildHelp } from '../hooks/help'

test('a short name Claude Code already has is skipped, and the names after it are still registered', async ($, on) => {
  const registered: string[] = []
  mock.store(on, {})
  mock.env(on, { HOME: '/Users/an' })
  mock.clock(on)
  // Claude Code 2.1.318: /update is its own name for /restart, and registering it again is refused
  // Claude Code 2.1.318: /update là tên khác của /restart có sẵn, và đăng ký lại nó bị từ chối
  on('command.list', () => ({ value: [{ name: 'update', description: 'Restart', source: 'builtin' }] }) as never)
  on('command.register', (_, e) => {
    if (e.name === 'update') throw new Error('"/update" refused: it is the built-in /restart')
    registered.push(e.name)
    return { value: { command: e.name } }
  })
  on('session.start', (_, e) => ({ cwd: e.cwd }))
  on('fs.exists', () => ({ value: false }))
  on('fs.write', () => ({ value: undefined }))
  on('fs.list', () => ({ value: [] }) as never)
  on('fs.read', () => { throw new Error('no such file') })
  on('process.run', () => ({ value: { exitCode: 1, stdout: '', stderr: '', isStdoutTruncated: false, isStderrTruncated: false } }))
  await $.session.start({ cwd: '/', surface: 'desktop', isInteractive: true })
  expect(registered).not.toContain('update')
  for (const name of ['me', 'board', 'phone', 'share-screen']) expect(registered).toContain(name)
})

test('the help list and the update messages name /ai-worker:update, which works on every version', async () => {
  const text = buildHelp({ title: 'AI Worker', version: '1.0.0', skills: [] } as never)
  expect(text).toContain('/ai-worker:update')
  expect(text).not.toMatch(/- \/update /)
})
