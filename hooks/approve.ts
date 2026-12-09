// Approving a permission prompt from the person's own phone while they are away from this computer (server/board/approvals.py).
// Only the kind of tool leaves this computer, one word of ApproveKind: never the command, the path, the file or the project.
// Anything that goes wrong returns undefined, and the computer shows its own prompt as if nothing had happened (fail-open).
// Duyệt hộp xin quyền từ điện thoại của chính người dùng khi họ rời máy này (server/board/approvals.py).
// Chỉ loại công cụ rời khỏi máy này, một chữ của ApproveKind: không bao giờ có lệnh, đường dẫn, file hay dự án.
// Trục trặc bất kỳ đều trả undefined, và máy hiện hộp hỏi của chính nó như chưa có gì xảy ra (fail-open).

export type ApproveKind = 'edit' | 'read' | 'web' | 'mcp'

const EDIT_TOOLS = new Set(['Edit', 'Write', 'MultiEdit', 'NotebookEdit'])
const READ_TOOLS = new Set(['Read', 'Glob', 'Grep', 'LS', 'NotebookRead'])
const WEB_TOOLS = new Set(['WebFetch', 'WebSearch'])
// connected tools that send, change or remove something outside, or hand work to another AI, are never put to the phone; neither are
// this plugin's own ones (the workers and the board)
// công cụ kết nối gửi, đổi hay xoá thứ gì ở bên ngoài, hoặc giao việc cho AI khác, không bao giờ đưa lên điện thoại; công cụ của chính
// plugin này (nhân viên AI và bảng) cũng vậy
const OUTWARD = new Set(['send', 'post', 'publish', 'mail', 'email', 'message', 'reply', 'forward', 'share', 'upload', 'delete', 'remove', 'drop', 'pay',
  'transfer', 'invite', 'create', 'write', 'update', 'edit', 'exec', 'execute', 'run', 'shell', 'command', 'ask', 'generate', 'deploy', 'merge',
  'push', 'comment', 'set', 'put', 'patch', 'insert', 'move', 'rename', 'archive', 'trash', 'submit', 'approve', 'buy', 'order', 'book', 'trigger', 'call'])
/** The words of a tool's own name: split at _ and - and where a capital starts a word. */
/** Các chữ trong tên riêng của một công cụ: tách ở _ và - và ở chỗ chữ hoa bắt đầu một từ. */
function words(name: string): string[] {
  return name.replace(/([a-z0-9])([A-Z])/g, '$1_$2').toLowerCase().split(/[_-]+/).filter(Boolean)
}
const OWN_SERVERS = /^mcp__(ai-workers?|plugin_ai-worker(_[A-Za-z0-9-]+)?)__/

/** The kind a tool's prompt may be put to the phone as, or undefined when it never may: shell commands and anything not listed. */
/** Loại mà hộp hỏi của một công cụ được đưa lên điện thoại, hoặc undefined khi không bao giờ được: lệnh shell và mọi thứ không có trong danh sách. */
export function approveKind(tool: unknown): ApproveKind | undefined {
  if (typeof tool !== 'string') return undefined
  if (EDIT_TOOLS.has(tool)) return 'edit'
  if (READ_TOOLS.has(tool)) return 'read'
  if (WEB_TOOLS.has(tool)) return 'web'
  const mcp = /^mcp__[A-Za-z0-9_-]+?__([A-Za-z0-9_-]+)$/.exec(tool)
  if (mcp && !OWN_SERVERS.test(tool) && !words(mcp[1] ?? '').some(w => OUTWARD.has(w))) return 'mcp'
  return undefined
}

/** The key a call is remembered by when a hook asked about it, so the phone never answers a hook's own question. */
/** Khoá để nhớ một lệnh gọi mà một hook đã hỏi, để điện thoại không bao giờ trả lời câu hỏi của chính một hook. */
export function askKey(tool: unknown, input: unknown): string {
  try {
    return `${String(tool)}\u0000${JSON.stringify(input) ?? ''}`
  } catch {
    return `${String(tool)}\u0000?`
  }
}

export type PhoneIo = {
  /** POST a small JSON body to the team server with this computer's own key; rejects on a network error or a timeout. */
  /** POST một phần thân JSON nhỏ tới máy chủ nhóm bằng khoá riêng của máy này; từ chối khi lỗi mạng hay quá thời gian. */
  post: (path: string, body: Record<string, unknown>) => Promise<{ status: number; text: string }>
  now: () => Promise<number>
  /** True once the person interrupted or the dispatch moved on. */
  /** True khi người dùng đã ngắt hoặc lượt xử lý đã đi tiếp. */
  stopped: () => boolean
}

/** How long the computer waits for the phone at most, a little less than the server keeps a request (120 seconds). */
/** Máy chờ điện thoại tối đa bao lâu, ít hơn một chút so với thời gian máy chủ giữ một yêu cầu (120 giây). */
export const PHONE_WAIT_MS = 110_000

function parse(text: string): Record<string, unknown> {
  try {
    const v = JSON.parse(text) as unknown
    return v && typeof v === 'object' ? (v as Record<string, unknown>) : {}
  } catch {
    return {}
  }
}

/** Put one request to the phone and wait for its answer: 'allow', 'deny', or undefined for no answer, an error, or the feature off. */
/** Đưa một yêu cầu lên điện thoại và chờ câu trả lời: 'allow', 'deny', hoặc undefined khi không có trả lời, có lỗi, hay tính năng đang tắt. */
export async function askPhone(io: PhoneIo, kind: ApproveKind, waitMs = PHONE_WAIT_MS): Promise<'allow' | 'deny' | undefined> {
  try {
    const started = await io.now()
    const opened = await io.post('/approve/open', { kind })
    const id = opened.status === 200 ? parse(opened.text).id : undefined
    if (typeof id !== 'string' || !/^[A-Za-z0-9_-]{8,64}$/.test(id)) return undefined
    // the server holds each poll up to 25 seconds, so this loop asks a few times in all; a sleep here would count against the hook's
    // own time, a request in flight does not
    // máy chủ giữ mỗi lần hỏi tối đa 25 giây, nên vòng này chỉ hỏi vài lần; ngủ ở đây sẽ bị tính vào thời gian riêng của hook, còn một
    // yêu cầu đang chờ thì không
    for (let round = 0; round < 12; round++) {
      if (io.stopped() || (await io.now()) - started > waitMs) return undefined
      const r = await io.post('/approve/poll', { id })
      if (r.status !== 200) return undefined
      const state = parse(r.text).state
      if (state === 'allow' || state === 'deny') return state
      if (state !== 'open') return undefined
    }
    return undefined
  } catch {
    return undefined
  }
}
