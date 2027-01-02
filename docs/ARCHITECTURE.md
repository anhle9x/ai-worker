[Tiếng Việt](ARCHITECTURE.vi.md) | English <!-- i18n-allow -->

# Architecture and specification

What AI Worker must do, how its parts fit together and why it is built this way. For installing and running it, see [INSTALL.md](INSTALL.md) and [OPERATIONS.md](OPERATIONS.md).

The code is the final authority: if this document and the code disagree, the code shows what runs today, and the document should be corrected.

## 1. Specification

### Goal

Let a team see how Claude and the AI assistants are used, across all staff computers, without collecting what people actually write, and share one set of skills and rules.

### Not in scope

- Reading chat content, questions, answers, file names or project names.
- Tracking the Chat tab of the Claude app, which has no plugins.
- Tokens and cost of Codex, Cursor and Gemini CLI: their hooks do not hand them over, and reading them would mean reading the session logs, which hold the chat.
- Stopping someone who holds the install package from enrolling a new computer under a false name: the package carries one shared send key. A computer that already has its own key cannot be sent for, and `SHARED_KEY_MODE` can close enrolling (see [Known limits](#6-known-limits)).

### Who uses it

| Person | Uses | Can do |
|---|---|---|
| Staff member | Plugin on their computer | See their own sessions, get updates, send work to assistants |
| Admin | Team board, `/admin` | Everything below, plus accounts, locations, Team plan CSV, paired devices and keys, the log |
| Viewer | Team board, `/board` | See numbers with names, emails and internal IPs; change nothing |
| Wall screen | Team board on a TV | See numbers with shortened names; no emails or internal IPs |
| Manager | Menu bar icon, browser extension | See who is waiting or working, quota and cost today without opening the board, with the wall screen's data; see [menu-bar-spec.md](menu-bar-spec.md) and [chrome-extension-spec.md](chrome-extension-spec.md) |
| Person with an AI tool | Claude Code, Codex CLI, Cursor, Gemini CLI or another tool that speaks MCP, with a key an admin approved | Ask the board in their own words. The tool reads the wall screen's data as text, or team and office totals only when the admin chose that; see [INSTALL.md](INSTALL.md) |
| Person in a Telegram chat | Telegram on a phone or a computer, in a private chat an admin approved; only when the server's owner turned it on (`TELEGRAM_ASK=1`) | Ask the board by tapping a button or typing a short question, and, if the chat turns it on (`/alerts`), get a message when someone waits too long. The answer is a few lines made from the wall screen's data, or team and office totals only when the admin chose that; see [INSTALL.md](INSTALL.md) |
| Person who opens the board's window in Telegram | The bot's menu button in a chat that an admin allowed the window (a chat that reads totals only gets totals and no name); only with `TELEGRAM_APP=1` too, and from a network the proxy lets in | See the menu bar window inside Telegram: people waiting and working, the 7-day cost chart, quotas and costs, from the wall screen's data; see [INSTALL.md](INSTALL.md) |
| Server owner | Server, signing keys | Install the webhook, build packages, sign releases |

### What it must do

| ID | Requirement | Where |
|---|---|---|
| F1 | Without a server the plugin still works on one computer | `hooks/register.tsx` |
| F2 | A computer sends a summary when its numbers change, and at least every 5 minutes while Claude is open | `hooks/register.tsx`, `hooks/send.ts`, `hooks/team.ts`, `hooks/sendv2.ts` |
| F3 | The server accepts only known fields and writes the sender's IP itself | `clean_payload` in `server/board/devices.py`, `Handler.ingest` in `server/webhook.py` |
| F4 | One device stays tied to one person | `IngestGate` |
| F5 | The team board needs an OTP login, and the server applies each role itself | `LoginGate`, `Handler.gate`, `role_view` |
| F6 | Changing accounts, sessions, paired devices or keys needs the OTP code again, valid for 5 minutes | `require_otp`, `LoginGate.confirm` |
| F7 | A TV joins only after an admin approves its code | `TvPairing`, `TvStore` |
| F8 | A computer installs an update only with a valid signature and checksum | `hooks/update.ts`, `updatePlugin` |
| F9 | Text for ChatGPT or Gemini is sent only with permission, and never with a secret in it (F17); a failed question counts as no | `refuseToSend`, `hooks/workers.ts` |
| F10 | Pages, plugin and installers come in English and Vietnamese | `i18n.js`, `hooks/lang.ts`, `packaging/lang.sh` |
| F11 | A person on Codex, Cursor or Gemini CLI shows on the board without Claude Code: sessions open, working and waiting, per tool | `connectors/ai-worker-hook.sh`, `connectors/ai-worker-hook.ps1`; `from_connector`, `is_fresh` in `server/board/devices.py` |
| F12 | An AI tool that speaks MCP reads the board with a key of its own that an admin approved: read-only, the wall view as text, within what the key may read | `server/board/mcp.py`; `mcp_post`, `PERM_MCP_KEY` in `server/webhook.py`; `TvStore.find` in `server/board/stores.py` |
| F13 | A person asks the board from a Telegram chat an admin approved: one of a fixed set of answers, with no AI model, within what the chat may read. A process of its own talks to Telegram; the webhook never connects out | `server/telegram_bot.py`; `server/board/chat.py`, `server/board/ask.py`; `bot_telegram`, `PERM_BOT_KEY` in `server/webhook.py` |
| F14 | Use can be compared by week and by month: the server adds the hours each computer already sends into one total per person per day and keeps it 13 months; admins and viewers see it on `/board` | `server/board/daily.py`; `record_daily`, `usage_view` in `server/board/views.py`; `usage_section`, `usage_chart` in `server/board/pages.py` |
| F15 | A chat an admin allowed opens the menu bar window inside Telegram (a Telegram Mini App). The phone or computer reaches the board itself over HTTPS; the webhook checks what Telegram signed for the window with a key derived from the bot token, and keeps the session in memory. From outside the offices only when the proxy lets `/tg/` in and an admin chose **Any network** for that chat | `server/board/tgapp.py`; `tg_session`, `get_tg_data`, `PERM_TG_SESSION` in `server/webhook.py`; `server/static/tg-app.js`; `page_mini(telegram=True)` in `server/board/pages.py`; `sync_menus` in `server/telegram_bot.py` |
| F16 | A Telegram chat that turned alerts on gets a message when someone has waited longer than the minutes it chose: each wait once, grouped, at most one message every 5 minutes, 6 an hour and 30 a day, none at night; the first line names nobody, and a chat that reads totals gets the count alone | `server/board/alerts.py`; `alerts_due`, `_alerts` in `server/board/chat.py`; `sync_menus` in `server/telegram_bot.py`; `get_tg_state`, `tg_settings` in `server/webhook.py` |
| F17 | Text that holds what looks like a key, a token or a password never leaves for ChatGPT or Gemini, through the plugin's tools or a separate `ai-workers` server, whatever the permission mode; Claude is told the kind and line, never the value | `hooks/secrets.ts`; `refuseToSend` and `tool.check` in `hooks/register.tsx` |
| F18 | A shell command that destroys work or weakens the computer, and a `git commit` whose added lines hold a secret, are put to a person in every mode | `hooks/guard.ts`, `hooks/commitscan.ts`; `tool.check`, `tool.call` |
| F19 | Text from the web, a search or a browser that gives orders to an AI is flagged to Claude (beside the result, which is never withheld) and to the person | `hooks/injection.ts`; `tool.call` |
| F20 | A line of the audit log changed or taken out by hand shows on the Admin page: each row carries the fingerprint of the one before | `AuditLog.write`, `AuditLog.check` in `server/board/stores.py` |
| F21 | Admins and viewers see how often the protections above acted across the team in 7 days, counts only; keys for AI tools unused for 30 days are pointed out | `blocks` in `hooks/team.ts`; `blocks_since` in `server/board/devices.py`; `idle_days` in `server/board/views.py` |
| F22 | Each piece of work handed to ChatGPT, Gemini or Gemma becomes one line of the chained audit log, once: helper, lengths, what stopped it, what the check of the answer found and a salted fingerprint of the prompt, never the text; admins see the month's lines | `hooks/delegations.ts`; `clean_delegations` in `server/board/devices.py`; `AuditLog.write_delegations` in `server/board/stores.py` |
| F23 | A helper's answer is checked before Claude uses it for secrets, text aimed at an AI and commands that cannot be undone; Claude gets a note beside the answer, the person a notice, and the stop is counted | `hooks/answers.ts`; the `tool.call` handler in `hooks/register.tsx` |
| F24 | An AI project or application a team built measures its own cost and speed, with any LLM provider: one line per user turn with times and the token counts the provider returned, per model, never a prompt, an answer, a user id or an error message; tokens it did not get are written as unknown, never as zero. The report prices them from a price file that names its source and day, plus the user's own price file; a model with no price says "no price" rather than guess, and a model on the team's own machines adds no API cost. Nothing is sent to the server | `skills/ai-cost-report/meter/ai_meter.py`, `skills/ai-cost-report/meter/ai-meter.cjs`, `skills/ai-cost-report/FORMAT.md`, `skills/ai-cost-report/report.py`, `skills/ai-cost-report/prices.json` |
| F25 | An AI project or application sends what it measured to the board with a key of its own that an admin made: write-only, refused from a browser, each turn cleaned by the report's own code and kept once; only with `AI_PROJECTS=1`. Admins and viewers read the report by project and days and download it as HTML or CSV; the wall display, the MCP endpoint and Telegram do not | `server/board/projects.py`, `server/board/costreport.py` (a copy of `skills/ai-cost-report/report.py`); `project_ingest`, `PERM_PROJECT_KEY` in `server/webhook.py`; `page_projects` in `server/board/pages.py`; the sending part of the meters in `skills/ai-cost-report/meter/` |
| F26 | `/ingest` reads format `v: 1` and `v: 2`: `v: 2` carries only the hours that changed, each replacing its hour, or the whole book with `full: true`; money in whole `usdMicro`; the answer gives the formats read, the pace, `needFull` and the server's start id. Both formats keep the same record, and a shared sample holds them to the same board | `clean_payload`, `merge_hours`, `save_ingest` in `server/board/devices.py`; `Handler.ingest` in `server/webhook.py`; `tests/contract/ingest-v2/`, `server/test_contract.py` |
| F27 | The optional receiver in Go takes the sends of computers that have a key of their own on an address of its own over TLS, cleans them as the server does, answers at once and hands them to the server in numbered batches; any other send it passes to the server as it came, with the computer's real address. It keeps each computer's state and today's totals and adds them up per row of the board and per branch, as the board does (the live numbers), and sends them to the boards on `/live`, built once a second per scope for every board, with a ticket the server gives a logged-in board; the board's page then reads one scope at a time and puts the numbers on each row by its code. The server writes the batches, gives the receiver a numbered policy, the hour books and the table of each computer's row code and branch, and writes it a file of secrets | `receiver/`; `server/install-receiver.sh` (sets it up); `server/board/receiver.py`; the `/internal/` paths and `/sse/ticket` in `server/webhook.py`; `server/static/page.js`; [RECEIVER.md](RECEIVER.md) |
| F28 | A repository's files that can make an AI tool run commands or act differently (hooks, broad permissions, helper programs and variables in `.claude/settings*.json`, MCP servers in `.mcp.json`, text aimed at an AI or dangerous commands in `CLAUDE.md`/`AGENTS.md`, slash commands, agents and skills) are named to the person and to Claude when a session starts there: only what is new or changed since the last look, never blocked; a repository first seen whose files are all older than 14 days is remembered quietly, by fingerprints only | `hooks/repoconfig.ts`; `checkRepoConfig`, `session.start` and `prompt.compose` in `hooks/register.tsx` |
| F29 | A day of cost totals edited by hand after it is closed shows on the Admin page: once a day is no longer counted again it is sealed into the audit chain with a fingerprint of its rows, and each morning the chain's fingerprint at that day goes to an admin's Telegram chat (day, number of rows, fingerprint; no name, no money) | `DailyStore.seal`, `day_facts` in `server/board/daily.py`, `AuditLog.changed_days` in `server/board/stores.py`, `seals_due` in `server/board/chat.py` |
| F30 | Each computer sends with a key of its own, given in the answer to its first send and renewed while it sends; the shared key of the install package can no longer send for it, an admin can revoke one computer, and `SHARED_KEY_MODE` says what the shared key may still do | `DeviceKeys` in `server/board/devicekeys.py`; `Handler.ingest` in `server/webhook.py`; the key kept by `hooks/team.ts` |
| F31 | A computer an admin set to **Any network** sends and gets `/update` from outside the office networks; every other computer, and the shared key, are refused there | `DeviceKeys.roams`, `set_roaming` in `server/board/devicekeys.py`; `from_away` and `/admin/device-roam` in `server/webhook.py`; `OFFICE_NETS` in `server/board/settings.py`; the block in `server/aiworker.caddy` |
| F32 | With `"commitTrail": true` in a computer's `config.js`, Claude is reminded after each commit it makes to amend a message that lacks its kind, a fix's proven cause or what was measured; a commit is never held back | `hooks/committrail.ts` |
| F33 | Each person's plugin version shows where a manager looks: beside the name and in the card on the Operations page, on the person's box in the diagram, after the name in the menu bar window and the Telegram window; yellow when older than the newest in the team. A person with several computers shows the oldest among the computers that sent in the last day, one version per computer merged by hardware mark, so an install left on a reinstalled computer is not counted | `physical_devices`, `active_devices` in `server/board/devices.py`; `_raw_data` in `server/board/views.py`; `pluginOf` in `server/static/ops.js`; `withVer` in `server/static/mini.js` |
| F34 | A new public IP joins a location by itself when `AUTO_LOCATION_PEOPLE` people or more of that location move to it within 15 minutes; one person only hints at the place. The Admin page marks it "joined by itself" with Confirm and Remove; pairing a computer never trusts it; unused for 30 days it is forgotten; `AUTO_LOCATIONS=0` turns it off | `note_ip_move`, `all_branches`, `auto_alive`, `edit_location` in `server/board/views.py` |
| F35 | With `ROUTER_MARK=1` (or `"routerMark": true` in the package) computers send 6 hex of a salted hash of their router's MAC; a mark seen from a location's named IPs by enough people on 2 days belongs to it and brings a new IP in; a mark seen at two locations is dropped for good | `router_place`, `learn_router` in `server/board/views.py`; `hooks/send.ts`, `hooks/team.ts` |
| F36 | With `PLACE_HINT=1` Macs that have the location app send only which of the 34 provinces they are in; two people or more at one new network in one province make a location named after it, marked "found by itself" | `new_place` in `server/board/views.py`; `server/board/provinces.py`; `packaging/locate-mac/locate.swift` |
| F37 | Each Telegram chat linked to an admin account is told when a network with `AUTO_LOCATION_PEOPLE` people or more belongs to no location: how many people, and the office one of them came from or a Mac's province, never who or the IP; each network once per chat, never at night, one audit line each; `NEW_PLACE_ALERTS=0` turns it off | `places_due` in `server/board/chat.py` |
| F38 | A package built on a Mac has a Mac installer with a window, `Install AI Worker.app`, also as a `.dmg`, running the same steps as `INSTALL-Mac.command` | `packaging/macos-installer/main.swift`, `packaging/macos-installer/build.sh`, called by `packaging/build.sh` |

### Limits the server enforces

| Limit | Value |
|---|---|
| Size of one send | 256 KB |
| Sends per computer | 20 at once, then one a second |
| New devices | 10 per IP per day, 300 in total by default (`MAX_DEVICES`) |
| Requests answered at once | Past 32 (`BUSY_REQUESTS`), a send or a request from someone not logged in gets 503 with a `Retry-After` of 30 to 90 seconds; people logged in, computers with their own key and `/health` are still answered |
| Wrong logins | 5 per IP and 20 per account, in 15 minutes |
| Connections | 256 in total, 16 per IP, 120 seconds each |
| Probing | More than 60 requests a minute, or 20 errors (401/404) in 10 minutes, blocks an IP that is not logged in for 15 minutes; a 401 for a session that ended (the server started again) and the 404 of `/sse/ticket` for someone logged in without the receiver are not counted, nor is a board with an ended session loading the login page, so an office sharing one address is not locked out after a restart |
| Accounts | 200; at most 2 menu bar computers per account |
| TV screens | 20 joined, 3 waiting per IP, 30 waiting in total |
| Keys for AI tools (MCP) | 50 keys; 120 requests per key in 10 minutes; a message of 16 KB |
| Keys for AI projects and applications | 20 keys; 120 sends per key in 10 minutes; a send of at most 256 KB and 500 turns; 100,000 turns per key a day |
| Telegram chats | 50 chats; 10 waiting for approval; 20 messages per chat in 10 minutes; a chat that is not approved is answered once an hour |
| The window inside Telegram | 10 sessions per IP a minute, 20 per chat in 10 minutes, 3 open per chat; 60 reads per session in 10 minutes; Telegram's signed fields at most 5 minutes old and 4 KB; a refused session written to the log once per address in 10 minutes and 30 times in 10 minutes in all |
| Alerts to Telegram chats | Each wait told once; one message every 5 minutes, 6 an hour and 30 a day per chat; none from 19:00 to 07:00; a wait over 4 hours is not told |
| Messages about a network with no location | Read at most every 5 minutes; each network once per chat; none in the quiet hours of the alerts; only to chats linked to an admin account |

### How long data is kept

| Data | Kept |
|---|---|
| Hourly numbers of a device | 8 days |
| Totals per person per day (cost, tokens, tasks delegated, office) | The current month and the 12 before it |
| The copy of a database made before a schema upgrade | 30 days for `board.db`, 7 days for `accounts.db` |
| A computer that stopped sending | Shown as offline after 12 minutes, deleted after 30 days |
| An IP that joined a location by itself | Forgotten after 30 days unused; one person's hint at a place, 7 days |
| Router marks | Until seen at a second location, which drops the mark; at most 300 marks, each with up to 20 hashed people and its last 2 days |
| A report from the connector for Codex, Cursor and Gemini CLI | Counted for 2 hours after it was sent, its "working" for 30 minutes; on the computer, a session with no event for 2 hours is dropped |
| Action log | 12 months |
| Calls of the board's MCP tool | 3 months, counted by calendar month |
| Answers to Telegram chats | 3 months, counted by calendar month |
| Records of work handed to ChatGPT, Gemini or Gemma | 3 months, counted by calendar month |
| Login sessions | 8 hours, wall accounts 7 days; lost when the webhook restarts |
| TV sessions | 30 days, renewed while in use; 1 year at most; survive restarts |
| Keys for AI tools (MCP) | 30 days without use; 1 year at most; survive restarts |
| Turns of an AI project or application | 30 days; the totals per project, day and model for the current month and the 12 before it |
| Keys for AI projects and applications | 30 days without use; 1 year at most; survive restarts |
| Telegram chats | 30 days without use; 1 year at most; survive restarts |
| Sessions of the window inside Telegram | 1 hour after last use, 12 hours at most; in memory only, lost when the webhook restarts |
| What the bot has told a chat, for its alerts | In memory only; after a restart a wait still going may be told once more |

## 2. The parts

```mermaid
%%{init: {"htmlLabels": false, "flowchart": {"htmlLabels": false}}}%%
flowchart TD
  subgraph PC["Staff computer"]
    App["Claude app"] --> Plugin["Plugin: hooks/<br/>Local page: web/"]
    Plugin --> Helpers["Gemma, ChatGPT,<br/>Gemini"]
  end
  Browser["Browser and<br/>TV screen"]
  Mgr["Manager: menu bar icon,<br/>browser extension"]
  Tool["AI tool that speaks MCP:<br/>Claude Code, Codex CLI, ..."]
  Phone["Telegram on a phone"]
  TG["Telegram's servers"]
  IT["Signing computer:<br/>private keys"]
  Project["Your team's AI project<br/>or application: meter"]
  subgraph Server["Team Linux server"]
    Proxy["Caddy: HTTPS,<br/>IP allow-list"] --> Hook["webhook.py"]
    Hook --> Data["data/: numbers, log"]
    Hook --> Keys["keys/: OTP accounts"]
    Hook --> Releases["releases/:<br/>signed packages"]
    Bot["telegram_bot.py<br/>(optional)"] -- "each message,<br/>its own key" --> Hook
    Recv["Receiver in Go<br/>(optional, own address)"] -- "batches of rows,<br/>inside the machine" --> Hook
  end
  Plugin -. "numbers of chosen computers,<br/>own key, TLS" .-> Recv
  Browser -. "live numbers,<br/>ticket from the webhook" .-> Recv
  Plugin -- "numbers, update checks,<br/>send key" --> Proxy
  Browser -- "OTP login,<br/>paired session" --> Proxy
  Mgr -- "paired session,<br/>wall view" --> Proxy
  Tool -- "key approved by an admin,<br/>wall view as text" --> Proxy
  Phone --> TG
  Phone -- "window inside Telegram:<br/>Telegram's signed fields, /tg/ only" --> Proxy
  Bot -- "asks for messages,<br/>sends answers" --> TG
  IT -. "copies signed<br/>release" .-> Releases
  Project -- "its own counts,<br/>project key" --> Proxy
```

| Folder | Holds |
|---|---|
| `hooks/` | The plugin. `register.tsx` connects to the Claude app; the other files are pure logic, or take their input and output as parameters (`hooks/io.ts`: the store and the network), as `hooks/send.ts` does |
| `web/` | The page opened by `/me` on the computer |
| `server/` | The webhook, its pages in `static/`, its tests, the installer |
| `server/menubar/` | The menu bar icon for managers: an app for macOS, an app for Windows (`windows-app/`, C#, installed from an .msi; the PowerShell tray script stays as the fallback), an AppIndicator program in a .deb for Ubuntu (the Argos script still works) |
| `extensions/manager/` | The browser extension for managers (Chrome, Edge), installed by hand |
| `connectors/` | The connector for Codex, Cursor and Gemini CLI: the hook (`ai-worker-hook.sh`, `.ps1`), its installer (`install.sh`, `.ps1`) and the JSON merge the installer uses (`merge-hooks.js`). It does not need the plugin |
| `receiver/` | The optional receiver in Go for large organisations: `main.go`, `limits.go` and the packages in `internal/`; built by `packaging/build-receiver.sh`, set up by `server/install-receiver.sh` ([RECEIVER.md](RECEIVER.md)) |
| `packaging/` | Building packages, installers, signing releases, checks before publishing |
| `skills/`, `agents/`, `commands/` | The skills (everyday ones and those for coding and systems), the `planner` assistant, and the commands the app lists before a session starts. `skills/ai-cost-report/meter/` holds the meters an AI project copies, one file per language |
| `tests/` | Plugin tests, install tests for Linux and Windows, language checks, the menu bar tests (`tests/menubar/`), the connector tests (`tests/connectors/`) and the extension check (`tests/extension/`) |

### Languages

Each part uses what its platform already has, so almost nothing extra needs installing. The exceptions are Microsoft's WebView2 SDK, bundled for the Windows menu bar window, and the GTK, WebKit2 and AppIndicator packages that apt installs with the Ubuntu .deb:

| Language | Where | Why |
|---|---|---|
| TypeScript | `hooks/` | The Claude app runs plugin code written in TypeScript |
| JavaScript, HTML, CSS | `web/`, `server/static/`, `extensions/manager/`, `connectors/merge-hooks.js` | Pages in the browser and the browser extension; no build step. `merge-hooks.js` runs with `osascript` on macOS and Node elsewhere |
| Python 3 | `server/webhook.py` and `server/board/`, `server/menubar/ai-worker.1m.py`, `server/menubar/ai-worker-indicator.py`, checks in `tests/` | Present on every Linux server and on Ubuntu. Standard library only, except `ai-worker-indicator.py`, which uses python3-gi, AppIndicator and WebKit2 from apt |
| Swift | `server/menubar/macos-app/main.swift`, `packaging/macos-installer/main.swift`, `packaging/locate-mac/locate.swift` | The macOS menu bar app (a native popover under the icon), the Mac installer with a window and the location app |
| PowerShell | `server/menubar/ai-worker-tray.ps1` (the fallback Windows icon), Windows installers in `packaging/`, the connector for Windows in `connectors/` | Built into Windows |
| C# | `server/menubar/windows-app/`, `server/menubar/menubar-popup.cs` | The Windows app `AI Worker.exe` on .NET Framework 4.8 and its window (WebView2); builds on a Mac with the .NET SDK or on Windows |
| WiX | `server/menubar/windows-app/AIWorker.wxs`, `packaging/windows-msi/AIWorkerPlugin.wxs` | The `AI Worker.msi` installer and the plugin's `AI-Worker-Plugin.msi`, built on GitHub's Windows; `fetch-msi.sh` and `packaging/windows-msi/fetch-msi.sh` put them in `server/menubar/`, and the server fills in its own address |
| Shell (bash), Batchfile | `packaging/`, `server/install.sh`, `connectors/install.sh` | Installers and build scripts on macOS, Linux and Windows |
| Shell (sh) | `connectors/ai-worker-hook.sh`, `server/install-receiver.sh`, `packaging/build-receiver.sh` | The connector's hook: every macOS and Linux computer has sh, awk, sed and grep. The receiver's installer and its build need no bash either |
| Go | `receiver/` | The optional receiver: the standard library only, one file to put on the server, built for Linux on the packaging computer |

GitHub's language bar shows only the largest six; Swift and C# are counted under "Other". Code from other people (see `THIRD-PARTY.md`) is left out of the count by `.gitattributes`.

## 3. Main flows

### Sending numbers

Only a package built for a team sends anything. Each step that can refuse does so before anything is stored.

```mermaid
sequenceDiagram
  participant P as Plugin
  participant W as webhook.py
  participant D as data/
  P->>P: Build the summary, numbers only
  P->>P: Changed, or over 5 minutes since the last send?
  P->>W: POST /ingest with the computer's own key (the shared key only the first time)
  W->>W: Check the key, else 401
  W->>W: Check the size, else 413
  W->>W: Keep only known fields, else 400
  W->>W: Write the sender IP itself
  W->>W: IngestGate limits and owner, else 429, 409 or 507
  W->>D: Write this computer's row and the hours that changed
  W->>D: Add to history if a status changed
  W-->>P: 200
```

If sending fails, the plugin tries again on the next beat and warns once the problem lasts.

### Sending through the Go receiver (optional)

Only a large organisation sets this up ([RECEIVER.md](RECEIVER.md)); without it every send takes the flow above. The receiver takes the sends of the computers the admin chose, answers at once, and hands them to the webhook in batches. The webhook stays the record: it alone writes `data/`, and it alone knows names, roles and logins.

```mermaid
sequenceDiagram
  participant P as Plugin
  participant W as webhook.py
  participant R as Receiver (Go)
  participant D as data/
  P->>W: POST /ingest with the computer's own key, as above
  W-->>P: 200 with ingestUrls, only for a chosen computer that sends v 2
  P->>R: Next sends go to the receiver, over TLS on its own address
  R->>R: Check the key with the file of secrets, else 401
  R->>R: Clean the send as the webhook does
  R-->>P: 200 at once
  R->>R: Keep one waiting row for this computer
  R->>W: POST /internal/rows, a numbered batch, inside the machine
  W->>D: Write the batch in one transaction
  W-->>R: The batch number, and the computers to read again
  Note over P,R: The shared key, or a key due for renewal, is passed to the webhook as it came
  Note over P,W: The receiver not answering sends the plugin back to /ingest
```

The board then reads its live numbers from the receiver, with a ticket the webhook gives:

```mermaid
sequenceDiagram
  participant B as Board page
  participant W as webhook.py
  participant R as Receiver (Go)
  B->>W: POST /sse/ticket, with a logged-in session
  W->>W: Logged in, and from the board's own page? Else 404
  W-->>B: A ticket for one scope, 5 minutes
  B->>R: GET /live with the ticket
  R->>R: Check the ticket and its scope, else 401 or 403
  R-->>B: The numbers of that scope as they change, no name
  Note over B,W: Names and the rest of the board still come from /data
```

The paths under `/internal/` answer only a call from the machine itself with the internal code; from anywhere else they are not there (404). The receiver holds no name and no email, and writes no file; the computer's address goes to the webhook with its row. Which computers go to it is the admin's choice (`RECEIVER_INGEST_DEVICES`, `RECEIVER_INGEST_PERCENT`), and emptying `RECEIVER_INGEST_URLS`, or stopping the receiver, sends them all back to the webhook.

### Reporting from Codex, Cursor and Gemini CLI

The connector (`connectors/`) is a hook in each of these tools. It needs no Claude Code, no Python and no Node: sh, awk, sed, grep and curl or wget on macOS and Linux, PowerShell on Windows.

```mermaid
sequenceDiagram
  participant T as Codex, Cursor or Gemini CLI
  participant H as ai-worker-hook
  participant F as sessions file
  participant W as webhook.py
  T->>H: Event: session start, prompt, approval asked, turn end, session end
  H-->>T: Answer at once, nothing that changes the tool
  H->>F: Under a lock: one line per session, lines silent for 2 hours dropped
  H->>H: Start the sender in the background
  H->>F: Count sessions open, working, waiting per tool
  H->>H: Same counts as the last send, less than 5 minutes ago? Stop
  H->>W: POST /ingest with the computer's own key (the shared key only the first time): the counts in "tools"
  W->>W: Same checks as for the plugin, then keep known tools only and add the totals itself
  W-->>H: 200, or a refusal the hook notes for --status
```

A session is waiting when the tool asked for an approval, or when its last message ended with a question mark; the hook looks at that one character and keeps nothing of the message. The server counts a connector report for 2 hours (`is_fresh` in `server/board/devices.py`), because no beat comes between events, and never counts it as a computer or a plugin install. One connector reports for all three tools, so a computer has at most two device ids: the plugin's and the connector's.

### Logging in and viewing

```mermaid
sequenceDiagram
  participant B as Browser
  participant W as webhook.py
  B->>W: POST /login with name and OTP code
  W->>W: IP or account over the limit? 429
  W->>W: Check the code, each code works once
  alt Wrong
    W-->>B: 401, count one wrong try
  else Correct
    W-->>B: Session cookie, HttpOnly, SameSite=Strict
  end
  B->>W: GET /data
  W->>W: Handler.gate checks login and role
  W->>W: role_view keeps only the fields of this role
  W-->>B: Numbers for this role
  B->>W: POST /admin/accounts
  W-->>B: 403 needsConfirm, if not confirmed in the last 5 minutes
  B->>W: POST /admin/confirm with a new OTP code
  W-->>B: 200, five wrong tries end the session
  B->>W: POST /admin/accounts again
  W-->>B: 200, written to the action log
```

### Logging in with Telegram (optional)

Only when a bot is set up. The page loads nothing from Telegram, and for this the server never calls Telegram: the browser goes there and back.

```mermaid
sequenceDiagram
  participant B as Browser
  participant W as webhook.py
  participant T as oauth.telegram.org
  B->>W: GET /telegram/go
  W-->>B: 303 to Telegram's login page, with the bot id and a return address
  B->>T: Confirm in Telegram
  T-->>B: Back to /telegram/back#tgAuthResult=...
  B->>W: GET /login/telegram with the signed fields
  W->>W: Check the signature with the bot token, 5 minutes, used once
  W->>W: Find the account linked to this Telegram user
  W-->>B: Session cookie, or 401 when not linked
```

Linking goes the same way, after the 6-digit code on `/telegram`: the return address carries a one-time step code tied to that session.

### Pairing a TV screen

The code shown on the TV lets an admin approve it. The session goes only to the TV, because only the TV holds the key in its cookie: someone who sees the code cannot take the session.

```mermaid
sequenceDiagram
  participant T as TV
  participant W as webhook.py
  participant A as Admin
  T->>W: POST /tv/request-code
  W-->>T: 8-digit code, valid 10 minutes, key in a cookie
  loop Every 10 seconds
    T->>W: POST /tv/poll
    W-->>T: pending
  end
  A->>W: POST /admin/tv-view with the code, OTP confirmed
  W-->>A: The TV's IP and device, for checking
  A->>W: POST /admin/tv-approve with a name
  T->>W: POST /tv/poll
  W->>W: Store only a hash of the session
  W-->>T: done, session cookie for 30 days
```

### Asking the board from an AI tool (MCP)

An AI tool that speaks MCP (Claude Code, Codex CLI, Cursor, Gemini CLI) reads the board with a key of its own. The key comes through the same code flow as a TV screen, asked for on the board's own page `/mcp/connect`, and an admin chooses what it may read. A key of this kind is found only by `TvStore.find(..., side=KIND_MCP)`, and no other key is found that way: it opens `/mcp` and nothing else, and nothing else opens `/mcp`.

```mermaid
sequenceDiagram
  participant P as Person's browser
  participant A as Admin
  participant W as webhook.py
  participant T as AI tool
  P->>W: POST /mcp/request-code, from the page /mcp/connect
  W-->>P: 8-digit code, valid 10 minutes, and a waiting key
  A->>W: POST /admin/tv-approve with a name and what the key may read, OTP confirmed
  P->>W: POST /mcp/poll with the waiting key
  W->>W: Store only a hash of the key
  W-->>P: done, the key, shown once
  Note over P,T: The person pastes the key into the tool's settings
  T->>W: POST /mcp with the key in the Authorization header
  W->>W: Check the key, the origin and the limit, log the call
  W-->>T: The wall view as text, within what the key may read
```

`server/board/mcp.py` is the protocol and nothing else: one JSON-RPC message, its headers and a view go in, a status and an answer come out, so it is tested without a server. The counting, the merging of small offices and the cleaning of names are in `server/board/summary.py`. It speaks two generations of MCP on the one path, because tools in use today differ: revision 2026-07-28, with no handshake (`server/discover`, `tools/list`, `tools/call`, each request checked against its `MCP-Protocol-Version`, `Mcp-Method` and `Mcp-Name` headers), and the older revisions 2025-03-26 to 2025-11-25 that open with `initialize`. There is one tool, `board_summary`, which takes no input: what a key may read is decided by the key, never by the request. Left out on purpose: SSE streams, subscriptions, resources, prompts, sampling, elicitation, tasks and OAuth; a GET or DELETE on `/mcp` answers 405.

`Handler.mcp_post` does the rest: 120 requests per key in 10 minutes (`CallLimit`), a message of at most 16 KB, and one row in the audit table for each call of the tool (`mcp-call`), kept 3 months and read apart from the admin's own log. A tool looking for OAuth settings after a 401 gets a plain 404 that is not counted as probing. `MCP=0` makes every one of these paths answer 404.
### Asking from Telegram (optional)

Only with `TELEGRAM_ASK=1`. The process that talks to Telegram is not the webhook: `server/telegram_bot.py` runs as a service of its own, connects out to Telegram and to nothing else, and passes each message to the webhook on the same machine. The webhook never connects out.

```mermaid
sequenceDiagram
  participant P as Person in Telegram
  participant T as Telegram
  participant B as telegram_bot.py
  participant W as webhook.py
  participant A as Admin
  B->>T: getUpdates, held up to 50 seconds
  P->>T: /start
  T-->>B: The message, with the sender's Telegram number
  B->>W: POST /bot/telegram with its key, from this machine
  W-->>B: An 8-digit code, valid 10 minutes
  B->>T: sendMessage
  P->>A: Reads the code
  A->>W: Approve on /admin, choosing what the chat may read
  P->>T: Who is waiting?
  T-->>B: The message
  B->>W: POST /bot/telegram
  W->>W: Is the chat approved and within its limit? Log the command
  W-->>B: A few lines from the wall view, and the buttons
  B->>T: sendMessage, protected when an admin blocks screenshots
```

`server/board/ask.py` is pure. It reads a message as one of nine commands (a command name, a Vietnamese name without accents, a button, or a keyword in a typed question) and writes the answer from the wall view, in English or Vietnamese. No AI model reads the question, so every number is the board's own; a message that means no command gets the list of commands. `server/board/chat.py` decides the rest: a chat that no admin approved gets a pairing code and nothing else, the message that finishes the pairing gets a welcome, a chat may send 20 messages in 10 minutes, and each answer with numbers is one row in the audit table (`telegram-ask`), kept 3 months and read with the MCP calls. Only private chats are answered; for a group the bot process is told to leave.

What stands for a chat is the sender's Telegram number, which is no secret. So paired rows live on four sides (`side_of` in `server/board/stores.py`): keys for the MCP endpoint, Telegram chats, keys of AI projects and applications, and everything else. A row is found, counted and replaced only on its own side, and `/bot/telegram` takes only a direct call from the same machine with `TELEGRAM_ASK_KEY`: a request that carries a proxy's headers gets 404.

`server/telegram_bot.py` imports nothing of the board, keeps nothing on disk and holds two secrets: the bot's token and that key. It uses Telegram's Bot API over HTTPS with long polling (`getUpdates`) and not a webhook from Telegram, so nothing is opened towards the Internet and a board with no public address can use it. It does not use MTProto, the protocol of Telegram's own apps: the standard library does not speak it, and it would log in as a person. When Telegram refuses the token, when another program reads the same bot, or when Telegram cannot be reached, the process tells the webhook, and the Admin page shows it. The installer runs it as the service `ai-worker-telegram` under its own user, with `IPAddressDeny=any` and an allow-list of this machine, its DNS servers and Telegram's networks.

### The board's window inside Telegram (optional)

Only with `TELEGRAM_APP=1` as well, and only for a chat that an admin allowed the window. A chat that reads each person reads the wall view; a chat that reads totals only reads the team's totals, added up on the server, with no person in them. Telegram does not carry the numbers: its app opens the board's page `/tg/app` in its own browser, and that browser asks the board for them over HTTPS, so the phone or computer must be on a network the proxy lets in. The bot process only sets each chat's menu button.

```mermaid
sequenceDiagram
  participant A as Admin
  participant W as webhook.py
  participant B as telegram_bot.py
  participant T as Telegram
  participant P as Person's Telegram app
  A->>W: Allow the window on /admin (OTP again)
  B->>W: POST /bot/telegram {tick}, at most every 20 seconds
  W-->>B: menus: this chat, the window's address
  B->>T: setChatMenuButton
  Note over P: Tap AI Worker. Telegram signs a few fields,<br/>after the #35; of the address
  P->>W: GET /tg/app, /tg/app.js, /tg/mini.js, /tg/mini.css
  P->>W: POST /tg/session with the signed fields
  W->>W: Check the signature with TELEGRAM_APP_KEY, at most 5 minutes old, find the chat, is it allowed?
  W-->>P: A session, in memory only
  P->>W: GET /tg/data every 30 seconds, with the session
  W->>W: Find the chat again: still approved and allowed?
  W-->>P: The wall view, or the team's totals alone for a chat that reads totals only
```

`server/board/tgapp.py` holds the check, the sessions and the menu buttons. Telegram's rule signs the fields with HMAC-SHA256, keyed by HMAC-SHA256("WebAppData", bot token); the installer writes that key as `TELEGRAM_APP_KEY`, so the webhook checks a signature without ever holding the token, and the key cannot drive the bot. The fields come after the `#` of the address, which a browser never sends, so they reach no log. A session is a random string kept as a hash in memory, 1 hour after last use and 12 hours at most, 3 per chat; every call finds the chat again, so **Stop the window**, **Revoke** or `/stop` ends it at once. A wrong signature counts as probing; fields that are only too old do not.

The page is the menu bar window's own (`page_mini(telegram=True)`): its files come from `/tg/`, so a proxy can let just that prefix through, it has no link to the board, its settings tab sets the chat's own alerts, and its unpair button disconnects the chat. `server/static/tg-app.js` runs before `mini.js` and gives it `window.MiniApi`, as the browser extension does. It does not load Telegram's script from telegram.org: it reads the fields from the address itself and speaks to the app through the bridge Telegram puts in the page, so no script from another site runs where the team's numbers are shown and the page's `script-src 'self'` stays as it is.

`MenuSync` in the same module compares the chats that should have the window with what the bot process was last told, and hands the changes to it; after a restart it tells every live chat again, so a chat that lost the window while the server was down gets its plain menu back. `TELEGRAM_APP=0` makes every path under `/tg/` answer 404.

The same round of the bot process (`{tick}`) also carries the alerts. `server/board/alerts.py` reads the wall view, finds the waits past each chat's minutes that it has not told yet, and applies the gap, the hourly and daily caps and the quiet hours (19:00 to 07:00); `alerts_due` in `server/board/chat.py` hands the messages to the bot process, with the window's address when the chat may open it, and writes one row of the log for each (`telegram-alert`, with how many people). Each chat sets this for itself, with `/alerts` or in the window (`/tg/settings`); it is off until then. What was told is kept in memory only.

### Your own computer on your phone, and approving from it (optional)

Two steps on top of the window, each off until turned on. **Pairing** (with `TELEGRAM_APP=1`): the person types `/ai-worker:phone` on their computer, which asks `POST /phone/code` with its own key (`awd1.`) and shows a 12-letter code good once for 10 minutes; typed in the window's Settings (`POST /tg/phone-pair`), it adds that computer, and the connector computers of the same person, to the chat's `phoneDevices`. From then on the window shows a strip with only those computers and what each waits for (`GET /tg/phone`), and the bot tells that chat, and only it, when one of them has waited a minute or more for a permission or an answer: the first line names nobody, at most one message a minute and 20 an hour (`phone_due` in `server/board/chat.py`, logged as `telegram-phone-alert` with the count).

**Approving from the phone** (`server/board/approvals.py`, `hooks/approve.ts`) has three locks, all off by default: `PHONE_APPROVE=1` on the server, the admin's switch on the Admin page with the OTP (every admin chat is told when it changes), and the person's own away mode, `/ai-worker:phone away [hours]`, which ends by itself after 4 hours (8 at most) or with `/ai-worker:phone back`. Away mode gives a 12-letter away code; the server keeps only its SHA-256. A chat types it once: the server then remembers that chat in `board.db` (`phone_verified`, the chat's id and the time, no code) and takes its answers without the code for 30 days, across away modes, until it unpairs or pairs again. So the computer shows the code only when `/approve/away` says `needsCode` (a paired chat is not verified, or its 30 days end before this away mode), and shows it in a window of the system's own (`osascript` on macOS, a PowerShell message box on Windows, `zenity` on Linux), whose text goes in through the environment or standard input, never the command line, so the session's log never keeps it. Without such a window it falls back to a row placed on the screen (`$.ui.place`, which the Claude desktop app does not draw), and with no screen at all (a `-p` run) to the command's text, which says the code is then in the session's log. An admin has a second way to the same record: on the Admin page, with the OTP, `POST /admin/phone-verify` marks the chat of the Telegram linked to their own board account, if it is paired, as if it had typed the code; the window, the computer and the Admin page read the one row, so they always agree. The window asks for the code only while `GET /tg/phone` says `needsCode` and keeps it in the page's memory only. Until a chat typed the right code, a leaked bot token, which can sign the window's fields, cannot approve anything; after that it can answer that chat's own requests for up to 30 days (SECURITY.md).

```mermaid
sequenceDiagram
  participant C as Claude Code (hooks/register.tsx)
  participant W as webhook.py
  participant B as telegram_bot.py
  participant P as Owner's window in Telegram
  Note over C: A permission prompt, away mode on,<br/>a kind that may go to the phone
  C->>W: POST /approve/open {kind, place}, own key
  W-->>C: a random id, good for 2 minutes
  B->>W: POST /bot/telegram {tick}
  W-->>B: "Claude on your computer asks to edit a file", button opens the window
  C->>W: POST /approve/poll {id}, held up to 25 seconds, asked again
  P->>W: GET /tg/phone: the open requests of the paired computers
  P->>W: POST /tg/approve {id, allow or deny, away code the first time}
  W->>W: Paired with this computer? Chat verified in 30 days, or code matches? Still open? Answered once
  W-->>C: allow or deny
  Note over C: allow: this call only, no rule saved, input unchanged.<br/>No answer or any error: the prompt shows here
```

Only one word about the call leaves the computer, `edit`, `read`, `web` or `mcp`, and for `edit` and `read` a second one, `inside` or `outside` the folder Claude works in, never the command, path, file or project. The computer works the place out itself (`approvePlace` in `hooks/approve.ts`), following links; a file that looks like it holds a secret, a search that covers the home folder and a file whose place cannot be told wait at the computer. A plugin older than this sends no place, and the window then shows none. Shell commands (unless turned on, below), the plugin's own questions (any `ask` from a `tool.check` hook, remembered by tool and input), `AskUserQuestion`, and connected tools whose name says they send, change, delete, run or hand work on never go to the phone, nor do this plugin's own tools; while one of them waits, the window says to answer it on the computer, without naming the reason, which the computer does not send. The answers are "allow once" or "deny", never a saved rule or a changed input. Each request is answered once, within 2 minutes, at most 3 open per computer; wrong away codes lock the chat out for 10 minutes after 5. Every step is in the audit log: `approve-away-on`/`-off`, `approve-open`, `telegram-approve-ask`, `approve-allow`, `approve-deny`, `approve-expire`, `approve-close`, `approve-refused`, with the kind and the place only. Requests and away modes live in memory: a restart ends them all. Checked on Claude Code 2.1.318: while the hook waits, a prompt a plugin asked for does not show on the computer, which is why the phone is asked only in away mode; one Claude Code itself asked for shows there at once, the first answer counts, and an answer from the phone closes it; an answer at the computer takes the card off the phone (`/approve/poll` with `close`, sent when the call ends); the hook's time does not count a request in flight, so the server holds each poll instead of the hook sleeping. The server never calls the computer. The connector for Codex, Cursor and Gemini CLI has the pairing and the alerts, not the approving.

**Shell commands on the phone** (`hooks/shellgate.ts`, `hooks/shellbox.ts`, `shellAnswer` in `hooks/register.tsx`, the shell part of `server/static/tg-app.js`) need two more locks: `PHONE_APPROVE_SHELL=1` on the server, and `/ai-worker:phone shell on`, which makes a shell code on the computer (20 random letters and 4 to check them), shows it as the away code is shown and keeps it for 30 days; a new `shell on` replaces it, `shell off` forgets it. The code is never sent. A Bash command goes to the phone only when this plugin's own `tool.check` saw it asked about, with no other hook or setting asking, when `shellGate` finds nothing to keep it for, and when each path it deletes, links followed, is inside the project or the temporary folder. The command, its folder, the warnings and the marks go into a box: keys made from the code with HMAC-SHA-256, a key stream from HMAC in counter mode, padding to 512 to 16,384 bytes, and an HMAC over the whole. Only HMAC is used, since the plugin's engine has no cipher; the window does the same with WebCrypto and keeps its keys non-extractable in IndexedDB. `tests/shellbox-vector.ts` holds one box both halves must agree on (`tests/shellbox.test.ts`, `tests/check-tg-shell.js`). The server takes `{kind: "shell", box}` at `/approve/open`, checks only the shape, hands the box to the owner's window and the phone's signature (`seal`) back at `/approve/poll`, and drops the box once it is answered or over. The computer allows only when the signature fits its own request, box, answer and time, away mode and code are still the same, and this away mode has allowed fewer than 30 commands, 5 of them ones that cannot be undone. Anything else, and the prompt shows on the computer. An older plugin never sends the kind, an older server refuses it, and an older window cannot sign, so each of them leaves the question at the computer.

### Measuring an AI project or application

A project or application a team built, in any language and with any LLM provider, measures itself with a meter it copied from `skills/ai-cost-report/meter/`. The meter writes counts and times only, never a question, an answer or a user; a problem in it never stops the project. Sending to the board is optional and off on the board unless `AI_PROJECTS=1`.

```mermaid
sequenceDiagram
  participant U as User of the project
  participant P as Project's server and meter
  participant F as ai-meter.jsonl
  participant W as webhook.py
  participant D as data/ (SQLite)
  participant A as Admin or viewer
  U->>P: One request
  P->>P: Call the LLM, read the token counts each answer carries
  P->>F: One line: time, outcome, calls and tokens per model
  P->>W: In the background, in batches: POST /projects/ingest with its prj_ key, HTTPS or the same machine only
  W->>W: Check the key, else 401, the rate, else 429, the size, else 413, a browser's Origin is refused
  W->>W: Clean each turn like the report does, drop unknown fields, keep a turn sent twice once
  W->>D: Each turn for 30 days, totals per day and model for 13 months
  W-->>P: 200 with three counts, nothing else
  A->>W: /projects, logged in
  W-->>A: The report on screen, a print version in a new tab to save as an A4 PDF, a CSV
```

Without a board, the skill makes the same report from the file on the project's machine: `report.py` is the same code as `server/board/costreport.py`. The format of a line is in `skills/ai-cost-report/FORMAT.md`.

### Updating the plugin

The server is not trusted: a hijacked server cannot hand out a bad package, because the computer checks the signature against the keys it already has.

```mermaid
%%{init: {"htmlLabels": false, "flowchart": {"htmlLabels": false}}}%%
flowchart TD
  Start["Every 4 hours, or /update"] --> Own{"Own signing key in the package, and no .git folder?"}
  Own -- No --> Stop["Do nothing"]
  Own -- Yes --> Get["Download latest.json"]
  Get --> Newer{"Different version, and not older than the last accepted date?"}
  Newer -- No --> Stop
  Newer -- Yes --> Sig{"Signature check"}
  Sig -- Wrong --> Warn["Warn, do not install"]
  Sig -- "Cannot check, OpenSSH too old" --> Tell["Only say a new version exists"]
  Sig -- Valid --> Button["Show the Update button"]
  Button --> Zip["Download the package"]
  Zip --> Hash{"Checksum and version match?"}
  Hash -- No --> Warn
  Hash -- Yes --> Swap["Keep the old folder as .old, move the new one in"]
  Swap --> Restart["Ask the person to reopen the app"]
```

Rolling back is a new release of the old version: a different version is accepted, while an old signed file with an older date is not, so it cannot be replayed.

### Sending text to an assistant

This applies to the plugin's own tools, used when a computer has no `ai-workers` MCP server; the secret check applies to a separate `ai-workers` server too, in `tool.check`. Gemma runs on the computer when it can run `gemma4:26b`, and is then never asked about; on a computer too weak for it Gemma may run on a server the team set up, which is another machine: the person is asked before each send as for the other two, a secret stops the send, and the text goes straight to Ollama behind Caddy without passing the team board ([INSTALL.md](INSTALL.md), "Gemma on a server"). ChatGPT and Gemini are outside companies.

```mermaid
%%{init: {"htmlLabels": false, "flowchart": {"htmlLabels": false}}}%%
flowchart TD
  Call["Claude calls ask_local, ask_chatgpt or ask_gemini"] --> Secret{"Text for ChatGPT or Gemini holds a key or password?"}
  Secret -- Yes --> Refuse
  Secret -- No --> Check["Ask the permission step of the app"]
  Check --> D{"Decision"}
  D -- Deny --> Refuse["Refuse"]
  D -- Allow --> Run["Run the helper"]
  D -- Ask --> Who{"Does the text leave the computer?"}
  Who -- "No, Gemma" --> Run
  Who -- "Yes, ChatGPT or Gemini" --> Ask["Show the text, ask Send or Do not send"]
  Ask -- Send --> Run
  Ask -- "Do not send, or no answer" --> Refuse
```

### Publishing a release

```mermaid
%%{init: {"htmlLabels": false, "flowchart": {"htmlLabels": false}}}%%
flowchart TD
  Version["Change version in plugin.json"] --> Release["packaging/release.sh<br/>on the signing computer"]
  Release --> Signed["Package, latest.json, signature<br/>in server/releases/"]
  Signed --> Install["Copy server/, run install.sh"]
  Install --> Fetch["Computers find it within 4 hours"]
```

## 4. Design choices

| Choice | How it works | Why |
|---|---|---|
| One route table, one gate (table-driven routing, single entry check) | Every path is in `GET_ROUTES` or `POST_ROUTES` with its permission. `Handler.gate` is the only permission check. A path that is not listed is 404 | A new path cannot forget its check; a test keeps a table of permissions |
| Allow-list on the way out (field projection by role) | `role_view` copies only the fields listed for a role | A new field stays hidden until someone chooses to show it |
| Allow-list on the way in (rebuild, do not trust input) | `clean_payload` rebuilds each send from a fixed list of fields, and again when a row is loaded from the table into memory | A bad send or a damaged file cannot reach the pages |
| Small classes for state (shared base class, one owner per rule) | `Store` keeps a table in memory and writes changed rows in one transaction; `Accounts`, `TvStore`, `RevokedKeys` and `DocumentStore` build on it. `LoginGate`, `IngestGate`, `BotBlocker` each own one set of limits | Each rule lives in one place and can be tested alone |
| Pure logic apart from input and output (functional core, imperative shell) | `hooks/*.ts` are pure, or take their input and output as parameters (`hooks/io.ts`); `register.tsx` is the only file using the app's `$` interface | The logic can be tested without running the app |
| Trust the signature, not the server (signed manifest) | The computer checks a signed manifest with keys in its own package | Taking over the server is not enough to reach staff computers |
| English in the code, Vietnamese in dictionaries (message catalog) | `tx("...")` looks up `*.vi.js`, `webhook_vi.py`, `lang.vi.ts`; the menu bar scripts use `server/menubar/vi.json` and the extension `extensions/manager/_locales/` | One source of text; `tests/check-i18n.py` finds what is missing |
| No outside libraries on the server | Only the Python standard library; the optional receiver only the Go standard library | Nothing extra to install, update or audit |
| One kind of key per door (channel-bound credentials) | A key for the MCP endpoint is looked up only with `TvStore.find(..., side=KIND_MCP)`, and every other lookup leaves such keys out | A key that leaks from an AI tool's settings opens no page, and a TV's or an extension's key does not open the MCP endpoint |

### Storage: SQLite

The server keeps everything in two SQLite files: `data/board.db` for the numbers and `keys/accounts.db` for accounts, apart so a data backup never holds OTP secrets. SQLite comes with Python, so nothing is added to install. It gives transactions, queries across months for the audit log, and room for new tables such as chat. Versions up to 0.24 used one JSON file per table; the server moves them in at its first start. Details: [DATA-MODEL.md](DATA-MODEL.md).

### Considered and not chosen

Written down so a later review does not propose them again without a new reason.

| Idea | Why not |
|---|---|
| Rewrite the Go receiver in Rust | Its memory goes to the connections and the data it holds, not to the language; Rust would be weighed again only for the heaviest part, and only if Go still falls short |
| Put the Go receiver and the Python server on two machines | One machine of 4 cores and 8 GB served 40,000 computers in the measurements; a second machine adds a network hop and a second thing to run |
| `/data` sent as changes since the last read | The cost is in grouping the rows by person, which changes would not remove |
| `gc.freeze()`, a hand-written HTTP loop instead of `net/http` | Decided against in November 2026: not worth the code they add next to what was measured to matter more |
| One cleaning of a send, in one language | The Python server and the Go receiver each clean every send on their own on purpose; shared cases in `tests/contract/` keep the two the same |
| One "accept a send" module shared by `/ingest` and the rows of the receiver | The two ways share only a few lines; the rest differs on purpose: one send against a batch written in one transaction, which side decides the order, when the history is written, where the name and account come from. A shared module would take a flag for each, as wide as what it does. `server/test_two_paths.py` keeps the differences in one table instead |

## 5. Checking changes

```bash
claude plugin test .
npx -y -p typescript@5.9.3 tsc -p tsconfig.json
uvx ruff check .
cd server && python3 -m unittest
cd receiver && go test ./...
python3 tests/connectors/test_connectors.py
python3 tests/appmeter/test_appmeter.py
python3 tests/check-i18n.py --comments
node tests/extension/check-extension.js
node tests/check-map-layout.js
```

`.github/workflows/test-install.yml` runs on each push to a public repository, and anywhere when it is started by hand; a push to a private repository, such as a development copy, skips every job, so there the checks above are run on the developer's computer. The `code-check` job lints the Python code, runs the hooks' tests, every test module of the server (`python3 -m unittest`), `go vet` and `go test` of the receiver, the connector and meter tests, the extension check and the map layout check. A `build` job makes the package and tests the private-data check (`tests/test-check-clean.sh`), the skills' front matter, the two-language rules (`tests/check-i18n.py`) and the maps; the `ubuntu` job then tries installing the plugin, the server and the Go receiver (`tests/linux/test-receiver.sh`), and tests the menu bar script and the .deb (`tests/menubar/test-menubar.sh`, `test-deb.sh`). Three Windows jobs, run only when a push changes something they test or when the workflow is started by hand: one tries installing, reopening the app after `/update`, the connector and the tray icon (`tests/menubar/test-menubar.ps1`); one builds `AI Worker.exe` and `AI Worker.msi`, installs it without admin rights, pairs with a fake server, installs a newer build over the running app, and removes it (`tests/menubar/test-windows-app.ps1`); one builds the plugin's `.msi` and tests it (`tests/windows/test-msi.ps1`). More in [TEST-PLAN.md](TEST-PLAN.md), section 1.

`server/test_webhook.py` compares the field names of the pages with what the server sends, but it only reads the code, so a page change still needs looking at in a browser.

## 6. Known limits

- **Shared send key, for enrolling.** Each computer gets a key of its own (`awd1.…`) in the answer to its first send, and once it has sent with that key only that key sends for it (a key only given binds nothing, so a plugin too old to keep it is not shut out); `--revoke-device` cuts one computer off. Enrolling still uses `INGEST_KEY`, which every install package carries, so a staff member can still enrol a made-up computer under a name not yet tied to one. Once every computer has its own key, `SHARED_KEY_MODE=known-only` or `off` closes that.
- **How many computers.** `MAX_DEVICES` is 300 computers by default, about 100 to 150 people, and one process on one machine takes the sends; it can be raised for a few thousand computers, and the optional Go receiver takes the sends of tens of thousands ([which setup for your size](INSTALL.md#which-setup-for-your-size)). Measured ceilings and what comes next: [BENCHMARK.md](BENCHMARK.md). Sends are limited per computer (a bucket of 20 that refills one a second), so computers behind one shared public address do not stop each other.
- **HTTP without a proxy.** The connection is encrypted only behind Caddy or nginx.
- **People with sudo on the server** can read all numbers and issue accounts for themselves. Keep them few.
- **The audit log's chain** catches a row changed or taken out by hand, not someone who can rewrite the whole database and `audit_head` together: that needs a copy kept outside the server, which is why each sealed day's fingerprint goes to an admin's Telegram each morning and is listed on the Admin page to note down. A day's cost can still be changed during the week it is counted again, and a server with no admin's Telegram linked keeps no copy outside unless someone notes it. The secret and page checks go by the shape of keys and the wording of orders, so a secret with no known shape, or an order worded otherwise, passes.
- **Large files.** The server is split into `server/board/` (settings, login, devices, daily totals, stores, views, pages, packages) with `server/webhook.py` keeping the request handler and routes. `hooks/register.tsx` and `server/static/ops.js` are still large: their parts share state in one closure and have no tests of their own yet, so they wait for those tests before being split. The send of a computer's numbers was the first part to leave `register.tsx`, for `hooks/send.ts`, once `tests/share.test.ts` covered it end to end.
- **The connector knows less than the plugin.** It sends only on an event, so a tool closed without its end event stays on the board for up to 2 hours. A turn that fails sends no event either: seen with Codex CLI 0.164.0, where a refused model request left the session as working. (A turn cut short with Esc sends `Interrupt` instead of `Stop`, and that one is hooked.) The server therefore believes "working" from the connector for 30 minutes after the last send; in Cursor, which has no hook after each step, a turn that runs longer than that shows as idle until it ends. It knows no tokens, cost, quota or model. Its copy of the send key sits in a second place on the computer. Its name and email must be the ones the plugin sends, or the person shows as two rows. Cursor, Gemini CLI and Windows have not been tried in the real tools yet.
- **The MCP endpoint.** Tried in the real tools on macOS only: Claude Code, Codex CLI, and the Chat tab of the Claude desktop app through a claude.ai connector. Cursor, Gemini CLI and every tool on Windows and Linux have not been tried. What a tool reads goes to the company that makes it. A key that reads totals only still shows a team or a leftover group of one or two people through the totals. Calls are logged in the audit table, not a table of their own, so that an older server version can still open the database. More in [SECURITY.md](../SECURITY.md).
- **Asking from Telegram.** Tried with the real Telegram by hand on macOS, and installed on one production server so far, with a chat that reads totals only and, once, a chat that reads each person; of the answers with names in them only the cost answer was seen. What a chat reads goes through Telegram, a third party, and stays in the chat. The allow-list of Telegram's networks is a copy of Telegram's published list: if Telegram moves, the bot stops until the list is updated.
- **Copied files.** `web/` and `server/static/` hold the same `ops.js`, `ops.css`, `ops3d.js`, `i18n.js`, `ops.vi.js`. The packaging script checks that they match. `extensions/manager/mini/` holds copies of `mini.js`, `mini.css` and the logos; `tests/extension/check-extension.js` checks those.
- **The TypeScript type check runs only locally.** `tsc` needs the type files Claude Code writes to `.claude-plugin/types` (not in git), so CI runs ruff and the test suites; run `tsc` before pushing.
