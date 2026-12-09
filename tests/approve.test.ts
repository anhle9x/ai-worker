import { expect, test } from 'claude-code/testing'
import { type PhoneIo, approveKind, askKey, askPhone } from '../hooks/approve'

test('shell commands and anything unlisted never go to the phone', () => {
  for (const tool of ['Bash', 'PowerShell', 'BashOutput', 'KillShell', 'Task', 'Agent', 'AskUserQuestion', 'ExitPlanMode', 'Skill', '', undefined, 42]) {
    expect(approveKind(tool)).toBeUndefined()
  }
  expect(approveKind('Edit')).toBe('edit')
  expect(approveKind('Write')).toBe('edit')
  expect(approveKind('Read')).toBe('read')
  expect(approveKind('Grep')).toBe('read')
  expect(approveKind('WebFetch')).toBe('web')
})

test('a connected tool that sends, changes or hands work on never goes to the phone', () => {
  for (const tool of ['mcp__gmail__send_message', 'mcp__slack__postMessage', 'mcp__github__create_pull_request', 'mcp__drive__delete-file',
    'mcp__shop__updateProduct', 'mcp__x__run_query', 'mcp__bank__transfer', 'mcp__cal__create_event', 'mcp__term__execCommand']) {
    expect(approveKind(tool)).toBeUndefined()
  }
  // this plugin's own tools: the AI workers and the board
  // công cụ của chính plugin này: nhân viên AI và bảng
  for (const tool of ['mcp__ai-workers__ask_local', 'mcp__ai-workers__get_local_result', 'mcp__ai-worker__office_board', 'mcp__plugin_ai-worker_x__list']) {
    expect(approveKind(tool)).toBeUndefined()
  }
  expect(approveKind('mcp__gmail__search_threads')).toBe('mcp')
  expect(approveKind('mcp__calendar__list_events')).toBe('mcp')
})

test('the ask key tells calls apart by tool and input', () => {
  expect(askKey('Edit', { a: 1 })).toBe(askKey('Edit', { a: 1 }))
  expect(askKey('Edit', { a: 1 })).not.toBe(askKey('Edit', { a: 2 }))
  expect(askKey('Edit', { a: 1 })).not.toBe(askKey('Write', { a: 1 }))
  const loop: Record<string, unknown> = {}
  loop.self = loop
  expect(askKey('Edit', loop)).toBe('Edit\u0000?')
})

/** A pretend team server: each POST gets the next answer, or throws it when it is an Error. */
/** Một máy chủ nhóm giả: mỗi POST nhận câu trả lời kế tiếp, hoặc ném nó ra khi nó là một Error. */
function server(answers: Array<{ status: number; body?: unknown } | Error>, stopped = () => false) {
  const sent: Array<{ path: string; body: Record<string, unknown> }> = []
  let t = 0
  const io: PhoneIo = {
    post: async (path, body) => {
      sent.push({ path, body })
      t += 25_000
      const a = answers.shift()
      if (!a) throw new Error('no more answers')
      if (a instanceof Error) throw a
      return { status: a.status, text: typeof a.body === 'string' ? a.body : JSON.stringify(a.body ?? {}) }
    },
    now: async () => t,
    stopped,
  }
  return { io, sent }
}

const ID = 'abcdefghijklmnop'

test('the phone allows or denies, and only the kind leaves the computer', async () => {
  const allow = server([{ status: 200, body: { id: ID } }, { status: 200, body: { state: 'open' } }, { status: 200, body: { state: 'allow' } }])
  expect(await askPhone(allow.io, 'edit')).toBe('allow')
  expect(allow.sent).toEqual([
    { path: '/approve/open', body: { kind: 'edit' } },
    { path: '/approve/poll', body: { id: ID } },
    { path: '/approve/poll', body: { id: ID } },
  ])
  const deny = server([{ status: 200, body: { id: ID } }, { status: 200, body: { state: 'deny' } }])
  expect(await askPhone(deny.io, 'web')).toBe('deny')
})

test('any trouble leaves the prompt to the computer (fail-open)', async () => {
  const cases: Array<Array<{ status: number; body?: unknown } | Error>> = [
    [new Error('network down')],
    [{ status: 404 }],
    [{ status: 409, body: { error: 'not-away' } }],
    [{ status: 200, body: 'not json' }],
    [{ status: 200, body: { id: 'short' } }],
    [{ status: 200, body: { id: ID } }, new Error('timeout')],
    [{ status: 200, body: { id: ID } }, { status: 404 }],
    [{ status: 200, body: { id: ID } }, { status: 200, body: { state: 'expired' } }],
    [{ status: 200, body: { id: ID } }, { status: 200, body: { state: 'allow-always' } }],
  ]
  for (const answers of cases) expect(await askPhone(server(answers).io, 'read')).toBeUndefined()
})

test('it stops waiting when the time is up or the person is back', async () => {
  const open = Array.from({ length: 20 }, () => ({ status: 200, body: { state: 'open' } }))
  const long = server([{ status: 200, body: { id: ID } }, ...open])
  expect(await askPhone(long.io, 'mcp')).toBeUndefined()
  expect(long.sent.length).toBeLessThan(7)
  let n = 0
  const back = server([{ status: 200, body: { id: ID } }, ...open], () => ++n > 2)
  expect(await askPhone(back.io, 'mcp')).toBeUndefined()
  expect(back.sent.length).toBe(3)
})
