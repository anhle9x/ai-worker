// A safety net for the few shell commands that destroy work and cannot be undone: deleting a whole folder,
// throwing away unsaved changes, overwriting the shared git server, deleting untracked files.
// Such a command is put to a person in plain words, whatever the permission mode: an automatic approval does not
// answer for them. It reads the command as text, so it catches the common forms, not every way to delete something.
// Lưới an toàn cho vài lệnh shell phá huỷ công việc và không hoàn tác được: xoá cả thư mục,
// bỏ các thay đổi chưa lưu, ghi đè máy chủ git dùng chung, xoá file chưa được theo dõi.
// Lệnh như vậy được đưa cho một người trả lời bằng lời thường, ở mọi chế độ quyền: bước tự duyệt không trả lời thay họ.
// Nó đọc lệnh dưới dạng chữ, nên bắt được các dạng phổ biến, không phải mọi cách xoá.
import { tx } from './lang'

// and a few that put the whole computer at risk: a script downloaded and run at once, macOS's check on downloaded apps
// turned off, a disk written to or erased, a file opened to every user and program
// và vài lệnh đặt cả máy vào rủi ro: một script tải về rồi chạy ngay, tắt bước kiểm app tải về của macOS,
// ghi thẳng ra hay xoá một ổ đĩa, mở một file cho mọi người dùng và chương trình
export type Danger = { kind: 'delete-folder' | 'reset-hard' | 'force-push' | 'clean' | 'pipe-to-shell' | 'quarantine-off' | 'disk-write' | 'open-permissions'; target: string }

// folders a build makes again, and the system's temporary folders: deleting them loses nothing
// các thư mục mà một lần build sẽ tạo lại, và thư mục tạm của hệ thống: xoá chúng không mất gì
const SAFE_NAMES = new Set(['node_modules', 'dist', 'build', 'out', '.next', '.cache', '.turbo', '__pycache__', '.pytest_cache', 'coverage'])
const SAFE_ROOTS = /^(\/private)?\/tmp\/.|^\/var\/folders\/./
const PREFIXES = new Set(['sudo', 'command', 'time', 'nohup', 'exec', 'env', 'xargs', 'timeout', 'gtimeout', 'nice'])
// their options that take the next word as a value: sudo -u an, xargs -n 1
// các tuỳ chọn của chúng lấy từ kế tiếp làm giá trị: sudo -u an, xargs -n 1
const PREFIX_VALUES: Record<string, RegExp> = {
  sudo: /^(?:-[ughpCDRTUrt]|--(?:user|group|host|prompt|chdir|chroot))$/,
  xargs: /^(?:-[nPILsdEJRS]|--(?:max-args|max-procs|max-lines|max-chars|delimiter))$/,
  env: /^(?:-[uCP]|--(?:unset|chdir))$/,
  timeout: /^(?:-[ks]|--(?:kill-after|signal))$/,
  gtimeout: /^(?:-[ks]|--(?:kill-after|signal))$/,
  nice: /^(?:-n|--adjustment)$/,
  exec: /^-a$/,
}
// words of the shell's own that stand before a command: a loop, a test, a group
// các từ của chính shell đứng trước một lệnh: vòng lặp, phép thử, nhóm lệnh
const OPENERS = new Set(['do', 'then', 'else', 'elif', 'if', 'while', 'until', '{', '!'])
const SHELLS = new Set(['sh', 'bash', 'zsh', 'dash'])
const WINDOWS_DELETERS = new Set(['remove-item', 'ri', 'del', 'erase', 'rd', 'rmdir'])
const DISK_ERASERS = new Set(['erasedisk', 'erasevolume', 'zerodisk', 'randomdisk', 'secureerase', 'partitiondisk', 'reformat'])
// a download handed straight to a program that runs it: curl … | sh, wget -O- … | python, iwr … | iex
// một bản tải về được đưa thẳng cho chương trình chạy nó: curl … | sh, wget -O- … | python, iwr … | iex
const PIPE_TO_SHELL = /\b(?:curl|wget|iwr|irm|invoke-webrequest|invoke-restmethod)\b[^;&\n|]*\|\s*(?:sudo\s+(?:-\S+\s+)*)?(?:sh|bash|zsh|dash|ksh|python3?|perl|ruby|node|iex|invoke-expression)\b/i
const RUN_DOWNLOAD = /\b(?:iex|invoke-expression)\b[^\n;]*\(\s*(?:iwr|irm|invoke-webrequest|invoke-restmethod|\(?\s*new-object\s+net\.webclient)/i
const FETCHED = /^\s*(?:\$\(|`|<\()\s*(?:curl|wget)\b/
const URL_IN = /https?:\/\/[^\s'"|;)]+/

/** A command line cut into its commands (at `;`, `&&`, `||`, `|`, `&`, a new line), each cut into words; quotes keep a word whole. `groups` also cuts at round brackets, so what runs inside ( ) or $( ) is a command of its own. */
/** Một dòng lệnh cắt thành từng lệnh (ở `;`, `&&`, `||`, `|`, `&`, xuống dòng), mỗi lệnh cắt thành từng từ; dấu nháy giữ nguyên một từ. `groups` còn cắt ở ngoặc tròn, để thứ chạy trong ( ) hay $( ) là một lệnh riêng. */
export function shellWords(command: string, groups = false): string[][] {
  const lines: string[][] = [[]]
  let word = ''
  let has = false
  let quote = ''
  const flush = () => {
    if (has) lines[lines.length - 1]!.push(word)
    word = ''
    has = false
  }
  for (let i = 0; i < command.length; i++) {
    const c = command[i]!
    const next = command[i + 1] ?? ''
    // a backslash takes the next character as it is, the way the shell does: x\" is x and a quote, not the start of a
    // quoted word, so "rm -rf x\" ~ \"y" cannot hide ~ inside one word. Before a letter it is kept, for Windows paths.
    // dấu gạch ngược lấy ký tự kế tiếp đúng như nó, như shell làm: x\" là x và một dấu nháy, không phải mở một từ
    // trong nháy, nên "rm -rf x\" ~ \"y" không giấu được ~ trong một từ. Trước một chữ cái thì giữ lại, cho đường dẫn Windows.
    if (c === '\\' && quote !== "'" && next && (quote ? /["\\$`]/.test(next) : /[\s"'\\;|&()<>$`]/.test(next))) {
      i++
      if (next === '\n') continue
      word += next
      has = true
      continue
    }
    if (quote) {
      if (c === quote) quote = ''
      else word += c
      continue
    }
    if (c === '"' || c === "'") {
      quote = c
      has = true
    } else if (c === ';' || c === '\n' || c === '|' || (c === '&' && next !== '>' && !/[<>]/.test(command[i - 1] ?? '')) || (groups && (c === '(' || c === ')'))) {
      // the & of 2>&1, >&2 and &> joins outputs and ends no command
      // dấu & trong 2>&1, >&2 và &> gộp đầu ra, không kết thúc lệnh nào
      flush()
      lines.push([])
      if (next === c && c !== '(' && c !== ')') i++
    } else if (/\s/.test(c)) {
      flush()
    } else {
      word += c
      has = true
    }
  }
  flush()
  return lines.filter(l => l.length)
}

const base = (word: string) => word.split(/[\\/]/).pop() ?? word

/** Whether deleting this path loses nothing: a build folder by name, or something under the system's temporary folder. */
/** Xoá đường dẫn này có không mất gì hay không: một thư mục build theo tên, hoặc thứ nằm trong thư mục tạm của hệ thống. */
function isSafeTarget(target: string): boolean {
  const path = target.replace(/[\\/]\*$/, '').replace(/[\\/]+$/, '')
  if (!path || /(^|[\\/])\.\.([\\/]|$)/.test(path) || /[$~*?`]/.test(path)) return false
  return SAFE_ROOTS.test(path) || SAFE_NAMES.has(base(path))
}

/** A temporary folder the command itself names in a variable. `whole`: only the variable alone counts, not a path below it. */
/** Một thư mục tạm mà chính lệnh đặt tên trong một biến. `whole`: chỉ tính khi dùng riêng biến đó, không tính đường dẫn bên dưới nó. */
type Temps = Map<string, { path: string; whole: boolean }>

// a new folder from mktemp, in the system's temporary folder; or a plain path below it
// một thư mục mới từ mktemp, trong thư mục tạm của hệ thống; hoặc một đường dẫn thường bên dưới thư mục đó
const NEW_TEMP = String.raw`\$\(\s*mktemp\s+-d(?:\s+-t\s+[\w.-]+|\s+"?(?:(?:\/private)?\/tmp|\$TMPDIR|\$\{TMPDIR(?::-\/tmp)?\})\/[\w.-]+"?)?(?:\s+2>\s*\/dev\/null)?\s*\)`
const TEMP_PATH = String.raw`(?:\/private)?\/tmp\/[\w.\/-]+|\/var\/folders\/[\w.\/-]+`
const TEMP_SET = new RegExp(String.raw`(?<![^\s;&|])([A-Za-z_]\w*)=(?:"(${NEW_TEMP}|${TEMP_PATH})"|(${NEW_TEMP}|${TEMP_PATH}))(?=[\s;&|]|$)`, 'g')
/** Whether a setting between `from` and `to` always happens: a line of its own, not after && or ||, not inside a test, a loop, a function, a pipe or quotes. */
/** Một lệnh gán nằm giữa `from` và `to` có chắc chắn xảy ra không: đứng riêng một dòng, không sau && hay ||, không nằm trong phép thử, vòng lặp, hàm, ống hay dấu nháy. */
function always(command: string, from: number, to: number): boolean {
  if (!/^[ \t]*(?:;|\n|&&|\|\||$)/.test(command.slice(to))) return false
  const before = command.slice(0, from).replace(/\\[^\n]/g, '_').replace(/'[^']*'|"[^"]*"/g, '_').replace(/\$\([^()]*\)|\$\{\w+\}/g, '_')
  if (!before.trim()) return true
  if (/["'`(){}\\]|<<|(?:^|[\s;&|])(?:if|then|else|elif|for|while|until|do|case|select|function)(?![\w=])/.test(before)) return false
  // the rest of a line after # is a comment, and sets nothing
  // phần còn lại của dòng sau dấu # là chú thích, không gán gì
  return /[;\n][ \t]*$/.test(before) && !/#[^\n]*$/.test(before) && !/[&|]$/.test(before.trim())
}

/** The variables that can only hold a temporary folder: set once in this command, to one, and by nothing else. Unsure means left out, so the person is asked. */
/** Các biến chỉ có thể chứa một thư mục tạm: được gán đúng một lần trong lệnh này, bằng một thư mục tạm, và không bị thứ gì khác gán. Không chắc thì bỏ ra, nên người dùng vẫn được hỏi. */
function ownTemps(command: string): Temps {
  const temps: Temps = new Map()
  // these can set any variable from text that is not here; a changed TMPDIR puts mktemp's folder anywhere
  // những lệnh này có thể gán bất kỳ biến nào từ chữ không có ở đây; TMPDIR bị đổi thì thư mục của mktemp nằm ở đâu cũng được
  if (/(?<![^\s;&|(])(?:eval|source|\.)\s|\bTMPDIR\+?=/.test(command)) return temps
  for (const m of command.matchAll(TEMP_SET)) {
    const name = m[1]!
    const value = (m[2] ?? m[3])!
    const made = value.startsWith('$')
    if (!made && !isSafeTarget(value)) continue
    // set again, or by a command that sets variables: which value the delete sees is not known
    // bị gán lại, hoặc bị một lệnh chuyên gán biến: không biết lệnh xoá sẽ thấy giá trị nào
    if ([...command.matchAll(new RegExp(`(?<!\\w)${name}(?:\\[[^\\]]*\\])?\\s*[-+*/%&|^]?=`, 'g'))].length !== 1) continue
    if (new RegExp(`\\b(?:read|for|select|mapfile|readarray|getopts|printf\\s+-v|unset)\\b[^;\\n]*(?<![$\\w{])${name}(?!\\w)|\\$\\{${name}:?=`).test(command)) continue
    // where the setting may not have happened, or mktemp failed, the variable is empty: deleting "" does nothing, but "$d/x" would be /x. A name in
    // capitals may come from outside instead, such as HOME, so it counts only when the setting always happens
    // nơi lệnh gán có thể đã không xảy ra, hoặc mktemp hỏng, thì biến rỗng: xoá "" không làm gì, nhưng "$d/x" sẽ là /x. Tên viết hoa có thể mang giá trị
    // từ bên ngoài, như HOME, nên chỉ được tính khi lệnh gán chắc chắn xảy ra
    const sure = always(command, m.index, m.index + m[0].length)
    if (!sure && !/[a-z]/.test(name)) continue
    temps.set(name, { path: made ? '/tmp/new' : value, whole: made || !sure })
  }
  return temps
}

/** The target with a temporary folder's variable written out, or as it was. */
/** Đích xoá với biến của thư mục tạm được viết ra, hoặc giữ nguyên. */
function opened(word: string, temps: Temps): string {
  // the ) that ends a group, left on the last word when the command is read as written
  // dấu ) đóng một nhóm, dính vào từ cuối khi lệnh được đọc nguyên như đã viết
  const target = word.includes('(') ? word : word.replace(/\)+$/, '')
  const m = /^\$(?:([A-Za-z_]\w*)|\{([A-Za-z_]\w*)\})(\/.*)?$/s.exec(target)
  const temp = m && temps.get((m[1] ?? m[2])!)
  return !temp || (temp.whole && m[3]) ? target : temp.path + (m[3] ?? '')
}

function inGit(words: string[]): Danger | undefined {
  // skip git's own options before the subcommand: -C <path>, -c <name=value>, --git-dir=...
  // bỏ qua các tuỳ chọn của chính git đứng trước lệnh con: -C <path>, -c <name=value>, --git-dir=...
  let i = 0
  while (i < words.length && words[i]!.startsWith('-')) i += words[i] === '-C' || words[i] === '-c' ? 2 : 1
  const rest = words.slice(i + 1)
  const short = (letter: string) => rest.some(w => /^-[A-Za-z]+$/.test(w) && w.includes(letter))
  switch (words[i]) {
    case 'reset':
      return rest.includes('--hard') ? { kind: 'reset-hard', target: '' } : undefined
    case 'push':
      // --force-with-lease refuses when someone else pushed in between: it is the careful form
      // --force-with-lease từ chối khi có người khác vừa đẩy lên: đó là dạng cẩn thận
      return rest.includes('--force') || short('f') || rest.some(w => /^\+[^+]/.test(w)) ? { kind: 'force-push', target: rest.filter(w => !w.startsWith('-')).join(' ') } : undefined
    case 'clean':
      return (rest.includes('--force') || short('f')) && !rest.includes('--dry-run') && !short('n') ? { kind: 'clean', target: '' } : undefined
    default:
      return undefined
  }
}

/** Where the program's own name is in one command's words: past the shell's words, settings, and prefixes such as sudo with their options. */
/** Tên của chính chương trình nằm ở đâu trong các từ của một lệnh: sau các từ của shell, lệnh gán, và tiền tố như sudo cùng tuỳ chọn của nó. */
export function programAt(words: string[]): number {
  let i = 0
  for (; i < words.length; i++) {
    const word = words[i]!
    if (OPENERS.has(word) || /^[A-Za-z_][A-Za-z0-9_]*=/.test(word)) continue
    if (!PREFIXES.has(word)) break
    while (words[i + 1]?.startsWith('-')) i += PREFIX_VALUES[word]?.test(words[i + 1]!) ? 2 : 1
    if (/^g?timeout$/.test(word)) i++
  }
  return i
}

/** The script of `sh -c "…"`, or undefined when these words are not that. */
/** Script của `sh -c "…"`, hoặc undefined khi các từ này không phải vậy. */
export function innerScript(words: string[]): string | undefined {
  const i = programAt(words)
  if (!SHELLS.has(base(words[i] ?? '').toLowerCase())) return undefined
  const c = words.findIndex((w, n) => n > i && /^-[a-z]*c[a-z]*$/.test(w))
  return c >= 0 ? words[c + 1] : undefined
}

function inOne(words: string[], temps: Temps): Danger | undefined {
  const i = programAt(words)
  const program = base(words[i] ?? '').toLowerCase()
  const rest = words.slice(i + 1)
  if (program === 'git') return inGit(rest)
  // sh -c "…": the command to look at is the quoted one
  // sh -c "…": lệnh cần xem là lệnh nằm trong dấu nháy
  if (SHELLS.has(program)) {
    // bash -c "$(curl …)" and bash <(curl …): a downloaded script run as it arrives
    // bash -c "$(curl …)" và bash <(curl …): một script tải về được chạy ngay khi tới
    const fetched = rest.find(w => FETCHED.test(w))
    if (fetched) return { kind: 'pipe-to-shell', target: URL_IN.exec(rest.join(' '))?.[0] ?? '' }
    const c = rest.indexOf('-c')
    return c >= 0 && rest[c + 1] ? destructiveCommand(rest[c + 1]!) : undefined
  }
  if (program === 'xattr') {
    // removing com.apple.quarantine, or clearing every attribute (-c), lets a downloaded app skip macOS's check
    // gỡ com.apple.quarantine, hoặc xoá mọi thuộc tính (-c), cho app tải về bỏ qua bước kiểm của macOS
    const flags = rest.filter(w => /^-[A-Za-z]+$/.test(w)).join('')
    const targets = rest.filter(w => !w.startsWith('-') && w !== 'com.apple.quarantine')
    if ((flags.includes('d') && rest.includes('com.apple.quarantine')) || flags.includes('c')) return { kind: 'quarantine-off', target: targets.join(' ') }
    return undefined
  }
  if (program === 'spctl') return rest.some(w => /^--(master|global)-disable$/.test(w)) ? { kind: 'quarantine-off', target: 'Gatekeeper' } : undefined
  if (program === 'dd') {
    const out = rest.find(w => /^of=\/dev\//.test(w))
    return out ? { kind: 'disk-write', target: out.slice(3) } : undefined
  }
  if (/^mkfs(\.|$)/.test(program)) return { kind: 'disk-write', target: rest.filter(w => !w.startsWith('-')).pop() ?? '' }
  if (program === 'diskutil') return DISK_ERASERS.has((rest[0] ?? '').toLowerCase()) ? { kind: 'disk-write', target: rest.slice(1).join(' ') } : undefined
  if (program === 'chmod') {
    // 777 or 666, or write for "others" or "all": every user and program on the computer may change the file
    // 777 hay 666, hoặc quyền ghi cho "others" hay "all": mọi người dùng và chương trình trên máy đổi được file
    const open = rest.find(w => /^0?[0-7]?[67][67][67]$/.test(w) && /[2367]$/.test(w) || /^[ugo]*[ao][ugo]*[+=][rwxXst]*w/.test(w))
    return open ? { kind: 'open-permissions', target: rest.filter(w => !w.startsWith('-') && w !== open).join(' ') } : undefined
  }
  // find … -exec rm -rf {} +, and the like: the deleting program sits further along
  // find … -exec rm -rf {} +, và tương tự: chương trình xoá nằm ở phía sau
  const at = program === 'rm' ? i : words.findIndex((w, n) => n > i && base(w) === 'rm' && /^-exec/.test(words[n - 1] ?? ''))
  if (at >= 0) {
    const after = words.slice(at + 1)
    const flags = after.filter(w => w.startsWith('-'))
    if (!flags.some(w => w === '--recursive' || /^-[A-Za-z]*[rR]/.test(w))) return undefined
    const targets = after.filter(w => !w.startsWith('-') && w !== '+' && w !== ';')
    const unsafe = targets.find(t => !isSafeTarget(opened(t, temps)))
    return unsafe !== undefined || !targets.length ? { kind: 'delete-folder', target: unsafe ?? '' } : undefined
  }
  if (WINDOWS_DELETERS.has(program)) {
    // rmdir alone only removes an empty folder; -Recurse or /s takes everything inside
    // rmdir một mình chỉ xoá thư mục rỗng; -Recurse hoặc /s lấy đi mọi thứ bên trong
    if (!rest.some(w => /^-r/i.test(w) || /^\/s$/i.test(w))) return undefined
    const targets = rest.filter(w => !/^[-/][A-Za-z]+$/.test(w))
    const unsafe = targets.find(t => !isSafeTarget(t))
    return unsafe !== undefined || !targets.length ? { kind: 'delete-folder', target: unsafe ?? '' } : undefined
  }
  return undefined
}

// python reading a download as data: `python3 -m json.tool`, or `python3 -c` with code written in the command itself that reads JSON and
// has no way to run what it read. `python3` alone and `python3 -` run the download, and are never this
// python đọc một bản tải về như dữ liệu: `python3 -m json.tool`, hoặc `python3 -c` với code viết ngay trong lệnh, đọc JSON và không có
// cách nào chạy thứ nó đọc. `python3` trần và `python3 -` chạy bản tải về, nên không bao giờ là trường hợp này
const PY_READER = /\|[ \t]*python3?(?:[ \t]+-[IESsBbuq]+)*[ \t]+(?:-m[ \t]+json\.tool(?![\w.])|-c[ \t]*\u0001(\d+)\u0001(?=[\s;&|)]|$))/g
const PY_IMPORTS = new Set(['json', 'sys', 're', 'datetime', 'collections', 'itertools', 'textwrap', 'math', 'html', 'csv', 'time', 'string', 'operator', 'functools', 'statistics'])
const PY_RUNS = /\b(?:exec|eval|compile|system|popen|subprocess|spawn\w*|fork\w*|getattr|setattr|globals|locals|vars|builtins|breakpoint|input|open|pickle|marshal|ctypes|runpy|importlib|modules)\b|__/i
function readsJson(quoted: string): boolean {
  // in double quotes the shell writes into the code before python sees it
  // trong nháy kép, shell viết vào code trước khi python thấy nó
  if (quoted.startsWith('"') && /[$`]/.test(quoted)) return false
  const code = quoted.slice(1, -1)
  if (!/\bjson\.loads?\s*\(/.test(code) || PY_RUNS.test(code)) return false
  if (/\bfrom\b[^\n;]*\bimport\b/.test(code)) return false
  return [...code.matchAll(/\bimport\b([^\n;]*)/g)].every(m => m[1]!.split(',').every(n => PY_IMPORTS.has(n.trim().split(/\s+as\s+/)[0]!)))
}

/** Whether every download piped to a program in this line only goes to python reading it as JSON. */
/** Mọi bản tải về được đổ vào một chương trình trong dòng này có đều chỉ tới python đọc nó như JSON không. */
function onlyReadsJson(command: string): boolean {
  // a $'…' string or a here-document is quoted by other rules than those read here: not sure, so no
  // chuỗi $'…' hay here-document theo luật nháy khác với luật đọc ở đây: không chắc, nên là không
  if (/\$['"]|<<|\u0001/.test(command)) return false
  const kept: string[] = []
  const bare = command.replace(/\\[\s\S]|'[^']*'|"(?:\\[\s\S]|[^"\\])*"/g, m => (m[0] === '\\' ? '_' : `\u0001${kept.push(m) - 1}\u0001`))
  if (!PIPE_TO_SHELL.test(bare)) return false
  // the reader is taken out, so what follows it is seen: curl … | python3 -c '…' | sh is still a download into sh
  // phần đọc được bỏ ra, để thấy thứ đi sau nó: curl … | python3 -c '…' | sh vẫn là tải về rồi đổ vào sh
  return !PIPE_TO_SHELL.test(bare.replace(PY_READER, (all, n?: string) => (n === undefined || readsJson(kept[Number(n)]!) ? ' ' : all)))
}

/** The first thing in a command line that destroys work, or undefined when there is none. */
/** Thứ đầu tiên trong một dòng lệnh phá huỷ công việc, hoặc undefined khi không có. */
export function destructiveCommand(command: string): Danger | undefined {
  return dangersIn(command, true)[0]
}

/** Everything in a command line that destroys work, each kind and target once; `first` stops at the first. */
/** Mọi thứ trong một dòng lệnh phá huỷ công việc, mỗi loại và đích một lần; `first` thì dừng ở cái đầu tiên. */
export function dangersIn(command: string, first = false): Danger[] {
  const all: Danger[] = []
  const add = (d: Danger) => { if (!all.some(x => x.kind === d.kind && x.target === d.target)) all.push(d) }
  // a pipe joins two commands, so it is read on the line itself, with what is inside quotes left out (a commit message
  // that mentions curl | sh runs nothing); bash -c "…" is read again below, on its own
  // ống nối hai lệnh, nên được đọc trên chính dòng lệnh, bỏ qua phần trong dấu nháy (lời commit nhắc tới curl | sh
  // thì không chạy gì); bash -c "…" được đọc lại riêng ở dưới
  // an escaped character is no quote: curl … \" | sh \" still pipes into sh
  // ký tự đã thoát không phải dấu nháy: curl … \" | sh \" vẫn đổ vào sh
  const bare = command.replace(/\\[\s\S]/g, '_').replace(/'[^']*'|"[^"]*"/g, '""')
  if ((PIPE_TO_SHELL.test(bare) && !onlyReadsJson(command)) || RUN_DOWNLOAD.test(bare)) add({ kind: 'pipe-to-shell', target: URL_IN.exec(command)?.[0] ?? '' })
  const temps = ownTemps(command)
  // read twice, as written and cut at round brackets: bash <(curl …) shows only whole, (rm -rf src) only when cut
  // đọc hai lần, nguyên như đã viết và cắt ở ngoặc tròn: bash <(curl …) chỉ thấy khi để nguyên, (rm -rf src) chỉ thấy khi cắt
  for (const words of [...shellWords(command), ...shellWords(command, true)]) {
    if (first && all.length) break
    const found = inOne(words, temps)
    if (found) add(found)
    const inner = first ? undefined : innerScript(words)
    if (inner) dangersIn(inner).forEach(add)
  }
  return all
}

// The note a destructive command carries into the permission box. The app's box shows the command's own description,
// the line Claude wrote for it, and not the reason a hook gives: so the warning takes that line's place, and what
// Claude wrote follows it.
// Lời ghi chú mà một lệnh phá huỷ mang vào hộp xin phép. Hộp của app hiện phần mô tả của chính lệnh,
// dòng Claude viết cho nó, chứ không hiện lý do mà một hook đưa ra: nên câu cảnh báo thế chỗ dòng đó,
// và điều Claude viết đi theo sau.
export function dangerNote(d: Danger, written: unknown): string {
  const note = typeof written === 'string' ? written.trim() : ''
  return note ? `${dangerQuestion(d)} ${tx('Claude wrote: {note}', { note })}` : dangerQuestion(d)
}

/** What the permission dialog tells the person, in plain words: what is about to happen and that it cannot be undone. */
/** Điều hộp xin phép nói với người dùng, bằng lời thường: điều gì sắp xảy ra và rằng nó không hoàn tác được. */
export function dangerQuestion(d: Danger): string {
  const only = tx('Allow it only if that is what you want.')
  switch (d.kind) {
    case 'delete-folder':
      return d.target
        ? `${tx('This deletes a whole folder and everything in it: {target}. It cannot be brought back.', { target: d.target })} ${only}`
        : `${tx('This deletes whole folders and everything in them. They cannot be brought back.')} ${only}`
    case 'reset-hard':
      return `${tx('This throws away every change in this project that is not saved in git yet (git reset --hard). They cannot be brought back.')} ${only}`
    case 'force-push':
      return `${tx('This overwrites what is on the shared git server with what is on this computer (git push --force). Work that others put there can be lost.')} ${only}`
    case 'clean':
      return `${tx('This deletes every file in this project that git does not track (git clean). They cannot be brought back.')} ${only}`
    case 'pipe-to-shell':
      return `${d.target ? tx('This downloads a script and runs it at once, without anyone reading it first: {target}. A changed script can do anything this computer allows.', { target: d.target }) : tx('This downloads a script and runs it at once, without anyone reading it first. A changed script can do anything this computer allows.')} ${only}`
    case 'quarantine-off':
      return `${d.target ? tx('This turns off macOS\'s check on a downloaded app (Gatekeeper), so it runs without Apple\'s warning: {target}.', { target: d.target }) : tx('This turns off macOS\'s check on downloaded apps (Gatekeeper), so they run without Apple\'s warning.')} ${only}`
    case 'disk-write':
      return `${tx('This writes straight to a disk or erases it: {target}. Everything on it can be lost.', { target: d.target || '?' })} ${only}`
    case 'open-permissions':
      return `${d.target ? tx('This lets every user and program on this computer change {target}.', { target: d.target }) : tx('This lets every user and program on this computer change these files.')} ${only}`
  }
}
