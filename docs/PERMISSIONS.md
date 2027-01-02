[Tiếng Việt](PERMISSIONS.vi.md) | English <!-- i18n-allow -->

# Permission model

Who can see and do what on the team board server. The rules live in one place: the route table at the end of `server/webhook.py` (`GET_ROUTES`, `POST_ROUTES`) and the gate `Handler.gate`. A path that is not in the table answers 404. The test `test_webhook.py` holds a copy of the table and fails if the two differ.

## 1. Who is calling

| Caller | Proves itself with | Role on the server |
|---|---|---|
| Employee computer (plugin, connector) | Its own key (`awd1.…`) in the `Authorization` header, or `INGEST_KEY` until it has one | None: may only send numbers for itself and download signed updates |
| Admin | Account name + 6-digit OTP, then a session cookie (8 hours) | `admin` |
| Manager | Account name + OTP, session cookie (8 hours) | `viewer` |
| Admin or manager with Telegram linked (optional) | Telegram's signature checked with the bot token (5 minutes, once), session cookie | Their own role; admin changes still ask for the OTP |
| Wall account | Account name + OTP, session cookie (7 days) | `wall` |
| TV screen | Pairing key approved by an admin (30 days, renewed while used) | `wall` |
| Menu bar icon | Pairing key, approved by a manager with their own account and OTP, at most 2 computers per account | Always `wall` |
| Browser extension | Pairing key in the `Authorization` header, approved by an admin | Always `wall` |
| Claude plugin of a manager (`/ai-worker:board`) | The same pairing key as the extension, approved by an admin; named "plugin" in the list and the audit log | Always `wall`: Claude on that computer reads names, states, cost and quota, never an email or an IP |
| AI tool that speaks MCP (Claude Code, Codex CLI, Cursor, Gemini CLI) | A key of its own in the `Authorization` header, asked for on `/mcp/connect` and approved by an admin. It opens `/mcp` only, and no other key opens `/mcp` | Always `wall`, given as text. The admin chooses whether the key reads each person, or team and office totals only |
| Telegram chat (only with `TELEGRAM_ASK=1`, which makes the installer set up the bot process that talks to Telegram) | Nothing of its own: the bot process on the server hands over each message with the sender's Telegram number, and the chat counts once an admin has approved its 8-digit code. The number opens nothing else | Always `wall`, given as a few lines of text. The admin chooses whether the chat reads each person, or team and office totals only |
| AI project or application your team built (only with `AI_PROJECTS=1`) | A key of its own (`prj_…`) in the `Authorization` header, made by an admin on the Admin page and shown once. It opens `/projects/ingest` only, and no other key opens that path; a request with an `Origin` header (a browser) is refused | None: it may only send what it measured |

The server does not trust the IP of a request unless the request comes through the local proxy (`TRUST_PROXY`). The office IP allow-list is enforced by Caddy or nginx in front, not by the webhook.

## 2. What each role sees

| Data | `admin` | `viewer` | `wall` |
|---|---|---|---|
| The board (diagram and map of offices), status, cost, tasks, quota | Yes | Yes | Yes |
| Email | Yes | Yes | No: replaced by a short code made with a secret kept in the keys database, the same after a restart |
| Name that is an email or IP | Yes | Yes | No: shown as "Device xxxxxx" |
| The code of each person's row (`row`, only with `RECEIVER=1`), which the Go receiver's live feed puts its numbers on | Yes | Yes | Yes: 12 characters made with the same secret under another label, so it gives back neither the email nor the name, and is not the code above |
| Internal IPs, accounts typed by staff | Yes | Yes | No |
| Team plan spend | Yes | Yes | No |
| Use by week and month, per office and per person (totals per day, kept 13 months) | Yes | Yes | No |
| The whole team's cost on each of the last 7 days, one number per day (the chart of the menu bar window) | Yes | Yes | Yes |
| How many times ai-worker stopped something across the team in the last 7 days, counts only (`blocked7d`) | Yes | Yes | No |
| Work handed to ChatGPT, Gemini or Gemma: one record each, who, which helper, lengths, what stopped it, what the check of the answer found, a fingerprint of the prompt; never the text | Yes | No | No |
| Computer groups with no name | Yes | No | No |
| Networks that joined an office by themselves, and the office suggested beside a group with no name | Yes | No | No |
| The province one Mac said beside a group with no name (`PLACE_HINT=1`); never by person, never coordinates | Yes | No | No |
| Text board `/board` | Yes | Yes | No |
| `/admin` page and installers | Yes | No | No |

The fields each role receives are fixed in `server/board/views.py` (`COMMON_FIELDS_BY_ROLE`, `PERSON_FIELDS_BY_ROLE`). A field not listed there is never sent. `/data?scope=org` and `/data?scope=branch:<id>` ([RECEIVER.md](RECEIVER.md), section 3) are cut from the same view of the same role, plus totals per branch that hold numbers only, so a scope never shows a role more than plain `/data`. Use by week and month has its own lists in the same file (`USAGE_FIELDS_BY_ROLE`, `USAGE_OFFICE_FIELDS_BY_ROLE`, `USAGE_PERSON_FIELDS_BY_ROLE`), empty for `wall`: it is on `/board` only, so a TV screen, a menu bar icon, the browser extension, a manager's plugin and the MCP endpoint, which all read as `wall`, get none of it.

## 3. What each role can do

| Action | Path | Who | Extra check |
|---|---|---|---|
| Send numbers | `POST /ingest` | Computer with its own key, or `INGEST_KEY` while it has none and `SHARED_KEY_MODE` allows it | A key sends only for its own computer; the computer stays tied to the person of its first send; a revoked computer is refused. From outside `OFFICE_NETS` (or marked so by Caddy): only the own key of a computer an admin let send from any network, else 403 |
| Ask where to send now | `GET /ingest/route` | Computer with its own key (the shared key: 403) | Writes nothing; an empty list unless the Go receiver takes this computer's sends. From outside the office: as for `/ingest` |
| Say whether a computer may use Gemma on the server | `GET /gemma/auth` | Computer with its own key (the shared key: 403) | Asked by Caddy in front of Ollama with the head of the request only: the text for Gemma never reaches the team board. Writes nothing. A revoked computer is refused. From outside the office: as for `/ingest` ([INSTALL.md](INSTALL.md), "Gemma on a server") |
| Download an update | `GET /releases/...` | Computer with its own key or `INGEST_KEY` | The computer checks the signature before installing. From outside the office: as for `/ingest` |
| Cut a computer off (Revoke), or let it enrol again (Let back) | `POST /admin/device-revoke`, `POST /admin/device-forget` | `admin` | Re-enter OTP, valid 5 minutes; written in the Admin log |
| Link a computer to the new email or name it sends (Change email) | `POST /admin/device-relink` | `admin` | Re-enter OTP, valid 5 minutes; only to the person the computer itself asked for with its own key; written in the Admin log with the person before and after |
| Let a computer send from any network, or take it back | `POST /admin/device-roam` | `admin` | Re-enter OTP, valid 5 minutes; only a computer sending with its own key; written in the Admin log |
| Set or turn off the Gemma server the staff computers are told of | `POST /admin/gemma-server` | `admin` | Re-enter OTP, valid 5 minutes; `https://` only; written in the Admin log with the old and the new address |
| Set the lowest plugin version, the automatic update and when a silent computer leaves the board | `POST /admin/plugin-policy` | `admin` | Re-enter OTP, valid 5 minutes; written in the Admin log with the old and the new values |
| Delete a silent computer from the board, with its numbers | `POST /admin/device-delete` | `admin` | Re-enter OTP, valid 5 minutes; refused for a computer that sent in the last 12 minutes; written in the Admin log |
| Check a Gemma server before saving it | `POST /admin/gemma-check` | `admin` | Reads only: asks the address with no key and Ollama on the server itself for its models; written in the Admin log |
| Name locations, mark the sales team, load the Team CSV | `POST /locations`, `/team-sale`, `/team-csv` | `admin` | Same-origin request |
| Create, delete, change role of accounts; end sessions | `POST /admin/accounts`, `/admin/sessions` | `admin` | Re-enter OTP, valid 5 minutes |
| Approve, rename, revoke TV screens, extensions, keys for AI tools and Telegram chats; choose what such a key or chat may read; allow a chat the window inside Telegram, from the office network only or from **Any network** | `POST /admin/tv-*` | `admin` | Re-enter OTP, valid 5 minutes |
| Reload a TV screen | `POST /admin/tv-reload` | `admin` | Same-origin request |
| Approve own menu bar icon | `POST /mini/pair` | Account with role `admin` or `viewer` | That account's OTP |
| Hand the menu bar window over to the browser, change its settings, unpair it | `POST /mini/handoff`, `/mini/settings`, `/mini/unpair` | The menu bar's own login | Same-origin request (`/mini/handoff` when an `Origin` is sent) |
| Ask for a pairing code and wait for its approval (TV, browser extension) | `POST /tv/request-code`, `/tv/poll`, `/ext/request-code`, `/ext/poll` | Anyone; the extension's paths only from an extension origin | The code does nothing until an admin approves it on `/admin`; limited per IP |
| Unpair a browser extension from its side | `POST /ext/unpair` | The extension's own key, from an extension origin | Ends that key only |
| Link or unlink one's own Telegram | `POST /telegram/start`, `/telegram/unlink` | Logged-in account that is not `wall` | Linking needs the 6-digit code and a one-time step |
| Re-enter the OTP before an admin change | `POST /admin/confirm` | `admin` | 5 wrong codes stop it; valid 5 minutes |
| Read the last 24 hours for the replay | `GET /history` | Logged in (`wall` too) | Filtered by role, as `/data` is |
| Ask for a key for an AI tool | `GET /mcp/connect`, `POST /mcp/request-code`, `/mcp/poll` | Anyone the IP allow-list lets in | The request must come from the board's own page. Nothing is given out until an admin approves the code |
| Read the board from an AI tool | `POST /mcp` | AI tool with a key for the MCP endpoint | Read-only. 120 requests per key in 10 minutes; a web page on another site is refused; each call of the tool is logged for 3 months |
| The board's window inside Telegram: trade Telegram's signed fields for a session, read the wall view (the team's totals alone for a chat that reads totals only), read and set its own chat's alerts, disconnect its own chat | `POST /tg/session`, `GET /tg/data`, `GET /tg/state`, `POST /tg/settings`, `POST /tg/unpair` | A chat an admin approved and allowed the window, from the office network unless an admin chose **Any network** for it; the session from `/tg/session` in the Authorization header | Off (404) unless `TELEGRAM_APP=1`. Telegram's signature checked with a key derived from the bot token, fields at most 5 minutes old; session in memory, 1 hour after last use, 12 hours at most, 3 per chat; the chat is found again on every call. 10 sessions per IP a minute, 20 per chat in 10 minutes, 60 reads per session in 10 minutes |
| Pair one's own computer with one's own Telegram chat, and see only those computers in the window | `POST /phone/code` (the computer), `POST /tg/phone-pair`, `POST /tg/phone-unpair`, `GET /tg/phone` (the window) | The computer's own key (`awd1.`), never the shared key or a web page; then the window's session of a chat an admin allowed | Off (404) unless `TELEGRAM_APP=1`. A 12-letter code, once, 10 minutes; 5 codes per computer and 5 tries per chat in 10 minutes; at most 3 computers per chat. Each step logged |
| Approve one permission prompt of one's own computer from the phone | `POST /approve/away`, `/approve/open`, `/approve/poll` (the computer), `POST /tg/approve` (the window) | The computer's own key; the window's session of the chat paired with that computer, and the away code the computer showed once in 30 days (again after unpairing or pairing again). Never an admin for someone else | Off (404) unless `TELEGRAM_APP=1`, `PHONE_APPROVE=1` and the admin's switch are all on, and then only in the person's away mode (4 hours, 8 at most). Only the kind of tool is sent, and inside or outside the working folder for a file; files that look secret, hook questions and tools that send or change things never; shell commands only with `PHONE_APPROVE_SHELL=1` and `/ai-worker:phone shell on`, in a sealed box the server cannot read, answered with the phone's signature, which the computer checks; allow once or deny, once, within 2 minutes; 5 wrong codes lock the chat for 10 minutes. Requests and away modes in memory only; which chats typed the right code, and when, in `board.db`; every step logged |
| Turn approving from a phone on or off | `POST /admin/phone-approve` | `admin` | Re-enter OTP, valid 5 minutes; refused unless `PHONE_APPROVE=1`; every admin chat is told; off ends every away mode at once |
| Verify one's own phone for 30 days, in place of the away code | `POST /admin/phone-verify` | `admin` | Re-enter OTP, valid 5 minutes; only the chat of the Telegram linked to that admin's own account, and only once it is paired with a computer; refused while approving from a phone is off; logged as `approve-verified-admin` |
| Let admins into one's own computer without asking, for a while | `GET`/`POST /app/staff/viewer/open` | The Tunnel of a staff computer, recognised by its Tunnel address (no web page, no `Origin`) | The person turns it on in the tray (`viewer-open` on the Tunnel's local socket or pipe, which only the signed-in person or an administrator reaches). The board only shortens or refuses: 0 hours or no board means no door. Refused while a Viewer session is on, so an admin inside cannot open it from there; a timed task could still do it later, which is why every step is logged and every admin chat is told. 60 calls per 10 minutes. The one-off password is in the board's memory only. On a Mac or Ubuntu the signed-in person can read their own computer's door password |
| Fetch the Tunnel update for one's own computer, and say how it went | `GET /app/staff/tunnel/<target>`, `GET /app/staff/tunnel/<target>/package`, `POST /app/staff/tunnel/state` | The Tunnel of a staff computer, recognised by its Tunnel address (no web page, no `Origin`) | Only an update an admin opened to all, or one for a computer ticked **Try first**; the computer checks the signature with keys compiled into it, the board only hands out. Downloads and results logged; limited per address |
| Send a Tunnel update to one computer first, or to all | `POST /admin/tunnel-update-pilot`, `POST /admin/tunnel-update-release` | `admin` | Opening to all asks for the OTP again (5 minutes) and takes only a serial on offer; it is never lowered. Both logged |
| Set how long staff may let admins in without asking | `POST /admin/viewer-open-limit` | `admin` | Re-enter OTP, valid 5 minutes; 0, 1, 4, 8 or 12 hours; lowering it shortens open doors at once, 0 closes them |
| Control a staff computer through an open door, or close it | `POST /admin/viewer-open-control`, `POST /admin/viewer-open-close` | `admin` | Only while the door is open. Control hands this admin the door's password and is logged; the Viewer session it starts is logged and told to every admin chat. Close ends a session at once |
| Hand over a message from a Telegram chat and get the answer to send | `POST /bot/telegram` | The Telegram bot process on the server itself, with `TELEGRAM_ASK_KEY` | Off (404) unless `TELEGRAM_ASK=1`. Only a direct call from the same machine: a request that came through the proxy gets 404, a login or any other key gets 401. Private chats only; 20 messages per chat in 10 minutes; each answer with numbers is logged for 3 months, never the words typed |
| The optional Go receiver: write a batch of rows, pass on a send as it came, read the numbered policy, the hour books and the table of people (each computer's row code and branch, no name, email or address) | `POST /internal/rows`, `POST /internal/ingest`, `GET /internal/policy`, `GET /internal/devices`, `GET /internal/people` | The receiver on the server itself, with the internal code of its file of secrets | Off (404) unless `RECEIVER=1`. Only a direct call from the same machine with the internal code: anything else, a login included, gets 404. A send passed on has its own key checked as on `/ingest` ([RECEIVER.md](RECEIVER.md)) |
| Get a ticket to the board's live feed | `POST /sse/ticket` | Any logged-in account or TV screen | Off (404) unless `RECEIVER=1` and `RECEIVER_LIVE_URL`, `RECEIVER_BOARD_ORIGIN` are set. The request must come from the board's own page. Any scope of `/data?scope=`; the ticket lives 5 minutes and carries the role, the scope and a code of the session, no name ([RECEIVER.md](RECEIVER.md), "The live feed") |
| Read the board's live numbers | `GET /live`, `GET /live/snap` on the Go receiver | A page of `RECEIVER_BOARD_ORIGIN` with a ticket that is still good, for the scope it asks | The same numbers for every role, and only numbers and row codes: no name, email or address. Cut within about 20 seconds once the session is closed |
| Send what an AI project or application measured | `POST /projects/ingest` | The project's own server, with its key | Off (404) unless `AI_PROJECTS=1`. Refused from a browser. Each turn cleaned by the report's code (unknown fields dropped, bad turns refused, turns older than 30 days refused) and kept once per key and `turnId`. 120 sends per key in 10 minutes, 256 KB and 500 turns per send, 100,000 turns per key a day |
| Read and download the report of an AI project or application | `GET /projects`, `/projects/report.html`, `/projects/report.csv` | `admin`, `viewer` | Off (404) unless `AI_PROJECTS=1`. The print version opens in its own tab and runs no script |
| Make a key for an AI project or application; paste prices of your own; delete the numbers of a project whose key is revoked | `POST /admin/project-key`, `/admin/project-prices`, `/admin/project-delete` | `admin` | Re-enter OTP, valid 5 minutes. Rename and revoke the key with `/admin/tv-*`. Deleting is refused while the key works |

## 4. Guards

- **At least one admin:** the server refuses to delete or demote the last admin.
- **Wrong OTP:** 5 wrong codes from one address in 15 minutes lock that address. 20 wrong codes on one account in 15 minutes lock that account, so a stranger cannot lock the whole site.
- **Probing:** an address that is not logged in may make 60 requests a minute; past that, or after 20 answers of 401 or 404 in 10 minutes, it is blocked for 15 minutes.
- **Telegram:** linking needs the 6-digit code and a one-time step tied to that session, so a stolen session or a link sent by someone else cannot add a Telegram. One Telegram per account; wall accounts cannot use it. Reissuing a key or making an account a wall account unlinks it.
- **Account limit:** 200 accounts, 20 TV screens, 50 keys for AI tools, 20 keys for AI projects and applications, 50 Telegram chats (10 waiting), 300 computers by default (`MAX_DEVICES` raises it).
- **Every refusal and every change is written to the audit log** (table `audit` in `board.db`), with who, role, IP and path. CSV content is not copied into it. Each day of cost totals is sealed into the same log once it is no longer counted again; only admins see the seals, on `/admin`, and only a Telegram chat linked to an admin account gets the morning message with the day's fingerprint (day, number of rows, fingerprint: no name, no money).
- **If every admin is lost:** someone with sudo on the server runs `sudo bash manage-otp.sh --rescue <name>` in the `server/` folder. See [USER-GUIDE.md](USER-GUIDE.md).
