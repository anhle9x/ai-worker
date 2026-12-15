import type { On } from 'claude-code'
import { expect, mock, test, type TestBody } from 'claude-code/testing'
import { WEB_FILES, servedUrl } from '../hooks/page'

type Engine = Parameters<TestBody>[0]

const URL = 'http://127.0.0.1:43123/gd-dGbZgdW_KMjwyzLUbIEgk8x4Z1IHT/index.html'
const PAGE = '/home/an/.local/share/ai-worker/index.html'

test('only a 127.0.0.1 address with a secret is handed to the browser', () => {
  expect(servedUrl(`${URL}\n`)).toBe(URL)
  expect(servedUrl('')).toBe(undefined)
  expect(servedUrl('http://example.com:43123/gd-dGbZgdW_KMjwyzLUbIEgk8x4Z1IHT/index.html')).toBe(undefined)
  expect(servedUrl('http://127.0.0.1:43123/short/index.html')).toBe(undefined)
  expect(servedUrl('http://127.0.0.1:99999/gd-dGbZgdW_KMjwyzLUbIEgk8x4Z1IHT/index.html')).toBe(undefined)
  expect(servedUrl(`${URL}\nmore`)).toBe(undefined)
  // the server goes with the page, so a new install or update carries it
  // máy chủ đi cùng trang, nên bản cài mới hay bản cập nhật đều mang theo nó
  expect(WEB_FILES).toContain('serve.py')
})

/**
 * A computer of the given system. `served` is what serve.py prints (undefined: python3 is missing).
 * Returns every command the plugin ran.
 */
/** Một máy chạy hệ thống đã cho. `served` là những gì serve.py in ra (undefined: thiếu python3). Trả về mọi lệnh plugin đã chạy. */
function computer(on: On, system: 'Darwin' | 'Linux', served?: string): string[][] {
  const ran: string[][] = []
  mock.clock(on)
  mock.store(on)
  mock.env(on, { HOME: system === 'Linux' ? '/home/an' : '/Users/an' })
  on('command.register', () => ({ value: { command: 'office' } }))
  on('command.run', () => ({ text: 'not the plugin' }))
  on('ui.open', () => ({ value: { isPlaced: true } }))
  on('ui.toast', () => ({ value: undefined }))
  on('session.start', (_, e) => ({ cwd: e.cwd }))
  on('fs.exists', () => ({ value: false }))
  on('fs.write', () => ({ value: undefined }))
  on('fs.list', () => ({ value: [] }) as never)
  on('fs.read', (_, e) => {
    if (e.path.includes('web')) return { value: '' }
    throw new Error('no such file')
  })
  on('http.fetch', () => ({ value: { ok: false, status: 0, headers: {}, text: '' } }))
  on('process.run', (_, e) => {
    ran.push([...e.argv])
    const [cmd] = e.argv
    if (cmd === 'python3' && served === undefined) throw new Error('python3: not found')
    const out = cmd === 'uname' ? `${system}\n` : cmd === 'python3' ? `${served}\n` : ''
    const ok = cmd === 'uname' || cmd === 'python3' || (system === 'Darwin' ? cmd === 'open' : cmd === 'xdg-open')
    return { value: { exitCode: ok ? 0 : 1, stdout: out, stderr: '', isStdoutTruncated: false, isStderrTruncated: false } }
  })
  return ran
}

const me = async ($: Engine) =>
  ((await $.command.run({ command: 'ai-worker:me', args: '', origin: { kind: 'composer' }, presentation: { isFullscreen: false, columns: 80 } })) as { text: string }).text

const opened = (ran: string[][]) => ran.filter(argv => argv[0] === 'open' || argv[0] === 'xdg-open')

test('/me on Linux opens the page over http://127.0.0.1, which the snap Firefox can read', async ($, on) => {
  const ran = computer(on, 'Linux', URL)
  await $.session.start({ cwd: '/', surface: 'desktop', isInteractive: true })
  const before = ran.length
  expect(await me($)).toContain('Opened My sessions')
  const now = ran.slice(before)
  expect(now).toContainEqual(['python3', '/home/an/.local/share/ai-worker/serve.py'])
  expect(opened(now)).toEqual([['xdg-open', URL]])
})

test('/me on Linux without python3, or with an odd answer, opens the file as before', async ($, on) => {
  const ran = computer(on, 'Linux', 'Traceback: something broke')
  await $.session.start({ cwd: '/', surface: 'desktop', isInteractive: true })
  const before = ran.length
  expect(await me($)).toContain('Opened My sessions')
  expect(opened(ran.slice(before)).at(-1)).toEqual(['xdg-open', PAGE])
})

test('/me on a Mac still opens the file and starts no server', async ($, on) => {
  const ran = computer(on, 'Darwin', URL)
  await $.session.start({ cwd: '/', surface: 'desktop', isInteractive: true })
  const before = ran.length
  expect(await me($)).toContain('Opened My sessions')
  const now = ran.slice(before)
  expect(now.some(argv => argv[0] === 'python3')).toBe(false)
  expect(opened(now)).toEqual([['open', '/Users/an/.local/share/ai-worker/index.html']])
})
