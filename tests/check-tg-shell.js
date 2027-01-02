#!/usr/bin/env node
// The phone's half of a sealed shell command (server/static/tg-app.js), run in node with a small page of its own: the box made by the
// computer's half (tests/shellbox-vector.ts) opens and is signed the same way, a changed box gets no buttons, and Allow stays locked
// until the command was scrolled to its end and read. Usage: node tests/check-tg-shell.js
// Nửa ở điện thoại của một lệnh shell niêm phong (server/static/tg-app.js), chạy trong node với một trang nhỏ tự dựng: hộp do nửa ở máy
// tính tạo (tests/shellbox-vector.ts) mở được và được ký giống nhau, hộp bị sửa thì không có nút, và nút Cho phép khoá cho tới khi lệnh
// được cuộn tới cuối và đọc. Cách dùng: node tests/check-tg-shell.js
'use strict'
const fs = require('fs')
const path = require('path')
const vm = require('vm')
const assert = require('assert')
const { webcrypto } = require('crypto')
const root = path.join(__dirname, '..')
const source = fs.readFileSync(path.join(root, 'server/static/tg-app.js'), 'utf8')
const V = JSON.parse(fs.readFileSync(path.join(root, 'tests/shellbox-vector.ts'), 'utf8').replace(/^[\s\S]*?export default /, ''))

// just enough of a page: a tree of elements, their text, their events
// vừa đủ của một trang: cây phần tử, chữ của chúng, sự kiện của chúng
class Node {
  constructor (tag, text) {
    Object.assign(this, { tag, own: text || '', kids: [], parentNode: null, attrs: {}, on: {}, className: '', hidden: false, disabled: false, value: '', scrollTop: 0, clientHeight: 100, scrollHeight: 100, style: {} })
    const cls = this
    this.classList = { add (c) { cls.className += ' ' + c }, remove (c) { cls.className = cls.className.split(' ').filter(x => x !== c).join(' ') } }
  }
  get tagName () { return this.tag.toUpperCase() }
  get textContent () { return this.own + this.kids.map(k => k.textContent).join('') }
  set textContent (t) { this.kids = []; this.own = String(t) }
  set innerHTML (_) { throw new Error('the window must write text only') }
  get firstChild () { return this.kids[0] || null }
  get nextSibling () { const k = this.parentNode.kids; return k[k.indexOf(this) + 1] || null }
  appendChild (n) { return this.insertBefore(n, null) }
  insertBefore (n, at) { n.parentNode = this; const i = at ? this.kids.indexOf(at) : this.kids.length; this.kids.splice(i, 0, n); return n }
  removeChild (n) { this.kids.splice(this.kids.indexOf(n), 1); return n }
  setAttribute (k, v) { this.attrs[k] = v }
  getAttribute (k) { return this.attrs[k] || null }
  addEventListener (n, f) { (this.on[n] = this.on[n] || []).push(f) }
  contains (n) { return n === this || this.kids.some(k => k.contains(n)) }
  blur () {}
  fire (n, e) { (this.on[n] || []).forEach(f => f(Object.assign({ preventDefault () {}, button: 0 }, e))) }
  all (test) { return (test(this) ? [this] : []).concat(...this.kids.map(k => k.all(test))) }
}

/** One window: `asks` is what the server says is open, `disk` what the phone's own store holds from before. */
/** Một khung: `asks` là các yêu cầu máy chủ nói đang mở, `disk` là những gì kho của điện thoại giữ từ trước. */
function open (asks, disk, more) {
  const t = { now: V.expires - 100000, timers: [], sent: [], disk: disk || new Map(), asks, phone: Object.assign({ computers: [{ id: '1234', state: 'permission', since: 0, away: V.expires }], needsCode: false, shell: true }, more) }
  const body = new Node('body')
  const main = body.appendChild(new Node('main'))
  const header = main.appendChild(new Node('header'))
  const settings = main.appendChild(new Node('div'))
  settings.id = 'settings'
  const timer = every => (f, ms) => { const x = { f, at: t.now + ms, every: every && ms }; t.timers.push(x); return x }
  const clear = x => { t.timers = t.timers.filter(y => y !== x) }
  const page = {
    body,
    activeElement: body,
    visibilityState: 'visible',
    documentElement: { lang: 'en' },
    createElement: tag => new Node(tag),
    createTextNode: text => new Node('#text', text),
    getElementById: id => body.all(n => n.id === id)[0] || null,
    querySelector: () => header
  }
  const request = result => { const r = { result }; setImmediate(() => r.onsuccess && r.onsuccess()); return r }
  const rows = { getAll: () => ({ result: [...t.disk.values()] }), put: r => { t.disk.set(r.id, r) }, delete: id => { t.disk.delete(id) }, clear: () => { t.disk.clear() } }
  const db = { close () {}, transaction: () => { const x = { objectStore: () => rows }; setImmediate(() => x.oncomplete()); return x } }
  const answer = data => Promise.resolve({ ok: true, status: 200, json: () => Promise.resolve(data) })
  class Clock extends Date { static now () { return t.now } }
  // the keys are worked out on another thread, slower on a busy machine: count what is still running, so that settle can wait for it
  // khoá được tính ở luồng khác, chậm hơn trên máy đang bận: đếm việc còn đang chạy, để settle chờ được nó
  let running = 0
  const subtle = new Proxy(webcrypto.subtle, {
    get: (real, name) => typeof real[name] !== 'function' ? real[name] : (...args) => { running++; return real[name](...args).finally(() => { running-- }) }
  })
  const window = { crypto: { subtle, getRandomValues: a => webcrypto.getRandomValues(a) }, TextDecoder, indexedDB: more && more.noStore ? undefined : { open: () => request(db) } }
  const env = {
    window, document: page, location: { hash: '#tgWebAppData=signed' }, URLSearchParams, TextEncoder, TextDecoder, Date: Clock, btoa, atob, console,
    setTimeout: timer(false), clearTimeout: clear, setInterval: timer(true), clearInterval: clear,
    fetch: (url, init) => {
      if (url === '/tg/session') return answer({ token: 't' })
      if (url === '/tg/phone') return answer(Object.assign({ asks: t.asks }, t.phone))
      if (init && init.body) t.sent.push({ url, body: JSON.parse(init.body) })
      return answer({})
    }
  }
  vm.runInNewContext(source, env, { filename: 'tg-app.js' })
  t.page = page
  // done when nothing has been running for 40 turns in a row
  // xong khi suốt 40 lượt liền không còn gì đang chạy
  t.settle = async () => { for (let quiet = 0; quiet < 40; quiet = running ? 0 : quiet + 1) await new Promise(resolve => setImmediate(resolve)) }
  // the page's clock, in the small steps its own timers use
  // đồng hồ của trang, đi từng bước nhỏ như hẹn giờ của chính nó
  t.pass = async ms => {
    for (const end = t.now + ms; t.now < end;) {
      t.now += 50
      for (const x of t.timers.filter(y => y.at <= t.now)) { if (x.every) x.at += x.every; else clear(x); x.f() }
    }
    await t.settle()
  }
  t.refresh = async () => { window.MiniApi.data(); await t.settle() }
  t.card = () => body.all(n => / shell-ask/.test(n.className))[0]
  t.button = text => t.card().all(n => n.tag === 'button' && n.textContent === text)[0]
  t.code = () => t.card().all(n => n.className === 'shell-code')[0]
  t.type = async (where, code) => {
    const form = where.all(n => n.tag === 'form' && n.kids[0].attrs['aria-label'] === 'Shell code')[0]
    form.kids[0].value = code
    form.fire('submit')
    await t.settle()
  }
  return t
}
const ask = (box, id) => ({ id: id || 'r1', computer: '1234', kind: 'shell', place: '', at: V.expires - 120000, box })

const cases = {
  async 'the typed code opens the box the computer made, and the keys stay as keys nothing can read' () {
    const t = open([ask(V.box)])
    await t.refresh()
    assert.ok(!t.code(), 'nothing of the command shows without the code')
    await t.type(t.card(), 'AAAA-AAAA-AAAA-AAAA-AAAA-AAAA')
    assert.match(t.card().textContent, /not a whole shell code/)
    await t.type(t.card(), V.code.toLowerCase())
    assert.strictEqual(t.code().all(n => n.className === 'shell-text').map(n => n.textContent).join('\n'), V.ask.command)
    assert.deepStrictEqual(t.code().all(n => n.tag === 'mark').map(n => n.textContent), V.ask.marks.map(m => V.ask.command.slice(m[0], m[1])))
    assert.ok(t.card().textContent.includes(V.ask.folder) && t.card().textContent.includes(V.ask.warning))
    const kept = [...t.disk.values()]
    assert.strictEqual(kept.length, 1)
    assert.strictEqual(kept[0].id, V.id)
    for (const k of ['enc', 'mac', 'ans']) assert.strictEqual(kept[0][k].extractable, false)
    assert.ok(!JSON.stringify([kept, t.sent]).includes(V.code.slice(0, 4)), 'the code is neither kept nor sent')
  },
  async 'Allow opens only at the end of the command and after 3 seconds, then wants a held finger when it cannot be undone' () {
    const t = open([ask(V.box)])
    await t.refresh()
    await t.type(t.card(), V.code)
    const hold = t.button('Hold to allow')
    hold.fire('pointerdown')
    await t.pass(2000)
    assert.ok(hold.disabled)
    await t.pass(1500)
    assert.ok(!hold.disabled)
    hold.fire('click')
    await t.pass(100)
    hold.fire('pointerdown')
    await t.pass(1000)
    hold.fire('pointerup')
    await t.pass(2000)
    assert.deepStrictEqual(t.sent, [], 'a tap or a short hold sends nothing')
    hold.fire('pointerdown')
    await t.pass(1600)
    assert.deepStrictEqual(t.sent, [{ url: '/tg/approve', body: { id: 'r1', decision: 'allow', seal: V.allow } }])
  },
  async 'a long command keeps Allow locked until it is scrolled to its end, and a hidden window reads nothing' () {
    const t = open([ask(V.box)])
    const make = t.page.createElement
    t.page.createElement = tag => { const n = make(tag); n.scrollHeight = 900; return n }
    await t.refresh()
    await t.type(t.card(), V.code)
    await t.pass(10000)
    assert.ok(t.button('Hold to allow').disabled)
    assert.match(t.card().textContent, /Scroll to the end/)
    t.code().scrollTop = 800
    t.code().fire('scroll')
    await t.pass(300)
    assert.ok(!t.button('Hold to allow').disabled)
    const u = open([ask(V.box)], t.disk)
    u.page.visibilityState = 'hidden'
    await u.refresh()
    await u.pass(10000)
    assert.ok(u.button('Hold to allow').disabled)
  },
  async 'Deny is one tap at any time, signed as a deny' () {
    const t = open([ask(V.box)])
    await t.refresh()
    await t.type(t.card(), V.code)
    t.button('Deny').fire('click')
    await t.settle()
    assert.deepStrictEqual(t.sent.map(s => s.body), [{ id: 'r1', decision: 'deny', seal: V.deny }])
  },
  async 'a box changed anywhere has no command and no buttons' () {
    const first = open([ask(V.box)])
    await first.refresh()
    await first.type(first.card(), V.code)
    const p = V.box.split('.')
    const swap = i => p.map((x, n) => n !== i ? x : (x[0] === '1' && i === 3 ? '2' : x[0] === 'A' ? 'B' : 'A') + x.slice(1)).join('.')
    for (const box of [swap(2), swap(3), swap(4), swap(5), swap(6), V.box + 'A', '2' + V.box.slice(1), 'x', undefined]) {
      const t = open([ask(box)], first.disk)
      await t.refresh()
      assert.ok(!t.code() && !t.card().all(n => n.tag === 'button').length, String(box).slice(0, 40))
      assert.match(t.card().textContent, /does not match your code/)
    }
  },
  async 'the 5-second refresh keeps the card and the place in it, and an answered request goes away' () {
    const t = open([ask(V.box)])
    await t.refresh()
    await t.type(t.card(), V.code)
    const card = t.card()
    const code = t.code()
    await t.refresh()
    assert.ok(t.card() === card && t.code() === code)
    t.asks = []
    await t.refresh()
    assert.ok(!t.card())
    assert.ok(!t.timers.some(x => x.every), 'its timer stops with it')
  },
  async 'kept keys open the next box alone, old ones are dropped, and Forget empties the store' () {
    const first = open([ask(V.box)])
    await first.refresh()
    await first.type(first.card(), V.code)
    const t = open([ask(V.box)], first.disk)
    await t.refresh()
    assert.ok(t.code())
    const forget = t.page.body.all(n => n.tag === 'button' && n.textContent === 'Forget shell codes')[0]
    assert.ok(!forget.hidden)
    const old = open([ask(V.box)], new Map([...first.disk].map(([id, k]) => [id, Object.assign({}, k, { until: 1 })])))
    await old.refresh()
    assert.ok(!old.code())
    assert.strictEqual(old.disk.size, 0)
    forget.fire('click')
    await t.settle()
    assert.strictEqual(t.disk.size, 0)
  },
  async 'a phone with no store of its own still opens the box, for as long as the page lives' () {
    const t = open([ask(V.box)], null, { noStore: true })
    await t.refresh()
    await t.type(t.card(), V.code)
    assert.ok(t.code())
    assert.match(t.card().textContent, /could not keep the code/)
  },
  async 'Settings takes the code ahead of time, and shows it only where the server allows shell commands' () {
    const t = open([])
    await t.refresh()
    const part = t.page.body.all(n => n.className === 'phone-shell')[0]
    assert.ok(!part.hidden)
    await t.type(part, V.code)
    assert.strictEqual(t.disk.size, 1)
    const off = open([], null, { shell: false })
    await off.refresh()
    assert.ok(off.page.body.all(n => n.className === 'phone-shell')[0].hidden)
  }
}

;(async () => {
  let bad = 0
  for (const [name, run] of Object.entries(cases)) {
    try { await run(); console.log('ok   ' + name) } catch (e) { bad++; console.log('FAIL ' + name + '\n' + e.stack) }
  }
  console.log(`${Object.keys(cases).length - bad} checks passed, ${bad} failed`)
  process.exit(bad ? 1 : 0)
})()
