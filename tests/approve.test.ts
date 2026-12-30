import { expect, test } from 'claude-code/testing'
import { type PhoneIo, type PlaceIo, approveKind, approvePlace, askKey, askPhone } from '../hooks/approve'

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

/** A computer whose links are `links` and whose folders are `there`; anything else does not exist yet. */
/** Một máy có các liên kết là `links` và các thư mục là `there`; mọi thứ khác chưa có. */
function disk(cwd: string, links: Record<string, string> = {}, home = '/Users/an'): PlaceIo {
  const there = new Set(['/Users/an', '/Users/an/app', '/Users/an/app/src', '/etc', '/Users/an/token-shop', 'C:/Users/an', 'C:/work/app'])
  return { cwd, root: cwd, home, real: async p => links[p] ?? (there.has(p) ? p : undefined) }
}
const APP = '/Users/an/app'

test('a file is told apart as inside or outside the folder Claude works in', async () => {
  const io = disk(APP)
  expect(await approvePlace('Edit', { file_path: `${APP}/src/a.ts` }, io)).toBe('inside')
  expect(await approvePlace('Write', { file_path: 'src/new/deep/b.ts' }, io)).toBe('inside')
  expect(await approvePlace('NotebookEdit', { notebook_path: `${APP}/n.ipynb` }, io)).toBe('inside')
  expect(await approvePlace('Read', { file_path: '/Users/an/other/README.md' }, io)).toBe('outside')
  expect(await approvePlace('Read', { file_path: `${APP}/../other/README.md` }, io)).toBe('outside')
  // a folder whose name only starts the same is another folder
  // thư mục chỉ có tên bắt đầu giống nhau là thư mục khác
  expect(await approvePlace('Read', { file_path: '/Users/an/app-old/a.ts' }, io)).toBe('outside')
  expect(await approvePlace('Glob', { pattern: '**/*.ts' }, io)).toBe('inside')
  expect(await approvePlace('Glob', { pattern: '/etc/*.conf' }, io)).toBe('outside')
  expect(await approvePlace('Grep', { pattern: 'x', path: '/etc' }, io)).toBe('outside')
  // after a cd in a shell, a search with no folder of its own runs where the shell is
  // sau lệnh cd trong shell, lệnh tìm không nêu thư mục chạy ở chỗ của shell
  expect(await approvePlace('Grep', { pattern: 'x' }, { ...io, cwd: '/etc' })).toBe('outside')
  // working in the home folder itself: nothing is inside a project
  // làm việc ngay trong thư mục cá nhân: không có gì nằm trong một dự án
  expect(await approvePlace('Edit', { file_path: '/Users/an/a.txt' }, disk('/Users/an'))).toBe('outside')
  const win = disk('C:\\work\\app', {}, 'C:\\Users\\an')
  expect(await approvePlace('Edit', { file_path: 'C:\\work\\app\\a.ts' }, win)).toBe('inside')
  expect(await approvePlace('Edit', { file_path: 'C:\\other\\a.ts' }, win)).toBe('outside')
})

test('a link is followed: what counts is where it leads', async () => {
  expect(await approvePlace('Read', { file_path: `${APP}/notes.txt` }, disk(APP, { [`${APP}/notes.txt`]: '/etc/hosts' }))).toBe('outside')
  expect(await approvePlace('Read', { file_path: `${APP}/notes.txt` }, disk(APP, { [`${APP}/notes.txt`]: '/Users/an/.ssh/config' }))).toBe('keep')
  expect(await approvePlace('Write', { file_path: `${APP}/out/new.txt` }, disk(APP, { [`${APP}/out`]: '/etc' }))).toBe('outside')
  // the working folder itself reached through a link
  // chính thư mục làm việc được mở qua một liên kết
  expect(await approvePlace('Edit', { file_path: '/tmp/w/a.ts' }, disk('/tmp/w', { '/tmp/w': '/private/tmp/w' }))).toBe('inside')
})

test('a file that may hold a secret, or whose place is not clear, waits at the computer', async () => {
  const io = disk(APP)
  for (const file_path of [`${APP}/.env`, `${APP}/.env.local`, `${APP}/.envrc`, '~/.ssh/config', '/Users/an/.ssh/id_ed25519', '/Users/an/.SSH/config', '/Users/an/.aws/config', '/Users/an/.netrc',
    '/Users/an/Library/Keychains/login.keychain-db', '/srv/server.pem', '/srv/a.pfx', `${APP}/credentials.json`, '//nas/share/a.txt', 'C:a.txt', '', undefined, 42]) {
    expect(await approvePlace('Read', { file_path }, io)).toBe('keep')
  }
  expect(await approvePlace('Glob', { pattern: '**/.env*' }, io)).toBe('keep')
  expect(await approvePlace('Glob', { pattern: '**/../../*' }, io)).toBe('keep')
  expect(await approvePlace('Grep', { pattern: 'x', path: '/Users/an' }, io)).toBe('keep')
  expect(await approvePlace('Grep', { pattern: 'x', path: '/' }, io)).toBe('keep')
  expect(await approvePlace('Read', undefined, io)).toBe('keep')
  expect(await approvePlace('Read', { file_path: `${APP}/a.ts` }, disk(''))).toBe('keep')
  expect(await approvePlace('Read', { file_path: `${APP}/a.ts` }, { ...io, real: async () => { throw new Error('no right to look') } })).toBe('keep')
  // a project whose own name has such a word still works from the phone
  // dự án có tên chứa chữ như vậy vẫn duyệt được từ điện thoại
  expect(await approvePlace('Edit', { file_path: '/Users/an/token-shop/a.ts' }, disk('/Users/an/token-shop'))).toBe('inside')
})

test('only the word for the place is sent with the kind', async () => {
  const s = server([{ status: 200, body: { id: ID } }, { status: 200, body: { state: 'allow' } }])
  expect(await askPhone(s.io, 'read', undefined, 'outside')).toBe('allow')
  expect(s.sent[0]).toEqual({ path: '/approve/open', body: { kind: 'read', place: 'outside' } })
})
