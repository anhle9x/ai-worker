// The team board: what one machine shares into the common folder, and how the
// manager's machine merges every file there. Numbers only: never chat titles,
// prompts, file names or folders. Pure: no `$`.
// Bảng cả team: một máy chia sẻ gì vào thư mục chung, và máy của người
// quản lý gộp mọi file ở đó ra sao. Chỉ có con số: không bao giờ có tiêu đề cuộc trò chuyện,
// lời nhắc, tên file hay thư mục. Hàm thuần: không dùng `$`.
import type { BlockKind, Delegation, Ledger, Spend, TeamState, Quota, WaitReason } from '../types'
import { LEDGER_HOURS } from './edits'
import { tx } from './lang'
import type { UpdateState } from './update'

/** The `chiaSe` block of config.js, as an admin fills it in on each machine. */
/** Khối `chiaSe` của config.js, do người quản trị điền trên từng máy. */
export type ShareConfig = {
  /** This machine writes its summary to the common folder. */
  /** Máy này ghi bản tóm tắt của nó vào thư mục chung. */
  enabled: boolean
  /** Who uses this machine, as the board shows them. */
  /** Ai dùng máy này, như bảng hiển thị họ. */
  name: string
  /** Their Claude account (email): one row per account, however many machines. */
  /** Tài khoản Claude của họ (email): mỗi tài khoản một hàng, dù có bao nhiêu máy. */
  account: string
  /**
   * The common folder: a NAS share mounted on the machine (/Volumes/..., a mapped Z:), or a synced
   * Drive/OneDrive folder. Several paths may be listed (one per system); the first that exists is used.
   */
  /** Thư mục chung: một thư mục NAS được gắn vào máy (/Volumes/..., một ổ Z: đã ánh xạ), hoặc một thư mục Drive/OneDrive đồng bộ. Có thể liệt kê nhiều đường dẫn (mỗi hệ thống một cái); cái đầu tiên tồn tại sẽ được dùng. */
  folders: string[]
  /** This machine reads the whole folder (or the webhook's board) and shows the team board. */
  /** Máy này đọc cả thư mục (hoặc bảng của webhook) và hiện bảng cả team. */
  viewBoard: boolean
  /**
   * A webhook on the team's server (server/webhook.py), e.g. http://192.168.1.10:8788: when set,
   * summaries go there instead of to a folder, and nobody has to mount anything.
   */
  /** Một webhook trên máy chủ của nhóm (server/webhook.py), ví dụ http://192.168.1.10:8788: khi đặt, các bản tóm tắt gửi tới đó thay vì tới thư mục, và không ai phải gắn gì cả. */
  webhook: string
  /** The webhook's key to send with: in every machine's package. */
  /** Khoá của webhook để gửi: có trong gói của mọi máy. */
  ingestKey: string
  /** The webhook's key to read the board with: only on the manager's machine. */
  /** Khoá của webhook để đọc bảng: chỉ có trên máy của người quản lý. */
  viewCode: string
  /** Hosts of the Go receiver this machine may send to besides those under the webhook's own domain (docs/RECEIVER.md, section 4). */
  /** Các máy chủ của bộ nhận Go mà máy này được gửi tới, ngoài các máy chủ dưới chính tên miền của webhook (docs/RECEIVER.vi.md, mục 4). */
  ingestHosts: string[]
  /** Send a 6-hex mark of the router this machine sits behind, so the board knows an office's new IP (off unless the team turns it on). */
  /** Gửi một dấu 6 ký tự hex của router máy đang đứng sau, để bảng nhận ra IP mới của một văn phòng (tắt trừ khi nhóm bật). */
  routerMark: boolean
}

export const SHARE_OFF: ShareConfig = { enabled: false, name: '', account: '', folders: [], viewBoard: false, webhook: '', ingestKey: '', viewCode: '', ingestHosts: [], routerMark: false }

export function readShareConfig(raw: unknown, home: string): ShareConfig {
  const c = (raw && typeof raw === 'object' ? raw : {}) as Record<string, unknown>
  const text = (v: unknown) => (typeof v === 'string' ? v.trim() : '')
  const folders = (Array.isArray(c.folders) ? c.folders : [c.folders])
    .map(v => text(v).replace(/[\\/]+$/, ''))
    // a drive root keeps its separator: Z: alone would mean Z's current folder
    // gốc ổ đĩa giữ dấu phân cách: chỉ Z: sẽ có nghĩa là thư mục hiện tại của Z
    .map(p => (/^[A-Za-z]:$/.test(p) ? `${p}\\` : p))
    .map(p => (p === '~' || p.startsWith('~/') || p.startsWith('~\\') ? home + p.slice(1) : p))
    // a \\server\share path cannot be reached from a plugin: mount the share (or map a drive letter) instead
    // đường dẫn \\server\share không với tới được từ plugin: hãy gắn thư mục chia sẻ (hoặc ánh xạ một ký tự ổ đĩa) thay vào đó
    .filter(p => p && !p.startsWith('\\\\') && !p.startsWith('//'))
  const webhook = /^https?:\/\/[^\s/]+/.test(text(c.webhook)) ? text(c.webhook).replace(/\/+$/, '') : ''
  return {
    enabled: c.enabled === true,
    name: text(c.name),
    account: text(c.account).toLowerCase(),
    folders,
    viewBoard: c.viewBoard === true,
    webhook,
    ingestKey: text(c.ingestKey),
    viewCode: text(c.viewCode),
    ingestHosts: (Array.isArray(c.ingestHosts) ? c.ingestHosts : [])
      .map(v => text(v).toLowerCase())
      .filter(h => /^[a-z0-9.-]+$/.test(h) && h.includes('.')),
    routerMark: c.routerMark === true,
  }
}

/**
 * The sharing settings in force: the package's (the team's NAS), then this machine's config.js,
 * each key only where set; the name and account the installer asked for fill in what neither gives.
 */
/** Thiết lập chia sẻ đang có hiệu lực: của gói (NAS của nhóm), rồi config.js của máy này, mỗi khoá chỉ ở chỗ có đặt; tên và tài khoản mà trình cài đặt hỏi điền vào chỗ cả hai không cho. */
export function mergeShare(shipped: unknown, mine: unknown, person: unknown): Record<string, unknown> {
  const obj = (v: unknown) => (v && typeof v === 'object' ? (v as Record<string, unknown>) : {})
  const set = (o: Record<string, unknown>) =>
    Object.fromEntries(Object.entries(o).filter(([, v]) => v !== undefined && v !== '' && !(Array.isArray(v) && !v.length)))
  const p = obj(person)
  return { ...set({ name: p.name, account: p.account }), ...set(obj(shipped)), ...set(obj(mine)) }
}

export type WorkerCount = { gemini: number; chatgpt: number; gemma: number }

/** One machine's file in the common folder. */
/** File của một máy trong thư mục chung. */
export type MachineSummary = {
  v: 1
  device: string
  name: string
  account: string
  updatedAt: number
  openSessions: number
  working: number
  waiting: number
  /** Why the waiting sessions wait, as counts per reason; only there when one is known, so an old server that does not read it loses nothing. */
  /** Vì sao các phiên đang chờ, đếm theo từng lý do; chỉ có khi biết một lý do, nên máy chủ cũ không đọc trường này cũng không mất gì. */
  waitingFor?: Partial<Record<WaitReason, number>>
  ledger: Ledger
  /** Tasks handed to each worker, by hour since the epoch (UTC). */
  /** Số việc giao cho từng trợ lý, theo giờ kể từ epoch (UTC). */
  tasks: Record<string, WorkerCount>
  /** What ai-worker stopped or put to the person, by hour since the epoch (UTC): counts only, never what it was. */
  /** Những gì ai-worker đã chặn hay đưa người dùng xem, theo giờ kể từ epoch (UTC): chỉ số đếm, không bao giờ là nội dung. */
  blocks?: Record<string, Partial<Record<BlockKind, number>>>
  /** Work handed to ChatGPT, Gemini or Gemma in the last two days, for the server's audit log: lengths, kinds and a salted fingerprint, never the text. Only to a server, never into a common folder. */
  /** Các việc giao cho ChatGPT, Gemini hay Gemma trong hai ngày gần nhất, cho nhật ký của máy chủ: độ dài, loại và dấu vân tay có muối, không bao giờ có chữ. Chỉ gửi máy chủ, không bao giờ ghi vào thư mục chung. */
  delegations?: Delegation[]
  /** The machine's own address on the office network, as it reports it (the webhook adds the address it sees as `ip`). */
  /** Địa chỉ của chính máy trên mạng văn phòng, như nó tự báo (webhook thêm địa chỉ nó thấy thành `ip`). */
  lanIp?: string
  /** The email typed at install when it differs from the account actually signed in (`account`). */
  /** Email gõ lúc cài khi nó khác với tài khoản đang thực sự đăng nhập (`account`). */
  enteredAccount?: string
  /** Tasks each helper is working on right now, across the open sessions (the team office animates them). */
  /** Số việc mỗi trợ lý đang làm ngay lúc này, qua các phiên đang mở (văn phòng của team làm hoạt cảnh cho chúng). */
  delegating?: WorkerCount
  /** Subagents running now, per agent type, e.g. { "general-purpose": 2 }. Never the task they were given. */
  /** Các trợ lý con đang chạy, theo loại, ví dụ { "general-purpose": 2 }. Không bao giờ có việc đã giao cho chúng. */
  subagents?: Record<string, number>
  /** Open sessions per Claude model, e.g. { "claude-opus-5-5": 2 }. */
  /** Số phiên đang mở theo mô hình Claude, ví dụ { "claude-opus-5-5": 2 }. */
  models?: Record<string, number>
  /** Helpers installed on this machine: the Gemma model, and whether ChatGPT (Codex) / Gemini can be reached. */
  /** Các trợ lý cài trên máy này: mô hình Gemma, và liệu có với tới ChatGPT (Codex) / Gemini được không. */
  assistants?: Assistants
  /** The account's rate-limit windows, the latest reading among this machine's sessions. */
  /** Các cửa sổ giới hạn của tài khoản, lần đọc mới nhất trong các phiên của máy này. */
  quota?: Quota
  /** The plugin's version on this machine: the board shows who has not updated. */
  /** Phiên bản plugin trên máy này: bảng hiện ai chưa cập nhật. */
  pluginVersion?: string
  /** Why this computer is not on the newest plugin yet (update.ts, UpdateState); absent when nothing is pending. */
  updateState?: UpdateState
  /** One-way hash of the computer's own hardware id: a reinstalled plugin gets a new `device` but the same mark. */
  /** Dấu phần cứng của máy đã băm một chiều: cài lại plugin có `device` mới nhưng vẫn cùng dấu. */
  hardwareMark?: string
  /** A 6-hex mark of the router this machine sits behind, only when the team turned it on (`routerMark` in the shipped settings). */
  /** Dấu 6 ký tự hex của router máy đang đứng sau, chỉ khi nhóm đã bật (`routerMark` trong cấu hình phát kèm). */
  routerMark?: string
  /** Which of the 34 provinces (server/board/provinces.py) the computer is in, from macOS location through the AI Worker location app, only while the server asks (`PLACE_HINT=1`); never the coordinates. */
  /** Máy đang ở tỉnh nào trong 34 tỉnh (server/board/provinces.py), từ định vị của macOS qua the AI Worker location app, chỉ khi máy chủ xin (`PLACE_HINT=1`); không bao giờ là toạ độ. */
  placeHint?: number
  /** The ID of AI Worker Viewer on this computer, so an admin can open a remote session to it from the Admin page; absent when the Viewer is not installed. */
  /** Mã AI Worker Viewer của máy này, để quản trị mở phiên điều khiển từ xa tới nó từ trang Quản trị; không có khi máy chưa cài Viewer. */
  remoteId?: string
}

/** The rate-limit windows worth keeping from a reading: the known kinds, the percent clamped, the reset as ms. */
/** Các cửa sổ giới hạn đáng giữ từ một lần đọc: các loại đã biết, phần trăm bị chặn trong khoảng, thời điểm đặt lại tính bằng ms. */
export function toQuota(limits: readonly { kind: string; percentUsed: number; resetsAt?: string }[], now: number): Quota | undefined {
  const windows = limits
    .filter(l => typeof l.kind === 'string' && /^[a-z_]{1,30}$/.test(l.kind) && Number.isFinite(l.percentUsed))
    .map(l => {
      const resetsAt = l.resetsAt ? Date.parse(l.resetsAt) : NaN
      return { kind: l.kind, pct: Math.round(Math.min(Math.max(l.percentUsed, 0), 999) * 10) / 10, ...(Number.isFinite(resetsAt) ? { resetsAt } : {}) }
    })
  return windows.length ? { readAt: now, windows } : undefined
}

/** Window names as people read them. */
/** Tên các cửa sổ như người dùng đọc. */
export const QUOTA_WINDOW_LABELS = (): Record<string, string> => ({ five_hour: tx('5-hour'), seven_day: tx('7-day'), seven_day_opus: tx('7-day Opus'), seven_day_sonnet: tx('7-day Sonnet'), spend_limit: tx('spending') })

/** "21:20" today, "21:20 07/11" another day, in the machine's own time zone. */
/** "21:20" nếu là hôm nay, "21:20 07/11" nếu là ngày khác, theo múi giờ của chính máy. */
export function resetLabel(resetsAt: number, now: number): string {
  const d = new Date(resetsAt)
  const p = (n: number) => String(n).padStart(2, '0')
  const timeText = `${p(d.getHours())}:${p(d.getMinutes())}`
  return d.toDateString() === new Date(now).toDateString() ? timeText : `${timeText} ${p(d.getDate())}/${p(d.getMonth() + 1)}`
}

/** How long each kind of window lasts; a kind not listed here (the spending limit) has no known start, so no forecast. */
/** Mỗi loại cửa sổ dài bao lâu; loại không có ở đây (hạn mức chi tiêu) không biết lúc bắt đầu nên không dự báo. */
const QUOTA_WINDOW_MS: Record<string, number> = { five_hour: 5 * 3_600_000, seven_day: 7 * 86_400_000, seven_day_opus: 7 * 86_400_000, seven_day_sonnet: 7 * 86_400_000 }

/**
 * Where a window is heading at its average pace since it opened: `runsOutAt` when that is before the reset, `lasts`
 * when it is not. The window opened one window-length before its reset. Nothing is said for a window without a reset,
 * one already full, one whose first twentieth has not passed (too little to judge a pace from), or a reading whose
 * moment of running out is already behind `now`.
 */
/** Một cửa sổ đang đi về đâu theo tốc độ trung bình từ lúc nó mở: `runsOutAt` khi lúc hết đến trước lúc đặt lại, `lasts` khi không. Cửa sổ mở trước lúc đặt lại đúng một độ dài cửa sổ. Không nói gì với cửa sổ không có lúc đặt lại, cửa sổ đã đầy, cửa sổ chưa qua một phần hai mươi đầu (quá ít để xét tốc độ), hay số đọc mà lúc hết đã nằm sau `now`. */
export function quotaForecast(window: Quota['windows'][number], readAt: number, now: number): { runsOutAt: number } | { lasts: true } | undefined {
  const length = QUOTA_WINDOW_MS[window.kind]
  if (!length || window.resetsAt === undefined || window.pct <= 0 || window.pct >= 100) return undefined
  const elapsed = readAt - (window.resetsAt - length)
  if (elapsed < length / 20 || elapsed > length) return undefined
  const runsOutAt = Math.round(readAt + ((100 - window.pct) / window.pct) * elapsed)
  if (runsOutAt >= window.resetsAt) return { lasts: true }
  return runsOutAt - now >= 60_000 ? { runsOutAt } : undefined
}

/** "38 min", "2 h 10 min", "1 d 4 h": a stretch of time, rounded to what matters at that size. */
/** "38 min", "2 h 10 min", "1 d 4 h": một khoảng thời gian, làm tròn tới mức đáng kể ở cỡ đó. */
export function spanLabel(ms: number): string {
  const minutes = Math.max(1, Math.round(ms / 60_000))
  if (minutes < 60) return tx('{n} min', { n: minutes })
  if (minutes < 24 * 60) return minutes % 60 ? tx('{h} h {n} min', { h: Math.floor(minutes / 60), n: minutes % 60 }) : tx('{h} h', { h: minutes / 60 })
  const hours = Math.round(minutes / 60)
  return hours % 24 ? tx('{d} d {h} h', { d: Math.floor(hours / 24), h: hours % 24 }) : tx('{d} d', { d: hours / 24 })
}

/**
 * The account's fullest window when it is at 80% or more: level 80 (suggest a lighter model) or 95 (about to stop).
 * A window past its reset counts as empty. `key` changes with the level and the window's reset, so a warning
 * hidden or toasted once comes back only when things get worse or a new window fills up.
 */
/** Cửa sổ đầy nhất của tài khoản khi nó ở mức 80% trở lên: mức 80 (gợi ý mô hình nhẹ hơn) hoặc 95 (sắp dừng). Cửa sổ đã qua lúc đặt lại coi như trống. `key` đổi theo mức và lúc đặt lại của cửa sổ, nên một cảnh báo đã ẩn hoặc đã báo chỉ quay lại khi mọi thứ tệ hơn hoặc một cửa sổ mới đầy lên. */
export function quotaWarning(quota: Quota | undefined, now: number, model?: string):
  { level: 80 | 95; key: string; text: string; shortText: string } | undefined {
  if (!quota || now - quota.readAt > QUOTA_MAX_AGE_MS) return undefined
  let worst: Quota['windows'][number] | undefined
  for (const c of quota.windows) {
    if (c.resetsAt !== undefined && c.resetsAt < now) continue
    if (!worst || c.pct > worst.pct) worst = c
  }
  if (!worst || worst.pct < 80) return undefined
  const level = worst.pct >= 95 ? 95 : 80
  const windowLabel = QUOTA_WINDOW_LABELS()[worst.kind] ?? worst.kind
  const resetText = worst.resetsAt !== undefined ? resetLabel(worst.resetsAt, now) : ''
  const pct = `${Math.round(worst.pct)}%`
  // Opus burns the limit fastest; on Sonnet / Haiku there is nothing lighter to suggest
  // Opus tiêu hạn mức nhanh nhất; với Sonnet / Haiku thì không có gì nhẹ hơn để gợi ý
  const isLightModel = !!model && /sonnet|haiku/i.test(model)
  const shortText = resetText
    ? tx('Quota ({window}): {pct} · resets {time}', { window: windowLabel, pct, time: resetText })
    : tx('Quota ({window}): {pct}', { window: windowLabel, pct })
  // where the window is heading: an average pace, so it is said as "at this pace", never as a promise
  // cửa sổ đang đi về đâu: đây là tốc độ trung bình, nên nói "theo tốc độ này", không bao giờ như một lời hứa
  const ahead = quotaForecast(worst, quota.readAt, now)
  const forecast = !ahead ? ''
    : 'lasts' in ahead ? tx(' At this pace it lasts until the reset.')
    : tx(' At this pace it runs out in about {span}, {early} before the reset.', { span: spanLabel(ahead.runsOutAt - now), early: spanLabel(worst.resetsAt! - ahead.runsOutAt) })
  const text = (level === 95
    ? tx('Your Claude account is nearly out of its {window} quota ({pct}): when it runs out you must stop{until}. Save your work{lighter}.', {
        window: windowLabel,
        pct,
        until: resetText ? tx(' until {time}', { time: resetText }) : '',
        lighter: isLightModel ? '' : tx(', and move light work to Sonnet (type /model sonnet)'),
      })
    : tx('Your Claude account has used {pct} of its {window} quota{reset}.{advice}', {
        pct,
        window: windowLabel,
        reset: resetText ? tx(' (resets {time})', { time: resetText }) : '',
        advice: isLightModel ? tx(' Use it sparingly until the reset.') : tx(' Move light work to Sonnet: type /model sonnet.'),
      })) + forecast
  return { level, key: `${worst.kind}:${worst.resetsAt ?? 0}:${level}`, text, shortText }
}

/** A reading older than this says nothing about the account now (the longest window is seven days). */
/** Số đọc cũ hơn mức này không nói gì về tài khoản bây giờ (cửa sổ dài nhất là bảy ngày). */
export const QUOTA_MAX_AGE_MS = 7 * 24 * 3_600_000

export type Assistants = { gemma?: string; chatgpt: boolean; gemini: boolean; chatgptModel?: string; geminiModel?: string }

/** The model named on a helper's answer: ai-workers and the plugin end it with "(model: …)". */
/** Mô hình được nêu trong câu trả lời của một trợ lý: ai-workers và plugin kết thúc nó bằng "(model: …)" hoặc "(mô hình: …)". */
export function answerModel(text: string): string | undefined {
  // the name may carry its own brackets: "Gemini 3.8 Flash (High)"
  // tên có thể có dấu ngoặc riêng: "Gemini 3.8 Flash (High)"
  const m = /\n\((?:mô hình|model): ([^\n]{1,60})\)\s*$/.exec(text) // i18n-allow
  return m?.[1]?.trim()
}

/**
 * Commands that print the address of the interface carrying the default route, tried in turn:
 * Linux `ip route`, macOS `route` + `ipconfig`, Windows `route print`. None sends anything out.
 */
/** Các lệnh in địa chỉ của giao diện mang tuyến mặc định, thử lần lượt: `ip route` của Linux, `route` + `ipconfig` của macOS, `route print` của Windows. Không lệnh nào gửi gì ra ngoài. */
export const LAN_IP_PROBES: string[][] = [
  ['ip', '-4', 'route', 'get', '1.1.1.1'],
  ['sh', '-c', 'ipconfig getifaddr "$(route -n get default 2>/dev/null | awk \'/interface:/{print $2}\')"'],
  ['route', 'print', '-4', '0.0.0.0'],
]

/** Commands that print the computer's own fixed id: macOS, Windows, Linux. Each fails quietly on the others. */
/** Các lệnh in mã cố định của máy: macOS, Windows, Linux. Lệnh nào không thuộc hệ đó thì lặng lẽ thất bại. */
export const HARDWARE_ID_PROBES: string[][] = [
  ['ioreg', '-rd1', '-c', 'IOPlatformExpertDevice'],
  ['reg', 'query', 'HKLM\\SOFTWARE\\Microsoft\\Cryptography', '/v', 'MachineGuid'],
  ['cat', '/etc/machine-id'],
]

/** The id in an ioreg IOPlatformUUID line, a MachineGuid line or /etc/machine-id; lower case. */
/** Mã trong dòng IOPlatformUUID của ioreg, dòng MachineGuid hoặc /etc/machine-id; chữ thường. */
export function parseHardwareId(out: string): string | undefined {
  const mac = /"IOPlatformUUID"\s*=\s*"([0-9A-Fa-f-]{32,36})"/.exec(out)?.[1]
  const win = /MachineGuid\s+REG_SZ\s+([0-9A-Fa-f-]{32,36})/.exec(out)?.[1]
  const linux = /^\s*([0-9a-f]{32})\s*$/.exec(out)?.[1]
  const id = (mac ?? win ?? linux)?.toLowerCase()
  return id && /[1-9a-f]/.test(id) ? id : undefined
}

/**
 * Commands that print the router's MAC on macOS and Linux: the default gateway, then its entry in the neighbour table. Windows has no `sh`:
 * it runs `route print` (parseDefaultGateway) then `arp -a <gateway>`. None sends anything out.
 */
/** Các lệnh in MAC của router trên macOS và Linux: cổng mặc định, rồi dòng của nó trong bảng hàng xóm. Windows không có `sh`: chạy `route print` (parseDefaultGateway) rồi `arp -a <cổng>`. Không lệnh nào gửi gì ra ngoài. */
export const ROUTER_PROBES: string[][] = [
  ['sh', '-c', 'gw=$(route -n get default 2>/dev/null | awk \'/gateway:/{print $2}\'); [ -n "$gw" ] && arp -n "$gw"'],
  ['sh', '-c', 'set -- $(ip -4 route show default 2>/dev/null | head -1); [ "$1" = default ] && [ "$2" = via ] && ip neigh show "$3" dev "$5"'],
]

/** The Windows default gateway in `route print -4 0.0.0.0`, the lowest metric first. */
/** Cổng mặc định của Windows trong `route print -4 0.0.0.0`, metric thấp nhất trước. */
export function parseDefaultGateway(out: string): string | undefined {
  let best: { ip: string; metric: number } | undefined
  for (const m of out.matchAll(/^\s*0\.0\.0\.0\s+0\.0\.0\.0\s+(\d+\.\d+\.\d+\.\d+)\s+\S+\s+(\d+)/gm)) {
    if (!best || Number(m[2]) < best.metric) best = { ip: m[1]!, metric: Number(m[2]) }
  }
  return best?.ip
}

// a MAC shared by several routers or made up by a virtual machine is no mark of one place: VRRP, HSRP, GLBP, VMware, Hyper-V, VirtualBox
// MAC dùng chung cho nhiều router hay do máy ảo đặt ra thì không phải dấu của một nơi: VRRP, HSRP, GLBP, VMware, Hyper-V, VirtualBox
const SHARED_MAC_PREFIXES = ['00:00:5e', '00:00:0c:07:ac', '00:07:b4', '00:50:56', '00:0c:29', '00:05:69', '00:1c:14', '00:15:5d', '08:00:27']

/** The router's MAC in the output of `arp` (macOS, Windows) or `ip neigh` (Linux), lower case with colons; undefined for one the computer made up (the locally administered bit, as Docker and phones sharing 4G use), multicast, or shared. */
/** MAC của router trong kết quả `arp` (macOS, Windows) hay `ip neigh` (Linux), chữ thường, phân cách bằng dấu hai chấm; undefined với MAC do máy tự đặt (bit locally administered, như Docker và điện thoại phát 4G), multicast, hoặc dùng chung. */
export function parseNeighborMac(out: string): string | undefined {
  const m = /(?<![0-9a-f:-])([0-9a-f]{1,2}(?:[:-][0-9a-f]{1,2}){5})(?![0-9a-f:-])/i.exec(out)?.[1]
  if (!m) return undefined
  const mac = m.split(/[:-]/).map(b => b.padStart(2, '0').toLowerCase()).join(':')
  const first = parseInt(mac.slice(0, 2), 16)
  if (first & 0x03 || /^(00:){5}00$/.test(mac) || SHARED_MAC_PREFIXES.some(p => mac.startsWith(p))) return undefined
  return mac
}

/** What the AI Worker location app wrote: the province index, 'denied' when macOS refused, undefined for no reading. */
/** Những gì the AI Worker location app ghi: chỉ số tỉnh, 'denied' khi macOS từ chối, undefined khi không đọc được. */
export function parseLocate(text: string): { province: number } | 'denied' | undefined {
  if (/^denied\s*$/m.test(text)) return 'denied'
  const m = /^province=(\d{1,2})\s*$/m.exec(text)
  const n = m ? Number(m[1]) : NaN
  return Number.isInteger(n) && n >= 0 && n < 34 ? { province: n } : undefined
}

/** Whether the server's answer to a send asks for the province (`PLACE_HINT` on the server); undefined when it says nothing. */
/** Câu trả lời của máy chủ cho một lần gửi có xin tỉnh không (`PLACE_HINT` trên máy chủ); undefined khi không nói gì. */
export function placeHintAsked(r: { status: number; text: string }): boolean | undefined {
  if (r.status < 200 || r.status > 299) return undefined
  try {
    const v = (JSON.parse(r.text) as { placeHint?: unknown }).placeHint
    return typeof v === 'boolean' ? v : undefined
  } catch {
    return undefined
  }
}

/** Whether the server's answer to a send turns the router mark on or off (`ROUTER_MARK` on the server); undefined when it says nothing, as an older server. */
/** Câu trả lời của máy chủ cho một lần gửi có bật hay tắt dấu router không (`ROUTER_MARK` trên máy chủ); undefined khi không nói gì, như máy chủ cũ. */
export function routerMarkAsked(r: { status: number; text: string }): boolean | undefined {
  if (r.status < 200 || r.status > 299) return undefined
  try {
    const v = (JSON.parse(r.text) as { routerMark?: unknown }).routerMark
    return typeof v === 'boolean' ? v : undefined
  } catch {
    return undefined
  }
}

/** What the machine sends instead of the router's MAC: 6 hex of a salted SHA-256. Short on purpose: each mark fits tens of thousands of real MACs, so a home router cannot be looked up from it. */
/** Thứ máy gửi thay cho MAC của router: 6 ký tự hex của SHA-256 có muối. Cố ý ngắn: mỗi dấu ứng với hàng chục nghìn MAC thật, nên không tra ra được router nhà ai. */
export function routerMark(mac: string): string {
  return sha256Hex(`ai-worker-router-mark|${mac}`).slice(0, 6)
}

/** What the machine sends instead of its id: the first 32 hex of a salted SHA-256, so the id cannot be read back. */
/** Thứ máy gửi thay cho mã gốc: 32 ký tự hex đầu của SHA-256 có muối, không đọc ngược ra mã được. */
export function hardwareMark(id: string): string {
  return sha256Hex(`ai-worker-hardware-mark|${id}`).slice(0, 32)
}

/** The shape of an AI Worker Viewer ID the server keeps (server/board/devices.py, clean_payload). */
/** Dạng mã AI Worker Viewer mà máy chủ giữ (server/board/devices.py, clean_payload). */
export const REMOTE_ID_RE = /^[A-Za-z0-9_-]{6,16}$/

/** Where AI Worker Viewer is installed on each system, the first that exists is asked for its ID; programFiles is %ProgramFiles% on Windows, '' elsewhere. */
/** Nơi cài AI Worker Viewer trên từng hệ, chương trình đầu tiên có thật sẽ được hỏi mã; programFiles là %ProgramFiles% trên Windows, '' ở hệ khác. */
export function viewerPrograms(windows: boolean, programFiles: string): string[] {
  if (windows) return programFiles ? [`${programFiles}\\AIWorkerViewer\\AIWorkerViewer.exe`] : []
  return ['/Applications/AIWorkerViewer.app/Contents/MacOS/AIWorkerViewer', '/usr/bin/aiworkerviewer', '/usr/share/aiworkerviewer/aiworkerviewer']
}

/** The ID in what `--get-id` printed, or undefined when it is not one. */
/** Mã trong thứ `--get-id` in ra, hoặc undefined khi đó không phải mã. */
export function parseViewerId(out: string): string | undefined {
  const id = out.trim()
  return REMOTE_ID_RE.test(id) ? id : undefined
}

/** SHA-256 of a string's UTF-8 bytes, or of the bytes given, in hex. Plain code: the plugin engine has no crypto module. */
/** SHA-256 của chuỗi (byte UTF-8), hoặc của các byte đưa vào, dạng hex. Viết tay vì engine plugin không có thư viện mã hoá. */
export function sha256Hex(text: string | Uint8Array): string {
  const bytes = Array.from(typeof text === 'string' ? new TextEncoder().encode(text) : text)
  const bits = bytes.length * 8
  bytes.push(0x80)
  while (bytes.length % 64 !== 56) bytes.push(0)
  for (let i = 7; i >= 0; i--) bytes.push(i >= 4 ? 0 : (bits >>> (i * 8)) & 0xff)
  const k = [
    0x428a2f98, 0x71374491, 0xb5c0fbcf, 0xe9b5dba5, 0x3956c25b, 0x59f111f1, 0x923f82a4, 0xab1c5ed5, 0xd807aa98, 0x12835b01, 0x243185be, 0x550c7dc3,
    0x72be5d74, 0x80deb1fe, 0x9bdc06a7, 0xc19bf174, 0xe49b69c1, 0xefbe4786, 0x0fc19dc6, 0x240ca1cc, 0x2de92c6f, 0x4a7484aa, 0x5cb0a9dc, 0x76f988da,
    0x983e5152, 0xa831c66d, 0xb00327c8, 0xbf597fc7, 0xc6e00bf3, 0xd5a79147, 0x06ca6351, 0x14292967, 0x27b70a85, 0x2e1b2138, 0x4d2c6dfc, 0x53380d13,
    0x650a7354, 0x766a0abb, 0x81c2c92e, 0x92722c85, 0xa2bfe8a1, 0xa81a664b, 0xc24b8b70, 0xc76c51a3, 0xd192e819, 0xd6990624, 0xf40e3585, 0x106aa070,
    0x19a4c116, 0x1e376c08, 0x2748774c, 0x34b0bcb5, 0x391c0cb3, 0x4ed8aa4a, 0x5b9cca4f, 0x682e6ff3, 0x748f82ee, 0x78a5636f, 0x84c87814, 0x8cc70208,
    0x90befffa, 0xa4506ceb, 0xbef9a3f7, 0xc67178f2,
  ]
  const h: [number, number, number, number, number, number, number, number] = [0x6a09e667, 0xbb67ae85, 0x3c6ef372, 0xa54ff53a, 0x510e527f, 0x9b05688c, 0x1f83d9ab, 0x5be0cd19]
  const rotr = (x: number, n: number) => (x >>> n) | (x << (32 - n))
  const w = new Array<number>(64)
  for (let off = 0; off < bytes.length; off += 64) {
    // every index below is in range (bytes is padded to whole 64-byte blocks), hence the `!`
    // mọi chỉ số dưới đây đều nằm trong mảng (bytes đã đệm đủ khối 64 byte), nên dùng `!`
    for (let i = 0; i < 16; i++) {
      const p = off + 4 * i
      w[i] = (bytes[p]! << 24) | (bytes[p + 1]! << 16) | (bytes[p + 2]! << 8) | bytes[p + 3]!
    }
    for (let i = 16; i < 64; i++) {
      const x = w[i - 15]!
      const y = w[i - 2]!
      const s0 = rotr(x, 7) ^ rotr(x, 18) ^ (x >>> 3)
      const s1 = rotr(y, 17) ^ rotr(y, 19) ^ (y >>> 10)
      w[i] = (w[i - 16]! + s0 + w[i - 7]! + s1) | 0
    }
    let [a, b, c, d, e, f, g, hh] = h
    for (let i = 0; i < 64; i++) {
      const t1 = (hh + (rotr(e, 6) ^ rotr(e, 11) ^ rotr(e, 25)) + ((e & f) ^ (~e & g)) + k[i]! + w[i]!) | 0
      const t2 = ((rotr(a, 2) ^ rotr(a, 13) ^ rotr(a, 22)) + ((a & b) ^ (a & c) ^ (b & c))) | 0
      hh = g; g = f; f = e; e = (d + t1) | 0; d = c; c = b; b = a; a = (t1 + t2) | 0
    }
    h[0] = (h[0] + a) | 0; h[1] = (h[1] + b) | 0; h[2] = (h[2] + c) | 0; h[3] = (h[3] + d) | 0
    h[4] = (h[4] + e) | 0; h[5] = (h[5] + f) | 0; h[6] = (h[6] + g) | 0; h[7] = (h[7] + hh) | 0
  }
  return h.map(x => (x >>> 0).toString(16).padStart(8, '0')).join('')
}

const IPV4 = /^(\d{1,3})\.(\d{1,3})\.(\d{1,3})\.(\d{1,3})$/

/** A usable IPv4 address: four parts under 256, not loopback, link-local or unset. */
/** Một địa chỉ IPv4 dùng được: bốn phần dưới 256, không phải loopback, link-local hay chưa đặt. */
export function isLanIp(ip: unknown): ip is string {
  const m = typeof ip === 'string' ? IPV4.exec(ip) : null
  if (!m || m.slice(1).some(p => Number(p) > 255)) return false
  return !/^(127\.|169\.254\.|0\.)/.test(ip as string)
}

/** The office address from any probe's output, or undefined. */
/** Địa chỉ văn phòng từ kết quả của bất kỳ lệnh dò nào, hoặc undefined. */
export function parseLanIp(out: string): string | undefined {
  const src = /\bsrc (\d+\.\d+\.\d+\.\d+)/.exec(out)?.[1]
  if (isLanIp(src)) return src
  // Windows: "0.0.0.0  0.0.0.0  <gateway>  <interface>  <metric>"; the lowest metric wins
  // Windows: "0.0.0.0  0.0.0.0  <gateway>  <interface>  <metric>"; metric thấp nhất thắng
  let best: { ip: string; metric: number } | undefined
  for (const m of out.matchAll(/^\s*0\.0\.0\.0\s+0\.0\.0\.0\s+\S+\s+(\d+\.\d+\.\d+\.\d+)\s+(\d+)/gm)) {
    if (isLanIp(m[1]) && (!best || Number(m[2]) < best.metric)) best = { ip: m[1], metric: Number(m[2]) }
  }
  if (best) return best.ip
  const bare = out.trim()
  return isLanIp(bare) ? bare : undefined
}

/** A session is open while its heartbeat (every 30 s) is this recent; the page uses the same rule. */
/** Một phiên đang mở khi nhịp tim của nó (mỗi 30 giây) gần đây đến mức này; trang dùng cùng quy tắc. */
export const OPEN_MS = 2 * 60 * 1000

/** Reads `window.__aiWorkerIn("id", {...});` back into the session's state; undefined if broken. */
/** Đọc ngược `window.__aiWorkerIn("id", {...});` thành trạng thái của phiên; undefined nếu hỏng. */
export function parseSessionFile(raw: string): (TeamState & { seenAt?: number; updatedAt?: number }) | undefined {
  const start = raw.indexOf(', {')
  const end = raw.lastIndexOf(');')
  if (start < 0 || end < start) return undefined
  try {
    return JSON.parse(raw.slice(start + 2, end))
  } catch {
    return undefined
  }
}

/** The reasons a session may wait for, the only words that leave this machine about it. */
/** Các lý do một phiên có thể chờ, những chữ duy nhất về chuyện đó rời khỏi máy này. */
export const WAIT_REASONS: readonly WaitReason[] = ['permission', 'question', 'auth']

/** The API errors that only a new sign-in clears: the Claude account's login, or the cloud provider's credentials. */
/** Các lỗi API chỉ đăng nhập lại mới hết: đăng nhập tài khoản Claude, hoặc thông tin đăng nhập của nhà cung cấp đám mây. */
const SIGN_IN_ERRORS = new Set(['authentication_failed', 'cloud_credential_error'])
export const signInAgain = (error: unknown): boolean => typeof error === 'string' && SIGN_IN_ERRORS.has(error)

/** Whether a PermissionRequest puts a prompt to the person: not when a hook already decided it, not for a question (counted apart). */
/** PermissionRequest có đưa hộp hỏi tới người dùng không: không khi một hook đã quyết, không với một câu hỏi (được đếm riêng). */
export function permissionPrompted(tool: unknown, done: unknown): boolean {
  if (tool === 'AskUserQuestion') return false
  return !(done && typeof done === 'object' && (done as { decision?: unknown }).decision !== undefined)
}

/** This machine's numbers, from its session files and its hourly ledger. */
/** Số liệu của máy này, từ các file phiên và sổ theo giờ của nó. */
/** A helper's job older than this without an end is taken as abandoned. */
/** Việc của một trợ lý cũ hơn mức này mà không có kết thúc thì coi là bị bỏ dở. */
const BUSY_MS = 15 * 60_000

export function buildMachineSummary(
  sessions: readonly (TeamState & { seenAt?: number })[],
  ledger: Ledger | undefined,
  now: number,
  who: { device: string; name: string; account: string; lanIp?: string; enteredAccount?: string; assistants?: Assistants; pluginVersion?: string; updateState?: UpdateState; hardwareMark?: string; routerMark?: string; placeHint?: number; remoteId?: string },
  delegations: readonly Delegation[] = [],
): MachineSummary {
  const fromHour = Math.floor(now / 3_600_000) - LEDGER_HOURS
  const tasks: Record<string, WorkerCount> = {}
  const blocks: Record<string, Partial<Record<BlockKind, number>>> = {}
  let openSessions = 0
  let working = 0
  let waiting = 0
  const waitingFor: Partial<Record<WaitReason, number>> = {}
  const delegating: WorkerCount = { gemini: 0, chatgpt: 0, gemma: 0 }
  const models: Record<string, number> = {}
  const subagents: Record<string, number> = {}
  let quota: Quota | undefined
  for (const s of sessions) {
    if (s.quota && now - s.quota.readAt < QUOTA_MAX_AGE_MS && (!quota || s.quota.readAt > quota.readAt)) quota = s.quota
    if (s.seenAt && now - s.seenAt < OPEN_MS) {
      openSessions++
      if (typeof s.model === 'string' && s.model) models[s.model] = (models[s.model] ?? 0) + 1
      for (const a of s.subagents ?? []) if (/^[A-Za-z0-9:_.-][A-Za-z0-9:_. ()-]{0,39}$/.test(a.name)) subagents[a.name] = (subagents[a.name] ?? 0) + 1
      if (s.asking) {
        waiting++
        if (s.waitingFor && WAIT_REASONS.includes(s.waitingFor)) waitingFor[s.waitingFor] = (waitingFor[s.waitingFor] ?? 0) + 1
      } else if (s.claudeBusySince) working++
      // a job left open by a session that crashed stops counting after a while
      // một việc bị bỏ dở bởi phiên đã sập thì sau một lúc thôi không được tính
      for (const j of s.jobs ?? []) if (j.worker !== 'claude' && j.endedAt === undefined && now - j.startedAt < BUSY_MS) delegating[j.worker]++
    }
    for (const b of s.blocks ?? []) {
      const hour = Math.floor(b.at / 3_600_000)
      if (hour <= fromHour) continue
      const c = (blocks[hour] ??= {})
      c[b.kind] = (c[b.kind] ?? 0) + 1
    }
    for (const j of s.jobs ?? []) {
      if (j.worker === 'claude') continue
      const hour = Math.floor(j.startedAt / 3_600_000)
      if (hour <= fromHour) continue
      const c = (tasks[hour] ??= { gemini: 0, chatgpt: 0, gemma: 0 })
      c[j.worker]++
    }
  }
  const { lanIp, enteredAccount, assistants, pluginVersion, updateState, hardwareMark, routerMark, placeHint, remoteId, ...id } = who
  return {
    v: 1, ...id, ...(lanIp ? { lanIp } : {}), ...(enteredAccount ? { enteredAccount } : {}), ...(assistants ? { assistants } : {}), ...(quota ? { quota } : {}),
    ...(pluginVersion ? { pluginVersion } : {}),
    ...(updateState ? { updateState } : {}),
    ...(hardwareMark ? { hardwareMark } : {}),
    ...(routerMark ? { routerMark } : {}),
    ...(placeHint !== undefined ? { placeHint } : {}),
    ...(remoteId && REMOTE_ID_RE.test(remoteId) ? { remoteId } : {}),
    ...(Object.keys(subagents).length ? { subagents } : {}),
    ...(Object.keys(waitingFor).length ? { waitingFor } : {}),
    ...(Object.keys(blocks).length ? { blocks } : {}),
    ...(delegations.length ? { delegations: [...delegations] } : {}),
    updatedAt: now, openSessions, working, waiting, delegating, models, ledger: ledger ?? {}, tasks,
  }
}

/** The same summary ignoring when it was written: rewrite the shared file only when this changes. */
/** Cùng bản tóm tắt đó bỏ qua lúc nó được ghi: chỉ ghi lại file chung khi cái này đổi. */
/** Letters a device id is made of, and how many follow `device-`: 36^16 ids, so a million computers do not meet by chance. */
/** Các ký tự làm nên mã máy, và số ký tự sau `device-`: 36^16 mã, nên một triệu máy không tình cờ trùng nhau. */
const DEVICE_ID_CHARS = 'abcdefghijklmnopqrstuvwxyz0123456789'
export const DEVICE_ID_LENGTH = 16

/** A new random device id, from the engine's secure randomness when it has one (as the connector makes it). */
/** Một mã máy ngẫu nhiên mới, lấy từ nguồn ngẫu nhiên an toàn của engine khi có (như bộ nối tạo). */
export function newDeviceId(random: () => number = Math.random): string {
  const bytes = new Uint8Array(DEVICE_ID_LENGTH)
  const c = (globalThis as { crypto?: { getRandomValues?: (a: Uint8Array) => Uint8Array } }).crypto
  if (c?.getRandomValues) c.getRandomValues(bytes)
  else for (let i = 0; i < bytes.length; i++) bytes[i] = Math.floor(random() * 256)
  return 'device-' + Array.from(bytes, b => DEVICE_ID_CHARS[b % DEVICE_ID_CHARS.length]).join('')
}

/** The computer's own key in the server's answer to a send, when there is one: only a well-formed `awd1.` key is taken. */
/** Khoá riêng của máy trong câu trả lời của máy chủ cho một lần gửi, nếu có: chỉ nhận khoá `awd1.` đúng dạng. */
/** The first wait after the server refuses a send, and the longest: the wait doubles each time in between. */
/** Thời gian chờ đầu tiên sau khi máy chủ từ chối một lần gửi, và lâu nhất: ở giữa, mỗi lần chờ gấp đôi. */
export const REFUSED_FIRST_MS = 30_000
export const REFUSED_MAX_MS = 10 * 60_000

/** When to send again after a refusal, given the wait before it (none after a send that went through). */
/** Khi nào gửi lại sau một lần bị từ chối, biết thời gian chờ trước đó (không có sau một lần gửi thành công). */
export function refusalAfter(previous: { wait?: number } | undefined, now: number): { until: number; wait: number } {
  return backoff(previous, now, REFUSED_FIRST_MS, REFUSED_MAX_MS)
}

/**
 * Waiting longer each time something fails: `first` the first time, doubled after each failure up to `max`. With a `spread` of 0.5 the
 * wait used is moved by up to half either way at random, so many computers that failed together do not all try again together; the
 * doubling goes on from the wait before it was moved.
 */
/** Chờ lâu dần mỗi lần một việc hỏng: `first` lần đầu, gấp đôi sau mỗi lần hỏng tới `max`. Với `spread` 0,5 thời gian chờ dùng thật lệch ngẫu nhiên tới một nửa mỗi phía, để nhiều máy cùng hỏng một lúc không cùng thử lại một lúc; việc gấp đôi tính tiếp từ thời gian chờ trước khi lệch. */
export function backoff(previous: { wait?: number } | undefined, now: number, first: number, max: number, spread = 0, random: () => number = Math.random): { until: number; wait: number } {
  const wait = Math.min(max, previous?.wait ? previous.wait * 2 : first)
  return { until: now + Math.round(wait * (1 - spread + 2 * spread * random())), wait }
}

/** The gap between sends the plugin keeps by default, and the longest a server may ask (as its INGEST_MIN_GAP_MS allows). */
/** Khoảng cách giữa hai lần gửi plugin giữ theo mặc định, và dài nhất máy chủ được dặn (như INGEST_MIN_GAP_MS của nó cho phép). */
export const PACE_MIN_MS = 2_000
export const PACE_MAX_MS = 120_000
/** The longest a "busy, come back later" is obeyed, whatever Retry-After says. */
/** Thời gian lâu nhất tuân theo một lần "bận, quay lại sau", dù Retry-After nói gì. */
export const BUSY_MAX_MS = 10 * 60_000

/** What the server's answer to a send asks of the next ones: after a 200, the gap between sends (`minGapMs`, longer from a busy receiver; the default when it says nothing); after 429 or 503 with `Retry-After`, no send before `until`. */
/** Câu trả lời của máy chủ cho một lần gửi dặn gì cho các lần sau: sau 200, khoảng cách giữa hai lần gửi (`minGapMs`, bộ nhận đang bận sẽ kéo dài nó; mặc định khi không nói gì); sau 429 hay 503 kèm `Retry-After`, không gửi trước `until`. */
export function paceFrom(r: { status: number; headers?: Record<string, string>; text: string }, now: number): { gapMs?: number; until?: number } {
  if (r.status === 429 || r.status === 503) {
    const seconds = Number(r.headers?.['retry-after'])
    return Number.isFinite(seconds) && seconds > 0 ? { until: now + Math.min(seconds * 1000, BUSY_MAX_MS) } : {}
  }
  if (r.status < 200 || r.status > 299) return {}
  try {
    const gap = (JSON.parse(r.text) as { minGapMs?: unknown }).minGapMs
    if (typeof gap === 'number' && Number.isFinite(gap)) return { gapMs: Math.min(PACE_MAX_MS, Math.max(PACE_MIN_MS, Math.round(gap))) }
  } catch {
    // an older server answers only {"ok": true}, or not JSON
    // máy chủ cũ chỉ trả {"ok": true}, hoặc không phải JSON
  }
  return { gapMs: PACE_MIN_MS }
}

/** How long the plugin keeps an address of the Go receiver before asking again: what the server says, within these bounds. */
/** Plugin giữ địa chỉ của bộ nhận Go bao lâu rồi mới hỏi lại: theo máy chủ dặn, trong các giới hạn này. */
export const ROUTE_TTL_MIN_MS = 5 * 60_000
export const ROUTE_TTL_MAX_MS = 24 * 60 * 60_000
export const ROUTE_TTL_DEFAULT_MS = 60 * 60_000
/** After the receiver could not be reached, how long the plugin sends to the webhook instead: doubling up to the longest. */
/** Sau khi không tới được bộ nhận, plugin gửi tới webhook trong bao lâu: gấp đôi dần tới mức lâu nhất. */
export const ROUTE_REST_FIRST_MS = 60_000
export const ROUTE_REST_MAX_MS = 10 * 60_000

/** Where this machine sends while the server says so: the receiver's addresses, until when, and a rest after the receiver failed. */
/** Máy này gửi tới đâu trong lúc máy chủ còn dặn: các địa chỉ của bộ nhận, tới khi nào, và thời gian nghỉ sau khi bộ nhận hỏng. */
export type IngestRoute = { urls: string[]; until: number; rest?: { until: number; wait: number } }

function hostOf(url: string): string | undefined {
  const m = /^https:\/\/([a-z0-9.-]+)(:\d{1,5})?$/i.exec(url)
  return m?.[1]?.toLowerCase()
}

/**
 * Whether the receiver at `url` may be trusted with this machine's sends: https, no path and no account in it, and its host either the
 * webhook's own, one under the webhook's parent domain (`ingest.example.com` beside `aiworker.example.com`; the webhook's host needs three
 * labels or more, so `example.com` never opens all of `.com`), or listed in the package's `ingestHosts`. The webhook must be https too.
 */
/** Có được giao các lần gửi của máy này cho bộ nhận ở `url` không: https, không có đường dẫn hay tài khoản, và máy chủ của nó là chính máy chủ của webhook, một máy chủ dưới tên miền cha của webhook (`ingest.example.com` cạnh `aiworker.example.com`; máy chủ của webhook cần từ ba nhãn trở lên, để `example.com` không bao giờ mở cả `.com`), hoặc có trong `ingestHosts` của gói. Webhook cũng phải là https. */
export function receiverAllowed(url: string, webhook: string, ingestHosts: string[]): boolean {
  const host = hostOf(url)
  const hookHost = /^https:\/\/([a-z0-9.-]+)(:\d{1,5})?(\/|$)/i.exec(webhook)?.[1]?.toLowerCase()
  if (!host || !hookHost) return false
  if (host === hookHost || ingestHosts.includes(host)) return true
  const labels = hookHost.split('.')
  if (labels.length < 3 || labels.every(l => /^\d+$/.test(l))) return false
  const parent = labels.slice(1)
  // a parent like com.vn or co.uk is a public suffix, not the team's domain: congty.com.vn opens nothing more
  // tên miền cha như com.vn hay co.uk là hậu tố công cộng, không phải tên miền của nhóm: congty.com.vn không mở thêm gì
  if (parent.length === 2 && parent[1]?.length === 2 && SECOND_LEVEL.includes(parent[0] ?? '')) return false
  return host.endsWith('.' + parent.join('.'))
}

const SECOND_LEVEL = ['com', 'net', 'org', 'edu', 'gov', 'co', 'ac', 'or', 'ne', 'go', 'info', 'biz', 'int', 'mil', 'name', 'pro', 'health', 'id', 'ltd', 'plc']

/**
 * The route in the server's answer (to a send, or to GET /ingest/route): a new route, `null` when the server says to send to the webhook
 * again (an empty list), or `undefined` when it says nothing (an older server, or a computer not chosen: keep what is held until it runs
 * out). Addresses not allowed are left out; the time to keep it is bounded and moved by up to a fifth either way, so the computers do not
 * all ask again in the same second.
 */
/** Tuyến trong câu trả lời của máy chủ (cho một lần gửi, hay cho GET /ingest/route): một tuyến mới, `null` khi máy chủ bảo gửi lại tới webhook (danh sách rỗng), hoặc `undefined` khi nó không nói gì (máy chủ cũ, hay máy không được chọn: giữ cái đang có tới khi hết hạn). Địa chỉ không được phép bị bỏ; thời gian giữ có giới hạn và lệch tới một phần năm mỗi phía, để các máy không cùng hỏi lại trong một giây. */
export function routeFrom(answer: string, webhook: string, ingestHosts: string[], now: number, random: () => number = Math.random): IngestRoute | null | undefined {
  let o: { ingestUrls?: unknown; ingestTtlMs?: unknown }
  try {
    o = JSON.parse(answer) as typeof o
  } catch {
    return undefined
  }
  if (!o || typeof o !== 'object' || !Array.isArray(o.ingestUrls)) return undefined
  const urls = o.ingestUrls.filter((u): u is string => typeof u === 'string').map(u => u.replace(/\/+$/, '')).filter(u => receiverAllowed(u, webhook, ingestHosts)).slice(0, 4)
  if (!urls.length) return null
  const asked = typeof o.ingestTtlMs === 'number' && Number.isFinite(o.ingestTtlMs) ? o.ingestTtlMs : ROUTE_TTL_DEFAULT_MS
  const ttl = Math.min(ROUTE_TTL_MAX_MS, Math.max(ROUTE_TTL_MIN_MS, asked))
  return { urls, until: now + Math.round(ttl * (0.8 + 0.4 * random())) }
}

/** Where to send now: the receiver's first address while the route holds and is not resting, else undefined (the webhook). */
/** Gửi tới đâu lúc này: địa chỉ đầu tiên của bộ nhận khi tuyến còn hạn và không đang nghỉ, nếu không thì undefined (webhook). */
export function routeTarget(route: IngestRoute | undefined, now: number): string | undefined {
  if (!route || !(route.until > now) || !route.urls.length) return undefined
  if (route.rest && route.rest.until > now) return undefined
  return route.urls[0]
}

/**
 * What the receiver's answer means for this send: `ok` (taken), `busy` (429 or 503 with Retry-After: wait, never pour onto the webhook,
 * which the receiver shields), or `fallback` (no answer, TLS, a timeout, 401, 403, 404, another error: send this one to the webhook now).
 */
/** Câu trả lời của bộ nhận có nghĩa gì cho lần gửi này: `ok` (đã nhận), `busy` (429 hay 503 kèm Retry-After: chờ, không bao giờ đổ sang webhook, nơi bộ nhận đang che chắn), hoặc `fallback` (không trả lời, lỗi TLS, hết giờ, 401, 403, 404, lỗi khác: gửi lần này tới webhook ngay). */
export function receiverOutcome(r: { status: number; headers?: Record<string, string> } | undefined): 'ok' | 'busy' | 'fallback' {
  if (!r) return 'fallback'
  if (r.status >= 200 && r.status <= 299) return 'ok'
  if (r.status === 429 || r.status === 503) {
    const seconds = Number(r.headers?.['retry-after'])
    if (Number.isFinite(seconds) && seconds > 0) return 'busy'
  }
  return 'fallback'
}

/** The route after the receiver failed: a rest of about one minute the first time, doubling up to ten, each spread by up to half. */
/** Tuyến sau khi bộ nhận hỏng: nghỉ khoảng một phút lần đầu, gấp đôi dần tới mười phút, mỗi lần lệch tới một nửa. */
export function routeRested(route: IngestRoute, now: number, random: () => number = Math.random): IngestRoute {
  return { ...route, rest: backoff(route.rest, now, ROUTE_REST_FIRST_MS, ROUTE_REST_MAX_MS, 0.5, random) }
}

/** After the receiver failed, the send waits this long at most, at random, before it goes to the webhook: a crowd that lost the receiver together reaches the webhook spread over it. */
/** Sau khi bộ nhận hỏng, lần gửi chờ tối đa ngần này, ngẫu nhiên, rồi mới đi tới webhook: cả đám máy cùng mất bộ nhận tới webhook rải trong khoảng đó. */
export const FALLBACK_SPREAD_MS = 30_000

/** When the webhook itself did not answer, or answered 5xx without Retry-After: the next send waits 5 seconds, doubling up to 5 minutes, spread. */
/** Khi chính webhook không trả lời, hoặc trả 5xx không có Retry-After: lần gửi sau chờ 5 giây, gấp đôi dần tới 5 phút, có lệch. */
export const WEBHOOK_BACKOFF_FIRST_MS = 5_000
export const WEBHOOK_BACKOFF_MAX_MS = 5 * 60_000

/** Whether the webhook's answer means it is down or overwhelmed (no answer, 5xx without Retry-After), so the next sends back off. */
/** Câu trả lời của webhook có nghĩa là nó đã dừng hoặc quá tải không (không trả lời, 5xx không có Retry-After), để các lần gửi sau lùi lại. */
export function webhookDown(r: { status: number; headers?: Record<string, string> } | undefined): boolean {
  if (!r || r.status === 0) return true
  if (r.status < 500) return false
  const seconds = Number(r.headers?.['retry-after'])
  return !(Number.isFinite(seconds) && seconds > 0)
}

export function deviceKeyIn(answer: string): string | undefined {
  try {
    const key = (JSON.parse(answer) as { deviceKey?: unknown }).deviceKey
    return typeof key === 'string' && /^awd1(\.[A-Za-z0-9_-]{1,64}){7}$/.test(key) ? key : undefined
  } catch {
    return undefined
  }
}

export function summarySignature(m: MachineSummary): string {
  return JSON.stringify({ ...m, updatedAt: 0 })
}

/** One row of the board: an account, its machines' numbers together. */
/** Một hàng của bảng: một tài khoản, số liệu các máy của nó gộp lại. */
export type TeamMember = {
  key: string
  name: string
  account: string
  deviceCount: number
  /** machine IPs as seen by the webhook (never sent by the machine itself) */
  /** IP của máy như webhook thấy (máy không bao giờ tự gửi) */
  ip: string[]
  /** office-network IPs the machines report themselves */
  /** IP trong mạng văn phòng mà các máy tự báo */
  lanIp: string[]
  /** emails typed at install that differ from the account signed in */
  /** email gõ lúc cài khác với tài khoản đang đăng nhập */
  enteredAccount: string[]
  updatedAt: number
  openSessions: number
  working: number
  waiting: number
  ledger: Ledger
  tasks: Record<string, WorkerCount>
}

const EMPTY_SPEND: Spend = { usd: 0, input: 0, output: 0, cacheRead: 0, cacheWrite: 0 }

/** Merges machine files by person: an account shared by several people stays one row per person; broken or foreign files are skipped. */
/** Gộp file các máy theo từng người: một tài khoản dùng chung bởi nhiều người vẫn là mỗi người một hàng; file hỏng hoặc của nơi khác bị bỏ qua. */
export function mergeTeam(files: readonly unknown[], now: number, offlineMs: number): TeamMember[] {
  const by = new Map<string, TeamMember>()
  for (const f of files) {
    const m = f as Partial<MachineSummary>
    if (!m || m.v !== 1 || typeof m.device !== 'string' || typeof m.updatedAt !== 'number') continue
    const ip = typeof (m as { ip?: unknown }).ip === 'string' ? (m as { ip: string }).ip : ''
    const lanIp = isLanIp(m.lanIp) ? m.lanIp : ''
    const key = `${m.account ?? ''}|${m.name || lanIp || ip || m.device}`.toLowerCase()
    const isLive = now - m.updatedAt < offlineMs
    const row = by.get(key) ?? { key, name: m.name || m.account || lanIp || ip || m.device, account: m.account ?? '', deviceCount: 0, ip: [], lanIp: [], enteredAccount: [], updatedAt: 0, openSessions: 0, working: 0, waiting: 0, ledger: {}, tasks: {} }
    row.deviceCount++
    if (ip && !row.ip.includes(ip)) row.ip.push(ip)
    if (lanIp && !row.lanIp.includes(lanIp)) row.lanIp.push(lanIp)
    const typed = typeof m.enteredAccount === 'string' ? m.enteredAccount : ''
    if (typed && !row.enteredAccount.includes(typed)) row.enteredAccount.push(typed)
    row.updatedAt = Math.max(row.updatedAt, m.updatedAt)
    if (isLive) {
      row.openSessions += m.openSessions ?? 0
      row.working += m.working ?? 0
      row.waiting += m.waiting ?? 0
    }
    for (const [h, v] of Object.entries(m.ledger ?? {})) {
      const was = row.ledger[h] ?? EMPTY_SPEND
      row.ledger[h] = {
        usd: was.usd + (Number(v.usd) || 0),
        input: was.input + (Number(v.input) || 0),
        output: was.output + (Number(v.output) || 0),
        cacheRead: was.cacheRead + (Number(v.cacheRead) || 0),
        cacheWrite: was.cacheWrite + (Number(v.cacheWrite) || 0),
      }
    }
    for (const [h, v] of Object.entries(m.tasks ?? {})) {
      const was = row.tasks[h] ?? { gemini: 0, chatgpt: 0, gemma: 0 }
      row.tasks[h] = { gemini: was.gemini + (v.gemini || 0), chatgpt: was.chatgpt + (v.chatgpt || 0), gemma: was.gemma + (v.gemma || 0) }
    }
    by.set(key, row)
  }
  return [...by.values()].sort((a, b) => a.name.localeCompare(b.name, 'vi'))
}

/** Failing this long to send counts as a problem worth telling the user (a short drop is not). */
/** Gửi lỗi lâu chừng này thì được coi là vấn đề đáng báo người dùng (rớt ngắn thì không). */
export const SHARE_WARN_MS = 10 * 60_000

/** Whether the webhook refused the send because the computer is linked to another person (409). */
/** Webhook có từ chối lần gửi vì máy đang gắn với người khác (409) không. */
export function needsRelink(err: unknown): boolean {
  return /webhook 409\b/.test(String((err as { message?: unknown })?.message ?? err))
}

/** What went wrong sending to the webhook, in words for the user. */
/** Điều gì sai khi gửi tới webhook, bằng lời cho người dùng. */
export function shareProblem(err: unknown): string {
  const m = /webhook (\d+)/.exec(String((err as { message?: unknown })?.message ?? err))
  if (!m) return tx('Could not reach the team board server.')
  if (m[1] === '401') return tx('The team board server refused the key (old install or the key changed).')
  if (m[1] === '409') return tx('The team board links this computer to another email or name than the one it sends now.')
  return tx('The team board server reported error {code}.', { code: m[1]! })
}

/** The warning for a send failing since `since`, once it has lasted SHARE_WARN_MS; undefined before. */
/** Cảnh báo cho việc gửi lỗi từ `since`, một khi nó đã kéo dài SHARE_WARN_MS; trước đó là undefined. */
export function shareWarning(fail: { since: number; error: string; relink?: boolean } | undefined, now: number): string | undefined {
  if (!fail || now - fail.since < SHARE_WARN_MS) return undefined
  const mins = Math.round((now - fail.since) / 60_000)
  const span = mins < 120 ? tx('{n} min', { n: mins }) : tx('{n} hours', { n: Math.round(mins / 60) })
  // this one never passes by itself, in the office or away: only an admin ends it
  // lỗi này không bao giờ tự hết, dù ở văn phòng hay ở ngoài: chỉ quản trị gỡ được
  if (fail.relink) return tx('{error} Data from this computer has not reached the team board for {span}. Ask your admin to click Change email on this computer\'s row of the Admin page.', { error: fail.error, span })
  return tx('{error} Data from this computer has not reached the team board for {span}. If you are on your organisation\'s network, tell your admin; away from it this is normal, and the computer sends it again when you are back.', { error: fail.error, span })
}

/**
 * The email of the account Claude is signed in with, from Claude's own settings file (~/.claude.json,
 * `oauthAccount.emailAddress`); '' when signed out, signed in with an API key, or the file reads otherwise.
 */
/** Email của tài khoản Claude đang đăng nhập, lấy từ file cài đặt của chính Claude (~/.claude.json, `oauthAccount.emailAddress`); '' khi đã đăng xuất, đăng nhập bằng API key, hoặc file đọc ra khác đi. */
export function signedInEmail(raw: string): string {
  try {
    const e = (JSON.parse(raw) as { oauthAccount?: { emailAddress?: unknown } })?.oauthAccount?.emailAddress
    return typeof e === 'string' && /^[^\s@]+@[^\s@]+$/.test(e.trim()) ? e.trim().toLowerCase() : ''
  } catch {
    return ''
  }
}
