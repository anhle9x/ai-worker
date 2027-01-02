// Which shell commands may be put to the owner's phone while they are away, read on this computer as text. The rest wait here: one that
// may show or send a secret, that a small screen cannot show whole and honestly, that changes what runs by itself or who may do what,
// that reaches another computer, or that deletes outside the project. Pure: no files, no sockets. It reads the common forms, not every
// way to write a command; the person still reads the whole command on the phone before allowing it. In doubt, the command waits here.
// Lệnh shell nào được đưa lên điện thoại của chủ máy khi họ rời máy, đọc trên máy này dưới dạng chữ. Còn lại thì chờ ở đây: lệnh có thể
// làm lộ hay gửi đi một bí mật, lệnh mà màn hình nhỏ không hiện được trọn và đúng, lệnh đổi thứ tự chạy hay ai được làm gì, lệnh chạm
// tới máy khác, hoặc lệnh xoá ngoài dự án. Mã thuần: không file, không socket. Nó đọc các dạng phổ biến, không phải mọi cách viết một
// lệnh; người dùng vẫn đọc trọn lệnh trên điện thoại trước khi cho phép. Còn nghi ngờ thì lệnh chờ ở đây.
import { SECRET_PLACE, fullPath } from './approve'
import { SECRET_FILE } from './edits'
import { type Danger, dangersIn, innerScript, programAt, shellWords } from './guard'
import { findSecrets } from './secrets'

export type StayReason = 'option' | 'long' | 'hidden' | 'secret' | 'danger' | 'admin' | 'runs-text' | 'autostart' | 'outward' | 'delete'
export type ShellPlace = { cwd: string; root: string; home: string }
/** Either why the command waits here, or what the phone is told about it: the dangers in it, the parts to draw in red, and the folders it deletes, for the caller to follow their links. */
/** Hoặc vì sao lệnh chờ ở đây, hoặc những gì điện thoại được báo về nó: các nguy cơ trong lệnh, các đoạn cần tô đỏ, và các thư mục nó xoá, để bên gọi đi theo liên kết của chúng. */
export type ShellVerdict = { stay: StayReason } | { stay?: undefined; dangers: Danger[]; marks: Array<[number, number]>; deletes: string[] }

export const SHELL_MAX_CHARS = 4000
export const SHELL_MAX_LINES = 60

// characters that are not drawn, or that turn the reading order around: what is on the screen would not be what runs
// ký tự không được vẽ ra, hoặc đảo chiều đọc: thứ trên màn hình sẽ không phải là thứ được chạy
const HIDDEN = /[^\P{C}\n\t]|[\p{Zl}\p{Zp}\p{Default_Ignorable_Code_Point}]|(?! )\p{Zs}/u
const WORST = new Set<Danger['kind']>(['pipe-to-shell', 'quarantine-off', 'disk-write', 'open-permissions', 'force-push'])
const ADMIN = new Set(['sudo', 'doas', 'su', 'pkexec', 'runas'])
const SHELL_NAMES = /^(?:sh|bash|zsh|dash|ksh|fish|pwsh|powershell|cmd)$/
const RUNNERS = /^(?:sh|bash|zsh|dash|ksh|fish|source|\.|python[\d.]*|perl|ruby|node|osascript|open|installer|chmod)$/
const READERS = /^(?:cat|bat|less|more|head|tail|cp|mv|base64|xxd|od|strings|open|grep|sed|awk|jq)$/
// what starts by itself, or decides what Claude and the shell may do: Claude's own settings and plugins, the shell's profiles, timers,
// services, git's hooks
// thứ tự chạy, hoặc quyết định Claude và shell được làm gì: thiết lập và plugin của chính Claude, hồ sơ của shell, hẹn giờ, dịch vụ,
// hook của git
const OWN_CONFIG = /(?:^|[\s"'=:(])(?:~|\$HOME|\$\{HOME\}|\/Users\/[^\s\/"']+|\/home\/[^\s\/"']+|\/root|\/?[A-Za-z]:?[\\/]Users[\\/][^\s\\/"']+)[\\/](?:\.claude(?:[\\/"'\s;]|\.json|$)|\.(?:zshrc|zshenv|zprofile|zlogin|bashrc|bash_profile|bash_login|profile|gitconfig)\b|\.config[\\/](?:autostart|systemd|fish|git)\b|Library[\\/]Launch)/
const PROJECT_CONFIG = /\.claude[\\/](?:settings|hooks|agents|commands|skills|plugins)|\.mcp\.json|\.git[\\/](?:hooks|config)\b|core\.hooksPath|git\s+config\s[^\n;|&]*--(?:global|system)/
const AUTOSTART = /^(?:crontab|at|launchctl|schtasks|reg|update-rc\.d|chkconfig|visudo|csrutil|tccutil)$/

type Values = Map<string, string[] | undefined>

/** The word that starts at `i` in a command, its quotes taken off, and where it ends. */
/** Từ bắt đầu ở `i` trong một lệnh, đã bỏ dấu nháy, và chỗ nó kết thúc. */
function wordAt(s: string, i: number): { value: string; end: number } {
  let value = ''
  let depth = 0
  let quote = ''
  for (; i < s.length; i++) {
    const c = s[i]!
    if (c === '\\' && quote !== "'") {
      value += s[++i] ?? ''
      continue
    }
    if (quote === "'" ? c === "'" : quote === '"' && depth === 0 ? c === '"' : false) {
      quote = ''
      continue
    }
    if (!quote && depth === 0) {
      if (c === '"' || c === "'") {
        quote = c
        continue
      }
      if (/[\s;&|()<>]/.test(c)) break
    }
    if (quote !== "'") {
      if (c === '$' && s[i + 1] === '(') {
        depth++
        value += '$('
        i++
        continue
      }
      if (depth && c === '(') depth++
      if (depth && c === ')') depth--
    }
    value += c
  }
  return { value, end: i }
}

/** The variables this command sets by itself, with every value written for each; undefined for one whose value cannot be read here. */
/** Các biến chính lệnh này gán, kèm mọi giá trị được viết cho mỗi biến; undefined với biến có giá trị không đọc được ở đây. */
function settings(command: string): Values {
  const out: Values = new Map()
  const put = (name: string, value: string | undefined) => {
    const had = out.has(name) ? out.get(name) : []
    out.set(name, had === undefined || value === undefined ? undefined : [...had, value])
  }
  const starts = /(?:export|local|declare|readonly|typeset)\s+(?=[A-Za-z_])/y
  let fresh = true
  for (let i = 0; i < command.length;) {
    const c = command[i]!
    if (/\s/.test(c)) {
      if (c === '\n') fresh = true
      i++
      continue
    }
    if (/[;&|(){}]/.test(c)) {
      fresh = true
      i++
      continue
    }
    starts.lastIndex = i
    if (starts.test(command)) i = starts.lastIndex
    const set = /^([A-Za-z_]\w*)=/.exec(command.slice(i, i + 80))
    if (fresh && set) {
      const { value, end } = wordAt(command, i + set[0].length)
      // `d=/tmp/x program` sets d for that program alone
      // `d=/tmp/x chương-trình` chỉ gán d cho riêng chương trình đó
      if (/^[ \t]*(?:[;&|)\n#]|$|[A-Za-z_]\w*=)/.test(command.slice(end))) put(set[1]!, value)
      i = Math.max(end, i + 1)
      continue
    }
    const loop = fresh ? /^for\s+([A-Za-z_]\w*)\s+in\s+/.exec(command.slice(i, i + 80)) : null
    if (loop) {
      i += loop[0].length
      while (i < command.length && !/[;\n]/.test(command[i]!)) {
        if (/\s/.test(command[i]!)) {
          i++
          continue
        }
        const { value, end } = wordAt(command, i)
        put(loop[1]!, value)
        i = Math.max(end, i + 1)
      }
      continue
    }
    const { value, end } = wordAt(command, i)
    if (/^(?:read|mapfile|readarray|getopts|unset)$/.test(value)) for (const n of command.slice(end).split(/[;\n|&]/)[0]!.match(/[A-Za-z_]\w*/g) ?? []) out.set(n, undefined)
    fresh = /^(?:do|then|else|elif|if|while|until|!|\{)$/.test(value)
    i = Math.max(end, i + 1)
  }
  return out
}

// what a command in $( ) gives, for the few read here: a new temporary folder, and the folder the command runs in
// kết quả của một lệnh trong $( ), với vài lệnh đọc được ở đây: một thư mục tạm mới, và thư mục lệnh đang chạy
const MKTEMP = /^\$\(\s*mktemp\s+-d(?:\s+-t\s+[\w.-]+|\s+(?:(?:\/private)?\/tmp|\$TMPDIR|\$\{TMPDIR(?::-\/tmp)?\})\/?[\w.-]+)?(?:\s+2>\s*\/dev\/null)?\s*\)$/

/** Every path a word can stand for, with the variables of this command written out; undefined when one of them cannot be read here. */
/** Mọi đường dẫn mà một từ có thể chỉ tới, với các biến của lệnh này được viết ra; undefined khi có biến không đọc được ở đây. */
function written(word: string, vars: Values, deep = 0): string[] | undefined {
  if (deep > 6) return undefined
  if (MKTEMP.test(word)) return ['/tmp/aiw-new']
  if (/^\$\(\s*pwd\s*\)$|^\$PWD$|^\$\{PWD\}$/.test(word)) return ['.']
  const m = /\$(?:([A-Za-z_]\w*)|\{([A-Za-z_]\w*)(?::\?[^}]*)?\})/.exec(word)
  if (!m) return /[$`]/.test(word) ? undefined : [word]
  const name = (m[1] ?? m[2])!
  const rest = (v: string) => word.slice(0, m.index) + v + word.slice(m.index + m[0].length)
  if (!vars.has(name)) {
    if (name === 'HOME' && m.index === 0) return written(rest('~'), vars, deep + 1)
    if (name === 'PWD' && m.index === 0) return written(rest('.'), vars, deep + 1)
    if (name === 'TMPDIR' && m.index === 0) return written(rest('/tmp'), vars, deep + 1)
    return undefined
  }
  const values = vars.get(name)
  if (!values) return undefined
  const out: string[] = []
  for (const v of values) {
    const opened = written(v, vars, deep + 1)
    if (!opened) return undefined
    for (const o of opened) {
      const more = written(rest(o), vars, deep + 1)
      if (!more) return undefined
      out.push(...more)
    }
  }
  return out.length <= 60 ? out : undefined
}

const TEMP = /^(?:\/private)?\/tmp\/|^(?:\/private)?\/var\/folders\/[^/]+\/[^/]+\/[^/]+\//
const below = (path: string, folder: string) => path.startsWith(folder.endsWith('/') ? folder : `${folder}/`)

/** The folders that count as the project: the session's own, and for a worktree under .claude/worktrees the repository it belongs to. None when it holds the home folder. */
/** Các thư mục được tính là dự án: của chính phiên, và với worktree trong .claude/worktrees thì cả repo mà nó thuộc về. Không có khi nó chứa thư mục cá nhân. */
export function projectRoots(place: ShellPlace): string[] {
  if (!place.root) return []
  const root = fullPath(place.root, '/', '')
  const home = place.home ? fullPath(place.home, '/', '') : ''
  const all = [root, root.replace(/\/\.claude\/worktrees\/[^/]+(?:\/.*)?$/, '')]
  return [...new Set(all)].filter(r => r.length > 1 && r !== home && !(home && below(home, r)))
}

/** Whether deleting this path stays inside the project or the system's temporary folder, and takes neither of them whole. */
/** Xoá đường dẫn này có nằm trong dự án hay thư mục tạm của hệ thống không, và không lấy trọn cái nào trong hai. */
export function nearEnough(path: string, roots: string[]): boolean {
  if (TEMP.test(path) && path.replace(TEMP, '') !== '') return true
  return roots.some(r => below(path, r)) && !roots.includes(path) && !/\/\.git(?:\/|$)/.test(path)
}

/** What the command deletes, as full paths, or undefined when one of them is outside the project or cannot be told. */
/** Những gì lệnh xoá, dạng đường dẫn đầy đủ, hoặc undefined khi có cái nằm ngoài dự án hoặc không biết được. */
function deletes(command: string, place: ShellPlace, vars: Values): string[] | undefined {
  const roots = projectRoots(place)
  const out: string[] = []
  // every folder a cd may have led to so far; undefined once one of them cannot be told
  // mọi thư mục mà một lệnh cd có thể đã dẫn tới; undefined khi có cái không biết được
  let bases: string[] | undefined = [fullPath(place.cwd || place.root, '/', '')]
  const full = (word: string): string[] | undefined => {
    const names = written(word, vars)
    if (!names) return undefined
    const got: string[] = []
    for (const n of names) {
      if (/^[\\/]{2}|^[A-Za-z]:(?![\\/])|^~[^/]/.test(n)) return undefined
      if (/^(?:[\\/~]|[A-Za-z]:)/.test(n)) got.push(fullPath(n, '/', place.home))
      else if (bases) got.push(...bases.map(b => fullPath(n, b, place.home)))
      else return undefined
    }
    return got
  }
  const take = (word: string): boolean => {
    const names = written(word, vars)
    // an empty name deletes nothing
    // tên rỗng thì không xoá gì
    if (names?.every(n => n === '')) return true
    if (!names || names.some(n => n.split(/[\\/]/).includes('..'))) return false
    // up to the first wildcard: the folder the names are looked for in must itself be near enough
    // tới ký tự đại diện đầu tiên: chính thư mục nơi tìm tên phải nằm trong chỗ cho phép
    const wild = /[*?[{]/.exec(word.replace(/\$\{[^}]*\}/g, m => '_'.repeat(m.length)))
    const cut = wild ? word.slice(0, word.slice(0, wild.index).lastIndexOf('/') + 1) : word
    const named = wild ? word.slice(cut.length, wild.index) : ''
    if (wild && !cut) return false
    const paths = full(cut)
    if (!paths?.every(p => nearEnough(wild && named && /^(?:\/private)?\/tmp$/.test(p) ? `${p}/${named}` : p, roots))) return false
    out.push(...paths)
    return true
  }
  // cut at round brackets too, so a delete inside ( ) or $( ) is seen; a $( ) in the target itself then reads as "$", which stays here
  // cắt cả ở ngoặc tròn, để thấy lệnh xoá trong ( ) hay $( ); $( ) nằm ngay trong đích khi đó đọc thành "$", và ở lại đây
  for (const words of shellWords(command, true)) {
    const i = programAt(words)
    const program = name(words[i])
    const rest = words.slice(i + 1).filter(w => !/^(?:\d*|&)>|^</.test(w))
    if (program === 'cd' || program === 'pushd') {
      const to = rest.find(w => !w.startsWith('-') || w === '-')
      const next = to === undefined ? full('~') : to === '-' ? undefined : full(to)
      bases = next && bases ? [...new Set([...bases, ...next])] : undefined
      if (bases && bases.length > 60) bases = undefined
      continue
    }
    if (program === 'git') {
      const c = rest.indexOf('-C')
      const verb = rest.find((w, n) => !w.startsWith('-') && !/^-[Cc]$/.test(rest[n - 1] ?? ''))
      if (dangersIn(words.slice(i).join(' ')).some(d => d.kind === 'clean' || d.kind === 'reset-hard') || (verb === 'worktree' && rest.includes('remove'))) {
        const at = full(c >= 0 ? rest[c + 1] ?? '' : '.')
        if (!at?.every(p => roots.includes(p) || nearEnough(p, roots))) return undefined
      }
      continue
    }
    if (/^(?:remove-item|ri|del|erase|rd|format)$/.test(program)) return undefined
    const rm = program === 'rm' || program === 'rmdir' || program === 'unlink' || program === 'shred' ? i : words.findIndex((w, n) => n > i && /^(?:rm|unlink|shred)$/.test(name(w)) && /^-(?:exec|ok)/.test(words[n - 1] ?? ''))
    if (program === 'find' && (rm > i || rest.includes('-delete'))) {
      const from = rest.slice(0, rest.findIndex(w => /^[-(!]/.test(w)) < 0 ? undefined : rest.findIndex(w => /^[-(!]/.test(w)))
      const where = from.length ? from : ['.']
      // find takes only what its tests choose, so the project itself may be where it starts
      // find chỉ lấy những gì phép thử của nó chọn, nên nó được bắt đầu ở chính dự án
      if (!where.every(w => full(w)?.every(p => roots.includes(p) || nearEnough(p, roots)))) return undefined
      continue
    }
    if (rm < 0) continue
    const targets = words.slice(rm + 1).filter(w => !w.startsWith('-') && !/^(?:\d*|&)>/.test(w) && w !== '+' && w !== '{}')
    // names that come from another program (xargs) are not on the screen
    // tên lấy từ một chương trình khác (xargs) thì không có trên màn hình
    if (!targets.length || words.slice(0, i).some(w => name(w) === 'xargs')) return undefined
    if (!targets.every(take)) return undefined
  }
  return out
}

const name = (word: string | undefined) => ((word ?? '').split(/[\\/]/).pop() ?? '').toLowerCase().replace(/\.exe$/, '')

function secretIn(command: string, lines: string[][]): boolean {
  if (findSecrets(command).length) return true
  if (/\b(?:find|dump|export)-(?:generic|internet|keychain)(?:-password)?\b|\bgh\s+auth\s+(?:token|status\s[^\n;|&]*-t)|\bgcloud\s+auth\s+print|\baws\s+configure\s+(?:get|export)|\bpass\s+show\b|\bop\s+(?:read|item)\b/.test(command)) return true
  for (const words of lines) {
    const i = programAt(words)
    const program = name(words[i])
    // env alone lists every variable; a prefix has a program after it
    // env đứng một mình liệt kê mọi biến; là tiền tố thì có chương trình đi sau
    if (program === 'printenv' || (i >= words.length && words.some(w => name(w) === 'env')) || (/^(?:set|export|declare)$/.test(program) && !words.slice(i + 1).some(w => w !== '-p'))) return true
    for (const w of words.slice(i)) {
      const path = w.replace(/\\/g, '/')
      // a name inside quoted code: open('.env')
      // một cái tên nằm trong code có dấu nháy: open('.env')
      if (/(?:^|[\s"'=(/])(?:\.ssh|\.aws|\.gnupg|\.kube|\.docker|\.netrc|\.npmrc|\.pypirc|\.envrc|\.env)(?=[\s"'/)]|$)|\bid_(?:rsa|ed25519|ecdsa)\b/.test(w)) return true
      if (w.length > 300 || /\s/.test(w)) continue
      const named = path.replace(/^[-\w]+=|^@/, '')
      if (SECRET_PLACE.test(named) || ((/[/.]/.test(named) || READERS.test(program)) && !/^https?:/.test(named) && SECRET_FILE.test(named))) return true
    }
  }
  return false
}

function outward(words: string[]): boolean {
  const i = programAt(words)
  const program = name(words[i])
  const rest = words.slice(i + 1)
  const has = (re: RegExp) => rest.some(w => re.test(w))
  if (/^(?:ssh|scp|sftp|ftp|telnet|nc|ncat|netcat|socat|twine|mosh)$/.test(program)) return true
  if (program === 'rsync') return has(/^(?!-)[^/]*[^/\\]:/)
  if (program === 'curl') return has(/^(?:-T|-F|--upload-file|--form(?:-string)?)|^--data[\w-]*=@|^-d@/) || rest.some((w, n) => /^@/.test(w) && /^(?:-d|--data)/.test(rest[n - 1] ?? ''))
  if (program === 'wget') return has(/^--(?:post|body)-file/)
  if (/^(?:npm|yarn|pnpm|bun|cargo|gem|poetry|uv)$/.test(program)) return has(/^(?:publish|push|unpublish)$/)
  if (/^(?:docker|podman|helm)$/.test(program)) return has(/^push$/)
  if (/^(?:kubectl|terraform|tofu|pulumi|oc|helm)$/.test(program)) return has(/^(?:apply|delete|destroy|up|exec|replace|patch|upgrade|install|uninstall)$/)
  if (program === 'gh') return /^(?:release|secret|gist|repo|auth|ssh-key|variable)$/.test(rest[0] ?? '') && /^(?:create|upload|delete|edit|set|login|logout|add|remove|transfer|archive|rename)$/.test(rest[1] ?? '')
  // an ordinary push may go to the phone; one that deletes or rewrites what is on the server may not
  // đẩy bình thường được lên điện thoại; lệnh đẩy xoá hay viết lại thứ trên máy chủ thì không
  if (program === 'git' && rest.includes('push')) return has(/^(?:--delete|-d|--mirror|--prune|--force.*|:.+)$/)
  return false
}

/** Text that is run without being readable on the screen: decoded, downloaded, or handed to a shell by another program. */
/** Chữ được chạy mà không đọc được trên màn hình: được giải mã, tải về, hoặc do chương trình khác đưa cho một shell. */
function runsText(command: string, lines: string[][]): boolean {
  const bare = command.replace(/\\[\s\S]/g, '_').replace(/'[^']*'|"[^"]*"/g, '""')
  if (/\|\s*(?:\S*\/)?(?:sh|bash|zsh|dash|ksh|fish|pwsh|powershell|iex)\b(?!\s+-n\b)/.test(bare) || /\|\s*xargs\b[^\n;|&]*\b(?:sh|bash|zsh)\b/.test(bare)) return true
  const fetched = new Set<string>()
  for (const words of lines) {
    const i = programAt(words)
    const program = name(words[i])
    const rest = words.slice(i + 1)
    if (program === 'eval' || program === 'iex' || program === 'invoke-expression') return true
    if (/^(?:pwsh|powershell|cmd)$/.test(program)) return true
    if (SHELL_NAMES.test(program) && rest.some(w => /^(?:<\(|\$\(|`)/.test(w))) return true
    if (/^python[\d.]*$|^node$|^perl$|^ruby$/.test(program) && /base64|b64decode|fromhex|atob\(/.test(rest.join(' ')) && /\b(?:exec|eval|Function)\s*\(/.test(rest.join(' '))) return true
    // a file this command downloads, then runs or loads
    // một file lệnh này tải về, rồi chạy hoặc nạp
    if (RUNNERS.test(program) && rest.some(w => fetched.has(name(w)))) return true
    if (fetched.has(name(words[i]))) return true
    if (/^(?:curl|wget|aria2c|gh)$/.test(program)) {
      rest.forEach((w, n) => {
        const to = /^(?:-[a-zA-Z]*[oO]|--output|--output-document|>)$/.test(w) ? rest[n + 1] : /^(?:--output(?:-document)?=|>)(.+)$/.exec(w)?.[1]
        if (to) fetched.add(name(to))
        if (/^https?:/.test(w)) fetched.add(name(w.split(/[?#]/)[0]))
      })
      fetched.delete('')
    }
  }
  return false
}

// a program that takes its code from the command itself, and the ways that code deletes or has another program do it
// chương trình nhận mã của nó ngay từ lệnh, và các cách mã đó xoá hoặc nhờ chương trình khác xoá
const INTERPRETER = /(?:^|[\s;&|()`"'/])(?:pythonw?[\d.]*|pypy[\d.]*|node|nodejs|deno|bun|tsx|ts-node|perl[\d.]*|ruby[\d.]*|php[\d.]*|lua[\d.]*|osascript|[gmn]?awk)(?:\.exe)?(?=[\s;&|()`"'<]|$)/i
const CODE_DELETES = new RegExp([
  String.raw`\brmtree\b|\bremove_tree\b|\bremovedirs\b|\bsend2trash\b|\brimraf\b|\bFileUtils\s*\.\s*(?:rm|remove|safe_unlink)|\b(?:File|Dir)\s*\.\s*(?:delete|unlink|rmdir)\b`,
  String.raw`\b(?:unlink|rmdir|rm|remove)Sync\b|\b(?:unlink|rmdir)\s*(?:\(|["'$@])|\.\s*rm\s*\(|\bDeno\s*\.\s*remove`,
  String.raw`\bos\s*\.\s*(?:remove|unlink|rmdir)\b|\bfrom\s+(?:os|shutil)\s+import\b[^\n;]*(?:\bremove\b|\*)|\bimport\s+(?:os|shutil)\s+as\b[\s\S]*\.\s*remove\s*\(`,
  String.raw`\b(?:import|require)\b[^\n;]*\b(?:rm|unlink|rmdir)\b[^\n;]*\bfs\b|\bto\s+(?:delete|empty)\b`
].join('|'))
const CODE_RUNS = /\bsubprocess\b|\bchild_process\b|\bos\s*\.\s*(?:popen|exec|spawn|posix_spawn)|\b(?:system|popen)\s*(?:\(|["'])|\bexec(?:File)?(?:Sync)?\s*\(|\bspawn(?:Sync)?\s*\(|\bdo\s+shell\s+script\b|\bDeno\s*\.\s*Command\b|\bBun\s*\.\s*(?:spawn|\$)|\bqx\b/
const RUN_DELETES = /(?<![\w.$-])(?:rm|rmdir|unlink|shred)(?=["'\s]+(?:[-,$~./\w"'{]|\+))|(?<![\w-])-delete\b|\bgit\b["',\s][^\n;]*(?:\bclean\b|--hard\b)/

/** Whether code in this command deletes: what it takes is worked out while it runs, so it cannot be told here. The common ways to write it, not every one. */
/** Mã nằm trong lệnh này có xoá không: nó lấy những gì thì chỉ lúc chạy mới rõ, nên ở đây không biết được. Các cách viết phổ biến, không phải mọi cách. */
const codeDeletes = (command: string) => INTERPRETER.test(command) && (CODE_DELETES.test(command) || (CODE_RUNS.test(command) && RUN_DELETES.test(command)))

/** The parts of the command to draw in red: what deletes, throws away or overwrites, with what it is done to. */
/** Các đoạn của lệnh cần tô đỏ: thứ xoá, bỏ đi hay ghi đè, cùng thứ nó làm lên. */
function redParts(command: string): Array<[number, number]> {
  const out: Array<[number, number]> = []
  for (const m of command.matchAll(/(?<![\w./-])(?:rm|rmdir|unlink|shred)\s(?:"(?:\\.|[^"\\])*"|'[^']*'|[^\n;&|"'])*|(?<![\w-])-delete\b|(?<![\w./-])git\s(?:[^\n;&|]*\s)?(?:reset\s[^\n;&|]*--hard|clean\s|worktree\s+remove\s)[^\n;&|]*/g)) {
    const end = m.index + m[0].trimEnd().length
    if (end > m.index && out.length < 40) out.push([m.index, end])
  }
  return out
}

/** Whether this Bash call may be put to the phone. `input` is the call's whole input: an option the phone would not show keeps it here. */
/** Lệnh gọi Bash này có được đưa lên điện thoại không. `input` là toàn bộ đầu vào của lệnh gọi: có tuỳ chọn mà điện thoại sẽ không hiện thì ở lại đây. */
export function shellGate(input: unknown, place: ShellPlace): ShellVerdict {
  const args = (input && typeof input === 'object' ? input : {}) as Record<string, unknown>
  const command = args.command
  if (typeof command !== 'string' || !command.trim()) return { stay: 'option' }
  if (Object.keys(args).some(k => !['command', 'description', 'timeout', 'run_in_background'].includes(k))) return { stay: 'option' }
  if (command.length > SHELL_MAX_CHARS || command.split('\n').length > SHELL_MAX_LINES) return { stay: 'long' }
  if (HIDDEN.test(command) || HIDDEN.test(place.cwd)) return { stay: 'hidden' }
  return read(command, place, 0)
}

function read(command: string, place: ShellPlace, deep: number): ShellVerdict {
  if (deep > 3) return { stay: 'runs-text' }
  const lines = [...shellWords(command), ...shellWords(command, true)]
  if (secretIn(command, lines)) return { stay: 'secret' }
  const dangers = dangersIn(command)
  if (dangers.some(d => WORST.has(d.kind))) return { stay: 'danger' }
  if (lines.some(l => l.slice(0, programAt(l) + 1).some(w => ADMIN.has(name(w))))) return { stay: 'admin' }
  if (runsText(command, lines)) return { stay: 'runs-text' }
  if (OWN_CONFIG.test(command) || PROJECT_CONFIG.test(command) || (place.home && command.includes(`${place.home}/.claude/`)) ||
    lines.some(l => {
      const i = programAt(l)
      return AUTOSTART.test(name(l[i])) || (name(l[i]) === 'systemctl' && l.includes('enable')) ||
        (name(l[i]) === 'claude' && /dangerously|bypass|\b(?:mcp|config|plugin)\s+(?:add|set|install|update|enable|remove)/.test(l.join(' ')))
    })) return { stay: 'autostart' }
  if (lines.some(outward)) return { stay: 'outward' }
  const gone = deletes(command, place, settings(command))
  if (!gone || codeDeletes(command)) return { stay: 'delete' }
  // sh -c "…": the quoted command is read by the same rules
  // sh -c "…": lệnh trong dấu nháy được đọc theo cùng luật
  for (const l of lines) {
    const inner = innerScript(l)
    if (inner === undefined) continue
    const v = read(inner, place, deep + 1)
    if (v.stay) return v
    gone.push(...v.deletes)
  }
  return { dangers, marks: redParts(command), deletes: [...new Set(gone)] }
}
