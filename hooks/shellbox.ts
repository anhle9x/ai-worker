// The sealed box a shell command travels in, from this computer to its owner's phone, and the check of the phone's answer. The team
// server and Telegram carry the box and cannot read it: the key is made here, shown once on this screen, and typed by the person in the
// window inside Telegram; it is never sent to the server. server/static/tg-app.js holds the other half, on WebCrypto.
// The plugin engine has SHA-256 and secure random bytes and no cipher, so everything is built from HMAC-SHA-256 (RFC 2104): the bytes are
// covered with HMAC(Kenc, nonce || i) block by block (counter mode, a new nonce of 128 bits each time), then signed with Kmac
// (encrypt-then-MAC). The answer is signed with a third key over this very box, so it fits no other request and cannot be turned around.
// Anything that does not check out counts as no answer: the prompt shows on this computer.
// Hộp niêm phong chở một lệnh shell từ máy này tới điện thoại của chủ máy, và phép kiểm câu trả lời của điện thoại. Máy chủ nhóm và
// Telegram chở hộp mà không đọc được: khoá sinh ở đây, hiện một lần trên màn hình này, và người dùng gõ vào khung bên trong Telegram;
// khoá không bao giờ gửi lên máy chủ. server/static/tg-app.js giữ nửa còn lại, chạy trên WebCrypto.
// Engine plugin có SHA-256 và byte ngẫu nhiên an toàn, không có thuật toán mã hoá, nên mọi thứ dựng từ HMAC-SHA-256 (RFC 2104): các byte
// được che bằng HMAC(Kenc, nonce || i) theo từng khối (chế độ đếm, mỗi lần một nonce 128 bit mới), rồi ký bằng Kmac (mã hoá trước, ký
// sau). Câu trả lời ký bằng khoá thứ ba trên chính hộp này, nên không khớp yêu cầu nào khác và không đảo ngược được.
// Thứ gì không khớp đều coi như không có trả lời: hộp hỏi hiện trên máy này.
import { sha256Hex } from './team'

type Bytes = Uint8Array
const text = (s: string): Bytes => new TextEncoder().encode(s)

export function fromHex(hex: string): Bytes {
  return Uint8Array.from(hex.match(/../g) ?? [], h => parseInt(h, 16))
}
export function sha256(data: Bytes): Bytes {
  return fromHex(sha256Hex(data))
}
function join(...parts: Bytes[]): Bytes {
  const out = new Uint8Array(parts.reduce((n, p) => n + p.length, 0))
  let at = 0
  for (const p of parts) {
    out.set(p, at)
    at += p.length
  }
  return out
}

/** HMAC-SHA-256 (RFC 2104). */
/** HMAC-SHA-256 (RFC 2104). */
export function hmac(key: Bytes, data: Bytes): Bytes {
  const k = new Uint8Array(64)
  k.set(key.length > 64 ? sha256(key) : key)
  return sha256(join(k.map(b => b ^ 0x5c), sha256(join(k.map(b => b ^ 0x36), data))))
}

const B64 = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_'
/** Base64 for addresses (RFC 4648, section 5), with no = at the end. */
/** Base64 dùng được trong địa chỉ (RFC 4648, mục 5), không có dấu = ở cuối. */
export function b64url(data: Bytes): string {
  let out = ''
  for (let i = 0; i < data.length; i += 3) {
    const n = (data[i]! << 16) | ((data[i + 1] ?? 0) << 8) | (data[i + 2] ?? 0)
    out += B64[n >> 18]! + B64[(n >> 12) & 63]! + (i + 1 < data.length ? B64[(n >> 6) & 63]! : '') + (i + 2 < data.length ? B64[n & 63]! : '')
  }
  return out
}

/** Bytes from the engine's secure randomness; throws when it has none, so no key or box is ever made from a guessable number. */
/** Byte từ nguồn ngẫu nhiên an toàn của engine; báo lỗi khi không có, để không khoá hay hộp nào sinh từ một số đoán được. */
export function randomBytes(n: number): Bytes {
  const c = (globalThis as { crypto?: { getRandomValues?: (a: Uint8Array) => Uint8Array } }).crypto
  if (!c?.getRandomValues) throw new Error('no secure randomness')
  return c.getRandomValues(new Uint8Array(n))
}

// the letters of the server's own codes (server/board/phone.py), with none that look alike: 20 of them are 98 bits
// bộ chữ của các mã do máy chủ cấp (server/board/phone.py), không có chữ nào nhìn giống nhau: 20 chữ là 98 bit
export const CODE_ALPHABET = 'ABCDEFGHJKMNPQRSTVWXYZ23456789'
const SECRET_LETTERS = 20
const CHECK_LETTERS = 4
/** How long a shell code is good for: past it, the person makes a new one at the computer. */
/** Một mã shell dùng được bao lâu: quá hạn thì người dùng tạo mã mới tại máy. */
export const SHELL_KEY_MS = 30 * 86_400_000

function checkLetters(secret: string): string {
  return Array.from(sha256(text(`aiw-shell-check|${secret}`)).slice(0, CHECK_LETTERS), b => CODE_ALPHABET[b % CODE_ALPHABET.length]).join('')
}

/** A new shell code: 20 random letters and 4 that catch a typing mistake. */
/** Một mã shell mới: 20 chữ ngẫu nhiên và 4 chữ để bắt lỗi gõ. */
export function newShellCode(random: (n: number) => Bytes = randomBytes): string {
  let secret = ''
  while (secret.length < SECRET_LETTERS) {
    // a byte of 240 or more is thrown away: 240 is 8 times 30, so every letter is as likely as the next
    // byte từ 240 trở lên bị bỏ: 240 là 8 lần 30, nên chữ nào cũng có khả năng như nhau
    for (const b of random(32)) if (b < 240 && secret.length < SECRET_LETTERS) secret += CODE_ALPHABET[b % CODE_ALPHABET.length]
  }
  return secret + checkLetters(secret)
}

/** The code as the person reads it: groups of four. */
/** Mã theo cách người dùng đọc: từng nhóm bốn chữ. */
export function shownCode(code: string): string {
  return code.match(/.{1,4}/g)?.join('-') ?? ''
}

export type ShellKeys = { id: string; enc: Bytes; mac: Bytes; ans: Bytes }

/** The keys a code stands for, or undefined when it is not a whole, right code. `id` names the key in the open and says nothing about it. */
/** Các khoá mà một mã đại diện, hoặc undefined khi đó không phải mã đủ và đúng. `id` gọi tên khoá ở chỗ ai cũng thấy và không cho biết gì về nó. */
export function shellKeys(code: unknown): ShellKeys | undefined {
  if (typeof code !== 'string') return undefined
  const clean = code.replace(/[\s-]/g, '').toUpperCase()
  const secret = clean.slice(0, SECRET_LETTERS)
  if (clean.length !== SECRET_LETTERS + CHECK_LETTERS || [...clean].some(c => !CODE_ALPHABET.includes(c)) || clean.slice(SECRET_LETTERS) !== checkLetters(secret)) return undefined
  const part = (name: string) => hmac(text(secret), text(`aiw-shell-v1|${name}`))
  return { id: b64url(part('id').slice(0, 9)), enc: part('enc'), mac: part('mac'), ans: part('ans') }
}

/** What the phone shows: the command as it will run, the folder, the warning ('' for none), and the parts of the command to draw in red, as [start, end) in UTF-16 units. */
/** Những gì điện thoại hiện: lệnh đúng như sẽ chạy, thư mục, câu cảnh báo ('' khi không có), và các đoạn của lệnh cần tô đỏ, dạng [đầu, cuối) theo đơn vị UTF-16. */
export type ShellAsk = { command: string; folder: string; warning: string; marks: Array<[number, number]> }

// the box is filled up to one of these sizes, so its length tells little about the command's; 4000 characters of Vietnamese are up to
// 12000 bytes, and with the folder and the warning they fit the last one
// hộp được đệm tới một trong các cỡ này, nên độ dài của nó cho biết rất ít về độ dài lệnh; 4000 ký tự tiếng Việt tối đa 12000 byte, cùng
// thư mục và câu cảnh báo vẫn vừa cỡ cuối
export const BOX_SIZES = [512, 2048, 4096, 8192, 16_384] as const

function cover(key: Bytes, nonce: Bytes, data: Bytes): Bytes {
  const out = new Uint8Array(data.length)
  for (let i = 0; i * 32 < data.length; i++) {
    const pad = hmac(key, join(nonce, Uint8Array.of(i >>> 24, (i >>> 16) & 255, (i >>> 8) & 255, i & 255)))
    for (let j = i * 32; j < data.length && j < (i + 1) * 32; j++) out[j] = data[j]! ^ pad[j - i * 32]!
  }
  return out
}

export type SealedBox = { box: string; rid: string; expires: number }

/** One request sealed for the phone: `1.<key id>.<request id>.<expires, ms>.<nonce>.<covered bytes>.<signature>`. Undefined when it does not fit the largest size: the prompt then stays here. */
/** Một yêu cầu đã niêm phong cho điện thoại: `1.<mã khoá>.<mã yêu cầu>.<hạn, ms>.<nonce>.<byte đã che>.<chữ ký>`. Undefined khi không vừa cỡ lớn nhất: hộp hỏi khi đó ở lại đây. */
export function sealAsk(keys: ShellKeys, ask: ShellAsk, expires: number, random: (n: number) => Bytes = randomBytes): SealedBox | undefined {
  // the first four bytes say how long the message is; the zeros after it are padding
  // bốn byte đầu ghi độ dài của nội dung; các số 0 phía sau là phần đệm
  const body = text(JSON.stringify({ c: ask.command, d: ask.folder, w: ask.warning, m: ask.marks }))
  const size = BOX_SIZES.find(n => n >= body.length + 4)
  if (!size) return undefined
  const open = new Uint8Array(size)
  open.set([body.length >>> 24, (body.length >>> 16) & 255, (body.length >>> 8) & 255, body.length & 255])
  open.set(body, 4)
  const rid = b64url(random(16))
  const nonce = random(16)
  const head = `1.${keys.id}.${rid}.${expires}.${b64url(nonce)}.${b64url(cover(keys.enc, nonce, open))}`
  return { box: `${head}.${b64url(hmac(keys.mac, text(`aiw-shell-box|${head}`)))}`, rid, expires }
}

/** The signature the phone gives with one answer to one box. */
/** Chữ ký điện thoại đưa kèm một câu trả lời cho một hộp. */
export function answerSeal(keys: ShellKeys, sealed: SealedBox, decision: 'allow' | 'deny'): string {
  return b64url(hmac(keys.ans, text(`aiw-shell-v1|${sealed.rid}|${decision}|${b64url(sha256(text(sealed.box)))}|${keys.id}|${sealed.expires}`)))
}

/** The answer when its seal is right for this very request and it is not too late; undefined for everything else. */
/** Câu trả lời khi chữ ký đúng cho chính yêu cầu này và chưa quá hạn; mọi trường hợp khác là undefined. */
export function checkAnswer(keys: ShellKeys, sealed: SealedBox, state: unknown, seal: unknown, now: number): 'allow' | 'deny' | undefined {
  if ((state !== 'allow' && state !== 'deny') || typeof seal !== 'string' || seal.length > 64 || !(now < sealed.expires)) return undefined
  // compared through a second HMAC with a key made for this comparison, so the time it takes says nothing about where they differ
  // so qua một lần HMAC nữa bằng khoá sinh riêng cho phép so này, nên thời gian so không cho biết hai bên khác nhau ở đâu
  const once = randomBytes(32)
  const a = hmac(once, text(seal))
  const b = hmac(once, text(answerSeal(keys, sealed, state)))
  return a.reduce((d, x, i) => d | (x ^ b[i]!), 0) === 0 ? state : undefined
}
