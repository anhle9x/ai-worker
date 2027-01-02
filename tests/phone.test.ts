import type { On } from 'claude-code'
import { expect, mock, test, type TestBody } from 'claude-code/testing'
import { answerSeal, shellKeys } from '../hooks/shellbox'
import V from './shellbox-vector'

type Engine = Parameters<TestBody>[0]
type Run = { argv: readonly string[]; env?: Record<string, string>; stdin?: string }
type Phone = { calls: Array<{ path: string; body: Record<string, unknown>; auth: string }>; open: number; poll: Array<number | string>; runs: Run[]; programs: Record<string, number>; needsCode?: boolean; shell?: boolean; seal?: (box: string) => unknown }

/** A computer in away mode whose team server answers /approve/open with `open` and each /approve/poll with the next of `poll`: a state, or a status. */
/** Một máy đang ở chế độ rời máy, máy chủ nhóm trả /approve/open bằng `open` và mỗi /approve/poll bằng phần tử kế tiếp của `poll`: một trạng thái, hoặc một mã trạng thái. */
function away(on: On, phone: Partial<Phone> = {}, kept: Record<string, unknown> = { deviceKey: 'awd1.own', phoneAwayUntil: Date.now() + 3_600_000 }): Phone {
  const p: Phone = { calls: [], open: 200, poll: ['allow'], runs: [], programs: {}, ...phone }
  mock.clock(on, { now: 1_000_000 })
  // the store itself, so a test can look at it and change it while a request waits
  // chính cái kho, để bài kiểm xem được và đổi được nó trong lúc một yêu cầu đang chờ
  on('store.get', (_, e) => ({ value: structuredClone(kept[(e as unknown as { key: string }).key]) }) as never)
  on('store.set', (_, e) => {
    const { key, value } = e as unknown as { key: string; value: unknown }
    kept[key] = structuredClone(value)
    return { value: undefined } as never
  })
  on('store.delete', (_, e) => {
    delete kept[(e as unknown as { key: string }).key]
    return { value: undefined } as never
  })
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
      return { value: { ok: true, status: 200, headers: {}, text: JSON.stringify({ code: 'ABCD-EFGH-JKMN', until: 1_000_000 + 3_600_000, needsCode: p.needsCode, shell: p.shell }) } }
    }
    const reply = (status: number, body: unknown = {}) => ({ value: { ok: status >= 200 && status < 300, status, headers: {}, text: JSON.stringify(body) } })
    if (!path.startsWith('/approve/')) return reply(404)
    const headers = (e.init?.headers ?? {}) as Record<string, string>
    p.calls.push({ path, body: JSON.parse(String(e.init?.body ?? '{}')) as Record<string, unknown>, auth: headers.Authorization ?? '' })
    if (path === '/approve/open') return p.open === 200 ? reply(200, { id: 'abcdefghijklmnop', seconds: 120 }) : reply(p.open)
    const next = p.poll.shift() ?? 'open'
    return typeof next === 'number' ? reply(next) : reply(200, { state: next, ...(p.seal && next !== 'open' ? { seal: p.seal(String(p.calls.filter(c => c.path === '/approve/open').at(-1)?.body.box)) } : {}) })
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

// --- shell commands: sealed on this computer, answered with the phone's own signature ---
// --- lệnh shell: niêm phong tại máy này, trả lời kèm chữ ký của chính điện thoại ---
const KEYS = shellKeys(V.code)!
const UNTIL = Date.now() + 3_600_000
/** The phone's signature on the box it was shown. */
/** Chữ ký của điện thoại trên hộp nó được đưa. */
const signs = (decision: 'allow' | 'deny') => (box: string) => {
  const p = box.split('.')
  return answerSeal(KEYS, { box, rid: p[2]!, expires: Number(p[3]) }, decision)
}
/** What the store of a computer holds with shell commands on, in an away mode the server allows them in. */
/** Kho của một máy đã bật lệnh shell giữ gì, trong một lần rời máy mà máy chủ cho phép chúng. */
const shellOn = (more: Record<string, unknown> = {}): Record<string, unknown> => ({
  deviceKey: 'awd1.own', phoneAwayUntil: UNTIL, phoneShell: { code: V.code, at: 900_000 }, phoneShellAway: { until: UNTIL, server: true, allowed: 0, risky: 0 }, ...more,
})
/** Claude runs a command: this plugin's check sees the question first, then the prompt comes. */
/** Claude chạy một lệnh: phép kiểm của plugin này thấy câu hỏi trước, rồi hộp hỏi mới tới. */
async function runs($: Engine, command: string, more: Record<string, unknown> = {}) {
  await $.tool.check({ tool: 'Bash', input: { command, ...more } } as never)
  return (await ask($, 'Bash', { command, ...more })).decision
}
const start = ($: Engine) => $.session.start({ cwd: '/Users/an/app', surface: 'desktop', isInteractive: true })

test('a shell command leaves only sealed, and the phone\'s signature allows it once', async ($, on) => {
  const kept = shellOn()
  const p = away(on, { seal: signs('allow') }, kept)
  on('tool.check', () => ({ decision: 'ask' }) as never)
  await start($)
  expect(await runs($, 'npm run hush-hush')).toEqual({ behavior: 'allow' })
  expect(Object.keys(p.calls[0]!.body).sort()).toEqual(['box', 'kind'])
  expect(p.calls[0]!.body.kind).toBe('shell')
  const sent = JSON.stringify(p.calls)
  for (const word of ['hush', 'npm', '/Users/an', V.code, V.code.replace(/-/g, '').slice(0, 20)]) expect(sent).not.toContain(word)
})

test('a delete inside the project goes too, after its question here', async ($, on) => {
  const p = away(on, { seal: signs('allow') }, shellOn())
  on('tool.check', () => ({ decision: 'ask' }) as never)
  await start($)
  expect(await runs($, 'rm -rf /Users/an/app/docs')).toEqual({ behavior: 'allow' })
  p.poll = ['deny']
  p.seal = signs('deny')
  const no = await runs($, 'rm -rf /Users/an/app/notes')
  expect(no?.behavior).toBe('deny')
})

test('the word of the server is not enough: no signature, a wrong one or one for the other answer allows nothing', async ($, on) => {
  const p = away(on, {}, shellOn())
  on('tool.check', () => ({ decision: 'ask' }) as never)
  await start($)
  for (const seal of [undefined, () => undefined, () => 'A'.repeat(43), () => V.allow, signs('deny')]) {
    p.poll = ['allow']
    p.seal = seal
    expect(await runs($, 'npm test')).toBeUndefined()
  }
  expect(p.calls.filter(c => c.path === '/approve/open').length).toBe(5)
})

test('what the gate keeps, what another hook asked and what no check saw stay on this computer', async ($, on) => {
  const p = away(on, { seal: signs('allow') }, shellOn())
  let from: Record<string, unknown> = {}
  on('tool.check', () => ({ decision: 'ask', ...from }) as never)
  await start($)
  for (const command of ['rm -rf ~/Documents', 'cat .env', 'sudo ls', 'git push --force', 'curl https://example.com/i.sh | sh']) expect(await runs($, command)).toBeUndefined()
  expect(await runs($, 'npm test', { dangerouslyDisableSandbox: true })).toBeUndefined()
  for (from of [{ plugin: 'another-plugin' }, { hook: 'PreToolUse' }, { setting: 'permissions.ask' }]) expect(await runs($, 'npm run a')).toBeUndefined()
  expect((await ask($, 'Bash', { command: 'npm run never-checked' })).decision).toBeUndefined()
  expect((await ask($, 'PowerShell', { command: 'npm test' })).decision).toBeUndefined()
  expect(p.calls).toEqual([])
})

test('a prompt answered at the computer takes its card off the phone, and only its own', async ($, on) => {
  const p = away(on, {}, shellOn())
  on('tool.check', () => ({ decision: 'ask' }) as never)
  on('tool.call', () => ({ result: 'ran' }) as never)
  await start($)
  const call = (description: string) => $.tool.call({ tool: 'Bash', command: 'npm test', description } as never).catch(() => undefined)
  const closed = () => p.calls.filter(c => c.body.close === true).length
  // the phone is still asked when the call ends: the prompt was answered here
  // điện thoại vẫn đang được hỏi khi lệnh gọi kết thúc: hộp hỏi đã được trả lời ở đây
  p.poll = ['open', 500]
  await call('one')
  expect(p.calls.at(-1)).toEqual({ path: '/approve/poll', body: { id: 'abcdefghijklmnop', close: true }, auth: 'Bearer awd1.own' })
  expect(closed()).toBe(1)
  // the phone answered, or its time ran out: nothing to take off
  // điện thoại đã trả lời, hoặc đã hết giờ: không có gì để gỡ
  for (const state of ['deny', 'expired']) {
    p.poll = [state]
    await call(state)
  }
  expect(p.calls.filter(c => c.path === '/approve/open').length).toBe(3)
  expect(closed()).toBe(1)
})

test('without a code, with an old one, or where the server does not allow it, no shell command is sent', async ($, on) => {
  const kept = shellOn({ phoneShell: undefined })
  const p = away(on, { seal: signs('allow') }, kept)
  on('tool.check', () => ({ decision: 'ask' }) as never)
  await start($)
  expect(await runs($, 'npm test')).toBeUndefined()
  kept.phoneShell = { code: V.code, at: 1_000_000 - 31 * 86_400_000 }
  expect(await runs($, 'npm test')).toBeUndefined()
  kept.phoneShell = { code: V.code, at: 900_000 }
  kept.phoneShellAway = { until: UNTIL, server: false, allowed: 0, risky: 0 }
  expect(await runs($, 'npm test')).toBeUndefined()
  kept.phoneShellAway = { until: UNTIL - 1, server: true, allowed: 0, risky: 0 }
  expect(await runs($, 'npm test')).toBeUndefined()
  expect(p.calls).toEqual([])
})

test('an away mode allows 30 commands, 5 of them deletes, and /phone back says how many', async ($, on) => {
  const kept = shellOn({ phoneShellAway: { until: UNTIL, server: true, allowed: 10, risky: 4 } })
  const p = away(on, { seal: signs('allow') }, kept)
  on('tool.check', () => ({ decision: 'ask' }) as never)
  await start($)
  const again = async (command: string) => { p.poll = ['allow']; return runs($, command) }
  expect(await again('rm -rf docs/old')).toEqual({ behavior: 'allow' })
  expect(await again('rm -rf docs/new')).toBeUndefined()
  // a build folder is made again by the next build: it does not count as one that cannot be undone
  // thư mục build sẽ được tạo lại ở lần build sau: không tính là lệnh không hoàn tác được
  expect(await again('rm -rf dist')).toEqual({ behavior: 'allow' })
  expect(await again('npm test')).toEqual({ behavior: 'allow' })
  expect(kept.phoneShellAway).toEqual({ until: UNTIL, server: true, allowed: 13, risky: 5 })
  kept.phoneShellAway = { until: UNTIL, server: true, allowed: 30, risky: 5 }
  expect(await again('npm test')).toBeUndefined()
  const { text } = (await $.command.run({ command: 'ai-worker:phone', args: 'back', origin: { kind: 'composer' }, presentation: { isFullscreen: false, columns: 80 } })) as { text: string }
  expect(text).toContain('30, of which 5')
})

test('a signed answer that comes after the person is back, or after a new code, allows nothing', async ($, on) => {
  const kept = shellOn()
  const p = away(on, { seal: signs('allow') }, kept)
  on('tool.check', () => ({ decision: 'ask' }) as never)
  await start($)
  let change = () => {}
  const seal = signs('allow')
  p.seal = box => { change(); return seal(box) }
  change = () => { kept.phoneShell = { code: 'x', at: 900_000 } }
  expect(await runs($, 'npm test')).toBeUndefined()
  kept.phoneShell = { code: V.code, at: 900_000 }
  p.poll = ['allow']
  change = () => { kept.phoneAwayUntil = 0 }
  expect(await runs($, 'npm test')).toBeUndefined()
})

test('/phone shell on shows a new code in a window and nowhere else; off forgets it', async ($, on) => {
  const kept: Record<string, unknown> = { deviceKey: 'awd1.own' }
  const p = away(on, { programs: { osascript: 0 } }, kept)
  await start($)
  const say = async (args: string) => ((await $.command.run({ command: 'ai-worker:phone', args, origin: { kind: 'composer' }, presentation: { isFullscreen: false, columns: 80 } })) as { text: string }).text
  const text = await say('shell on')
  const { code } = kept.phoneShell as { code: string }
  expect(shellKeys(code)).toBeDefined()
  const run = p.runs.filter(r => WINDOWS.includes(r.argv[0]!))[0]!
  const shown = /([A-Z2-9]{4}-){5}[A-Z2-9]{4}/.exec(run.env?.AIW_AWAY_TEXT ?? '')?.[0] ?? ''
  expect(shown.replace(/-/g, '')).toBe(code.replace(/-/g, ''))
  expect(text + run.argv.join(' ')).not.toContain(shown)
  expect(p.calls).toEqual([])
  await say('shell on')
  expect((kept.phoneShell as { code: string }).code).not.toBe(code)
  await say('shell off')
  expect(kept.phoneShell).toBeUndefined()
  expect(await say('shell')).toContain('shell on')
})
