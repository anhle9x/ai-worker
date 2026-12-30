[Tiếng Việt](employee-notice.vi.md) | English <!-- i18n-allow -->

# Employee notice template

Fill in the parts in [brackets], have your legal or HR contact review it, and give it to staff **before** installing AI Worker on their computers. This is a template, not legal advice.

---

**Subject: AI usage team board on work computers**

From [date], [organisation] will install the AI Worker plugin for Claude Code on [which computers or teams].

**Why:** to [see how AI tools are used and what they cost, plan quotas, ...].

**What is sent to the team server:**
- Your name, your Claude account email, a computer ID, and your computer's internal and public IP address; the server keeps the internal addresses each computer used in the last 30 days
- The email you typed when the plugin was installed, if you typed one
- A hardware mark: your computer's own id after a one-way hash, which cannot be turned back into the id. It only tells the board that a reinstalled plugin is the same computer, and is never shown
- [Only if the organisation turned on the province] The province your Mac is in: an app named AI Worker reads the location macOS gives it (macOS asks you first, and you can say no) and sends only the name of the province, never the coordinates. It lets the board place a new office on the map. This is personal data about where you are; the organisation keeps it only to place offices
- [Only if the organisation turned on the router mark] A router mark: 6 characters from a one-way hash of the address of the router your computer is connected to. Many routers share each mark, so it cannot tell which router or where. It only lets the board know a new IP of your office, and is never shown
- Number of open sessions, whether Claude is working or waiting for you, and why it waits: a permission, a question, or a sign-in to do again (never what it asks)
- [Only if the connector for Codex, Cursor and Gemini CLI is installed] For each of those tools: how many sessions are open, working or waiting for you
- Tokens used, estimated cost, number of tasks given to each assistant, and quota used
- How many times per hour the plugin stopped a key or password from leaving, asked about a commit or a risky command, flagged a web page, or flagged an assistant's answer: counts only, never what it was
- One record for each task given to ChatGPT, Gemini or Gemma: which assistant, how long the request and the answer were, whether a password stopped it, what the check of the answer found, and a fingerprint of the request that cannot be read back. Admins see these records; never the request or the answer
- The AI models and assistants in use, which kinds of helper assistants Claude is running and how many, and the plugin version

**What is never sent:** chat content, prompts, file names or file contents.

**[Only if the organisation turned on "Share my screen"] Showing your screen to an admin:** this is not part of what is sent above, and nothing happens unless you start it yourself, for example when an admin asks you on the phone. You type `/ai-worker:share-screen` in Claude (or open a link an admin sends you), read the 4-digit code on the page to the admin, and the page tells you who it is. Only when you click **Share** does your browser ask what to show: the whole screen, one window or one tab, and you choose. Close what you do not want seen first. It is view only: the admin cannot control your computer, hear you or take files, and AI Worker records and keeps no picture of it, on the server or on the admin's computer; it cannot stop a person from taking a photo or screenshot of their own screen, so the organisation's rules forbid that. You can stop at any time, by closing the page or clicking stop in the browser, and it ends by itself after 30 minutes. What is recorded is the fact, not the picture: who looked at whose screen, when, from which addresses and for how many seconds, kept in the audit log for 12 months, and the admins' chats on Telegram are told it is happening. [If the organisation lets people away from the office use it: it also works from home or on a mobile network, through a relay the organisation runs, which passes on encrypted packets and cannot see the screen.]

**[Only if the organisation set up AI Worker Viewer] An admin controlling your computer:** an admin can see and control your computer to fix a problem, after you click **Accept** on the box that appears. [Only if the admins allow it] You can also let admins in without asking, for a while you choose in the AI Worker icon (1, 4 or 8 hours or until the end of the day, never longer than the admins allow), for example when you leave your desk and an admin asks you by message. While it is on, an admin gets in with everything Viewer allows: seeing and controlling the screen, moving files and running commands. When the time is up no one new gets in, but an admin already inside stays until they leave. Turning it off in the icon ends a session at once. The icon tells you 10 minutes before the end and shows when an admin is inside. Each time is recorded in the audit log (who, which computer, when, for how long; never what was on the screen), and every admin chat on Telegram is told.

**[Only if the organisation turned on the window inside Telegram] Your own computer on your phone:** nothing happens unless you start it. You type `/ai-worker:phone` in Claude and type the code it shows in the AI Worker window in your own Telegram. From then on the window shows only your own computers and whether Claude there waits for you, and the bot writes to you when it has waited a minute or more. The message names no one and holds no command, file or project; it passes through Telegram's servers, a company outside [organisation]. You can unpair in the window's Settings. [Only if approving from a phone is also on] Before you leave your desk you can type `/ai-worker:phone away`: for up to 4 hours, a request of Claude to edit or read files, open a web page or use a connected tool waits up to 2 minutes for your answer in the window. The first time, the window asks for the away code your computer showed; after that your phone needs no code for 30 days, until you unpair or pair again. The server keeps only that your chat typed the right code, and when. Only the kind of request leaves your computer, and for a file whether it is inside or outside the folder Claude works in, never its name. Shell commands, files that look like they hold a password or key, and anything that sends or changes something outside always wait for you at the computer. Each answer is "allow once" or "deny", and it is recorded in the audit log with the kind, inside or outside, and the time, not what Claude was doing. No admin can answer for you.

**Who can see it:** [admin names or roles] see everything. [Viewer roles] see [what they see]. Wall screens do not show email or IP addresses. Totals by week and by month are shown to [admins and viewers] only. [Only if asking the board from Telegram is on] Managers whose Telegram chat an admin approved can read [team and office totals / each person's name as a wall screen shows it, state, minutes waiting, cost and quota] in that chat; those answers pass through Telegram's servers, a company outside [organisation]. [Only if the window inside Telegram is on] The same managers can open the board's small window inside Telegram, on the organisation's network; those numbers go from the team server to their phone or computer, not through Telegram. [Only if the bot's alerts are on] A manager whose chat turned them on also gets a message when someone has waited longer than a few minutes for Claude, naming who [if the chat reads each person]; these messages pass through Telegram too.

**How long it is kept:** the server keeps the latest numbers of each computer, with tokens and cost per hour for the last 8 days, until 30 days after that computer last sent. From those it adds up one total per person per day (cost, tokens, tasks given to each assistant, and your office that day, next to your name and account email) and keeps these daily totals for up to 13 months, so that use can be compared by week, by month and with the same month a year before. The log of logins and admin actions is kept for 12 months. Backup copies the organisation makes follow [backup retention period]. [Anything your organisation keeps for longer or shorter.]

**Where it is stored:** [server, location]. The data is [not] shared with [anyone outside the organisation].

**How it is used:** [for example: for planning and cost only, not for performance review]. If this changes, you will be told first.

**Questions, or to see or correct your data:** contact [name, email].

---
