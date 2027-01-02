// Approving a permission prompt from the person's own phone while they are away from this computer (server/board/approvals.py).
// A shell command goes another way, sealed so that only the phone can read it (hooks/shellbox.ts, hooks/shellgate.ts). For the rest,
// only the kind of tool leaves this computer, one word of ApproveKind, and for a file whether it is inside the folder Claude works in, one
// word of ApprovePlace: never the command, the path, the file or the project. A file that looks like it holds a secret is not put to the phone.
// Anything that goes wrong returns undefined, and the computer shows its own prompt as if nothing had happened (fail-open).
// Duyệt hộp xin quyền từ điện thoại của chính người dùng khi họ rời máy này (server/board/approvals.py).
// Lệnh shell đi đường khác, niêm phong để chỉ điện thoại đọc được (hooks/shellbox.ts, hooks/shellgate.ts). Với các loại còn lại,
// chỉ loại công cụ rời khỏi máy này, một chữ của ApproveKind, và với file thì là nó nằm trong hay ngoài thư mục Claude đang làm, một chữ
// của ApprovePlace: không bao giờ có lệnh, đường dẫn, file hay dự án. File có vẻ chứa bí mật thì không đưa lên điện thoại.
// Trục trặc bất kỳ đều trả undefined, và máy hiện hộp hỏi của chính nó như chưa có gì xảy ra (fail-open).

import { SECRET_FILE } from './edits'

export type ApproveKind = 'edit' | 'read' | 'web' | 'mcp'
export type ApprovePlace = 'inside' | 'outside'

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

/** The kind a tool's prompt may be put to the phone as, or undefined when it never may by this way: shell commands (phoneAnswer in register.tsx has their own) and anything not listed. */
/** Loại mà hộp hỏi của một công cụ được đưa lên điện thoại, hoặc undefined khi không bao giờ được theo đường này: lệnh shell (phoneAnswer trong register.tsx có đường riêng) và mọi thứ không có trong danh sách. */
export function approveKind(tool: unknown): ApproveKind | undefined {
  if (typeof tool !== 'string') return undefined
  if (EDIT_TOOLS.has(tool)) return 'edit'
  if (READ_TOOLS.has(tool)) return 'read'
  if (WEB_TOOLS.has(tool)) return 'web'
  const mcp = /^mcp__[A-Za-z0-9_-]+?__([A-Za-z0-9_-]+)$/.exec(tool)
  if (mcp && !OWN_SERVERS.test(tool) && !words(mcp[1] ?? '').some(w => OUTWARD.has(w))) return 'mcp'
  return undefined
}

// folders and files that hold keys and sign-ins, on top of SECRET_FILE (edits.ts)
// các thư mục và file giữ khoá và thông tin đăng nhập, thêm vào SECRET_FILE (edits.ts)
export const SECRET_PLACE = /(^|\/)(\.ssh|\.aws|\.gnupg|\.kube|\.azure|\.docker|gcloud|keychains|\.netrc|_netrc|\.npmrc|\.pypirc|\.pgpass|\.envrc)(\/|$)|(^|\/)\.env|id_ecdsa|\.(pfx|jks|keystore|kdbx|ppk)$/i

/** A path as text only: forward slashes, a leading ~ opened, relative ones put under `base`, and . and .. worked out. */
/** Đường dẫn chỉ xét theo chữ: gạch chéo xuôi, mở dấu ~ ở đầu, đường tương đối đặt dưới `base`, và tính xong . và .. */
export function fullPath(path: string, base: string, home: string): string {
  let p = path.replace(/\\/g, '/')
  if (home && /^~(\/|$)/.test(p)) p = home.replace(/\\/g, '/') + p.slice(1)
  if (!/^(\/|[A-Za-z]:\/)/.test(p)) p = `${base.replace(/\\/g, '/')}/${p}`
  const drive = /^[A-Za-z]:/.exec(p)?.[0] ?? ''
  const out: string[] = []
  for (const part of p.slice(drive.length).split('/')) {
    if (part === '..') out.pop()
    else if (part && part !== '.') out.push(part)
  }
  return `${drive}/${out.join('/')}`
}

/** True when `path` is `folder` or below it; both from fullPath. */
/** True khi `path` là `folder` hoặc nằm dưới nó; cả hai lấy từ fullPath. */
function under(path: string, folder: string): boolean {
  return path === folder || path.startsWith(folder.endsWith('/') ? folder : `${folder}/`)
}

export type PlaceIo = {
  /** What a relative path starts from, and the session's project folder: a cd in a shell moves only the first. */
  /** Chỗ bắt đầu của đường tương đối, và thư mục dự án của phiên: lệnh cd trong shell chỉ dời cái thứ nhất. */
  cwd: string
  root: string
  home: string
  /** Where a path really leads once links are followed; undefined when nothing is there; rejects when that cannot be told. */
  /** Đường dẫn thực sự dẫn tới đâu sau khi đi theo liên kết; undefined khi không có gì ở đó; từ chối khi không biết được. */
  real: (path: string) => Promise<string | undefined>
}

/** Follows links; for a file not made yet, those of the nearest folder above it that exists. */
/** Đi theo liên kết; với file chưa được tạo thì theo liên kết của thư mục gần nhất phía trên có thật. */
export async function landing(path: string, io: PlaceIo): Promise<string> {
  let head = path
  let tail = ''
  for (let i = 0; i < 40; i++) {
    const found = await io.real(head)
    if (found !== undefined) return fullPath(found + tail, '/', '')
    const cut = head.lastIndexOf('/')
    if (cut <= 0 || /^[A-Za-z]:$/.test(head.slice(0, cut))) break
    tail = head.slice(cut) + tail
    head = head.slice(0, cut)
  }
  return path
}

/** Where the file or folder of an edit or read call is, worked out on this computer. 'keep' when the call must wait for the person at the computer: it looks like it holds a secret, it searches a folder that holds the home folder, or its place cannot be told. */
/** File hay thư mục của một lệnh sửa hoặc đọc nằm ở đâu, tính ngay trên máy này. 'keep' khi lệnh phải chờ người dùng ở máy: nó có vẻ chứa bí mật, nó tìm trong thư mục chứa thư mục cá nhân, hoặc không biết được nó ở đâu. */
export async function approvePlace(tool: string, input: unknown, io: PlaceIo): Promise<ApprovePlace | 'keep'> {
  try {
    if (!io.cwd || !io.root) return 'keep'
    const args = (input && typeof input === 'object' ? input : {}) as Record<string, unknown>
    const search = tool === 'Glob' || tool === 'Grep' || tool === 'LS'
    const named = args.file_path ?? args.notebook_path ?? args.path ?? (search ? '.' : undefined)
    // no name, a network location, or a Windows drive with no slash: its place cannot be told
    // không có tên, vị trí trên mạng, hoặc ổ đĩa Windows không có gạch chéo: không biết được nó ở đâu
    if (typeof named !== 'string' || !named || /^[\\/]{2}|^[A-Za-z]:(?![\\/])/.test(named)) return 'keep'
    // the names a search looks for may point elsewhere themselves (/etc/*, ../other/*), or ask for secrets by name
    // tên mà lệnh tìm kiếm đang tìm có thể tự trỏ ra chỗ khác (/etc/*, ../other/*), hoặc hỏi đích danh file bí mật
    const names = tool === 'Glob' ? args.pattern : tool === 'Grep' ? args.glob : undefined
    const base = fullPath(named, io.cwd, io.home)
    const written = [base]
    if (typeof names === 'string' && names) {
      if (SECRET_FILE.test(names.replace(/\\/g, '/')) || SECRET_PLACE.test(names.replace(/\\/g, '/'))) return 'keep'
      // up to the first wildcard: the folder the search starts from
      // tới ký tự đại diện đầu tiên: thư mục mà việc tìm bắt đầu
      const fixed = names.split(/[*?[{]/)[0] ?? ''
      written.push(fullPath(fixed.slice(0, fixed.lastIndexOf('/') + 1) || '.', base, io.home))
      if (/(^|[/{,])\.\.\//.test(names.slice(fixed.length))) return 'keep'
    }
    const home = io.home ? await landing(fullPath(io.home, '/', ''), io) : ''
    const work = await landing(fullPath(io.root, '/', ''), io)
    // a working folder that holds the whole home folder is no project: nothing counts as inside it
    // thư mục làm việc chứa cả thư mục cá nhân thì không phải dự án: không có gì được coi là nằm trong nó
    const project = home && under(home, work) ? undefined : work
    let place: ApprovePlace = 'inside'
    for (const path of written) {
      const real = await landing(path, io)
      // inside the project only the part below it is read for words such as token: a project's own name does not keep all its files here
      // trong dự án thì chỉ xét phần bên dưới nó để tìm chữ như token: tên của chính dự án không giữ hết file của nó ở lại đây
      const below = (p: string) => (project !== undefined && under(p, project) ? p.slice(project.length) : p)
      if ([path, real].some(p => SECRET_FILE.test(below(p)) || SECRET_PLACE.test(p))) return 'keep'
      if (search && home && under(home, real)) return 'keep'
      if (project === undefined || !under(real, project)) place = 'outside'
    }
    return place
  } catch {
    return 'keep'
  }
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
  /** Told the id while a request is open on the phone, and undefined once the server says it is over. */
  /** Được báo mã trong lúc một yêu cầu đang mở trên điện thoại, và undefined khi máy chủ nói nó đã xong. */
  waiting?: (id: string | undefined) => void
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

/** A shell command's sealed box (hooks/shellbox.ts), and the check of the answer's seal: the server's word alone is never enough for one. */
/** Hộp niêm phong của một lệnh shell (hooks/shellbox.ts), và phép kiểm chữ ký của câu trả lời: với lệnh shell, riêng lời của máy chủ không bao giờ đủ. */
export type Sealed = { box: string; check: (state: 'allow' | 'deny', seal: unknown) => Promise<'allow' | 'deny' | undefined> }

/** Put one request to the phone and wait for its answer: 'allow', 'deny', or undefined for no answer, an error, or the feature off. */
/** Đưa một yêu cầu lên điện thoại và chờ câu trả lời: 'allow', 'deny', hoặc undefined khi không có trả lời, có lỗi, hay tính năng đang tắt. */
export async function askPhone(io: PhoneIo, kind: ApproveKind | 'shell', waitMs = PHONE_WAIT_MS, place?: ApprovePlace, sealed?: Sealed): Promise<'allow' | 'deny' | undefined> {
  try {
    const started = await io.now()
    const opened = await io.post('/approve/open', { kind, ...(place ? { place } : {}), ...(sealed ? { box: sealed.box } : {}) })
    const id = opened.status === 200 ? parse(opened.text).id : undefined
    if (typeof id !== 'string' || !/^[A-Za-z0-9_-]{8,64}$/.test(id)) return undefined
    io.waiting?.(id)
    // the server holds each poll up to 25 seconds, so this loop asks a few times in all; a sleep here would count against the hook's
    // own time, a request in flight does not
    // máy chủ giữ mỗi lần hỏi tối đa 25 giây, nên vòng này chỉ hỏi vài lần; ngủ ở đây sẽ bị tính vào thời gian riêng của hook, còn một
    // yêu cầu đang chờ thì không
    for (let round = 0; round < 12; round++) {
      if (io.stopped() || (await io.now()) - started > waitMs) return undefined
      const r = await io.post('/approve/poll', { id })
      if (r.status !== 200) return undefined
      const { state, seal } = parse(r.text)
      if (state !== 'open') io.waiting?.(undefined)
      if (state === 'allow' || state === 'deny') return sealed ? await sealed.check(state, seal) : state
      if (state !== 'open') return undefined
    }
    return undefined
  } catch {
    return undefined
  }
}
