import { expect, test } from 'claude-code/testing'
import { BOX_SIZES, CODE_ALPHABET, answerSeal, b64url, checkAnswer, fromHex, hmac, newShellCode, sealAsk, shellKeys, shownCode } from '../hooks/shellbox'
// made once from fixed bytes; Python's hmac and the phone's WebCrypto (tests/check-tg-shell.js) read the same file
// tạo một lần từ các byte cố định; hmac của Python và WebCrypto của điện thoại (tests/check-tg-shell.js) đọc cùng file này
import vector from './shellbox-vector'

const utf8 = (s: string) => new TextEncoder().encode(s)
const hex = (b: Uint8Array) => Array.from(b, x => x.toString(16).padStart(2, '0')).join('')
const steady = () => {
  let k = 0
  return (n: number) => Uint8Array.from({ length: n }, () => (k = (k * 73 + 41) % 256))
}
const ASK = { command: 'npm test', folder: '/Users/an/app', warning: '', marks: [] }

test('HMAC-SHA-256 gives the answers of RFC 4231', () => {
  const cases: Array<[Uint8Array, Uint8Array, string]> = [
    [new Uint8Array(20).fill(0x0b), utf8('Hi There'), 'b0344c61d8db38535ca8afceaf0bf12b881dc200c9833da726e9376c2e32cff7'],
    [utf8('Jefe'), utf8('what do ya want for nothing?'), '5bdcc146bf60754e6a042426089575c75a003f089d2739839dec58b964ec3843'],
    [new Uint8Array(20).fill(0xaa), new Uint8Array(50).fill(0xdd), '773ea91e36800e46854db8ebd09181a72959098b3ef8c122d9635514ced565fe'],
    [fromHex('0102030405060708090a0b0c0d0e0f10111213141516171819'), new Uint8Array(50).fill(0xcd), '82558a389a443c0ea4cc819899f2083a85f0faa3e578f8077a2e3ff46729665b'],
    [new Uint8Array(131).fill(0xaa), utf8('Test Using Larger Than Block-Size Key - Hash Key First'), '60e431591ee0b67f0d8a26aacbf5b77f8e0bc6213728c5140546040f0ee37f54'],
  ]
  for (const [key, data, want] of cases) expect(hex(hmac(key, data))).toBe(want)
  expect(b64url(utf8('fo'))).toBe('Zm8')
  expect(b64url(Uint8Array.of(251, 255))).toBe('-_8')
})

test('a code is 24 letters, and one wrong letter is caught', () => {
  const code = newShellCode()
  expect(code).toMatch(/^[A-Z2-9]{24}$/)
  expect(newShellCode()).not.toBe(code)
  expect(shownCode(code)).toMatch(/^([A-Z2-9]{4}-){5}[A-Z2-9]{4}$/)
  expect(shellKeys(shownCode(code).toLowerCase())?.id).toBe(shellKeys(code)?.id)
  const other = CODE_ALPHABET[(CODE_ALPHABET.indexOf(code[3]!) + 1) % CODE_ALPHABET.length]!
  for (const bad of [code.slice(0, 3) + other + code.slice(4), code.slice(0, 23), `${code}A`, '', undefined, 42]) expect(shellKeys(bad)).toBeUndefined()
})

test('the kept example comes out the same, byte for byte', () => {
  const random = steady()
  const code = newShellCode(random)
  expect(shownCode(code)).toBe(vector.code)
  const keys = shellKeys(code)!
  const sealed = sealAsk(keys, { ...vector.ask, marks: vector.ask.marks as Array<[number, number]> }, vector.expires, random)!
  expect(sealed).toEqual({ box: vector.box, rid: vector.rid, expires: vector.expires })
  expect(answerSeal(keys, sealed, 'allow')).toBe(vector.allow)
  expect(answerSeal(keys, sealed, 'deny')).toBe(vector.deny)
})

test('the box shows nothing of the command, and its length only a step', () => {
  const keys = shellKeys(newShellCode())!
  const size = (command: string) => sealAsk(keys, { ...ASK, command }, 1000)?.box.split('.')[5]!.length
  expect(size('ls')).toBe(size('npm run build && npm test'))
  expect(size('ls')).toBe(Math.ceil((BOX_SIZES[0] * 4) / 3))
  const box = sealAsk(keys, ASK, 1000)!.box
  expect(box).not.toContain(b64url(utf8('npm test')).slice(0, 8))
  expect(sealAsk(keys, ASK, 1000)!.box).not.toBe(box)
  // the longest command the gate lets through, all in three-byte letters, still fits; anything larger is not sent
  // lệnh dài nhất mà bộ lọc cho qua, toàn chữ ba byte, vẫn vừa; lớn hơn nữa thì không gửi
  expect(size('\u1ec7'.repeat(4000))).toBe(Math.ceil((BOX_SIZES[4] * 4) / 3))
  expect(size('\u1ec7'.repeat(6000))).toBeUndefined()
})

test('only the right seal for this request, this answer and this moment counts', () => {
  const keys = shellKeys(newShellCode())!
  const sealed = sealAsk(keys, ASK, 1000)!
  const allow = answerSeal(keys, sealed, 'allow')
  const deny = answerSeal(keys, sealed, 'deny')
  expect(checkAnswer(keys, sealed, 'allow', allow, 999)).toBe('allow')
  expect(checkAnswer(keys, sealed, 'deny', deny, 999)).toBe('deny')
  // an answer turned around, none, a wrong one, too late, for another request, or with another computer's key
  // câu trả lời bị đảo, không có, sai, quá hạn, của yêu cầu khác, hoặc bằng khoá của máy khác
  expect(checkAnswer(keys, sealed, 'allow', deny, 999)).toBeUndefined()
  expect(checkAnswer(keys, sealed, 'deny', allow, 999)).toBeUndefined()
  for (const bad of [undefined, '', null, 1, allow.slice(1), `${allow}A`, `${allow.slice(0, -2)}AA`, 'x'.repeat(5000)]) expect(checkAnswer(keys, sealed, 'allow', bad, 999)).toBeUndefined()
  expect(checkAnswer(keys, sealed, 'open', allow, 999)).toBeUndefined()
  expect(checkAnswer(keys, sealed, 'allow', allow, 1000)).toBeUndefined()
  expect(checkAnswer(keys, sealed, 'allow', allow, Number.NaN)).toBeUndefined()
  expect(checkAnswer(keys, sealAsk(keys, ASK, 1000)!, 'allow', allow, 999)).toBeUndefined()
  expect(checkAnswer(shellKeys(newShellCode())!, sealed, 'allow', allow, 999)).toBeUndefined()
})
