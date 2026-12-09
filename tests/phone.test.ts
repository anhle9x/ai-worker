import type { On } from 'claude-code'
import { expect, mock, test, type TestBody } from 'claude-code/testing'

type Engine = Parameters<TestBody>[0]
type Phone = { calls: Array<{ path: string; body: Record<string, unknown>; auth: string }>; open: number; poll: Array<number | string> }

/** A computer in away mode whose team server answers /approve/open with `open` and each /approve/poll with the next of `poll`: a state, or a status. */
/** Một máy đang ở chế độ rời máy, máy chủ nhóm trả /approve/open bằng `open` và mỗi /approve/poll bằng phần tử kế tiếp của `poll`: một trạng thái, hoặc một mã trạng thái. */
function away(on: On, phone: Partial<Phone> = {}, kept: Record<string, unknown> = { deviceKey: 'awd1.own', phoneAwayUntil: Date.now() + 3_600_000 }): Phone {
  const p: Phone = { calls: [], open: 200, poll: ['allow'], ...phone }
  mock.clock(on, { now: 1_000_000 })
  mock.store(on, kept)
  mock.env(on, { HOME: '/Users/an' })
  on('command.register', () => ({ value: { command: 'office' } }))
  on('ui.open', () => ({ value: { isPlaced: true } }))
  on('ui.toast', () => ({ value: undefined }))
  on('session.start', (_, e) => ({ cwd: e.cwd }))
  on('fs.exists', () => ({ value: false }))
  on('fs.write', () => ({ value: undefined }))
  on('fs.list', () => ({ value: [] }) as never)
  on('fs.read', (_, e) => {
    if (e.path.endsWith('/web/company.json')) return { value: '{"sharing":{"enabled":true,"webhook":"https://board.example","ingestKey":"k"}}' }
    if (e.path.includes('/web/')) return { value: '' }
    throw new Error('no such file')
  })
  // beneath the plugin: no decision, so the prompt would show
  // bên dưới plugin: chưa có quyết định, nên hộp hỏi sẽ hiện
  on('classic.PermissionRequest', () => ({}) as never)
  on('process.run', () => ({ value: { exitCode: 1, stdout: '', stderr: '', isStdoutTruncated: false, isStderrTruncated: false } }))
  on('http.fetch', (_, e) => {
    const path = e.url.replace('https://board.example', '')
    const reply = (status: number, body: unknown = {}) => ({ value: { ok: status >= 200 && status < 300, status, headers: {}, text: JSON.stringify(body) } })
    if (!path.startsWith('/approve/')) return reply(404)
    const headers = (e.init?.headers ?? {}) as Record<string, string>
    p.calls.push({ path, body: JSON.parse(String(e.init?.body ?? '{}')) as Record<string, unknown>, auth: headers.Authorization ?? '' })
    if (path === '/approve/open') return p.open === 200 ? reply(200, { id: 'abcdefghijklmnop', seconds: 120 }) : reply(p.open)
    const next = p.poll.shift() ?? 'open'
    return typeof next === 'number' ? reply(next) : reply(200, { state: next })
  })
  return p
}

const ask = async ($: Engine, tool_name: string, tool_input: unknown = { file_path: '/x/a.ts' }) =>
  (await $.classic.PermissionRequest({ hook_event_name: 'PermissionRequest', session_id: 's', transcript_path: '/t', cwd: '/', tool_name, tool_input } as never)) as { decision?: { behavior: string; message?: string } }

test('in away mode the phone allows once, and only the kind leaves the computer', async ($, on) => {
  const p = away(on, { poll: ['open', 'allow'] })
  await $.session.start({ cwd: '/', surface: 'desktop', isInteractive: true })
  const done = await ask($, 'Edit', { file_path: '/secret/project/a.ts', old_string: 'x', new_string: 'y' })
  expect(done.decision).toEqual({ behavior: 'allow' })
  expect(p.calls.map(c => c.path)).toEqual(['/approve/open', '/approve/poll', '/approve/poll'])
  expect(p.calls[0]).toEqual({ path: '/approve/open', body: { kind: 'edit' }, auth: 'Bearer awd1.own' })
  expect(JSON.stringify(p.calls)).not.toContain('secret')
})

test('a deny from the phone is a deny with a message', async ($, on) => {
  away(on, { poll: ['deny'] })
  await $.session.start({ cwd: '/', surface: 'desktop', isInteractive: true })
  const done = await ask($, 'WebFetch', { url: 'https://example.com' })
  expect(done.decision?.behavior).toBe('deny')
  expect(done.decision?.message).toContain('phone')
})

test('shell commands, questions and tools that send never reach the phone', async ($, on) => {
  const p = away(on)
  await $.session.start({ cwd: '/', surface: 'desktop', isInteractive: true })
  for (const tool of ['Bash', 'PowerShell', 'AskUserQuestion', 'mcp__gmail__send_message', 'mcp__ai-workers__ask_gemini']) {
    expect((await ask($, tool, { command: 'ls' })).decision).toBeUndefined()
  }
  expect(p.calls).toEqual([])
})

test('a call a hook asked about is never answered from the phone', async ($, on) => {
  const p = away(on)
  on('tool.check', () => ({ decision: 'ask', plugin: 'another-plugin', reason: 'look first' }) as never)
  await $.session.start({ cwd: '/', surface: 'desktop', isInteractive: true })
  const input = { file_path: '/x/.env', content: 'A=1' }
  expect(((await $.tool.check({ tool: 'Write', input } as never)) as { decision: string }).decision).toBe('ask')
  expect((await ask($, 'Write', input)).decision).toBeUndefined()
  expect(p.calls).toEqual([])
  // another call of the same tool still may
  // một lệnh gọi khác của cùng công cụ thì vẫn được
  expect((await ask($, 'Write', { file_path: '/x/b.txt', content: 'B' })).decision).toEqual({ behavior: 'allow' })
})

test('out of away mode, or with no key of its own, nothing is sent', async ($, on) => {
  const p = away(on, {}, { deviceKey: 'awd1.own', phoneAwayUntil: 500_000 })
  await $.session.start({ cwd: '/', surface: 'desktop', isInteractive: true })
  expect((await ask($, 'Edit')).decision).toBeUndefined()
  expect(p.calls).toEqual([])
})

test('a shared key is not enough either', async ($, on) => {
  const p = away(on, {}, { phoneAwayUntil: Date.now() + 3_600_000 })
  await $.session.start({ cwd: '/', surface: 'desktop', isInteractive: true })
  expect((await ask($, 'Edit')).decision).toBeUndefined()
  expect(p.calls).toEqual([])
})

test('a server that refuses, fails or never answers leaves the prompt to the computer', async ($, on) => {
  const p = away(on, { open: 404 })
  await $.session.start({ cwd: '/', surface: 'desktop', isInteractive: true })
  expect((await ask($, 'Edit')).decision).toBeUndefined()
  p.open = 200
  p.poll = [500]
  expect((await ask($, 'Read')).decision).toBeUndefined()
  p.poll = ['expired']
  expect((await ask($, 'Read')).decision).toBeUndefined()
  // never answered: the computer stops asking after a bounded number of polls
  // không bao giờ có trả lời: máy thôi hỏi sau một số lần có giới hạn
  p.poll = []
  const before = p.calls.length
  expect((await ask($, 'Read')).decision).toBeUndefined()
  expect(p.calls.length - before).toBeLessThanOrEqual(13)
})
