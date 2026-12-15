// Checks the rules of the setup window's pages (packaging/setup-ui/logic.js) with Node, no window: the same rules as the Swift
// window (packaging/macos-installer/main.swift). run_cases.py runs it; alone: node tests/setup-window/check-ui.js
// Kiểm các quy tắc của trang cửa sổ cài (packaging/setup-ui/logic.js) bằng Node, không cần cửa sổ: cùng quy tắc với cửa sổ Swift
// (packaging/macos-installer/main.swift). run_cases.py chạy nó; chạy riêng: node tests/setup-window/check-ui.js
'use strict';
const assert = require('assert');
const path = require('path');
const L = require(path.join(__dirname, '..', '..', 'packaging', 'setup-ui', 'logic.js'));
const words = require(path.join(__dirname, '..', '..', 'packaging', 'setup-strings.vi.json'));

let passed = 0;
function check(name, fn) {
  try {
    fn();
    passed++;
  } catch (e) {
    console.log('FAIL  ' + name + '\n      ' + e.message);
    process.exitCode = 1;
  }
}
const en = (text, params) => L.tx(words, 'en', text, params);
const probe = (lines) => L.takeProbe(L.initial(), lines);

check('words: Vietnamese when vi, the English key otherwise, {names} filled in', () => {
  assert.strictEqual(L.tx(words, 'vi', 'Start'), words.Start);
  assert.strictEqual(L.tx(words, 'en', 'Start'), 'Start');
  assert.strictEqual(L.tx(words, 'vi', 'not a key'), 'not a key');
  assert.strictEqual(en('AI Worker for {lead}', { lead: 'Codex' }), 'AI Worker for Codex');
  assert.ok(!L.tx(words, 'vi', 'AI Worker for {lead}', { lead: 'Codex' }).includes('{lead}'));
});

check('the probe: key=value lines, the full name first, Claude ticked as a helper only when it is here', () => {
  const s = probe(['claude=/usr/local/bin/claude', 'account=an@example.com', 'fullname=Nguyen Van An', 'login=an', 'board=1', 'noise']);
  assert.strictEqual(s.name, 'Nguyen Van An');
  assert.strictEqual(s.board, true);
  assert.strictEqual(s.help.claude, true);
  assert.strictEqual(L.claudeSignedIn(s), true);
  const t = probe(['login=an.nguyen']);
  assert.strictEqual(t.name, 'an.nguyen');
  assert.strictEqual(t.help.claude, false);
  assert.strictEqual(L.nameNeedsLook(t), true);
});

check('a later probe does not overwrite the name the person typed', () => {
  const s = probe(['fullname=An Nguyen']);
  s.name = 'Nguyen Van An';
  L.takeProbe(s, ['fullname=An Nguyen', 'account=an@example.com']);
  assert.strictEqual(s.name, 'Nguyen Van An');
});

check('a weak computer gets no Gemma', () => {
  assert.strictEqual(probe(['gemma=weak']).help.gemma, false);
  assert.strictEqual(probe([]).help.gemma, true);
});

check('pages: account only when asked and no name yet, helpers unless skipped, location when wanted', () => {
  assert.deepStrictEqual(L.pages(probe([])), ['welcome', 'lead', 'helpers', 'install', 'done']);
  assert.deepStrictEqual(L.pages(probe(['askname=1', 'locate=1'])), ['welcome', 'lead', 'account', 'helpers', 'install', 'locate', 'done']);
  assert.deepStrictEqual(L.pages(probe(['askname=1', 'hasname=1', 'skiphelpers=1'])), ['welcome', 'lead', 'install', 'done']);
});

check('the Lead must be here before going on; its account', () => {
  const s = probe(['codex=/opt/codex', 'codexaccount=a@example.com']);
  s.page = 'lead';
  assert.strictEqual(L.canContinue(s), false);
  s.lead = 'codex';
  assert.strictEqual(L.canContinue(s), true);
  assert.strictEqual(L.leadAccount(s), '');
  L.takeProbe(s, ['codex=/opt/codex', 'codexin=1', 'codexaccount=a@example.com']);
  assert.strictEqual(L.leadAccount(s), 'a@example.com');
  s.busy = true;
  assert.strictEqual(L.canContinue(s), false);
});

check('helpers never include the Lead', () => {
  for (const lead of Object.keys(L.LEADS)) assert.ok(!L.helpers(lead).includes(lead), lead);
  const s = probe([]);
  s.help = { codex: false, claude: false, gemma: false, gemini: false };
  assert.strictEqual(L.chosenHelpers(s, en), 'none chosen');
  s.help.gemma = true;
  assert.strictEqual(L.chosenHelpers(s, en), 'Gemma (runs on this computer)');
});

check('the board shows the tools that are here and are not the Lead', () => {
  const s = probe(['claude=/c', 'codex=/x', 'cursor=1']);
  assert.strictEqual(L.others(s), '');
  L.takeProbe(s, ['claude=/c', 'codex=/x', 'cursor=1', 'board=1']);
  assert.strictEqual(L.others(s), 'Codex, Cursor');
  s.lead = 'codex';
  assert.strictEqual(L.others(s), 'Claude Code, Cursor');
});

check('step names: the quick steps are not shown', () => {
  const s = probe([]);
  for (const id of ['name', 'copy', 'network', 'unknown']) assert.strictEqual(L.stepLabel(s, id, en), null, id);
  assert.strictEqual(L.stepLabel(s, 'lead', en), 'AI Worker for Claude Code');
  assert.strictEqual(L.stepLabel(s, 'tunnel', en), 'Tunnel and remote support (asks for the admin password)');
});

check('the main button: Start, Continue, Install before the install, Continue to location or Done, Close', () => {
  const s = probe(['locate=1']);
  s.page = 'welcome';
  assert.deepStrictEqual(L.mainButton(s), { text: 'Start', to: 'lead' });
  s.page = 'lead';
  assert.deepStrictEqual(L.mainButton(s), { text: 'Continue', to: 'helpers' });
  s.page = 'helpers';
  assert.deepStrictEqual(L.mainButton(s), { text: 'Install', to: 'install' });
  s.page = 'install';
  s.run = { outcome: 'ok', locate: '/Applications/AI Worker Locate.app' };
  assert.strictEqual(L.mainButton(s).to, 'locate');
  s.run.outcome = 'failed';
  assert.strictEqual(L.mainButton(s).to, 'done');
  s.run = { outcome: 'ok', locate: '' };
  assert.strictEqual(L.mainButton(s).to, 'done');
  s.page = 'done';
  assert.deepStrictEqual(L.mainButton(s), { text: 'Close', to: null });
  for (const p of ['Start', 'Continue', 'Install', 'Close']) assert.ok(words[p], p + ' has Vietnamese');
});

check('the answers go to install-steps.sh as environment; Codex as the Lead is never its own helper', () => {
  const s = probe(['fullname=An Nguyen']);
  s.lang = 'vi';
  s.name = '  Nguyen Van An ';
  assert.deepStrictEqual(L.installEnv(s), {
    AI_WORKER_LANG: 'vi', AI_WORKER_LEAD: 'claude', AI_WORKER_NAME: 'Nguyen Van An', AI_WORKER_CODEX: 'y',
    AI_WORKER_GEMMA: 'y', AI_WORKER_GEMINI: 'n', AI_WORKER_DEVTOOLS: 'y',
  });
  s.lead = 'codex';
  assert.strictEqual(L.installEnv(s).AI_WORKER_CODEX, 'n');
  assert.strictEqual(L.installEnv(probe(['devtools=0'])).AI_WORKER_DEVTOOLS, 'n');
});

check('on Windows: a missing Codex does not stop the Lead page, winget is seen, the Windows steps have names', () => {
  const s = probe(['os=windows\r', 'winget=1\r', 'askname=1\r', 'fullname=\r', 'login=an\r']);
  assert.strictEqual(s.askName, true);
  assert.strictEqual(s.name, 'an');
  assert.strictEqual(s.os, 'windows');
  assert.strictEqual(s.winget, true);
  s.lead = 'codex';
  assert.strictEqual(L.leadHere(s), true);
  s.lead = 'cursor';
  assert.strictEqual(L.leadHere(s), false);
  const t = (x) => x;
  assert.strictEqual(L.stepLabel(s, 'plugin', t), 'Add AI Worker to Claude Code');
  assert.strictEqual(L.stepLabel(s, 'devtools', t), 'Coding tools: Node.js, MCP Playwright, MCP Chrome DevTools');
  assert.strictEqual(L.stepLabel(s, 'viewer', t), 'Remote support (Windows asks for admin rights)');
  assert.strictEqual(L.stepLabel(s, 'copy', t), null);
  assert.ok(!L.pages(s).includes('locate'));
  const mac = probe(['os=mac']);
  mac.lead = 'codex';
  assert.strictEqual(L.leadHere(mac), false);
  assert.strictEqual(L.stepLabel(mac, 'viewer', t), 'Remote support (asks for the admin password)');
  for (const w of ['Add AI Worker to Claude Code', 'Remote support (Windows asks for admin rights)', 'Claude download page']) assert.ok(words[w], w + ' has Vietnamese');
});

check('the location app answers ok, denied or none', () => {
  assert.strictEqual(L.locateAnswer('province=Ha Noi\n'), 'ok');
  assert.strictEqual(L.locateAnswer('denied'), 'denied');
  assert.strictEqual(L.locateAnswer(''), 'none');
});

check('Close opens the office page after a good install on every system (Linux through open-page and serve.py)', () => {
  const s = probe([]);
  s.run = { outcome: 'ok', page: '/home/a/.local/share/ai-worker/index.html' };
  for (const os of ['mac', 'windows', 'linux']) { s.os = os; assert.strictEqual(L.opensPage(s), true, os); }
  s.run.outcome = 'failed';
  assert.strictEqual(L.opensPage(s), false);
});

console.log((process.exitCode ? 'FAIL' : 'ok  ') + '  setup-ui/logic.js: ' + passed + ' checks passed');
