// The pages of the setup window, drawn in the window of the setup shell (github.com/anhle9x/ai-worker-setup-shell). The rules are
// in logic.js; the shell runs install-steps.sh and sends its state as "run" events. The same screens as the Swift window
// (packaging/macos-installer/main.swift), listed in docs/SETUP-WINDOW.md.
// Các trang của cửa sổ cài, vẽ trong cửa sổ của vỏ cài (github.com/anhle9x/ai-worker-setup-shell). Quy tắc nằm ở logic.js; vỏ chạy
// install-steps.sh và gửi trạng thái qua sự kiện "run". Cùng các màn hình với cửa sổ Swift (packaging/macos-installer/main.swift),
// liệt kê trong docs/SETUP-WINDOW.vi.md.
(function () {
  'use strict';
  const L = window.SetupLogic;
  const tauri = window.__TAURI__;
  const call = (cmd, args) => tauri.core.invoke(cmd, args || {});
  const s = L.initial();
  let words = {};
  let showLog = false;
  let probeLines = [];
  let sideJob = '';
  let pageOpened = null;

  const t = (text, params) => L.tx(words, s.lang, text, params);
  const esc = (v) => String(v).replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' })[c]);
  const $ = (id) => document.getElementById(id);

  // ---- small pieces ----
  // ---- các mảnh nhỏ ----
  const tag = (text, color) => `<span class="tag ${color || ''}">${esc(text)}</span>`;
  const spinner = () => '<span class="spin"></span>';
  function choice(id, selected, radio, title, tags, detail, disabled) {
    return `<button class="choice${selected ? ' on' : ''}${disabled ? ' off' : ''}" data-choice="${id}"${disabled ? ' disabled' : ''}>
      <span class="mark ${radio ? 'radio' : 'box'}"></span>
      <span class="body"><span class="title">${esc(title)} ${tags.join(' ')}</span><span class="detail">${esc(detail)}</span></span>
    </button>`;
  }
  const note = (text, buttons) => `<div class="note"><p>${esc(text)}</p><div class="buttons">${buttons}</div></div>`;
  const button = (action, text, disabled) => `<button class="btn" data-action="${action}"${disabled ? ' disabled' : ''}>${esc(text)}</button>`;
  function row(mark, text) {
    const icon = mark === 'running' ? spinner() : `<span class="icon ${mark}"></span>`;
    return `<div class="row ${mark}">${icon}<span>${esc(text)}</span></div>`;
  }
  function logView(text) { return `<pre class="log" id="log">${esc(text)}</pre>`; }
  function details(text) {
    return `<button class="details" data-action="details"><span class="chev${showLog ? ' open' : ''}"></span>${esc(t('Details'))}</button>
      ${showLog ? logView(text) : ''}`;
  }

  // ---- the pages ----
  // ---- các trang ----
  function welcome() {
    return `<div class="head"><h1>${esc(t('Install AI Worker'))}</h1>
      <div class="seg"><button data-lang="en" class="${s.lang === 'en' ? 'on' : ''}">English</button><button data-lang="vi" class="${s.lang === 'vi' ? 'on' : ''}">${VI_NAME}</button></div></div>
      <p>${esc(t('AI Worker helps the whole team use AI with less mess: see who is doing what and what it costs, hand side jobs to other AI assistants, and keep AI from leaking passwords or secret keys.'))}</p>
      <p>${esc(t('It takes about 5 minutes. You only confirm a few things; the installer does the rest.'))}</p>
      ${s.board ? `<p class="muted">${esc(t('Only numbers (sessions, tokens, cost) go to the team board. No chat content, no file names.'))}</p>` : ''}
      <div class="grow"></div><p class="small muted">${esc(t('Version {v}', { v: s.version }))}</p>`;
  }

  function lead() {
    let out = `<h1>${esc(t('Choose the AI Lead'))}</h1>
      <p class="muted">${esc(t('The AI Lead is where you chat and give work. It hands side jobs to the helper assistants you choose at the next step. The installer has already looked for these tools on this computer.'))}</p>`;
    if (!s.probed) return out + `<p>${spinner()} ${esc(t('Looking for AI tools on this computer…'))}</p>`;
    const installed = (here) => (here ? tag(t('installed'), 'green') : tag(t('not installed')));
    const claudeTag = L.claudeSignedIn(s) ? tag(t('signed in'), 'green') : L.claudeHere(s) ? tag(t('not signed in'), 'orange') : tag(t('not installed'));
    out += choice('lead:claude', s.lead === 'claude', true, 'Claude Code', [tag(t('Recommended'), 'green'), claudeTag], t('An AI coding assistant, uses your Claude account.'));
    out += choice('lead:codex', s.lead === 'codex', true, 'Codex', [installed(!!s.codex)], t('Uses your ChatGPT account.'));
    out += choice('lead:cursor', s.lead === 'cursor', true, 'Cursor',
      [s.busy && s.lead === 'cursor' ? tag(t('installing…'), 'orange') : installed(s.cursor)], t('A code editor with AI, uses your Cursor account.'));
    out += missing();
    if (s.sideLog && (s.busy || s.sideFailed)) out += logView(s.sideLog);
    return out;
  }

  // What the chosen Lead still needs, with the buttons that do it
  // Lead đã chọn còn thiếu gì, kèm các nút để làm
  function missing() {
    const working = (text) => `${spinner()} <span>${esc(text)}</span>`;
    const win = s.os === 'windows';
    if (s.lead === 'claude') {
      if (!L.claudeHere(s) && win) {
        // winget installs Anthropic's app; when it cannot, the download page
        // winget cài app của Anthropic; không được thì mở trang tải
        const failed = s.sideFailed === 'desktop';
        return note(s.busy ? t('Claude is not on this computer. The installer is installing Anthropic\'s official app with winget; this can take a few minutes.')
          : failed ? t('Claude could not be installed from here ({why}). Download it from claude.com/download and install it, then come back: the installer notices it.', { why: s.sideLog.trim().split('\n').pop() || 'winget' })
            : t('Claude is not on this computer.'),
        s.busy ? working(t('Downloading and installing Claude…'))
          : (failed || !s.winget ? '' : button('tool:desktop', t('Install Claude'))) + button('claude-page', t('Claude download page'))
            + (failed ? button('probe', t('Look again')) : ''));
      }
      if (!L.claudeHere(s)) {
        return note(t('Claude is not on this computer. The installer downloads Anthropic\'s official app and checks its signature before installing it.'),
          s.busy ? working(t('Downloading and installing Claude…')) : button('tool:desktop', t('Install Claude')));
      }
      if (!L.claudeSignedIn(s)) {
        const appText = win ? 'Claude is on this computer but not signed in. Open the Claude app and sign in, then click the Code tab once (so the app downloads Claude Code). The installer notices by itself.'
          : 'Claude is on this computer but not signed in. Open the Claude app and sign in; the installer notices by itself.';
        return note(s.hasApp ? t(appText)
          : t('Claude Code is on this computer but not signed in. Sign in in the browser; the installer notices by itself.'),
        button('open-claude', s.hasApp ? t('Open the Claude app') : t('Sign in to Claude')) + button('later', t('Later'))
          + (s.claudeOpened ? `${spinner()} <span class="muted">${esc(t('Waiting for you to sign in…'))}</span>` : ''));
      }
    } else if (s.lead === 'codex' && !s.codex && win) {
      return note(t('Codex is not on this computer. The installer uses OpenAI\'s official installer.'), '');
    } else if (s.lead === 'cursor' && !s.cursor && win) {
      return note(t('Cursor is not on this computer. Download it from cursor.com and install it, then come back: the installer notices it.'),
        button('cursor-page', t('Cursor download page')) + button('probe', t('Look again')));
    } else if (s.lead === 'codex' && !s.codex) {
      return note(t('Codex is not on this computer. The installer uses OpenAI\'s official installer.'),
        s.busy ? working(t('Installing Codex…')) : button('tool:codex', t('Install Codex')));
    } else if (s.lead === 'cursor' && !s.cursor) {
      const failed = s.sideFailed === 'cursor';
      return note(failed ? t('Cursor could not be installed from here. Download it from cursor.com, install it, then come back: the installer notices it.')
        : t('Cursor is not on this computer. The installer downloads the official app from cursor.com and checks its signature before installing it.'),
      s.busy ? working(t('Downloading and installing Cursor…'))
        : (failed ? '' : button('tool:cursor', t('Install Cursor'))) + button('cursor-page', t('Cursor download page'))
          + (failed ? button('probe', t('Look again')) : ''));
    }
    return '';
  }

  function account() {
    const service = L.LEADS[s.lead].service;
    const acct = L.leadAccount(s);
    return `<h1>${esc(t('Account'))}</h1>
      <p class="muted">${esc(t('Your {service} account on this computer, and the name shown on the team board.', { service }))}</p>
      <div class="card">${row(acct ? 'done' : 'warn', '')}<div><div class="small muted">${esc(t('{service} account', { service }))}</div>
        <div class="${acct ? 'strong' : ''}">${esc(acct || t('Picked up by itself when you sign in to {service}; nothing to type.', { service }))}</div></div></div>
      <label class="small muted" for="name">${esc(t('Display name'))}</label>
      <input id="name" type="text" value="${esc(s.name)}" class="${L.nameNeedsLook(s) ? 'look' : ''}" spellcheck="false">
      <p class="small orange" id="name-look"${L.nameNeedsLook(s) ? '' : ' hidden'}>${esc(t('Check this name: write your full name, as your team knows you.'))}</p>`;
  }

  function helpersPage() {
    const leadName = L.LEADS[s.lead].name;
    let out = `<h1>${esc(t('Helpers for Lead {lead}', { lead: leadName }))}</h1>
      <p class="muted">${esc(t('{lead} is the Lead: it keeps the main work and hands side jobs to the helpers you tick.', { lead: leadName }))}</p>`;
    for (const h of L.helpers(s.lead)) {
      const [name, detail] = L.HELPERS[h];
      if (h === 'gemma' && s.gemmaWeak) {
        // a computer that cannot run Gemma: not ticked and not tickable, with what it would need
        // máy không chạy nổi Gemma: không tích và không tích được, kèm máy cần gì
        // Ubuntu needs an NVIDIA card where the Mac needs an Apple chip (helpers.sh, gemma_check)
        // Ubuntu cần card NVIDIA, còn Mac cần chip Apple (helpers.sh, gemma_check)
        const needs = s.os === 'linux'
          ? 'Needs at least 32 GB RAM, an NVIDIA graphics card and 25 GB free disk space; this computer falls short.'
          : 'Needs at least 32 GB RAM, an Apple chip and 25 GB free disk space; this computer falls short.';
        out += choice('', false, false, t(name), [tag(t('not for this computer'))], t(needs), true);
      } else {
        const tags = h === 'claude' ? [L.claudeSignedIn(s) ? tag(t('ready'), 'green') : tag(t('needs sign-in'), 'orange')] : [];
        out += choice('help:' + h, !!s.help[h], false, t(name), tags, t(detail));
      }
    }
    if (s.lead !== 'claude') {
      out += `<p class="small muted">${esc(t('Handing jobs from {lead} to these helpers comes in a later version; the installer sets them up now.', { lead: leadName }))}</p>`;
    }
    return out;
  }

  function installPage() {
    const r = s.run || { steps: [], log: '' };
    const shown = r.steps.filter(([id]) => L.stepLabel(s, id, t) !== null);
    const done = shown.filter(([, st]) => st === 'done').length;
    let out = `<h1>${esc(s.installing ? t('Installing') : t('Installed'))}</h1>
      <progress value="${done}" max="${Math.max(shown.length, 1)}"></progress>`;
    for (const [id, st] of shown) out += row(st, L.stepLabel(s, id, t));
    if (r.steps.some(([id]) => id === 'node')) {
      out += `<p class="small muted">${esc(t('The coding tools run last: on a slow network everything above is done first.'))}</p>`;
    }
    return out + details(r.log);
  }

  function locatePage() {
    const app = s.locateName;
    let result = '';
    if (s.locateResult === 'ok') result = row('done', t('Location is on: {app} found the province.', { app }));
    else if (s.locateResult === 'denied') result = row('warn', t('Not allowed. In Location Services, turn on {app}, then try again.', { app }));
    else if (s.locateResult === 'none') result = row('warn', t('Could not find the place. Check that Location Services and Wi-Fi are on, then try again.'));
    return `<h1>${esc(t('Turn on location'))}</h1>
      <p>${esc(t('Your team asks which province this computer is in, to place it on the office map. {app} works out only the nearest province, never the exact position, and sends nothing by itself.', { app }))}</p>
      <h3>${esc(t('1. Turn on Location Services and Wi-Fi'))}</h3>
      <p class="muted">${esc(t('Wi-Fi only needs to be on, not connected: macOS finds the place from the Wi-Fi networks nearby.'))}</p>
      ${button('location-settings', t('Open Location Services'))}
      <h3>${esc(t('2. Allow {app}', { app }))}</h3>
      <p class="muted">${esc(t('macOS asks once, in a box named {app}: click Allow there.', { app }))}</p>
      <div class="buttons">${button('locate', t('Allow location'), s.locating || s.locateResult === 'ok')}
        ${s.locating ? `${spinner()} <span class="muted">${esc(t('Waiting for macOS…'))}</span>` : ''}</div>
      ${result}
      <p class="small muted">${esc(t('You can also do this later: System Settings > Privacy & Security > Location Services, turn on {app}.', { app }))}</p>`;
  }

  function donePage() {
    const r = s.run || { steps: [], log: '', notes: [], manual: [] };
    const leadName = L.LEADS[s.lead].name;
    let out = '';
    if (r.outcome === 'manual') {
      out += `<h1>${esc(t('One more step in the Claude app'))}</h1>
        <p>${esc(t('This computer has the Claude app but the \'claude\' command was not found. Open the Claude app > Code tab (start a new session if needed), then paste these commands into the chat box one at a time, pressing Enter after each:'))}</p>`;
      r.manual.forEach((cmd, i) => {
        out += `<div class="cmd"><span>${i + 1}.</span><code>${esc(cmd)}</code>${button('copy:' + i, t('Copy'))}</div>`;
      });
      out += `<p class="muted">${esc(t('Then type /reload-plugins, then /me.'))}</p>`;
    } else if (r.outcome === 'ok') {
      out += `<h1>${esc(t('Done'))}</h1>` + row('done', t('AI Worker for {lead}', { lead: leadName }));
      if (!s.skipHelpers) out += row('done', t('Helper assistants: {names}', { names: L.chosenHelpers(s, t) }));
      if (s.devTools && r.steps.some(([id]) => id === 'node')) out += row('done', t('Coding tools: Node.js, MCP Playwright, MCP Chrome DevTools'));
      if (r.board) {
        out += row('done', t('{tools} now show on the team board (session counts only)', { tools: r.board }));
        if (r.board.includes('Codex') || r.board.includes('Cursor')) {
          out += `<p class="small muted indent select">${esc(t('To stop it: bash ~/.local/share/ai-worker/connector/install.sh --uninstall'))}</p>`;
        }
      }
      if (r.skills > 0) {
        out += row('done', s.lead === 'claude'
          ? t('Skills installed, such as /make-skill (make a skill from your SOP), /qa-test (web testing), /draw-flow (diagrams). Type / in {lead} to see them all.', { lead: leadName })
          : t('Skills installed, such as /qa-test (web testing), /draw-flow (diagrams). Type / in {lead} to see them all.', { lead: leadName }));
      }
      if (s.lead === 'cursor' && !s.cursorAccount) out += row('warn', t('Sign in to Cursor when you open it the first time'));
      if (!L.claudeSignedIn(s) && (s.lead === 'claude' || s.help.claude)) {
        out += row('warn', t('Sign in to Claude when you have a moment; AI Worker picks it up by itself'));
      }
      out += `<p class="space">${esc(s.lead === 'claude'
        ? t('Open Claude Code (the Code tab in the Claude app) and type /me to see your sessions. If it is already open, type /reload-plugins first.')
        : s.board ? t('Open {lead} as usual; your sessions show on the team board by themselves.', { lead: leadName })
          : t('Open {lead} as usual.', { lead: leadName }))}</p>`;
    } else {
      out += `<h1 class="red"><span class="icon failed"></span> ${esc(t('The install did not succeed'))}</h1>
        <p>${esc(t('Take a screenshot of this window, with the details open, and send it to your admin.'))}</p>`;
    }
    for (const n of r.notes) out += row('warn', n);
    if (r.chrome && r.outcome !== 'failed') {
      out += note(t('Google Chrome is not on this computer: the web testing skill needs it.'), button('chrome', t('Download Chrome')));
    }
    if (r.codex) out += chatGPT();
    return out + details(r.log);
  }

  function chatGPT() {
    if (s.codexSignIn === 'ok') return row('done', t('ChatGPT is signed in.'));
    if (s.codexSignIn === 'waiting') {
      return `<div class="row">${spinner()}<span>${esc(t('Waiting for you to sign in in the browser…'))}
        <br><span class="small muted">${esc(t('The browser has opened OpenAI\'s sign-in page. Sign in to ChatGPT there, then come back here.'))}</span></span></div>`;
    }
    return `<div class="space">${button('codex-login', t('Sign in to ChatGPT'))}
      ${s.codexSignIn === 'failed' ? `<p class="small muted">${esc(t('Sign-in not finished. You can try again, or later: open Terminal and type codex login.'))}</p>` : ''}</div>`;
  }

  const VI_NAME = 'Tiếng Việt'; // i18n-allow
  const TITLES = { welcome: 'Introduction', lead: 'AI Lead', account: 'Account', helpers: 'Helper assistants', install: 'Installation', locate: 'Location', done: 'Done' };
  const PAGES = { welcome, lead, account, helpers: helpersPage, install: installPage, locate: locatePage, done: donePage };

  // ---- drawing ----
  // ---- vẽ ----
  function render() {
    const list = L.pages(s);
    const current = list.indexOf(s.page);
    $('steps').innerHTML = list.map((p, i) =>
      `<li class="${i === current ? 'now' : i < current ? 'past' : ''}"><span class="dot"></span>${esc(t(TITLES[p]))}</li>`).join('');
    const main = $('page');
    const keep = main.scrollTop;
    main.innerHTML = PAGES[s.page]();
    main.className = 'page page-' + s.page;
    main.scrollTop = keep;
    const log = $('log');
    if (log) log.scrollTop = log.scrollHeight;
    let bar = '';
    const go = L.mainButton(s);
    const ok = L.canContinue(s);
    if (s.page === 'done') {
      if (L.opensPage(s)) {
        bar += `<label class="check"><input type="checkbox" id="open-page"${s.openPage ? ' checked' : ''}> ${esc(t('Open My sessions when closing'))}</label>`;
      }
    } else if (s.page !== 'welcome' && s.page !== 'install' && s.page !== 'locate') {
      bar += `<span class="grow"></span><button class="btn" data-action="back"${s.busy ? ' disabled' : ''}>${esc(t('Go Back'))}</button>`;
    }
    if (!bar.includes('grow')) bar += '<span class="grow"></span>';
    bar += `<button class="btn primary" data-action="next" id="next"${ok ? '' : ' disabled'}>${esc(t(go.text))}</button>`;
    $('bar').innerHTML = bar;
    document.documentElement.lang = s.lang;
    if (s.auto) autoStep();
  }

  // ---- tests: AIW_SETUP_AUTO=1 clicks through by itself and writes what it sees to AIW_SETUP_LOG ----
  // ---- bài thử: AIW_SETUP_AUTO=1 tự bấm qua và ghi những gì thấy vào AIW_SETUP_LOG ----
  let autoSeen = '';
  function say(line) { call('log', { line }).catch(() => {}); }
  function autoStep() {
    const go = L.mainButton(s);
    const ok = L.canContinue(s);
    const seen = s.page + '|' + ok + '|' + s.probed;
    if (seen === autoSeen) return;
    autoSeen = seen;
    if (!s.probed) return;
    say('page=' + s.page + ' button=' + t(go.text) + ' enabled=' + ok);
    if (s.page === 'lead' && !L.leadHere(s)) { say('lead missing: ' + s.lead); return; }
    if (s.page === 'lead' && !L.claudeSignedIn(s) && s.lead === 'claude') { setTimeout(() => act('later'), 300); return; }
    if (s.page === 'helpers') {
      // nothing large is downloaded in a test
      // bài thử không tải gì lớn
      for (const h of Object.keys(s.help)) s.help[h] = false;
    }
    if (s.page === 'done') { say('done'); setTimeout(() => call('quit'), 300); return; }
    if (ok) setTimeout(() => act('next'), 300);
  }

  // ---- actions ----
  // ---- hành động ----
  function probe(quiet) {
    if (!quiet) s.busy = true;
    probeLines = [];
    render();
    call('steps', { job: quiet ? 'probe-quiet' : 'probe', command: 'probe', env: { AI_WORKER_LANG: s.lang } });
  }

  function installTool(command) {
    s.busy = true;
    s.sideLog = '';
    s.sideFailed = '';
    sideJob = command;
    render();
    call('steps', { job: 'tool', command, env: { AI_WORKER_LANG: s.lang } });
  }

  function openClaude() {
    s.claudeOpened = true;
    if (s.hasApp && s.os === 'windows') call('steps', { job: 'claude-app', command: 'claude-app', env: {} });
    else if (s.hasApp) call('open', { target: '', app: 'Claude' });
    // only the claude command: it signs in through the browser
    // chỉ có lệnh claude: nó đăng nhập qua trình duyệt
    else if (s.claude) call('exec', { job: 'claude-login', program: s.claude, args: ['auth', 'login', '--claudeai'] });
    render();
  }

  async function goTo(page) {
    s.page = page;
    if (page === 'locate') {
      // the name macOS shows in its Allow box: the location app's own CFBundleName
      // tên macOS hiện trong hộp Allow: CFBundleName của chính app định vị
      s.locateName = await call('app_name', { appPath: s.run.locate });
    }
    if (page === 'install') {
      s.installing = true;
      s.run = null;
      call('guard_close', { on: true });
      call('install', { env: L.installEnv(s) });
    }
    render();
  }

  async function finish() {
    const r = s.run || {};
    if (s.page === 'done' && s.openPage && L.opensPage(s)) {
      // Linux goes through install-steps.sh open-page (serve.py, for the snap Firefox); wait for it, at most 20 s, before quitting
      // Linux đi qua install-steps.sh open-page (serve.py, cho Firefox bản snap); chờ nó, tối đa 20 giây, rồi mới thoát
      if (s.os === 'linux') {
        await new Promise((done) => {
          pageOpened = done;
          setTimeout(done, 20000);
          call('steps', { job: 'open-page', command: 'open-page', env: { AI_WORKER_PAGE: r.page } });
        });
      } else await call('open', { target: r.page });
    }
    await call('quit');
  }

  function act(action) {
    const [what, arg] = action.split(':');
    switch (what) {
      case 'next': {
        const go = L.mainButton(s);
        if (go.to) goTo(go.to);
        else finish();
        break;
      }
      case 'back': {
        const list = L.pages(s);
        const i = list.indexOf(s.page);
        if (i > 0) goTo(list[i - 1]);
        break;
      }
      case 'later': goTo(L.mainButton(s).to); break;
      case 'tool': installTool(arg); break;
      case 'probe': probe(false); break;
      case 'open-claude': openClaude(); break;
      case 'cursor-page': call('open', { target: 'https://cursor.com/download' }); break;
      case 'claude-page': call('open', { target: 'https://claude.com/download' }); break;
      case 'chrome': call('open', { target: 'https://www.google.com/chrome/' }); break;
      case 'location-settings':
        call('open', { target: 'x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension?Privacy_LocationServices' });
        break;
      case 'locate': locate(); break;
      case 'codex-login':
        s.codexSignIn = 'waiting';
        call('exec', { job: 'codex-login', program: s.run.codex, args: ['login'] }).catch(() => { s.codexSignIn = 'failed'; render(); });
        render();
        break;
      case 'copy': call('copy', { text: s.run.manual[Number(arg)] }); break;
      case 'details': showLog = !showLog; render(); break;
      case 'quit': call('quit'); break;
      case 'keep': $('dialog').hidden = true; break;
    }
  }

  async function locate() {
    if (!s.run || !s.run.locate || s.locating) return;
    s.locating = true;
    s.locateResult = '';
    render();
    let answer = '';
    try { answer = await call('locate', { appPath: s.run.locate }); } catch (e) { answer = ''; }
    s.locating = false;
    s.locateResult = L.locateAnswer(answer);
    render();
  }

  function choose(id) {
    const [what, arg] = id.split(':');
    if (what === 'lead') {
      s.lead = arg;
      s.sideFailed = '';
    } else if (what === 'help') {
      s.help[arg] = !s.help[arg];
    }
    render();
  }

  function setLanguage(lang) {
    s.lang = lang;
    call('set_title', { title: t('Install AI Worker') });
    render();
  }

  // ---- events from the shell ----
  // ---- sự kiện từ vỏ ----
  async function listen() {
    const on = tauri.event.listen;
    await on('run', (e) => {
      s.run = e.payload;
      if (s.auto && !e.payload.running) say('outcome=' + e.payload.outcome + ' steps=' + e.payload.steps.map(([id, st]) => id + ':' + st).join(','));
      if (!e.payload.running) {
        s.installing = false;
        call('guard_close', { on: false });
        if (e.payload.outcome === 'failed') showLog = true;
      }
      render();
    });
    await on('job-line', (e) => {
      const { job, line } = e.payload;
      if (job.startsWith('probe')) probeLines.push(line);
      else if (job === 'tool') { s.sideLog += line + '\n'; render(); }
    });
    await on('job-end', (e) => {
      const { job, status } = e.payload;
      if (job.startsWith('probe')) {
        L.takeProbe(s, probeLines);
        if (job === 'probe') s.busy = false;
        render();
      } else if (job === 'open-page') {
        if (pageOpened) pageOpened();
      } else if (job === 'tool') {
        s.busy = false;
        if (status !== 0) s.sideFailed = sideJob;
        probe(false);
      } else if (job === 'codex-login') {
        s.codexSignIn = status === 0 ? 'ok' : 'failed';
        render();
      }
    });
    // closing in the middle of the install would leave a half-copied plugin: ask first
    // đóng giữa lúc cài sẽ để lại plugin chép dở: hỏi trước
    await on('close-requested', () => {
      $('dialog-text').textContent = t('The install is still running. Quit anyway?');
      $('dialog-buttons').innerHTML = button('keep', t('Keep installing')) + button('quit', t('Quit'));
      $('dialog').hidden = false;
    });
  }

  document.addEventListener('click', (e) => {
    const lang = e.target.closest('[data-lang]');
    if (lang) return setLanguage(lang.dataset.lang);
    const c = e.target.closest('[data-choice]');
    if (c && c.dataset.choice && !c.disabled) return choose(c.dataset.choice);
    const a = e.target.closest('[data-action]');
    if (a && !a.disabled) act(a.dataset.action);
  });
  document.addEventListener('input', (e) => {
    if (e.target.id === 'name') {
      // no full redraw while typing, so the cursor stays where it is
      // không vẽ lại cả trang khi đang gõ, để con trỏ đứng yên
      s.name = e.target.value;
      const look = L.nameNeedsLook(s);
      e.target.classList.toggle('look', look);
      $('name-look').hidden = !look;
      $('next').disabled = !L.canContinue(s);
    }
  });
  document.addEventListener('change', (e) => {
    if (e.target.id === 'open-page') s.openPage = e.target.checked;
  });
  document.addEventListener('keydown', (e) => {
    if (e.key === 'Enter' && !$('next').disabled && e.target.tagName !== 'BUTTON') act('next');
  });

  // while Claude is chosen but not signed in, look again every few seconds: no Check again button
  // khi chọn Claude mà chưa đăng nhập, xem lại vài giây một lần: không có nút Kiểm tra lại
  setInterval(() => {
    if (s.page === 'lead' && s.lead === 'claude' && L.claudeHere(s) && !L.claudeSignedIn(s) && !s.busy) probe(true);
  }, 3000);

  (async function start() {
    const info = await call('info');
    s.lang = info.language;
    s.version = info.version;
    s.auto = !!info.auto;
    try { words = await (await fetch('setup-strings.vi.json')).json(); } catch (e) { words = {}; }
    await listen();
    call('set_title', { title: t('Install AI Worker') });
    render();
    probe(false);
  })();
})();
