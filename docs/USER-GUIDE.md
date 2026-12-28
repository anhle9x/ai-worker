[Tiếng Việt](USER-GUIDE.vi.md) | English <!-- i18n-allow -->

# AI Worker: user guide

This guide is for the people who use AI Worker every day. It is split by role: find yours in the table below and read only that part.

Setting up the server and building the install package is the admin's work, covered in [INSTALL.md](INSTALL.md) and [server/README.md](../server/README.md).

## Who uses what

| You are | You use | Read |
|---|---|---|
| **Staff member** working with Claude | The plugin on your own computer: the My sessions page, the side pane, the update bar | [1. Staff](#1-staff) |
| **Manager** following the team | The team board in the browser, the menu bar icon or the browser extension | [2. Managers](#2-managers) |
| **Admin** of the board | The Admin page: accounts, paired devices and keys, locations, Team plan | [3. Admins](#3-admins) |

Words used in this guide:

- **Session:** one conversation with Claude in the Code tab of the Claude app (or the `claude` command).
- **Helper assistants:** Gemini, ChatGPT and Gemma. Claude hands them side jobs; they are optional.
- **Board** or **team board:** the page on your team's server that adds up everyone's numbers.
- **OTP code:** the 6-digit code shown by Google Authenticator or Microsoft Authenticator, which changes every 30 seconds.

---

## 1. Staff

### 1.1 Install

Your admin gives you one installer for your system: a `.dmg` (Mac), an `.msi` (Windows) or a `.deb` (Ubuntu), or a zip with `GUIDE.txt` inside. In short:

1. Open the installer. On a Mac, open **Install AI Worker** from the `.dmg` (or from the unzipped zip): a window guides you. On Windows, open the `.msi`, then on its last screen click **Finish** (later: Start menu, **Finish AI Worker setup**); a window asks the language, the AI Lead and your display name, then installs and shows each step; when something needs you (the ChatGPT sign-in in the browser, for example) the window says so, with a button. On Ubuntu, type `sudo apt install ./<file>.deb` in Terminal and the same setup window as on a Mac opens (from App Center: **Finish AI Worker setup** in the app menu); when Ubuntu asks for the computer's password, type it in Ubuntu's own box. With the zip you can also run `INSTALL-Mac.command`, `INSTALL-Windows.bat` or `bash INSTALL-Linux.sh` in a terminal.
2. On Windows and Ubuntu, pick the language first (Mac: the switch on the first screen).
   - The first time, a Mac may block the file. Open **System Settings > Privacy & Security**, scroll down to the line about the blocked file, click **Open Anyway**, then double-click the file again. (Since macOS 15, right-click > Open no longer lets it through.) A team package may also show a **Location** screen: allow it, or skip it if you prefer.
3. **Choose the AI Lead:** Claude Code (recommended), Codex or Cursor. If it is not on your computer, the installer can install it. If Claude is not signed in, click **Open the Claude app**; the installer notices by itself when you have signed in.
4. **Account:** your email comes from the Lead's account, so there is nothing to type. **Display name** is filled in with your name on the computer; change it to the way colleagues know you.
5. The installer offers the helper assistants (the list depends on the Lead; with Codex or Cursor as Lead, handing jobs to helpers comes later). Say yes to the ones your team uses; you can skip them all. The coding tools (Node.js, Playwright and Chrome DevTools for your Lead) are added at the end by default.
6. When the window says **Done**, close it; the My sessions page opens if the box **Open My sessions when closing** is ticked (in a terminal, answer the question). Then quit the Claude app completely and open it again. On Windows, closing the window only hides the app: right-click the Claude icon next to the clock and choose **Exit**.

**Correct result:** in a new session, typing `/me` opens a page in your browser with your session on it. With Codex or Cursor as the Lead, the Done screen tells you how to start; if Codex or Cursor are on your computer, they also show on the team board, and the screen says how to turn that off.

You may delete the unzipped folder afterwards: the plugin is copied into your user folder.

### 1.2 Commands

Type these in the chat box of the Code tab:

| Command | What it does |
|---|---|
| `/me` | Opens the My sessions page for this computer in your browser |
| `/me-pane` | Opens My sessions next to the chat. `/office` and `/office-pane` still work for now as the old names |
| `/ai-worker:update` | Checks the team server for a new version and installs it |
| `/ai-worker:help` | Lists what the plugin gives on this computer: commands, skills, helper assistants |
| `/ai-worker:board` | For managers: pairs this computer with the team board, so Claude can answer questions about the team (see 2.5) |
| `/ai-worker:voice` | Speak instead of typing, in Vietnamese too: opens the dictation settings of this computer and shows the steps |

**Speak instead of typing.** You do not need to find the settings yourself: type `/ai-worker:voice`, or just tell Claude you want to speak instead of typing. On a Mac it opens the Keyboard page of System Settings, where you turn Dictation on and tick your language once; after that, press the microphone key once in the message box (do not hold it: holding calls Siri) and speak. On Windows it opens the Language & region page, where you add your language once; after that, press the Windows key + H. The plugin changes no setting and listens to nothing: the dictation is your computer's own. A Mac says under Dictation whether your voice stays on the Mac or goes to Apple; Windows sends it to Microsoft. Do not say names of people or internal figures aloud when it leaves the computer.

**Before a command that destroys work.** When Claude is about to delete a whole folder, throw away changes not saved in git (`git reset --hard`), overwrite the shared git server (`git push --force`) or delete untracked files (`git clean`), and also before it runs a script it downloads (`curl … | sh`), turns off macOS's check on downloaded apps (Gatekeeper), writes straight to a disk or erases one, or opens a file to every user (`chmod 777`), the permission box of the app opens and says in plain words what will be lost. This happens in every permission mode, the automatic ones too: only you can answer it, and where nobody is there to answer, the command does not run. Folders a build makes again (`node_modules`, `dist`, `build` and the like) and the system's temporary folder are left alone. This is a safety net for the common forms, not a guarantee: a delete written another way, or inside a script, is not seen. To turn it off, see 1.7.

**What else comes with the plugin.** Type `/ai-worker:help` to see the list as it is on your computer. In short:

- **Skills,** which Claude follows when you type their name or ask in your own words: for everyday work, `/ai-worker:handoff` (write a handoff note so the next session can carry on), `/ai-worker:meeting-notes` (turn rough notes into minutes), `/ai-worker:lesson-generator` (build a small course), `/ai-worker:wtf` (explain the last answer, a file or a link in plain words), `/ai-worker:write-paper` (write a journal or conference paper from your own results, with checked references), `/ai-worker:write-patent` (draft a patent application from your invention, checked against prior art), `/ai-worker:make-skill` (turn a document or your team's procedure into a new skill: it refuses a source holding a password or a key, keeps the skill as a draft, and switches it on only when you say yes).
- **Helper assistants** (see 1.4): Claude hands side tasks to Gemma, ChatGPT or Gemini by itself, but only to the ones installed on your computer. The list says which ones yours has.
- **Skills for people who write code or run systems,** such as `/ai-worker:tdd`, `/ai-worker:qa-test`, `/ai-worker:security-audit` and `/ai-worker:write-spec`, and the `planner` assistant for big decisions. They come with the plugin too; if you do not do that kind of work, ignore them. A few need extra tools: see [SKILLS.md](SKILLS.md).

The plugin adds its own tools (the helper assistants, and the board once paired) by itself: Claude Code lists them under `ai-worker`, and there is no separate MCP server to install.

### 1.3 The My sessions page (`/me`)

It shows only the sessions on **your** computer:

On Linux the page (from `/me`, **Open board** in the tray icon, or **Close** in the setup window) opens at an address like `http://127.0.0.1:43123/…/index.html` rather than as a file: Ubuntu's own Firefox cannot open files in hidden folders. A small program of the plugin hands the page to your browser on this computer only, and stops by itself 30 minutes after you close the page; `/me` starts it again.

- **Diagram:** each open session, linked to Claude and the helper assistants. A green session is working, a yellow one is waiting for you.
- **Click a session** to see its plan, how full its context is, and its cost.
- **When a conversation gets long,** a note warns you at 60% and at 80% of the context. Past 80%, Claude is told too: it finishes what you asked, then writes a handoff note and suggests a new session in one line. If Claude then summarizes the older part by itself to make room, the plugin asks that summary to keep your instructions, the decisions, what failed and what is still open, and a note tells you so: carry on in the same conversation, no new session is needed.
- **Carrying on in a new session.** When you have written handoff notes with `/ai-worker:handoff`, each new session is told the names and dates of the newest five. Say "continue the monthly report" and Claude reads that note first; say only "continue" and it asks which one. The plugin gives names and dates only: a note is opened when you ask to carry on with it.
- **Cost:** today, the last 7 days, and a chart you can change (candles, line, bars, area, columns or heat map; by hour or by day). In the time range menu, **Date range** shows just the days you pick, from one day to another; **Last 7 days** goes back.
- **Activity:** what was done in the open sessions, with a filter.
- **Models & quota:** how much of your Claude account's 5-hour and 7-day limits are used. From 80% it turns red, and a bar appears above the chat box. For the 5-hour and 7-day limits the bar also says where you are heading at your average pace since the window opened: `At this pace it runs out in about 30 min, 2 h 30 min before the reset`, or that it lasts until the reset. It is a straight line from what you have used so far, not a promise: heavier work ahead runs out sooner. Click **Hide** to hide that bar until the level rises again.

The plugin never changes the model by itself. To save quota, type `/model sonnet` yourself.

The page opens from a file on your computer. Chat content goes nowhere.

**Cost** is calculated at API prices. On a subscription plan it is a figure for comparison, not money you are charged.

### 1.4 Helper assistants

Claude hands side jobs to the helper assistants following your team's rules:

| Assistant | Good at | Data rule |
|---|---|---|
| **Gemma** | Summaries and sorting | The only one allowed sensitive data. On your own computer (`gemma4:26b`, for a computer strong enough) nothing leaves the computer. On a computer too weak for it, Gemma may run on a team server instead: the text then leaves your computer for that server, and Claude names the server and asks you before each send. A strong computer that is also given the server keeps sensitive data on the computer and may send long text with no sensitive data to the server, still asking you first; if the server fails, Gemma on your computer answers and says so |
| **ChatGPT** | Code review, finding bugs | Never receives names, internal documents, figures or passwords |
| **Gemini** | Web research, images | Same as ChatGPT |

Before sending anything to ChatGPT or Gemini, Claude asks you, unless a permission rule already allows that assistant. A permission mode that asks nothing does not count as such a rule: you are still asked, because the text leaves your computer. Text that holds what looks like a key, a token or a password (an AWS or GitHub key, a private key, a password in a connection string or in a `.env` line, and the like) is not sent at all, whatever the rule or the mode: Claude is told what was found and on which line, without the value, so it can take it out and send again. A desk for an assistant that is not installed is hidden in My sessions.

Before Claude runs `git commit`, the lines the commit adds are read the same way. If one holds what looks like a secret, you are asked first, with the file and the line but not the value: once a secret is in git it stays in the history, even if a later commit takes it out. And when a web page or a search result Claude reads holds text aimed at an AI (an order to ignore earlier instructions, to hide something from you, or to send keys somewhere), you see a short notice and Claude is told it is the page's text, not your request. Answers that come back from a helper are read the same way: one that holds a secret, text aimed at an AI or a command that cannot be undone is flagged to Claude and counted.

When you open Claude in a repository whose files set up the AI themselves, you see one line about what is new: for example `.mcp.json declares an MCP server "helper" that runs node tools/server.js`, or `.claude/settings.json lets Claude run any command without asking (Bash(*))`. These files come with a clone or a pull. If you did not add them, open them and check before you go on; Claude is told the same and asks you before it runs something because of them. Nothing is blocked. You are told once per change: the next session in the same repository says nothing until one of these files changes, and a repository you have had for more than 14 days says nothing the first time.

To sign in later: open Terminal or PowerShell and type `codex login` (ChatGPT) or `agy` (Gemini).

### 1.5 Updates

When your admin releases a new version, a bar above the chat box says a new version is available, with **Update** and **Later**; you can also type `/ai-worker:update`.

1. Click **Update** and wait for the message that it is installed.
2. In the Claude desktop app (Mac, Windows, Linux), a question offers to close the app and open it again: choose **Reopen now** (sessions that are still working stop), or **Later** and do it yourself. Anywhere else, quit the Claude app completely and open it again.

A version is installed only when it carries the admin's signature. Your computer must be on your organisation's network to download it, unless an admin let it send from any network. The previous version is kept in the `ai-worker.old` folder next to the plugin.

### 1.6 What your computer sends

Only a team package sends anything; a normal package sends nothing.

- **Sent to the team server:** your name, your AI Lead account email, a computer ID, IP addresses, how many sessions are open, working or waiting and why they wait (a permission, a question or a new sign-in, as a count each), tokens, cost, quota, how many tasks went to each assistant, the plugin version; also a one-way hash of the computer's hardware ID, the Claude models and kinds of helper in use, which assistants are installed, counts of what the plugin stopped, and one record per task given to a helper (its lengths, outcome and a fingerprint, never the text).
- **Sent by the connector for Codex, Cursor and Gemini CLI,** if you installed it (see 1.10): your name and email, a computer ID, and for each tool how many sessions are open, working or waiting.
- **Never sent:** chat content, questions, answers, file names, file contents, project names.

To stop sending from one computer, add `"sharing": { "enabled": false }` to `config.js` (see 1.7) and tell your admin.

### 1.7 Your settings

Two files in your user folder, under `.local/share/ai-worker/` (Windows: `%USERPROFILE%\.local\share\ai-worker\`):

| File | What you can change |
|---|---|
| `user.json` | Your name, your email, and `language` (`"en"` or `"vi"`) |
| `config.js` | Display names, `usdRate` (dollar to dong, used only in Vietnamese), each assistant on or off under `workers`, and `"askBeforeDestructive": false` to turn off the question before a command that destroys work, and `"commitTrail": true` to have Claude reminded, after each commit it makes, to amend a message that lacks its type, the cause of a fix or what was measured (`hooks/committrail.ts`; off by default, never blocks a commit) |

Updates never overwrite `config.js`. Pages in the browser also have an **EN / VI** switch at the top.

### 1.8 Uninstall

On Windows, double-click `UNINSTALL-Windows.bat` in the unzipped package and answer `y`. The window ends with "Done. If Claude Code is open: quit it completely and open it again." It unregisters the plugin and deletes the plugin folder; your name and history in `%USERPROFILE%\.local\share\ai-worker` stay. Installed from `AI-Worker-Plugin.msi`: Settings > Apps > **AI Worker plugin** > Uninstall does the same.

On a Mac or Linux, or by hand, in Terminal or PowerShell:

```bash
claude plugin uninstall ai-worker@ai-worker
claude plugin marketplace remove ai-worker
```

Then delete the `claude-plugins-ai-worker` folder in your user folder.

### 1.9 Problems

| What you see | What to do |
|---|---|
| In a new session the list shows no `/me` or `/update`, or a line says `/me isn't a command here` | Before your first message the app only knows the names `ai-worker:me`, `ai-worker:me-pane` and `ai-worker:update`: pick one from the list. Typing `/me` and pressing Enter also works. |
| `/me` does nothing | Quit the Claude app completely and open it again, or type `/reload-plugins` |
| The installer says the server cannot be reached | Your numbers are not on the board yet. Check you are on your organisation's network and send a screenshot to your admin |
| A helper assistant's desk is missing | It is not installed or not signed in; see 1.4 |
| The update fails | Make sure you are on your organisation's network; otherwise ask your admin for the new install package |
| `/ai-worker:update` says the network you are on is not allowed to reach the team server | Nothing is wrong with your computer: the server answers only the networks your admin has added. Type `/update` again at the office, or ask your admin to add the network you are on |

### 1.10 Codex, Cursor and Gemini CLI

If you also work in Codex, Cursor or Gemini CLI, those sessions can show on the team board too. You do not need Claude Code for this.

1. **Where:** the installer your admin gave you (see 1.1). **Do:** run it as usual. With a team package, Codex and Cursor found on your computer are connected to the board by themselves, with no question. **Right result:** the Done screen says so and how to turn it off. To connect only the connector, run `bash ai-worker/connectors/install.sh` in the plugin folder (Windows: `connectors\install.ps1`).
2. **Codex only. Where:** Terminal. **Do:** type `codex`, then `/hooks`, and trust the seven hooks whose command ends in `ai-worker-hook.sh` (a hook is a small program the tool runs by itself at certain moments). **Right result:** `/hooks` lists them as trusted. Cursor and Gemini CLI need no such step: close and reopen them.

**What it sends:** your name and email, a computer ID, and for each tool how many sessions are open, working or waiting. Never what you type or what the tool answers.

**To remove it:** in Terminal type `bash ~/.local/share/ai-worker/connector/install.sh --uninstall` (Windows: `powershell -ExecutionPolicy Bypass -File "%USERPROFILE%\.local\share\ai-worker\connector\install.ps1" -Uninstall`). The window says `Done. Codex, Cursor and Gemini CLI no longer send anything to the board.`

### 1.11 Cost and speed of an AI project or application your team built

If your team built an AI project or application that calls an LLM and needs a cost and performance report, the `ai-cost-report` skill measures it. Any provider works: Claude, GPT, Gemini, Grok, DeepSeek, Mistral, a model through OpenRouter, or one that runs on your own machine (Ollama, vLLM). The numbers come from the project itself: each LLM answer carries its token counts (`usage`, the number of pieces of text the provider bills), and a small meter adds them up for each request of a user, with the time it took. It never writes what the user asked, what the model answered, who the user is, or an error message. Nothing is sent to the board unless the project's server is given a key for it (see 2.6 and 3.8). Every step, also by hand and for other languages: [AI-PROJECTS.md](AI-PROJECTS.md).

1. **Where:** Claude Code, opened in the project's code folder. **Do:** type `/ai-worker:ai-cost-report` and say which project to measure. **Right result:** Claude finds where the project calls an LLM and shows the few lines it would add: one copied file (`ai_meter.py` for Python, `ai-meter.cjs` for Node, and one each for C#, Go, Java or Kotlin, Rust and C or C++; any other language writes the same line by hand from `FORMAT.md`). Nothing changes until you say yes.
2. **Where:** the machine that runs the project. **Do:** run it as usual, with real users, for the period you report on. Trial runs: start it with `AI_METER_ENV=test` so they stay apart. **Right result:** a file `ai-meter.jsonl` next to it grows by one line per request.
3. **Where:** Claude Code. **Do:** give Claude the file and ask for the report, in Vietnamese or English, for the days you want. **Right result:** `ai-cost-report.html` (open it in a browser; **Print** saves it as PDF) and `ai-cost-report.csv` (opens in Excel or Google Sheets): number of requests, LLM calls and tokens per request, cost per request and per 1,000 requests, average, 95th percentile (the time 95 requests in 100 stay under) and slowest time, by model.

**What it cannot tell:** a request whose answer carried no token counts shows as "not measured", and a model with no price in the price file shows "no price"; neither is counted as zero. A model that runs on your own machines shows "runs on own machine, no API cost": its tokens and times are there, the machines' own cost is not. The price file holds list prices read from the pricing pages of Anthropic, OpenAI, Google and xAI on the day it says; for any other provider, or a price your team negotiated, ask Claude to put it in a price file of your own. "If the same tokens went to another model" is only an estimate; for a real comparison, run the project on the other model with `AI_METER_ENV=test` and make a report of those requests.

---

## 2. Managers

### 2.1 Sign in to the board

1. Ask an admin for an account. They send you a QR code.
2. On your phone, open **Google Authenticator** (or Microsoft Authenticator), tap **+**, choose **Scan a QR code**, and scan it.
3. On your computer, open the board address your admin gives you (for example `https://aiworker.example.com`).
4. Type your account name and the 6-digit code shown in the app, then click **AUTHENTICATE ▸**.

**Correct result:** the dashboard opens. A login lasts 8 hours. Each code works only once; if it is refused, wait for the next one.

**With Telegram** (when your admin has turned it on): log in once with name and code, open the team board (`/board`), click **Telegram**, enter the 6-digit code and press the Telegram button. From then on, press **Log in with Telegram** on the login page and confirm in Telegram. Admin changes still ask for the 6-digit code.

The board only opens from your organisation's network.

### 2.2 The dashboard and the team board

The dashboard, the page that opens after you log in, updates by itself every second:

- **Status bar at the top:** how many people are working, waiting and idle, and warnings such as someone near their quota.
- **Diagram:** each person linked to Claude and the helper assistants; moving dots mean work is happening or being handed over. **Click a person** to see their numbers.
- **Plugin version:** beside each person's name in the list, on their box in the diagram and in their card (`PLUGIN 0.50.22 · NEWEST 0.58.1`), and after the name in the menu bar window and the Telegram window. Yellow means older than the newest version in the team: that person should type `/update`. Someone with several computers shows the oldest version among the computers that sent in the last day; an old install left on a reinstalled computer is not counted.
- **Heat map:** who used the most, and at what hour, over the past 24 hours.
- **Today's numbers, usage per assistant, an event log** (newest on top) **and a 24-hour chart.**
- **View mode** (bottom left): Default (flat), 2.5D (tilted) or 3D (drag to rotate) for the diagram, or **Map** for the offices, which has its own 2D, 2.5D and 3D globe. The page on your own computer has the three diagram views only.
- **Replay last 24 hours:** play back the day; **Back to now** returns to live.
- **Explain** shows what each colour and line means.
- **Team board** (`/board`, the **Team board** button at the top): the same numbers as a table, with the Plugin column showing which computers are not on the latest version. Below the table, **Use by week and month** starts with charts: the team's cost per week for the last 12 weeks and per month for up to 13 months, then a small row of columns for each office, all on one scale. A striped column is a week or month that is not whole: the current one, or the one the numbers start in. Point at a column, or tap it on a phone, to see its dates and exact amount. Under the charts, a table shows the cost of this week and this month for the whole team, each office and each person, next to last week and last month. ▲ and ▼ compare with the same number of days before, so a Wednesday is measured against Monday to Wednesday of last week. A dash means the server had no numbers yet for that time. Wall screens do not have this part.

Colours: green is working, yellow is waiting for an answer, light blue is idle, grey is offline.

A person often has several sessions at once. Someone waiting for an answer in one session while another session runs is shown yellow, but counted both as waiting and as working: they are in the **Waiting** and the **Working** tab of the small window, and in both numbers on the board, in Telegram and in the office_board tool. So "working" and "waiting" can add up to more than the people online.

Beside a person who is waiting, the board, the small window and the window inside Telegram say why, in a word:
- **Permission:** Claude asks to run a command or a tool and waits for your yes or no.
- **Question:** Claude asked a question, mid-turn or at the end of its turn, and waits for your answer.
- **Sign in again:** Claude's account was signed out (or the cloud provider's login ran out), so Claude stopped. It is in red, because no answer clears it: the person types `/login` in Claude Code, signs in, then sends their message again. The word stays until they start a new turn.

A person waiting in more than one session shows the most pressing reason: sign in again first, then permission, then question. Someone whose plugin is not yet updated to this version, and the tools of the connector, show only "waiting", with no reason. The menu bar notification after a long wait names the reason in its title too.

A person who uses Codex, Cursor or Gemini CLI has one more line under their name with each tool they have open and what it is doing. For those tools, waiting means the tool asked for an approval or ended its turn with a question; their cost, tokens and quota are not known, so someone who uses only those tools has no cost on the board.

The board only knows about Claude Code on computers where the plugin is installed, and about Codex, Cursor and Gemini CLI on computers where the connector is installed. Chatting on claude.ai in a browser, the Chat tab of the Claude app and Claude Code sessions that run in the cloud are not counted, so a person who works there shows as idle or offline. Do not read the board as "who uses Claude the most".

### 2.3 Menu bar icon

An icon in the menu bar (Mac), next to the clock (Windows) or in the top bar (Ubuntu) shows how many people are waiting for an answer, even with the browser closed. It turns blue when someone has waited past your limit.

**Install:**

1. On the board, open the **Admin** page if you have one, or ask an admin; the installers are in the **Installers** section, on the **Admins and managers** tab.
2. Download the one for your computer:
   - **Mac:** **Download for macOS** gives **AI-Worker.pkg** (on an older server, **AI-Worker.dmg**: move **AI Worker** to Applications). Open it, click **Continue**, then **Install**, and type the Mac login password once; it installs the app with Tunnel, off until an admin turns it on, and opens the app when done. The first time you open it, go to **System Settings > Privacy & Security** and click **Open Anyway**.
   - **Windows:** **Download for Windows** (**AI-Worker.msi**). Windows warns 2 to 3 times because the file has no big-brand signature; choose **Keep**, then **More info > Run anyway**. Tick the licence box and click **Install**. No admin password is needed.
   - **Ubuntu:** **Download for Ubuntu (.deb)** and pick the file for your chip (most computers: Intel or AMD), open it with App Center, or type `sudo apt install ./ai-worker_amd64.deb`.
3. Only install a file you downloaded yourself from the board. Never open an installer sent by email or chat.

**Pair it (first time only):** click the icon, then **Pair with my account**, and type your account name and 6-digit code. An account may pair 2 computers. If it says the network changed, your office has two Internet lines: press again, or ask your admin to name both addresses as one place on the Admin page.

**Correct result:** within a minute the icon shows the number of people waiting, and a click opens a small window with five tabs: **Waiting, Working, Quota, Cost, Settings**.

On a network the board does not allow (a cafe, home), the icon is dimmed and its window says "This network may not reach the board". It stays paired and works again once you are back on an allowed network.

In **Settings** you can turn notifications on or off and choose how long a wait triggers one (5, 10, 15, 30 or 60 minutes; default 10), change the language, start at login, unpair, or remove the app. You get one notification per long wait, not one every minute.

**To update:** when the board has a newer version of the app, a notification says so once and the icon's menu shows **Update to version …** at the top (on Mac, right-click the icon). Click it: the browser downloads the new installer from the board. Only an admin can download it; anyone else asks an admin for the file. Then install it over the old one, and the pairing is kept:
- **Mac:** open the window, go to **Settings** and click **Quit**, then open the .dmg, drag **AI Worker** to Applications and choose **Replace**.
- **Windows:** open the .msi; it replaces the installed app by itself.
- **Ubuntu:** open the .deb with App Center, or `sudo apt install ./ai-worker-menubar.deb`.

**Updating by itself:** where the board has a signed update, the app updates itself: one notification, then "Downloading version … 40%" and "Installing…" in the menu and in Settings, and it opens again on the new version (Ubuntu asks for the computer's password). If something goes wrong it says why and keeps the old version. Turn **Install updates automatically** off in Settings to update only when you choose.

**In Settings,** the **Version** row shows the app's version and when it last asked the board, **Check for updates** asks at once, and **Version history** opens the list of changes. When a newer version is ready the row says so, with a **Download** button that does the same as the menu line.

**Correct result:** the **Update to version …** line is gone from the menu. An icon installed before this feature never shows that line: update it by hand once, the same way.

### 2.4 Browser extension

For a manager who prefers the browser: a Chrome or Edge extension shows the number of people waiting on its icon, and a click opens the same small window.

1. Get the `AI-Worker-extension.zip` file from an admin (the **Extension for Chrome, Edge** button on the Admin page). Unzip it somewhere it will stay, for example Documents: deleting the folder breaks the extension.
2. Open `chrome://extensions` (Edge: `edge://extensions`), turn on **Developer mode**, click **Load unpacked**, choose the `AI-Worker-extension` folder.
3. Click the extension icon, type the address you open the board with (for example `https://aiworker.example.com`), allow access to that one site, and read the 8-digit code to an admin.

**Correct result:** within a minute of the admin approving it, the icon shows the number waiting.

The extension holds no password, OTP or login cookie.

### 2.5 Ask Claude about the board

A manager can ask Claude about the team in their own words, typed or dictated, in any language: "who is waiting longest right now?", "which office spent the most this week?". Claude reads the board's numbers and answers.

1. In Claude Code on your computer, type `/ai-worker:board`. It shows an 8-digit code, good for 10 minutes.
2. Read the code to an admin of the board, who opens the Admin page, **Paired devices and keys**, types the code, clicks **View request**, checks that the type is "Claude plugin of a manager", then clicks **Approve**.
3. Type `/ai-worker:board` again.

**Correct result:** it says the computer is paired, and from the next message Claude answers questions about the team.

- **What Claude can read:** what a wall screen shows: each person's name, state, minutes waiting, cost today and over 7 days, quota and model, and the offices. Never an email or an IP.
- **Where it goes:** the numbers Claude reads become part of your conversation with Claude, like anything else you work on with it. The board server keeps no question and no answer.
- **To speak instead of typing:** type `/ai-worker:voice` once to set up your system's dictation (see 1.2), then use it in the Claude message box: the microphone key on a Mac, Windows key + H on Windows. Claude Code's own `/voice` does not list every language.
- **To stop:** type `/ai-worker:board unpair`, or an admin clicks **Unpair** on the Admin page. Away from the office network the board does not answer, and the pairing is kept.
- A computer that is not paired has no such tool, so nothing changes for staff.
- **From another AI tool:** Codex CLI, Cursor, Gemini CLI, or Claude Code without this plugin, can ask the same questions through the board's MCP endpoint. Open the page `/mcp/connect` of your board, read the code it shows to an admin, and paste the key it then gives into your tool. What that tool reads is sent to the company that makes it. Steps and limits: [INSTALL.md](INSTALL.md), section "Ask the board from an AI tool (MCP)".
- **From Telegram** (when your admin has turned it on): open the board's bot in Telegram, press **Start** and read the 8-digit code it shows to an admin. Once approved, tap **Who is waiting**, **Cost**, **Offices**, **Team** or **Quota**, or type a short question such as "who is waiting longest?". No AI reads the question: the bot gives one of a few fixed answers from the board's numbers. What the chat reads goes through Telegram and stays in the chat on your phone. Send `/stop` to disconnect. The bot never asks for your login code. Steps and limits: [INSTALL.md](INSTALL.md), section "Ask the board from Telegram".
- **The board inside Telegram** (when your admin has allowed your chat): tap **AI Worker** next to the message field to open the small window of the menu bar icon right in Telegram: who is waiting and working, the 7-day cost chart, quotas and costs. It opens on the office network. Steps: [INSTALL.md](INSTALL.md), section "The board's window inside Telegram".
- **A message when someone waits too long:** send `/alerts 10` to the bot (or 5, 15, 30, 60 minutes), or tick the box in the window's **Settings**. The bot then writes when someone has waited that long, at most once every 5 minutes and never at night; `/alerts off` stops it. Steps: [INSTALL.md](INSTALL.md), section "Messages when someone waits too long".

### 2.6 AI projects and applications

When the server has it turned on, the **AI projects** button on the home page, or **AI projects and applications** at the top of `/board`, opens `/projects`: what each project your team built measured, if it sends to the board.

1. **Where:** `/projects`. **Do:** pick the project, the first and last day (UTC) and **Real users**, then **Show**. **Right result:** turns, cost per turn and per 1,000 turns, average, 95th percentile and slowest time, by model and by day.
2. **Do:** **Open the print version** (a new tab; press Ctrl+P, ⌘P on a Mac, and choose **Save as PDF**) or **Download CSV**.

Each turn is kept 30 days; for older days the table at the bottom has the totals per day, kept 13 months. These are numbers the project measured, not a bill.

---

## 3. Admins

Everything here is on the **Admin** page (the **Admin** link at the top of the board). Only accounts with the admin role can open it.

### 3.1 Roles

| | Admin | View only | Wall display |
|---|---|---|---|
| Admin page | Yes | No | No |
| Emails, internal IPs, the team board | Yes | Yes | No |
| Stays logged in | 8 hours | 8 hours | 7 days |

The server checks the role itself; hiding a button is not the only protection.

### 3.2 Accounts

- **Create account:** type a name (letters without accents, digits, `.`, `_`, `-`), choose a role, re-enter your OTP code. A QR code appears: send it to the person privately, then click **Scanned, hide**.
- **Change role:** takes effect at once; nobody is logged out.
- **Reissue key:** if you suspect a leak, end that person's sessions first, then reissue the key and send the new QR code.
- **Delete account:** also removes the menu bar computers that account paired.

Creating, reissuing, changing a role and deleting all ask for your OTP code again, valid for 5 minutes. The last admin cannot be deleted or demoted, and nobody can delete themselves.

**Lost every admin?** Someone with sudo on the server runs `sudo bash manage-otp.sh --rescue <name>` in the `server/` folder.

### 3.3 TV screens

1. On the TV, open the board's address (the one your admin gives you, for example `https://aiworker.example.com`). A smart TV shows an 8-digit code by itself; on a computer plugged into a TV, click **Wall screen: pair with a code** on the login page.
2. Scan the QR code on the TV with a phone on your organisation's network, or type the code under **Paired devices and keys** on the Admin page.
3. Check the device and IP, choose **Add a new screen** (or replace an old one so no extra row is made), give it a name such as "Meeting room TV", and click **Approve**.

**Correct result:** the TV shows the wall display within a few seconds. It shows short names only, no emails or IPs.

From the list you can **Rename**, **Reload** a screen remotely, or **Unpair** it. At most 20 screens; a screen unused for 30 days leaves the list by itself. For a computer that should open the board by itself at startup, open `/tv` on it and download the file at the bottom of the page.

Menu bar icons and browser extensions paired by code also appear in **Paired devices and keys**, under **Computers of admins and managers**. Tunnel is turned on and off on a menu bar computer's own row (**Turn Tunnel on** / **Turn Tunnel off**); unpairing that computer turns its Tunnel off too.

### 3.4 Locations and branches

The board groups computers by the network they send from.

- **Unnamed groups of devices:** choose a group, then a province or city, and give it a name (empty uses the province name).
- New computers on the same network join the right branch by themselves.
- **A new network of a known office joins it by itself.** When two people or more of an office move to the same new public IP within 15 minutes (an office with two Internet lines, or a line whose IP changed), that IP joins the office and is marked **joined by itself**. Press **Confirm** to keep it as if named by hand, or **Remove network**: a removed IP never joins by itself again. An IP that joined by itself and is not used for 30 days is forgotten. Pairing a menu bar computer trusts only IPs named by hand. When only one person moved, the group shows **Suggested: …** with that office already chosen; press **Save** to name it. The server setting `AUTO_LOCATIONS=0` turns this off, and `AUTO_LOCATION_PEOPLE` sets how many people it takes (default 2). Where the server asks for router marks (`ROUTER_MARK=1`, `docs/INSTALL.md`, step 4), an office's learned router also brings a new IP even when nobody moved with it, within a day; such an IP shows "Computers behind this location's router sent from this network" when you point at it.
- **A new office placed by itself** (where the server has `PLACE_HINT=1` and Macs have the AI Worker location app): when two people or more at a new network say the same province, a location named after it, marked "found by itself", is made and the network joins it. One Mac's province is offered beside the unnamed group. Remove its network to remove it.
- **A message in Telegram for a new network.** When a network with two people or more belongs to no location, each Telegram chat linked to an admin account gets one message: how many people, and the office one of them just came from if any; never who or the IP. Open the Admin page, Locations, to name it. Never at night; `NEW_PLACE_ALERTS=0` on the server turns it off.
- A branch appears on the board's map once a computer there has sent numbers, and stays while one has sent in the last 30 days. A branch that is only declared, with no computer yet, is listed on the Admin page but not on the map.
- A person who moves to another office is counted there from the next time their computer sends from that office's network; nobody has to change anything.
- Staff at home, on 4G or travelling fall under "Mobile / unassigned".

### 3.5 Team plan

Costs outside the plugin (Claude on phones and the web) come from the Team plan report:

1. In your Claude Team admin settings, download the **Export spend report** CSV file.
2. On the Admin page, under **Team plan**, click **Load CSV** and choose the file.
3. Under **Each person**, tick **Mark as sales** for the market sales team if you want them counted apart.

Personal plans (Pro, Max) are not in that report.

### 3.6 Open sessions and the audit log

- **Open sessions:** who is logged in, from where. **End** one, or **End the other sessions** to log everyone else out.
- **Audit log:** logins, changes and refusals for the chosen month. Kept 12 months; the page shows the newest 300 lines. **Log check** above it says whether any line was changed or taken out of the database by hand, and shows the last fingerprint: note it down now and then to compare later. It also says if the cost of a day older than a week was changed by hand (**Cost check**). **Sealed days** below lists the fingerprint of each of the last 14 days no longer counted again; an admin who linked Telegram gets the newest one each morning. Keep those messages, or note the fingerprints: a different one later means the log was rewritten.
- **Stopped by ai-worker:** how many times, across the team in the last 7 days, a key or password was kept from ChatGPT or Gemini, a commit or a risky command was asked about, or a page or a helper's answer that tried to steer Claude or held a secret was flagged. Counts only, never what it was.
- **Keys for AI tools not used for 30 days** are listed above the table in **Paired devices and keys**; press **Revoke key** on the ones nobody needs.
- **Computers and their keys** lists every staff computer that has its own key. When a computer is lost, stolen or its owner leaves, click **Block sending** on its row and enter your OTP: it stops sending at once, and the key in the install package cannot bring it back. **Let back** lets it enrol again. When a person signs in to Claude with another email, the board refuses that computer so nobody writes over someone else's numbers; its row then says the new email, and **Change email** links the computer to it: the last 7 days move to the new email, older days stay under the old one. **Any network** lets that computer send its numbers and get updates from outside the office networks, and **Office only** takes that back; viewing the board still needs an office network.
- **Work handed to AI helpers:** one record per task given to ChatGPT, Gemini or Gemma for the chosen month (lengths, outcome, never the text); kept 3 months, the newest 50 shown.
- **Reads by AI tools and Telegram chats:** each time a key for an AI tool or a Telegram chat read the board; kept 3 months, the newest 100 shown.
- **Gemma server:** the address computers too weak to run Gemma ask instead, with **Check** and **Save** (see Gemma on a server in INSTALL.md).

### 3.7 Menu bar downloads

The **Installers** section has two tabs. **Admins and managers** offers the installers for managers (see 2.3): the menu bar apps and the Chrome/Edge extension. The server writes its own address into each file, so a manager only installs and pairs. **Staff computers** offers the plugin already set up for this board, one file per system: `AI-Worker-Plugin.dmg` (Mac), `AI-Worker-Plugin.msi` (Windows), `AI-Worker-Plugin.deb` (Ubuntu); each button shows only when the server has that file.

### 3.8 AI projects and applications

With `AI_PROJECTS=1` on the server (see INSTALL), the section **AI projects and applications** makes a key for each project: type its name, **Make a key**, enter your OTP. The two lines it shows once go into the environment of the project's own server, never into a web page or a phone app. The keys are listed, renamed and revoked (**Revoke key**) in **Paired devices and keys**, under **AI projects and applications**; revoking keeps what the project already sent, and the project shows as "(key revoked)" on the AI projects page. To remove a trial's numbers for good, click **Delete its numbers** beside its name in the same section, after its key is revoked. **Prices of your own** takes a price file in the shape of `skills/ai-cost-report/my-prices.example.json`, for a provider the price file does not have, a negotiated price, or a model on your own machine.

---

## Questions

- **Can a manager read what staff typed to Claude?** No. Chat content is never sent; the board only has numbers.
- **Someone uses Claude all day but the board shows them idle. Why?** They are probably on claude.ai in a browser or in the Chat tab of the app. Only Claude Code (the Code tab, the terminal, an editor) on a computer with the plugin is counted.
- **Does it work outside the office?** The plugin works anywhere. Viewing the board needs your organisation's network. Sending numbers and updates need it too, unless an admin set your computer to **Any network**.
- **Do I need Gemini, ChatGPT or Gemma?** No. Everything works with Claude alone.
- **Is the cost real money?** It is the price at API rates. On a subscription plan it is for comparison only.
- **Where do I report a problem?** Take a screenshot and send it to your admin. For the open-source project, open an issue on GitHub; security problems go through [SECURITY.md](../SECURITY.md).
