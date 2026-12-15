// The rules of the setup window, with no screen: which pages show, what a step is called, when the main button works. The page
// (app.js) draws from them; tests/setup-window/check-ui.js runs them with Node. The same rules as the Installer class of
// packaging/macos-installer/main.swift; the screens are in docs/SETUP-WINDOW.md.
// Các quy tắc của cửa sổ cài, không cần màn hình: trang nào hiện, một bước tên gì, khi nào nút chính bấm được. Trang (app.js) vẽ
// theo chúng; tests/setup-window/check-ui.js chạy chúng bằng Node. Cùng quy tắc với lớp Installer trong
// packaging/macos-installer/main.swift; các màn hình ghi trong docs/SETUP-WINDOW.vi.md.
(function (root) {
  'use strict';

  // The words: Vietnamese from setup-strings.vi.json when the language is vi, the English key otherwise; {name} filled in
  // Chữ: tiếng Việt lấy từ setup-strings.vi.json khi ngôn ngữ là vi, không thì chính khoá tiếng Anh; điền các chỗ {tên}
  function tx(words, lang, text, params) {
    let out = lang === 'vi' && words && Object.prototype.hasOwnProperty.call(words, text) ? words[text] : text;
    for (const k of Object.keys(params || {})) out = out.split('{' + k + '}').join(String(params[k]));
    return out;
  }

  const LEADS = {
    claude: { name: 'Claude Code', service: 'Claude' },
    codex: { name: 'Codex', service: 'ChatGPT' },
    cursor: { name: 'Cursor', service: 'Cursor' },
  };

  // The state before the probe has answered
  // Trạng thái trước khi bước dò trả lời
  function initial() {
    return {
      page: 'welcome', lang: 'en', version: '', os: '', auto: false, winget: false,
      probed: false, claude: '', hasApp: false, account: '', codex: '', codexIn: false, codexAccount: '',
      cursor: false, cursorAccount: '', fullName: '', login: '', askName: false, hasName: false, board: false,
      devTools: true, skipHelpers: false, wantsLocate: false, gemmaWeak: false,
      lead: 'claude', name: '', help: { codex: true, claude: true, gemma: true, gemini: false },
      busy: false, sideLog: '', sideFailed: '', claudeOpened: false,
      installing: false, run: null, codexSignIn: 'idle', openPage: true, locateResult: '', locating: false, locateName: 'AI Worker',
    };
  }

  // The answer of "install-steps.sh probe" (key=value lines) into the state; the first answer also fills the name
  // Câu trả lời của "install-steps.sh probe" (các dòng khoá=giá trị) vào trạng thái; lần đầu còn điền tên
  function takeProbe(s, lines) {
    const found = {};
    for (const raw of lines) {
      // a Windows line may keep its \r
      // dòng của Windows có thể còn \r
      const l = raw.replace(/\r$/, '');
      const eq = l.indexOf('=');
      if (eq > 0) found[l.slice(0, eq)] = l.slice(eq + 1);
    }
    const first = !s.probed;
    s.os = found.os || s.os;
    s.winget = found.winget === '1';
    s.claude = found.claude || '';
    s.hasApp = found.app === '1';
    s.account = found.account || '';
    s.codex = found.codex || '';
    s.codexIn = found.codexin === '1';
    s.codexAccount = found.codexaccount || '';
    s.cursor = found.cursor === '1';
    s.cursorAccount = found.cursoraccount || '';
    s.fullName = found.fullname || '';
    s.login = found.login || '';
    s.askName = found.askname === '1';
    s.hasName = found.hasname === '1';
    s.board = found.board === '1';
    s.devTools = found.devtools !== '0';
    s.skipHelpers = found.skiphelpers === '1';
    s.wantsLocate = found.locate === '1';
    s.gemmaWeak = found.gemma === 'weak';
    if (s.gemmaWeak) s.help.gemma = false;
    if (first) {
      // the full name of the computer's account, never the computer's name; the person can change it
      // tên đầy đủ của tài khoản máy, không bao giờ là tên máy tính; người dùng sửa được
      s.name = s.fullName || s.login;
      s.help.claude = claudeHere(s);
    }
    s.probed = true;
    return s;
  }

  function claudeHere(s) { return !!s.claude || s.hasApp; }
  function claudeSignedIn(s) { return !!s.account; }

  function pages(s) {
    const out = ['welcome', 'lead'];
    if (s.askName && !s.hasName) out.push('account');
    if (!s.skipHelpers) out.push('helpers');
    out.push('install');
    if (s.wantsLocate) out.push('locate');
    out.push('done');
    return out;
  }

  // Whether the chosen Lead is on this computer: without it, the install cannot go on
  // Lead đã chọn có trên máy chưa: chưa có thì chưa cài tiếp được
  function leadHere(s) {
    // on Windows a missing Codex is installed at the helpers step, with OpenAI's official installer
    // trên Windows, Codex còn thiếu được cài ở bước trợ lý, bằng bộ cài chính thức của OpenAI
    if (s.lead === 'codex' && s.os === 'windows') return true;
    return s.lead === 'claude' ? claudeHere(s) : s.lead === 'codex' ? !!s.codex : s.cursor;
  }

  function leadAccount(s) {
    return s.lead === 'claude' ? s.account : s.lead === 'codex' ? (s.codexIn ? s.codexAccount : '') : s.cursorAccount;
  }

  // The helpers offered for this Lead: never the Lead itself
  // Các trợ lý cho Lead này: không bao giờ có chính Lead
  function helpers(lead) {
    return { claude: ['codex', 'gemma', 'gemini'], codex: ['claude', 'gemma', 'gemini'], cursor: ['claude', 'codex', 'gemma', 'gemini'] }[lead];
  }

  const HELPERS = {
    codex: ['ChatGPT (Codex)', 'Reviews code and finds bugs. You sign in to ChatGPT at the last step.'],
    claude: ['Claude Code', 'Writes and fixes long code, challenges plans.'],
    gemma: ['Gemma (runs on this computer)', 'Handles sensitive data, which never leaves this computer. About 17 GB, downloaded in the background.'],
    gemini: ['Gemini (Antigravity)', 'Web research, with your own Google account.'],
  };

  function chosenHelpers(s, t) {
    const names = helpers(s.lead).filter((h) => s.help[h]).map((h) => t(HELPERS[h][0]));
    return names.length ? names.join(', ') : t('none chosen');
  }

  // Codex and Cursor on this computer that are not the Lead, and Claude Code when it is not: shown on the board (as install-steps.sh)
  // Codex và Cursor có trên máy mà không phải Lead, và Claude Code khi nó không phải Lead: hiện lên bảng (như install-steps.sh)
  function others(s) {
    if (!s.board) return '';
    const out = [];
    if (s.lead !== 'claude' && s.claude) out.push('Claude Code');
    if (s.lead !== 'codex' && s.codex) out.push('Codex');
    if (s.lead !== 'cursor' && s.cursor) out.push('Cursor');
    return out.join(', ');
  }

  // The display name needs a second look: empty, or only the login name of the computer (an.nguyen)
  // Tên hiển thị cần xem lại: trống, hoặc chỉ là tên đăng nhập của máy (an.nguyen)
  function nameNeedsLook(s) {
    const n = s.name.trim();
    return !n || n === s.login || !n.includes(' ');
  }

  // What a step is called on the Installing screen; null for the quick ones that are not shown (name, copy, network)
  // Tên một bước trên màn Đang cài; null với các bước nhanh không hiện (tên, chép, mạng)
  function stepLabel(s, id, t) {
    const lead = LEADS[s.lead].name;
    switch (id) {
      case 'lead': return t('AI Worker for {lead}', { lead });
      case 'skills': return t('Skills');
      case 'helpers': return t('Helper assistants: {names}', { names: chosenHelpers(s, t) });
      case 'board': return t('Show {tools} on the team board', { tools: others(s) });
      case 'node': return t('Node.js (for the coding tools)');
      case 'playwright': return t('MCP Playwright (web testing)');
      case 'chromedevtools': return t('MCP Chrome DevTools (console, network)');
      case 'locate': return t('Install the location app');
      case 'menubar': return t('Menu bar app (Share my screen)');
      case 'plugin': return t('Add AI Worker to Claude Code');
      case 'devtools': return t('Coding tools: Node.js, MCP Playwright, MCP Chrome DevTools');
      case 'viewer': return s.os === 'windows' ? t('Remote support (Windows asks for admin rights)') : t('Remote support (asks for the admin password)');
      case 'tunnel': return t('Tunnel and remote support (asks for the admin password)');
      default: return null;
    }
  }

  function canContinue(s) {
    switch (s.page) {
      case 'lead': return s.probed && !s.busy && leadHere(s);
      case 'account': return !!s.name.trim();
      case 'install': return !s.installing;
      case 'locate': return !s.locating;
      default: return !s.busy;
    }
  }

  // The main button: its words, and the page it goes to
  // Nút chính: chữ trên nút, và trang nó dẫn tới
  function mainButton(s) {
    const list = pages(s);
    if (s.page === 'done') return { text: 'Close', to: null };
    if (s.page === 'install') {
      const outcome = s.run && s.run.outcome;
      return { text: 'Continue', to: outcome !== 'failed' && s.run && s.run.locate ? 'locate' : 'done' };
    }
    if (s.page === 'locate') return { text: 'Continue', to: 'done' };
    const next = list[list.indexOf(s.page) + 1];
    let text = 'Continue';
    if (s.page === 'welcome') text = 'Start';
    else if (next === 'install') text = 'Install';
    return { text, to: next };
  }

  // The answers, as the environment of "install-steps.sh install"
  // Các câu trả lời, thành biến môi trường của "install-steps.sh install"
  function installEnv(s) {
    const yn = (b) => (b ? 'y' : 'n');
    return {
      AI_WORKER_LANG: s.lang, AI_WORKER_LEAD: s.lead, AI_WORKER_NAME: s.name.trim(),
      AI_WORKER_CODEX: s.lead === 'codex' ? 'n' : yn(s.help.codex), AI_WORKER_GEMMA: yn(s.help.gemma),
      AI_WORKER_GEMINI: yn(s.help.gemini), AI_WORKER_DEVTOOLS: yn(s.devTools),
    };
  }

  // Whether Close may open the office page: after a good install that named it
  // Bấm Đóng có được mở trang văn phòng không: sau khi cài xong tốt và có báo trang
  function opensPage(s) {
    return !!(s.run && s.run.outcome === 'ok' && s.run.page);
  }

  // The answer of the location app: ok, denied or none
  // Câu trả lời của app định vị: ok, denied hoặc none
  function locateAnswer(text) {
    return text.includes('province=') ? 'ok' : text.includes('denied') ? 'denied' : 'none';
  }

  const api = { tx, LEADS, HELPERS, initial, takeProbe, claudeHere, claudeSignedIn, pages, leadHere, leadAccount, helpers,
    chosenHelpers, others, nameNeedsLook, stepLabel, canContinue, mainButton, installEnv, opensPage, locateAnswer };
  if (typeof module === 'object' && module.exports) module.exports = api;
  else root.SetupLogic = api;
})(this);
