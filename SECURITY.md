[Tiếng Việt](SECURITY.vi.md) | English <!-- i18n-allow -->

# Security policy

## Reporting a problem

Please do not open a public issue for a security problem: anyone could use it before it is fixed.

1. Report it privately on GitHub: the **Security** tab of this repository, then **Report a vulnerability**.
2. If that is not possible, send a direct message on Telegram to [t.me/anhle9x](https://t.me/anhle9x) and say you have a security report; details are then sent the way we agree.

Include what is affected (plugin, server, installer, menu bar), the version, and the steps to see the problem. Do not send real people's data.

## What happens next

- You get an answer within 7 days.
- A confirmed problem is fixed in the next release, and you are credited in the release notes unless you prefer not to be.
- Please keep it private until the fix is out, or 90 days at the latest.

## Supported versions

Only the newest release receives security fixes.

## What the project is designed against

AI Worker is designed to defend against these eight common web risks, from the OWASP Top 10 list of 2013. The code was reviewed with AI assistants and the main attacks were replayed on a test copy. No independent security firm has audited it, and no software can promise to have no flaws.

| Risk | What the product does | What remains |
|---|---|---|
| **Cross-Site Request Forgery (CSRF)** | The session cookie is `SameSite=Strict`. A request with a wrong `Origin` is refused, and admin changes also refuse a missing one. Sending numbers uses a key in a header, not a cookie | Older browsers without `SameSite` rely on the `Origin` check alone |
| **Cross-Site Scripting (XSS)** | Server pages escape values and page scripts insert data as text. Server pages send a Content-Security-Policy that allows scripts from the same site only | The policy allows inline styles. The on-computer page has no such policy; it shows only data from that computer |
| **Injection** | The server runs no shell commands, and its SQLite queries take values only as parameters, never as text joined into the query. File requests are checked against a fixed list or pattern. The plugin starts programs with a list of arguments. Text for ChatGPT goes through standard input, and Gemini is refused if it would start through a Windows `.cmd` or `.bat` launcher | A document can still try to steer a helper through the text it receives. ChatGPT runs in a read-only sandbox for this reason |
| **Broken authentication** | Each account has its own OTP key, and a code works once. Wrong tries are limited per IP and per account. Session tokens are random and expire; cookies are `HttpOnly`, and `Secure` over HTTPS. Each computer sends with a key of its own, signed by the server and good for that computer only; an admin can revoke one. Changing accounts, paired devices or keys needs the OTP code again | OTP is the only login factor, so keep the IP allow-list on. With Telegram login turned on, the bot token can sign anyone's login: keep it only in the server's env file |
| **Insecure direct object references** | Viewers and wall screens get one view filtered by role, with no way to ask for a record by ID. Actions on a chosen account or screen are for admins only | Viewers see everyone's numbers by design. Anyone with the shared send key can send under a name not yet tied to a device |
| **Missing function-level access control** | Every path is listed with its permission, and one gate checks them all. A path not listed is 404. A test pins what each role gets on each path. The server checks, it does not just hide buttons | A new path must be added to that table by whoever writes it |
| **Security misconfiguration** | There are no default accounts or keys, and the server will not start without `INGEST_KEY`. Behind Caddy it listens only inside the server. The service runs as its own user with limited rights; key and data files are private to it | You must set your own IP list, turn on HTTPS and keep the number of sudo users small |
| **Sensitive data exposure** | Chat content, file names and project names are never sent. Wall screens get no emails or internal IPs. TV sessions are stored as hashes, the log holds no keys, and files that look like secrets are recorded by name only. Totals per person per day (cost, tokens, tasks delegated) are shown to admins and viewers only | Without HTTPS the numbers travel unencrypted. Where they are turned on, the board also learns where staff are: the province of a Mac with the location app (`PLACE_HINT=1`) and a hashed router mark (`ROUTER_MARK=1`); both are off by default and the employee notice has the line to add. The totals per day stay for up to 13 months with the person's name and account email, far longer than the 30 days of a computer's own row: tell staff, and delete a person's rows with `webhook.py --forget-usage` when that is needed. A copy of the database made before a schema upgrade sits next to it for 30 days. OTP keys are sealed in the accounts database with a key kept in `/etc`, root only, so a copy of the database or of a backup of `/opt` logs nobody in; the running service and sudo users can still open them. The install package holds the send key |

### What the plugin stops on the computer

- **Secrets leaving:** text for ChatGPT or Gemini that holds what looks like a key, a token or a password is not sent, whatever the permission mode. The check knows the shapes of common keys and `.env`-style settings; a secret with no recognisable shape can still pass.
- **Secrets in git:** before Claude runs `git commit`, the lines it adds are read the same way, and a commit that holds one is put to the person. A commit the person makes outside Claude is not checked.
- **Risky commands:** deleting a whole folder, `git reset --hard`, `git push --force`, `git clean`, running a downloaded script at once, turning off Gatekeeper, writing straight to a disk and `chmod 777` are put to the person in every mode. Deleting build folders and folders in the system's temporary folder is not asked about, also when the command names that folder in a variable (`d=$(mktemp -d)`), as long as nothing else in the command can change the variable.
- **Pages that try to steer Claude:** text from the web, a search or a browser that gives orders to an AI is flagged to Claude and to the person. It is found by wording, so a page that says the same thing differently passes; the result is never withheld.
- **Repositories that set up the AI themselves:** when a session starts in a repository, its `.claude/settings.json` and `settings.local.json` (hooks, programs Claude Code runs, rules that let every command through, the mode that asks nothing, variables that send Claude's traffic elsewhere), its `.mcp.json` (MCP servers and the command each runs), its `CLAUDE.md`, `CLAUDE.local.md` and `AGENTS.md` (text aimed at an AI, commands that download and run a script or delete a folder) and the slash commands, agents and skills under `.claude/` are read. What is new or changed since the last look is named to the person in one line and to Claude for the session. Nothing is blocked, and a hook or an MCP server of the repository may already have run by then: Claude Code itself asks only once whether to trust a folder, without saying what is in it, and runs them with no question with `claude -p`. A repository first seen whose files are all older than 14 days is remembered without a word; the plugin keeps a fingerprint of each finding and of the folder, never its path or a file's text. The idea comes from the security notes of Tencent LoopForge.
- **Helpers' answers:** what ChatGPT, Gemini or Gemma sends back is read for keys and passwords, text aimed at an AI and commands that cannot be undone before Claude uses it; Claude is told what was found, and so is the person. The same limits apply: it is found by shape and wording, and the answer is never withheld.
- **Gemma on a server:** Gemma keeps data on the computer only when it runs there (`gemma4:26b`). A computer too weak for it may be given a Gemma server: the text then crosses the network to that server, over HTTPS only, straight to Ollama behind Caddy and never through the team board's program. The person is told which server and asked before each send, text holding a key or a password is not sent, and work meant for the computer's own Gemma never moves to the server by itself. A computer that runs Gemma and has the server too keeps sensitive data on the computer by rule, and when the server fails it answers itself, so a failure never sends more out. Who runs that server can read what is sent to it: set it up only on a machine your organisation controls.
- **A record of each handoff:** each piece of work handed to a helper leaves a line in the server's chained audit log, with the helper, the lengths, what stopped it and what the check found, and a fingerprint of the prompt salted on the computer. Never the prompt or the answer; admins only.

On the server, the Admin page shows how many of these happened across the team in the last 7 days (counts only), points out keys for AI tools unused for 30 days, and checks that no line of the audit log was changed or taken out by hand. Each line carries the fingerprint of the one before; someone who can rewrite the whole database and its last fingerprint is not caught, so a copy has to live outside the server: each day of cost totals is sealed into the chain once it is no longer counted again (a week), the Admin page lists the fingerprints of the sealed days and says if a sealed day was edited, and each morning a Telegram chat linked to an admin account gets the newest fingerprint (day, number of rows, fingerprint; no name, no money). A day can still be changed during the week it is counted again.

### Computer keys and sending from outside the office

Each computer sends with a key of its own, and chosen computers may send from any network. What to know:

- **A computer's key is its own.** The server gives it in the answer to the computer's first send (`awd1.…`, signed by a secret kept in `keys/`). From then on the shared send key in the install package cannot send for that computer.
- **What the shared key may still do is a setting.** `SHARED_KEY_MODE` is `allow` (a new computer enrols with it, the default), `known-only` (only computers already on the board) or `off`. If a package leaks, set `known-only`: no new package is needed.
- **One computer is cut off on the Admin page** with **Revoke** and the OTP code entered again: its key stops at once and the shared key cannot bring it back. `webhook.py --rotate-device-secret` gives every computer a new key if the signing secret may have leaked.
- **Sending from outside the office is off until you set it up,** and then only for computers an admin set to **Any network**, one by one, with the OTP code entered again. From outside, the proxy lets through only a request to `/ingest` or `/releases/` that carries a computer's own key; the shared key sends nothing from outside. The board's pages, login and `/mcp` stay inside your networks.
- **What remains:** while `SHARED_KEY_MODE` is `allow`, someone who holds the package can enrol a new computer under a false name. A computer let send from any network shows the board the addresses it sent from, a home address included: tell the person first. A stolen computer keeps sending until an admin presses **Revoke**. A CDN or another proxy in front of Caddy makes every computer look outside, so this setup is not for that case.

### The Go receiver (optional)

Only for a large organisation, and off until `server/install-receiver.sh` sets it up ([docs/RECEIVER.md](docs/RECEIVER.md)). It is a second program that listens on an address of its own. What to know before turning it on:

- **It is a second door to the server,** over TLS that it speaks itself, not behind Caddy. It checks a computer's own key itself, passes a send with the shared key to the webhook, which checks it as always, and gives a board its live numbers only with a ticket; everything else is refused.
- **It decides nothing about people.** Logins, roles, names and the data stay with the webhook. The receiver holds no name and no email and writes no file; the live numbers it gives a board carry a code for each row, never a name.
- **It runs as the webhook's account, never root,** with the one right to listen on a low port, a memory ceiling, and a setting that makes the kernel stop it before the webhook when memory runs out.
- **The file of secrets** (`keys/receiver-secrets.json`, readable by that account only) lets the receiver check computer keys and tickets. Whoever holds it can make a key for any computer and send numbers as it, but cannot read any data. It stays on the server; `--rotate-device-secret` replaces what is in it.
- **The paths the receiver uses on the webhook** (`/internal/…`) answer only a call from the machine itself with an internal code. From anywhere else they are not there.
- **A ticket for the live numbers** is given only to a logged-in session on the board's own page, lasts 5 minutes, and is for one scope. The receiver cuts a feed within about 20 seconds of the session ending.
- **It bounds what one flood can take:** connections, the memory of bodies being read and of rows waiting, and the pace it asks of the computers. Past a bound a computer is told to come back, and nothing it sent before is lost.
- **What remains:** it does not check the list of office networks itself. Where that list is set, a computer kept **Office only** is never told the receiver's address; only a computer set to **Any network** goes there, and then from anywhere. Its certificate is yours to renew. It has been measured with fake computers up to about 40,000 to 50,000, and used for real by one organisation with a few computers; no outside firm has reviewed it.

### The My sessions page on Linux

Ubuntu's default Firefox, a snap, may not read hidden folders, so on Linux `/me`, **Open board** in the tray icon and **Close** in the setup window do not open `~/.local/share/ai-worker/index.html` as a file. They run `serve.py` from that folder, a small server of the Python standard library that listens on `127.0.0.1` only, answers only under a secret first part of the path (24 random bytes, kept in `page-server.json` that only the account can read), refuses any other `Host` (against DNS rebinding), serves only the page's own kinds of file (HTML, scripts, styles, images: never the secret file or `serve.py`), never leaves the folder, and stops after 30 minutes with no request. Another account on the same computer can reach the port but not the page without the secret. macOS and Windows still open the file.

### The connector for Codex, Cursor and Gemini CLI

The connector (`connectors/`) is optional and separate from the plugin. What to know before allowing it:

- **It runs as a hook inside another company's tool,** with the rights of the person who uses that tool. Each tool hands the hook its event, and that event holds the prompt or the answer. The hook reads the session id and whether the last message ends with a question mark; it stores and sends neither the prompt nor the answer. The whole hook is one short file you can read: `connectors/ai-worker-hook.sh` (Windows: `ai-worker-hook.ps1`).
- **It holds a second copy of the send key,** in `~/.local/share/ai-worker/connector/config`. On macOS and Linux only that account can read the file; on Windows it sits in the person's profile folder. The key gives the same rights as the plugin's copy: sending numbers, nothing else.
- **It changes other tools' settings.** The installer adds hooks to `~/.codex`, `~/.cursor` and `~/.gemini`, keeps a copy of each file it changes, and `--uninstall` takes the hooks out again. Codex runs them only after the person has reviewed and trusted them with `/hooks`; the installer never skips that step.
- **It has no signed update.** The connector does not update itself; a new version arrives only when someone runs its installer again from a package they trust.
- **What remains:** a person can send false counts under their own name, as with the plugin. Cursor, Gemini CLI and the Windows files have not been tried in the real tools yet.

### The MCP endpoint

The server has one read-only path, `/mcp`, where an AI tool that holds a key reads the board's numbers. What to know before approving a key:

- **It gives what a wall screen gets and nothing more:** names, states, cost and quota. Emails, IPs and device ids never go out, whatever the request asks.
- **Each key is approved by an admin,** with the 8-digit code flow of the TV screens and the OTP code entered again. The admin chooses whether the key reads each person or team and office totals only. The server stores a hash of the key; the Admin page shows its first characters.
- **A key opens `/mcp` only, and no other key opens `/mcp`:** not a wall screen's, an extension's or a plugin's key, the send key or a login session. Cookies are ignored there, and a request from a web page on another site is refused.
- **Limits:** 120 requests per key in 10 minutes, at most 50 keys, a message of at most 16 KB. Wrong keys count as probing, so an IP that keeps trying is blocked for 15 minutes. A key lapses after 30 days without use and after 1 year at most; revoking stops it at once, and a later use of it is written to the log.
- **Each read is logged for 3 months:** which key, which tool, which IP. The question a person asked never reaches the server.
- **The IP allow-list covers it.** With the Caddy template, `/mcp` answers only inside your networks. `MCP=0` takes the path away.

What remains:

- **What a tool reads goes to the company that makes the tool,** as part of the person's question: names and costs of colleagues, unless the key reads totals only. With totals, offices of fewer than 3 people share one row, but a team or a leftover group of one or two people still shows through the totals.
- **The key sits unencrypted on the person's computer,** in an environment variable or in the tool's settings file. Whoever copies it can read the same numbers from inside your networks until it is revoked.
- **The code says nothing about who is asking.** Someone on your network can ask for a code and try to get an admin to approve it. The approval card names the kind of key and the asking IP; approve only a code the person read to you themselves.
- **A name is text a staff member typed.** It could be written to steer the AI tool of whoever asks, and some of those tools can run commands. The server keeps only letters, digits and a few marks in a name, cuts it to 40 characters and tells the tool that names are data. That lowers the risk; it does not remove it.
- **Without HTTPS the key travels unencrypted,** like the rest of the board.
- **claude.ai and the Chat tab of Claude Desktop are off by default.** They connect from Anthropic's servers, so the allow-list refuses them. [docs/INSTALL.md](docs/INSTALL.md) shows how to let Anthropic's addresses reach `/mcp` and nothing else. Once you do, `/mcp` answers anyone who comes through claude.ai, and the key is the only thing in the way. Tried once, from the Chat tab of the Claude desktop app: it worked, and Claude called the tool without asking the person first, so the key's scope is what decides what goes out.
- **Tried in three places, all on macOS:** Claude Code 2.1.318, Codex CLI 0.164.0, and the Chat tab of the Claude desktop app through a claude.ai connector. Cursor, Gemini CLI, and every tool on Windows and Linux have not been tried yet.

### Let IT see my screen

Off until an admin turns it on with the switch on the Admin page (Admin role, OTP again, audit log, every admin told on Telegram); while it is off every path of it is 404. `SHARE_SCREEN=0` in `/etc/ai-worker.env` locks it off. A person shows their screen to one admin, in the browser. What to know before turning it on:

- **It can show a screen and nothing more.** View only: no sound, no keyboard or mouse, no file, no recording. The browser asks the person each time and picks what is shown (screen, window or tab), and keeps its own sharing mark on while it lasts.
- **It starts from the person.** The plugin asks for a one-time link with the computer's own key (`awd1.`; the shared send code and web pages cannot), good for 10 minutes. An admin can also make one, with the OTP entered again, for a computer where Claude does not work; the Admin page then warns that the name is not checked.
- **Who can view:** the Admin role only, with the OTP entered again, and only by typing the 4-digit code the person reads out. Wrong codes are counted, 5 per admin in 10 minutes. The person's page then names the admin, and only a click on **Share** opens the picker; **Refuse** or closing the page shares nothing.
- **Limits:** one admin per session, 30 minutes at most, 10 sessions at once and 3 per IP. A side silent for 45 seconds ends the session, and either side can stop it. A code nobody took, or a request not answered, ends after 10 minutes.
- **What is logged:** `share-ticket`, `share-request`, `share-claim`, `share-claim-failed`, `share-allow`, `share-refuse` and `share-end` in the audit log: who viewed whom, both IPs, the device, how many seconds. Never a picture, an offer or an answer. When the person says yes, every Telegram chat linked to an admin account is told who is looking at whose screen (names only), so a taken-over admin account is seen by the others.
- **The server never sees the picture.** It passes the two short descriptions the browsers trade (kept in memory, never in a log) and the picture goes from browser to browser, encrypted. Only `/share` may capture a screen: every other page sends `Permissions-Policy: display-capture=()`.
- **Opening it to people away from the office** (the commented block in `aiworker.caddy`) lets in only the page, its own paths with the one method each uses, and a ticket request that carries a computer's own key. The Admin page and everything else stay behind the IP list.

What remains:

- **A taken-over server can lure a person.** Whoever controls the server can serve a fake `/share` page, with an admin's name on it, and ask the person to click **Share**. It still cannot control the computer, and the browser still asks and shows its own mark; but a person who clicks sees their screen shown to someone they did not expect. That is why it is off by default, and why the Telegram notice and the audit log exist: they do not stop it, they make it seen. Tell people to share only after they have read their code to someone they know.
- **The relay must not be a way in.** Across networks the pictures pass through your own coturn. Keep the `denied-peer-ip` lines of `server/coturn.conf.example` for the private, loopback and link-local ranges and the tunnel's range; without them a person could ask the relay to reach the inside of your network. Give it its own secret (`SHARE_TURN_SECRET`, 32 characters or more), a short port range and a quota.
- **What a person shows is their choice.** A whole screen can hold anything that is open on it. Say so in the notice to staff ([docs/employee-notice.md](docs/employee-notice.md)).
- **Tried:** the server's unit tests, and one run between two tabs of a Chromium-based browser on the demo, with the picker replaced by a test picture. Not yet the real picker, Safari, Firefox, Windows, coturn on a real server, or a run across networks.

### AI projects and applications

Off unless `AI_PROJECTS=1`. A project your team built sends the counts its `ai-cost-report` meter measured to `/projects/ingest`. What to know before turning it on:

- **It holds counts and times only:** per turn, how long it took, how it ended, and per model the provider, the model's name, calls, errors and tokens. Never a question, an answer, a user or an error message: the meter does not have them, and the server keeps only the known fields of each turn and drops the rest.
- **Each project has its own key,** made by an admin on the Admin page with the OTP code entered again, shown once. The server stores a hash and its first characters. The key opens `/projects/ingest` only, writes only, and no other key opens that path.
- **Put the key on the project's own server, never in a web page or a phone app.** A request that carries an `Origin` header, which every browser sends, is refused whatever key it holds; a key in an app on a phone can still be copied out of it.
- **Limits:** 120 sends per key in 10 minutes, 256 KB and 500 turns per send, 100,000 turns per key a day, 20 keys. A turn sent twice is kept once. Wrong keys count as probing. A key lapses after 30 days without use and after 1 year at most; revoking stops it at once and keeps what it sent.
- **The numbers are what the project says.** Anyone who holds a key can send made-up turns for that project. They are a report, not a bill: compare with the provider's billing page.
- **The IP allow-list covers it.** A project on a cloud server is outside your networks: `aiworker.caddy` has a block that lets one IP reach `/projects/ingest` and nothing else. The meter sends the key only over HTTPS, or to the same machine.
- **Who reads it:** admins and viewers, on `/projects`. Not the wall display, the MCP endpoint or Telegram.

### Asking the board from Telegram

Off unless the server's owner sets `TELEGRAM_ASK=1`. Then a second service, the bot process, asks Telegram for messages, and a person in a chat an admin approved gets answers from the board. What to know before turning it on:

- **This is the one part of the server that connects out, and only to Telegram.** The webhook still never does. The bot process runs under its own user, may reach only this machine, its DNS servers and Telegram's networks, and holds two secrets: the bot's token and the key of the one path it calls. It holds no database, no OTP key and no send key, and keeps nothing on disk.
- **The bot process decides nothing.** It hands each message to the webhook on the same machine; the webhook decides whether the chat is approved, what it may read and how often it may ask. That path, `/bot/telegram`, answers only a direct call from the same machine that shows the key: a request that came through the proxy gets 404, and a login or any other key gets 401.
- **Each chat is approved by an admin,** with the 8-digit code flow of the TV screens and the OTP code entered again. The card shows the person's Telegram name and number, and the board account that Telegram is linked to, if any. The admin chooses whether the chat reads each person or totals only. Only private chats are answered: in a group the bot says nothing and leaves.
- **It gives what a wall screen gets and nothing more,** as a few lines of text. No AI model reads the question. Emails, IPs and device ids never go out.
- **What stands for a chat is the person's Telegram number, which is no secret.** So it is taken on that one path only. It opens no page, no extension path and not `/mcp`, and the public pairing paths can neither take nor cancel a chat's code.
- **Limits:** 50 chats, 10 waiting for approval, 20 messages per chat in 10 minutes. A chat that is not approved is told so once an hour and otherwise gets no answer. A chat lapses after 30 days without use and after 1 year at most; `/stop` in the chat or Revoke on the Admin page ends it at once.
- **Each answer with numbers is logged for 3 months:** which chat and which command. The words a person typed are neither stored nor logged, by the webhook or by the bot process.

What remains:

- **Names and costs go through Telegram and stay in the chat.** Telegram is a third party. A chat with a bot is not end-to-end encrypted, and it shows on every device where the person is logged in to Telegram. A chat that reads totals only keeps people's names out of it; a team or a leftover group of one or two people still shows through the totals.
- **The phone.** Answers are sent so that Telegram's apps refuse to forward or save them (the one exception is the morning fingerprint for admins, which carries no name and no money and is sent unprotected so a tap copies it), and the first line never names a person. On the phone this was tried on, Telegram's app refused a screenshot as well; that is how Telegram behaved on that device, not a promise. On a computer the screen can be captured, any screen can be photographed, and an unlocked phone in someone else's hands shows the chat.
- **The bot's token.** Whoever holds it can read what people send the bot from then on, and write to them in the bot's name, for example to ask for a login code; the bot itself never asks for one. They cannot read the board, because the server answers only approved chats and Telegram does not let a bot read back what it sent. The Admin page says when another program reads the same bot. Use a bot made for this, not the bot for logging in, whose token can sign a login.
- **Anyone can write to the bot:** its name is public. A stranger gets a pairing code and nothing else. Approve only a code the person read to you themselves.
- **A name is text a staff member typed.** In a chat it is only shown, never read by a model. The marks Telegram turns into links or commands are taken out of names. That makes a planted link harder to write, not impossible.
- **Telegram's networks may change.** The allow-list is Telegram's published list as read on 2026-11-16. If Telegram moves, the bot stops reaching it until you update `TELEGRAM_NETS`. `any` removes the limit, and that protection with it.
- **Used on one production server so far,** since 2026-11-17, with a chat that reads totals only. A chat that reads each person was tried there once, on 2026-11-17: the cost answer named the person with the highest cost and gave each office its own line. The waiting and quota answers with names in them were not seen, because nobody was waiting and nobody was near a quota.

### The window inside Telegram and the alerts

Both come on top of asking from Telegram, and both are off until turned on: the window with `TELEGRAM_APP=1` and an admin allowing each chat, the alerts by each chat itself (`/alerts`).

- **The window is a page of the board, under `/tg/`.** The person's phone or computer reaches the server itself over HTTPS; Telegram does not carry the numbers. With the template's Caddy block only the office networks get in. Letting `/tg/` in from anywhere is a separate decision that this project does not make for you.
- **What Telegram signs is checked before anything else.** Telegram puts a few signed fields after the `#` of the address, so they reach no log. The webhook checks them with a key the installer derives from the bot token: it checks a signature and cannot drive the bot. Fields older than 5 minutes are refused, and a wrong signature counts as probing.
- **Sessions live in memory only:** a random string kept as a hash, 1 hour after last use and 12 hours at most, 3 per chat, no cookie. The chat is found again on every call, so revoking it, `/stop`, or **Stop the window** ends every open window at once.
- **Only a chat an admin allows, one by one,** with the OTP code entered again. A chat that reads each person sees what a wall screen sees; a chat that reads totals only gets the team's counts and costs, added up on the server, and no name ever reaches it.
- **No script from another site runs in the window.** It does not load Telegram's script from telegram.org, and the page's `script-src 'self'` stays as it is.
- **The alerts are the bot writing without being asked.** Names and minutes in them go through Telegram and stay in the chat, like the answers. The first line names nobody, a chat that reads totals only gets the count alone, and a chat gets at most one message every 5 minutes, 6 an hour and 30 a day, none at night. Each is logged with how many people, never who.
- **Messages about a network with no location** go, unasked, to each chat linked to an admin account: how many networks and people, and the office one of them came from or a Mac's province; never who or the IP. Each network once per chat, never at night, each in the audit log; `NEW_PLACE_ALERTS=0` turns them off.
- **Tried on one production server,** on 2026-11-18: the window on Android and Telegram Desktop, on the office network. Not yet on an iPhone, and the alerts not yet on a real chat.

### Your phone: pairing and approving

Both are off until turned on, and both work only for the person's own computer.

- **Pairing needs the computer and the phone together.** The code comes only to the computer's own key, is good once for 10 minutes, and is typed in a window an admin allowed. A chat sees only the computers paired with it; an admin's chat sees no one else's.
- **The bot's messages name nobody** and carry no command, file or project: "Claude on your computer has waited 3 min for your permission".
- **Approving has three locks:** `PHONE_APPROVE=1`, the admin's switch with the OTP (admins are told on Telegram when it changes), and the person's own away mode, which ends by itself. Outside away mode the plugin never asks the phone.
- **A leaked bot token is not enough at first, then is for 30 days.** It can sign the window's fields, but a chat's first answer also needs the away code shown on the computer; the server keeps only its hash, the page only in memory, and 5 wrong codes lock the chat for 10 minutes. Once a chat typed the right code, the server remembers that chat (its board id and the time, table `phone_verified`) and its answers need no code for 30 days, so for that time a leaked bot token can answer that chat's own requests, within away mode only and never to allow a shell command, which needs the phone's own signature. An admin may verify their own chat instead on the Admin page, with the OTP (`POST /admin/phone-verify`): only the chat of the Telegram linked to their own account, which a leaked bot token cannot do since it also needs the admin's account name and current OTP code, from the office network or the admin's Tunnel. Unpairing, pairing again or 30 days asks for the code again; rotate the bot token and click **Unpair my computers** in the window if you think the token leaked. The computer shows the code in a window of the system's own that the session's log does not keep, its text passed through the environment or standard input rather than the command line; only where no such window opens and Claude Code has no screen to draw it (a `-p` run) is it written in the command's text, and then it is in that session's log too.
- **What is never sent to the phone:** shell commands unless you turn them on (next section), questions a hook of the plugin asked, `AskUserQuestion`, and connected tools that send, change, delete, run or hand work on. Nor does a file that looks like it holds a secret (`.env`, `.ssh`, keys, tokens; links are followed first), a search that covers the home folder, or a file whose place cannot be told. Only the kind of tool leaves the computer, and for a file one word: inside or outside the folder Claude works in. The check goes by names: a secret in a file with an ordinary name, or one found by a search in another folder, is not recognised.
- **Only "allow once" or "deny".** No rule is saved, the input is not changed, each request is answered once within 2 minutes. No answer, a network error or the feature off: the prompt shows on the computer as always.
- **The server never calls the computer**, and requests live in memory only. Every step is in the audit log, with the kind and that word only.
- **Not tried with a real phone yet**: the hook was checked on Claude Code 2.1.318 on one computer; the window and the bot only in tests.

### Your phone: shell commands

Off until two more locks are open: `PHONE_APPROVE_SHELL=1` on the server, and `/ai-worker:phone shell on` at the computer. Deletes inside the project may then be allowed from the phone too.

- **The server and Telegram cannot read the command.** `/ai-worker:phone shell on` makes a 24-letter shell code on the computer, about 98 random bits, shown once in a window of the system's own and typed once on the phone. It is never sent anywhere. The command, its folder and the warning leave the computer encrypted and signed with keys made from that code (`hooks/shellbox.ts`), padded so that the size says little. The server carries the sealed box in memory for at most 2 minutes. No log, no database and no message of the bot holds the command or the box; tests check it.
- **The server's word is not enough.** "Allow" counts only with the phone's signature over that very box and answer, before the 2 minutes end. A server or a leaked bot token that says "allow" by itself, a changed box, an old answer or one for another command all end the same way: the prompt shows on the computer.
- **The riskiest commands never leave.** Among others: a delete outside the project or with an unclear target, `sudo`, formatting a disk, a forced push, a download run at once, text run as a program, anything that touches the settings of Claude or what starts by itself, uploads and remote shells, anything that may show a secret, characters a screen does not show, and commands over 60 lines or 4,000 characters (`hooks/shellgate.ts`). So do questions another hook or a setting asked, and PowerShell.
- **Against a slip of the finger:** the whole command shows, **Allow once** stays locked until you scrolled to its end and 3 seconds passed, and a command that cannot be undone needs a press held for 1.5 seconds. One away mode allows at most 30 commands, 5 of them ones that cannot be undone, and `/ai-worker:phone back` says how many you allowed.
- **What this does not protect against.** The page that opens the box comes from the server. Someone who takes over the server and serves a changed page can read the commands and sign "allow" for them once you open it; they still cannot put in a command of their own. Someone with your unlocked phone can allow while away mode is on. The filter reads the words of a command: it does not know what a script or a program in it does, so `python3 clean.py` goes to the phone with no warning. A delete written in the command's own code (`python3 -c`, `node -e`, a script fed to `python3 -`) waits at the computer when it is written in one of the common ways; code that hides what it calls can still get past. A long command on a small screen is easy to misread: when in doubt, press **Deny** or leave it for the computer.
- **The keys on the phone** stay in the storage of Telegram's browser for 30 days, in a form a script can use but not read out. **Forget shell codes** in the window's Settings removes them; a new `/ai-worker:phone shell on`, or `/ai-worker:phone shell off`, makes the old code useless at once. On the computer the code is kept as plain text in the plugin's own store, readable by programs that run as you.

More detail: [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md).
