import { expect, test } from 'claude-code/testing'
import { buildHelp, skillLine } from '../hooks/help'
import { claudeCandidate, isClaudeCodeVersion, findHostApp, parseLinuxHost, parseWindowsHost, hasSigningKeys, parseHash, parseSignatureResult, parseManifest, releaseKeys, shouldOfferUpdate, versionOlder, policyIn, autoInstallDue, AUTO_UPDATE_AFTER_MS } from '../hooks/update'
import { WEBHOOK_BACKOFF_FIRST_MS, WEBHOOK_BACKOFF_MAX_MS, backoff, webhookDown, ROUTE_REST_FIRST_MS, ROUTE_REST_MAX_MS, ROUTE_TTL_DEFAULT_MS, ROUTE_TTL_MAX_MS, ROUTE_TTL_MIN_MS, receiverAllowed, receiverOutcome, routeFrom, routeRested, routeTarget } from '../hooks/team'
import { needsRelink, BUSY_MAX_MS, DEVICE_ID_LENGTH, OPEN_MS, PACE_MAX_MS, PACE_MIN_MS, paceFrom, permissionPrompted, REFUSED_FIRST_MS, REFUSED_MAX_MS, buildMachineSummary, parseViewerId, viewerPrograms, deviceKeyIn, refusalAfter, newDeviceId, hardwareMark, parseHardwareId, parseDefaultGateway, parseNeighborMac, parseLocate, placeHintAsked, routerMark, routerMarkAsked, sha256Hex, isLanIp, mergeShare, mergeTeam, parseLanIp, parseSessionFile, readShareConfig, summarySignature, SHARE_WARN_MS, shareProblem, shareWarning, signedInEmail, signInAgain, answerModel, toQuota, quotaForecast, quotaWarning, spanLabel } from '../hooks/team'

const H = 3_600_000
const NOW = 500_000 * H

test('sharing stays off unless IT turns it on, and ~ means home', () => {
  expect(readShareConfig(undefined, '/Users/an').enabled).toBe(false)
  const c = readShareConfig({ enabled: true, name: ' An ', account: 'An@Example.com', folders: '~/Drive/AI/', viewBoard: 'yes' }, '/Users/an')
  expect(c).toEqual({ enabled: true, name: 'An', account: 'an@example.com', folders: ['/Users/an/Drive/AI'], viewBoard: false, webhook: '', ingestKey: '', viewCode: '', ingestHosts: [], routerMark: false })
  const nas = readShareConfig({ folders: ['/Volumes/AI/office/', 'Z:\\office', 'Y:\\', '\\\\nas\\AI', '//nas/AI', ''] }, '/Users/an')
  expect(nas.folders).toEqual(['/Volumes/AI/office', 'Z:\\office', 'Y:\\'])
})

test('only the type of a running subagent leaves the machine, never its task', () => {
  const who = { device: 'device-1', name: 'An', account: 'an@example.com' }
  const open = { jobs: [], now: NOW, seenAt: NOW }
  const m = buildMachineSummary(
    [
      { ...open, subagents: [{ name: 'general-purpose', description: 'Review customer A contract' }, { name: 'Explore', description: 'x' }] },
      { ...open, subagents: [{ name: 'general-purpose', description: 'y' }, { name: 'odd <name>', description: 'z' }, { name: 'Explore (Haiku 4.5)', description: 'w' }, { name: ' leading space', description: 'v' }] },
      { ...open, seenAt: NOW - OPEN_MS - 1, subagents: [{ name: 'planner', description: 'session already closed' }] },
    ],
    undefined, NOW, who,
  )
  expect(m.subagents).toEqual({ 'general-purpose': 2, Explore: 1, 'Explore (Haiku 4.5)': 1 })
  expect(JSON.stringify(m)).not.toContain('contract')
  expect(buildMachineSummary([open], undefined, NOW, who).subagents).toBeUndefined()
})

test('a session file reads back', () => {
  const raw = 'window.__aiWorkerIn && window.__aiWorkerIn("abc", {"jobs":[],"now":1,"seenAt":5});\n'
  expect(parseSessionFile(raw)?.seenAt).toBe(5)
  expect(parseSessionFile('garbage')).toBeUndefined()
})

test('a machine shares counts only, never titles, prompts or files', () => {
  const sessions = [
    { jobs: [{ key: 'k', worker: 'gemini' as const, kind: 'Web research', startedAt: NOW - 10 }], now: NOW, seenAt: NOW - 1000, claudeBusySince: NOW - 5,
      edits: [{ key: 'e', path: '/customers/contract.docx', tool: 'Edit', at: NOW, added: 1, removed: 0, lines: ['+secret'] }],
      activity: [{ at: NOW, kind: 'you' as const, text: 'Quote for customer John Smith' }] },
    { jobs: [], now: NOW, seenAt: NOW - OPEN_MS - 1, asking: true },
  ]
  const m = buildMachineSummary(sessions, { [NOW / H]: { usd: 1, input: 1, output: 1, cacheRead: 0, cacheWrite: 0 } }, NOW, { device: 'device-1', name: 'An', account: 'an@example.com' })
  expect(m.openSessions).toBe(1)
  expect(m.working).toBe(1)
  expect(m.waiting).toBe(0)
  expect(m.tasks[String(Math.floor((NOW - 10) / H))]).toEqual({ gemini: 1, chatgpt: 0, gemma: 0 })
  const text = JSON.stringify(m)
  for (const leak of ['contract.docx', 'John', 'secret', 'Web research']) expect(text.includes(leak)).toBe(false)
  expect(summarySignature({ ...m, updatedAt: 1 })).toBe(summarySignature(m))
})

test('one account on two machines is one row; an old file counts as offline', () => {
  const base = { v: 1, name: 'An', account: 'an@example.com', openSessions: 1, working: 1, waiting: 0, tasks: {} }
  const rows = mergeTeam([
    { ...base, device: 'device-1', updatedAt: NOW, ledger: { 1: { usd: 1, input: 10, output: 0, cacheRead: 0, cacheWrite: 0 } } },
    { ...base, device: 'device-2', updatedAt: NOW - 60 * 60_000, ledger: { 1: { usd: 2, input: 5, output: 0, cacheRead: 0, cacheWrite: 0 } } },
    { ...base, name: 'Binh', account: 'binh@example.com', device: 'device-3', updatedAt: NOW, ledger: {} },
    { hello: 'not ours' },
  ], NOW, 12 * 60_000)
  expect(rows.map(r => r.name)).toEqual(['An', 'Binh'])
  expect(rows[0]!.deviceCount).toBe(2)
  expect(rows[0]!.openSessions).toBe(1)
  expect(rows[0]!.ledger['1']!.usd).toBe(3)
})

test('the webhook adds each machine IP; a nameless machine shows its IP', () => {
  const base = { v: 1, name: 'An', account: 'an@example.com', openSessions: 0, working: 0, waiting: 0, ledger: {}, tasks: {} }
  const rows = mergeTeam([
    { ...base, device: 'device-1', updatedAt: NOW, ip: '192.168.1.20' },
    { ...base, device: 'device-2', updatedAt: NOW, ip: '192.168.1.31' },
    { ...base, name: '', account: '', device: 'device-3', updatedAt: NOW, ip: '192.168.1.45' },
  ], NOW, 12 * 60_000)
  expect(rows.map(r => [r.name, r.ip])).toEqual([['192.168.1.45', ['192.168.1.45']], ['An', ['192.168.1.20', '192.168.1.31']]])
})

test('one account shared by several people keeps a row per person', () => {
  const base = { v: 1, account: 'chung@example.com', openSessions: 0, working: 0, waiting: 0, ledger: {}, tasks: {} }
  const rows = mergeTeam([
    { ...base, name: 'An', device: 'device-1', updatedAt: NOW },
    { ...base, name: 'Binh', device: 'device-2', updatedAt: NOW },
    { ...base, name: 'an', device: 'device-3', updatedAt: NOW },
  ], NOW, 12 * 60_000)
  expect(rows.map(r => [r.name, r.account, r.deviceCount])).toEqual([['An', 'chung@example.com', 2], ['Binh', 'chung@example.com', 1]])
})

test('team settings ship in the package; the machine and the person fill in the rest', () => {
  const shipped = { enabled: true, name: '', account: '', folders: ['/Volumes/AI/office', 'Z:\\office'], viewBoard: false }
  const mine = { enabled: true, name: '', account: '', folders: '', viewBoard: false }
  const c = readShareConfig(mergeShare(shipped, mine, { name: 'Binh', account: 'Binh@Example.com' }), '/Users/b')
  expect(c).toEqual({ enabled: true, name: 'Binh', account: 'binh@example.com', folders: ['/Volumes/AI/office', 'Z:\\office'], viewBoard: false, webhook: '', ingestKey: '', viewCode: '', ingestHosts: [], routerMark: false })
  // the machine's own config wins, and the manager turns xemTong on there
  // config của chính máy thắng, và người quản lý bật xemTong ở đó
  expect(readShareConfig(mergeShare(shipped, { viewBoard: true, folders: '~/thu' }, {}), '/Users/b').folders).toEqual(['/Users/b/thu'])
  // IT can switch one machine off
  // người quản trị có thể tắt một máy
  expect(readShareConfig(mergeShare(shipped, { enabled: false }, {}), '/Users/b').enabled).toBe(false)
  // a general package shares nothing
  // một gói chung thì không chia sẻ gì
  expect(readShareConfig(mergeShare({ enabled: false, folders: '' }, undefined, { name: 'An' }), '/Users/b').enabled).toBe(false)
})

test('a webhook address is kept only when it is one', () => {
  const ok = readShareConfig({ webhook: ' http://192.168.1.10:8787/ ', ingestKey: 'g', viewCode: 'x' }, '/h')
  expect([ok.webhook, ok.ingestKey, ok.viewCode]).toEqual(['http://192.168.1.10:8787', 'g', 'x'])
  expect(readShareConfig({ webhook: 'ftp://x' }, '/h').webhook).toBe('')
  expect(readShareConfig({ webhook: '192.168.1.10' }, '/h').webhook).toBe('')
})

test('the office address reads from Linux, macOS and Windows output', () => {
  expect(parseLanIp('1.1.1.1 via 192.168.1.1 dev eth0 src 192.168.1.25 uid 1000\n    cache\n')).toBe('192.168.1.25')
  expect(parseLanIp('192.168.100.37\n')).toBe('192.168.100.37')
  const win = [
    'IPv4 Route Table',
    'Network Destination        Netmask          Gateway       Interface  Metric',
    '          0.0.0.0          0.0.0.0      192.168.1.1     192.168.1.40     50',
    '          0.0.0.0          0.0.0.0       10.8.0.1        10.8.0.6      25',
  ].join('\r\n')
  expect(parseLanIp(win)).toBe('10.8.0.6')
  expect(parseLanIp('')).toBeUndefined()
  expect(parseLanIp('127.0.0.1')).toBeUndefined()
  expect([isLanIp('192.168.1.300'), isLanIp('169.254.2.2'), isLanIp('<b>x</b>')]).toEqual([false, false, false])
})

test('the board shows each machine its own office address', () => {
  const base = { v: 1, name: 'An', account: 'an@example.com', openSessions: 0, working: 0, waiting: 0, ledger: {}, tasks: {}, ip: '203.0.113.10' }
  const rows = mergeTeam([
    { ...base, device: 'device-1', updatedAt: NOW, lanIp: '192.168.100.37' },
    { ...base, device: 'device-2', updatedAt: NOW, lanIp: 'not an ip' },
    { ...base, name: '', account: '', device: 'device-3', updatedAt: NOW, lanIp: '192.168.100.50' },
  ], NOW, 12 * 60_000)
  expect(rows.map(r => [r.name, r.lanIp, r.ip])).toEqual([
    ['192.168.100.50', ['192.168.100.50'], ['203.0.113.10']],
    ['An', ['192.168.100.37'], ['203.0.113.10']],
  ])
  const m = buildMachineSummary([], undefined, NOW, { device: 'device-1', name: 'An', account: '', lanIp: '192.168.100.37' })
  expect(m.lanIp).toBe('192.168.100.37')
  expect('ipLan' in buildMachineSummary([], undefined, NOW, { device: 'device-1', name: 'An', account: '' })).toBe(false)
})

test('a failed send turns into a warning only after it lasts', () => {
  expect(shareProblem(new Error('webhook 401'))).toContain('refused the key')
  expect(shareProblem(new Error('webhook 502'))).toContain('error 502')
  expect(shareProblem(new Error('timed out'))).toBe('Could not reach the team board server.')
  const fail = { since: 0, error: 'Could not reach the team board server.' }
  expect(shareWarning(undefined, SHARE_WARN_MS * 3)).toBe(undefined)
  expect(shareWarning(fail, SHARE_WARN_MS - 1)).toBe(undefined)
  expect(shareWarning(fail, 15 * 60_000)).toContain('for 15 min')
  expect(shareWarning(fail, 3 * 3_600_000)).toContain('for 3 hours')
  // 409: linked to another email; only an admin ends it, so the text says what to ask for and never that it is normal away
  // 409: gắn với email khác; chỉ quản trị gỡ được, nên câu báo nói cần nhờ gì và không bao giờ nói ở ngoài thì bình thường
  const other = new Error('webhook 409')
  expect(shareProblem(other)).toContain('another email')
  expect(needsRelink(other)).toBe(true)
  expect(needsRelink(new Error('webhook 401'))).toBe(false)
  const linked = shareWarning({ since: 0, error: shareProblem(other), relink: true }, 15 * 60_000)
  expect(linked).toContain('Change email')
  expect(linked).not.toContain('normal')
})

test('the signed-in email comes from Claude settings, and a typed one that differs is kept apart', () => {
  expect(signedInEmail('{"oauthAccount":{"emailAddress":" Lan@Example.com "}}')).toBe('lan@example.com')
  expect(signedInEmail('{"numStartups":3}')).toBe('')
  expect(signedInEmail('{"oauthAccount":{"emailAddress":"khong-phai-email"}}')).toBe('')
  expect(signedInEmail('not json')).toBe('')
  const m = buildMachineSummary([], {}, 0, { device: 'device-1', name: 'Lan', account: 'lan@example.com', enteredAccount: 'lan@example.org' })
  expect(m.account).toBe('lan@example.com')
  expect(m.enteredAccount).toBe('lan@example.org')
  expect('taiKhoanNhap' in buildMachineSummary([], {}, 0, { device: 'device-1', name: 'Lan', account: 'lan@example.com' })).toBe(false)
  const [row] = mergeTeam([{ ...m, ip: '1.2.3.4' }], 0, 60_000)
  expect(row!.enteredAccount).toEqual(['lan@example.org'])
})

test('jobs under way are counted per helper, stale ones dropped', () => {
  const now = 10 * 3_600_000
  const s = {
    seenAt: now, now, jobs: [
      { key: 'a', worker: 'gemma', kind: 'x', startedAt: now - 60_000 },
      { key: 'b', worker: 'chatgpt', kind: 'x', startedAt: now - 60_000, endedAt: now - 1000, ok: true },
      { key: 'c', worker: 'gemini', kind: 'x', startedAt: now - 3_600_000 },
    ],
  }
  const m = buildMachineSummary([s as never], {}, now, { device: 'device-1', name: 'A', account: 'a@x.com' })
  expect(m.delegating).toEqual({ gemini: 0, chatgpt: 0, gemma: 1 })
})

test('open sessions are counted per Claude model, and installed helpers ride along', () => {
  const now = 10 * 3_600_000
  const s = (model?: string) => ({ seenAt: now, now, jobs: [], ...(model ? { model } : {}) })
  const m = buildMachineSummary([s('claude-opus-5-5'), s('claude-opus-5-5'), s('claude-fable-5-1'), s()] as never, {}, now,
    { device: 'device-1', name: 'A', account: 'a@x.com', assistants: { gemma: 'gemma4:26b', chatgpt: true, gemini: false } })
  expect(m.models).toEqual({ 'claude-opus-5-5': 2, 'claude-fable-5-1': 1 })
  expect(m.assistants).toEqual({ gemma: 'gemma4:26b', chatgpt: true, gemini: false })
})

test('the answering model is read from the last line of a helper answer', () => {
  expect(answerModel('Review result...\n\n(model: gpt-6.1-sol)')).toBe('gpt-6.1-sol')
  expect(answerModel('hello\n\n(model: Gemini 3.8 Flash (High))')).toBe('Gemini 3.8 Flash (High)')
  expect(answerModel('an answer with no model line')).toBe(undefined)
})

test('rate-limit windows: kept clean, and the newest reading goes up with the machine', () => {
  const h = toQuota([{ kind: 'five_hour', percentUsed: 23.46, resetsAt: '2026-10-30T15:00:00Z' }, { kind: 'seven_day', percentUsed: 41 }, { kind: 'BAD KIND', percentUsed: 5 }], 1000)
  expect(h).toEqual({ readAt: 1000, windows: [{ kind: 'five_hour', pct: 23.5, resetsAt: Date.parse('2026-10-30T15:00:00Z') }, { kind: 'seven_day', pct: 41 }] })
  expect(toQuota([], 1000)).toBe(undefined)
  const now = Date.parse('2026-10-30T12:00:00Z')
  const base = { jobs: [], now, seenAt: now }
  const old = { readAt: now - 3_600_000, windows: [{ kind: 'five_hour', pct: 10 }] }
  const newer = { readAt: now - 60_000, windows: [{ kind: 'five_hour', pct: 30 }] }
  const who = { device: 'm', name: 'A', account: 'a@x' }
  expect(buildMachineSummary([{ ...base, quota: old }, { ...base, quota: newer }], {}, now, who).quota).toEqual(newer)
  const stale = { readAt: now - 8 * 24 * 3_600_000, windows: [{ kind: 'five_hour', pct: 99 }] }
  expect(buildMachineSummary([{ ...base, quota: stale }], {}, now, who).quota).toBe(undefined)
})

test('quota forecast: running out before the reset, lasting until it, and the cases with nothing to say', () => {
  const now = Date.parse('2026-11-01T12:00:00Z')
  const H = 3_600_000
  // 5-hour window opened 2 h ago, 80% used: 20% more takes 30 min, and the reset is 3 h away
  // cửa sổ 5 giờ mở 2 giờ trước, đã dùng 80%: 20% nữa mất 30 phút, còn lúc đặt lại thì 3 giờ nữa
  expect(quotaForecast({ kind: 'five_hour', pct: 80, resetsAt: now + 3 * H }, now, now)).toEqual({ runsOutAt: now + H / 2 })
  // 80% used with 30 min left: at this pace it reaches 100% only after the reset
  // đã dùng 80% khi còn 30 phút: theo tốc độ này phải sau lúc đặt lại mới tới 100%
  expect(quotaForecast({ kind: 'five_hour', pct: 80, resetsAt: now + H / 2 }, now, now)).toEqual({ lasts: true })
  expect(quotaForecast({ kind: 'seven_day', pct: 90, resetsAt: now + 4 * 24 * H }, now, now)).toEqual({ runsOutAt: now + 8 * H })
  // no reset, a kind with no known length, a full window, the first minutes of a window, a reset further than one window away
  // không có lúc đặt lại, loại không biết độ dài, cửa sổ đã đầy, mấy phút đầu của cửa sổ, lúc đặt lại xa hơn một cửa sổ
  expect(quotaForecast({ kind: 'five_hour', pct: 80 }, now, now)).toBeUndefined()
  expect(quotaForecast({ kind: 'spend_limit', pct: 80, resetsAt: now + H }, now, now)).toBeUndefined()
  expect(quotaForecast({ kind: 'five_hour', pct: 100, resetsAt: now + H }, now, now)).toBeUndefined()
  expect(quotaForecast({ kind: 'five_hour', pct: 80, resetsAt: now + 5 * H - 60_000 }, now, now)).toBeUndefined()
  expect(quotaForecast({ kind: 'five_hour', pct: 80, resetsAt: now + 6 * H }, now, now)).toBeUndefined()
  // an old reading whose moment of running out has passed says nothing
  // số đọc cũ mà lúc hết đã qua thì không nói gì
  expect(quotaForecast({ kind: 'five_hour', pct: 80, resetsAt: now + 3 * H }, now, now + H)).toBeUndefined()
  expect(spanLabel(38 * 60_000)).toBe('38 min')
  expect(spanLabel(130 * 60_000)).toBe('2 h 10 min')
  expect(spanLabel(2 * H)).toBe('2 h')
  expect(spanLabel(28 * H)).toBe('1 d 4 h')
  expect(spanLabel(48 * H)).toBe('2 d')
})

test('rate-limit warning ends with the forecast when there is one', () => {
  const now = Date.parse('2026-11-01T12:00:00Z')
  const H = 3_600_000
  const one = (resetsAt: number) => ({ readAt: now, windows: [{ kind: 'five_hour', pct: 80, resetsAt }] })
  expect(quotaWarning(one(now + 3 * H), now)!.text).toEndWith(' At this pace it runs out in about 30 min, 2 h 30 min before the reset.')
  expect(quotaWarning(one(now + H / 2), now)!.text).toEndWith(' At this pace it lasts until the reset.')
  expect(quotaWarning({ readAt: now, windows: [{ kind: 'spend_limit', pct: 80, resetsAt: now + H }] }, now)!.text).not.toContain('pace')
})

test('rate-limit warning: 80% suggests Sonnet, 95% says it stops, a reset window or Sonnet drops the advice', () => {
  const now = Date.parse('2026-11-01T12:00:00Z')
  const quota = (pct: number, resetsAt = now + 3_600_000) => ({ readAt: now, windows: [{ kind: 'five_hour', pct: 10, resetsAt }, { kind: 'seven_day', pct, resetsAt: resetsAt + 86_400_000 }] })
  expect(quotaWarning(quota(79), now)).toBeUndefined()
  const a = quotaWarning(quota(82), now, 'claude-opus-5-5')!
  expect(a.level).toBe(80)
  expect(a.text).toContain('82% of its 7-day quota')
  expect(a.text).toContain('/model sonnet')
  expect(quotaWarning(quota(82), now, 'claude-sonnet-5-5')!.text).not.toContain('/model')
  const b = quotaWarning(quota(96), now)!
  expect(b.level).toBe(95)
  expect(b.key).not.toBe(a.key)
  // the window already reset: nothing to warn about
  // cửa sổ đã được đặt lại: không có gì để cảnh báo
  expect(quotaWarning(quota(99, now - 90_000_000), now)).toBeUndefined()
  // a reading older than seven days says nothing
  // số đọc cũ hơn bảy ngày không nói lên điều gì
  expect(quotaWarning({ ...quota(99), readAt: now - 8 * 86_400_000 }, now)).toBeUndefined()
})

test('the plugin version rides along with the machine summary', () => {
  const m = buildMachineSummary([], undefined, 1, { device: 'device-a', name: 'An', account: 'a@x', pluginVersion: '0.18.0' })
  expect(m.pluginVersion).toBe('0.18.0')
  expect(buildMachineSummary([], undefined, 1, { device: 'device-a', name: 'An', account: 'a@x' }).pluginVersion).toBeUndefined()
})

const HASH = 'ab'.repeat(32)
test('a manifest is read strictly, and an old signed one cannot be replayed', () => {
  const m = { version: '1.2.0', name: 'ai-worker-1.2.0.zip', sha256: HASH, date: 100 }
  expect(parseManifest(JSON.stringify(m))).toEqual(m)
  expect(parseManifest('{}')).toBeUndefined()
  expect(parseManifest('khong phai json')).toBeUndefined()
  // the file name is fixed by the version: a manifest cannot point anywhere else
  // tên file được cố định theo phiên bản: manifest không thể trỏ tới nơi nào khác
  expect(parseManifest(JSON.stringify({ ...m, name: '../../x.zip' }))).toBeUndefined()
  expect(parseManifest(JSON.stringify({ ...m, sha256: 'x' }))).toBeUndefined()
  expect(shouldOfferUpdate(m, '1.1.0', 50)).toBe(true)
  expect(shouldOfferUpdate(m, '1.2.0', 50)).toBe(false)
  // IT rolling back
  // người quản trị quay lui
  expect(shouldOfferUpdate(m, '1.3.0', 50)).toBe(true)
  // replayed
  // bị phát lại
  expect(shouldOfferUpdate(m, '1.1.0', 101)).toBe(false)
})

test('versions compare part by part as numbers', () => {
  expect(versionOlder('0.50.22', '0.63.1')).toBe(true)
  expect(versionOlder('0.9.0', '0.10.0')).toBe(true)
  expect(versionOlder('0.63.1', '0.63.1')).toBe(false)
  expect(versionOlder('0.64.0', '0.63.1')).toBe(false)
  expect(versionOlder('0.63', '0.63.0')).toBe(false)
  // nothing to compare: never counted as older
  // không có gì để so: không bao giờ tính là cũ hơn
  expect(versionOlder(undefined, '0.63.1')).toBe(false)
  expect(versionOlder('0.63.1', '')).toBe(false)
})

test('the update policy is read from the answer to a send, and a wrong field is dropped', () => {
  expect(policyIn(JSON.stringify({ ok: true, pluginPolicy: { minVersion: '0.63.1', autoUpdate: true } }))).toEqual({ minVersion: '0.63.1', autoUpdate: true })
  expect(policyIn(JSON.stringify({ ok: true, pluginPolicy: null }))).toBeNull()
  expect(policyIn(JSON.stringify({ ok: true }))).toBeUndefined()
  expect(policyIn('not json')).toBeUndefined()
  expect(policyIn(JSON.stringify({ pluginPolicy: { minVersion: '../x', autoUpdate: 'yes' } }))).toEqual({ minVersion: '', autoUpdate: false })
})

test('a new version goes in by itself only when the board allows it, the signature is good and a day has passed', () => {
  const m = { version: '1.2.0', name: 'ai-worker-1.2.0.zip', sha256: HASH, date: 1_000_000 }
  const day = m.date * 1000 + AUTO_UPDATE_AFTER_MS
  const on = { minVersion: '', autoUpdate: true }
  expect(autoInstallDue(m, on, true, day)).toBe(true)
  expect(autoInstallDue(m, on, true, day - 1)).toBe(false)
  expect(autoInstallDue(m, on, false, day)).toBe(false)
  expect(autoInstallDue(m, { minVersion: '', autoUpdate: false }, true, day)).toBe(false)
  expect(autoInstallDue(m, undefined, true, day)).toBe(false)
})

test('the reason a computer is behind travels with its summary only when there is one', () => {
  expect(buildMachineSummary([], undefined, 1, { device: 'device-a', name: 'An', account: 'a@x', updateState: 'installed' }).updateState).toBe('installed')
  expect(buildMachineSummary([], undefined, 1, { device: 'device-a', name: 'An', account: 'a@x' }).updateState).toBeUndefined()
})

test('a bad signature is not the same as a machine too old to check one', () => {
  expect(parseSignatureResult({ exitCode: 0, stdout: 'Good' })).toBe('valid')
  expect(parseSignatureResult({ exitCode: 255, stdout: '', stderr: 'Could not verify signature.' })).toBe('invalid')
  expect(parseSignatureResult({ exitCode: 1, stdout: '', stderr: 'unknown option -- Y' })).toBe('unsupported')
})

test('a release is fetched with the computer\'s own key first, then the shared key', () => {
  const own = 'awd1.k.o.p.r.device-a1.1700000000.sig'
  expect(releaseKeys(own, 'shared')).toEqual([own, 'shared'])
  // no own key yet, or something that is not one: the shared key alone
  // chưa có khoá riêng, hoặc thứ không phải khoá riêng: chỉ khoá chung
  expect(releaseKeys(undefined, 'shared')).toEqual(['shared'])
  expect(releaseKeys('awd1.bad', 'shared')).toEqual(['shared'])
  expect(releaseKeys(42, 'shared')).toEqual(['shared'])
  expect(releaseKeys(own, '')).toEqual([own])
})

test('the hash is read from each tool', () => {
  expect(parseHash(`${HASH}  /a/b.zip`)).toBe(HASH)
  expect(parseHash(`SHA256 hash of x:\r\n${HASH.toUpperCase()}\r\nCertUtil: done`)).toBe(HASH)
  expect(parseHash(`SHA256 hash of x:\n${'ab '.repeat(32)}\n`)).toBe(HASH)
  expect(parseHash('khong co')).toBeUndefined()
})

test('a signers file of comments alone holds no key', () => {
  expect(hasSigningKeys('')).toBe(false)
  expect(hasSigningKeys('# chua co khoa\n\n')).toBe(false)
  expect(hasSigningKeys('# khoa\nai-worker ssh-ed25519 AAAA\n')).toBe(true)
})

test('sha256Hex matches the standard test vectors', () => {
  expect(sha256Hex('')).toBe('e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855')
  expect(sha256Hex('abc')).toBe('ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad')
  expect(sha256Hex('abcdbcdecdefdefgefghfghighijhijkijkljklmklmnlmnomnopnopq')).toBe('248d6a61d20638b8e5c026930c3e6039a33ce45964ff2167f6ecedd419db06c1')
  expect(sha256Hex('na\u00efve caf\u00e9 \u2713')).toBe('23888e71341419cd61548274abb7629c5551f55080d2135bc65841c1edc7b528')
})

test('parseHardwareId reads macOS, Windows and Linux output, and the mark hides the id', () => {
  const mac = '+-o J516sAP  <class IOPlatformExpertDevice>\n    "IOPlatformUUID" = "1A2B3C4D-0000-1111-2222-333344445555"\n'
  expect(parseHardwareId(mac)).toBe('1a2b3c4d-0000-1111-2222-333344445555')
  const win = '\r\nHKEY_LOCAL_MACHINE\\SOFTWARE\\Microsoft\\Cryptography\r\n    MachineGuid    REG_SZ    9f8e7d6c-1111-2222-3333-444455556666\r\n'
  expect(parseHardwareId(win)).toBe('9f8e7d6c-1111-2222-3333-444455556666')
  expect(parseHardwareId('0123456789abcdef0123456789abcdef\n')).toBe('0123456789abcdef0123456789abcdef')
  expect(parseHardwareId('00000000-0000-0000-0000-000000000000')).toBeUndefined()
  expect(parseHardwareId('error')).toBeUndefined()
  const m = hardwareMark('1a2b3c4d-0000-1111-2222-333344445555')
  expect(m).toMatch(/^[0-9a-f]{32}$/)
  expect(m).not.toContain('1a2b3c4d')
  const s = buildMachineSummary([], undefined, 1, { device: 'device-a', name: 'A', account: 'a@b', hardwareMark: m })
  expect(s.hardwareMark).toBe(m)
})

test('the AI Worker Viewer ID is sent only in its shape, and only from where the Viewer is installed', () => {
  expect(parseViewerId('123456789\n')).toBe('123456789')
  expect(parseViewerId(' ab_CD-12 ')).toBe('ab_CD-12')
  for (const bad of ['', '12345', '12 34', '../x', 'abcdefghij1234567', 'error: no id']) expect(parseViewerId(bad)).toBeUndefined()
  expect(viewerPrograms(true, 'C:\\Program Files')).toEqual(['C:\\Program Files\\AIWorkerViewer\\AIWorkerViewer.exe'])
  expect(viewerPrograms(true, '')).toEqual([])
  expect(viewerPrograms(false, '')[0]).toBe('/Applications/AIWorkerViewer.app/Contents/MacOS/AIWorkerViewer')
  expect(buildMachineSummary([], undefined, 1, { device: 'device-a', name: 'A', account: 'a@b', remoteId: '123456789' }).remoteId).toBe('123456789')
  expect(buildMachineSummary([], undefined, 1, { device: 'device-a', name: 'A', account: 'a@b', remoteId: '../x' }).remoteId).toBeUndefined()
  expect('remoteId' in buildMachineSummary([], undefined, 1, { device: 'device-a', name: 'A', account: 'a@b' })).toBe(false)
})

test('parseNeighborMac reads the router MAC of macOS, Linux and Windows, and skips made-up or shared ones', () => {
  // macOS drops the leading 0 of each byte
  // macOS bỏ số 0 đầu mỗi byte
  expect(parseNeighborMac('? (192.168.1.1) at 0:1a:2b:3c:4d:5e on en0 ifscope [ethernet]\n')).toBe('00:1a:2b:3c:4d:5e')
  expect(parseNeighborMac('192.168.1.1 dev wlan0 lladdr 00:1A:2B:3C:4D:5F REACHABLE\n')).toBe('00:1a:2b:3c:4d:5f')
  const win = '\r\nInterface: 192.168.1.5 --- 0x7\r\n  Internet Address      Physical Address      Type\r\n  192.168.1.1           f4-6d-04-aa-bb-cc     động\r\n' // i18n-allow
  expect(parseNeighborMac(win)).toBe('f4:6d:04:aa:bb:cc')
  expect(parseNeighborMac('? (192.168.1.1) at (incomplete) on en0 ifscope [ethernet]\n')).toBeUndefined()
  expect(parseNeighborMac('192.168.1.1 dev wlan0 FAILED\n')).toBeUndefined()
  // made up by the computer itself (Docker, a phone sharing 4G), multicast, VRRP, HSRP, GLBP, VMware, Hyper-V, VirtualBox
  // do chính máy tự đặt (Docker, điện thoại phát 4G), multicast, VRRP, HSRP, GLBP, VMware, Hyper-V, VirtualBox
  for (const mac of ['02:42:ac:11:00:02', 'a6:5c:89:12:34:56', '01:00:5e:00:00:01', '00:00:5e:00:01:01', '00:00:0c:07:ac:01', '00:07:b4:00:01:02',
    '00:50:56:c0:00:08', '00:0c:29:aa:bb:cc', '00:15:5d:01:02:03', '08:00:27:aa:bb:cc', '00:00:00:00:00:00', 'ff:ff:ff:ff:ff:ff']) {
    expect(parseNeighborMac(`192.168.1.1 dev eth0 lladdr ${mac} REACHABLE`)).toBeUndefined()
  }
})

test('the server turns the router mark on or off in its answer; an older server says nothing', () => {
  const ok = (text: string) => ({ status: 200, text })
  expect(routerMarkAsked(ok('{"ok": true, "routerMark": true}'))).toBe(true)
  expect(routerMarkAsked(ok('{"ok": true, "routerMark": false}'))).toBe(false)
  expect(routerMarkAsked(ok('{"ok": true}'))).toBeUndefined()
  expect(routerMarkAsked(ok('{"ok": true, "routerMark": "yes"}'))).toBeUndefined()
  expect(routerMarkAsked(ok('not json'))).toBeUndefined()
  expect(routerMarkAsked({ status: 401, text: '{"routerMark": true}' })).toBeUndefined()
})

test('the location helper gives a province index only, or why not', () => {
  expect(parseLocate('province=1\naccuracy=35\n')).toEqual({ province: 1 })
  expect(parseLocate('province=33\naccuracy=9000')).toEqual({ province: 33 })
  expect(parseLocate('denied\n')).toBe('denied')
  for (const text of ['none\n', 'province=34', 'province=-1', 'province=1.5', 'lat=10.7', '']) expect(parseLocate(text)).toBeUndefined()
  // the server asks for it in its answer; an older one says nothing
  // máy chủ xin nó trong câu trả lời; máy chủ cũ không nói gì
  expect(placeHintAsked({ status: 200, text: '{"placeHint": true}' })).toBe(true)
  expect(placeHintAsked({ status: 200, text: '{"placeHint": false}' })).toBe(false)
  expect(placeHintAsked({ status: 200, text: '{"ok": true}' })).toBeUndefined()
  expect(buildMachineSummary([], undefined, 1, { device: 'device-a', name: 'A', account: 'a@b', placeHint: 1 }).placeHint).toBe(1)
  expect(buildMachineSummary([], undefined, 1, { device: 'device-a', name: 'A', account: 'a@b' }).placeHint).toBeUndefined()
})

test('parseDefaultGateway takes the Windows gateway with the lowest metric', () => {
  const out = 'Network Destination        Netmask          Gateway       Interface  Metric\r\n          0.0.0.0          0.0.0.0      10.0.0.1      10.0.0.7     50\r\n          0.0.0.0          0.0.0.0    192.168.1.1    192.168.1.5     25\r\n'
  expect(parseDefaultGateway(out)).toBe('192.168.1.1')
  expect(parseDefaultGateway('nothing here')).toBeUndefined()
})

test('the router mark is 6 hex, the same for one router, and never the MAC itself', () => {
  const m = routerMark('00:1a:2b:3c:4d:5e')
  expect(m).toMatch(/^[0-9a-f]{6}$/)
  expect(routerMark('00:1a:2b:3c:4d:5e')).toBe(m)
  expect(routerMark('00:1a:2b:3c:4d:5f')).not.toBe(m)
  expect('001a2b3c4d5e').not.toContain(m)
  // off unless the team turns it on in the shipped settings
  // tắt trừ khi nhóm bật trong cấu hình phát kèm
  expect(readShareConfig({}, '/h').routerMark).toBe(false)
  expect(readShareConfig({ routerMark: true }, '/h').routerMark).toBe(true)
  expect(buildMachineSummary([], undefined, 1, { device: 'device-a', name: 'A', account: 'a@b' }).routerMark).toBeUndefined()
  expect(buildMachineSummary([], undefined, 1, { device: 'device-a', name: 'A', account: 'a@b', routerMark: m }).routerMark).toBe(m)
})

test('the app to reopen is the topmost ancestor, and only an app bundle', () => {
  const table = [
    '    1     0 /sbin/launchd',
    '  414     1 /Applications/Claude.app/Contents/MacOS/Claude',
    '  562   414 /Applications/Claude.app/Contents/Helpers/disclaimer',
    '  563   562 /Users/an/Library/Application Support/Claude/claude-code/2.1.321/abc/claude.app/Contents/MacOS/claude',
    '  700     1 /System/Applications/Utilities/Terminal.app/Contents/MacOS/Terminal',
    '  701   700 /usr/bin/login',
    '  702   701 -zsh',
    '  703   702 claude',
    '  800     1 /usr/sbin/cfprefsd',
    '  801   800 claude',
  ].join('\n')
  // the CLI is an app bundle too: the one launchd started is the app, not the nearest
  expect(findHostApp(table, 563)).toEqual({ pid: 414, app: '/Applications/Claude.app' })
  // in a terminal the answer is the terminal: the caller's bundle id check turns it down
  expect(findHostApp(table, 703)).toEqual({ pid: 700, app: '/System/Applications/Utilities/Terminal.app' })
  expect(findHostApp(table, 801)).toBeUndefined()
  expect(findHostApp(table, 999)).toBeUndefined()
  expect(findHostApp('  5  6 a\n  6  5 b', 5)).toBeUndefined()
})

test('the Linux app is read only from a whole answer of the find script', () => {
  expect(parseLinuxHost('226\t/opt/Claude/claude-desktop\t/usr/bin/claude-desktop')).toEqual({ pid: 226, app: '/opt/Claude/claude-desktop', launcher: '/usr/bin/claude-desktop' })
  expect(parseLinuxHost('')).toBeUndefined()
  expect(parseLinuxHost('564')).toBeUndefined()
  expect(parseLinuxHost('226\t/opt/Claude/claude-desktop')).toBeUndefined()
  // never init, and never a command that is not a full path
  expect(parseLinuxHost('1\t/sbin/init\t/sbin/init')).toBeUndefined()
  expect(parseLinuxHost('226\t/opt/Claude/claude-desktop\tclaude-desktop')).toBeUndefined()
})

test('the Windows app is read only from a whole answer of the find script', () => {
  const app = 'C:\\Users\\an\\AppData\\Local\\AnthropicClaude\\app-5.1.0\\claude.exe'
  const stub = 'C:\\Users\\an\\AppData\\Local\\AnthropicClaude\\claude.exe'
  expect(parseWindowsHost(`5516\t${app}\t${stub}\r\n`)).toEqual({ pid: 5516, app, launcher: stub })
  expect(parseWindowsHost('')).toBeUndefined()
  expect(parseWindowsHost(`5516\t${app}`)).toBeUndefined()
  // never the System process, and never a launcher that is not a program on a drive
  expect(parseWindowsHost(`4\t${app}\t${stub}`)).toBeUndefined()
  expect(parseWindowsHost(`5516\t${app}\tclaude.exe`)).toBeUndefined()
  expect(parseWindowsHost(`5516\t${app}\tC:\\x\\run.cmd`)).toBeUndefined()
})

test('only Claude Code itself is asked to take in the updated plugin', () => {
  const store = 'C:\\Users\\an\\AppData\\Local\\Claude-Data\\claude_pzs8sxrjxfjjc\\claude-code\\2.1.330\\9424831ad51c\\claude.exe'
  expect(claudeCandidate(`${store}\r\n`)).toBe(store)
  expect(claudeCandidate('/Users/an/.local/share/claude/versions/2.1.330\n')).toBe('/Users/an/.local/share/claude/versions/2.1.330')
  // never the desktop app's own program, which might open a second window, and never a bare name
  // không bao giờ là chương trình của chính app desktop, thứ có thể mở thêm một cửa sổ, và không bao giờ là một tên trần
  expect(claudeCandidate('C:\\Program Files\\WindowsApps\\Claude_6.28899.6.0_x64__pzs8sxrjxfjjc\\app\\Claude.exe')).toBeUndefined()
  expect(claudeCandidate('C:\\Users\\an\\AppData\\Local\\AnthropicClaude\\app-1.0.0\\claude.exe')).toBeUndefined()
  expect(claudeCandidate('/Applications/Claude.app/Contents/MacOS/Claude')).toBeUndefined()
  expect(claudeCandidate('claude')).toBeUndefined()
  expect(claudeCandidate('')).toBeUndefined()
  expect(isClaudeCodeVersion('2.1.330 (Claude Code)\n')).toBe(true)
  expect(isClaudeCodeVersion('v22.23.4')).toBe(false)
  expect(isClaudeCodeVersion('2.1.330 (Claude Code)\nsomething else')).toBe(false)
})

test('the Store app is opened again only by its own entry in the shell', () => {
  const app = 'C:\\Program Files\\WindowsApps\\Claude_6.28899.6.0_x64__pzs8sxrjxfjjc\\app\\Claude.exe'
  const entry = 'shell:AppsFolder\\Claude_pzs8sxrjxfjjc!Claude'
  expect(parseWindowsHost(`8120\t${app}\t${entry}\r\n`)).toEqual({ pid: 8120, app, launcher: entry })
  // another package family, an entry with something after the app id, or a protocol link are refused
  // họ gói khác, mục có thêm gì sau mã app, hay một liên kết giao thức đều bị từ chối
  expect(parseWindowsHost(`8120\t${app}\tshell:AppsFolder\\Other_pzs8sxrjxfjjc!Claude`)).toBeUndefined()
  expect(parseWindowsHost(`8120\t${app}\t${entry} & calc`)).toBeUndefined()
  expect(parseWindowsHost(`8120\t${app}\tclaude://`)).toBeUndefined()
})

test('a skill is listed by its name and the first sentence of its description', () => {
  expect(skillLine('---\nname: review\ndescription: Look over a change. Use when the user asks.\n---\n# x', 'folder')).toEqual({ name: 'review', about: 'Look over a change' })
  // a quoted description, and a file that names no skill takes its folder's name
  expect(skillLine('---\ndescription: "Turns notes into minutes: decisions first. Use it often."\n---\n', 'notes')).toEqual({ name: 'notes', about: 'Turns notes into minutes: decisions first' })
  expect(skillLine(`---\nname: long\ndescription: ${'word '.repeat(60)}\n---\n`, 'x')!.about.length).toBeLessThan(85)
  // a skill whose file keeps Claude from starting it is marked: the person has to type its name
  expect(skillLine('---\nname: scan\ndescription: Scan it all.\ndisable-model-invocation: true\n---\n', 'x')).toEqual({ name: 'scan', about: 'Scan it all', byNameOnly: true })
  expect(skillLine('# no front matter', 'x')).toBeUndefined()
  expect(skillLine('', 'x')).toBeUndefined()
})

test('the help is a short list: commands, skills in plain words in two groups, and only the helpers this computer has', () => {
  const skills = [{ name: 'handoff', about: 'A long sentence from the file' }, { name: 'make-skill', about: 'x' }, { name: 'tdd', about: 'x' }, { name: 'review', about: 'Look over a change' }, { name: 'improve-codebase-architecture', about: 'x', byNameOnly: true }]
  const base = { title: 'AI Worker', version: '9.9.9', skills, viaMcp: false, sharing: true }
  const all = buildHelp({ ...base, workers: { gemma: 'gemma4:26b', chatgpt: '/bin/codex', gemini: '/bin/agy' } })
  const lines = all.split('\n')
  expect(lines[0]).toBe('AI Worker 9.9.9')
  // every line is a heading, a list item or the closing sentence, and none is cut short
  expect(lines.filter(l => l && !l.startsWith('- ') && !l.endsWith(':') && l !== lines[0] && l !== lines[lines.length - 1])).toEqual([
    'Skills. You do not need to remember the names: say what you need in your own words and Claude picks the right one.',
  ])
  expect(all).not.toContain('…')
  for (const part of [
    '- /me — open My sessions, the page of your sessions, in your browser',
    '- /ai-worker:update — install the newest version',
    '- /ai-worker:help — show this list',
    // a skill the plugin ships is told in plain words, another one by its own description
    '- /ai-worker:handoff — write a handoff note so a new session can carry on',
    '- /ai-worker:tdd — build a feature or fix a bug by writing the test first',
    '- /ai-worker:review — Look over a change',
    // the one skill that will not start by itself says so
    "- /ai-worker:improve-codebase-architecture — find where the code's structure can be made better (runs only when you type its name)",
    '- planner — an assistant that plans a big decision; Claude asks you before calling it',
    '- Gemma, runs on this computer: ready',
    '- ChatGPT: ready',
    '- Gemini: ready, can also make images',
    'Chat content is never sent.',
  ]) {
    expect(all).toContain(part)
  }
  // everyday skills come first, under their own heading; the technical ones follow under theirs
  const at = (text: string) => lines.findIndex(l => l.includes(text))
  expect(at('For everyday work:')).toBeLessThan(at('/ai-worker:handoff'))
  expect(at('/ai-worker:handoff')).toBeLessThan(at('For people who write code'))
  // making a skill from a document is everyday work too, told in plain words
  expect(all).toContain("- /ai-worker:make-skill — turn a document or your team's procedure into a new skill, as a draft you review first")
  expect(at('/ai-worker:make-skill')).toBeLessThan(at('For people who write code'))
  expect(at('For people who write code')).toBeLessThan(at('/ai-worker:tdd'))
  expect(all.match(/runs only when you type its name/g)?.length).toBe(1)
  const bare = buildHelp({ ...base, skills: [], workers: {}, sharing: false })
  expect(bare).toContain('- Gemma, runs on this computer: not installed')
  expect(bare).toContain('- ChatGPT: not installed')
  expect(bare).toContain('- Gemini: not installed')
  expect(bare).not.toContain('can also make images')
  expect(bare).toContain('- none')
  expect(bare).not.toContain('For people who write code')
  expect(bare).toContain('Nothing is sent to a team server.')
  // an ai-workers server hands out ChatGPT and Gemini: the plugin does not claim them
  const mcp = buildHelp({ ...base, workers: { gemma: 'gemma4:26b' }, viaMcp: true })
  expect(mcp).toContain('- ChatGPT, Gemini: set up separately on this computer (ai-workers)')
  expect(mcp).not.toContain('- ChatGPT: ')
  // before the helpers have been looked for, it says so instead of saying none
  expect(buildHelp({ ...base })).toContain('not checked yet')
})

test('what ai-worker stopped leaves the machine as counts by hour, never what it was', () => {
  const who = { device: 'device-1', name: 'An', account: 'an@example.com' }
  const hour = Math.floor((NOW - 20_000) / 3_600_000)
  const blocks = [
    { at: NOW - 60_000, kind: 'secret' as const },
    { at: NOW - 30_000, kind: 'secret' as const },
    { at: NOW - 20_000, kind: 'risky' as const },
    { at: NOW - 30 * 24 * 3_600_000, kind: 'commit' as const },
  ]
  const m = buildMachineSummary([{ jobs: [], now: NOW, seenAt: NOW, blocks }], undefined, NOW, who)
  expect(m.blocks).toEqual({ [hour]: { secret: 2, risky: 1 } })
  expect(buildMachineSummary([{ jobs: [], now: NOW, seenAt: NOW }], undefined, NOW, who).blocks).toBeUndefined()
})

test('a key of its own in the server answer is taken only when it is well formed', () => {
  const key = 'awd1.kid1.org1.pid1.rk1.device-x.1795000000.sig1'
  expect(deviceKeyIn(JSON.stringify({ ok: true, deviceKey: key }))).toBe(key)
  expect(deviceKeyIn(JSON.stringify({ ok: true }))).toBeUndefined()
  expect(deviceKeyIn(JSON.stringify({ ok: true, deviceKey: 'awd1.short' }))).toBeUndefined()
  expect(deviceKeyIn(JSON.stringify({ ok: true, deviceKey: key + '.extra' }))).toBeUndefined()
  expect(deviceKeyIn(JSON.stringify({ ok: true, deviceKey: 'awd1.a.b.c.d.e.f.<script>' }))).toBeUndefined()
  expect(deviceKeyIn('not json')).toBeUndefined()
})

test('a new device id is long enough for a million computers and is one the server takes', () => {
  const ids = new Set<string>()
  for (let i = 0; i < 2000; i++) {
    const id = newDeviceId()
    expect(id).toMatch(/^device-[a-z0-9]{16}$/)
    ids.add(id)
  }
  expect(ids.size).toBe(2000)
  expect(DEVICE_ID_LENGTH).toBeGreaterThanOrEqual(16)
})

test('after the server refuses a send, the plugin waits longer each time, up to 10 minutes', () => {
  const first = refusalAfter(undefined, 1_000)
  expect(first).toEqual({ until: 1_000 + REFUSED_FIRST_MS, wait: REFUSED_FIRST_MS })
  expect(refusalAfter(first, 2_000).wait).toBe(2 * REFUSED_FIRST_MS)
  let r = first
  for (let i = 0; i < 20; i++) r = refusalAfter(r, 0)
  expect(r.wait).toBe(REFUSED_MAX_MS)
  expect(refusalAfter({}, 5).until).toBe(5 + REFUSED_FIRST_MS)
})

test('the plugin keeps the gap between sends the server asks, and comes back when a busy server says', () => {
  const ok = (text: string) => ({ status: 200, headers: {}, text })
  expect(paceFrom(ok('{"ok": true, "minGapMs": 6000}'), NOW)).toEqual({ gapMs: 6000 })
  // an older server, or one that says too little or too much: the default, and never past two minutes
  // máy chủ cũ, hoặc nói quá ít hay quá nhiều: dùng mặc định, và không bao giờ quá hai phút
  expect(paceFrom(ok('{"ok": true}'), NOW)).toEqual({ gapMs: PACE_MIN_MS })
  expect(paceFrom(ok('not json'), NOW)).toEqual({ gapMs: PACE_MIN_MS })
  expect(paceFrom(ok('{"minGapMs": 10}'), NOW)).toEqual({ gapMs: PACE_MIN_MS })
  expect(paceFrom(ok('{"minGapMs": 999999999}'), NOW)).toEqual({ gapMs: PACE_MAX_MS })
  expect(paceFrom(ok('{"minGapMs": "6000"}'), NOW)).toEqual({ gapMs: PACE_MIN_MS })
  // busy: come back when it says, at most ten minutes later; without Retry-After nothing changes
  // bận: quay lại khi nó nói, chậm nhất mười phút sau; không có Retry-After thì không đổi gì
  expect(paceFrom({ status: 503, headers: { 'retry-after': '45' }, text: '{"error":"busy"}' }, NOW)).toEqual({ until: NOW + 45_000 })
  expect(paceFrom({ status: 429, headers: { 'retry-after': '99999' }, text: '' }, NOW)).toEqual({ until: NOW + BUSY_MAX_MS })
  expect(paceFrom({ status: 503, headers: {}, text: '' }, NOW)).toEqual({})
  expect(paceFrom({ status: 503, headers: { 'retry-after': 'soon' }, text: '' }, NOW)).toEqual({})
  expect(paceFrom({ status: 401, headers: { 'retry-after': '45' }, text: '' }, NOW)).toEqual({})
})


test('only a receiver under the webhook\'s own domain, or listed in the package, is trusted with the sends', () => {
  const hook = 'https://aiworker.example.com'
  expect(receiverAllowed('https://ingest.example.com', hook, [])).toBe(true)
  expect(receiverAllowed('https://ingest.example.com:8443', hook, [])).toBe(true)
  expect(receiverAllowed('https://aiworker.example.com:8443', hook, [])).toBe(true)
  // not https, a path, an account, another domain, a look-alike
  // không phải https, có đường dẫn, có tài khoản, tên miền khác, tên giả giống
  expect(receiverAllowed('http://ingest.example.com', hook, [])).toBe(false)
  expect(receiverAllowed('https://ingest.example.com/x', hook, [])).toBe(false)
  expect(receiverAllowed('https://a@ingest.example.com', hook, [])).toBe(false)
  expect(receiverAllowed('https://ingest.other.com', hook, [])).toBe(false)
  expect(receiverAllowed('https://evilexample.com', hook, [])).toBe(false)
  // the package may list another host
  // gói có thể liệt kê máy chủ khác
  expect(receiverAllowed('https://ingest.other.com', hook, ['ingest.other.com'])).toBe(true)
  // a webhook of two labels never opens a whole top-level domain, a plain http webhook or an address none
  // webhook hai nhãn không bao giờ mở cả một tên miền cấp cao, webhook http thường hay địa chỉ IP thì không mở gì
  expect(receiverAllowed('https://ingest.example.com', 'https://example.com', [])).toBe(false)
  expect(receiverAllowed('https://x.com.vn', 'https://congty.com.vn', [])).toBe(false)
  expect(receiverAllowed('https://x.com.vn', 'https://board.com.vn', [])).toBe(false)
  expect(receiverAllowed('https://ingest.congty.com.vn', 'https://board.congty.com.vn', [])).toBe(true)
  expect(receiverAllowed('https://ingest.example.com', 'http://aiworker.example.com', [])).toBe(false)
  expect(receiverAllowed('https://10.0.0.3', 'https://10.0.0.2', [])).toBe(false)
})

test('the route the server gives is kept for a bounded, spread time, and an empty list sends the machine back', () => {
  const hook = 'https://aiworker.example.com'
  const mid = () => 0.5
  expect(routeFrom('{"ok": true}', hook, [], NOW)).toBeUndefined()
  expect(routeFrom('not json', hook, [], NOW)).toBeUndefined()
  expect(routeFrom('{"ingestUrls": []}', hook, [], NOW)).toBeNull()
  expect(routeFrom('{"ingestUrls": ["https://ingest.other.com"]}', hook, [], NOW)).toBeNull()
  expect(routeFrom('{"ingestUrls": ["https://ingest.example.com/", "http://x.example.com"], "ingestTtlMs": 600000}', hook, [], NOW, mid))
    .toEqual({ urls: ['https://ingest.example.com'], until: NOW + 600_000 })
  expect(routeFrom('{"ingestUrls": ["https://ingest.example.com"]}', hook, [], NOW, mid)!.until).toBe(NOW + ROUTE_TTL_DEFAULT_MS)
  expect(routeFrom('{"ingestUrls": ["https://ingest.example.com"], "ingestTtlMs": 1}', hook, [], NOW, mid)!.until).toBe(NOW + ROUTE_TTL_MIN_MS)
  expect(routeFrom('{"ingestUrls": ["https://ingest.example.com"], "ingestTtlMs": 1e12}', hook, [], NOW, mid)!.until).toBe(NOW + ROUTE_TTL_MAX_MS)
  // spread by up to a fifth either way
  // lệch tới một phần năm mỗi phía
  expect(routeFrom('{"ingestUrls": ["https://ingest.example.com"], "ingestTtlMs": 600000}', hook, [], NOW, () => 0)!.until).toBe(NOW + 480_000)
  expect(routeFrom('{"ingestUrls": ["https://ingest.example.com"], "ingestTtlMs": 600000}', hook, [], NOW, () => 1)!.until).toBe(NOW + 720_000)
})

test('the machine sends to the receiver while the route holds, and rests on the webhook after the receiver failed', () => {
  const route = { urls: ['https://ingest.example.com', 'https://ingest2.example.com'], until: NOW + ROUTE_TTL_DEFAULT_MS }
  expect(routeTarget(undefined, NOW)).toBeUndefined()
  expect(routeTarget(route, NOW)).toBe('https://ingest.example.com')
  expect(routeTarget(route, NOW + ROUTE_TTL_DEFAULT_MS)).toBeUndefined()
  const rested = routeRested(route, NOW, () => 0.5)
  expect(rested.rest).toEqual({ until: NOW + ROUTE_REST_FIRST_MS, wait: ROUTE_REST_FIRST_MS })
  expect(routeTarget(rested, NOW + 1)).toBeUndefined()
  expect(routeTarget(rested, NOW + ROUTE_REST_FIRST_MS)).toBe('https://ingest.example.com')
  expect(routeRested(rested, NOW).rest!.wait).toBe(2 * ROUTE_REST_FIRST_MS)
  let r = rested
  for (let i = 0; i < 20; i++) r = routeRested(r, NOW)
  expect(r.rest!.wait).toBe(ROUTE_REST_MAX_MS)
})

test('a busy receiver is waited for, any other failure sends that one to the webhook', () => {
  expect(receiverOutcome({ status: 200 })).toBe('ok')
  expect(receiverOutcome({ status: 503, headers: { 'retry-after': '30' } })).toBe('busy')
  expect(receiverOutcome({ status: 429, headers: { 'retry-after': '5' } })).toBe('busy')
  // no answer, no Retry-After, a key refused there or a path missing: the webhook takes this send, and the key is kept
  // không trả lời, không có Retry-After, khoá bị từ chối ở đó hay đường không có: webhook nhận lần gửi này, và khoá được giữ
  expect(receiverOutcome(undefined)).toBe('fallback')
  expect(receiverOutcome({ status: 503, headers: {} })).toBe('fallback')
  expect(receiverOutcome({ status: 502 })).toBe('fallback')
  expect(receiverOutcome({ status: 401 })).toBe('fallback')
  expect(receiverOutcome({ status: 403 })).toBe('fallback')
  expect(receiverOutcome({ status: 404 })).toBe('fallback')
})

test('the package may list hosts of the receiver', () => {
  expect(readShareConfig({ ingestHosts: ['Ingest.Other.com', 'bad host', 'nodot', 7] }, '/h').ingestHosts).toEqual(['ingest.other.com'])
  expect(readShareConfig({}, '/h').ingestHosts).toEqual([])
})

test('waiting longer each time, spread so a crowd that failed together does not come back together', () => {
  const mid = () => 0.5
  let b = backoff(undefined, NOW, 5_000, 300_000, 0.5, mid)
  expect(b).toEqual({ until: NOW + 5_000, wait: 5_000 })
  b = backoff(b, NOW, 5_000, 300_000, 0.5, mid)
  expect(b.wait).toBe(10_000)
  for (let i = 0; i < 20; i++) b = backoff(b, NOW, 5_000, 300_000, 0.5, mid)
  expect(b.wait).toBe(300_000)
  // spread by up to half either way, the doubling going on from the wait before it was moved
  // lệch tới một nửa mỗi phía, việc gấp đôi tính tiếp từ thời gian chờ trước khi lệch
  expect(backoff(undefined, NOW, 60_000, 600_000, 0.5, () => 0).until).toBe(NOW + 30_000)
  expect(backoff(undefined, NOW, 60_000, 600_000, 0.5, () => 1).until).toBe(NOW + 90_000)
  expect(backoff({ wait: 60_000 }, NOW, 60_000, 600_000, 0.5, () => 0).wait).toBe(120_000)
  // a rest from the receiver is spread too
  // thời gian nghỉ bộ nhận cũng có lệch
  const route = { urls: ['https://ingest.example.com'], until: NOW + ROUTE_TTL_DEFAULT_MS }
  expect(routeRested(route, NOW, () => 0).rest).toEqual({ until: NOW + ROUTE_REST_FIRST_MS / 2, wait: ROUTE_REST_FIRST_MS })
})

test('the webhook is down when it does not answer or answers 5xx without saying when to come back', () => {
  expect(webhookDown(undefined)).toBe(true)
  expect(webhookDown({ status: 0 })).toBe(true)
  expect(webhookDown({ status: 502 })).toBe(true)
  expect(webhookDown({ status: 503, headers: {} })).toBe(true)
  // a busy server that says when is waited for by paceFrom; a refusal or a success is not the webhook being down
  // máy chủ bận có nói khi nào thì đã được paceFrom chờ; từ chối hay thành công không phải là webhook dừng
  expect(webhookDown({ status: 503, headers: { 'retry-after': '40' } })).toBe(false)
  expect(webhookDown({ status: 401 })).toBe(false)
  expect(webhookDown({ status: 200 })).toBe(false)
  expect(WEBHOOK_BACKOFF_FIRST_MS).toBeLessThan(WEBHOOK_BACKOFF_MAX_MS)
})

test('a machine says why its sessions wait, counts per reason, and nothing when no reason is known', () => {
  const open = (more: object) => ({ jobs: [], now: NOW, seenAt: NOW - 1000, ...more })
  const who = { device: 'device-1', name: 'An', account: 'an@example.com' }
  const m = buildMachineSummary([
    open({ asking: true, waitingFor: 'auth' }), open({ asking: true, waitingFor: 'permission' }), open({ asking: true, waitingFor: 'permission' }),
    open({ asking: true, waitingFor: 'question' }), open({ asking: true }),
    // a reason left over on a session no longer waiting, or a word the plugin never writes, is not sent
    open({ waitingFor: 'auth', claudeBusySince: NOW - 5 }), open({ asking: true, waitingFor: 'lunch' }),
  ], undefined, NOW, who)
  expect(m.waiting).toBe(6)
  expect(m.working).toBe(1)
  expect(m.waitingFor).toEqual({ auth: 1, permission: 2, question: 1 })
  // an old session file, with asking alone, sends what it sent before
  expect(buildMachineSummary([open({ asking: true })], undefined, NOW, who).waitingFor).toBeUndefined()
  expect(JSON.stringify(buildMachineSummary([open({ asking: true })], undefined, NOW, who))).not.toContain('waitingFor')
})

test('only a failed login asks for a new sign-in; a permission prompt a hook settled is no wait', () => {
  expect(signInAgain('authentication_failed')).toBe(true)
  expect(signInAgain('cloud_credential_error')).toBe(true)
  for (const e of ['rate_limit', 'overloaded', 'billing_error', 'server_error', undefined, 3]) expect(signInAgain(e)).toBe(false)
  expect(permissionPrompted('Bash', {})).toBe(true)
  expect(permissionPrompted('Bash', undefined)).toBe(true)
  expect(permissionPrompted('Bash', { decision: { behavior: 'allow' } })).toBe(false)
  expect(permissionPrompted('AskUserQuestion', {})).toBe(false)
})
