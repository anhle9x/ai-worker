// Admin page: OTP accounts, locations, Team plan, open sessions, audit log. The server checks the right for every action itself.
// Trang quản trị: tài khoản OTP, địa điểm, gói Team, phiên đang mở, nhật ký. Máy chủ tự kiểm quyền từng thao tác.
;(function () {
  'use strict'
  // The 34 provinces and cities after the merger; rough coordinates, only used to place a dot on the map. Names stay Vietnamese on purpose.
  // 34 tỉnh, thành sau sáp nhập; toạ độ xấp xỉ, chỉ để chấm lên bản đồ. Tên giữ tiếng Việt có chủ đích.
  const PROVINCES = [['Hà Nội', 21.03, 105.85], ['TP. Hồ Chí Minh', 10.78, 106.7], ['Hải Phòng', 20.86, 106.68], ['Đà Nẵng', 16.05, 108.21], ['Cần Thơ', 10.04, 105.78], ['Huế', 16.46, 107.59], ['An Giang', 10.01, 105.08], ['Bắc Ninh', 21.28, 106.2], ['Cà Mau', 9.18, 105.15], ['Cao Bằng', 22.67, 106.26], ['Đắk Lắk', 12.67, 108.04], ['Điện Biên', 21.39, 103.02], ['Đồng Nai', 10.95, 106.82], ['Đồng Tháp', 10.36, 106.36], ['Gia Lai', 13.78, 109.22], ['Hà Tĩnh', 18.34, 105.91], ['Hưng Yên', 20.65, 106.05], ['Khánh Hòa', 12.24, 109.19], ['Lai Châu', 22.39, 103.46], ['Lâm Đồng', 11.94, 108.44], ['Lạng Sơn', 21.85, 106.76], ['Lào Cai', 21.72, 104.9], ['Nghệ An', 18.67, 105.68], ['Ninh Bình', 20.25, 105.97], ['Phú Thọ', 21.32, 105.4], ['Quảng Ngãi', 15.12, 108.8], ['Quảng Ninh', 20.95, 107.08], ['Quảng Trị', 17.47, 106.62], ['Sơn La', 21.33, 103.91], ['Tây Ninh', 10.54, 106.41], ['Thái Nguyên', 21.59, 105.85], ['Thanh Hóa', 19.81, 105.78], ['Tuyên Quang', 21.82, 105.21], ['Vĩnh Long', 10.25, 105.97]] // i18n-allow
  const ROLE_NAMES = { 'admin': tx('Admin'), viewer: tx('View only'), wall: tx('Wall display') }
  const ACTION_NAMES = {
    'login': tx('Log in'), 'login-failed': tx('Login failed'), 'confirmed': tx('Re-enter OTP'), 'confirm-failed': tx('Wrong OTP re-entered'), 'confirm-required': tx('OTP not re-entered'),
    'role-denied': tx('Denied by role'), error: tx('Error'), assign: tx('Add network'), unassign: tx('Remove network'), 'unassign-delete-location': tx('Last network removed, location deleted'), 'set-sales': tx('Mark as sales'), csv: tx('Load CSV'),
    'account-create': tx('Create account'), 'account-reissue': tx('Reissue key'), 'account-role': tx('Change role'), 'account-delete': tx('Delete account'), 'end-session': tx('End session'),
    'plugin-msi': tx('Downloaded the staff plugin installer'), 'plugin-mac': tx('Downloaded the staff installer for Mac'), 'plugin-ubuntu': tx('Downloaded the staff installer for Ubuntu'), 'tv-request-code': tx('Screen asked for code'), 'tv-refused': tx('Code request refused'), 'tv-view': tx('Viewed screen request'), 'tv-approve': tx('Approved screen'), 'tv-joined': tx('Screen joined board'), 'tv-revoke': tx('Revoked screen'), 'tv-self-exit': tx('Screen exited by itself'), 'tv-unpaired-itself': tx('Paired device unpaired itself'), 'tv-reload': tx('Reloaded screen remotely'), 'tv-rename': tx('Renamed screen'), 'tv-ip-changed': tx('Screen changed IP'), 'tv-renewed': tx('Renewed screen'),
    'tv-revoked-key-used': tx('Revoked device asked again'), 'telegram-seal': tx('Sent the day\'s fingerprint to Telegram'), 'mcp-rate-limited': tx('Key for an AI tool asked too often'),
    'device-revoked': tx('Revoked a computer\'s key'), 'device-forgotten': tx('Let a computer enrol again'), 'device-relinked': tx('Changed the person of a computer'),
    'device-deleted': tx('Deleted a silent computer'), 'plugin-policy': tx('Changed the plugin update settings'),
    'device-roaming-on': tx('Let a computer send from any network'), 'plugin-msi-tunnel': tx('Downloaded the Windows installer with Tunnel'), 'plugin-mac-tunnel': tx('Downloaded the Mac installer with Tunnel'), 'plugin-ubuntu-tunnel': tx('Downloaded the Ubuntu installer with Tunnel'), 'device-roaming-off': tx('Kept a computer to the office network'),
    'location-auto-join': tx('A network joined a location by itself'), 'location-auto-new': tx('A location was found by itself'), 'telegram-new-place': tx('Told admins of a network with no location'), 'device-secret-rotated': tx('Renewed the secret of the computers\' keys'), 'menubar-pair-failed': tx('Menu bar pairing failed'), 'menubar-pair-refused': tx('Menu bar pairing refused'), 'menubar-self-pair': tx('Paired a menu bar app'), 'menubar-app-update': tx('A menu bar app downloaded its update'), 'project-rate-limited': tx('Key for an AI project sent too often'), 'telegram-alert': tx('Sent an alert to Telegram'), 'telegram-alerts-on': tx('Turned alerts on for a chat'), 'telegram-alerts-off': tx('Turned alerts off for a chat'), 'telegram-rate-limited': tx('Telegram chat asked too often'), 'telegram-stop': tx('A chat stopped the bot'),
    'tunnel-invite': tx('Made a Tunnel invite'), 'tunnel-invite-fetched': tx('A computer took its Tunnel invite'), 'tunnel-enroll': tx('A computer connected to Tunnel'),
    'tunnel-enroll-failed': tx('Tunnel invite refused'), 'tunnel-revoke': tx('Revoked a computer from Tunnel'), 'tunnel-leave': tx('A computer left Tunnel when AI Worker was removed'), 'telegram-tunnel': tx('Told admins of a Tunnel change'),
    'share-screen-on': tx('Turned screen sharing on'), 'share-screen-off': tx('Turned screen sharing off'), 'phone-approve-on': tx('Turned approving from a phone on'), 'approve-verified-admin': tx('An admin verified their own phone with the OTP: no code for 30 days'), 'phone-approve-off': tx('Turned approving from a phone off'),
    'phone-code': tx('A computer asked for a code to pair a phone'), 'phone-pair': tx('Paired a phone with a computer'), 'phone-pair-refused': tx('Wrong code to pair a phone'), 'phone-unpair': tx('Unpaired a phone from its computers'), 'telegram-phone-alert': tx('Told a phone its computer waits'),
    'approve-away-on': tx('Turned away mode on'), 'approve-away-off': tx('Turned away mode off'), 'approve-open': tx('A computer asked its phone for a permission'), 'approve-allow': tx('Allowed once from a phone'), 'approve-deny': tx('Denied from a phone'), 'approve-expire': tx('A request to a phone ran out'), 'approve-close': tx('A request to a phone was answered at the computer'), 'approve-refused': tx('Wrong away code typed on a phone'), 'approve-verified': tx('A phone typed its away code: no code for 30 days'), 'telegram-approve-ask': tx('Told a phone of a request'), 'telegram-protect-on': tx('Blocked screenshots of bot messages'), 'telegram-protect-off': tx('Allowed screenshots of bot messages'), 'gemma-server-set': tx('Set the Gemma server'), 'gemma-server-off': tx('Turned the Gemma server off'), 'gemma-check': tx('Checked a Gemma server'),
    'account-telegram-unlink': tx('Unlink Telegram'), 'telegram-link': tx('Link Telegram'), 'telegram-unlink': tx('Unlink Telegram'), 'telegram-link-failed': tx('Telegram link failed'),
    'share-ticket': tx('Made a link to share a screen'), 'share-request': tx('A screen waits for IT'), 'share-claim': tx('Took a code to view a screen'), 'share-claim-failed': tx('Wrong code to view a screen'),
    'share-allow': tx('A person let IT see their screen'), 'share-refuse': tx('A person refused to share their screen'), 'share-end': tx('Screen viewing ended'), 'telegram-share': tx('Told admins of a screen being viewed'),
    'telegram-app-on': tx('Allowed a chat the window'), 'telegram-app-off': tx('Stopped a chat\'s window'), 'telegram-app-open': tx('Chat opened the window'), 'telegram-app-refused': tx('Window refused'), 'telegram-app-away-on': tx('Let a chat open the window from any network'), 'telegram-app-away-off': tx('Kept a chat\'s window to the office network'),
    'viewer-open-limit': tx('Set how long staff may let admins in without asking'), 'viewer-open-control': tx('Took the password to control a computer without asking'),
    'viewer-open-close': tx('Closed a computer\'s door for admins'), 'viewer-open-on': tx('A computer let admins in without asking'),
    'viewer-open-changed': tx('A computer opened again with a new password'), 'viewer-open-again': tx('A computer gave its open door again'),
    'viewer-open-off': tx('A computer stopped letting admins in without asking'), 'viewer-open-expired': tx('Time to let admins in without asking ran out'),
    'viewer-open-gone': tx('A computer\'s open door was removed'), 'viewer-open-board': tx('A computer closed its door: board out of reach'),
    'viewer-open-restart': tx('A computer closed its door when it restarted'), 'viewer-open-refused': tx('A computer asked to let admins in: refused'),
    'viewer-open-session-start': tx('A remote session started'), 'viewer-open-session-end': tx('A remote session ended'),
    'telegram-viewer-open': tx('Told admins about letting admins in without asking'),
    'tunnel-update-pilot': tx('Ticked a computer to try Tunnel updates first'), 'tunnel-update-pilot-off': tx('Unticked a computer from trying Tunnel updates first'),
    'tunnel-update-release': tx('Opened a Tunnel update to all computers'), 'tunnel-update-download': tx('A computer fetched a Tunnel update'),
    'tunnel-update-installed': tx('A computer runs a new Tunnel'), 'tunnel-update-rolled-back': tx('A new Tunnel did not reach the board: back to the old one'),
    'tunnel-update-failed': tx('A Tunnel update failed'),
  }
  // Error text that means "the admin cancelled", so no error toast is shown.
  // Chữ lỗi nghĩa là "quản trị viên đã huỷ", nên không hiện thông báo lỗi.
  const CANCELLED = tx('Cancelled')
  const viewerName = document.body.dataset.user || ''
  const root = document.getElementById('admin')
  const o = (el, cls, text) => {
    const e = document.createElement(el)
    if (cls) e.className = cls
    if (text !== undefined) e.textContent = text
    return e
  }
  const button = (text, actions, cls) => {
    const b = o('button', cls || 'qt-button', text)
    b.type = 'button'
    if (actions) b.addEventListener('click', actions)
    return b
  }
  const dateTime = ms => new Date(ms).toLocaleString(I18n.locale, { hour12: false })
  // a time the server kept as text (2026-11-19T08:30:00): cut to n characters, and in Vietnamese the day reads 19/11/2026
  // một thời điểm máy chủ giữ dạng chữ (2026-11-19T08:30:00): cắt còn n ký tự, và trong tiếng Việt ngày đọc là 19/11/2026
  const stamp = (iso, n) => {
    const text = String(iso || '').replace('T', ' ').slice(0, n)
    return I18n.locale === 'vi-VN' ? text.replace(/^(\d{4})-(\d{2})-(\d{2})/, '$3/$2/$1') : text
  }
  // Vietnamese mode shows dong through the rate as before; English shows US dollars with no conversion.
  // Tiếng Việt hiện đồng qua tỉ giá như trước; tiếng Anh hiện đô la Mỹ, không quy đổi.
  const compactMoney = d => (d >= 1e6 ? (d / 1e6).toFixed(2).replace('.', ',') + 'tr' : d >= 1e3 ? Math.round(d / 1e3) + 'k' : Math.round(d)) + ' đ' // i18n-allow
  const money = (dollars, rate) => (I18n.lang === 'vi' ? compactMoney(dollars * rate) : '$' + dollars.toFixed(2))

  let snapshot = null, month = '', newSecret = null, singlesOpen = false, dateFrom = '', dateTo = '', tvRequest = null, tvCode = ''
  // ip -> what is half filled in
  // ip -> nội dung đang điền dở
  const drafts = new Map()
  const notice = o('div', 'qt-notice')
  notice.hidden = true
  notice.setAttribute('role', 'status')
  function toast(text, isError) {
    notice.textContent = text
    notice.classList.toggle('error', !!isError)
    notice.hidden = false
    clearInterval(countdown.t)
    clearTimeout(toast.t)
    toast.t = setTimeout(() => (notice.hidden = true), isError ? 9000 : 4000)
  }
  // The TV asks the server every 10 seconds, so it may reload before the countdown ends; the server does not report back, so at the end we only remind to check.
  // TV hỏi máy chủ 10 giây một lần nên có thể tải lại sớm hơn lúc đếm xong; máy chủ không báo lại nên hết giờ chỉ nhắc kiểm tra.
  function countdown(name, seconds) {
    const endAt = Date.now() + seconds * 1000
    const text = () => tx('{name} will reload within {n} seconds', { name, n: Math.ceil((endAt - Date.now()) / 1000) })
    toast(text())
    clearTimeout(toast.t)
    countdown.t = setInterval(() => {
      if (Date.now() < endAt) notice.textContent = text()
      else toast(tx('Over {seconds} seconds have passed. If {name} has not reloaded, check that the screen is still on', { seconds, name }))
    }, 1000)
  }

  // Box to re-enter the OTP code: resolves to true once confirmed.
  // Hộp nhập lại mã OTP: trả về true khi đã xác nhận.
  const dialog = o('dialog', 'qt-dialog')
  const dialogForm = o('form')
  dialogForm.method = 'dialog'
  const otpInput = o('input')
  otpInput.inputMode = 'numeric'
  otpInput.maxLength = 6
  otpInput.autocomplete = 'one-time-code'
  otpInput.setAttribute('aria-label', tx('OTP code'))
  const dialogError = o('small', 'qt-error')
  const dialogOk = o('button', 'qt-button primary', tx('Confirm'))
  dialogOk.type = 'submit'
  const dialogCancel = button(tx('Cancel'), () => dialog.close('cancel'))
  const dialogButtons = o('div', 'qt-row')
  dialogButtons.append(dialogOk, dialogCancel)
  dialogForm.append(o('b', '', tx('Enter your OTP code again')), o('small', '', tx('This action needs confirmation, valid for 5 minutes. The code you just used to log in cannot be reused, wait for a new one.')), otpInput, dialogError, dialogButtons)
  dialog.append(dialogForm)
  // Kept outside #qt: ve() replaces all of #qt, and removing an open box from the page would lose its modal state.
  // Để ngoài #qt: ve() thay toàn bộ #qt, gỡ hộp đang mở khỏi trang sẽ làm nó mất trạng thái modal.
  document.body.append(dialog)
  function askOtp() {
    return new Promise(done => {
      otpInput.value = ''
      dialogError.textContent = ''
      const submit = async e => {
        e.preventDefault()
        dialogOk.disabled = true
        try {
          const r = await fetch('/admin/confirm', { method: 'POST', credentials: 'same-origin', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ code: otpInput.value.trim() }) })
          if (r.status === 401) return location.reload()
          if (r.ok) {
            dialog.close('ok')
            return
          }
          dialogError.textContent = (await r.json().catch(() => ({}))).error || tx('Could not confirm')
          otpInput.value = ''
        } catch {
          dialogError.textContent = tx('Connection lost, try again')
        } finally {
          dialogOk.disabled = false
        }
      }
      dialogForm.addEventListener('submit', submit)
      dialog.addEventListener('close', () => {
        dialogForm.removeEventListener('submit', submit)
        done(dialog.returnValue === 'ok')
      }, { once: true })
      dialog.returnValue = ''
      dialog.showModal()
      otpInput.focus()
    })
  }

  async function submit(path, body) {
    for (let attempt = 0; attempt < 2; attempt++) {
      const r = await fetch(path, { method: 'POST', credentials: 'same-origin', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(body) })
      if (r.status === 401) location.reload()
      const d = await r.json().catch(() => ({}))
      if (r.ok) return d
      if (d.needsConfirm && attempt === 0) {
        if (!(await askOtp())) throw new Error(CANCELLED)
        continue
      }
      throw new Error(d.error || tx('Server refused ({status})', { status: r.status }))
    }
  }

  // Do the action, then reload the data; on error show it, without losing what is being filled in.
  // Thao tác rồi tải lại dữ liệu; lỗi thì báo, không làm mất nội dung đang điền.
  async function post(path, body, done) {
    try {
      const d = await submit(path, body)
      if (done) done(d)
      await load()
      return d
    } catch (e) {
      if (e.message !== CANCELLED) toast(e.message, true)
    }
  }

  function section(title, subtitle) {
    const p = o('section', 'qt-section')
    const h = o('h2', '', title)
    if (subtitle) h.append(o('small', '', subtitle))
    p.append(h)
    return p
  }
  // Phone: each table row becomes a card, each cell carries its column name (CSS reads data-label).
  // Điện thoại: mỗi dòng của bảng thành một thẻ, mỗi ô ghi kèm tên cột (CSS đọc data-label).
  function addLabel(board) {
    const head = [...board.rows[0].cells].map(c => c.textContent)
    for (const r of [...board.rows].slice(1)) [...r.cells].forEach((c, i) => {
      if (head[i]) c.dataset.label = head[i]
    })
    return board
  }
  function pickRole(value) {
    const s = o('select')
    s.setAttribute('aria-label', tx('Role'))
    for (const [k, text] of Object.entries(ROLE_NAMES)) {
      const c = o('option', '', text)
      c.value = k
      s.append(c)
    }
    s.value = value
    return s
  }

  function newSecretSection() {
    const p = o('div', 'qt-secret')
    p.append(o('b', '', tx('Scan code for {name}', { name: newSecret.name })))
    try {
      const qr = window.qrcode(0, 'M')
      qr.addData(newSecret.uri)
      qr.make()
      const qrImage = o('img')
      qrImage.alt = tx('QR code to scan with Google Authenticator')
      qrImage.src = qr.createDataURL(5, 3)
      p.append(qrImage)
    } catch {
      p.append(o('small', 'qt-error', tx('Could not draw the QR code, type the key below.')))
    }
    p.append(o('small', '', tx('Open Google Authenticator > the + sign > Scan QR code. Or choose to enter a setup key, time-based key type:')))
    p.append(o('code', '', newSecret.key.replace(/(.{4})/g, '$1 ').trim()))
    p.append(o('small', '', tx('The key is shown only this once. Do not take a photo or send it by chat.')))
    p.append(button(tx('Scanned, hide'), () => {
      newSecret = null
      render()
    }, 'qt-button primary'))
    return p
  }

  function accountsSection() {
    const p = section(tx('Accounts'), tx('A role change takes effect at once, nobody is logged out'))
    if (newSecret) p.append(newSecretSection())
    const adminCount = snapshot.accounts.filter(t => t.role === 'admin').length
    if (adminCount < 2) p.append(o('div', 'qt-hint', tx('Keep at least two admins, so that if one loses their phone the other can still get in.')))
    const board = o('table', 'qt-table')
    const head = o('tr')
    // the Telegram column shows once someone has linked Telegram
    // cột Telegram hiện khi đã có người liên kết Telegram
    const withTelegram = snapshot.accounts.some(t => t.telegram)
    for (const c of [tx('Name'), tx('Role'), ...(withTelegram ? ['Telegram'] : []), tx('Last login'), '']) head.append(o('th', '', c))
    board.append(head)
    for (const t of snapshot.accounts) {
      const h = o('tr')
      const role = pickRole(t.role)
      role.addEventListener('change', () => post('/admin/accounts', { action: 'role', name: t.name, role: role.value }, () => toast(tx('Changed the role of {name}', { name: t.name }))).then(d => {
        if (!d) role.value = t.role
      }))
      const roleCell = o('td')
      roleCell.append(role)
      const actions = o('td', 'qt-action')
      actions.append(button(tx('Reissue key'), () => {
        if (confirm(tx('Reissue the key for {name}? The old code of this account stops working at once.', { name: t.name }))) post('/admin/accounts', { action: 'reissue', name: t.name }, d => (newSecret = { name: t.name, key: d.secret, uri: d.uri }))
      }))
      if (t.telegram) {
        actions.append(button(tx('Unlink Telegram'), () => {
          if (confirm(tx('Unlink Telegram from {name}? They log in with their name and code until they link again.', { name: t.name }))) post('/admin/accounts', { action: 'telegram-unlink', name: t.name }, () => toast(tx('Unlinked Telegram from {name}', { name: t.name })))
        }))
      }
      if (t.name !== viewerName) {
        actions.append(button(tx('Delete'), () => {
          if (confirm(tx('Delete the account {name}? They are logged out at once. Data is not deleted.\n\nRemind this person to delete the entry in Google Authenticator, because this page cannot do it for them.', { name: t.name }))) post('/admin/accounts', { action: 'delete', name: t.name }, () => toast(tx('Deleted {name}', { name: t.name })))
        }, 'qt-button critical'))
      }
      h.append(o('td', '', t.name + (t.name === viewerName ? ' ' + tx('(you)') : '')), roleCell, ...(withTelegram ? [o('td', '', t.telegram === 'linked' ? tx('linked') : t.telegram || '—')] : []),
        o('td', '', t.lastLoginAt ? dateTime(t.lastLoginAt) : '—'), actions)
      board.append(h)
    }
    p.append(addLabel(board))
    const row = o('div', 'qt-row')
    const name = o('input')
    name.placeholder = tx('Name, for example finance-team')
    name.maxLength = 30
    name.setAttribute('aria-label', tx('Name of the new account'))
    const newRole = pickRole('viewer')
    row.append(name, newRole, button(tx('Create account'), () => {
      const t = name.value.trim()
      if (!/^[A-Za-z0-9._-]{1,30}$/.test(t)) return toast(tx('The name may only contain letters without accents, digits, . _ -'), true)
      post('/admin/accounts', { action: 'create', name: t, role: newRole.value }, d => (newSecret = { name: t, key: d.secret, uri: d.uri }))
    }, 'qt-button primary'))
    p.append(row)
    return p
  }

  async function viewTv(count) {
    tvCode = count
    try {
      const d = await submit('/admin/tv-view', { code: count })
      tvRequest = { ...d, code: count }
      tvCode = ''
      render()
      const el = document.querySelector('.qt-tv-card')
      if (el) el.scrollIntoView({ block: 'center' })
    } catch (e) {
      if (e.message !== CANCELLED) toast(e.message, true)
      render()
    }
  }

  // Asking the board from Telegram: when the server's owner turned it on, say whether the bot process is doing its part.
  // It reports every 5 minutes, so a word older than 15 minutes means it has stopped.
  // Hỏi bảng qua Telegram: khi chủ máy chủ đã bật, cho biết tiến trình bot có đang làm phần việc của nó không.
  // Nó báo mỗi 5 phút, nên lời báo cũ hơn 15 phút nghĩa là nó đã dừng.
  function telegramBotLine() {
    const b = snapshot.telegramAsk
    if (!b || !b.on) return null
    const silent = !b.seenAt || Date.now() - b.seenAt > 15 * 60 * 1000
    if (b.state === 'ok' && !silent) return o('small', 'qt-bot', tx('Asking from Telegram is on: the bot @{bot} is reading messages. A person sends it /start and reads you the code.', { bot: b.bot }))
    const problem = silent ? (b.seenAt ? tx('Asking from Telegram is on, but the bot process has said nothing since {time}. Check that it runs on the server.', { time: dateTime(b.seenAt) }) : tx('Asking from Telegram is on, but the bot process has not been heard from. Check that it runs on the server.'))
      : b.state === 'unauthorized' ? tx('Asking from Telegram: Telegram refuses the bot\'s token. Check TELEGRAM_ASK_TOKEN on the server.')
      : b.state === 'conflict' ? tx('Asking from Telegram: another program reads the same bot. One bot can have one reader.')
      : b.state === 'unreachable' ? tx('Asking from Telegram: the server cannot reach Telegram.')
      : tx('Asking from Telegram is on, but the bot process has not been heard from. Check that it runs on the server.')
    return o('div', 'qt-hint', problem)
  }

  // Where a person gets the code for a key for their AI tool. The link is not secret: the safety is the admin approving the code here.
  // Only when the MCP gate is on, so it never points to a page that is not there.
  // Nơi một người lấy mã để xin khoá cho công cụ AI của mình. Link không bí mật: an toàn nằm ở bước quản trị duyệt mã tại đây.
  // Chỉ khi cổng MCP đang bật, để không bao giờ trỏ tới một trang không có.
  function mcpConnectLine() {
    if (!snapshot.mcpOn) return null
    const url = location.origin + '/mcp/connect'
    const box = o('div', 'qt-mcp')
    box.append(o('small', '', tx('To connect an AI tool (Claude Code, Cursor, Codex, Gemini CLI), the person opens this page, presses Get a code and reads the code to you:')))
    const line = o('div', 'qt-row')
    const link = o('a', 'qt-mcp-link', url)
    link.href = url
    link.target = '_blank'
    link.rel = 'noopener'
    // without HTTPS the browser gives no clipboard: select the link, so one key press copies it
    // không có HTTPS thì trình duyệt không cho dùng bộ nhớ tạm: bôi sẵn link, để bấm một phím là chép được
    const select = () => {
      const range = document.createRange()
      range.selectNodeContents(link)
      const s = window.getSelection()
      s.removeAllRanges()
      s.addRange(range)
      try { if (document.execCommand('copy')) return toast(tx('Link copied')) } catch (e) { /* the link stays selected */ }
      toast(tx('The link is selected: press Ctrl+C or Cmd+C to copy it'))
    }
    line.append(link, button(tx('Copy link'), () => {
      if (navigator.clipboard && window.isSecureContext) navigator.clipboard.writeText(url).then(() => toast(tx('Link copied')), select)
      else select()
    }))
    box.append(line)
    return box
  }

  // The Gemma server: the staff computers too weak to run Gemma ask it, and are told of it at their next send. Setting it needs the OTP again.
  // Máy chủ Gemma: máy nhân viên quá yếu để tự chạy Gemma sẽ hỏi nó, và được báo ở lần gửi kế tiếp. Đặt nó phải nhập lại OTP.
  let gemmaCheck = null
  // what the admin typed, kept while the page redraws (after Check, say) until it is saved
  // điều quản trị đã gõ, giữ lại khi trang vẽ lại (ví dụ sau khi Kiểm tra) cho tới khi được lưu
  let gemmaDraft = null
  // Tunnel (board/tunnel.py): the computers of admins and managers reach the board (and /admin, for admins) from any network. It is turned
  // on and off on the computer's own row in Paired devices and keys; the code of the last invite is kept here, to paste by hand if needed.
  // Tunnel (board/tunnel.py): máy của quản trị và quản lý vào bảng nhóm (và /admin, với quản trị) từ mọi mạng. Bật và tắt ngay trên dòng
  // của máy ở mục Thiết bị và khoá đã ghép; mã của lần mời gần nhất giữ ở đây, để dán tay khi cần.
  let tunnelCode = null

  function gemmaSection() {
    const g = snapshot.gemmaServer || {}
    const p = section(tx('Gemma server'), tx('Computers too weak to run Gemma themselves ask the Gemma at this address; a strong computer may send it long text with no sensitive data. Each person is asked before each send.'))
    p.append(o('div', 'qt-row', g.url
      ? tx('In use: {url} ({model}), set by {by} at {at}.', { url: g.url, model: g.model || 'gemma4:31b', by: g.setBy || '?', at: g.setAt ? dateTime(g.setAt) : '?' })
      : tx('Not set: a computer that cannot run Gemma itself has no Gemma.')))
    p.append(o('div', 'qt-hint', tx('The text people hand to Gemma goes to this address. Use only a server your team runs, behind the Caddy block in server/gemma.caddy. Each computer hears of a change at its next send and uses it from its next Claude session.')))
    const row = o('div', 'qt-row')
    const url = o('input')
    url.placeholder = 'https://aiworker.example.com/gemma'
    url.setAttribute('aria-label', tx('Address of the Gemma server'))
    url.maxLength = 200
    url.value = gemmaDraft ? gemmaDraft.url : g.url || ''
    const model = o('input')
    model.placeholder = 'gemma4:31b'
    model.setAttribute('aria-label', tx('Model on the server'))
    model.maxLength = 60
    model.value = gemmaDraft ? gemmaDraft.model : g.model || ''
    const keep = () => { gemmaDraft = { url: url.value, model: model.value } }
    url.addEventListener('input', keep)
    model.addEventListener('input', keep)
    row.append(url, model, button(tx('Check'), () => {
      if (!url.value.trim()) return toast(tx('Type the address first'), true)
      post('/admin/gemma-check', { url: url.value.trim(), model: model.value.trim() }, d => { gemmaCheck = { url: url.value.trim(), ...d.check } })
    }, 'qt-button'), button(tx('Save'), () => {
      const to = url.value.trim()
      const question = to
        ? tx('Tell every staff computer to use Gemma at {url}? The text people hand to Gemma will go there.', { url: to })
        : tx('Turn the Gemma server off? Computers that cannot run Gemma themselves will have none.')
      if (confirm(question)) post('/admin/gemma-server', { url: to, model: model.value.trim() }, () => {
        gemmaDraft = null
        toast(to ? tx('Gemma server saved') : tx('Gemma server turned off'))
      })
    }, 'qt-button primary'))
    p.append(row)
    // the last check, kept until the page is reloaded
    // lần kiểm gần nhất, giữ tới khi tải lại trang
    if (gemmaCheck) {
      const c = gemmaCheck
      // each line with its own colour: a warning only where something needs doing
      // mỗi dòng một màu riêng: chỉ cảnh báo ở chỗ cần làm gì đó
      const lines = [
        // this dashboard's own address: the server often cannot call itself, so say so and give the check to run from another computer
        // địa chỉ của chính bảng nhóm: máy chủ thường không tự gọi được chính nó, nên nói rõ và đưa lệnh kiểm để chạy từ máy khác
        !c.reachable && c.ownHost ? [tx('This server could not reach its own address ({error}); many servers cannot, and that is not a fault of Gemma. Check from another computer instead: {command} must print 401.', { error: c.error || '?', command: 'curl -s -o /dev/null -w "%{http_code}" ' + c.url + '/api/tags' }), false]
        : !c.reachable ? [tx('{url} did not answer: {error}', { url: c.url, error: c.error || '?' }), true]
        : c.guarded ? [tx('{url} answered in {ms} ms and refused a request with no key: the gate is on.', { url: c.url, ms: c.ms }), false]
        : c.open ? [tx('{url} answered with no key: anyone could use this Gemma. Put the Caddy block in front of it before saving.', { url: c.url }), true]
        : [tx('{url} answered with code {code}: check the Caddy block and the address.', { url: c.url, code: c.status }), true],
        !c.localOllama ? [tx('Ollama is not running on this server (fine if Gemma runs on another machine).'), false]
        : c.hasModel ? [tx('Ollama on this server has the model.'), false]
        : [tx('Ollama on this server does not have the model; it has: {list}', { list: (c.localModels || []).join(', ') || '-' }), true],
      ]
      for (const [line, warn] of lines) p.append(o('div', warn ? 'qt-hint' : 'qt-row', line))
    }
    return p
  }

  // Plugin updates: the lowest version the admin asks for, whether a signed new version goes in by itself, and when a silent computer
  // leaves the board. Each computer hears of it at its next send. Saving needs the OTP again.
  // Cập nhật plugin: bản thấp nhất quản trị yêu cầu, bản mới có chữ ký có tự cài không, và khi nào máy im lặng rời bảng. Mỗi máy nghe
  // được ở lần gửi kế tiếp. Lưu phải nhập lại OTP.
  let policyDraft = null
  function updatesSection() {
    const g = snapshot.pluginPolicy || { minVersion: '', autoUpdate: false, hideAfterDays: 7 }
    const v = policyDraft || g
    const p = section(tx('Plugin updates'), tx('Each computer hears of a change at its next send. Computers below the lowest version still send their numbers.'))
    if (g.setAt) p.append(o('div', 'qt-row', tx('Set by {by} at {at}.', { by: g.setBy || '?', at: dateTime(g.setAt) })))
    const minRow = o('label', 'qt-row')
    const min = o('input')
    min.placeholder = '0.63.1'
    min.maxLength = 20
    min.value = v.minVersion || ''
    min.setAttribute('aria-label', tx('Lowest version'))
    minRow.append(o('span', '', tx('Lowest version')), min)
    p.append(minRow, o('div', 'qt-hint', tx('Leave it empty to ask for none. A computer below it gets a band above the prompt with only an Update button, until it updates.')))
    const autoRow = o('label', 'qt-row')
    const auto = o('input')
    auto.type = 'checkbox'
    auto.checked = !!v.autoUpdate
    autoRow.append(auto, o('span', '', tx('Install updates automatically')))
    p.append(autoRow, o('div', 'qt-hint', tx('A signed version goes in by itself a day after it was released, never while Claude is working. The app is not closed: the person sees a Reopen button and presses it when they are ready.')))
    const daysRow = o('label', 'qt-row')
    const days = o('input')
    days.type = 'number'
    days.min = '0'
    days.max = '29'
    days.value = String(v.hideAfterDays ?? 7)
    days.setAttribute('aria-label', tx('Hide silent computers after (days)'))
    daysRow.append(o('span', '', tx('Hide silent computers after (days)')), days)
    p.append(daysRow, o('div', 'qt-hint', tx('A computer that sent nothing for this many days leaves the board until it sends again; 0 keeps it. After 30 days it is deleted by itself.')))
    const keep = () => { policyDraft = { minVersion: min.value, autoUpdate: auto.checked, hideAfterDays: days.value } }
    for (const x of [min, auto, days]) x.addEventListener('input', keep)
    auto.addEventListener('change', keep)
    const row = o('div', 'qt-row')
    row.append(button(tx('Save'), () => {
      const body = { minVersion: min.value.trim(), autoUpdate: auto.checked, hideAfterDays: Number(days.value) }
      post('/admin/plugin-policy', body, () => {
        policyDraft = null
        toast(tx('Saved'))
      })
    }, 'qt-button primary'))
    p.append(row)
    return p
  }

  // Computers that sent nothing for more than a day: the longest silent first. Deleting one takes it off the board now, with its numbers.
  // Máy không gửi gì quá một ngày: máy im lâu nhất trước. Xoá một máy là đưa nó khỏi bảng ngay, cùng số liệu của nó.
  function silentSection() {
    const s = snapshot.silentComputers || { total: 0, computers: [] }
    const p = section(tx('Silent computers'), tx('Computers that sent nothing for more than a day. If a deleted computer sends again, it comes back as a new one.'))
    if (!s.computers.length) {
      p.append(o('div', 'qt-row', tx('No silent computers.')))
      return p
    }
    const board = o('table', 'qt-table small')
    const head = o('tr')
    for (const c of [tx('Person'), tx('Computer'), tx('Last sent'), tx('Plugin'), tx('State'), '']) head.append(o('th', '', c))
    board.append(head)
    for (const x of s.computers) {
      const who = x.name || x.account || '—'
      const act = o('td', 'qt-action')
      act.append(button(tx('Delete'), () => {
        if (confirm(tx('Delete {device} of {name} from the board, with its numbers? This cannot be undone. If it sends again, it comes back as a new computer.', { device: x.device, name: who }))) {
          post('/admin/device-delete', { device: x.device }, () => toast(tx('Deleted {device}', { device: x.device })))
        }
      }))
      const state = (x.hidden ? tx('Hidden from the board') : tx('On the board')) + ' · ' + tx('deleted by itself on {date}', { date: dateTime(x.deleteAt) })
      const h = o('tr')
      h.append(o('td', '', who), o('td', '', x.device), o('td', '', dateTime(x.lastSeenAt)), o('td', '', x.pluginVersion ? 'v' + x.pluginVersion : '—'), o('td', '', state), act)
      board.append(h)
    }
    p.append(addLabel(board))
    if (s.total > s.computers.length) p.append(o('small', '', tx('Showing {shown} of {total}.', { shown: s.computers.length, total: s.total })))
    return p
  }

  // Computers with a key of their own: each sends its numbers with it after its first send. Revoking one stops it at once.
  // Máy có khoá riêng: mỗi máy gửi số liệu bằng khoá đó từ sau lần gửi đầu. Thu hồi một máy làm nó dừng ngay.
  function computersSection() {
    const k = snapshot.computerKeys || { computers: [], total: 0, active: 0, revoked: 0, sharedKeyMode: 'allow' }
    const p = section(tx('Computers and their keys'), tx('Each computer gets a key of its own at its first send and sends only with it from then on. Revoke a lost or stolen computer, or one whose owner left: it stops at once.'))
    const modes = {
      allow: tx('The key in the install package still enrols any new computer.'),
      'known-only': tx('The key in the install package no longer adds new computers.'),
      off: tx('The key in the install package no longer sends at all.'),
    }
    p.append(o('div', 'qt-row', tx('{active} with a key, {revoked} revoked.', { active: k.active, revoked: k.revoked }) + ' ' + (modes[k.sharedKeyMode] || '')))
    // sending from outside the office: the server needs the office networks (OFFICE_NETS) to tell who is outside
    // gửi từ ngoài văn phòng: máy chủ cần các mạng văn phòng (OFFICE_NETS) để biết ai ở ngoài
    // with Tunnel and the Viewer (tunnelMode) where a computer sends from no longer matters here: no office-network lines, no "any network"
    // có Tunnel và Viewer (tunnelMode) thì máy gửi từ đâu không còn quan trọng ở đây: không có dòng mạng văn phòng, không có "mọi mạng"
    const tunnelOnly = tunnelMode()
    if (!tunnelOnly && !k.officeNets) p.append(o('div', 'qt-hint', tx('The server does not know the office networks (OFFICE_NETS is empty), so only Caddy tells the office from outside. Set OFFICE_NETS before letting a computer send from any network.')))
    else if (!tunnelOnly && k.viewerAway && k.viewerTunnel) p.append(o('div', 'qt-row', tx('You are connected through Tunnel, so you count as outside the office. This is expected: computers in the office are not affected.')))
    else if (!tunnelOnly && k.viewerAway) p.append(o('div', 'qt-hint', tx('Your address is counted as outside the office. If you are in the office, OFFICE_NETS and the list in Caddy differ: computers in the office would be refused.')))
    // staff places in Tunnel (each from its own installer): the server ties one to a computer at its first send through it (tunnel.link_device),
    // so it shows on that computer's row; a place no computer sent through yet gets a row of its own
    // chỗ nhân viên trong Tunnel (mỗi chỗ từ một bộ cài riêng): máy chủ gắn chỗ với máy ở lần gửi đầu qua nó (tunnel.link_device), nên
    // nó hiện trên dòng của máy đó; chỗ chưa có máy nào gửi qua thì thành một dòng riêng
    const places = ((snapshot.tunnel && snapshot.tunnel.devices) || []).filter(d => d.staff)
    const placeOf = device => places.find(d => d.device && d.device === device)
    const known = new Set(k.computers.map(x => x.device))
    const waiting = places.filter(d => !d.device || !known.has(d.device))
    const linked = places.some(d => d.device && known.has(d.device))
    // AI Worker Viewer's open door (board/viewopen.py): the longest time a staff member may let admins in without a click, from the
    // tray; off by default. Only with staff places in Tunnel, since only their Tunnel can open one.
    // cửa mở của AI Worker Viewer (board/viewopen.py): thời gian dài nhất nhân viên được cho quản trị vào không cần bấm, từ khay; mặc
    // định tắt. Chỉ khi có chỗ nhân viên trong Tunnel, vì chỉ Tunnel của họ mở được cửa.
    const doors = snapshot.viewerOpen || { hours: 0, windows: {} }
    if (places.length) {
      const row = o('label', 'qt-row')
      const pick = o('select')
      for (const n of [0, 1, 4, 8, 12]) {
        const choice = o('option', '', n === 0 ? tx('Off') : n === 1 ? tx('up to 1 hour') : tx('up to {n} hours', { n }))
        choice.value = String(n)
        choice.selected = n === doors.hours
        pick.append(choice)
      }
      pick.setAttribute('aria-label', tx('Staff may let admins in without asking'))
      pick.addEventListener('change', () => post('/admin/viewer-open-limit', { hours: Number(pick.value) }).then(r => {
        if (!r) pick.value = String(doors.hours)
      }))
      row.append(o('span', '', tx('Staff may let admins in without asking') + ':'), pick)
      p.append(row, o('small', 'qt-muted', tx('The person turns it on from the tray, for 1, 4 or 8 hours or until the end of the day, never longer than this. Control then needs no click on their side. A session already in goes on when the time is up. Every admin gets a Telegram message each time.')))
    }
    // Tunnel's own updates (packaging/tunnel/tunnelupdate.go, board/tunnel.py may_take_update): an update signed on the server goes first
    // to the computers ticked "Try first" in the Tunnel column, and to every staff computer only once an admin opens it here
    // bản cập nhật của chính Tunnel (packaging/tunnel/tunnelupdate.go, board/tunnel.py may_take_update): bản được ký trên máy chủ tới
    // trước các máy được tích "Thử trước" ở cột Tunnel, và tới mọi máy nhân viên chỉ khi quản trị mở nó ở đây
    const offers = Object.values((snapshot.tunnel && snapshot.tunnel.updates) || {})
    const release = (snapshot.tunnel && snapshot.tunnel.release) || 0
    if (places.length && offers.length) {
      const versions = [...new Set(offers.map(u => u.version))].join(', ')
      const newest = Math.max(...offers.map(u => u.serial))
      const row = o('div', 'qt-row')
      if (newest > release) {
        const pilots = places.filter(d => d.pilot)
        row.append(o('span', '', pilots.length
          ? tx('Tunnel update {v} goes only to the computers ticked "Try first": {names}.', { v: versions, names: pilots.map(d => d.name).join(', ') })
          : tx('Tunnel update {v} is waiting: tick "Try first" on a computer in the Tunnel column, or open it to all.', { v: versions })))
        row.append(button(tx('Open to all computers'), () => {
          if (confirm(tx('Send Tunnel {v} to every staff computer? Each one takes it at its next check, within 7 hours, when nobody is controlling it. One whose new Tunnel cannot reach the board goes back to its old one by itself.', { v: versions }))) {
            post('/admin/tunnel-update-release', { serial: newest }, () => toast(tx('Tunnel {v} opened to all computers', { v: versions })))
          }
        }))
      } else {
        row.append(o('span', '', tx('Tunnel update {v} is open to all computers.', { v: versions })))
      }
      p.append(row, o('small', 'qt-muted', tx('Tick "Try first" on one or two computers, wait until their Tunnel column says the new version runs, then open it to all. A computer whose new Tunnel does not reach the board within 10 minutes goes back to the old one by itself.')))
    }
    if (!k.computers.length && !waiting.length) return p
    const board = o('table', 'qt-table small')
    const head = o('tr')
    for (const c of [tx('Person'), tx('Computer'), tx('Key issued'), tx('State'), ...(linked ? [tx('Address'), tx('Made by'), tx('Last connected'), tx('Viewer'), tx('Tunnel')] : []), ...(tunnelOnly ? [] : [tx('Sends from')]), '']) head.append(o('th', '', c))
    board.append(head)
    const states = { active: tx('Sending with its key'), expired: tx('Key too old, enrols again at its next send'), revoked: tx('Revoked') }
    // what the computer's Tunnel last said about AI Worker Viewer updates (packaging/tunnel/viewerupdate.go, board/tunnel.py viewer_report)
    // điều Tunnel của máy báo gần nhất về bản cập nhật AI Worker Viewer (packaging/tunnel/viewerupdate.go, board/tunnel.py viewer_report)
    const viewerText = v => {
      if (!v) return '—'
      const notes = { waiting: tx('update {v} waits for the remote session to end', { v: v.offered }), failed: tx('update {v} failed', { v: v.offered }),
        refused: tx('update refused: bad signature'), error: tx('could not check'), 'no-viewer': tx('not installed') }
      const note = notes[v.result]
      return [v.version || (note ? '' : tx('as installed')), note, dateTime(v.at)].filter(Boolean).join('\n')
    }
    // what the computer's Tunnel last said about its own updates (board/tunnel.py tunnel_report), and the box to try them first
    // điều Tunnel của máy báo gần nhất về bản cập nhật của chính nó (board/tunnel.py tunnel_report), và ô để thử trước
    const tunnelBad = v => v && ['failed', 'rolled-back', 'refused'].includes(v.result)
    const tunnelText = v => {
      if (!v) return '—'
      const notes = { waiting: tx('update {v} waits until nobody controls the computer and its door is closed', { v: v.offered }),
        installing: tx('installing {v}', { v: v.offered }), confirming: tx('checking that {v} reaches the board', { v: v.version }),
        failed: tx('update {v} failed', { v: v.offered }), 'rolled-back': tx('{v} did not reach the board: back to the old one', { v: v.offered }),
        refused: tx('update refused: bad signature'), error: tx('could not check') }
      return [v.version, notes[v.result], tunnelBad(v) ? v.detail : '', dateTime(v.at)].filter(Boolean).join('\n')
    }
    const tunnelCell = place => {
      const cell = o('td', tunnelBad(place.tunnelUpdate) ? 'qt-words qt-lines qt-bad' : 'qt-words qt-lines', tunnelText(place.tunnelUpdate))
      const pick = o('label', 'qt-try')
      const box = o('input')
      box.type = 'checkbox'
      box.checked = !!place.pilot
      box.addEventListener('change', () => post('/admin/tunnel-update-pilot', { id: place.id, on: box.checked }).then(r => {
        if (!r) box.checked = !box.checked
      }))
      pick.append(box, ' ' + tx('Try first'))
      cell.append(pick)
      return cell
    }
    for (const x of k.computers) {
      const h = o('tr', x.state === 'revoked' ? 'qt-bad-row' : '')
      const who = x.name || x.account || '—'
      const act = o('td', 'qt-action')
      const own = placeOf(x.device)
      // the computer sends as another person (another Claude email, or another name) and is refused: say who, and let an admin accept them
      // máy đang gửi dưới người khác (email Claude khác, hoặc tên khác) và bị từ chối: ghi rõ là ai, và cho quản trị chấp nhận
      const person = o('td', '', x.asks ? '' : who)
      if (x.asks) {
        const mail = x.asks.account !== String(x.account || '').toLowerCase()
        const next = mail ? x.asks.account : x.asks.name
        const before = (mail ? x.account : x.name) || '—'
        // one box for both lines: on a phone the cell is a label and a value side by side
        // một khối cho cả hai dòng: trên điện thoại ô là nhãn và giá trị nằm cạnh nhau
        const lines = o('div', '', who)
        lines.append(o('div', 'qt-bad', mail ? tx('Now signed in as {next}: not taken because it is linked to {before}', { next, before }) : tx('Now sends as {next}: not taken because it is linked to {before}', { next, before })))
        person.append(lines)
        act.append(button(mail ? tx('Change email') : tx('Change name'), () => {
          if (confirm(tx('Link {device} to {next} instead of {before}? Accept only if you know why it changed. Its last 7 days on the board move to {next}; older days stay under {before}. It sends again within about 10 minutes.', { device: x.device, next, before }))) post('/admin/device-relink', { device: x.device, account: x.asks.account, name: x.asks.name }, () => toast(tx('{device} is now linked to {next}', { device: x.device, next })))
        }))
      }
      // the door may be open on a place of the same person no computer has sent through yet (installed again, usage not sent since)
      // cửa có thể mở ở một chỗ của cùng người mà chưa máy nào gửi qua (vừa cài lại, chưa gửi số liệu từ đó)
      const door = own && doors.windows[own.address] ? own : places.find(d => !d.device && d.name === who && doors.windows[d.address])
      const openUntil = door && doors.windows[door.address]
      // the computer sent the ID of its AI Worker Viewer: a plain link that opens the Viewer on this computer at it. While the person
      // lets admins in without asking, the password is asked from the board at the click (logged, told on Telegram) and put in the link
      // máy đã gửi mã AI Worker Viewer của nó: một đường link thường mở Viewer trên máy này tới máy đó. Khi người đó cho quản trị vào
      // không cần hỏi, mật khẩu được xin từ bảng lúc bấm (có ghi lại, báo Telegram) rồi đưa vào link
      if (x.remoteId) {
        const control = o('a', 'qt-button', openUntil ? tx('Control without asking') : tx('Control'))
        control.href = 'aiworkerviewer://connection/new/' + encodeURIComponent(x.remoteId)
        control.title = tx('Open AI Worker Viewer to this computer')
        if (openUntil) {
          control.addEventListener('click', e => {
            e.preventDefault()
            post('/admin/viewer-open-control', { address: door.address }, d => { location.href = control.href + '?password=' + encodeURIComponent(d.password) })
          })
        }
        act.append(control)
      }
      if (openUntil) {
        act.append(button(tx('Close door'), () => {
          if (confirm(tx('Stop letting admins in without asking on {name}? A session let in that way ends within a minute.', { name: who }))) post('/admin/viewer-open-close', { address: door.address }, () => toast(tx('Closed for {name}', { name: who })))
        }))
      }
      // its place in Tunnel can be turned off alone: the computer keeps sending from the office
      // chỗ Tunnel của máy tắt riêng được: máy vẫn gửi được từ văn phòng
      if (own) {
        act.append(button(tx('Turn Tunnel off'), () => {
          if (confirm(tx('Turn Tunnel off for {name}? Within a minute it can no longer reach the board from outside the office; in the office it works as before.', { name: who }))) post('/admin/tunnel-revoke', { id: own.id }, () => toast(tx('Tunnel turned off for {name}', { name: who })))
        }))
      }
      if (x.state === 'revoked') {
        act.append(button(tx('Let back'), () => {
          if (confirm(tx('Let {device} of {name} send again? It enrols with the key in the install package at its next send.', { device: x.device, name: who }))) post('/admin/device-forget', { device: x.device }, () => toast(tx('{device} may send again', { device: x.device })))
        }))
      } else {
        act.append(button(tx('Block sending'), () => {
          if (confirm(tx('Revoke {device} of {name}? It stops sending at once, and the key in the install package cannot bring it back until you let it back.', { device: x.device, name: who }) +
            (placeOf(x.device) ? ' ' + tx('Its Tunnel is turned off too.') : ''))) post('/admin/device-revoke', { device: x.device }, () => toast(tx('Revoked {device}', { device: x.device })))
        }))
      }
      // only a computer sending with its own key can be let send from any network; taking it back is always possible
      // chỉ máy đang gửi bằng khoá riêng mới được cho gửi từ mọi mạng; thôi cho thì lúc nào cũng được
      if (!tunnelOnly && x.roamingSince) {
        act.append(button(tx('Office only'), () => {
          if (confirm(tx('Keep {device} of {name} to the office network? From outside the office it stops sending and updating at once.', { device: x.device, name: who }))) post('/admin/device-roam', { device: x.device, roaming: false }, () => toast(tx('{device} sends from the office only', { device: x.device })))
        }))
      } else if (!tunnelOnly && x.state === 'active') {
        act.append(button(tx('Any network'), () => {
          if (confirm(tx('Let {device} of {name} send numbers and fetch updates from any network (home, 4G)? Its own key is still checked. The board will show the addresses it sends from.', { device: x.device, name: who }))) post('/admin/device-roam', { device: x.device, roaming: true }, () => toast(tx('{device} may send from any network', { device: x.device })))
        }))
      }
      const from = x.roamingSince ? tx('Any network') + ' · ' + dateTime(x.roamingSince) : tx('Office only')
      const place = placeOf(x.device)
      h.append(person, o('td', '', x.device), o('td', 'qt-words', x.issuedAt ? dateTime(x.issuedAt) : '—'), o('td', 'qt-words', x.state === 'revoked' && x.revokedAt ? states.revoked + ' · ' + dateTime(x.revokedAt) : states[x.state] || x.state),
        ...(linked ? [o('td', 'qt-keep', place ? place.address : '—'), o('td', '', place ? place.by || '—' : '—'),
          o('td', 'qt-words', !place ? '—' : place.lastHandshake ? dateTime(place.lastHandshake) : tx('Not yet')),
          o('td', place && place.viewer && ['failed', 'refused'].includes(place.viewer.result) ? 'qt-words qt-lines qt-bad' : 'qt-words qt-lines', place ? viewerText(place.viewer) +
            (doors.windows[place.address] ? '\n' + tx('lets admins in until {time}', { time: dateTime(doors.windows[place.address]) }) : '') : '—'),
          place ? tunnelCell(place) : o('td', '', '—')] : []), ...(tunnelOnly ? [] : [o('td', 'qt-words', from)]), act)
      board.append(h)
    }
    if (k.computers.length) p.append(addLabel(board))
    if (k.total > k.computers.length) p.append(o('small', '', tx('Showing {shown} of {total}.', { shown: k.computers.length, total: k.total })))
    // installers with Tunnel no computer has sent through yet: not a computer, so a line under the table, with only a way to cancel it
    // bộ cài kèm Tunnel chưa máy nào gửi qua: chưa phải máy, nên chỉ là một dòng dưới bảng, với đường huỷ nó
    // with two or more, a box on each line and one button cancel the ticked ones together
    // từ hai bộ cài trở lên, mỗi dòng có ô tích và một nút huỷ các bộ cài đã tích cùng lúc
    // a place whose computer already connected through Tunnel but sent no usage yet is in use: it says so, and is never ticked with
    // the unused ones, since cancelling it cuts that computer off
    // chỗ mà máy đã nối qua Tunnel nhưng chưa gửi số liệu là đang dùng: ghi rõ như vậy, và không bao giờ được tích cùng các chỗ chưa dùng,
    // vì huỷ nó là cắt máy đó khỏi Tunnel
    const ticks = []
    const many = waiting.filter(d => !d.lastHandshake).length > 1
    const cancelTicked = button('', async () => {
      const chosen = ticks.filter(t => t.box.checked).map(t => t.place)
      if (!chosen.length || !confirm(tx('Cancel {n} installers? They can no longer join Tunnel.', { n: chosen.length }))) return
      cancelTicked.disabled = true
      let done = 0
      try {
        for (const d of chosen) {
          await submit('/admin/tunnel-revoke', { id: d.id })
          done++
        }
      } catch (e) {
        if (e.message !== CANCELLED) toast(e.message, true)
      }
      if (done) toast(tx('{n} installers cancelled', { n: done }))
      await load()
    })
    const refresh = () => {
      const n = ticks.filter(t => t.box.checked).length
      cancelTicked.textContent = tx('Cancel ticked installers ({n})', { n })
      cancelTicked.disabled = n === 0
      if (all) {
        all.checked = n === ticks.length
        all.indeterminate = n > 0 && n < ticks.length
      }
    }
    let all = null
    if (many) {
      const head = o('div', 'qt-row')
      const pickAll = o('label', 'qt-check')
      all = o('input')
      all.type = 'checkbox'
      all.addEventListener('change', () => {
        for (const t of ticks) t.box.checked = all.checked
        refresh()
      })
      pickAll.append(all, o('span', '', tx('Tick all unused installers')))
      head.append(pickAll, cancelTicked)
      p.append(head)
    }
    for (const d of waiting) {
      const line = o('div', 'qt-row')
      const joined = !!d.lastHandshake
      const text = o('span', 'qt-muted', joined
        ? tx('Installer for {name} ({address}, made by {by}): connected at {time}, no usage sent yet.', { name: d.name, address: d.address, by: d.by || '—', time: dateTime(d.lastHandshake) })
        : tx('Installer for {name} ({address}, made by {by}) not used yet.', { name: d.name, address: d.address, by: d.by || '—' }))
      if (many && !joined) {
        const box = o('input')
        box.type = 'checkbox'
        box.setAttribute('aria-label', tx('Tick the installer for {name}', { name: d.name }))
        box.addEventListener('change', refresh)
        ticks.push({ box, place: d })
        const pick = o('label', 'qt-try')
        pick.append(box, text)
        line.append(pick)
      } else {
        line.append(text)
      }
      line.append(button(tx('Cancel installer'), () => {
        if (confirm(joined ? tx('A computer is connected through the installer for {name}. Cancel it? That computer is cut off from Tunnel at once.', { name: d.name })
          : tx('Cancel the installer for {name}? It can no longer join Tunnel.', { name: d.name }))) post('/admin/tunnel-revoke', { id: d.id }, () => toast(tx('Installer for {name} cancelled', { name: d.name })))
      }))
      p.append(line)
    }
    if (many) refresh()
    return p
  }

  // AI projects and applications: an admin makes the key a project sends its measurements with, and may paste prices of their own.
  // Dự án hay ứng dụng AI: quản trị tạo khoá mà dự án dùng để gửi số đo, và có thể dán giá riêng.
  let newProjectKey = null
  function projectsSection() {
    const p = section(tx('AI projects and applications'), tx('A project your team built measures each turn with the ai-cost-report meter and sends the counts here. Never a question, an answer or a user. Keys are listed and revoked in Paired devices and keys above.'))
    if (newProjectKey) {
      const box = o('div', 'qt-secret')
      box.append(o('b', '', tx('Key for {name}', { name: newProjectKey.name })))
      box.append(o('small', '', tx('Put these two lines in the environment of the project\'s own server, never in a web page or a phone app:')))
      box.append(o('code', '', 'AI_METER_URL=' + location.origin + '/projects/ingest'))
      box.append(o('code', '', 'AI_METER_KEY=' + newProjectKey.token))
      box.append(o('small', '', tx('The key is shown only this once. Do not take a photo or send it by chat. A project on a cloud server also needs its IP let through to /projects/ingest by the proxy.')))
      box.append(button(tx('Copied, hide'), () => {
        newProjectKey = null
        render()
      }, 'qt-button primary'))
      p.append(box)
    }
    const row = o('div', 'qt-row')
    const name = o('input')
    name.placeholder = tx('Project or application name')
    name.setAttribute('aria-label', tx('Project or application name'))
    name.maxLength = 40
    row.append(name, button(tx('Make a key'), () => {
      const n = name.value.trim()
      if (!n) return toast(tx('Give the project a name'), true)
      post('/admin/project-key', { name: n }, d => { newProjectKey = { name: n, token: d.token } })
    }, 'qt-button primary'))
    p.append(row)
    const link = o('a', '', tx('See what the projects measured'))
    link.href = '/projects'
    p.append(o('p', '', '').appendChild(link).parentNode)
    // numbers kept after a key was revoked, for example from a trial: an admin may delete them, with the OTP code
    // số liệu còn giữ sau khi khoá bị thu hồi, ví dụ của một lần chạy thử: quản trị được xoá, với mã OTP
    const gone = snapshot.projectsRevoked || []
    if (gone.length) {
      p.append(o('small', '', tx('Key revoked, numbers kept. Delete them when they were only a trial; this cannot be undone.')))
      gone.forEach(g => {
        const r = o('div', 'qt-row')
        r.append(o('span', '', g.name), button(tx('Delete its numbers'), () => {
          if (confirm(tx('Delete every number {name} sent? Its report is gone for good, and this cannot be undone.', { name: g.name }))) post('/admin/project-delete', { id: g.id }, () => toast(tx('Deleted the numbers of {name}', { name: g.name })))
        }, 'qt-button critical'))
        p.append(r)
      })
    }
    const prices = o('details')
    prices.append(o('summary', '', tx('Prices of your own ({n} models)', { n: ((snapshot.projectPrices || {}).models || []).length })))
    prices.append(o('small', '', tx('For a provider the price file does not have, a negotiated price, or a model on your own machine. The shape of skills/ai-cost-report/my-prices.example.json; prices in millionths of a dollar per million tokens. Empty removes them.')))
    const area = o('textarea')
    area.rows = 8
    area.spellcheck = false
    area.setAttribute('aria-label', tx('Prices of your own'))
    area.value = snapshot.projectPrices && Object.keys(snapshot.projectPrices).length ? JSON.stringify(snapshot.projectPrices, null, 1) : ''
    prices.append(area, button(tx('Save prices'), () => {
      let doc = null
      if (area.value.trim()) {
        try { doc = JSON.parse(area.value) } catch (e) { return toast(tx('Not JSON'), true) }
      }
      post('/admin/project-prices', { prices: doc }, () => toast(tx('Prices saved')))
    }, 'qt-button'))
    p.append(prices)
    return p
  }

  // "Let IT see my screen" (server/board/share.py): the admin types the code the person reads out, waits for them to say yes, then
  // sees their screen. View only; the viewer lives outside #qt, so the redraw every 30 seconds never touches the picture
  // "Cho IT xem màn hình" (server/board/share.py): quản trị nhập mã người dùng đọc, chờ họ đồng ý, rồi xem màn hình của họ.
  // Chỉ xem; khung xem nằm ngoài #qt, nên lần vẽ lại mỗi 30 giây không bao giờ đụng tới hình
  let viewing = null, shareLink = null
  function shareSection() {
    const p = section(tx('View a screen'), tx('You can only watch. The person chooses what to share and can stop at any time.'))
    // the switch: off, every share path is 404 and a link already sent stops working; SHARE_SCREEN=0 on the server locks it off
    // công tắc: tắt thì mọi đường chia sẻ là 404 và đường dẫn đã gửi thôi dùng được; SHARE_SCREEN=0 trên máy chủ khoá nó ở trạng thái tắt
    const sw = snapshot.shareScreen || { on: false, locked: false }
    const onRow = o('label', 'qt-bot-switch')
    const on = o('input')
    on.type = 'checkbox'
    on.checked = sw.on
    on.disabled = sw.locked
    on.addEventListener('change', () => post('/admin/share-screen', { on: on.checked }, () => toast(on.checked ? tx('Screen sharing is on') : tx('Screen sharing is off'))).then(r => {
      if (!r) on.checked = !on.checked
    }))
    const words = o('span')
    words.append(o('span', '', tx('Allow screen sharing')), ' ',
      o('small', 'qt-muted', sw.locked ? tx('Locked on the server (SHARE_SCREEN=0).') : tx('Every admin gets a Telegram message when this is turned on or off.')))
    onRow.append(on, words)
    p.append(onRow)
    if (!sw.on) return p
    p.append(o('p', 'qt-hint', tx('Ask the person to type /ai-worker:share-screen in Claude, then read you the 4-digit code. If that does not work, send them a link.')))
    const form = o('form', 'qt-row')
    const code = o('input')
    code.inputMode = 'numeric'
    code.autocomplete = 'off'
    code.maxLength = 4
    code.placeholder = tx('4-digit code')
    code.setAttribute('aria-label', tx('Code the person reads to you'))
    const go = o('button', 'qt-button', tx('View'))
    go.type = 'submit'
    form.append(code, go)
    form.addEventListener('submit', async e => {
      e.preventDefault()
      if (viewing) return toast(tx('Stop viewing the other screen first.'), true)
      go.disabled = true
      try {
        openViewer(await submit('/admin/share-claim', { code: code.value.trim() }))
        code.value = ''
      } catch (err) {
        if (err.message !== CANCELLED) toast(err.message, true)
      } finally {
        go.disabled = false
      }
    })
    const out = o('div', 'qt-row')
    // the link made last stays on show through the redraw every 30 seconds, until it runs out
    // đường dẫn vừa tạo vẫn hiện qua lần vẽ lại mỗi 30 giây, cho tới khi hết hạn
    const showLink = () => {
      if (!shareLink || Date.now() - shareLink.at > 10 * 60 * 1000) return out.replaceChildren()
      const link = o('input')
      link.readOnly = true
      link.value = shareLink.url
      link.setAttribute('aria-label', tx('Link to send'))
      const copy = button(tx('Copy'), () => navigator.clipboard.writeText(link.value).then(() => toast(tx('Copied'))).catch(() => link.select()))
      out.replaceChildren(link, copy, o('small', '', tx('Works once, for 10 minutes. Send it only to the person you are on the phone with.')))
    }
    const make = button(tx('Make a link for someone'), async () => {
      make.disabled = true
      try {
        const d = await submit('/admin/share-ticket', {})
        shareLink = { url: location.origin + d.path, at: Date.now() }
        showLink()
      } catch (err) {
        if (err.message !== CANCELLED) toast(err.message, true)
      } finally {
        make.disabled = false
      }
    })
    showLink()
    const row = o('div', 'qt-row')
    row.append(make)
    p.append(form, row, out)
    return p
  }
  const whoOf = v => v.name || v.account || v.device || tx('this computer')
  function iceDone(pc) {
    return new Promise(done => {
      if (pc.iceGatheringState === 'complete') return done()
      const t = setTimeout(done, 4000)
      pc.addEventListener('icegatheringstatechange', () => {
        if (pc.iceGatheringState === 'complete') {
          clearTimeout(t)
          done()
        }
      })
    })
  }
  function openViewer(v) {
    const box = o('div', 'qt-share-view')
    box.setAttribute('role', 'dialog')
    box.setAttribute('aria-label', tx('Screen of {name}', { name: whoOf(v) }))
    const head = o('div', 'qt-row')
    const title = o('span')
    title.append(o('b', '', tx('Screen of {name}', { name: whoOf(v) })), o('small', '', [v.account, v.device, v.ip].filter(Boolean).join(' · ')))
    const full = button(tx('Full screen'), () => video.requestFullscreen && video.requestFullscreen().catch(() => {}))
    const stop = button(tx('Stop viewing'), () => {
      submit('/admin/share-end', { id: w.id }).catch(() => {})
      endViewing(w, 'admin')
    }, 'qt-button critical')
    full.hidden = true
    head.append(title, full, stop)
    const status = o('p', '', tx('Waiting for {name} to say yes…', { name: whoOf(v) }))
    const video = o('video')
    video.muted = true
    video.autoplay = true
    video.playsInline = true
    video.hidden = true
    box.append(head, ...(v.fromAdmin ? [o('p', 'qt-hint', tx('Opened from a link you made, so the name is not checked: make sure it is the person on the phone.'))] : []), status, video)
    document.body.append(box)
    const w = { id: v.id, name: whoOf(v), pc: null, timer: 0, box, head, status, video, full, stop }
    viewing = w
    sharePoll(w)
  }
  async function sharePoll(w) {
    if (viewing !== w) return
    let v
    try {
      v = await submit('/admin/share-poll', { id: w.id })
    } catch {
      w.status.textContent = tx('Connection lost, retrying…')
      w.timer = setTimeout(() => sharePoll(w), 3000)
      return
    }
    if (viewing !== w) return
    if (v.status === 'ended') return endViewing(w, v.reason)
    if (v.status === 'offered' && !w.pc) await answerShare(w, v)
    if (v.status === 'live') w.status.textContent = tx('{name} is sharing. They can stop at any time.', { name: w.name })
    if (viewing === w) w.timer = setTimeout(() => sharePoll(w), v.status === 'live' ? 4000 : 1000)
  }
  async function answerShare(w, v) {
    w.status.textContent = tx('Connecting…')
    try {
      const pc = new RTCPeerConnection({ iceServers: v.ice || [] })
      w.pc = pc
      pc.addEventListener('track', e => {
        w.video.srcObject = e.streams[0] || new MediaStream([e.track])
        w.video.hidden = false
        w.full.hidden = false
      })
      pc.addEventListener('connectionstatechange', () => {
        if (pc.connectionState === 'failed' && viewing === w) {
          submit('/admin/share-end', { id: w.id, reason: 'failed' }).catch(() => {})
          endViewing(w, 'failed')
        }
      })
      await pc.setRemoteDescription({ type: 'offer', sdp: v.offer })
      await pc.setLocalDescription(await pc.createAnswer())
      await iceDone(pc)
      await submit('/admin/share-answer', { id: w.id, answer: pc.localDescription.sdp })
    } catch {
      submit('/admin/share-end', { id: w.id, reason: 'failed' }).catch(() => {})
      endViewing(w, 'failed')
    }
  }
  function endViewing(w, reason) {
    clearTimeout(w.timer)
    if (w.pc) w.pc.close()
    w.video.srcObject = null
    w.video.hidden = true
    w.full.hidden = true
    if (viewing === w) viewing = null
    const say = {
      refused: tx('{name} refused. Nothing was shared.'), staff: tx('{name} stopped sharing.'), 'staff-gone': tx('The page of {name} was closed.'),
      expired: tx('The code ran out before {name} said yes.'), admin: tx('You stopped viewing.'), time: tx('Stopped after 30 minutes.'),
      failed: tx('Could not connect to that computer. When the two of you are on different networks, the server needs its TURN relay (docs/INSTALL.md).'),
      'no-answer': tx('Could not connect to that computer. When the two of you are on different networks, the server needs its TURN relay (docs/INSTALL.md).'),
    }[reason] || tx('Viewing has ended.')
    w.status.textContent = say.replace('{name}', w.name)
    const close = button(tx('Close'), () => w.box.remove())
    w.stop.replaceWith(close)
    close.focus()
  }
  addEventListener('pagehide', () => {
    if (viewing) fetch('/admin/share-end', { method: 'POST', credentials: 'same-origin', keepalive: true, headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ id: viewing.id }) })
  })

  function tvSection() {
    const p = section(tx('Paired devices and keys'), tx('Every 8-digit code is approved here: TV screens, menu bar icons, browser extensions, Telegram chats and AI tools. A TV also shows a QR code to scan with a phone.'))
    const row = o('div', 'qt-row')
    const code = o('input')
    code.placeholder = tx('8-digit code')
    code.inputMode = 'numeric'
    code.maxLength = 9
    code.setAttribute('aria-label', tx('Code on the TV'))
    code.value = tvCode
    row.append(code, button(tx('View request'), () => viewTv(code.value.replace(/\D/g, '')), 'qt-button primary'))
    p.append(row)
    const mcp = mcpConnectLine()
    if (mcp) p.append(mcp)
    const bot = telegramBotLine()
    // the bot's line and its switch in one block: whether the bot's messages may be forwarded, saved and screenshot
    // (Telegram allows all three or none of them)
    // dòng của bot và công tắc của nó trong một khối: tin của bot có được chuyển tiếp, lưu và chụp màn hình không
    // (Telegram cho cả ba hoặc không cái nào)
    const botBox = o('div', 'qt-bot-box')
    if (bot) botBox.append(bot)
    if (snapshot.telegramAsk && snapshot.telegramAsk.on) {
      const shotRow = o('label', 'qt-bot-switch')
      const shot = o('input')
      shot.type = 'checkbox'
      shot.checked = !snapshot.telegramAsk.protect
      shot.addEventListener('change', () => post('/admin/telegram-protect', { protect: !shot.checked }).then(r => {
        if (!r) shot.checked = !shot.checked
      }))
      // the words in one block next to the box, so on a phone they wrap beside it rather than under it
      // phần chữ gom một khối cạnh ô tích, để trên điện thoại chữ xuống dòng bên cạnh ô chứ không rơi xuống dưới
      const words = o('span')
      words.append(o('span', '', tx('Allow screenshots and forwarding of bot messages')), ' ',
        o('small', 'qt-muted', tx('Turned off, Telegram blocks them for the messages the bot sends next, on phones too.')))
      shotRow.append(shot, words)
      botBox.append(shotRow)
    }
    // approving Claude Code's permission prompts from the owner's phone (server/board/approvals.py): shown only when the server allows
    // it (PHONE_APPROVE=1); off by default, and each person must still turn on away mode on their own computer
    // duyệt hộp xin quyền của Claude Code từ điện thoại của chủ máy (server/board/approvals.py): chỉ hiện khi máy chủ cho phép
    // (PHONE_APPROVE=1); mặc định tắt, và mỗi người vẫn phải tự bật chế độ rời máy trên máy của mình
    if (snapshot.phoneApprove && snapshot.phoneApprove.server) {
      const approveRow = o('label', 'qt-bot-switch')
      const approve = o('input')
      approve.type = 'checkbox'
      approve.checked = snapshot.phoneApprove.on
      approve.addEventListener('change', () => post('/admin/phone-approve', { on: approve.checked }).then(r => {
        if (!r) approve.checked = !approve.checked
      }))
      const words = o('span')
      words.append(o('span', '', tx('Allow approving from a phone')), ' ',
        o('small', 'qt-muted', snapshot.phoneApprove.shell
          ? tx('Each person approves only their own computer, after turning on away mode there. Shell commands too, once the person turns them on at their computer. Every admin gets a Telegram message when this is turned on or off.')
          : tx('Each person approves only their own computer, after turning on away mode there. Never shell commands. Every admin gets a Telegram message when this is turned on or off.')))
      approveRow.append(approve, words)
      botBox.append(approveRow)
      // the admin's own phone: the second way to skip the away code, with the OTP; it writes the same record as typing the code, so the
      // window, the computer and this page always agree
      // điện thoại của chính quản trị: cách thứ hai để khỏi gõ mã rời máy, có OTP; nó ghi cùng một bản ghi với việc gõ mã, nên khung,
      // máy tính và trang này luôn khớp nhau
      const mine = snapshot.phoneApprove.mine
      if (snapshot.phoneApprove.on && mine) {
        const row = o('div', 'qt-bot-switch qt-phone-mine')
        const words = o('span')
        if (!mine.linked) words.append(o('small', 'qt-muted', tx('To verify your phone here, link your Telegram first on the Telegram page.')))
        else if (!mine.paired) words.append(o('small', 'qt-muted', tx('Your Telegram is not paired with a computer yet: type /ai-worker:phone on your computer.')))
        else {
          words.append(o('span', '', mine.until ? tx('Your phone needs no away code until {time}.', { time: dateTime(mine.until) }) : tx('Your phone needs the away code.')), ' ',
            o('small', 'qt-muted', tx('Verify it here with your OTP instead of typing the code your computer shows. Either way counts for 30 days.')))
          const verify = o('button', 'qt-button', mine.until ? tx('Verify again for 30 days') : tx('Verify my phone for 30 days'))
          verify.type = 'button'
          verify.addEventListener('click', () => {
            verify.disabled = true
            post('/admin/phone-verify', {}, () => toast(tx('Your phone needs no away code for 30 days.'))).finally(() => { verify.disabled = false })
          })
          row.append(words, verify)
          botBox.append(row)
        }
        if (!mine.paired) {
          row.append(words)
          botBox.append(row)
        }
      }
    }
    if (botBox.childNodes.length) p.append(botBox)
    if (tvRequest) {
      const y = tvRequest
      const el = o('div', 'qt-secret qt-tv-card')
      // A Telegram chat has no device and no IP to show: what tells the admin who is asking is the Telegram name and number,
      // and the board account that Telegram is linked to for logging in, when there is one.
      // Chat Telegram không có thiết bị hay IP để hiện: thứ cho quản trị biết ai đang xin là tên và số Telegram,
      // cùng tài khoản bảng mà Telegram đó đã liên kết để đăng nhập, nếu có.
      const isChat = y.kind === 'telegram'
      el.append(o('b', '', tx('Request from code {code}', { code: y.code.slice(0, 4) + '-' + y.code.slice(4) })))
      if (isChat) {
        el.append(o('span', '', y.telegramUser ? tx('Telegram: @{name} (number {id})', { name: y.telegramUser, id: y.telegramId }) : tx('Telegram: no username (number {id})', { id: y.telegramId })))
        if (y.account) el.append(o('span', '', tx('This Telegram is linked to the board account {name}.', { name: y.account })))
        el.append(o('span', '', tx('Type: Telegram chat. Once approved, the person can ask the board from that chat: states, cost and quota, no email or IP.')),
          o('div', 'qt-hint', tx('What the chat reads goes through Telegram and stays in the chat on the phone. Approve only a code the person read to you themselves.')))
      } else el.append(o('span', '', tx('Device: {device}', { device: y.device })), o('span', '', `IP: ${y.ip}`))
      // A browser extension of a manager pairs with the same code: say so, so an admin can tell a laptop from a TV.
      // Tiện ích trình duyệt của quản lý ghép bằng cùng loại mã: nói rõ, để quản trị phân biệt laptop với TV.
      const isExtension = y.kind === 'extension', isPlugin = y.kind === 'plugin', isMcp = y.kind === 'mcp'
      if (isExtension) el.append(o('span', '', tx('Type: browser extension for a manager')))
      // A manager's Claude plugin pairs the same way; once approved, Claude on that computer can read the wall view of the board.
      // Plugin Claude của quản lý ghép theo cùng cách; duyệt xong thì Claude trên máy đó đọc được phần treo tường của bảng.
      if (isPlugin) el.append(o('span', '', tx('Type: Claude plugin of a manager. Once approved, Claude on that computer can read the board: names, states, cost and quota, no email or IP.')))
      // A key for an AI tool is asked for on the board's own page and reads the board from wherever that tool runs: say what it is, and where what it reads goes.
      // Khoá cho công cụ AI được xin trên trang của chính bảng và đọc bảng từ nơi công cụ đó chạy: nói rõ nó là gì, và thứ nó đọc đi về đâu.
      if (isMcp) el.append(o('span', '', tx('Type: key for an AI tool (MCP). Once approved, the tool can read the board: names, states, cost and quota, no email or IP.')),
        o('div', 'qt-hint', tx('What the tool reads goes to the company that makes it. Approve only a code the person read to you themselves.')))
      if (isChat) {
        // a chat is not on any network of the company: nothing to say about its branch
        // chat không nằm trên mạng nào của công ty: không có gì để nói về chi nhánh của nó
      } else if (y.branch) el.append(o('span', '', tx('Branch: {branch}', { branch: y.branch })))
      else el.append(o('div', 'qt-hint', isMcp ? tx('This IP is outside the declared branches. Approve only if you know who is asking.') : tx('This IP is outside the declared branches. Approve only if you are sure this is a TV screen of your team.')))
      el.append(o('span', '', tx('Asked at {time}', { time: dateTime(y.createdAt) })), o('small', '', isChat ? tx('The chat reads the board until you revoke it here, or the person sends /stop in the chat.') : isMcp ? tx('The key reads the board until you revoke it here.') : tx('Approve only if it is really the screen you are setting up. An approved device can see people names and costs.')))
      // What the key may read is chosen here, and only here: totals unless the admin picks more.
      // Khoá được đọc gì là chọn ở đây, và chỉ ở đây: số gộp, trừ khi quản trị chọn nhiều hơn.
      const scope = o('select')
      scope.setAttribute('aria-label', isChat ? tx('What the chat may read') : tx('What the key may read'))
      for (const [value, text] of [['totals', tx('Reads team and office totals only')], ['people', tx('Reads each person too: name, state, cost, quota')]]) {
        const c = o('option', '', text)
        c.value = value
        scope.append(c)
      }
      if (isMcp || isChat) el.append(scope)
      const name = o('input')
      name.placeholder = isChat ? tx('Chat name, for example Hoa on Telegram') : isMcp ? tx('Key name, for example Cursor of Hoa') : tx('Screen name, for example Meeting room TV')
      name.maxLength = 40
      name.setAttribute('aria-label', isChat ? tx('Chat name') : isMcp ? tx('Key name') : tx('Screen name'))
      // the Telegram name is a fair first guess for the row's name; the admin may type another
      // tên Telegram là gợi ý ban đầu hợp lý cho tên của dòng; quản trị có thể gõ tên khác
      if (isChat && y.telegramUser) name.value = y.telegramUser
      // Pairing an old screen again replaces the old row instead of adding one. Same network and same device type can still be two different TVs, so the person must choose.
      // Ghép lại màn hình cũ thì thay dòng cũ, không tạo thêm. Cùng mạng và cùng loại máy vẫn có thể là hai TV khác nhau, nên bắt người chọn.
      const similar = new Set(y.similar.map(x => x.id))
      const picker = o('select')
      picker.setAttribute('aria-label', tx('New screen or replace an old screen'))
      const addOption = (value, text) => {
        const c = o('option', '', text)
        c.value = value
        picker.append(c)
      }
      // a key replaces only a key, a screen only a screen. A chat replaces its own earlier row by itself, and nothing else takes a chat's row
      // khoá chỉ thay cho khoá, màn hình chỉ thay cho màn hình. Chat tự thay dòng cũ của chính nó, và không thứ gì khác lấy được dòng của chat
      const replaceable = isChat ? [] : snapshot.screens.filter(t => t.kind !== 'telegram' && t.kind !== 'project' && (t.kind === 'mcp') === isMcp)
      if (similar.size) addOption('', tx('Choose: new screen or old screen…'))
      addOption('new', isMcp ? tx('Add a new key') : tx('Add a new screen'))
      for (const t of replaceable) addOption(t.id, tx('Replace {name}', { name: t.name }) + (t.exitedAt ? ' ' + tx('(exited)') : '') + (similar.has(t.id) ? ' ' + tx('(same network, same device type)') : ''))
      picker.addEventListener('change', () => {
        const existing = replaceable.find(t => t.id === picker.value)
        if (existing && !name.value.trim()) name.value = existing.name
      })
      if (similar.size) el.append(o('div', 'qt-hint', tx('This may be a screen already paired: {names}. If so, choose replace so no extra row is added.', { names: y.similar.map(x => x.name).join(', ') })))
      if (replaceable.length) el.append(picker)
      const row = o('div', 'qt-row')
      row.append(name, button(tx('Approve'), () => {
        if (replaceable.length && !picker.value) return toast(tx('Choose new screen or old screen first'), true)
        if (!name.value.trim()) return toast(tx('Give the screen a name first'), true)
        post('/admin/tv-approve', { code: y.code, name: name.value, ...(picker.value && picker.value !== 'new' ? { replaceId: picker.value } : {}), ...(isMcp || isChat ? { scope: scope.value } : {}) }, () => {
          tvRequest = null
          toast(isChat ? tx('Approved. The chat is connected at its next message.') : isMcp ? tx('Approved. The page that asked shows the key within a few seconds.') : isPlugin ? tx('Approved. The plugin is paired the next time /ai-worker:board is typed on that computer.') : isExtension ? tx('Approved, the extension will be paired within a minute') : tx('Approved, the screen will join the board by itself within about 10 seconds'))
        })
      }, 'qt-button primary'), button(tx('Skip'), () => {
        tvRequest = null
        render()
      }))
      el.append(row)
      p.append(el)
    }
    if (snapshot.screens.length) {
      // keys for AI tools nobody has used for a month: one line above the table, so an admin revokes what nobody needs
      // khoá cho công cụ AI không ai dùng suốt một tháng: một dòng phía trên bảng, để quản trị thu hồi thứ không ai cần
      const idleLimit = snapshot.mcpIdleDays || 30
      const idle = snapshot.screens.filter(t => t.kind === 'mcp' && t.idleDays >= idleLimit)
      if (idle.length) p.append(o('div', 'qt-hint', tx('{n} key(s) for AI tools not used for {days} days or more: {names}. Revoke the ones nobody needs, so a key left in an old config file cannot read the board.', { n: idle.length, days: idleLimit, names: idle.map(t => t.name).join(', ') })))
      const board = o('table', 'qt-table')
      const head = o('tr')
      for (const c of [tx('Name'), tx('Status'), tx('Version'), tx('Device'), tx('Branch'), tx('Latest IP'), tx('Approved by'), '']) head.append(o('th', '', c))
      board.append(head)
      // one block per kind of thing, so each row's buttons say plainly what they take away: a manager's computer (its menu bar app,
      // with its Tunnel on the same row; its browser extension; its Claude plugin), a TV screen, a chat or a key for an AI tool, a project
      // mỗi loại một khối, để nút của từng dòng nói rõ nó gỡ cái gì: máy của quản lý (app thanh menu, kèm Tunnel trên cùng dòng; tiện ích
      // trình duyệt; plugin Claude), màn hình TV, chat hay khoá cho công cụ AI, dự án
      const r = snapshot.tunnel || { ready: false, devices: [], invites: [], max: 0 }
      const isMenubar = t => !!t.owner && !t.kind
      const blockOf = t => t.kind === 'project' ? 3 : t.kind === 'telegram' || t.kind === 'mcp' ? 2 : t.owner || t.kind === 'extension' || t.kind === 'plugin' ? 0 : 1
      const blocks = [tx('Computers of admins and managers'), tx('TV screens'), tx('Telegram chats and AI tools'), tx('AI projects and applications')]
      const rows = snapshot.screens.map((t, i) => [blockOf(t), i, t]).sort((a, b) => a[0] - b[0] || a[1] - b[1])
      let block = -1
      for (const [k, , t] of rows) {
        if (k !== block) {
          block = k
          const g = o('tr', 'qt-group-row')
          const th = o('th', 'qt-group-head', blocks[k])
          th.colSpan = 8
          g.append(th)
          board.append(g)
        }
        const h = o('tr')
        const actions = o('td', 'qt-action')
        // Once exited there is no page left to reload; the row only remains to keep the name when pairing again, delete it when no longer needed.
        // Đã thoát thì không còn trang nào để tải lại; dòng chỉ còn để ghép lại giữ tên, không cần nữa thì xoá.
        // a Claude plugin shows no page, so there is nothing to reload
        // plugin Claude không hiện trang nào, nên không có gì để tải lại
        if (!t.exitedAt && t.kind !== 'plugin' && t.kind !== 'mcp' && t.kind !== 'telegram' && t.kind !== 'project') actions.append(button(tx('Reload'), () => post('/admin/tv-reload', { id: t.id }, () => countdown(t.name, 10))))
        // the board's window inside Telegram, allowed chat by chat; a chat that reads totals only gets a window of totals
        // khung bảng bên trong Telegram, cho phép từng chat; chat chỉ được đọc tổng thì nhận khung chỉ có số tổng
        if (t.kind === 'telegram' && snapshot.telegramAsk && snapshot.telegramAsk.app) {
          actions.append(t.app
            ? button(tx('Stop the window'), () => post('/admin/tv-app', { id: t.id, on: false }, () => toast(tx('{name} no longer opens the window', { name: t.name }))))
            : button(tx('Allow the window'), () => {
              if (confirm(t.scope === 'people'
                ? tx('Let {name} open the board\'s window inside Telegram? It shows what the menu bar window shows: each person waiting and working, costs and quotas.', { name: t.name })
                : tx('Let {name} open the board\'s window inside Telegram? This chat reads totals only, so the window shows the team\'s counts and costs and names nobody.', { name: t.name }))) post('/admin/tv-app', { id: t.id, on: true }, () => toast(tx('{name} gets a button for the window within a minute', { name: t.name })))
            }))
          // a chat allowed the window opens it from the office network only, until an admin lets it from any network (home, 4G)
          // chat được mở khung chỉ mở được từ mạng văn phòng, cho tới khi quản trị cho nó mở từ mọi mạng (ở nhà, 4G)
          if (t.app) {
            actions.append(t.appAway
              ? button(tx('Office only'), () => {
                if (confirm(tx('Keep the window of {name} to the office network? From outside the office it stops at once.', { name: t.name }))) post('/admin/tv-app', { id: t.id, on: true, away: false }, () => toast(tx('{name} opens the window from the office only', { name: t.name })))
              })
              : button(tx('Any network'), () => {
                if (confirm(tx('Let {name} open the window from any network (home, 4G)? It still needs Telegram\'s signature, and the proxy must let the window\'s paths in from outside (docs/INSTALL.md).', { name: t.name }))) post('/admin/tv-app', { id: t.id, on: true, away: true }, () => toast(tx('{name} opens the window from any network', { name: t.name })))
              }))
          }
        }
        // a menu bar computer carries its Tunnel on its own row: turned on here, off here, and off by itself when the computer is unpaired
        // máy thanh menu mang Tunnel của nó trên chính dòng của nó: bật ở đây, tắt ở đây, và tự tắt khi máy bị gỡ ghép
        const joined = isMenubar(t) ? r.devices.filter(d => d.tv === t.id) : []
        const invite = isMenubar(t) ? r.invites.find(i => i.tv === t.id) : null
        if (joined.length) {
          actions.append(button(tx('Turn Tunnel off'), () => {
            if (confirm(tx('Turn Tunnel off for {name}? Within a minute it can no longer reach the board from outside the office; in the office it works as before.', { name: t.name }))) {
              for (const d of joined) post('/admin/tunnel-revoke', { id: d.id }, () => toast(tx('Tunnel turned off for {name}', { name: t.name })))
            }
          }))
        } else if (invite && (invite.fetched || (tunnelCode && tunnelCode.tv === t.id))) {
          // one invite at a time: while the computer has not joined, the button only says it is waiting
          // mỗi lần một mã mời: khi máy chưa vào, nút chỉ báo đang chờ
          const waiting = button(invite.fetched ? tx('Connecting…') : tx('Waiting for the computer…'), null)
          waiting.disabled = true
          actions.append(waiting)
        } else if (isMenubar(t) && !t.exitedAt && r.ready && r.devices.length < r.max) {
          // an invite still waiting whose code this page no longer has (reloaded): a new code replaces it
          // mã mời còn chờ mà trang này không còn giữ mã (đã tải lại): tạo mã mới thay mã cũ
          const on = button(invite ? tx('New Tunnel code') : tx('Turn Tunnel on'), async () => {
            on.disabled = true
            const d = await post('/admin/tunnel-invite', { tv: t.id, name: t.name }, d => {
              tunnelCode = { tv: t.id, name: t.name, code: d.code }
              toast(tx('Invite made: the computer connects by itself in about a minute.'))
            })
            if (!d) on.disabled = false
          })
          actions.append(on)
        }
        actions.append(button(tx('Rename'), () => {
          const newName = prompt(tx('New name for the screen'), t.name)
          if (newName && newName.trim()) post('/admin/tv-rename', { id: t.id, name: newName })
        }), t.exitedAt ? button(tx('Delete'), () => {
          if (confirm(tx('Remove {name} from the list? This name will no longer be available to choose when pairing again.', { name: t.name }))) post('/admin/tv-revoke', { id: t.id }, () => toast(tx('Deleted {name}', { name: t.name })))
        }, 'qt-button critical') : button(t.kind === 'project' || t.kind === 'mcp' ? tx('Revoke key') : tx('Unpair'), () => {
          const question = isMenubar(t) ? (joined.length || invite ? tx('Unpair {name}? The menu bar app on that computer has to be paired again, and its Tunnel is turned off too.', { name: t.name }) : tx('Unpair {name}? The menu bar app on that computer has to be paired again.', { name: t.name })) : t.kind === 'project' ? tx('Revoke {name}? That AI project or application can no longer send what it measures; what it sent stays.', { name: t.name }) : t.kind === 'telegram' ? tx('Unpair {name}? That chat can no longer read the board.', { name: t.name }) : t.kind === 'mcp' ? tx('Revoke {name}? The AI tool that holds this key can no longer read the board.', { name: t.name }) : t.kind === 'plugin' ? tx('Unpair {name}? Claude on that computer can no longer read the board.', { name: t.name }) : t.kind === 'extension' ? tx('Unpair {name}? Within a minute that browser shows it is not paired.', { name: t.name }) : tx('Unpair {name}? That screen goes back to the pairing page at once.', { name: t.name })
          if (confirm(question)) post('/admin/tv-revoke', { id: t.id }, () => toast(tx('Revoked {name}', { name: t.name })))
        }, 'qt-button critical'))
        const idleKey = t.kind === 'mcp' && t.idleDays >= idleLimit
        const statusText = idleKey ? tx('Not used for {n} days', { n: t.idleDays }) : t.kind === 'mcp' || t.kind === 'telegram' || t.kind === 'project' ? (t.running ? tx('Used just now') : t.lastSeenAt ? tx('Last used {time}', { time: dateTime(t.lastSeenAt) }) : tx('Not used since the server started')) : t.exitedAt ? tx('Exited at {time}', { time: dateTime(t.exitedAt * 1000) }) : t.running ? tx('Running') : t.lastSeenAt ? tx('Not seen for a while, last seen {time}', { time: dateTime(t.lastSeenAt) }) : tx('Not seen since the server started')
        const statusCell = o('td', idleKey ? 'qt-old' : t.running ? '' : 'qt-muted', statusText)
        const versionCell = o('td', t.upToDate === false ? 'qt-old' : '', t.upToDate === null ? '—' : t.upToDate ? tx('Latest') : tx('Old version'))
        // what the computer's Tunnel is doing, after the device, on menu bar rows only
        // Tunnel của máy đang ra sao, sau phần thiết bị, chỉ ở dòng thanh menu
        const last = Math.max(0, ...joined.map(d => d.lastHandshake || 0))
        const tunnelText = joined.length ? (last ? tx('Tunnel on, last connected {time}', { time: dateTime(last) }) : tx('Tunnel on, not connected yet'))
          : invite ? (invite.fetched ? tx('Tunnel: received its invite, connecting') : tx('Tunnel: invite waiting until {time}', { time: dateTime(invite.expiresAt) })) : ''
        const deviceText = o('div', '', t.kind === 'telegram' ? tx('Telegram chat, {who}, {scope}', { who: t.telegramUser ? '@' + t.telegramUser : t.telegramId, scope: t.scope === 'people' ? tx('reads each person') : tx('reads totals only') }) + (t.app ? ', ' + tx('opens the window') + ' · ' + (t.appAway ? tx('Any network') : tx('Office only')) : '') : t.kind === 'mcp' ? tx('Key for an AI tool, {start}…, {scope}', { start: t.keyStart, scope: t.scope === 'people' ? tx('reads each person') : tx('reads totals only') }) : t.kind === 'project' ? tx('Key for an AI project or application, {start}…, sends only', { start: t.keyStart }) : t.kind === 'plugin' ? t.device : t.kind === 'extension' ? tx('Browser extension · {device}', { device: t.device }) : t.device)
        // the second line goes inside one box with the first, so on a phone both stay to the right of the column name
        // dòng thứ hai nằm chung một khối với dòng đầu, để trên điện thoại cả hai vẫn ở bên phải tên cột
        if (tunnelText) deviceText.append(o('div', 'qt-muted', tunnelText))
        const deviceCell = o('td')
        deviceCell.append(deviceText)
        const nameText = o('div', '', t.name)
        if (isMenubar(t) && r.viewerIp && t.lastIp === r.viewerIp) nameText.append(o('div', 'qt-muted', tx('this computer')))
        const nameCell = o('td')
        nameCell.append(nameText)
        h.append(nameCell, statusCell, versionCell, deviceCell, o('td', '', t.branch || '—'), o('td', '', t.lastIp || '—'), o('td', '', t.owner ? tx('{name} (paired by themselves)', { name: t.owner }) : t.approvedBy), actions)
        board.append(h)
      }
      p.append(addLabel(board))
    }
    const r = snapshot.tunnel
    if (r) {
      if (!r.ready && r.devices.length) p.append(o('div', 'qt-hint', tx('Tunnel is not running on the server: set it up with tunnel-server.sh, then run install.sh again.')))
      if (tunnelCode) p.append(o('div', 'qt-hint', tx('If {name} does not connect, on that computer choose Enter Tunnel code in the AI Worker menu and paste: {code}', tunnelCode)))
      // a computer in Tunnel whose menu bar row is gone (from before unpairing turned Tunnel off too): only a way out
      // máy trong Tunnel mà dòng thanh menu đã mất (từ trước khi gỡ ghép tự tắt Tunnel): chỉ còn đường gỡ ra
      const ids = new Set(snapshot.screens.map(t => t.id))
      // a computer that paired again under a new row keeps its old Tunnel key, so a recent connection means it is still in use
      // máy ghép lại thành dòng mới vẫn giữ khoá Tunnel cũ, nên vừa kết nối gần đây là vẫn đang có máy dùng
      for (const d of r.devices.filter(d => !d.staff && !ids.has(d.tv))) {
        const row = o('div', 'qt-row')
        const inUse = d.lastHandshake && Date.now() - d.lastHandshake < 10 * 60 * 1000
        const text = !d.lastHandshake ? tx('{name} is still in Tunnel but no longer paired, never connected.', { name: d.name })
          : inUse ? tx('{name} is no longer paired, but a computer still uses this Tunnel: last connected {time}.', { name: d.name, time: dateTime(d.lastHandshake) })
            : tx('{name} is still in Tunnel but no longer paired, last connected {time}.', { name: d.name, time: dateTime(d.lastHandshake) })
        row.append(o('span', inUse ? 'qt-old' : '', text), button(tx('Turn Tunnel off'), () => {
          const question = inUse ? tx('A computer connected through {name} at {time}, likely one still in use. Turning it off cuts that computer off within a minute. Turn it off anyway?', { name: d.name, time: dateTime(d.lastHandshake) })
            : tx('Turn Tunnel off for {name}? Within a minute it can no longer reach the board from outside the office; in the office it works as before.', { name: d.name })
          if (confirm(question)) post('/admin/tunnel-revoke', { id: d.id }, () => toast(tx('Tunnel turned off for {name}', { name: d.name })))
        }))
        p.append(row)
      }
    }
    return p
  }

  function groupForm(g, branches) {
    const draft = drafts.get(g.ip) || {}
    drafts.set(g.ip, draft)
    const groupBox = o('div', 'qt-group')
    groupBox.append(o('b', '', tx('{n} people · network {ip}', { n: g.people.length, ip: g.ip })), o('small', '', g.people.join(', ')))
    const picker = o('select')
    picker.setAttribute('aria-label', tx('Location of this group of devices'))
    const addOption = (parent, value, text) => {
      const c = o('option', '', text)
      c.value = value
      parent.append(c)
    }
    addOption(picker, '', tx('Choose a location…'))
    if (branches.length) {
      const existingGroup = o('optgroup')
      existingGroup.label = tx('Existing branches')
      branches.forEach(b => addOption(existingGroup, 'ma:' + b.id, b.name))
      picker.append(existingGroup)
    }
    const newGroup = o('optgroup')
    newGroup.label = tx('New location in a province or city')
    PROVINCES.forEach((t, i) => addOption(newGroup, 'tinh:' + i, t[0]))
    picker.append(newGroup)
    // one computer just moved here from a place: offered first, still saved only by the admin
    // một máy vừa chuyển từ một địa điểm sang đây: được gợi ý trước, vẫn chỉ lưu khi quản trị bấm
    const hinted = g.suggest && branches.find(b => b.id === g.suggest)
    if (hinted) groupBox.append(o('small', 'qt-hint', tx('Suggested: {name}, a device just moved here from it', { name: hinted.name })))
    // the province a Mac there said (PLACE_HINT=1), offered for a new location when no office is
    // tỉnh một máy Mac ở đó đã báo (PLACE_HINT=1), gợi ý cho địa điểm mới khi không có văn phòng nào được gợi ý
    const province = !hinted && Number.isInteger(g.province) && PROVINCES[g.province] ? g.province : null
    if (province !== null) groupBox.append(o('small', 'qt-hint', tx('A Mac here says it is in {name}', { name: PROVINCES[province][0] })))
    picker.value = draft.picker || (hinted ? 'ma:' + hinted.id : province !== null ? 'tinh:' + province : '')
    const name = o('input')
    name.placeholder = tx('Name (leave empty: province name)')
    name.maxLength = 60
    name.value = draft.name || ''
    name.hidden = !String(picker.value).startsWith('tinh:')
    name.addEventListener('input', () => (draft.name = name.value))
    picker.addEventListener('change', () => {
      draft.picker = picker.value
      name.hidden = !picker.value.startsWith('tinh:')
    })
    const row = o('div', 'qt-row')
    row.append(picker, name, button(tx('Save'), () => {
      if (!picker.value) return toast(tx('Choose a location first'), true)
      const [kind, value] = picker.value.split(':')
      const body = kind === 'ma' ? { ip: g.ip, id: value } : { ip: g.ip, name: name.value.trim() || PROVINCES[value][0], lat: PROVINCES[value][1], lon: PROVINCES[value][2] }
      post('/locations', body, () => drafts.delete(g.ip))
    }, 'qt-button primary'))
    groupBox.append(row)
    return groupBox
  }

  function locationsSection() {
    const p = section(tx('Locations'), tx('New devices on the same network join the right group by themselves'))
    const branches = snapshot.branches
    const multiGroups = snapshot.unnamedGroups.filter(g => g.people.length > 1), singles = snapshot.unnamedGroups.filter(g => g.people.length === 1)
    if (multiGroups.length) p.append(o('h3', '', tx('Unnamed groups of devices')), ...multiGroups.map(g => groupForm(g, branches)))
    if (singles.length) {
      const d = o('details')
      d.open = singlesOpen
      d.addEventListener('toggle', () => (singlesOpen = d.open))
      d.append(o('summary', '', tx('Single devices ({n}): home, 4G, or a small office', { n: singles.length })), ...singles.map(g => groupForm(g, branches)))
      p.append(d)
    }
    p.append(o('h3', '', tx('Branches')))
    if (!branches.length) p.append(o('small', '', tx('No location yet.')))
    for (const b of branches) {
      const h = o('div', 'qt-group')
      h.append(o('b', '', b.name + (b.isHq ? ' · ' + tx('head office') : '')))
      if (!(b.customNetworks || []).length) h.append(o('small', '', tx('Declared in the config file, cannot be removed here.')))
      for (const ip of b.customNetworks || []) {
        const d = o('div', 'qt-row')
        d.append(o('span', '', ip), button(tx('Remove network'), () => {
          const isLast = b.customNetworks.length === 1
          if (confirm(tx('Remove network {ip} from {name}?', { ip, name: b.name }) + (isLast ? '\n\n' + tx('This is the last network: the pin of this location will disappear from the map. Data is not deleted.') : ''))) post('/locations', { ip, remove: true, confirm: true }, () => toast(tx('Removed network {ip}', { ip })))
        }, 'qt-button critical'))
        h.append(d)
      }
      // IPs that joined by themselves: two people or more of this place moved to them together; pairing a computer never trusts them
      // IP tự vào: từ hai người trở lên của nơi này cùng chuyển sang; ghép máy không bao giờ tin chúng
      for (const ip of b.autoNetworks || []) {
        const d = o('div', 'qt-row')
        d.append(o('span', '', ip), o('small', 'qt-auto', tx('joined by itself')))
        d.firstChild.title = (b.autoHow || {})[ip] === 'router' ? tx('Computers behind this location\'s router sent from this network') : tx('Two people or more of this location moved to this network together')
        d.append(button(tx('Confirm'), () => post('/locations', { ip, confirmAuto: true }, () => toast(tx('Confirmed network {ip}', { ip }))), 'qt-button'),
          button(tx('Remove network'), () => {
            if (confirm(tx('Remove {ip} from {name}? It will not join by itself again.', { ip, name: b.name }))) post('/locations', { ip, removeAuto: true }, () => toast(tx('Removed network {ip}', { ip })))
          }, 'qt-button critical'))
        h.append(d)
      }
      p.append(h)
    }
    return p
  }

  function teamSection() {
    const p = section(tx('Team plan'), tx('Costs outside the plugin: Claude on phone and web'))
    const t = snapshot.team
    const usd = v => v.net || v.gross
    const day = (value, setValue, label) => {
      const labelEl = o('label', 'qt-date')
      const n = o('input')
      n.type = 'date'
      n.value = value
      n.addEventListener('change', () => setValue(n.value))
      labelEl.append(o('small', '', label), n)
      return labelEl
    }
    p.append(o('small', '', tx('Download the file at claude.ai/analytics, section “How much is Claude costing?” > Export spend report. Enter the exact period of the file in the two date boxes, then click load.')))
    const row = o('div', 'qt-row')
    row.append(day(dateFrom, v => (dateFrom = v), tx('From date')), day(dateTo, v => (dateTo = v), tx('To date')), button(t ? tx('Load new file') : tx('Load CSV'), () => {
      const f = o('input')
      f.type = 'file'
      f.accept = '.csv,text/csv'
      f.addEventListener('change', async () => {
        if (f.files[0]) post('/team-csv', { csv: await f.files[0].text(), dateFrom, dateTo }, () => toast(tx('File loaded')))
      })
      f.click()
    }, 'qt-button primary'))
    p.append(row)
    if (!t) return p
    const rate = snapshot.usdRate || 26000
    const period = t.dateFrom || t.dateTo ? `${t.dateFrom || '?'} → ${t.dateTo || '?'}` : tx('no period recorded')
    p.append(o('div', 'qt-group', `${period} · ${tx('{n} people', { n: t.items.length })} · ${money(t.items.reduce((a, x) => a + usd(x.other), 0), rate)}`))
    const d = o('details')
    d.append(o('summary', '', tx('Each person (mark the market sales team)')))
    for (const x of t.items) {
      const h = o('label', 'qt-person')
      const c = o('input')
      c.type = 'checkbox'
      c.checked = x.isSales
      c.addEventListener('change', () => post('/team-sale', { email: x.email, isSales: c.checked }).then(r => {
        if (!r) c.checked = !c.checked
      }))
      h.append(c, o('span', '', x.email + (x.hasDevice ? '' : ' · ' + tx('plugin not installed'))), o('b', '', money(usd(x.other), rate)))
      d.append(h)
    }
    p.append(d)
    return p
  }

  function sessionsSection() {
    const p = section(tx('Open sessions'), tx('If you suspect a leak, end the sessions then reissue the key'))
    const groups = new Map()
    for (const x of snapshot.sessions) groups.set(x.name, [...(groups.get(x.name) || []), x])
    for (const [name, items] of groups) {
      const h = o('div', 'qt-row')
      const mine = items.some(x => x.mine)
      h.append(o('span', '', `${name}${mine ? ' ' + tx('(you)') : ''} · ${ROLE_NAMES[items[0].role] || items[0].role} · ${items.length === 1 ? tx('1 session') : tx('{n} sessions', { n: items.length })} · ${tx('expires {time}', { time: dateTime(Math.max(...items.map(x => x.expiresAt))) })}`))
      if (!mine || items.length > 1) {
        h.append(button(mine ? tx('End the other sessions') : tx('End'), () => post('/admin/sessions', { name }, () => toast(tx('Ended the sessions of {name}', { name })))))
      }
      p.append(h)
    }
    return p
  }

  // Each time an AI tool that holds a key read the board: which key, which tool, from where. The question itself never reaches the server.
  // Mỗi lần công cụ AI cầm khoá đọc bảng: khoá nào, công cụ nào, từ đâu. Bản thân câu hỏi không bao giờ tới máy chủ.
  function mcpCallsSection() {
    const p = section(tx('Reads by AI tools and Telegram chats'), tx('Each time a key for an AI tool or a Telegram chat read the board in the chosen month; kept for 3 months, the newest 100 lines'))
    const board = o('table', 'qt-table small')
    const head = o('tr')
    for (const c of [tx('Time'), tx('Key or chat'), tx('Through'), tx('Device IP'), tx('Result')]) head.append(o('th', '', c))
    board.append(head)
    for (const x of snapshot.mcpCalls) {
      const h = o('tr', x.ok ? '' : 'qt-bad-row')
      h.append(o('td', '', stamp(x.at, 19)), o('td', '', x.tv || '—'), o('td', '', x.client || '—'), o('td', '', x.clientIp || '—'), o('td', '', !x.ok ? tx('Refused') : x.action === 'telegram-ask' ? tx('Answered /{command}', { command: x.tool }) : tx('Read the board')))
      board.append(h)
    }
    p.append(addLabel(board))
    return p
  }

  // what ai-worker stopped or put to a person across the team in the last 7 days: totals only, no person and no computer
  // những gì ai-worker đã chặn hay đưa người dùng xem trên cả team trong 7 ngày qua: chỉ số tổng, không có người, không có máy
  function blockedSection() {
    const b = snapshot.blocked7d || {}
    const p = section(tx('Stopped by ai-worker'), tx('The whole team, the last 7 days; counts only, never what it was'))
    const rows = [
      [tx('Text for ChatGPT or Gemini that held a key or a password, not sent'), b.secret],
      [tx('Commits that would put a secret into git, asked first'), b.commit],
      [tx('Commands that destroy work or weaken the computer, asked first'), b.risky],
      [tx('Pages that tried to steer Claude, Claude warned'), b.page],
      [tx('Answers from ChatGPT, Gemini or Gemma that held a secret, text aimed at AI or a command that cannot be undone, Claude warned'), b.answer],
    ]
    const board = o('table', 'qt-table small')
    const head = o('tr')
    for (const c of [tx('What was stopped'), tx('Times')]) head.append(o('th', '', c))
    board.append(head)
    for (const [label, n] of rows) {
      const h = o('tr')
      h.append(o('td', '', label), o('td', '', String(n || 0)))
      board.append(h)
    }
    p.append(addLabel(board))
    return p
  }

  // each piece of work a computer handed to ChatGPT, Gemini or Gemma in the chosen month: who, which helper, how long, what was
  // stopped and what the check of the answer found. The prompt and the answer never reach the server, only a salted fingerprint
  // mỗi việc một máy giao cho ChatGPT, Gemini hay Gemma trong tháng đã chọn: ai, trợ lý nào, dài bao nhiêu, đã chặn gì và bước
  // kiểm câu trả lời thấy gì. Đề bài và câu trả lời không bao giờ tới máy chủ, chỉ có dấu vân tay có muối
  function delegationsSection() {
    const t = snapshot.delegationTotals || {}
    const p = section(tx('Work handed to AI helpers'), tx('The chosen month; kept for 3 months, the newest 50 records. Never the prompt or the answer: their length and a fingerprint only'))
    p.append(o('small', 'qt-muted', tx('{all} in all: ChatGPT {chatgpt}, Gemini {gemini}, Gemma {gemma}. Stopped before sending: {refused}. Answers flagged by the check: {flagged}.', {
      all: t.all || 0, chatgpt: t.chatgpt || 0, gemini: t.gemini || 0, gemma: t.gemma || 0, refused: t.refused || 0, flagged: t.flagged || 0,
    })))
    const WORKERS = { chatgpt: 'ChatGPT', gemini: 'Gemini', gemma: 'Gemma' }
    const OUTCOMES = { ok: tx('Answered'), error: tx('Helper failed'), refused: tx('Not sent: held a secret'), declined: tx('Not sent: declined') }
    const CHECKS = { secret: tx('a secret'), aimed: tx('text aimed at AI'), command: tx('a command that cannot be undone') }
    const board = o('table', 'qt-table small')
    const head = o('tr')
    for (const c of [tx('Time'), tx('Who'), tx('Helper'), tx('Length'), tx('Result'), tx('Check of the answer'), tx('Fingerprint')]) head.append(o('th', '', c))
    board.append(head)
    for (const x of snapshot.delegations || []) {
      const flagged = (x.check || []).length > 0
      const h = o('tr', x.outcome === 'refused' || flagged ? 'qt-bad-row' : '')
      const result = (OUTCOMES[x.outcome] || x.outcome || '—') + ((x.found || []).length ? ` (${x.found.join(', ')})` : '')
      h.append(
        o('td', '', stamp(x.doneAt || x.at, 16)),
        o('td', 'qt-keep', x.name || x.account || '—'),
        o('td', '', `${WORKERS[x.worker] || x.worker || '—'}${x.tool === 'generate_image' ? ' · ' + tx('image') : ''}`),
        o('td', '', tx('{prompt} → {answer} characters', { prompt: x.promptChars || 0, answer: x.answerChars || 0 })),
        o('td', '', result),
        o('td', '', x.outcome !== 'ok' ? '—' : flagged ? x.check.map(c => CHECKS[c] || c).join(', ') : tx('Nothing found')),
        o('td', 'qt-muted qt-keep', String(x.promptHash || '').slice(0, 8) || '—'),
      )
      board.append(h)
    }
    p.append(addLabel(board))
    return p
  }

  function auditSection() {
    const p = section(tx('Audit log'), tx('Kept for 12 months; the newest 300 lines'))
    const row = o('div', 'qt-row')
    const picker = o('input')
    picker.type = 'month'
    picker.value = snapshot.month
    picker.setAttribute('aria-label', tx('Month'))
    picker.addEventListener('change', () => {
      month = picker.value
      load()
    })
    row.append(picker)
    p.append(row)
    // each line carries the fingerprint of the one before: a line changed or taken out by hand breaks the chain
    // mỗi dòng mang dấu vân tay của dòng trước: một dòng bị sửa hay bị xoá bằng tay làm đứt chuỗi
    const chain = snapshot.auditChain
    if (chain && chain.rows) {
      if (chain.ok) p.append(o('small', 'qt-muted', tx('Log check: no line changed or taken out since {since} ({n} lines). Last fingerprint {head}: note it down to compare later.', { since: stamp(chain.since, 16), n: chain.rows, head: chain.head })))
      else if (chain.brokenAt) {
        p.append(o('div', 'qt-hint', chain.brokenAt === 'end'
          ? tx('Log check: the newest lines were taken out of the database by hand. Find out who can reach the server.')
          : tx('Log check: a line near {at} was changed or taken out of the database by hand. Find out who can reach the server.', { at: stamp(chain.brokenAt, 16) })))
      }
      // a day sealed in the chain whose cost rows no longer give the numbers of its seal
      // ngày đã niêm phong trong chuỗi mà các dòng chi phí không còn cho ra đúng con số của dòng niêm phong
      if (chain.changedDays && chain.changedDays.length) {
        p.append(o('div', 'qt-hint', tx('Cost check: the numbers of {days} were changed after the day was sealed. Find out who can reach the server.', { days: chain.changedDays.join(', ') })))
      }
    }
    p.append(sealSection())
    const board = o('table', 'qt-table small')
    const head = o('tr')
    for (const c of [tx('Time'), tx('Who'), tx('Action'), tx('Device IP'), tx('Details')]) head.append(o('th', '', c))
    board.append(head)
    for (const x of snapshot.auditLog) {
      const { at, actor, role, clientIp, action, path, device, prev, hash, ...rest } = x
      const h = o('tr', /tu-choi|sai|^loi$/.test(action || '') ? 'qt-bad-row' : '')
      h.append(o('td', '', stamp(at, 19)), o('td', '', actor || '—'), o('td', '', ACTION_NAMES[action] || action || '—'), o('td', '', clientIp || '—'), o('td', '', Object.entries(rest).map(([k, v]) => `${k}: ${v && typeof v === 'object' ? JSON.stringify(v) : v}`).join(' · ')))
      board.append(h)
    }
    if (!snapshot.auditLog.length) p.append(o('small', '', tx('Nothing this month.')))
    else p.append(addLabel(board))
    return p
  }

  // Each day no longer counted again is sealed in the log: its fingerprint, to note down outside the server and compare later
  // Mỗi ngày không còn được đếm lại được niêm phong trong nhật ký: dấu vân tay của nó, để chép ra ngoài máy chủ và so về sau
  function sealSection() {
    const box = o('div')
    const seals = snapshot.dailySeals || []
    if (!seals.length) return box
    box.append(o('h3', '', tx('Sealed days')), o('small', 'qt-muted', tx('A day is sealed once it is no longer counted again. Note these fingerprints down outside the server, or keep the Telegram message admins with a linked Telegram get each morning: a different fingerprint later means the log was rewritten.')))
    const board = o('table', 'qt-table small')
    const head = o('tr')
    for (const c of [tx('Day'), tx('Cost rows'), tx('Cost'), tx('Fingerprint')]) head.append(o('th', '', c))
    board.append(head)
    for (const x of seals) {
      const h = o('tr')
      h.append(o('td', 'qt-keep', x.day), o('td', '', String(x.rows)), o('td', '', money(Number(x.usd) || 0, snapshot.usdRate)), o('td', 'qt-keep', x.hash))
      board.append(h)
    }
    box.append(addLabel(board))
    return box
  }

  // The plugin installer for staff computers on Windows: one .msi with this server's address and send code inside, shown only when the server has it.
  // Gói cài plugin cho máy nhân viên Windows: một file .msi đã có địa chỉ và mã gửi của máy chủ này, chỉ hiện khi máy chủ có gói.
  // Installers: every file this server hands out, with its address already inside, under one heading: the plugin for staff computers,
  // then the menu bar app for admins and managers
  // Cài đặt: mọi file máy chủ này phát, đã có sẵn địa chỉ của nó, gom dưới một tiêu đề: plugin cho máy nhân viên, rồi app thanh menu
  // cho quản trị và quản lý
  // with both installers, one tab each (staff, then admins and managers); the tab picked stays while the page redraws
  // có cả hai bộ cài thì mỗi bộ một thẻ (nhân viên, rồi quản trị và quản lý); thẻ đã chọn giữ nguyên khi trang vẽ lại
  let installTab = 'staff'
  function part(p, title, subtitle) {
    if (p.classList.contains('qt-tab-panel')) return p.append(o('small', 'qt-tab-note', subtitle))
    const h = o('h3', '', title)
    h.append(o('small', '', subtitle))
    p.append(h)
  }
  function installSection() {
    const p = section(tx('Installers'), tx('Files from this server, with its address already inside.'))
    if (!snapshot.pluginMsi && !snapshot.pluginDmg && !snapshot.pluginDeb && !(snapshot.pluginTunnel || []).length) {
      menubarPart(p)
      return p
    }
    const bar = o('div', 'qt-tabs')
    bar.setAttribute('role', 'tablist')
    const tabs = []
    for (const [key, label, fill] of [['staff', tx('Staff computers'), pluginPart], ['managers', tx('Admins and managers'), menubarPart]]) {
      const tab = o('button', 'qt-tab', label)
      tab.type = 'button'
      tab.setAttribute('role', 'tab')
      const panel = o('div', 'qt-tab-panel')
      panel.setAttribute('role', 'tabpanel')
      fill(panel)
      tabs.push([key, tab, panel])
      tab.addEventListener('click', () => {
        installTab = key
        for (const [k, t, x] of tabs) {
          t.setAttribute('aria-selected', String(k === key))
          x.hidden = k !== key
        }
      })
      bar.append(tab)
    }
    p.append(bar)
    for (const [k, t, x] of tabs) {
      t.setAttribute('aria-selected', String(k === installTab))
      x.hidden = k !== installTab
      p.append(x)
    }
    return p
  }

  function pluginPart(p) {
    part(p, tx('Plugin for staff computers'), tx('One file per system that installs AI Worker with its AI Lead, already set up for this board'))
    const row = o('div', 'qt-row')
    // with Tunnel on the server, each file carries a place in Tunnel for one computer (Windows, Mac, Ubuntu: snapshot.pluginTunnel): the
    // button asks who it is for first
    // máy chủ có Tunnel thì mỗi file mang một chỗ trong Tunnel cho một máy (Windows, Mac, Ubuntu: snapshot.pluginTunnel): nút hỏi máy cho ai trước
    const ready = !!(snapshot.tunnel && snapshot.tunnel.ready)
    const tunnelFor = system => ready && (snapshot.pluginTunnel || []).includes(system)
    const ask = o('div', 'qt-row')
    ask.hidden = true
    const name = o('input')
    name.placeholder = tx('Who is this computer for?')
    name.setAttribute('aria-label', tx('Who is this computer for?'))
    name.maxLength = 40
    let system = ''
    // one download at a time: each one takes a new place in Tunnel, so a second click while the first runs would waste one
    // mỗi lần chỉ một lượt tải: lượt nào cũng lấy một chỗ mới trong Tunnel, nên bấm lần hai khi lượt đầu đang chạy sẽ phí một chỗ
    const go = () => {
      if (download.disabled) return
      const n = name.value.trim()
      if (!n) return toast(tx('Give the computer a name, such as the person\'s name'), true)
      downloadTunnelInstaller(system, n, download)
    }
    const download = button(tx('Download'), go, 'qt-button primary')
    name.addEventListener('keydown', e => { if (e.key === 'Enter') go() })
    ask.append(name, download)
    // one button per system the server has a file for, each with this board's send code inside
    // mỗi hệ điều hành máy chủ có file thì một nút, file nào cũng có sẵn mã gửi của bảng này
    for (const [key, on, label, href, file] of [
      ['mac', snapshot.pluginDmg, tx('Download for macOS'), '/plugin/install-mac.dmg', 'AI-Worker-Plugin.dmg'],
      ['windows', snapshot.pluginMsi, tx('Download for Windows'), '/plugin/install-windows.msi', 'AI-Worker-Plugin.msi'],
      ['ubuntu', snapshot.pluginDeb, tx('Download for Ubuntu (.deb)'), '/plugin/install-ubuntu.deb', 'AI-Worker-Plugin.deb'],
    ]) {
      if (tunnelFor(key)) {
        row.append(button(label, () => { system = key; ask.hidden = false; name.focus() }))
        continue
      }
      if (!on) continue
      const link = o('a', 'qt-button', label)
      link.href = href
      link.download = file
      row.append(link)
    }
    p.append(row, ask)
    const steps = o('ol', 'qt-steps')
    // with Tunnel: one line per system and what is the same for all of them first; the old lines stay for a server without Tunnel
    // có Tunnel: mỗi hệ điều hành một dòng, phần giống nhau nói trước; các dòng cũ giữ cho máy chủ chưa có Tunnel
    const texts = ready && (snapshot.pluginTunnel || []).length ? [
      tx('Each file is for one computer: type who it is for, then your 6-digit code, and send it only to that person. It holds this board\'s send code and the computer\'s own Tunnel key, so the computer sends from home too and you can help on it with the Viewer. Tunnel is on after installing and stays on.'),
      ...(tunnelFor('mac') ? [tx('macOS: open AI-Worker-Plugin-Mac.zip, then Install AI Worker; it asks for the Mac\'s password once, for Tunnel. If it is blocked the first time: System Settings > Privacy & Security > Open Anyway.')] : []),
      ...(tunnelFor('windows') ? [tx('Windows: open AI-Worker-Plugin.msi, click Install, leave "Finish the setup now" ticked and click Finish. If Windows says "Windows protected your PC": More info, then Run anyway.')] : []),
      ...(tunnelFor('ubuntu') ? [tx('Ubuntu: in a Terminal, sudo apt install ./AI-Worker-Plugin.deb; the setup opens by itself.')] : []),
      tx('Updates come with /update. To take a computer out: Block sending, in Computers and their keys; its Tunnel is turned off too.'),
    ] : [
      tx('The file holds this board\'s send code: send it only to your own staff, through your team\'s channels. Each download is written in the log below.'),
      ...(snapshot.pluginDmg ? [tx('macOS: open AI-Worker-Plugin.dmg, then Install AI Worker inside; a window asks for the AI Lead and the display name, then installs. If it is blocked the first time: System Settings > Privacy & Security > Open Anyway.')] : []),
      ...(snapshot.pluginMsi ? [tx('Windows: open AI-Worker-Plugin.msi and click Install (no admin rights needed). If Windows says "Windows protected your PC", click More info, then Run anyway.'),
        tx('Leave "Finish the setup now" ticked and click Finish: a window checks that Claude is signed in, asks the full name and registers the plugin. It can be run again from the Start menu: Finish AI Worker setup.')] : []),
      ...(snapshot.pluginDeb ? [tx('Ubuntu: in a Terminal, sudo apt install ./AI-Worker-Plugin.deb opens the setup right away (installed from App Center: Finish AI Worker setup in the app menu); it asks for the AI Lead and the display name.')] : []),
      tx('Updates come with /update.') + (snapshot.pluginMsi ? ' ' + tx('To remove it on Windows: Settings > Apps > AI Worker plugin.') : ''),
    ]
    for (const text of texts) steps.append(o('li', '', text))
    p.append(steps)
  }

  // An installer with Tunnel: the same staff file with a place in Tunnel for one computer (Windows .msi, Mac .zip, Ubuntu .deb), so it sends
  // from home and an admin can help on it with the Viewer. The server makes the key and writes it into the file, so the OTP is asked again
  // and each file is for one person.
  // Bộ cài kèm Tunnel: cùng file nhân viên có thêm một chỗ trong Tunnel cho một máy (Windows .msi, Mac .zip, Ubuntu .deb), để máy gửi được
  // từ nhà và quản trị hỗ trợ được bằng Viewer. Máy chủ tạo khoá và ghi vào file, nên phải nhập lại OTP và mỗi file chỉ cho một người.
  // The server makes the package first (no progress to show), then sends it with its size: the button says which of the two is going on,
  // with the share already received, and stays off until the save dialog opens
  // Máy chủ tạo gói trước (không có tiến độ để hiện), rồi gửi kèm kích thước: nút cho biết đang ở bước nào, kèm phần đã nhận được, và
  // tắt cho tới khi hộp lưu file mở ra
  async function downloadTunnelInstaller(system, name, btn) {
    const label = btn ? btn.textContent : ''
    const show = text => { if (btn) btn.textContent = text }
    if (btn) btn.disabled = true
    try {
      await fetchTunnelInstaller(system, name, show)
    } finally {
      if (btn) { btn.disabled = false; btn.textContent = label }
    }
  }
  async function readWithProgress(r, show) {
    const total = Number(r.headers.get('Content-Length')) || 0
    if (!r.body || !r.body.getReader) return r.blob()
    const reader = r.body.getReader()
    const parts = []
    let got = 0
    for (;;) {
      const { done, value } = await reader.read()
      if (done) break
      parts.push(value)
      got += value.length
      show(total ? tx('Downloading {pct}%', { pct: Math.min(99, Math.floor(got * 100 / total)) })
        : tx('Downloading {mb} MB', { mb: (got / 1048576).toFixed(1) }))
    }
    return new Blob(parts, { type: r.headers.get('Content-Type') || '' })
  }
  async function fetchTunnelInstaller(system, name, show) {
    const [path, file] = { mac: ['/admin/plugin-tunnel.zip', 'AI-Worker-Plugin-Mac.zip'], ubuntu: ['/admin/plugin-tunnel.deb', 'AI-Worker-Plugin.deb'] }[system] ||
      ['/admin/plugin-tunnel.msi', 'AI-Worker-Plugin.msi']
    for (let attempt = 0; attempt < 2; attempt++) {
      // the server reports no progress while it makes the package: the seconds show the page is still waiting on it
      // máy chủ không báo tiến độ lúc tạo gói: số giây cho thấy trang vẫn đang chờ
      const started = Date.now()
      const making = () => show(tx('Making the installer… {s} s', { s: Math.round((Date.now() - started) / 1000) }))
      making()
      const ticking = setInterval(making, 1000)
      let r
      try {
        r = await fetch(path, { method: 'POST', credentials: 'same-origin', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ name }) })
      } finally {
        clearInterval(ticking)
      }
      if (r.status === 401) return location.reload()
      if (r.ok) {
        const link = o('a')
        link.href = URL.createObjectURL(await readWithProgress(r, show))
        link.download = file
        document.body.append(link)
        link.click()
        link.remove()
        setTimeout(() => URL.revokeObjectURL(link.href), 60000)
        toast(tx('Downloaded the installer with Tunnel for {name}', { name }))
        return load()
      }
      const d = await r.json().catch(() => ({}))
      if (d.needsConfirm && attempt === 0) {
        if (!(await askOtp())) return
        continue
      }
      return toast(d.error || tx('Server refused ({status})', { status: r.status }), true)
    }
  }
  // Menu bar icon for managers: the installers come from this server with its address already inside; the code the icon shows is approved in Paired devices and keys.
  // Biểu tượng thanh menu cho quản lý: gói cài lấy từ máy chủ này, đã có sẵn địa chỉ; mã biểu tượng hiện ra được duyệt ở mục Thiết bị và khoá đã ghép.
  function menubarPart(p) {
    part(p, tx('Menu bar icon'), tx('For admins and managers: who is waiting for an answer, without opening the board. On Mac and Ubuntu it brings Tunnel too, off until an admin turns it on for that computer in Paired devices and keys.'))
    const row = o('div', 'qt-row')
    // one button per system with its one installer; a system that also has Tunnel gets a drop-down, the app first.
    // The old .zip installers are offered only on a server that has no .dmg or .msi (the routes stay for older servers' links)
    // mỗi hệ điều hành một nút với đúng một bộ cài; hệ có thêm Tunnel thì thành menu xổ xuống, app đứng đầu.
    // Bộ cài .zip cũ chỉ hiện khi máy chủ không có .dmg hay .msi (đường tải vẫn giữ cho liên kết của máy chủ cũ)
    const mac = [], windows = []
    // the built macOS app as a disk image when the server has one (drag it into Applications), else the .zip
    // app macOS đã đóng gói dạng ổ đĩa ảo khi máy chủ có (kéo vào Applications), không thì gói .zip
    // the app and Tunnel in one installer (packaging/tunnel/build-pkg.sh) when the server has it; else the app alone, then the tunnel
    // app và Tunnel trong một bộ cài (packaging/tunnel/build-pkg.sh) khi máy chủ có; không thì app riêng, rồi tới đường hầm
    if (snapshot.menubarMacPkg) mac.push(['AI-Worker.pkg', '/install/AI-Worker.pkg', 'AI-Worker.pkg'])
    else {
      if (snapshot.menubarDmg) mac.push(['AI-Worker.dmg', '/menubar/install-mac.dmg', 'AI-Worker.dmg'])
      else mac.push(['AI-Worker-mac.zip', '/menubar/install-mac.zip', 'AI-Worker-mac.zip'])
      if (snapshot.menubarTunnelPkg) mac.push([tx('{file} (Tunnel)', { file: 'AI-Worker-tunnel.pkg' }), '/menubar/install-mac-tunnel.pkg', 'AI-Worker-tunnel.pkg'])
    }
    // Windows: AI Worker.msi when the server has it; only without it the old .zip (a .bat file)
    // Windows: gói AI Worker.msi khi máy chủ có; chỉ khi không có mới dùng gói .zip cũ (file .bat)
    if (snapshot.menubarMsi) windows.push(['AI-Worker.msi', '/menubar/install-windows.msi', 'AI-Worker.msi'])
    else windows.push(['AI-Worker-windows.zip', '/menubar/install-windows.zip', 'AI-Worker-windows.zip'])
    // Ubuntu: the icon with Tunnel, one package for each architecture the server has a tunnel for (packaging/tunnel/build-deb.py);
    // without one, the icon alone
    // Ubuntu: biểu tượng kèm Tunnel, mỗi kiến trúc máy chủ có đường hầm một gói (packaging/tunnel/build-deb.py); không có thì
    // chỉ biểu tượng
    const archName = { amd64: tx('Intel or AMD computer'), arm64: tx('ARM computer') }
    const ubuntu = (snapshot.menubarTunnelDeb || []).map(arch => [archName[arch] + ' (' + arch + ')', '/install/ai-worker_' + arch + '.deb', 'ai-worker_' + arch + '.deb'])
    if (!ubuntu.length) ubuntu.push([tx('Download for Ubuntu (.deb)'), '/menubar/install-ubuntu.deb', 'ai-worker-menubar.deb'])
    const groups = [[tx('Download for macOS'), mac], [tx('Download for Windows'), windows], [tx('Download for Ubuntu (.deb)'), ubuntu]]
    // the browser extension for managers, when packaging/build-extension.sh put it on the server
    // tiện ích trình duyệt cho quản lý, khi packaging/build-extension.sh đã đưa lên máy chủ
    if (snapshot.menubarExtension) groups.push(['', [[tx('Extension for Chrome, Edge'), '/menubar/extension.zip', 'AI-Worker-extension.zip']]])
    const fileLink = (cls, [label, file, name]) => {
      const link = o('a', cls, label)
      link.href = file
      link.download = name
      return link
    }
    for (const [title, list] of groups) {
      // a single file is a plain button named after its system ("Download for macOS"), not after the file
      // một file duy nhất là nút thường mang tên hệ điều hành ("Tải cho macOS"), không phải tên file
      if (list.length === 1) { row.append(fileLink('qt-button', [title || list[0][0], list[0][1], list[0][2]])); continue }
      const menu = o('details', 'qt-menu')
      menu.append(o('summary', 'qt-button', title + ' ▾'))
      const box = o('div', 'qt-menu-list')
      for (const item of list) box.append(fileLink('', item))
      menu.append(box)
      // close it after a pick, and when another menu opens
      // đóng sau khi chọn, và khi mở menu khác
      box.addEventListener('click', () => { menu.open = false })
      menu.addEventListener('toggle', () => {
        if (!menu.open) return
        for (const other of row.querySelectorAll('.qt-menu[open]')) if (other !== menu) other.open = false
        // near the right edge (a phone), open towards the left so the list stays on screen
        // sát mép phải (điện thoại) thì mở về bên trái để menu không lọt ra ngoài màn hình
        box.classList.remove('to-left')
        if (box.getBoundingClientRect().right > document.documentElement.clientWidth - 12) box.classList.add('to-left')
      })
      row.append(menu)
    }
    p.append(row)
    const steps = o('ol', 'qt-steps')
    for (const text of [
      tx('Send the file to the manager. Only install a file downloaded from this page; do not open an installer that came by email, chat or USB, even if the name looks right.'),
      // with the built app the Mac files hold the app itself; without it the .zip holds an installer
      // có app đã dựng thì file cho Mac chứa chính app; không có thì file .zip chứa file cài
      snapshot.menubarMacPkg
        ? tx('macOS: open AI-Worker.pkg and click Continue, then Install; macOS asks for the Mac login password once. It puts the app in Applications with Tunnel, which stays off until an admin turns it on for that computer in Paired devices and keys. Installing a new version over the old one keeps the pairing. If it is blocked the first time: System Settings > Privacy & Security > Open Anyway. To remove it: Settings > Uninstall in the app\'s window.')
        : snapshot.menubarDmg
        ? tx('macOS: open the .zip or .dmg, drag the app into Applications and open it. Updating: first open the window from the menu bar, go to Settings and click Quit, then drag and pick Replace. If it is blocked the first time: System Settings > Privacy & Security > Open Anyway. To remove it: Settings > Uninstall, not dragging it to the Trash, so it also stops starting at login.')
        : tx('macOS: unzip and open the install file inside. If it is blocked the first time: System Settings > Privacy & Security > Open Anyway.'),
      snapshot.menubarMsi
        ? tx('Windows: open AI-Worker.msi and click Install (no admin rights needed). If Windows says "Windows protected your PC", click More info, then Run anyway, only for a file downloaded from this page. Installing a new version over the old one works the same way and keeps the pairing. To remove it: Settings > Apps > AI Worker, or Uninstall in the window\'s Settings. Use the .zip only when the .msi does not install.')
        : tx('Windows: unzip and double-click the .bat file inside.'),
      (snapshot.menubarTunnelDeb || []).length
        ? tx('Ubuntu: pick the file for the computer\'s chip (most laptops and desktops: Intel or AMD), open it with App Center or run sudo apt install ./ai-worker_amd64.deb, then log out and back in. It brings Tunnel too, off until an admin turns it on for that computer in Paired devices and keys; it replaces a separate Tunnel package already installed.')
        : tx('Ubuntu: open the .deb with App Center, or run sudo apt install ./ai-worker-menubar.deb, then log out and back in.'),
      tx('The manager clicks the icon and pairs it with their own account and 6-digit code; nobody needs to approve. A manager without an account: enter the code shown on the icon in Paired devices and keys above.'),
      tx('Within a minute the icon shows how many people are waiting; a click opens the small window.'),
      ...(snapshot.menubarExtension ? [tx('Chrome, Edge: unzip somewhere it will stay (for example Documents), open chrome://extensions (edge://extensions), turn on Developer mode, click Load unpacked and pick the AI-Worker-extension folder. Click the icon, enter this board\'s address and read the 8-digit code to an admin, who approves it in Paired devices and keys above.')] : []),
    ]) steps.append(o('li', '', text))
    p.append(steps)
    p.append(o('small', '', tx('A paired computer sees short names and costs, like a wall screen. Each account may pair 2 computers; deleting the account or ending its sessions removes them.')))
  }

  // Tunnel and the Viewer both set up on the server: staff computers send through Tunnel from anywhere and an admin controls them with the
  // Viewer, so the older ways (View a screen, "any network") stay out of the page. A server without them keeps all of it.
  // Máy chủ đã dựng cả Tunnel lẫn Viewer: máy nhân viên gửi qua Tunnel từ mọi nơi và quản trị điều khiển bằng Viewer, nên các cách cũ (Xem
  // màn hình, "mọi mạng") không hiện trên trang. Máy chủ chưa có chúng thì vẫn giữ đủ.
  function tunnelMode() {
    return !!(snapshot.tunnel && snapshot.tunnel.ready && snapshot.viewerReady)
  }

  function render() {
    const head = o('header', 'qt-head')
    const backLink = o('a', 'qt-button', tx('← Back to board'))
    backLink.href = '/'
    head.append(o('h1', '', tx('Admin')), o('span', '', viewerName), I18n.switcher(), backLink)
    const column = o('div', 'qt-column')
    // the Go receiver is behind: the newest numbers reach the tables more than a minute late (the boards still get them live)
    // bộ nhận Go đang chậm: số mới nhất vào bảng muộn hơn một phút (các bảng vẫn nhận chúng trực tiếp)
    if (snapshot.receiver && snapshot.receiver.behind) {
      column.append(o('div', 'qt-hint', tx('The Go receiver is behind: the newest numbers reached the tables {n} seconds after they were sent, more than a minute. The boards still show them live, and nothing is lost: the tables catch up once this server is less busy. If it lasts, see docs/RECEIVER.md.', { n: snapshot.receiver.waitSeconds })))
    }
    // hours of a send older than what the tables held, left as they were since this server started (board/order.py): the newer numbers stay
    // các giờ của lần gửi cũ hơn thứ bảng đang giữ, được giữ nguyên kể từ khi máy chủ này khởi động (board/order.py): số mới hơn vẫn ở lại
    if (snapshot.olderHours && snapshot.olderHours.hours > 0) {
      column.append(o('div', 'qt-hint', tx('Since this server started, {hours} hours sent by {computers} computers came older than the numbers already kept and were left out: a send that arrived late, or a computer whose clock went back. The newer numbers stay, so nothing is lost. If the count keeps growing, check the clock of those computers.', { hours: snapshot.olderHours.hours, computers: snapshot.olderHours.computers })))
    }
    column.append(accountsSection(), ...(tunnelMode() ? [] : [shareSection()]), tvSection(), computersSection(), silentSection(), updatesSection(), gemmaSection(), ...(snapshot.projectsOn ? [projectsSection()] : []), ...(snapshot.mcpCalls.length ? [mcpCallsSection()] : []), installSection(), locationsSection(), teamSection(), sessionsSection(), ...(snapshot.blocked7d ? [blockedSection()] : []), ...((snapshot.delegations || []).length ? [delegationsSection()] : []), auditSection())
    root.replaceChildren(head, notice, column)
  }

  async function load() {
    const r = await fetch('/admin/data' + (month ? '?month=' + month : ''), { cache: 'no-store', credentials: 'same-origin' })
    if (r.status === 401 || r.status === 403) return location.reload()
    snapshot = await r.json()
    // While typing, with a box open or a key on show, leave it as it is; the next action will redraw.
    // Đang gõ, đang mở hộp hay đang hiện khoá thì giữ nguyên; lần thao tác sau sẽ vẽ lại.
    render()
  }
  // Opened from the QR code on the TV: remove the code from the address bar and open the request straight away; approving is still up to the person.
  // Mở từ mã QR trên TV: bỏ mã khỏi thanh địa chỉ rồi mở luôn yêu cầu; việc duyệt vẫn do người bấm.
  function codeFromLink() {
    const m = /^#pair=(\d{8})$/.exec(location.hash)
    if (!m) return ''
    history.replaceState(null, '', location.pathname)
    return m[1]
  }
  const initialCode = codeFromLink()
  try {
    sessionStorage.removeItem('pair')
  } catch {
    // The browser blocks storage: no harm.
    // Trình duyệt chặn lưu trữ: không sao.
  }
  load().then(() => initialCode && viewTv(initialCode)).catch(() => toast(tx('Could not load the data'), true))
  addEventListener('hashchange', () => {
    const count = codeFromLink()
    if (count && snapshot) viewTv(count)
  })
  setInterval(() => {
    const focused = document.activeElement
    if (newSecret || tvRequest || dialog.open || (focused && /^(INPUT|SELECT)$/.test(focused.tagName))) return
    load().catch(() => toast(tx('Connection lost'), true))
  }, 30000)
})()
