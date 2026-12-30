// The menu bar window: reads the wall view from /data every 30 seconds and draws one tab at a time.
// Khung thanh menu: đọc phần màn hình treo tường từ /data mỗi 30 giây và vẽ từng thẻ một.
;(function () {
  'use strict'
  var body = document.body
  // inside the macOS app the page is see-through, so the app's blurred background shows
  // trong app macOS trang trong suốt, để lộ nền mờ của app
  if (/AIWorkerApp\//.test(navigator.userAgent)) document.documentElement.classList.add('app')
  var words = JSON.parse(body.getAttribute('data-words') || '{}')
  var lang = body.getAttribute('data-lang') || 'en'
  var rate = Number(body.getAttribute('data-rate')) || 0
  var t = function (w, n) { return (words[w] || w).replace('{n}', n).replace('{time}', n) }
  var $ = function (id) { return document.getElementById(id) }
  var KINDS = { five_hour: '5-hour', seven_day: '7-day', seven_day_opus: '7-day Opus', seven_day_sonnet: '7-day Sonnet', spend_limit: 'spending' }
  var tab = 'waiting'
  var data = null
  var settings = { notify: true, notifyMinutes: 10 }
  // A page that hosts this window elsewhere (the manager browser extension) defines window.MiniApi first: data, state, save, unpair, setLang, openLink, each returning a promise.
  // Without it the window talks to its own server with its cookie, as the menu bar windows do.
  // Trang đặt khung này ở nơi khác (tiện ích trình duyệt của quản lý) định nghĩa window.MiniApi trước: data, state, save, unpair, setLang, openLink, mỗi hàm trả về promise.
  // Không có thì khung nói với chính máy chủ của nó bằng cookie, như các khung thanh menu.
  var api = window.MiniApi || null
  function json(r) {
    if (!r.ok) throw new Error(String(r.status))
    return r.json()
  }
  var server = api || {
    data: function () { return fetch('/data', { credentials: 'same-origin', cache: 'no-store' }).then(json) },
    // X-Mini-Panel: this page never takes the Tunnel invite meant for the app around it (board/pages.py mini_state)
    // X-Mini-Panel: trang này không bao giờ lấy mã mời Tunnel dành cho app bao quanh nó (board/pages.py mini_state)
    state: function () { return fetch('/mini/state', { credentials: 'same-origin', cache: 'no-store', headers: { 'X-Mini-Panel': '1' } }).then(function (r) { return r.ok ? r.json() : null }) },
    save: function (next) {
      return fetch('/mini/settings', { method: 'POST', credentials: 'same-origin', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(next) })
        .then(function (r) { return r.ok })
    },
    unpair: function () { return fetch('/mini/unpair', { method: 'POST', credentials: 'same-origin' }) }
  }

  function money(usd) {
    if (lang !== 'vi') return '$' + usd.toLocaleString('en-US', { minimumFractionDigits: 2, maximumFractionDigits: 2 })
    return Math.round(usd * rate).toLocaleString('vi-VN') + ' \u0111'
  }
  function minutesSince(ms) { return ms ? Math.max(0, Math.floor((Date.now() - ms) / 60000)) : 0 }
  function row(cls, name, val, extra) {
    var li = document.createElement('li')
    if (cls) li.className = cls
    var dot = document.createElement('span'); dot.className = 'dot'; li.appendChild(dot)
    // the name has a line of its own; the reason and the version go on a small line under it, so they never cut the name
    // tên có một dòng riêng; lý do và số bản nằm ở dòng nhỏ bên dưới, nên không bao giờ cắt tên
    var who = document.createElement('span'); who.className = 'who'; li.appendChild(who)
    var n = document.createElement('span'); n.className = 'name'; n.textContent = name; who.appendChild(n)
    var tags = document.createElement('span'); tags.className = 'tags'; who.appendChild(tags)
    if (extra) li.appendChild(extra)
    // the right side: the value, and under it a note about the person's computer (an old plugin), kept apart from the reason on the left
    // bên phải: giá trị, và bên dưới là ghi chú về máy của người đó (plugin cũ), tách khỏi lý do bên trái
    var side = document.createElement('span'); side.className = 'side'; li.appendChild(side)
    var v = document.createElement('span'); v.className = 'val'; v.textContent = val; side.appendChild(v)
    return li
  }
  // why a person waits, as a short tag under the name; a new sign-in stands out, since no answer clears it.
  // A board older than this field sends none: the row is as it was
  // vì sao một người đang chờ, một nhãn ngắn dưới tên; đăng nhập lại thì nổi hơn, vì không câu trả lời nào gỡ được nó.
  // Bảng cũ hơn trường này không gửi gì: dòng giữ như cũ
  var WHY = { permission: 'Permission', question: 'Question', auth: 'Sign in again' }
  function why(reason) {
    if (!WHY[reason]) return null
    var w = document.createElement('span'); w.className = 'why ' + reason; w.textContent = t(WHY[reason]); return w
  }
  // the plugin version on a person's computers, as a small tag under the name: the oldest one when they have several,
  // since that is the computer that needs /update; yellow when older than the newest in the team. A board older than the field sends none
  // phiên bản plugin trên các máy của một người, một nhãn nhỏ dưới tên: máy nhiều thì lấy bản cũ nhất,
  // vì đó là máy cần /update; tô vàng khi cũ hơn bản mới nhất trong nhóm. Bảng cũ hơn trường này không gửi gì
  function verParts(v) { return String(v).split(/[.+-]/).map(function (x) { return parseInt(x, 10) || 0 }) }
  function verOlder(a, b) {
    var x = verParts(a), y = verParts(b)
    for (var i = 0; i < Math.max(x.length, y.length); i++) if ((x[i] || 0) !== (y[i] || 0)) return (x[i] || 0) < (y[i] || 0)
    return false
  }
  function pluginOf(p) { return (p.pluginVersion || []).reduce(function (old, v) { return !old || verOlder(v, old) ? v : old }, '') }
  function newestPlugin() {
    var top = ''
    ;((data && data.people) || []).forEach(function (p) { (p.pluginVersion || []).forEach(function (v) { if (!top || verOlder(top, v)) top = v }) })
    return top
  }
  // only an old plugin shows, as "Old plugin" on the right under the value, far from the reason on the left so the two are never read
  // together; the number is in its tooltip, and the full board lists every version
  // chỉ plugin cũ mới hiện, thành "Plugin cũ" bên phải dưới giá trị, xa lý do bên trái để hai thứ không bị đọc liền nhau;
  // con số nằm trong chú thích, và bảng đầy đủ có mọi số bản
  function withVer(li, p) {
    var v = pluginOf(p)
    // below the lowest version the admin asks for, the tag turns red (the board sends pluginMin from 0.66.0)
    // dưới bản thấp nhất quản trị yêu cầu thì nhãn chuyển đỏ (bảng gửi pluginMin từ 0.66.0)
    var low = !!(data && data.pluginMin) && verOlder(v, data.pluginMin)
    if (!v || (!low && !verOlder(v, newestPlugin()))) return li
    var tag = document.createElement('span'); tag.className = low ? 'ver old low' : 'ver old'; tag.textContent = t('Old plugin'); tag.title = 'v' + v
    // a tap (a phone has no tooltip) or a click shows the number in its place, and another brings the words back
    // chạm (điện thoại không có chú thích) hay bấm thì hiện con số tại chỗ, chạm lần nữa thì về lại chữ
    tag.tabIndex = 0
    tag.setAttribute('role', 'button')
    var flip = function (e) {
      e.stopPropagation()
      tag.textContent = tag.textContent === t('Old plugin') ? 'v' + v : t('Old plugin')
    }
    tag.addEventListener('click', flip)
    tag.addEventListener('keydown', function (e) { if (e.key === 'Enter' || e.key === ' ') { e.preventDefault(); flip(e) } })
    li.querySelector('.side').appendChild(tag)
    return li
  }
  function empty(text) { var li = document.createElement('li'); li.className = 'empty'; li.textContent = text; return li }
  // a short bar inside a row: a quota turns red from 80%; a wait or a cost passes its own class and never turns red
  // thanh ngắn trong một dòng: hạn mức chuyển đỏ từ 80%; thời gian chờ hay chi phí truyền lớp riêng và không bao giờ đỏ
  function bar(pct, cls) {
    var b = document.createElement('span'); b.className = 'bar'
    var i = document.createElement('i'); i.style.width = Math.max(4, Math.min(100, pct)) + '%'
    if (cls) i.className = cls
    else if (pct >= 80) i.className = 'hi'
    b.appendChild(i); return b
  }
  // the big number at the top: how many people wait for an answer; when nobody does, today's cost takes its place,
  // so the window always opens on a number worth reading
  // con số to ở đầu khung: bao nhiêu người đang chờ trả lời; khi không ai chờ thì chi phí hôm nay thế chỗ,
  // để khung lúc nào mở ra cũng có một con số đáng đọc
  function hero(people, waiting) {
    var box = $('hero')
    if (!box) return
    var big = $('big')
    if (!data) { big.textContent = '\u2013'; $('bigLabel').textContent = t('waiting for an answer'); $('sub').textContent = ''; $('chart').hidden = true; $('stats').hidden = true; return }
    var working = totals() ? totals().working : people.filter(function (p) { return p.working }).length
    var total = totals() ? totals().usdToday : (data.people || []).reduce(function (sum, p) { return sum + (p.usdToday || 0) }, 0)
    if (waiting.length) {
      big.textContent = String(waiting.length)
      $('bigLabel').textContent = t('waiting for an answer')
      $('sub').textContent = t('{n} working', working) + ' \u00b7 ' + t('Cost today') + ' ' + money(total)
    } else {
      big.textContent = money(total)
      $('bigLabel').textContent = t('spent today')
      $('sub').textContent = t('Nobody is waiting') + ' \u00b7 ' + t('{n} working', working)
    }
    big.className = big.textContent.length > 9 ? 'long' : ''
    box.classList.toggle('alert', waiting.length > 0)
    chart(total)
    stats(people)
  }
  // three small numbers under the chart, from what /data already holds: today's tokens, open sessions, tasks handed to the helper assistants in 24 hours
  // ba con số nhỏ dưới biểu đồ, lấy từ thứ /data vốn có: token hôm nay, phiên đang mở, việc giao cho trợ lý phụ trong 24 giờ
  function stats(people) {
    var box = $('stats')
    var tokens = 0, sessions = 0, tasks = 0
    ;(data.people || []).forEach(function (p) { tokens += (p.tokensIn || 0) + (p.tokensOut || 0) })
    people.forEach(function (p) { sessions += p.openSessions || 0 })
    if (totals()) { tokens = totals().tokens || 0; sessions = totals().openSessions || 0 }
    ;(data.tasks24 || []).forEach(function (hours) { (hours || []).forEach(function (n) { tasks += n || 0 }) })
    box.textContent = ''
    box.hidden = false
    ;[[short(tokens), t('Tokens today')], [String(sessions), t('Open sessions')], [String(tasks), t('Delegated, 24 h')]].forEach(function (x) {
      var cell = document.createElement('div'); cell.className = 'stat'
      var v = document.createElement('b'); v.textContent = x[0]
      var l = document.createElement('small'); l.textContent = x[1]
      cell.appendChild(v); cell.appendChild(l); box.appendChild(cell)
    })
  }
  function short(n) {
    var units = [[1e9, 'B'], [1e6, 'M'], [1e3, 'K']]
    for (var i = 0; i < units.length; i++) if (n >= units[i][0]) return (n / units[i][0]).toFixed(n >= units[i][0] * 100 ? 0 : 1).replace(/\.0$/, '') + units[i][1]
    return String(n)
  }
  // the team's cost on each of the last 7 days, today last and in full colour, with a dashed line at the average;
  // today's column takes the live total, which the server's daily count only catches up with every few minutes
  // chi phí của cả team trong 7 ngày gần nhất, hôm nay ở cuối và tô đậm, kèm đường gạch ở mức trung bình;
  // cột hôm nay lấy tổng đang chạy, vì phần đếm theo ngày của máy chủ chỉ cập nhật vài phút một lần
  function chart(today) {
    var box = $('chart')
    var days = (data.teamDays || []).map(function (d) { return { day: d.day, usd: Number(d.usd) || 0 } })
    if (days.length < 2) { box.hidden = true; return }
    days[days.length - 1].usd = Math.max(days[days.length - 1].usd, today)
    var sum = 0, top = 0
    days.forEach(function (d) { sum += d.usd; top = Math.max(top, d.usd) })
    box.textContent = ''
    box.hidden = false
    var head = document.createElement('div'); head.className = 'c-head'
    var a = document.createElement('span'); a.textContent = t('Last 7 days')
    var b = document.createElement('span'); b.className = 'c-sum'; b.textContent = money(sum)
    head.appendChild(a); head.appendChild(b); box.appendChild(head)
    var plot = document.createElement('div'); plot.className = 'c-plot'
    var avg = sum / days.length
    if (top > 0) { var line = document.createElement('i'); line.className = 'c-avg'; line.style.bottom = (100 * avg / top) + '%'; plot.appendChild(line) }
    var names = document.createElement('div'); names.className = 'c-days'
    var locale = lang === 'vi' ? 'vi-VN' : 'en-US'
    days.forEach(function (d, i) {
      var col = document.createElement('span'); col.className = 'c-col' + (i === days.length - 1 ? ' today' : '')
      col.style.height = (top > 0 ? Math.max(3, 100 * d.usd / top) : 3) + '%'
      var when = new Date(d.day + 'T12:00:00')
      col.title = when.toLocaleDateString(locale, { weekday: 'long', day: 'numeric', month: 'numeric' }) + ': ' + money(d.usd)
      plot.appendChild(col)
      // Vietnamese days the short way people write them (T2 to T7, CN); English the usual three letters
      // ngày tiếng Việt viết gọn như mọi người vẫn viết (T2 tới T7, CN); tiếng Anh dùng ba chữ cái quen thuộc
      var n = document.createElement('span')
      n.textContent = lang === 'vi' ? (when.getDay() ? 'T' + (when.getDay() + 1) : 'CN') : when.toLocaleDateString(locale, { weekday: 'short' })
      names.appendChild(n)
    })
    box.appendChild(plot); box.appendChild(names)
  }


  // the highlight under the selected tab: placed on that tab, slides to the new one on a switch
  // ô nền dưới thẻ đang chọn: đặt đúng chỗ thẻ đó, đổi thẻ thì trượt sang
  function placeHighlight() {
    var nav = document.querySelector('nav'), on = document.querySelector('nav button[aria-selected=true]')
    if (!nav || !on) return
    var o = nav.querySelector('.o-chon')
    if (!o) { o = document.createElement('span'); o.className = 'o-chon'; nav.insertBefore(o, nav.firstChild); nav.classList.add('co-o') }
    o.style.width = on.offsetWidth + 'px'
    o.style.height = on.offsetHeight + 'px'
    o.style.transform = 'translate(' + on.offsetLeft + 'px,' + on.offsetTop + 'px)'
  }
  // switching tabs: the highlight slides, and the title and content fade quickly (on a click only, not on the automatic refresh)
  // đổi thẻ: ô nền trượt, tiêu đề và nội dung đổi mờ nhanh (chỉ khi bấm, không khi tự làm mới)
  function animate() {
    placeHighlight()
    ;['title', 'list', 'settings'].forEach(function (id) {
      var el = $(id)
      el.classList.remove('chuyen-the')
      void el.offsetWidth
      el.classList.add('chuyen-the')
    })
  }

  function draw() {
    var titles = { waiting: 'Waiting', working: 'Working', quota: 'Quota', cost: 'Cost today', settings: 'Settings' }
    $('title').textContent = t(titles[tab])
    document.querySelectorAll('nav button').forEach(function (b) { b.setAttribute('aria-selected', String(b.getAttribute('data-tab') === tab)) })
    var list = $('list')
    list.textContent = ''
    $('settings').hidden = tab !== 'settings'
    list.hidden = tab === 'settings'
    var people = data ? (data.people || []).filter(function (p) { return p.status !== 'offline' }) : []
    var waiting = people.filter(function (p) { return p.waiting })
    // a chat that reads totals only gets counts the server added up, and no person: one line per tab and a note why
    // chat chỉ được đọc tổng nhận các con số máy chủ đã cộng, không có người nào: mỗi thẻ một dòng và một câu giải thích
    if (totals()) waiting = new Array(totals().waiting || 0)
    hero(people, waiting)
    if (!data || tab === 'settings') return
    var badge = $('badge')
    badge.hidden = !waiting.length
    badge.textContent = String(waiting.length)
    if (totals()) {
      var sum = totals()
      if (tab === 'waiting') list.appendChild(row(sum.waiting ? 'long' : '', t('Waiting'), String(sum.waiting || 0)))
      else if (tab === 'working') list.appendChild(row('work', t('Working'), String(sum.working || 0)))
      else if (tab === 'cost') list.appendChild(row('work total', t('Whole team'), money(sum.usdToday || 0)))
      list.appendChild(empty(t('This chat reads totals only, so nobody is named.')))
      return
    }
    if (tab === 'waiting') {
      // the minutes are those of the reason shown beside them; an older server sends only the whole wait
      // số phút là của lý do hiện bên cạnh; máy chủ cũ hơn chỉ gửi cả lần chờ
      var since = function (p) { return p.waitReasonSince || p.waitingSince || 0 }
      waiting.sort(function (a, b) { return since(a) - since(b) })
      // no bar here: the minutes already say how long, and the name keeps the width
      // không có thanh ở đây: số phút đã nói chờ bao lâu, và tên giữ được bề ngang
      waiting.forEach(function (p) {
        var m = minutesSince(since(p))
        var li = row('wait' + (m >= settings.notifyMinutes ? ' long' : '') + (p.waitReason === 'auth' ? ' auth' : ''), p.name, m ? t('{n} min', m) : t('just now'))
        var tag = why(p.waitReason)
        withVer(li, p)
        if (tag) li.querySelector('.tags').insertBefore(tag, li.querySelector('.tags').firstChild)
        list.appendChild(li)
      })
      if (!waiting.length) list.appendChild(empty(t('Nobody is waiting')))
    } else if (tab === 'working') {
      // someone waiting in one session while another runs is in this tab too, as in the Waiting tab
      // người đang chờ ở một phiên trong khi phiên khác chạy cũng có ở thẻ này, như ở thẻ Đang chờ
      var working = people.filter(function (p) { return p.working })
      working.forEach(function (p) {
        var model = Object.keys(p.models || {})[0] || ''
        var m = /^claude-([a-z]+)-(\d+)(?:-(\d{1,2}))?/.exec(model)
        // the helpers this person has handed work to right now, by name: Gemini, ChatGPT, Gemma, then Claude's own subagents
        // các trợ lý người này đang giao việc lúc này, theo tên: Gemini, ChatGPT, Gemma, rồi các trợ lý con của Claude
        var helpers = ['Gemini', 'ChatGPT', 'Gemma'].filter(function (_, k) { return ((p.delegating || [])[k] || 0) > 0 })
          .concat((p.subagents || []).map(function (a) { return a.name + (a.count > 1 ? ' \u00d7' + a.count : '') }))
        var label = m ? m[1].charAt(0).toUpperCase() + m[1].slice(1) + ' ' + m[2] + (m[3] ? '.' + m[3] : '') : model
        list.appendChild(withVer(row('work', p.name, label + (helpers.length ? ' \u2192 ' + helpers.join(', ') : '')), p))
      })
      if (!working.length) list.appendChild(empty(t('Nobody is working')))
    } else if (tab === 'quota') {
      var seen = 0
      ;(data.people || []).forEach(function (p) {
        // every window the account reports: a plan without a 5-hour limit simply has no five_hour window
        // mọi khung tài khoản báo về: gói không giới hạn 5 giờ thì không có khung five_hour
        var w = ((p.quota || {}).windows || []).filter(function (x) { return typeof x.pct === 'number' })
        if (!w.length) return
        seen++
        var worst = w.reduce(function (a, b) { return b.pct > a.pct ? b : a })
        list.appendChild(row(worst.pct >= 80 ? 'long hi' : '', p.name, Math.round(worst.pct) + '% ' + (KINDS[worst.kind] ? t(KINDS[worst.kind]) : worst.kind), bar(worst.pct)))
      })
      if (!seen) list.appendChild(empty(t('No quota reading yet')))
    } else {
      var total = 0
      var sorted = (data.people || []).slice().sort(function (a, b) { return (b.usdToday || 0) - (a.usdToday || 0) })
      var top = sorted.length ? sorted[0].usdToday || 0 : 0
      sorted.forEach(function (p) {
        total += p.usdToday || 0
        if (p.usdToday) list.appendChild(withVer(row('', p.name, money(p.usdToday), bar(top ? 100 * p.usdToday / top : 0, 'c')), p))
      })
      list.insertBefore(row('work total', t('Whole team'), money(total)), list.firstChild)
    }
  }

  // the counts the server added up for a chat that reads totals only, or null for every other reader
  // các con số máy chủ đã cộng cho chat chỉ được đọc tổng, hoặc null với mọi người đọc khác
  function totals() { return data && data.totalsOnly && data.totals ? data.totals : null }

  function load() {
    Promise.resolve().then(server.data).then(function (d) {
      data = d
      var now = new Date()
      $('updated').textContent = t('Updated {time}', ('0' + now.getHours()).slice(-2) + ':' + ('0' + now.getMinutes()).slice(-2))
      $('updated').className = ''
      draw()
    }).catch(function () {
      data = null
      $('updated').textContent = t('Cannot reach the server')
      $('updated').className = 'err'
      draw()
    })
  }

  function loadSettings() {
    Promise.resolve().then(server.state).then(function (s) {
      if (!s) return
      settings = { notify: s.notify, notifyMinutes: s.notifyMinutes }
      $('notify').checked = !!s.notify
      $('minutes').value = String(s.notifyMinutes)
      redrawPickers.forEach(function (f) { f() })
      draw()
    })
  }

  function saveSettings() {
    var next = { notify: $('notify').checked, notifyMinutes: Number($('minutes').value) }
    Promise.resolve(next).then(server.save).catch(function () { return false }).then(function (ok) {
      $('saved').textContent = ok ? t('Saved') : t('Could not save')
      $('saved').className = ok ? '' : 'err'
      if (ok) { settings = next; draw() }
    })
  }

  document.querySelectorAll('nav button').forEach(function (b) {
    b.addEventListener('click', function () { tab = b.getAttribute('data-tab'); draw(); animate() })
  })
  placeHighlight()
  addEventListener('resize', placeHighlight)
  $('notify').addEventListener('change', saveSettings)
  $('minutes').addEventListener('change', saveSettings)
  // the macOS app answers through window.appState; the page talks to it through webkit.messageHandlers.app
  // app macOS trả lời qua window.appState; trang nói với app qua webkit.messageHandlers.app
  var toApp = window.webkit && window.webkit.messageHandlers && window.webkit.messageHandlers.app
  // the menu bar apps also send their own version, when they last asked the server, and a newer version the server hands out;
  // the Version row shows only then, so the browser extension and Telegram never show it
  // app thanh menu còn gửi số bản của nó, lúc hỏi máy chủ gần nhất, và bản mới hơn máy chủ đang phát;
  // dòng Phiên bản chỉ hiện khi đó, nên tiện ích trình duyệt và Telegram không bao giờ hiện nó
  var VERSION = /^\d{1,6}(\.\d{1,6}){0,3}$/
  function hhmm(ms) { var d = new Date(ms); return ('0' + d.getHours()).slice(-2) + ':' + ('0' + d.getMinutes()).slice(-2) }
  window.appState = function (s) {
    if (!s) return
    if (typeof s.login === 'boolean') $('login').checked = s.login
    if (typeof s.version !== 'string' || !VERSION.test(s.version)) return
    var update = typeof s.update === 'string' && VERSION.test(s.update) ? s.update : ''
    appInfo = { version: s.version, auto: s.auto, update: update }
    $('appver').hidden = false
    $('appverNum').textContent = s.version
    $('appverChecked').textContent = (update ? '' : t('Up to date') + ' · ') + (typeof s.checked === 'number' && s.checked > 0 ? t('checked {time}', hhmm(s.checked)) : '')
    // while the app updates itself it sends what it is doing ("Downloading version 1.3… 40%"), shown in place of Download
    // trong lúc app tự cập nhật, nó gửi việc đang làm ("Đang tải bản 1.3… 40%"), hiện thay cho nút Tải về
    var status = typeof s.status === 'string' ? s.status.slice(0, 120) : ''
    $('appverNew').hidden = !update && !status
    $('appverNewText').textContent = status || (update ? t('Version {n} is ready', update) : '')
    $('appverGet').hidden = !!status
    var asked = !!checkStarted
    checkDone(!!update)
    if (typeof showProgress === 'function') showProgress(typeof s.status === 'string' ? s.status : '')
    // a check the person asked for that finds a new version opens the card, unless they skipped that version
    // lần kiểm người dùng bấm mà thấy bản mới thì mở tấm thẻ, trừ khi họ đã bỏ qua bản đó
    if (asked && update && update !== skipped() && typeof s.status === 'string' && !s.status) setTimeout(function () { showUpdate(update) }, 900)
    else if (asked && !update) setTimeout(showUpToDate, 900)
    // the switch shows only for an app that can update itself, and says whether it does
    // công tắc chỉ hiện với app tự cập nhật được, và cho biết nó có đang tự cập nhật không
    $('appverAuto').parentNode.hidden = typeof s.auto !== 'boolean'
    if (typeof s.auto === 'boolean') $('appverAuto').checked = s.auto
  }
  if (toApp) toApp.postMessage({ action: 'hello' })
  // the Windows window (WebView2) and the Ubuntu window take short text messages: lang:en|vi, hello, login:on|off.
  // They answer hello through window.appState, like the macOS app, and show the start-at-login row (class host-login).
  // khung Windows (WebView2) và khung Ubuntu nhận tin ngắn: lang:en|vi, hello, login:on|off.
  // Chúng trả lời hello qua window.appState, như app macOS, và hiện dòng tự chạy khi đăng nhập (lớp host-login).
  function toHost(message) {
    if (window.chrome && window.chrome.webview) window.chrome.webview.postMessage(message)
    if (window.webkit && window.webkit.messageHandlers && window.webkit.messageHandlers.host) window.webkit.messageHandlers.host.postMessage(message)
  }
  function tellHost(code) { toHost('lang:' + code) }
  $('login').addEventListener('change', function () {
    if (toApp) toApp.postMessage({ action: 'login', on: $('login').checked })
    toHost('login:' + ($('login').checked ? 'on' : 'off'))
  })
  toHost('hello')
  tellHost(lang === 'vi' ? 'vi' : 'en')
  // ask the app to ask the server now; it answers through window.appState, which turns the button back on
  // nhờ app hỏi máy chủ ngay; app trả lời qua window.appState, nút được bật lại khi đó
  // The app answers in well under a second, too fast to see: the button spins for at least 0.8 s, then says what it found for
  // 2 s and the line under the version lights up, so a click always shows it did something. No answer in 15 s: it says so.
  // App trả lời chưa tới một giây, nhanh quá không kịp thấy: nút quay ít nhất 0,8 giây, rồi nói đã thấy gì trong 2 giây và dòng dưới
  // số bản sáng lên, nên bấm lúc nào cũng thấy có tác dụng. Sau 15 giây không có trả lời thì nút nói vậy.
  var checkStarted = 0, checkTimer = 0
  function checkDone(found) {
    var button = $('appverCheck')
    if (!checkStarted) { if (!button.classList.contains('done')) { button.disabled = false; button.textContent = t('Check for updates') } return }
    var wait = Math.max(0, 800 - (Date.now() - checkStarted))
    checkStarted = 0
    clearTimeout(checkTimer)
    setTimeout(function () {
      button.classList.remove('busy')
      button.classList.add('done')
      button.textContent = found ? t('A new version is ready') : t('You have the newest version')
      $('appverChecked').classList.add('flash')
      setTimeout(function () {
        button.classList.remove('done')
        button.disabled = false
        button.textContent = t('Check for updates')
        $('appverChecked').classList.remove('flash')
      }, 2000)
    }, wait)
  }
  $('appverCheck').addEventListener('click', function () {
    $('appverCheck').disabled = true
    $('appverCheck').classList.add('busy')
    $('appverCheck').textContent = t('Checking…')
    checkStarted = Date.now()
    checkTimer = setTimeout(function () {
      checkStarted = 0
      $('appverCheck').classList.remove('busy')
      $('appverCheck').disabled = false
      $('appverCheck').textContent = t('Could not check, try again')
    }, 15000)
    if (toApp) toApp.postMessage({ action: 'checkUpdate' })
    toHost('check')
  })
  // the app opens the board's download of the newer version in the browser
  // app mở chỗ tải bản mới trên bảng bằng trình duyệt
  // ---- What's new and a new version, drawn in the window like the questions: never a page outside ----
  // ---- Có gì mới và bản mới, vẽ trong khung như các câu hỏi: không bao giờ mở trang bên ngoài ----
  // which app asks: the window's own browser says the system (WebKit on macOS, WebView2 on Windows, WebKitGTK on Ubuntu)
  // app nào đang hỏi: trình duyệt của khung cho biết hệ điều hành (WebKit trên macOS, WebView2 trên Windows, WebKitGTK trên Ubuntu)
  var SYSTEM = /Windows/.test(navigator.userAgent) ? 'windows' : /Mac/.test(navigator.userAgent) ? 'mac' : 'linux'
  var appInfo = {}
  function releases() {
    try { return JSON.parse(document.body.getAttribute('data-news') || '[]').filter(function (r) { return r && r.versions && r.versions[SYSTEM] }) } catch (e) { return [] }
  }
  function day(text) { return String(text || '').split('-').reverse().join('/') }
  function card(cls) {
    var veil = document.createElement('div'); veil.className = 'hoi'
    var box = document.createElement('div'); box.className = 'hoi-the ' + cls; box.setAttribute('role', 'dialog')
    veil.appendChild(box)
    function close() { veil.remove(); document.removeEventListener('keydown', key, true); if (box.onclose) box.onclose() }
    function key(e) { if (e.key === 'Escape') { e.stopPropagation(); e.preventDefault(); close() } }
    veil.addEventListener('click', function (e) { if (e.target === veil) close() })
    document.addEventListener('keydown', key, true)
    document.body.appendChild(veil)
    box.close = close
    return box
  }
  function el(tag, cls, text) { var e = document.createElement(tag); if (cls) e.className = cls; if (text != null) e.textContent = text; return e }
  function head(box, title, sub) {
    var h = el('div', 'the-dau'); h.appendChild(el('span', 'logo')); var w = el('div'); w.appendChild(el('b', '', title)); if (sub) w.appendChild(el('small', '', sub)); h.appendChild(w); box.appendChild(h)
  }
  function notesList(notes) { var ul = el('ul', 'ghi-chu'); (notes || []).forEach(function (n) { ul.appendChild(el('li', '', n)) }); return ul }
  // Version history: each release folds open, the newest first and open, the installed one marked
  // Lịch sử phiên bản: mỗi bản mở ra gập lại được, bản mới nhất ở trên và đang mở, bản đang cài có nhãn
  $('appverNews').addEventListener('click', function () {
    var box = card('lich-su')
    head(box, t('Version history'), t("What's new in the latest versions."))
    releases().slice(0, 3).forEach(function (r, i) {
      var item = el('div', 'ban' + (i === 0 ? ' mo' : ''))
      var top = el('button', 'ban-dau'); top.type = 'button'
      top.appendChild(el('span', 'mui'))
      var name = el('span', 'ten'); name.appendChild(el('b', '', 'AI Worker ' + r.versions[SYSTEM])); name.appendChild(el('small', '', day(r.date))); top.appendChild(name)
      if (r.versions[SYSTEM] === appInfo.version) top.appendChild(el('span', 'da-cai', t('Installed')))
      top.addEventListener('click', function () { item.classList.toggle('mo') })
      item.appendChild(top); item.appendChild(notesList(r.notes)); box.appendChild(item)
    })
    var row = el('div', 'hoi-nut'); var ok = el('button', 'btn', t('Close')); ok.type = 'button'; ok.addEventListener('click', box.close); row.appendChild(ok); box.appendChild(row)
    ok.focus()
  })
  // A new version, when the person checks or chooses to update: what it brings, and the choice; installing turns the card into
  // the progress the app reports, until the app quits and opens again on the new version
  // Bản mới, khi người dùng kiểm hoặc chọn cập nhật: bản đó có gì, và lựa chọn; bấm cài thì tấm thẻ chuyển thành tiến trình app báo,
  // cho tới khi app thoát và mở lại ở bản mới
  // Up to date: a small card in the middle of the window, like a Mac app's, with OK and Version history
  // Đang là bản mới nhất: tấm thẻ nhỏ giữa khung, như app Mac, có OK và Lịch sử phiên bản
  function showUpToDate() {
    var box = card('moi-nhat')
    box.parentNode.classList.add('giua')
    box.appendChild(el('span', 'logo'))
    box.appendChild(el('b', '', t("You're up to date!")))
    box.appendChild(el('p', '', t('AI Worker {n} is the newest version.', appInfo.version || '')))
    var ok = el('button', 'btn primary', 'OK'); ok.type = 'button'; ok.addEventListener('click', box.close)
    var history = el('button', 'btn', t('Version history')); history.type = 'button'
    history.addEventListener('click', function () { box.close(); $('appverNews').click() })
    box.appendChild(ok); box.appendChild(history)
    ok.focus()
  }
  var updateCard = null
  function skipped() { try { return localStorage.getItem('aiw-skip-version') || '' } catch (e) { return '' } }
  function showUpdate(version) {
    if (updateCard || !version) return
    var box = updateCard = card('ban-moi')
    box.onclose = function () { updateCard = null }
    head(box, t('A new version of AI Worker is ready'), t('Version {n} is out, you have {old}. Install it now?', version).replace('{old}', appInfo.version || '?'))
    var release = releases().filter(function (r) { return r.versions[SYSTEM] === version })[0]
    var body = el('div', 'noi-dung')
    body.appendChild(el('b', '', 'AI Worker ' + version)); body.appendChild(notesList(release ? release.notes : []))
    box.appendChild(body)
    var auto = el('label', 'tu-cai'); var tick = el('input'); tick.type = 'checkbox'; tick.checked = appInfo.auto !== false
    auto.appendChild(tick); auto.appendChild(el('span', '', t('Install updates automatically')))
    if (typeof appInfo.auto === 'boolean') box.appendChild(auto)
    var row = el('div', 'hoi-nut ba')
    var skip = el('button', 'btn', t('Skip this version')); skip.type = 'button'
    var later = el('button', 'btn', t('Remind me later')); later.type = 'button'
    var go = el('button', 'btn primary', t('Install update')); go.type = 'button'
    function keepAuto() { if (typeof appInfo.auto === 'boolean' && tick.checked !== appInfo.auto) { $('appverAuto').checked = tick.checked; $('appverAuto').dispatchEvent(new Event('change')) } }
    skip.addEventListener('click', function () { try { localStorage.setItem('aiw-skip-version', version) } catch (e) {} keepAuto(); box.close() })
    later.addEventListener('click', function () { keepAuto(); box.close() })
    go.addEventListener('click', function () {
      keepAuto()
      box.textContent = ''
      head(box, t('Updating AI Worker'), t('The app opens again by itself when it is done.'))
      var bar = el('div', 'tien-trinh'); bar.appendChild(el('i')); box.appendChild(bar)
      box.appendChild(el('p', 'tien-chu', t('Checking…')))
      box.classList.add('dang-cai')
      if (toApp) toApp.postMessage({ action: 'getUpdate' })
      toHost('update')
    })
    row.appendChild(skip); row.appendChild(later); row.appendChild(go); box.appendChild(row)
    go.focus()
  }
  // the progress line the app sends ("Downloading version 1.4… 40%") fills the bar; an empty one after it means it stopped
  // dòng tiến trình app gửi ("Đang tải bản 1.4… 40%") lấp đầy thanh; dòng rỗng sau đó nghĩa là đã dừng
  function showProgress(status) {
    if (!updateCard || !updateCard.classList.contains('dang-cai')) return
    var fill = updateCard.querySelector('.tien-trinh i')
    // the app stopped without quitting: it says why in a notification, so the card goes
    // app dừng mà không thoát: nó nói lý do bằng thông báo, nên tấm thẻ đóng lại
    if (!status) { if (fill.style.width) updateCard.close(); return }
    updateCard.querySelector('.tien-chu').textContent = status
    var m = /(\d{1,3})%/.exec(status)
    if (m) fill.style.width = Math.min(100, +m[1]) + '%'
    else if (parseInt(fill.style.width, 10) >= 95) fill.style.width = '100%'
    else if (!fill.style.width) fill.style.width = '3%'
  }

  $('appverAuto').addEventListener('change', function () {
    if (toApp) toApp.postMessage({ action: 'autoUpdate', on: $('appverAuto').checked })
    toHost('auto:' + ($('appverAuto').checked ? 'on' : 'off'))
  })
  $('appverGet').addEventListener('click', function () { showUpdate(appInfo.update) })
  // the page language is the board's own lang cookie; the macOS app is told too, for its menu and notifications
  // ngôn ngữ trang là cookie lang của bảng; app macOS cũng được báo, cho menu và thông báo của nó
  $('lang').value = lang === 'vi' ? 'vi' : 'en'
  $('lang').addEventListener('change', function () {
    var code = $('lang').value === 'vi' ? 'vi' : 'en'
    // the extension keeps the choice itself and draws the window again in that language
    // tiện ích tự giữ lựa chọn và vẽ lại khung theo ngôn ngữ đó
    if (api) { api.setLang(code); return }
    document.cookie = 'lang=' + code + '; path=/; max-age=31536000; SameSite=Lax'
    if (toApp) toApp.postMessage({ action: 'lang', value: code })
    tellHost(code)
    window.location.reload()
  })
  // A question drawn in the window itself instead of the browser's own dialog (which says "localhost says" and gets cut off):
  // a card that slides up from the bottom, Cancel and the action; Escape or a click outside the card cancels.
  // Câu hỏi vẽ ngay trong khung thay cho hộp mặc định của trình duyệt (ghi "localhost says" và bị cắt):
  // tấm thẻ trượt lên từ đáy, nút Huỷ và nút thao tác; Escape hoặc bấm ra ngoài thẻ là huỷ.
  function ask(text, action, danger, yes) {
    var veil = document.createElement('div'); veil.className = 'hoi'
    var card = document.createElement('div'); card.className = 'hoi-the'; card.setAttribute('role', 'alertdialog')
    var p = document.createElement('p'); p.textContent = text
    var row = document.createElement('div'); row.className = 'hoi-nut'
    var no = document.createElement('button'); no.type = 'button'; no.className = 'btn'; no.textContent = t('Cancel')
    var ok = document.createElement('button'); ok.type = 'button'; ok.className = 'btn' + (danger ? ' danger' : ''); ok.textContent = action
    row.appendChild(no); row.appendChild(ok); card.appendChild(p); card.appendChild(row); veil.appendChild(card)
    function close() { veil.remove(); document.removeEventListener('keydown', key, true) }
    function key(e) { if (e.key === 'Escape') { e.stopPropagation(); e.preventDefault(); close() } }
    no.addEventListener('click', close)
    ok.addEventListener('click', function () { close(); yes() })
    veil.addEventListener('click', function (e) { if (e.target === veil) close() })
    document.addEventListener('keydown', key, true)
    document.body.appendChild(veil)
    no.focus()
  }
  $('uninstall').addEventListener('click', function () {
    if (toApp) {
      ask(t('Remove the app from this Mac? This computer is unpaired and the app goes to the Trash.'), t('Remove the app'), true, function () { toApp.postMessage({ action: 'uninstall' }) })
      return
    }
    // the Windows and Ubuntu windows: unpair on the server first, then the window removes the app from this computer
    // khung Windows và Ubuntu: bỏ ghép trên máy chủ trước, rồi khung gỡ app khỏi máy này
    ask(t('Remove the app from this computer? This computer is unpaired and the app is removed.'), t('Remove the app'), true, function () {
      Promise.resolve().then(server.unpair).catch(function () {}).then(function () { toHost('uninstall') })
    })
  })
  // quit the app (before installing a new copy over it): no question, opening it again brings it back as it was
  // thoát app (trước khi cài bản mới đè lên): không hỏi, mở lại là như cũ
  $('quit').addEventListener('click', function () {
    if (toApp) toApp.postMessage({ action: 'quit' })
    else toHost('quit')
  })
  $('unpair').addEventListener('click', function () {
    ask(t('Unpair this computer? You will need to sign in again to use it.'), t('Unpair this computer'), false, function () {
      // the Mac app is told at once and shows the sign-in form; the page reload is for the other windows
      // app Mac được báo ngay và hiện màn đăng nhập; tải lại trang là cho các khung khác
      Promise.resolve().then(server.unpair).then(function () { if (toApp) toApp.postMessage({ action: 'unpaired' }); window.location.reload() })
    })
  })
  // drop-downs drawn in the window's own style: a rounded list on the glass, a tick on the chosen line; the real select still holds the value
  // ô xổ xuống vẽ theo kiểu của khung: danh sách bo góc, nền kính, dấu tích ở dòng đang chọn; ô gốc vẫn giữ giá trị
  var redrawPickers = []
  function nicePicker(sel) {
    var box = document.createElement('div'); box.className = 'chon'
    var btn = document.createElement('button'); btn.type = 'button'; btn.className = 'chon-nut'; btn.setAttribute('aria-haspopup', 'listbox')
    var ds = document.createElement('ul'); ds.className = 'chon-ds'; ds.setAttribute('role', 'listbox'); ds.hidden = true
    function label() { var o = sel.options[sel.selectedIndex]; btn.textContent = o ? o.textContent : '' }
    function pick(i) {
      close()
      if (sel.selectedIndex !== i) { sel.selectedIndex = i; label(); sel.dispatchEvent(new Event('change')) }
      btn.focus()
    }
    function open() {
      ds.textContent = ''
      Array.prototype.forEach.call(sel.options, function (o, i) {
        var li = document.createElement('li'); li.setAttribute('role', 'option'); li.textContent = o.textContent
        li.setAttribute('aria-selected', String(i === sel.selectedIndex))
        li.addEventListener('click', function (e) { e.stopPropagation(); pick(i) })
        ds.appendChild(li)
      })
      ds.hidden = false; box.classList.add('mo')
      // near the bottom of the window the list opens upward, so it is not cut off
      // gần đáy khung thì mở lên trên, để danh sách không bị cắt
      var r = btn.getBoundingClientRect()
      ds.classList.toggle('len', window.innerHeight - r.bottom < ds.offsetHeight + 8 && r.top > ds.offsetHeight + 8)
    }
    function close() { ds.hidden = true; box.classList.remove('mo') }
    btn.addEventListener('click', function (e) { e.stopPropagation(); if (ds.hidden) open(); else close() })
    btn.addEventListener('keydown', function (e) {
      if (e.key === 'ArrowDown' || e.key === 'ArrowUp') {
        e.preventDefault()
        var i = Math.max(0, Math.min(sel.options.length - 1, sel.selectedIndex + (e.key === 'ArrowDown' ? 1 : -1)))
        if (i !== sel.selectedIndex) { sel.selectedIndex = i; label(); sel.dispatchEvent(new Event('change')) }
      } else if (e.key === 'Escape' && !ds.hidden) { e.stopPropagation(); close() }
    })
    document.addEventListener('click', close)
    sel.parentNode.insertBefore(box, sel)
    box.appendChild(btn); box.appendChild(ds); box.appendChild(sel)
    sel.hidden = true
    // a row with a drop-down: text on the left (wrapping within its own part when long), the drop-down and its unit together on the right
    // dòng có ô chọn: chữ bên trái (dài thì xuống dòng trong phần của nó), ô chọn và đơn vị đứng chung bên phải
    var row = box.closest('.row')
    if (row && row.querySelector('input[type=checkbox]')) {
      // with a check box in front: the drop-down and its unit stay together; they sit on the text's line when it fits,
      // otherwise they move down together, lined up under the text
      // có ô đánh dấu phía trước: ô chọn và đơn vị đi liền nhau; đủ chỗ thì nằm cùng dòng với chữ,
      // không đủ thì cùng xuống dòng, thụt vào thẳng hàng dưới chữ
      var group = document.createElement('span'); group.className = 'cum'
      row.insertBefore(group, box)
      group.appendChild(box)
      while (group.nextSibling) group.appendChild(group.nextSibling)
      row.classList.add('co-o-danh-dau')
      var text = row.querySelector('label')
      var align = function () { group.classList.remove('xuong'); if (group.offsetTop > text.offsetTop + 4) group.classList.add('xuong') }
      new ResizeObserver(align).observe(row); align()
    } else if (row) row.classList.add('co-chon')
    label()
    redrawPickers.push(label)
  }
  document.querySelectorAll('.row select').forEach(nicePicker)
  // inside the extension a link such as /board points at the extension itself, so the host opens it on the board
  // trong tiện ích, liên kết như /board trỏ vào chính tiện ích, nên bên chứa mở nó trên bảng
  if (api && api.openLink) {
    document.querySelectorAll('.mini a[href]').forEach(function (a) {
      a.addEventListener('click', function (e) { e.preventDefault(); api.openLink(a.getAttribute('href')) })
    })
  }
  draw()
  load()
  loadSettings()
  setInterval(load, 30000)
})()
