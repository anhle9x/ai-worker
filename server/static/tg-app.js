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
  var kindWords = { edit: 'edit a file', read: 'read files', web: 'fetch a web page', mcp: 'use a connected tool' }
  var placeWords = { inside: 'Inside the folder Claude works in', outside: 'Outside the folder Claude works in' }
  function answer (ask, decision, note) {
    post('/tg/approve', phone.needsCode ? { id: ask.id, decision: decision, code: awayCode } : { id: ask.id, decision: decision }).then(function (r) {
      if (r.d && r.d.needsCode) { awayCode = ''; phone.needsCode = true }
      // a right code: the server remembers this chat, so the code is not kept any longer
      // mã đúng: máy chủ nhớ chat này, nên không giữ mã thêm nữa
      if (r.ok) { awayCode = ''; phone.needsCode = false }
      note.textContent = r.ok ? w(decision === 'allow' ? 'Allowed once' : 'Denied') : (r.d.error || w('Could not save'))
      note.className = 'mine-note' + (r.ok ? '' : ' err')
      setTimeout(refresh, r.ok ? 1200 : 0)
    }, function () { note.textContent = w('Could not save'); note.className = 'mine-note err' })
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
      var form = el('form', 'phone-pair')
      var input = el('input')
      input.type = 'text'
      input.autocomplete = 'off'
      input.setAttribute('autocapitalize', 'characters')
      input.spellcheck = false
      input.maxLength = 20
      input.placeholder = 'XXXX-XXXX-XXXX'
      input.setAttribute('aria-label', w('Away code'))
      var ok = el('button', 'btn primary', w('OK'))
      ok.type = 'submit'
      form.appendChild(input)
      form.appendChild(ok)
      form.addEventListener('submit', function (e) {
        e.preventDefault()
        awayCode = input.value.replace(/[\s-]/g, '').toUpperCase()
        // Return keeps the focus in the field, and drawMine leaves a box being typed in alone: let go of it first
        // phím Return giữ con trỏ trong ô, và drawMine không vẽ lại khung đang gõ: bỏ con trỏ ra trước
        input.blur()
        drawMine()
      })
      card.appendChild(el('p', 'phone-note', w('Type the away code your computer showed when you turned away mode on. Once right, this phone needs no code for 30 days, until you unpair or pair again. No code on the computer? Turn away mode on again: /ai-worker:phone away')))
      card.appendChild(form)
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
    }
    // a code being typed is not wiped by a refresh
    // mã đang gõ không bị xoá bởi lần làm mới
    if (box.contains(document.activeElement) && document.activeElement.tagName === 'INPUT') return
    var asks = phone.asks || []
    var asking = {}
    asks.forEach(function (a) { asking[a.computer] = true })
    var waiting = phone.computers.filter(function (c) { return (c.state === 'permission' || c.state === 'waiting') && !asking[c.id] })
    box.hidden = !waiting.length && !asks.length
    box.textContent = ''
    asks.forEach(function (a) { drawAsk(box, a) })
    var last = waiting.map(function (c) { return c.state }).lastIndexOf('permission')
    waiting.forEach(function (c, i) {
      var line = el('div', 'mine-line')
      line.appendChild(el('b', null, w(c.state === 'permission' ? 'Claude on your computer {id} waits for your permission' : 'Your computer {id} waits for you', '…' + c.id)))
      line.appendChild(el('span', null, w('{n} min', minutes(c.since))))
      box.appendChild(line)
      // a permission with no buttons: say where to answer it. The computer tells no reason, so the words hold for each one: a shell
      // command, a file that may hold a secret, away mode off, or no answer in time
      // hộp xin quyền không có nút: nói rõ trả lời ở đâu. Máy không báo lý do, nên câu này đúng với mọi lý do: lệnh shell, file có thể
      // chứa bí mật, chưa bật chế độ rời máy, hoặc không trả lời kịp
      if (i === last) box.appendChild(el('p', 'mine-why', w('Answer it on the computer: there are no buttons for it here. A shell command is never approved from the phone.')))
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
    var off = part.off = part.appendChild(el('button', 'btn', w('Unpair my computers')))
    off.type = 'button'
    off.addEventListener('click', function () {
      post('/tg/phone-unpair').then(function (r) {
        note.textContent = r.ok ? '' : (r.d.error || w('Could not save'))
        if (r.ok) refresh()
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
  }
  function refresh () {
    return call('/tg/phone').then(function (r) { return r.json() }).then(function (d) {
      phone = { computers: Array.isArray(d.computers) ? d.computers : [], max: d.max || 3, asks: Array.isArray(d.asks) ? d.asks : [], needsCode: d.needsCode !== false }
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
  postEvent('web_app_ready')
  postEvent('web_app_expand')
})()
