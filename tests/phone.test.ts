import type { On } from 'claude-code'
import { expect, mock, test, type TestBody } from 'claude-code/testing'

type Engine = Parameters<TestBody>[0]
type Run = { argv: readonly string[]; env?: Record<string, string>; stdin?: string }
type Phone = { calls: Array<{ path: string; body: Record<string, unknown>; auth: string }>; open: number; poll: Array<number | string>; runs: Run[]; programs: Record<string, number>; needsCode?: boolean }

/** A computer in away mode whose team server answers /approve/open with `open` and each /approve/poll with the next of `poll`: a state, or a status. */
/** Một máy đang ở chế độ rời máy, máy chủ nhóm trả /approve/open bằng `open` và mỗi /approve/poll bằng phần tử kế tiếp của `poll`: một trạng thái, hoặc một mã trạng thái. */
function away(on: On, phone: Partial<Phone> = {}, kept: Record<string, unknown> = { deviceKey: 'awd1.own', phoneAwayUntil: Date.now() + 3_600_000 }): Phone {
  const p: Phone = { calls: [], open: 200, poll: ['allow'], runs: [], programs: {}, ...phone }
  mock.clock(on, { now: 1_000_000 })
  mock.store(on, kept)
  mock.env(on, { HOME: '/Users/an' })
  on('command.register', () => ({ value: { command: 'office' } }))
  on('ui.open', () => ({ value: { isPlaced: true } }))
  on('ui.toast', () => ({ value: undefined }))
  let root = '/'
  on('session.start', (_, e) => { root = e.cwd; return { cwd: e.cwd } })
  on('session.root', () => ({ value: root }) as never)
  on('session.cwd', () => ({ value: root }) as never)
  on('fs.exists', () => ({ value: false }))
  on('fs.write', () => ({ value: undefined }))
  on('fs.list', () => ({ value: [] }) as never)
  // /private/tmp/link leads into the person's keys; nothing else on this disk is a link
  // /private/tmp/link dẫn vào chỗ giữ khoá của người dùng; trên đĩa này không còn gì khác là liên kết
  on('fs.stat', (_, e) => ({ value: { kind: 'file', size: 1, mtimeMs: 0, isLink: false, realPath: e.path === '/private/tmp/link' ? '/Users/an/.ssh/config' : e.path } }) as never)
  on('fs.read', (_, e) => {
    if (e.path.endsWith('/web/company.json')) return { value: '{"sharing":{"enabled":true,"webhook":"https://board.example","ingestKey":"k"}}' }
    if (e.path.includes('/web/')) return { value: '' }
    throw new Error('no such file')
  })
  // beneath the plugin: no decision, so the prompt would show
  // bên dưới plugin: chưa có quyết định, nên hộp hỏi sẽ hiện
  on('classic.PermissionRequest', () => ({}) as never)
  // programs this computer has, by name, and what each exits with; any other cannot start
  // các chương trình máy này có, theo tên, và mã thoát của từng cái; cái khác không chạy được
  on('process.run', (_, e) => {
    p.runs.push({ argv: e.argv, env: e.init?.env, stdin: e.init?.stdin })
    const code = p.programs[e.argv[0]!]
    if (code === undefined) throw new Error('no such program')
    return { value: { exitCode: code, stdout: '', stderr: '', isStdoutTruncated: false, isStderrTruncated: false } }
  })
  on('ui.place', () => ({ value: { isPlaced: true } }) as never)
  on('command.run', () => ({ text: 'not the plugin' }))
  on('http.fetch', (_, e) => {
    const path = e.url.replace('https://board.example', '')
    if (path === '/approve/away' && p.needsCode !== undefined) {
      return { value: { ok: true, status: 200, headers: {}, text: JSON.stringify({ code: 'ABCD-EFGH-JKMN', until: 1_000_000 + 3_600_000, needsCode: p.needsCode }) } }
    }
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

test('in away mode the phone allows once, and only the kind and the place leave the computer', async ($, on) => {
  const p = away(on, { poll: ['open', 'allow'] })
  await $.session.start({ cwd: '/', surface: 'desktop', isInteractive: true })
  const done = await ask($, 'Edit', { file_path: '/hush/project/a.ts', old_string: 'x', new_string: 'y' })
  expect(done.decision).toEqual({ behavior: 'allow' })
  expect(p.calls.map(c => c.path)).toEqual(['/approve/open', '/approve/poll', '/approve/poll'])
  expect(p.calls[0]).toEqual({ path: '/approve/open', body: { kind: 'edit', place: 'outside' }, auth: 'Bearer awd1.own' })
  expect(JSON.stringify(p.calls)).not.toContain('hush')
})

test('a file inside the folder Claude works in is told as inside', async ($, on) => {
  const p = away(on)
  await $.session.start({ cwd: '/Users/an/app', surface: 'desktop', isInteractive: true })
  expect((await ask($, 'Edit', { file_path: '/Users/an/app/a.ts' })).decision).toEqual({ behavior: 'allow' })
  expect(p.calls[0]?.body).toEqual({ kind: 'edit', place: 'inside' })
})

test('a file that may hold a secret never reaches the phone, nor does a link to one', async ($, on) => {
  const p = away(on)
  await $.session.start({ cwd: '/Users/an/app', surface: 'desktop', isInteractive: true })
  for (const file_path of ['/Users/an/app/.env', '/Users/an/.ssh/id_rsa', '/private/tmp/link']) {
    expect((await ask($, 'Read', { file_path })).decision).toBeUndefined()
  }
  expect(p.calls).toEqual([])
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

const WINDOWS = ['osascript', 'powershell', 'zenity']

/** Turns away mode on with /phone away and gives the text Claude shows and the system windows that were tried. */
/** Bật chế độ rời máy bằng /phone away, trả về chữ Claude hiện và các cửa sổ hệ thống đã thử mở. */
async function turnAway($: Engine, p: Phone) {
  await $.session.start({ cwd: '/', surface: 'desktop', isInteractive: true })
  const { text } = (await $.command.run({ command: 'ai-worker:phone', args: 'away', origin: { kind: 'composer' }, presentation: { isFullscreen: false, columns: 80 } })) as { text: string }
  return { text, windows: p.runs.filter(r => WINDOWS.includes(r.argv[0]!)) }
}

test('the away code opens in a window of the system, never in the command line or the session\'s text', async ($, on) => {
  const p = away(on, { needsCode: true, programs: { osascript: 0 } })
  const { text, windows } = await turnAway($, p)
  expect(text).not.toContain('ABCD-EFGH-JKMN')
  expect(text).toContain('window that opened')
  expect(windows.length).toBe(1)
  expect(windows[0]!.argv.join(' ')).not.toContain('ABCD-EFGH-JKMN')
  expect(windows[0]!.env?.AIW_AWAY_TEXT).toContain('ABCD-EFGH-JKMN')
})

test('with no macOS the next system window is tried, and Linux reads the code from standard input', async ($, on) => {
  const p = away(on, { needsCode: true, programs: { powershell: 1, zenity: 0 } })
  const { text, windows } = await turnAway($, p)
  expect(text).not.toContain('ABCD-EFGH-JKMN')
  expect(windows.map(w => w.argv[0])).toEqual(WINDOWS)
  expect(windows[2]!.stdin).toContain('ABCD-EFGH-JKMN')
  expect(windows[2]!.argv.join(' ')).not.toContain('ABCD-EFGH-JKMN')
})

test('a phone that typed its code in the last 30 days opens no window at all', async ($, on) => {
  const p = away(on, { needsCode: false, programs: { osascript: 0 } })
  const { text, windows } = await turnAway($, p)
  expect(windows).toEqual([])
  expect(text).not.toContain('ABCD-EFGH-JKMN')
  expect(text).toContain('30 days')
})
