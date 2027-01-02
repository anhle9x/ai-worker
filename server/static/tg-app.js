// The board's window inside Telegram: runs before mini.js and gives it window.MiniApi, so the menu bar window's own script draws it.
// Telegram puts its signed fields (tgWebAppData) after the # of the address, which never reaches the server's logs. They are sent once
// to /tg/session for a session that lives in this page only: no cookie, no storage. Telegram's own script is not loaded, so nothing
// from another site runs in a page that shows the team's numbers; the two calls the window needs go through the bridge Telegram's apps put in the page.
// Khung bảng bên trong Telegram: chạy trước mini.js và đưa cho nó window.MiniApi, để chính script của khung thanh menu vẽ nó.
// Telegram đặt các trường đã ký (tgWebAppData) sau dấu # của địa chỉ, phần này không bao giờ vào nhật ký của máy chủ. Chúng được gửi một lần
// tới /tg/session để lấy một phiên chỉ sống trong trang này: không cookie, không lưu trữ. Không nạp script của chính Telegram, nên không có gì
// từ trang khác chạy trong trang hiện số liệu của team; hai lời gọi khung cần đi qua cầu nối mà app Telegram đặt sẵn trong trang.
;(function () {
  'use strict'
  var words = JSON.parse(document.body.getAttribute('data-words') || '{}')
  var params = new URLSearchParams((location.hash || '').slice(1))
  var initData = params.get('tgWebAppData') || ''
  var token = null
  var asking = null
  var problem = ''

  // Telegram's apps listen on TelegramWebviewProxy (Android, iOS) or window.external.notify (Desktop)
  // các app Telegram nghe qua TelegramWebviewProxy (Android, iOS) hoặc window.external.notify (bản cho máy tính)
  function postEvent (type, data) {
    try {
      if (window.TelegramWebviewProxy && window.TelegramWebviewProxy.postEvent) window.TelegramWebviewProxy.postEvent(type, JSON.stringify(data || {}))
      else if (window.external && 'notify' in window.external) window.external.notify(JSON.stringify({ eventType: type, eventData: data || {} }))
    } catch (e) {}
  }

  function fail (text) {
    problem = text
    throw new Error(text)
  }

  function session () {
    if (token) return Promise.resolve(token)
    if (!initData) {
      problem = words['Open this window from the bot\'s menu button in Telegram.'] || 'Open this window from the bot\'s menu button in Telegram.'
      return Promise.reject(new Error(problem))
    }
    if (!asking) {
      asking = fetch('/tg/session', { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ initData: initData }), cache: 'no-store' })
        .then(function (r) {
          return r.json().catch(function () { return {} }).then(function (d) {
            if (!r.ok || !d.token) fail(d.error || words['Close this window and open it again from the chat.'] || 'Close this window and open it again from the chat.')
            problem = ''
            token = d.token
            return token
          })
        })
      asking.then(function () { asking = null }, function () { asking = null })
    }
    return asking
  }

  // a call with the session; a session the server no longer knows (it restarted, or an hour passed) is asked for once more
  // một lời gọi kèm phiên; phiên máy chủ không còn biết (nó khởi động lại, hoặc đã qua một giờ) thì xin lại một lần
  function call (path, method, again) {
    return session().then(function (t) {
      return fetch(path, { method: method || 'GET', headers: { Authorization: 'Bearer ' + t }, cache: 'no-store' })
    }).then(function (r) {
      if (r.status === 401 && !again) { token = null; return call(path, method, true) }
      if (!r.ok) return r.json().catch(function () { return {} }).then(function (d) { fail(d.error || String(r.status)) })
      return r
    })
  }

  // mini.js writes "Cannot reach the server" when a call fails; the real reason is put in its place a moment later
  // mini.js ghi "Không tới được máy chủ" khi lời gọi hỏng; lý do thật được đặt vào chỗ đó ngay sau
  function showProblem () {
    setTimeout(function () {
      var line = document.getElementById('updated')
      if (line && problem) { line.textContent = problem; line.className = 'err' }
    }, 0)
  }

  function w (text, n) { return (words[text] || text).replace('{n}', n).replace('{id}', n) }
  function el (tag, cls, text) {
    var e = document.createElement(tag)
    if (cls) e.className = cls
    if (text != null) e.textContent = text
    return e
  }
  function post (path, body) {
    return session().then(function (t) {
      return fetch(path, { method: 'POST', headers: { Authorization: 'Bearer ' + t, 'Content-Type': 'application/json' }, cache: 'no-store', body: JSON.stringify(body || {}) })
    }).then(function (r) { return r.json().catch(function () { return {} }).then(function (d) { return { ok: r.ok, d: d } }) })
  }

  // the chat's own computers (/tg/phone): a line on top while one of them waits for the person, and a part of Settings to pair them
  // các máy của chính chat (/tg/phone): một dòng ở trên khi một máy đang chờ người đó, và một phần trong Cài đặt để ghép máy
  var phone = { computers: [], max: 3, needsCode: true }
  var stateWords = { permission: 'Waiting for your permission', waiting: 'Waiting for you', working: 'Working', idle: 'Idle', offline: 'offline' }
  function minutes (since) { return since ? Math.max(0, Math.floor((Date.now() - since) / 60000)) : 0 }
  // the away code the computer showed when away mode was turned on: asked only while the server says this chat needs it (once in 30
  // days, phone.needsCode), kept in this page's memory only (never stored) and sent with the answer; a leaked bot token can sign the
  // window's fields but cannot know it
  // mã rời máy máy đã hiện khi bật chế độ rời máy: chỉ hỏi khi máy chủ báo chat này cần (một lần trong 30 ngày, phone.needsCode), chỉ
  // giữ trong bộ nhớ của trang này (không bao giờ lưu) và gửi kèm câu trả lời; khoá bot bị lộ ký được các trường của khung nhưng không
  // biết được mã này
  var awayCode = ''
  var kindWords = { edit: 'edit a file', read: 'read files', web: 'fetch a web page', mcp: 'use a connected tool', shell: 'run a shell command' }
  var placeWords = { inside: 'Inside the folder Claude works in', outside: 'Outside the folder Claude works in' }
  function answer (ask, decision, note, seal) {
    var body = { id: ask.id, decision: decision }
    if (phone.needsCode) body.code = awayCode
    if (seal) body.seal = seal
    return post('/tg/approve', body).then(function (r) {
      if (r.d && r.d.needsCode) { awayCode = ''; phone.needsCode = true }
      // a right code: the server remembers this chat, so the code is not kept any longer
      // mã đúng: máy chủ nhớ chat này, nên không giữ mã thêm nữa
      if (r.ok) { awayCode = ''; phone.needsCode = false }
      note.textContent = r.ok ? w(decision === 'allow' ? 'Allowed once' : 'Denied') : (r.d.error || w('Could not save'))
      note.className = 'mine-note' + (r.ok ? '' : ' err')
      setTimeout(refresh, r.ok ? 1200 : 0)
      return r.ok
    }, function () { note.textContent = w('Could not save'); note.className = 'mine-note err'; return false })
  }
  // a line for a code: away code, shell code
  // một dòng để gõ mã: mã rời máy, mã shell
  function codeForm (label, hint, size, done) {
    // a code this long gets the whole line, so each letter can be checked before it is sent off
    // mã dài thế này được cả một dòng, để soát từng chữ trước khi bấm
    var form = el('form', 'phone-pair' + (hint.length > 20 ? ' long' : ''))
    var input = el('input')
    input.type = 'text'
    input.autocomplete = 'off'
    input.setAttribute('autocapitalize', 'characters')
    input.spellcheck = false
    input.maxLength = size
    input.placeholder = hint
    input.setAttribute('aria-label', label)
    var ok = el('button', 'btn primary', w('OK'))
    ok.type = 'submit'
    form.appendChild(input)
    form.appendChild(ok)
    form.addEventListener('submit', function (e) {
      e.preventDefault()
      // Return keeps the focus in the field, and drawMine leaves a box being typed in alone: let go of it first
      // phím Return giữ con trỏ trong ô, và drawMine không vẽ lại khung đang gõ: bỏ con trỏ ra trước
      input.blur()
      done(input.value.replace(/[\s-]/g, '').toUpperCase(), input)
    })
    return form
  }
  function awayForm (card) {
    card.appendChild(el('p', 'phone-note', w('Type the away code your computer showed when you turned away mode on. Once right, this phone needs no code for 30 days, until you unpair or pair again. No code on the computer? Turn away mode on again: /ai-worker:phone away')))
    card.appendChild(codeForm(w('Away code'), 'XXXX-XXXX-XXXX', 20, function (code) { awayCode = code; drawMine() }))
  }

  // --- shell commands: the other half of hooks/shellbox.ts, on WebCrypto ---
  // The person types the shell code once; three keys are made from it, kept as keys no script can read back out, and the code is let go.
  // Neither the code nor a key is ever sent. The box is checked before it is opened, and an answer is signed for that very box.
  // --- lệnh shell: nửa còn lại của hooks/shellbox.ts, chạy trên WebCrypto ---
  // Người dùng gõ mã shell một lần; ba khoá sinh ra từ nó, giữ ở dạng không script nào đọc ngược ra được, rồi mã bị bỏ đi. Không bao giờ
  // gửi mã hay khoá đi. Hộp được kiểm trước khi mở, và câu trả lời được ký cho đúng hộp đó.
  var subtle = window.crypto && window.crypto.subtle
  var LETTERS = 'ABCDEFGHJKMNPQRSTVWXYZ23456789'
  var KEEP_MS = 30 * 86400000
  var shellKeys = {}
  function utf8 (s) { return new TextEncoder().encode(s) }
  function b64 (bytes) {
    var s = ''
    for (var i = 0; i < bytes.length; i++) s += String.fromCharCode(bytes[i])
    return btoa(s).replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/, '')
  }
  function unb64 (s) {
    var raw = atob(s.replace(/-/g, '+').replace(/_/g, '/'))
    var out = new Uint8Array(raw.length)
    for (var i = 0; i < raw.length; i++) out[i] = raw.charCodeAt(i)
    return out
  }
  function hmacKey (bytes, use) { return subtle.importKey('raw', bytes, { name: 'HMAC', hash: 'SHA-256' }, false, [use]) }
  function sign (key, bytes) { return subtle.sign('HMAC', key, bytes).then(function (b) { return new Uint8Array(b) }) }

  // the browser's own store for this page's address; without one, the keys last as long as the page
  // kho của chính trình duyệt cho địa chỉ của trang này; không có thì khoá chỉ sống cùng trang
  function store (mode, work) {
    return new Promise(function (done, failed) {
      var open = window.indexedDB.open('aiw-shell', 1)
      open.onupgradeneeded = function () { open.result.createObjectStore('keys', { keyPath: 'id' }) }
      open.onerror = open.onblocked = function () { failed(new Error('store')) }
      open.onsuccess = function () {
        var db = open.result
        var t = db.transaction('keys', mode)
        var got = work(t.objectStore('keys'))
        t.oncomplete = function () { db.close(); done(got && got.result) }
        t.onerror = t.onabort = function () { db.close(); failed(new Error('store')) }
      }
    })
  }
  function tryStore (mode, work) {
    try { return store(mode, work) } catch (e) { return Promise.reject(e) }
  }
  var loaded = tryStore('readonly', function (s) { return s.getAll() }).then(function (rows) {
    rows.forEach(function (r) {
      if (r.until > Date.now()) shellKeys[r.id] = r
      else tryStore('readwrite', function (s) { s.delete(r.id) }).catch(function () {})
    })
  }).catch(function () {})
  function liveKeys (id) {
    var k = shellKeys[id]
    return k && k.until > Date.now() ? k : null
  }

  // the keys of a typed code: resolves to null when it is not a whole, right code
  // các khoá của một mã vừa gõ: trả null khi đó không phải mã đủ và đúng
  function keysOf (code) {
    var secret = code.slice(0, 20)
    if (code.length !== 24 || code.split('').some(function (c) { return LETTERS.indexOf(c) < 0 })) return Promise.resolve(null)
    return subtle.digest('SHA-256', utf8('aiw-shell-check|' + secret)).then(function (d) {
      var check = Array.prototype.map.call(new Uint8Array(d).slice(0, 4), function (b) { return LETTERS[b % LETTERS.length] }).join('')
      if (check !== code.slice(20)) return null
      return hmacKey(utf8(secret), 'sign').then(function (root) {
        return Promise.all(['id', 'enc', 'mac', 'ans'].map(function (n) { return sign(root, utf8('aiw-shell-v1|' + n)) }))
      }).then(function (p) {
        return Promise.all([hmacKey(p[1], 'sign'), hmacKey(p[2], 'verify'), hmacKey(p[3], 'sign')]).then(function (k) {
          p[1].fill(0); p[2].fill(0); p[3].fill(0)
          return { id: b64(p[0].slice(0, 9)), enc: k[0], mac: k[1], ans: k[2], until: Date.now() + KEEP_MS }
        })
      })
    })
  }
  // resolves to what to tell the person: kept in the phone's store, or only in this page
  // trả về điều cần báo người dùng: đã giữ trong kho của điện thoại, hay chỉ trong trang này
  function keep (keys) {
    shellKeys[keys.id] = keys
    return tryStore('readwrite', function (s) { s.put(keys) }).then(function () { return 'Saved on this phone' },
      function () { return 'This phone could not keep the code: it will ask again next time.' })
  }
  function forgetKeys () {
    shellKeys = {}
    return tryStore('readwrite', function (s) { s.clear() }).catch(function () {})
  }

  // opens a box: { state: 'ready', command, … }, or why not: 'no-key', 'bad' (its signature or its shape is wrong)
  // mở một hộp: { state: 'ready', command, … }, hoặc vì sao không: 'no-key', 'bad' (chữ ký hay dạng của nó sai)
  function openBox (box) {
    var bad = { state: 'bad' }
    var p = typeof box === 'string' ? box.split('.') : []
    if (p.length !== 7 || p[0] !== '1') return Promise.resolve(bad)
    return loaded.then(function () {
      var keys = liveKeys(p[1])
      if (!keys) return { state: 'no-key', key: p[1] }
      return subtle.verify('HMAC', keys.mac, unb64(p[6]), utf8('aiw-shell-box|' + p.slice(0, 6).join('.'))).then(function (right) {
        if (!right) return bad
        var nonce = unb64(p[4])
        var data = unb64(p[5])
        var blocks = []
        for (var i = 0; i * 32 < data.length; i++) {
          var block = new Uint8Array(nonce.length + 4)
          block.set(nonce)
          new DataView(block.buffer).setUint32(nonce.length, i)
          blocks.push(sign(keys.enc, block))
        }
        return Promise.all(blocks).then(function (pads) {
          for (var j = 0; j < data.length; j++) data[j] ^= pads[j >> 5][j & 31]
          var size = new DataView(data.buffer).getUint32(0)
          if (size > data.length - 4) return bad
          var d = JSON.parse(new TextDecoder('utf-8', { fatal: true }).decode(data.slice(4, 4 + size)))
          if (typeof d.c !== 'string' || !d.c || typeof d.d !== 'string' || typeof d.w !== 'string' || !Array.isArray(d.m)) return bad
          return { state: 'ready', command: d.c, folder: d.d, warning: d.w, marks: d.m, keys: keys, rid: p[2], expires: p[3] }
        })
      })
    }).catch(function () { return bad })
  }
  function sealOf (box, d, decision) {
    return subtle.digest('SHA-256', utf8(box)).then(function (h) {
      return sign(d.keys.ans, utf8(['aiw-shell-v1', d.rid, decision, b64(new Uint8Array(h)), d.keys.id, d.expires].join('|')))
    }).then(b64)
  }

  // the command, line by line with its number; only text nodes, so nothing in it is ever read as a page
  // lệnh, từng dòng kèm số dòng; chỉ dùng nút chữ, nên không gì trong đó bị đọc như trang web
  function commandBox (d) {
    var code = el('div', 'shell-code')
    code.tabIndex = 0
    code.setAttribute('role', 'region')
    code.setAttribute('aria-label', w('The whole command'))
    var at = 0
    d.command.split('\n').forEach(function (line, n) {
      var row = el('div', 'shell-line')
      var num = el('span', 'shell-num', String(n + 1))
      num.setAttribute('aria-hidden', 'true')
      var words = el('span', 'shell-text')
      var from = 0
      d.marks.forEach(function (m) {
        var a = Math.max(from, m[0] - at)
        var b = Math.min(line.length, m[1] - at)
        if (!(b > a)) return
        words.appendChild(document.createTextNode(line.slice(from, a)))
        words.appendChild(el('mark', null, line.slice(a, b)))
        from = b
      })
      words.appendChild(document.createTextNode(line.slice(from)))
      row.appendChild(num)
      row.appendChild(words)
      code.appendChild(row)
      at += line.length + 1
    })
    return code
  }

  var READ_MS = 3000
  var HOLD_MS = 1500
  // one card per request, made once and kept while the request is open: the 5-second refresh changes only the time left, so the place
  // scrolled to and a finger held down are not lost
  // mỗi yêu cầu một thẻ, dựng một lần và giữ suốt lúc yêu cầu còn mở: lần làm mới 5 giây chỉ đổi thời gian còn lại, nên không mất chỗ đã
  // cuộn tới hay ngón tay đang giữ
  var shellCards = {}
  function shellCard (ask) {
    var card = el('div', 'mine-ask shell-ask')
    card.appendChild(el('b', null, w('Claude on your computer {id} asks to run a shell command', '…' + ask.computer)))
    var body = card.appendChild(el('div', 'shell-body'))
    var left = card.appendChild(el('span', 'mine-left'))
    left.setAttribute('aria-live', 'off')
    var note = card.appendChild(el('small', 'mine-note'))
    note.setAttribute('role', 'status')
    var me = { el: card, shown: '', tick: null }
    var opening = false
    function time () { left.textContent = w('{n} s left', Math.max(0, Math.round((ask.at + 120000 - Date.now()) / 1000))) }
    function say (text) { note.textContent = text; note.className = 'mine-note err' }

    function ready (d) {
      if (d.warning) {
        var warn = body.appendChild(el('p', 'shell-warn', d.warning))
        warn.setAttribute('role', 'alert')
      }
      var place = body.appendChild(el('p', 'shell-folder'))
      place.appendChild(el('span', null, w('Folder') + ': '))
      place.appendChild(document.createTextNode(d.folder))
      var code = body.appendChild(commandBox(d))
      var hint = body.appendChild(el('p', 'phone-note shell-hint'))
      var row = body.appendChild(el('div', 'shell-buttons'))
      var no = row.appendChild(el('button', 'btn', w('Deny')))
      var yes = row.appendChild(el('button', 'btn primary' + (d.warning ? ' hold' : ''), w(d.warning ? 'Hold to allow' : 'Allow once')))
      yes.type = no.type = 'button'
      yes.disabled = true
      var seen = 0
      var end = false
      var sent = false
      var last = Date.now()
      function scrolled () { if (code.clientHeight && code.scrollTop + code.clientHeight >= code.scrollHeight - 4) end = true }
      code.addEventListener('scroll', scrolled)
      me.tick = function () {
        var now = Date.now()
        // only time with the window on the screen counts as reading
        // chỉ thời gian khung đang hiện trên màn hình mới tính là đang đọc
        if (document.visibilityState === 'visible') seen += Math.min(now - last, 500)
        last = now
        if (!end) scrolled()
        if (sent) return
        var open = end && seen >= READ_MS
        yes.disabled = !open
        var text = !end ? w('Scroll to the end of the command to unlock Allow.')
          : !open ? w('Read it first: Allow unlocks in {n} s.', Math.ceil((READ_MS - seen) / 1000))
            : d.warning ? w('This cannot be undone: press and hold Allow.') : ''
        if (hint.textContent !== text) hint.textContent = text
      }
      function send (decision) {
        if (sent) return
        sent = true
        yes.disabled = no.disabled = true
        sealOf(ask.box, d, decision).then(function (seal) { return answer(ask, decision, note, seal) }, function () { say(w('Could not save')); return false }).then(function (ok) {
          if (!ok) { sent = false; no.disabled = false }
        })
      }
      no.addEventListener('click', function () { send('deny') })
      if (!d.warning) yes.addEventListener('click', function () { if (!yes.disabled) send('allow') })
      else {
        var holding = null
        var stop = function () { clearTimeout(holding); holding = null; yes.classList.remove('holding') }
        var start = function () {
          if (yes.disabled || holding) return
          yes.classList.add('holding')
          holding = setTimeout(function () { stop(); send('allow') }, HOLD_MS)
        }
        yes.addEventListener('pointerdown', function (e) { if (e.button === 0) start() })
        ;['pointerup', 'pointercancel', 'pointerleave', 'blur'].forEach(function (n) { yes.addEventListener(n, stop) })
        yes.addEventListener('contextmenu', function (e) { e.preventDefault() })
        yes.addEventListener('keydown', function (e) {
          if (e.key !== ' ' && e.key !== 'Enter') return
          e.preventDefault()
          if (!e.repeat) start()
        })
        yes.addEventListener('keyup', stop)
      }
      me.tick()
    }

    function build (state, d) {
      if (me.shown === state) return
      me.shown = state
      me.tick = null
      body.textContent = ''
      if (state === 'away') awayForm(body)
      else if (state === 'ready') ready(d)
      else if (state === 'no-key') {
        body.appendChild(el('p', 'phone-note', w('Type the shell code of this computer to read the command. No code? At the computer, type /ai-worker:phone shell on')))
        body.appendChild(codeForm(w('Shell code'), 'XXXX-XXXX-XXXX-XXXX-XXXX-XXXX', 40, function (code) {
          keysOf(code).then(function (keys) {
            if (!keys) return say(w('That is not a whole shell code. Check each letter.'))
            if (keys.id !== d.key) return say(w('That code belongs to another computer, or a newer one was made.'))
            return keep(keys).then(function (text) {
              note.textContent = w(text)
              note.className = 'mine-note'
              me.update()
              drawPhone()
            })
          }).catch(function () { say(w('This phone cannot open sealed commands. Answer it on the computer.')) })
        }))
      } else if (state === 'none') body.appendChild(el('p', 'mine-why', w('This phone cannot open sealed commands. Answer it on the computer.')))
      else body.appendChild(el('p', 'mine-why', w('This request does not match your code, so it has no buttons here. Answer it on the computer.')))
    }
    me.update = function () {
      time()
      if (phone.needsCode && !awayCode) return build('away')
      if (!subtle || !window.TextDecoder) return build('none')
      if (me.shown === 'ready' || me.shown === 'bad' || opening) return
      opening = true
      if (!me.shown) body.textContent = w('Opening the command…')
      openBox(ask.box).then(function (d) {
        opening = false
        build(phone.needsCode && !awayCode ? 'away' : d.state, d)
      })
    }
    me.timer = setInterval(function () { time(); if (me.tick) me.tick() }, 250)
    return me
  }
  function drawShell (host, asks) {
    var open = {}
    asks.forEach(function (a) {
      open[a.id] = true
      if (!shellCards[a.id]) {
        shellCards[a.id] = shellCard(a)
        host.appendChild(shellCards[a.id].el)
      }
      shellCards[a.id].update()
    })
    Object.keys(shellCards).forEach(function (id) {
      if (open[id]) return
      clearInterval(shellCards[id].timer)
      host.removeChild(shellCards[id].el)
      delete shellCards[id]
    })
  }
  function drawAsk (box, ask) {
    var card = el('div', 'mine-ask')
    var left = Math.max(0, Math.round((ask.at + 120000 - Date.now()) / 1000))
    card.appendChild(el('b', null, w('Claude on your computer {id} asks to ' + (kindWords[ask.kind] || 'use a connected tool'), '…' + ask.computer)))
    // the place of a file, one word the computer worked out; outside stands out, and an older plugin sends none
    // vị trí của file, một chữ do máy tự tính; ngoài thì nổi bật, và plugin cũ không gửi
    if (placeWords[ask.place]) card.appendChild(el('span', 'mine-place' + (ask.place === 'outside' ? ' out' : ''), w(placeWords[ask.place])))
    card.appendChild(el('span', 'mine-left', w('{n} s left', left)))
    var note = el('small', 'mine-note')
    note.setAttribute('role', 'status')
    if (phone.needsCode && !awayCode) {
      awayForm(card)
    } else {
      var row = el('div', 'mine-buttons')
      var yes = el('button', 'btn primary', w('Allow once'))
      var no = el('button', 'btn', w('Deny'))
      yes.type = no.type = 'button'
      yes.addEventListener('click', function () { yes.disabled = no.disabled = true; answer(ask, 'allow', note) })
      no.addEventListener('click', function () { yes.disabled = no.disabled = true; answer(ask, 'deny', note) })
      row.appendChild(yes)
      row.appendChild(no)
      card.appendChild(row)
    }
    card.appendChild(note)
    box.appendChild(card)
  }
  function drawMine () {
    var box = document.getElementById('mine')
    if (!box) {
      var header = document.querySelector('main.mini > header')
      if (!header) return
      box = el('div', 'mine')
      box.id = 'mine'
      box.setAttribute('aria-live', 'polite')
      header.parentNode.insertBefore(box, header.nextSibling)
      box.shell = box.appendChild(el('div', 'mine-shell'))
      box.rest = box.appendChild(el('div', 'mine-rest'))
    }
    var asks = phone.asks || []
    drawShell(box.shell, asks.filter(function (a) { return a.kind === 'shell' }))
    var plain = asks.filter(function (a) { return a.kind !== 'shell' })
    // a code being typed is not wiped by a refresh
    // mã đang gõ không bị xoá bởi lần làm mới
    if (box.rest.contains(document.activeElement) && document.activeElement.tagName === 'INPUT') return
    var asking = {}
    asks.forEach(function (a) { asking[a.computer] = true })
    var waiting = phone.computers.filter(function (c) { return (c.state === 'permission' || c.state === 'waiting') && !asking[c.id] })
    box.hidden = !waiting.length && !asks.length
    box.rest.textContent = ''
    plain.forEach(function (a) { drawAsk(box.rest, a) })
    var last = waiting.map(function (c) { return c.state }).lastIndexOf('permission')
    waiting.forEach(function (c, i) {
      var line = el('div', 'mine-line')
      line.appendChild(el('b', null, w(c.state === 'permission' ? 'Claude on your computer {id} waits for your permission' : 'Your computer {id} waits for you', '…' + c.id)))
      line.appendChild(el('span', null, w('{n} min', minutes(c.since))))
      box.rest.appendChild(line)
      // a permission with no buttons: say where to answer it. The computer tells no reason, so the words hold for each one: a shell
      // command, a file that may hold a secret, away mode off, or no answer in time
      // hộp xin quyền không có nút: nói rõ trả lời ở đâu. Máy không báo lý do, nên câu này đúng với mọi lý do: lệnh shell, file có thể
      // chứa bí mật, chưa bật chế độ rời máy, hoặc không trả lời kịp
      if (i === last) box.rest.appendChild(el('p', 'mine-why', phone.shell ? w('Answer it on the computer: there are no buttons for it here. Some shell commands always wait there.') : w('Answer it on the computer: there are no buttons for it here. A shell command is never approved from the phone.')))
    })
  }
  // built once, so a code being typed is not wiped by the next refresh; only the list and what shows change
  // dựng một lần, để mã đang gõ không bị xoá ở lần làm mới sau; chỉ danh sách và phần nào hiện là đổi
  var part = null
  function buildPhone () {
    var settings = document.getElementById('settings')
    if (!settings) return null
    part = el('div', 'row phone')
    part.id = 'phone'
    part.appendChild(el('b', null, w('Your computers')))
    part.list = part.appendChild(el('ul', 'phone-list'))
    part.empty = part.appendChild(el('p', 'phone-note', w('Pair your own computer to hear here when Claude on it waits for your permission.')))
    var form = part.form = part.appendChild(el('form', 'phone-pair'))
    var input = el('input')
    input.type = 'text'
    input.autocomplete = 'off'
    input.setAttribute('autocapitalize', 'characters')
    input.spellcheck = false
    input.maxLength = 20
    input.placeholder = 'XXXX-XXXX-XXXX'
    input.setAttribute('aria-label', w('Pairing code'))
    var go = el('button', 'btn primary', w('Pair'))
    go.type = 'submit'
    form.appendChild(input)
    form.appendChild(go)
    part.hint = part.appendChild(el('p', 'phone-note', w('Type /ai-worker:phone in Claude Code on your computer to get a code.')))
    var note = part.appendChild(el('small', 'phone-msg'))
    note.setAttribute('role', 'status')
    form.addEventListener('submit', function (e) {
      e.preventDefault()
      go.disabled = true
      post('/tg/phone-pair', { code: input.value }).then(function (r) {
        note.textContent = r.ok ? w('Paired') : (r.d.error || w('Could not save'))
        note.className = 'phone-msg' + (r.ok ? '' : ' err')
        if (r.ok) { input.value = ''; refresh() }
      }, function () { note.textContent = w('Could not save'); note.className = 'phone-msg err' }).then(function () { go.disabled = false })
    })
    // the shell code may be typed ahead of the first request, which waits only two minutes
    // mã shell gõ được trước yêu cầu đầu tiên, vì yêu cầu chỉ chờ hai phút
    var sh = part.shell = part.appendChild(el('div', 'phone-shell'))
    sh.appendChild(el('b', null, w('Shell commands')))
    sh.have = sh.appendChild(el('p', 'phone-note'))
    sh.appendChild(el('p', 'phone-note', w('Type the shell code your computer showed (/ai-worker:phone shell on). It stays on this phone for 30 days and is never sent.')))
    var told = el('small', 'phone-msg')
    told.setAttribute('role', 'status')
    function tell (text, bad) { told.textContent = text; told.className = 'phone-msg' + (bad ? ' err' : '') }
    sh.appendChild(codeForm(w('Shell code'), 'XXXX-XXXX-XXXX-XXXX-XXXX-XXXX', 40, function (code, input) {
      Promise.resolve(code).then(keysOf).then(function (keys) {
        if (!keys) return tell(w('That is not a whole shell code. Check each letter.'), true)
        input.value = ''
        return keep(keys).then(function (text) { tell(w(text)); drawMine(); drawPhone() })
      }).catch(function () { tell(w('This phone cannot open sealed commands. Answer it on the computer.'), true) })
    }))
    sh.appendChild(told)
    sh.forget = sh.appendChild(el('button', 'btn', w('Forget shell codes')))
    sh.forget.type = 'button'
    sh.forget.addEventListener('click', function () { forgetKeys().then(function () { tell(''); drawPhone() }) })
    var off = part.off = part.appendChild(el('button', 'btn', w('Unpair my computers')))
    off.type = 'button'
    off.addEventListener('click', function () {
      post('/tg/phone-unpair').then(function (r) {
        note.textContent = r.ok ? '' : (r.d.error || w('Could not save'))
        if (r.ok) { forgetKeys(); refresh() }
      })
    })
    settings.insertBefore(part, settings.firstChild)
    return part
  }
  function drawPhone () {
    if (!part && !buildPhone()) return
    part.list.textContent = ''
    phone.computers.forEach(function (c) {
      var li = el('li', c.state === 'permission' || c.state === 'waiting' ? 'long' : c.state === 'working' ? 'work' : '')
      li.appendChild(el('span', 'dot'))
      li.appendChild(el('span', 'name', w('Computer {id}', '…' + c.id)))
      li.appendChild(el('span', 'val', w(stateWords[c.state] || 'offline') + (c.since ? ' · ' + w('{n} min', minutes(c.since)) : '') + (c.away > Date.now() ? ' · ' + w('away mode') : '')))
      part.list.appendChild(li)
    })
    var some = phone.computers.length > 0
    part.list.hidden = !some
    part.empty.hidden = some
    part.form.hidden = part.hint.hidden = phone.computers.length >= phone.max
    part.off.hidden = !some
    part.shell.hidden = !some || !phone.shell
    var held = Object.keys(shellKeys).filter(liveKeys).length
    part.shell.have.hidden = part.shell.forget.hidden = !held
    part.shell.have.textContent = w('This phone holds {n} shell codes', held)
  }
  function refresh () {
    return call('/tg/phone').then(function (r) { return r.json() }).then(function (d) {
      phone = { computers: Array.isArray(d.computers) ? d.computers : [], max: d.max || 3, asks: Array.isArray(d.asks) ? d.asks : [], needsCode: d.needsCode !== false, shell: d.shell === true }
      drawMine()
      drawPhone()
      // every 5 seconds while a computer of this chat is in away mode, so a request is seen in time; the board's numbers keep their 30
      // mỗi 5 giây khi một máy của chat đang ở chế độ rời máy, để kịp thấy yêu cầu; số liệu của bảng vẫn 30 giây một lần
      clearTimeout(soon)
      if (phone.asks.length || phone.computers.some(function (c) { return c.away > Date.now() })) soon = setTimeout(refresh, 5000)
    }, function () {})
  }
  var soon = null

  window.MiniApi = {
    data: function () {
      refresh()
      return call('/tg/data').then(function (r) { return r.json() }).catch(function (e) { showProblem(); throw e })
    },
    // the chat's own alerts: a message from the bot when someone waits longer than the minutes chosen, in the window's language
    // tin báo của chính chat: bot nhắn khi có người chờ lâu hơn số phút đã chọn, bằng ngôn ngữ của khung
    state: function () { return call('/tg/state').then(function (r) { return r.json() }).catch(function () { return null }) },
    save: function (next) {
      return session().then(function (t) {
        return fetch('/tg/settings', { method: 'POST', headers: { Authorization: 'Bearer ' + t, 'Content-Type': 'application/json' }, cache: 'no-store',
          body: JSON.stringify({ notify: next.notify, notifyMinutes: next.notifyMinutes, lang: document.documentElement.lang === 'vi' ? 'vi' : 'en' }) })
      }).then(function (r) { return r.ok })
    },
    unpair: function () { return call('/tg/unpair', 'POST').then(function () { postEvent('web_app_close') }) },
    // the language is chosen in the address; the part after # stays, so the session can be asked for again
    // ngôn ngữ được chọn qua địa chỉ; phần sau dấu # được giữ, để còn xin lại phiên
    setLang: function (code) { location.replace('/tg/app?lang=' + (code === 'vi' ? 'vi' : 'en') + location.hash) },
    openLink: function () {}
  }
  loaded.then(function () { if (part) drawPhone() })
  postEvent('web_app_ready')
  postEvent('web_app_expand')
})()
