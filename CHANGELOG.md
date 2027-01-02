# Changelog

Changes that matter to people who install or run AI Worker. The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and versions follow [Semantic Versioning](https://semver.org/).

## 0.87.1 - 2027-01-02

### Fixed

- **A Telegram chat that only opens the window no longer ends after 30 days.** A paired chat ends after 30 days without use, but only a message to the bot counted as use. Someone who just opened the AI Worker window every day was cut off on day 30 with no word, and the window said the chat may not open it. Opening the window now counts as use too. A chat still ends after a year at most, and one that already ended needs a new code: send `/start` to the bot.
- **A request answered at the computer leaves the phone at once.** When you answered a prompt at the computer, or stopped Claude, its card stayed in the window inside Telegram until its 2 minutes ran out. The same command asked again then showed twice, and a tap on the old card said **Allowed once** and did nothing. Needs both the new server and the new plugin; Caddy needs no change.
- **The logo shows in the window inside Telegram on a phone away from the office.** It was asked for at an address that only the office network may open.

## 0.87.0 - 2027-01-02

### Added

- **Shell commands can be approved from your phone, deletes included (off by default).** With `PHONE_APPROVE_SHELL=1` on the server, on top of `PHONE_APPROVE=1` and the admin's switch, type `/ai-worker:phone shell on` at your computer: it shows a shell code once, and you type it once in the AI Worker window inside Telegram, under Settings. From then on, in away mode, a Bash command shows on your phone whole, with its folder and a warning when it cannot be undone. **Allow once** stays locked until you scrolled to the end and 3 seconds passed; a command that cannot be undone needs a held press. The command leaves your computer sealed: the server and Telegram carry it but cannot read it, nothing logs it, and the computer runs it only with your phone's own signature. The riskiest commands, and any that may show a secret, still wait at the computer: `sudo`, a delete outside the project or written in Python, Node or similar code, a forced push, a download run at once and more. At most 30 commands per away mode, 5 of them ones that cannot be undone. `/ai-worker:phone shell off` turns it off. The limits, among them what a taken-over server could do, are in SECURITY.md. Older plugins and servers keep working as before.

### Changed

- **Fewer questions about a download that is only read.** `curl … | python3 -c "…json.load…"` and `curl … | python3 -m json.tool` were asked about as a script downloaded and run at once. The plugin now sees that the program is in the command itself and only reads the answer as JSON. A download that a program runs is still asked about.

### Fixed

- **Two requests to the phone at the same time both wait for their answer.** The server held only one waiting call per computer, so a second request, from a command run in parallel or from another session, gave up at once: the phone said **Allowed once**, and the computer still showed its own prompt. Nothing was ever allowed by mistake. Each open request now has its own waiting call.

## 0.86.2 - 2026-12-30

### Changed

- **Fewer questions when Claude tidies up after itself.** A command that made a temporary folder and deleted it at the end (`d=$(mktemp -d)` … `rm -rf "$d"`) was asked about as if it deleted your own work, because the folder's name was in a variable. The plugin now reads that variable when it is set once, in the same command, to a folder in the system's temporary folder. Anything it cannot be sure of is still asked about: a variable set elsewhere or twice, a path below a folder `mktemp` may have failed to make, a setting that may not have happened.

### Security

- **The question before a delete no longer misses one inside a loop.** `rm -rf`, `git reset --hard` and the other risky commands were seen only at the start of a command, so one in a `for` or `while` loop, after `then`, in `( )` or `{ }`, after a single `&`, or behind `xargs -0`, `sudo -u` or `timeout` went through with no question. They are asked about now.

## 0.86.1 - 2026-12-30

### Changed

- **The window inside Telegram says where to answer a permission that has no buttons.** While Claude waited for a shell command, the window only said that it was waiting, with no word on why there was nothing to tap. A line now says to answer it on the computer, and that a shell command is never approved from the phone. The computer sends nothing more than before.

### Fixed

- **The server starts again on Python 3.8 and 3.9.** Two functions that build the installers used a way of writing types that only Python 3.10 and later can read, so an older Python stopped with an error before the server could start. The documents promise Python 3.8 or later, and that is true again.

## 0.86.0 - 2026-12-30

### Added

- **Your phone says whether a file is inside or outside the folder Claude works in.** A request to edit or read a file said only "read files", so a README and a key looked the same. The computer now works out where the file really is, following links, and sends one more word: inside or outside. The file's name and path still never leave the computer.

### Fixed

- **The minutes beside "waiting for your permission" are those of that permission.** The server timed a computer's whole wait, so a question left open in one session made a permission asked just now in another read 25 minutes, in the window inside Telegram and in the manager list. The bot could also stay silent about the new permission, taking it for the wait it had already told. Each kind of wait now has its own start. Alerts to managers still go by the person's whole wait.

### Security

- **A file that looks like it holds a secret is never put to your phone.** `.env`, `.ssh`, `.aws`, key files and names with words such as token or password wait for you at the computer, and so do a search that covers your home folder and a file whose place cannot be told. The plugin says so on the screen.

## 0.85.0 - 2026-12-28

### Added

- **Change the email of a computer from the Admin page.** When a person signs in to Claude with another email, the board refuses that computer's numbers (409), so nobody writes over someone else's. Until now the only way out was to stop the board and run `--forget-device`, which also took away the right to send from any network. The computer's row in **Computers and their keys** now says which email it uses, and **Change email** links it to that one, with your OTP and a line in the Admin log. Its key and its rights stay. The last 7 days move to the new email; older days stay under the old one. Only a computer sending with its own key can ask, and an admin can accept only the email shown.

### Fixed

- **The plugin says why the board refuses a computer with a new email.** It said "error 409"; it now says the board links this computer to another email or name, and to ask the admin to click **Change email**.
- **A computer refused for its email no longer asks every few seconds.** It waits 30 seconds, then longer each time up to 10 minutes, as for a refused key. After the admin accepts, it sends again within about 10 minutes.
- **A refused send changes nothing.** A send with a new email and another name could fill in a missing email in the board's memory before it was refused.

## 0.84.0 - 2026-12-19

### Added

- **Admins can verify their own phone from the Admin page, with the OTP.** Next to **Allow approving from a phone**, an admin whose Telegram is linked to their board account (Telegram page) and paired with a computer sees whether their phone needs the away code and until when, and a button **Verify my phone for 30 days**. It asks for the OTP and then counts exactly as typing the away code once: both ways write the same record, so the window inside Telegram, `/ai-worker:phone away` and the Admin page always agree, and unpairing or pairing again undoes both. So an admin away from the computer can verify from a phone that opens the Admin page. Only the admin's own chat, never someone else's; staff without an admin account still use the code their computer shows. The audit log adds `approve-verified-admin`; the server adds `POST /admin/phone-verify`.

## 0.83.1 - 2026-12-19

### Fixed

- **`/ai-worker:phone away` shows the away code in a window of the computer's own.** In 0.83.0 the code was meant to show in a box on Claude's screen, but the Claude desktop app does not draw that box, so the text said the code was in a box and there was none. The code now opens in a small window of the system (a dialog on macOS, a message box on Windows, zenity on Linux) that stays until you close it, and it is still not written to the session's log: the text reaches the window through the environment or standard input, never the command line. A computer with none of these falls back to the box, and then to the text as before.

## 0.83.0 - 2026-12-18

### Changed

- **Approving from a phone asks for the away code once in 30 days, not at every away mode.** The first time a Telegram chat answers a request, the window asks for the code `/ai-worker:phone away` showed, as before. Once it is right, the board remembers that chat for 30 days, across away modes: `/ai-worker:phone away` then shows no code and the window shows **Allow once** and **Deny** straight away. Unpairing (**Unpair my computers**), pairing a computer again, or 30 days ask for the code again; an away mode that would outlast the 30 days shows its code too. The other limits stay: away mode 8 hours at most, 2 minutes per request, never a shell command, only the paired owner answers, and 5 wrong codes lock the chat for 10 minutes. The audit log adds `approve-verified` when a chat types the right code. The trade-off, in SECURITY.md: once a chat typed the right code, a leaked bot token can answer that chat's own requests for up to 30 days; rotate the token and unpair if you think it leaked. The server adds a table, `phone_verified`, with only the chat's id on the board and the time (schema version 9); a plugin older than this still shows the code at every away mode and works as before.

### Fixed

- **The away code no longer lands in Claude Code's session log.** `/ai-worker:phone away` printed the code in the conversation, so it was written to the session's `.jsonl` file, though the text said it was saved nowhere on the computer. The code now shows in a row of its own on the screen, which the session's log does not keep, and only when a code is needed. Where Claude Code has no screen to draw that row (a `-p` run), the code is printed as before and the text now says it is in the session's log.
- **Telegram window: Return after the away code now shows Allow once and Deny.** The field kept the focus, so the buttons came only after a tap elsewhere.
- **Tunnel updates reach staff computers.** The server's installer copied the signed Viewer updates to `/opt/ai-worker` but not the signed Tunnel updates, so a Tunnel signed with `packaging/sign-tunnel-updates.sh` never left the server. `install.sh` now puts both in place.
- **A new Tunnel confirms through Tunnel (Tunnel 0.7.3).** Its first report to the board could leave by the computer's own network a second before the tunnel was up, and the connection kept from it carried every later report the same way; the board refused them as outside, and the update went back after 10 minutes. Each report, and each ask about the admin's open window, now opens a new connection. Seen on a Windows staff computer behind a real board; the test board had no outside rule.
- **Tunnel on Windows writes a log.** The service and the updater had nowhere to write on Windows; they now log to `tunnel.log` and `tunnel-update.log` next to the settings, including why a new Tunnel has not reached the board yet.
- **Admin page, Control button:** a computer whose AI Worker Viewer did not answer in time on one send lost its Control button until the next send that carried the ID. The board now keeps the Viewer ID last sent.

## 0.82.0 - 2026-12-17

### Added

- **Tunnel updates itself on staff computers (Tunnel 0.7.0).** The board offers a new Tunnel signed with the Viewer update key (or a spare key kept off the signing computer); a separate service swaps the program, writes each step in a journal so a kill or a power cut never leaves the computer without Tunnel, and puts the old program back when the new one does not reach the board within 10 minutes. It never restarts while someone controls the computer or its door is open. On the Admin page a new Tunnel goes first to the computers ticked **Try first** in the new Tunnel column, then to all with **Open to all computers**. Every computer has to be installed by hand once more to get it. See docs/TUNNEL-UPDATES.md.
- **Tunnel for Windows on ARM.** The Windows installer now carries the arm64 Tunnel and its driver; until now it was never built.

### Fixed

- **AI Worker Viewer updates on Ubuntu.** Tunnel ran apt inside its own service, which may not write `/usr`, so the Viewer package could not unpack. apt now runs in a unit of its own (`systemd-run`).

## 0.81.6 - 2026-12-16

### Changed

- **Admin page, Computers and their keys:** the Viewer column puts the version, the time and the door each on a line of its own instead of joining them with dots.

## 0.81.5 - 2026-12-16

### Fixed

- **Admin page, Computers and their keys:** dates and the Viewer text break between words only; a narrow table no longer cuts a date such as 16/12/2026 across two lines.

## 0.81.4 - 2026-12-16

### Fixed

- **The admin's AI Worker Viewer stops when a staff computer closes "Let admins in without asking" (Viewer aw-1.5.5-3).** When the person turned the door off, or an admin closed it, the session was cut with a reason the Viewer took for a network error, so it connected again on its own and the staff computer showed an Accept box at once. The staff computer now gives the reason "Not allowed: this computer no longer lets admins in without asking", and the Viewer stops there. Every staff computer installs the Viewer again after this update and cannot be controlled for a few minutes; an open door stays open.

## 0.81.3 - 2026-12-15

### Fixed

- **"Let admins in without asking" stays open when AI Worker Viewer updates itself (Tunnel 0.6.2).** The Viewer's installer replaces its folder, the door's file with it, so Tunnel closed the door a second later and told the admins. Tunnel now holds the door while the Viewer installs and writes its file again after.
- **The door survives a restart of the board (Tunnel 0.6.2).** The board keeps open doors in memory only; after a restart it answered "closed", and the computer closed its door without a word. The board now asks the computer to give the door again, unless an admin closed it or its time ran out, which it keeps on disk.
- **The tray ticks the length picked (Windows 2.10, Mac 1.21, Ubuntu 2.19).** Nothing in the list was ticked while the door was open, so people picked it again, which made a new password and another Telegram message. Picking the same length again now changes nothing.
- **Admin page, Computers and their keys:** an installer a computer already connected through but sent no usage through yet says "connected at …, no usage sent yet" instead of "not used yet", is never ticked with the unused ones, and asks plainly before it is cancelled. **Control without asking** shows when the door is open on such a place of the same person. The buttons of a row wrap instead of running past the edge of the table.

## 0.81.2 - 2026-12-15

### Fixed

- **The AI Worker icon on Windows really changes to the new version when it updates.** `AI Worker.exe` always carried file version 1.0.0, so Windows Installer kept the old file on every update while the new key and settings files went in; the icon stayed old, and a staff computer had no **Let admins in without asking** item even with Tunnel 0.6.0. The file version is now the app's own (2.9). The staff installer for Windows also installs the icon again when it was put in without the update key by an early staff installer, which could never update itself.
- **"Let admins in without asking" shows a new limit from the Admin page within about a minute (Tunnel 0.6.1).** While no window was open, Tunnel asked the board for the limit every 10 minutes, and a question that failed while the network was still connecting waited the full 10 minutes again. Now, when the tray reads the status and the limit is more than a minute old, Tunnel asks the board within 10 seconds, and a failed question is asked again after a minute. Tunnel on Windows staff computers does not update itself: it comes with the staff installer with Tunnel.

## 0.81.1 - 2026-12-15

### Changed

- **Unused Tunnel installers can be cancelled together on the Admin page.** With two or more under **Computers and their keys**, each line has a tick box, with **Tick all unused installers** and **Cancel ticked installers** above them; the OTP is asked once. The drop-down lists on the Admin page keep their arrow off the right edge and a gap above the line below.

## 0.81.0 - 2026-12-15

### Changed

- **The Ubuntu setup window is now the same program as on a Mac and Windows.** The `.deb` carries the small window program for amd64 and arm64, pinned by checksum in `packaging/setup-shell-lock.json`, and opens the same shared screens (`setup/ui`) as the other two. It needs `libwebkit2gtk-4.1-0`, which the package recommends and Ubuntu 22.04 and 24.04 desktops have. Without it, with no screen, or with `AI_WORKER_SETUP_WINDOW=classic`, the GTK window of 0.79.0 opens instead. **Close** with "Open My sessions when closing" opens the page over `http://127.0.0.1` with `serve.py`, so the snap Firefox can read it. The `.zip` for Terminal installs does not carry the window program. See [docs/SETUP-WINDOW.md](docs/SETUP-WINDOW.md).

### Fixed

- **On Ubuntu, a computer that cannot run Gemma is told it needs an NVIDIA graphics card, not an Apple chip.** The new window showed the Mac's line on every system.

## 0.80.2 - 2026-12-15

### Fixed

- **Right after `sudo apt install`, links on Ubuntu open in the browser, not the text editor.** The `.deb` opened the setup window without the desktop session's `XDG_DATA_DIRS`, so `xdg-open` in the window and in the tray icon it started could not find the snap Firefox until the next login: **Close** with "Open My sessions when closing" and **Open board** showed the page in the text editor. The package now passes the session's desktop variables from `systemctl --user show-environment`, and the window and tray icon add `/var/lib/snapd/desktop` when it is missing. **Close** also opens My sessions over `http://127.0.0.1` with `serve.py`, like `/me` and the tray icon. The Ubuntu tray icon is now version 2.18.

## 0.80.1 - 2026-12-15

### Fixed

- **`/me` opens My sessions on Ubuntu 24.04 again.** Ubuntu's default Firefox is a snap and may not read hidden folders, so the page in `~/.local/share/ai-worker` showed "Access to the file was denied". On Linux the plugin now hands the browser `http://127.0.0.1:<port>/<secret>/index.html` from a small server, `serve.py`, that it copies next to the page: it listens on this computer only, answers only the page's own files under a secret path, and stops after 30 minutes with no request. The Terminal installer and **Open board** in the Ubuntu tray icon open the page the same way. Without `python3` the file opens as before. macOS and Windows are unchanged. The Ubuntu tray icon is now version 2.17.

## 0.80.0 - 2026-12-14

### Added

- **Staff can let admins in without asking, for a while.** In the AI Worker icon on Windows, a Mac or Ubuntu, a person picks 1, 4 or 8 hours or until the end of the day, never longer than the limit an admin sets on the Admin page (**Computers and their keys**, off until set, OTP asked again). The Tunnel writes a password made for that time alone, which only the board and the admin who clicks **Control without asking** see; the Viewer takes only that password on a staff computer. When the time is up no new session starts and one already open goes on; turning it off, or **Close door**, cuts it at once. Every step is in the audit log and told to every admin chat on Telegram. It comes with Tunnel 0.6.0 and AI Worker Viewer `aw-1.5.5-2`; staff computers install that Viewer by themselves. Intel Macs keep Viewer 1.5.3, which still asks for a click. See [docs/INSTALL.md](docs/INSTALL.md) and the paragraph for staff in [docs/employee-notice.md](docs/employee-notice.md).

### Changed

- **The Mac and Windows setup windows are now one program with shared screens.** Both open the same pages (HTML, in `setup/ui`) inside a small window program pinned by checksum in `packaging/setup-shell-lock.json`, so the words, order and checks are the same on both, and a change to a screen no longer needs a rebuild. Windows shows the AI Worker logo and no black console behind the window; the remote support step says so in Details when it is already set up instead of asking again. If the new window cannot start (no WebView2 on Windows, no screen), the older window opens instead; `AIW_SETUP_WINDOW=classic` on a Mac and `AI_WORKER_SETUP_WINDOW=classic` on Windows choose the older one. See [docs/SETUP-WINDOW.md](docs/SETUP-WINDOW.md).

### Fixed

- **A computer without Google Chrome is told so once on the Done screen of the Mac and Ubuntu windows.** 0.79.0 showed both the old warning line and the new orange box with **Download Chrome**. The warning line is gone from the window; the Terminal installer still lists Chrome in its summary at the end. Windows was not affected.

## 0.79.0 - 2026-12-14

### Changed

- **The Ubuntu staff installer opens a real setup window, the same as on a Mac and Windows.** **Finish AI Worker setup** (and `sudo apt install ./<file>.deb`) used to open a Terminal with small pop-up questions. It now opens one window with the same screens, words and order as the Mac window: Introduction with the language switch, AI Lead, Account, Helper assistants, Installation with a progress bar and Details, Done. Passwords for remote support and for Gemma (Ollama) go through Ubuntu's own password box. It needs only Python 3 and GTK 3, which Ubuntu 22.04 and 24.04 desktops have; with no screen, or with `AI_WORKER_NO_WINDOW=1`, `bash INSTALL-Linux.sh` asks in the Terminal as before. See `packaging/linux-installer/README.md`.

### Fixed

- **Installing again over an older AI Worker now records the new plugin version.** `claude plugin install` does nothing to a plugin that is already there, so Claude Code kept showing the old version number, though the new code was the one loaded. The installers on Mac, Windows and Ubuntu now run `claude plugin update ai-worker@ai-worker` right after it.
- **The setup windows no longer tick Gemma on a computer that cannot run it.** The installer already skipped Gemma below 32 GB RAM, without a graphics card (an Apple chip on a Mac, NVIDIA on Ubuntu, NVIDIA or AMD Radeon on Windows) or with less than 25 GB free, but the window still showed it ticked. On such a computer Gemma is now unticked and greyed out, with what the computer lacks, on all three.
- **A computer without Google Chrome is told so on the Done screen.** The web testing skill needs Chrome, and the only sign was a line in Details. The Done screen of the Mac, Windows and Ubuntu windows now shows an orange box with a **Download Chrome** button. Chrome is still not installed by itself: that needs administrator rights and Google's software source.

## 0.78.2 - 2026-12-14

### Fixed

- **The Ubuntu Terminal installer no longer hangs after its last step.** It started the menu bar icon from a subshell that kept the installer's output open while the icon ran, so the window stayed on "MCP Chrome DevTools" and never showed "Done", though everything was installed. The icon now starts with none of that output.
- **`packaging/check-staff-installers.sh` checks the Tunnel version of the Ubuntu staff installer too.** The board builds that installer from `server/menubar/ai-worker-tunnel_amd64.deb` and `_arm64.deb`, which are not rebuilt with the rest: in 0.78.1 they were still Tunnel 0.5.0, so Ubuntu staff computers missed the Tunnel 0.5.1 fix until `python3 packaging/tunnel/build-deb.py` was run and the two files copied to the server. The check now fails when their version differs from `packaging/tunnel/VERSION`.

## 0.78.1 - 2026-12-14

### Fixed

- **A Windows staff computer that already had an older AI Worker Viewer keeps its Viewer settings after an install.** The Viewer's own setup kept copying in the background and cleared the folder after the installer had written the settings file, so the Viewer showed offline on the Admin page and Tunnel refused its updates ("this computer's Viewer is not a staff one"). The installer now waits until the new Viewer is in place, and checks the file is still there after restarting the Viewer, writing it again if needed. A computer already hit is mended by Start menu > Finish AI Worker setup.
- **A computer just installed no longer reinstalls the same AI Worker Viewer in its first half hour.** Tunnel had no record of the Viewer the installer brought, so its first check took the board's same Viewer for an update and installed it again: a few minutes in which the Admin page showed the computer offline. Tunnel 0.5.1 now takes the same version as installed on that first check, and installs only a different one.

## 0.78.0 - 2026-12-14

### Added

- **`ce-noslop` knows the tells of Vietnamese review and grading text (V39–V41).** Praise that names nothing from the work ("full of potential", "very impressive"), the same Strengths / To improve / Advice frame at the same length for every entry, and advice that fits any project ("keep developing the product"), each with its fix. V25 now also covers glossing a word the reader already uses, such as "PR (pull request)" for developers.

## 0.77.1 - 2026-12-14

### Fixed

- **Installing a staff computer again no longer leaves its old place in Tunnel.** A computer installed again from a newer package kept both places, so the Admin page could turn off the wrong one. Its first send through the new place now takes its older places out; installing again is just download and install.

## 0.77.0 - 2026-12-14

### Added

- AI Worker Viewer updates itself on staff computers. The Tunnel service there asks the board every few hours and installs a newer Viewer, only one signed with a separate Viewer update key compiled into Tunnel, never an older one, and never while someone is controlling the computer. The Admin page shows each staff computer's Viewer version in a new **Viewer** column. Sign updates with `packaging/sign-viewer-updates.sh`; computers installed before this take updates once installed again.

## 0.76.0 - 2026-12-13

### Added
- **Mac and Ubuntu: a staff computer away from the office sends through Tunnel too, as on Windows.** **Download for macOS** and **Download for Ubuntu (.deb)** on the Admin page ask who the computer is for and the OTP, like Windows, and give a file for that one computer: `AI-Worker-Plugin-Mac.zip` (the installer app, its signature kept intact) or the staff `.deb` with Tunnel. The Mac installer asks for the admin password once, for Tunnel and the Viewer, before it checks the connection; apt turns Tunnel on before the setup window opens. Tunnel stays on: the menu bar icon only turns it back on, and the service lets any account in for `on` and `status` only (Tunnel 0.4.1). `sudo apt remove ai-worker`, and `uninstall.sh` on a Mac, tell the board the computer leaves before Tunnel stops.
- **Windows: a staff computer away from the office can send through Tunnel.** On the Admin page, **Plugin for staff computers** > **Download for Windows**, an admin types who the computer is for, confirms with the OTP and downloads an `.msi` for that one computer: the server makes its key pair, keeps only the public half, gives it an address from `10.99.0.192` to `.254` and puts the private key in the file. Installing asks for the admin password once (with the Viewer); the service `AIWorkerTunnel` keeps the key readable only by SYSTEM and Administrators, and Tunnel is on at once. Tunnel stays on: the person cannot turn it off (the icon next to the clock only shows it, and turns it back on if it is off), and when the server stops answering for a while it is taken down and tried again every 10 seconds, so an admin can always reach the computer with the Viewer. Through the tunnel a staff computer reaches only `/health`, `/ingest*`, `/gemma/auth`, `/releases/` and `/app/staff/`; the board refuses the rest with 403, and docs/INSTALL.md gives the ufw rules for `10.99.0.192/26`. Turning it off on the Admin page, revoking the computer's key or deleting the computer takes it out of the tunnel. Tunnel now takes up to 64 computers (the board and the Tunnel server 0.4.0); update the Tunnel program before the board. Needs `AI-Worker-Plugin.msi` built with `-Tunnel` (wintun 0.14.1, checked by SHA256). Removing AI Worker from that computer tells the board first, through Tunnel, so its place and key go at once (an old copy of the `.msi` no longer works); with Tunnel off or no network at that moment, turn it off on the Admin page.
- **Ubuntu and Intel Macs: the staff installers carry AI Worker Viewer.** The staff Ubuntu `.deb` installs the Viewer after apt finishes (reading the package lists again when a dependency gives 404), and staff installers for Intel Macs now have it too, so an admin can help those computers with **Control**.

### Changed
- **The staff menu of the icon is the same on Windows, Mac and Ubuntu:** **Open board** (the page `/me` opens), **Tunnel** with "Connected at …" when the computer has it, when usage was last sent, **Start at login**, **Language** (English until the person picks one; the Windows installer no longer writes a language) and **Quit**. **Share my screen** is gone from the menu; `/ai-worker:share-screen` still works. App versions: Mac 1.19, Windows 2.7, Ubuntu 2.15.
- **Ubuntu: the staff installer also sets up the menu bar icon in staff mode.** With `"menuBar": true` in the team package, the Ubuntu setup copies the icon into the person's own folder (no admin password) and starts it at login. Its short menu has **Share my screen** (the same one-time link as `/ai-worker:share-screen`, asked with this computer's own key), when this computer's usage last reached the team board, **Start at login** and **Quit**; it never pairs. It updates itself from `/app/staff/linux` with the computer's key, after checking the release signature, and asks for no password. A computer whose icon a manager paired, or with the managers' `ai-worker-menubar` package, is left as it is.
- **Mac: the staff menu bar app shows when usage last reached the board and updates itself.** Its menu gains a line such as "Usage sent at 23:10" (or that the board is not taking this computer's usage), and the app now fetches new versions with the computer's own key from `/app/staff/mac`, checking the release key's signature, instead of waiting for the next staff package. The server answers `/app/staff/mac`, `/app/staff/windows` and `/app/staff/linux` (manifest, and the package a few times an hour per computer) only to a computer's own key.
- **Windows: the staff installer also sets up the AI Worker icon next to the clock in staff mode.** A company `AI Worker plugin.msi` built with the menu bar app inside it installs that app for the person only (no admin rights) when the setup finishes, pointed at the team server, and starts it. Its short menu has **Share my screen** (the same one-time link as `/ai-worker:share-screen`, asked with this computer's own key), when this computer's usage last reached the team board, **Start at login** and **Quit**; it never pairs. It updates itself from `/app/staff/windows` with the computer's key, after checking the release signature. A computer whose icon a manager paired is left as it is, and uninstalling the plugin `.msi` removes a staff icon too.
- **Windows: the Gemini box says signing in can wait.** Unlike ChatGPT, the installer does not wait for the Gemini sign-in, but the box had no **Later** button, so it looked required; it now ends with "To do it later, just click Close."
- **Admin page: one table for staff computers, with Tunnel as columns.** "Computers and their keys" and "Staff computers in Tunnel" listed the same computers twice. A computer's row now shows its Tunnel address, who made its installer and when it last connected, with **Turn Tunnel off** next to **Block sending**; an installer no computer has used yet is a line under the table with **Cancel installer**.
- **AI Worker Viewer 1.5.5** for Windows, Apple silicon Macs and Ubuntu (release `aw-1.5.5-1`): a remote session whose other computer stops answering through the relay now closes within about a minute with a message, instead of hanging. Intel Macs keep Viewer 1.5.3. The Viewer is not updated on computers already installed: it comes with the next installer.
- **The installer's connection step is named plainly:** "Check the connection to the server".

### Fixed
- **Windows staff installer: no false "the server is blocking this network" with Tunnel.** The connection test ran before the Tunnel step, so a staff computer at home always saw it; with Tunnel it now runs after that step and tries a few times.
- **Windows staff installer: "Could not set up remote support" right after the Viewer installed.** Restarting the Viewer's service could come while its own setup was still changing it; it now tries again for up to 30 seconds. Until then, Tunnel's key also stayed in the registry.
- **Staff computers in Tunnel were refused as "outside the office" (403).** Caddy's template keeps the whole tunnel in `@away`, so admins' phones in Tunnel still count as outside; the board now never counts a staff place (`10.99.0.192` to `.254`) as away, since it reaches only its own paths anyway. No Caddy change is needed.
- **"Remote desktop is offline" for a staff computer in Tunnel.** The Viewer's ID server answered from the tunnel card's address (`10.99.0.1`), while the computer's Tunnel takes packets from the board's address only, so every answer was dropped. The Tunnel server now answers the board's computers (`10.99.0.128` to `.255`) from the address it reaches the Internet with; update the Tunnel program (install.sh does it).
- **Admin page: downloading a staff installer twice left two rows for one computer.** The button now shows "Making the installer… N s" and the download progress and cannot be clicked again meanwhile; and a new download under the same name, while the earlier installer never connected, holds no computer and is under a day old, takes back that place with a new key, so only the newest file works.
- **Staff computers sending through the Go receiver had no Tunnel address on the Admin page** and no **Turn Tunnel off**; revoking them would not take their Tunnel place out. The receiver path now ties the place to the computer as `/ingest` does.
- **The board could list one office twice.** Picking the province again under "New location" for a second network of an office named after it made a second location of the same name; that network now joins the office already named so. An existing duplicate is removed on the Admin page: remove its network, then add the network to the office under "Existing branches".
- **Telegram said "Windows installer" for a Mac or Ubuntu staff installer with Tunnel;** it now names the system.
- **Windows setup window: a button could cut its own label** (the Vietnamese one lost its last letter) on a computer that draws text larger. The language buttons and **Back** / **Next** now size to their text, and the account box grows when needed.
- **Ubuntu 24.04: the setup lists (language, AI Lead, helpers) were cut,** so some rows could not be seen. They are taller now.
- **Ubuntu: `apt purge` left the Viewer's staff role file** in `/etc/ai-worker-viewer`; purging the plugin or the staff Tunnel package now removes it (an admin's file is left alone).
- **Two Admin page hints said staff could still share their screen from the menu or turn Tunnel off;** both were removed from the staff menu in this version.


## 0.75.4 - 2026-12-10

### Fixed
- **Windows: an uninstalled Claude app no longer shows as "signed in".** After the Claude app was removed, the AI Lead step still showed Claude Code as signed in, from the `.claude.json` the app left behind. Since 0.74.4 the installer told an uninstalled app by its `.dead` file being newer than the `app-<version>` folder, but on a real computer both were written in the same second. The installer now counts the app as installed only when its program, `app-<version>\claude.exe`, is there: an uninstall removes it and leaves only `squirrel.exe`.

## 0.75.3 - 2026-12-10

### Fixed
- **Windows: Gemini is found where Antigravity's installer puts it.** On a real computer `agy` was in `%LOCALAPPDATA%\agy\bin`, a folder AI Worker did not look in; it was found only through PATH, which a window opened from the `.msi` may not have yet, so the AI Lead step could say Gemini was "not installed". Both the AI Lead step and the helpers step now look in that folder too.

## 0.75.2 - 2026-12-10

### Fixed
- **Windows: the Gemini sign-in button shows when Gemini was already installed.** With Gemini ticked and the `agy` command already on the computer, the installer said "Gemini: installed" and offered no way to sign in, even when it had never been signed in. The last page now shows the **Sign in to Gemini** box in that case too ("If you have not signed in yet…"). Seen on a real Windows computer with 0.75.1.
- **Windows: no red error lines from OpenAI's installer when Codex installs fine.** OpenAI's Codex installer can stop at its last step with a red "Cannot find path …\current\bin", a step AI Worker has finished itself since 0.74.5. Those lines no longer go to the log when Codex ends up ready; they still show when Codex, Ollama or Gemini could not be installed.

## 0.75.1 - 2026-12-10

### Fixed
- **Windows: the last button of the install page can be reached again.** On a screen scaled to 150%, once the ChatGPT sign-in box and a note showed, **Show the log** stayed half under the bottom bar even scrolled to the end; an error box at the end of the page could have been hidden the same way. The page now scrolls all the way to its last control, and a box that asks something of you (ChatGPT, Gemini, the `/plugin` commands, an error) scrolls into view when it appears. Seen on a real Windows computer with 0.75.0.
- **Windows: the AI Lead step finds Codex when it is installed.** Started from the `.msi`, Windows can refuse to go through the folder link in front of Codex ("untrusted mount point"), so the step said Codex was "not installed". It now also looks in the downloaded release folder, as the setup has done since 0.74.5.

### Changed
- **Windows: `UNINSTALL-Windows.bat` says the helper assistants stay.** ChatGPT (Codex), Gemma (Ollama) and Gemini are separate tools that may be used outside AI Worker, so the uninstall keeps them; its last lines now say so and where to remove them (Settings > Apps).

## 0.75.0 - 2026-12-10

### Changed
- **Windows: the installer no longer shows a black console window, from start to finish.** After **Install**, the installer window stays open and runs the install itself on a new page: the list of steps with the one running, the last line it printed, and **Show the log**. What used to wait in the console now waits in the window, with words and buttons: the ChatGPT sign-in says it waits for the browser and has **Open the sign-in page again**; Gemini has a **Sign in to Gemini** button; when the computer has the Claude app but no `claude` command, the two `/plugin` commands each come with a **Copy** button; an error says which step failed and offers **Copy the log**; the last page has **Close** instead of "Press any key". The steps are read from the same kind of `@@` lines the Mac installer app reads from `install-steps.sh`.
- **Windows: AI Worker plugin.msi opens the setup without a console.** Its finish screen and the Start menu entry "Finish AI Worker setup" now open `AIWorkerSetup.exe`, a small window program that runs the setup hidden; remote support (AI Worker Viewer) is a step of the installer window, and an error while unpacking shows in a message box. Where no window can be shown at all, the setup opens in a console as before. Started from the zip, the console of `INSTALL-Windows.bat` is hidden while the window is open (with Windows Terminal as the default terminal, Windows may keep it visible).

### Fixed
- **`ce-noslop` keeps a real hedge.** Rule V28 told the editor to swap a hedged phrase for another hedge; now, when the hedge carries a named person's opinion or an unsure claim, the sentence stays as written.

## 0.74.5 - 2026-12-10

### Fixed
- **Windows: with the Claude app uninstalled, the AI Lead step no longer marks Claude Code "signed in".** 0.74.4 offered **Install Claude**, but the label next to Claude Code still read the email from the `.claude.json` the app left behind. Now that file counts only when a `claude` command or the Claude app is on the computer.
- **Windows: after Install Claude, the installer adds AI Worker to Claude by itself.** Because of that wrong label, the window never looked for the `claude.exe` the new app downloads, so the setup fell back to asking you to paste two `/plugin` commands into the app. The window now looks for it, and the setup looks once more after the window closes.
- **Windows: Codex no longer shows as "could not install" when it did install.** Started from the `.msi`, Windows can refuse to go through the folder links Codex uses ("untrusted mount point"), both in OpenAI's installer and in AI Worker's own last step, even though `codex` works in a new PowerShell window. AI Worker now uses `codex.exe` from the downloaded release folder during setup, and when Codex is already downloaded it finishes that install instead of running OpenAI's installer again. Seen on a real Windows computer: the setup said Codex could not be installed, then `codex --version` printed 0.175.0 in a new window.

## 0.74.4 - 2026-12-09

### Changed
- **`ce-noslop` knows 12 more Vietnamese tells (V27–V38).** They are Vietnamese forms of rules it already had for English: authority with no name, roundabout "is/has" phrasing, vague links, maxims, warm-up openers, arguing with no one, questions it answers itself, dramatic fragments, stacked hedges, a heading said again, the em dash, and text about itself. The list follows humanizer-tieng-viet in SuperGrads/claude-skill (MIT).

### Fixed
- **Windows: after the Claude app is uninstalled, the installer no longer says Claude is installed and signed in.** Windows' uninstaller leaves `%APPDATA%\Claude` (with the `claude.exe` the Code tab downloaded), `.claude.json` (with the email) and the installer's own `%LOCALAPPDATA%\AnthropicClaude` folder, where it writes a `.dead` file. Since 0.74.2 the installer trusted those leftovers, so the AI Lead step showed "signed in" and never offered **Install Claude**. Now the app counts only when its newest `app-<version>` folder is newer than `.dead` (a reinstall makes a new one), or the Microsoft Store app is there; a leftover `claude.exe` is not used. Seen on a real Windows computer after uninstalling Claude from Settings.

## 0.74.3 - 2026-12-09

### Fixed
- **Windows: ChatGPT (Codex) installs even when OpenAI's installer stops at its last step.** On Windows PowerShell 5.1 the official installer downloaded and checked Codex, then failed to make its folder on PATH (`Cannot find path ...\.codex\packages\standalone\current\bin`), so the helpers step said Codex could not be installed. AI Worker now finishes that step itself: it links `%LOCALAPPDATA%\Programs\OpenAI\Codex\bin` to the downloaded release and adds it to the user's PATH, then goes on to the ChatGPT sign-in. Tried by hand on a real Windows computer: `codex --version` then printed 0.175.0 in a new window.
- **Windows: Install Claude shows how much is downloaded.** Run hidden, winget prints no "MB / MB" line, so the progress bar only moved back and forth; the line under it now counts the megabytes of the installer winget is downloading.

## 0.74.2 - 2026-12-09

### Changed
- **Install Claude on Windows shows a progress bar.** While winget downloads Claude, the AI Lead step shows the percent downloaded, read from winget's own "MB / MB" line; while it installs, or when winget prints no sizes, the bar moves back and forth.

### Fixed
- **Windows: the installer sees that Claude is signed in when the Claude app came from the usual installer.** The Claude app keeps its sign-in inside the app, so the `claude.exe` its Code tab downloads says "not signed in" when run on its own; the installer then read the email the Code tab writes in `.claude.json` only for the Microsoft Store app. With the app from winget or claude.com/download (the **Install Claude** button included), the AI Lead step kept saying "not signed in" after signing in and opening the Code tab. Now any `claude.exe` the app downloaded falls back to `.claude.json`, and the installer also looks for it in the Store app's own copy of AppData (`Packages\Claude_*\LocalCache`), in case a later app or winget package keeps it there; a `claude` command installed on its own that says "not signed in" is still believed.

## 0.74.1 - 2026-12-09

### Fixed
- **The Windows install window is taller, so the AI Lead step fits.** With Claude missing, the note under the choices wrapped to three lines and pushed the **Install Claude** button below the bottom edge, where it had to be scrolled to; the window is now 60 pixels taller, and the note only says that Claude is not on this computer.

## 0.74.0 - 2026-12-09

### Changed
- **The installers ask everything in their windows, not in the console.** On Windows, choosing Claude Code on a computer without Claude now shows an **Install Claude** button on the AI Lead step: it installs Anthropic's app with winget in the background (clicking it accepts Anthropic's and the winget source terms, as the step says), or offers the download page when winget is missing or fails, and **Continue** waits until Claude is there. A new **Helpers** step ticks ChatGPT (Codex), Gemma and Gemini, and whether to open My sessions at the end, so the console that follows asks nothing. Without a window (answers file, `AI_WORKER_NO_WINDOW=1`) the questions are asked in text as before. On Ubuntu, "Finish AI Worker setup" asks its questions in dialog boxes when the desktop has zenity (the `.deb` now recommends it); the Terminal stays for the progress lines, and without zenity or a desktop the questions stay in text. On the Mac the window already asked everything; it no longer reports "Could not install Ollama" when Ollama's installer stops at adding the `ollama` command, which needs a password the window cannot type, since Ollama itself is installed.
- **Claude Code's line on the AI Lead step is plainer:** "An AI coding assistant, uses your Claude account.", in the Windows and Mac installers.

### Fixed
- **The AI Lead step on Windows shows the whole line under each choice.** A line that wrapped to a second line, such as the one under Claude Code, was cut off at the box's fixed height; each box now grows with its text.

## 0.73.1 - 2026-12-09

### Fixed
- **The Windows setup windows look like AI Worker's own.** The staff plugin's `.msi` showed the menu bar app's left image, which says "FOR MANAGERS"; it now has its own, with "PLUGIN" under the name. The install window that follows used the Windows icon on a computer without the Claude app; it now has the AI Worker icon, and a large faint G in its left column like the `.msi` windows. On the AI Lead step, the box of tags next to each name kept its first size and hid the middle of the line under it; it now fits its tags.

## 0.73.0 - 2026-12-09

### Added
- **Your own computer on your phone, and approving from it while you are away (both off by default).** With the window inside Telegram on, `/ai-worker:phone` shows a one-time code; typed in the window's Settings, it pairs that chat with that computer. The window then shows a strip with only your own computers and what each waits for, and the bot writes to that chat alone when Claude there has waited a minute or more for a permission or an answer, naming no one. On top of that, with `PHONE_APPROVE=1` in the server's env file and the new **Allow approving from a phone** switch on the Admin page (OTP; every admin chat is told), `/ai-worker:phone away [hours]` puts this computer in away mode for 4 hours (8 at most) and shows an away code: a permission prompt to edit or read files, fetch a web page or use a connected tool that does not send or change anything then waits up to 2 minutes for **Allow once** or **Deny** in the window, after the away code is typed once. Only the kind of tool leaves the computer. Shell commands, the plugin's own questions and tools that send, change, delete or run never go to the phone; no answer or any error shows the prompt on the computer as before. Only the paired owner answers, each request once; every step is in the audit log. `/ai-worker:phone back` ends it. If the proxy lets the window in from outside the offices, add `/tg/phone`, `/tg/phone-pair`, `/tg/phone-unpair`, `/tg/approve` and, with the computer's key, `/phone/code` and `/approve/*` (`server/aiworker.caddy`). The connector for Codex, Cursor and Gemini CLI does not approve.

### Changed
- **`ui-ux-pro-max` brought in up to nextlevelbuilder/ui-ux-pro-max-skill `a3cceff`.** Searches now understand Chinese (simplified and traditional) and Japanese product terms; `--density 7` or more, or an admin, operations or back-office query, picks an app-shell layout and leaves out blur-heavy styles; asking for a light theme derives a light palette; tables of CJK text line up by display width; `SKILL.md` and its two references say when to run the detailed searches and the final checklist. Upstream's new `scripts/tests/` are not taken, as before.
- **`improve-codebase-architecture`, `domain-modeling` and `grilling` brought in up to mattpocock/skills `9169c92`.** `improve-codebase-architecture` loads `grilling` and `domain-modeling` together as soon as a candidate is picked; `domain-modeling` links "bounded context" to its DDD meaning; `grilling` drops the line that let Claude keep asking while a sub-agent looked up a fact, as upstream did.
- **`browser-testing-with-devtools` brought in up to addyosmani/agent-skills `57d90c8`.** Its example of injected text is worded generally; the stricter navigation rule kept here is unchanged.

### Fixed
- **`/update` on Claude Code 2.1.318 and later.** That version made `/update` its own name for `/restart`, so typing it restarted Claude Code instead of updating AI Worker, and the plugin's attempt to register the name was refused, which also left `/board`, `/phone` and `/share-screen` unregistered. The plugin now skips any short name Claude Code already uses, and every message, the help list and the guides say `/ai-worker:update`, which works on every version.

## 0.72.0 - 2026-12-08

### Added
- **A new skill, `prove-it`, from DeadInternetStudios/100x-engineer-skill (MIT).** Before Claude says a job is done, fixed, working or passing, or before a commit or a pull request, it runs the smallest real check that could prove the claim wrong, after the last edit, shows the output, and ends with one sentence on what was checked and what was not. It goes to Codex, Cursor and Gemini CLI with the other portable skills. `commit-trail` still writes the commit message.

### Changed
- **`ce-noslop` now knows Vietnamese.** Before, on Vietnamese text it applied only its general tests. It now reads `references/patterns.vi.md`: 23 Vietnamese tells (stock phrases that claim a role or importance without naming it, adverb-plus-adjective padding, ready-made metaphors and conclusions, words translated from English AI prose, set-up openers and recap closers, assistant phrases), each with its fix, and three rules that keep it from over-editing: informal text such as chats and comments stays as written unless two different tells show, a sample of the writer's own text wins over every rule, and the forms of address and formality stay. The three rules follow blader/humanizer (MIT).

## 0.71.0 - 2026-12-08

### Changed
- **The Tunnel server runs on AI Worker's own program, no longer on the Linux tunnel tools.** `aiw-tunnel server` (Linux only) runs the tunnel on a TUN card `aiws0` as the systemd service `ai-worker-tunnel-server`: its own user, only `CAP_NET_ADMIN`, only `/dev/net/tun`, the rest of the system read-only, restarted if it stops. Its settings are in `/etc/ai-worker-tunnel-server/` (`server.conf` with the key and port, `devices.conf` with the devices added by `tunnel-server.sh`, root writes, the service reads), it lets in the computers on the board's list by the same rules as before (now in Go, with unit tests), and it writes the board's status to `/run/ai-worker-tunnel-server/status`; the board reads that, or the older place. `server/tunnel-server.sh` now sets that up, with `--add`, `--status`, `--migrate`, `--rollback` and `--cleanup-legacy`, and installs only `qrencode`. The program comes as `server/tunnel-bin/aiw-tunnel-linux-<arch>` with `SHA256SUMS`, built by `packaging/build-tunnel-server.sh` or taken from the release. On a server set up before, `sudo bash install.sh` with the program there moves the tunnel by itself (detached from the SSH session by `systemd-run`): same key, same port, the devices of the older file and any added by hand kept, phones and computers changed in nothing; if the new service does not come up within 10 seconds it goes back to the older setup and is not tried again until `--migrate`. Without the program, the older setup keeps running and `install.sh` says how to get it. `--cleanup-legacy` removes the older settings and services once the switch is done and names the package to remove. Tunnel's core is now the pinned library copied into `packaging/tunnel/internal/core` with only its import paths changed (`update-core.sh`, `--check` in CI), and the weekly workflow `tunnel-core-watch.yml` opens an issue when that library has a newer commit or a known vulnerability. Tried on an Ubuntu 26.04 arm64 virtual machine: `tests/linux/test-tunnel-server.sh` 63 of 63 (a phone played by the kernel's tunnel from the printed lines, and the `aiw-tunnel` client let in from the board's list, both through the new server), `tests/linux/test-tunnel-migrate.sh` 33 of 33 (a server made by the 0.70 script moved by `install.sh`, `--rollback`, a switch made to fail, `--migrate` by hand and `--cleanup-legacy`; the server switched in 578 ms, the phone and the computer had no answer for about 15.5 seconds, until each connected again on its own), `tests/linux/test-tunnel-linux.sh` 17 of 17 with the program and 15 of 15 with the `.deb`, `tests/linux/test-tunnel-peers.sh` 17 of 17, part S6 of `tests/linux/test-server.sh`. Not tried: a production server, an amd64 server, a real phone or Mac against the new server.
- **Tunnel no longer goes by the name of the library under it.** On the server, `wg-phone.sh` is now `server/tunnel-server.sh`, the root service `ai-worker-wg-peers` (`wg-peers.sh`) is `ai-worker-tunnel-peers` (`server/tunnel-peers.sh`), and it writes its state to `/run/ai-worker-tunnel-peers`. `install.sh` removes the old service, moves a `TUNNEL_STATUS=/run/ai-worker-wg/status` line in `/etc/ai-worker.env` to the new folder, and gives the tunnel's firewall rule the note `ai-worker tunnel`; the peers stay on the tunnel card throughout, so no device drops. The tunnel card itself (`wg0`) and the tools it runs on are unchanged for now. The Tunnel service's two messages that still said "remote access" say Tunnel (aiw-tunnel 0.3.2, Mac app 1.17, Ubuntu app 2.13; the Vietnamese file keeps the old wording too, for older services). Tried on an Ubuntu 26.04 virtual machine: a server set up by 0.70.2 (tunnel up, the old service, one computer let in by the board, the old firewall note), then the new `install.sh`: the old service gone, the new one running, the tunnel card not restarted and its key kept, the phone and the computer still on it, the firewall note changed with the port open throughout; also the new part S6 of `tests/linux/test-server.sh`, `tests/linux/test-tunnel-server.sh` and `tests/linux/test-tunnel-peers.sh`. Not tried: a production server, and the Mac app 1.17 built (only its text changed).
- **AI Worker Viewer's server no longer runs under the original program's name.** `server/viewer-server.sh` now builds the image `ai-worker-viewer-server` on the server from `server/viewer-server/Dockerfile`: the same open-source server programs, version 1.1.16, pinned by the digest of their multi-architecture image (amd64, arm64, arm/v7) and only renamed `aiwv-id` (ID server) and `aiwv-relay` (relay), so `docker ps`, the process list and the image's labels and history no longer show the original names. Running the script again on a server set up before replaces the two containers and the old image; the key in `/var/lib/ai-worker-viewer-server`, the computers' IDs, the ports and the ufw rules stay. `--remove` also deletes the image. The ports are now opened to Tunnel (`10.99.0.0/24`) when the server has either the older `/etc/wireguard/wg0.conf` or the Tunnel server's `/etc/ai-worker-tunnel-server/server.conf`. Tried on an Ubuntu 26.04 arm64 virtual machine with Docker 29 (classic builder): a fresh setup; a server set up by the earlier script, then the new one twice (the key's SHA-256 unchanged, the old image gone, the image built only once); the four ports listening; `--remove`. Not tried: a production server, an amd64 server, a server whose Docker builds with BuildKit.

## 0.70.2 - 2026-12-07

### Added
- **`server/viewer-server.sh` sets up the server side of AI Worker Viewer in one command,** and `docs/INSTALL.md` has a new part, "Remote support with AI Worker Viewer", that walks a team through it from the server to the Control button. `sudo bash viewer-server.sh <board name>` runs the ID server and the relay in Docker (pinned version, containers `ai-worker-viewer-id` and `ai-worker-viewer-relay`, both refusing a computer without the server's key), opens their ports in ufw only to `OFFICE_NETS` and Tunnel (`--nets` for chosen networks, `--everywhere` for every network, and a note when `OFFICE_NETS` holds a whole provider range), writes `VIEWER_SERVER` and `VIEWER_KEY` into `/etc/ai-worker.env` and restarts the webhook, saying first that the installers will now set up the Viewer (`--server-only` runs the servers and leaves the installers as they are); `--remove` takes it all away and keeps the key unless `--purge`. Tried with stand-in commands on a Mac and on one production server that ran the servers by hand before: the key stayed the same.

## 0.70.1 - 2026-12-07

### Changed
- **AI-Worker.pkg sets up AI Worker Viewer without a hand-built app.** With `VIEWER_SERVER` and `VIEWER_KEY` set, `packaging/tunnel/build-pkg.sh` fetches and checks the Mac build pinned in `packaging/viewer-lock.json` (`VIEWER_APP` still names one built by hand). The Viewer build runs on one kind of Mac (Apple silicon for now), so on the other kind the installer leaves the Viewer part out and does not show it.
- **A shorter Tunnel menu on the Mac** (menu bar app Mac 1.12). Before Tunnel is set up, the menu offers only **Enter Tunnel code**; **Copy public key** and **Paste server settings**, for a server where `tunnel-server.sh` adds each computer by hand, show only while Option is held.

### Fixed
- **A computer that enrolls in Tunnel again replaces its old row.** After AI Worker was removed and installed again on a Mac, the new Tunnel key was added next to the old one, which could no longer connect, and the Admin page kept both until an admin revoked the old row by hand. Enrolling now takes out the earlier key of the same computer.
- **Pairing the Mac menu bar app shows that it worked** (menu bar app Mac 1.13). After the account and 6-digit code were accepted, the app only noticed at its next check, up to a minute later, and opening the panel again in that time showed the empty pairing form, as if nothing had happened. The pairing page now tells the app at once, and the panel turns into the board; opening the panel while a pairing waits asks the server first.
- **The menu bar app's pairing form says Sign in**, title and button, since it asks for an account and a 6-digit code like any sign-in. The server installer no longer names WireGuard in its Tunnel step.
- **A network that may not open the board sees a short page in the board's colours**, with the AI Worker logo, a VI | EN switch and a Reload button, saying to use an allowed network or turn on Tunnel, instead of a bare "Forbidden" (`server/aiworker.caddy`; on a running server, put the new `header @outside` and `respond @outside` lines in your own Caddy block).
- **An unpaired Mac menu bar app opens the sign-in form** (menu bar app Mac 1.16). After the computer was unpaired, from Telegram or the Admin page, the panel showed a tall, mostly empty page saying it was not paired and to ask an admin for a code. The page now tells the app, which checks with the server and shows the sign-in form; other apps see a short line saying the computer is signed out.
- **Turning Tunnel on for a computer works while its menu bar panel is open.** The panel's page asks the server with the app's own sign-in, and the Tunnel invite is handed out only once, so a page that asked first took the invite and did nothing with it: the computer never connected until someone pasted the code by hand. The panel's page now says it is the panel (`X-Mini-Panel`) and never gets the invite.

## 0.70.0 - 2026-12-07

### Changed
- **Simpler AI Worker Viewer screens** (Viewer aw-1.5.3-5, pinned in `packaging/viewer-lock.json`). The staff edition shows only its ID and a tip to click Accept: no Settings, About or one-time password box. The admin edition is titled Admin, its connect menus keep Connect, Transfer file, View camera and Terminal, and the Discovered tab is gone. The Language menu offers Default, English and Vietnamese, and the Help link macOS could not open is gone.

### Added
- **"Open AI Worker Viewer" in the Mac menu bar menu** (menu bar app Mac 1.11), on an admin's Mac where AI Worker Viewer is installed: right-click the menu bar icon to open it, instead of looking for it in Applications.

### Fixed
- **The Mac menu bar panel no longer stays on "Forbidden" after Tunnel reconnects** (menu bar app Mac 1.11). A page opened while the tunnel was off or reconnecting kept its connection on the outside network, so the panel showed the proxy's "Forbidden" until the app was quit, even with the tunnel back. Reloading, a new web view or clearing its data did not help; only a fresh web data store did. On a 403 page from the proxy the panel now moves to a fresh store once and loads again, keeping its saved settings; if it is still refused, a small panel says AI Worker can't open on this network and to turn on Tunnel (or, without Tunnel, to use the office network). The panel's short messages ("Cannot reach the server", this one) now show at all; before, the panel kept "Connecting…".

## 0.69.0 - 2026-12-06

### Added
- **Remote support with AI Worker Viewer, as part of the AI Worker installers (not rolled out by default).** When the server has `VIEWER_SERVER` and `VIEWER_KEY` set, the staff installers for Windows and Mac also set up AI Worker Viewer; a staff computer can only be controlled, and each session must be accepted with a click. `AI-Worker.pkg` gives an admin's Mac the controlling side, and the Admin page shows a "Control" button next to each computer that reported its Viewer ID. On Windows the step asks for the computer's administrator rights once; saying No skips only this step. The Viewer build is pinned in `packaging/viewer-lock.json` and checked by SHA-256. Without the two settings nothing changes.

### Fixed
- **The TURN addresses in the install guide and `server/ai-worker.env.example` are separated by commas.** The example had a space between them, and `install.sh` reads `/etc/ai-worker.env` as shell lines, so a server set up from it stopped at step 4 with `command not found`. The board reads both forms. If yours has a space, change it to a comma and run `install.sh` again.

## 0.68.2 - 2026-12-04

### Fixed
- **Screen sharing that cannot connect no longer tells the person the admin stopped.** When the admin's browser could not reach the person's, the share page said "{admin} stopped viewing" though nobody had clicked anything. The admin's page now ends the session as failed, and the person reads "Could not connect to the admin's computer, so nothing was shared. Let the admin know."
- **The install guide no longer says the same office network needs no relay.** Without coturn the picture only gets through on one network segment; Wi-Fi and wired, two floors, Tunnel or a virtual machine are already apart. Tried on the company server: a Windows virtual machine could not reach an admin on Tunnel until coturn ran, then the picture came through.

## 0.68.1 - 2026-12-04

### Added
- **A switch for screen sharing on the Admin page**, under **View a screen**, so turning it on or off no longer needs the server's command line. Admin role only, with the OTP asked again each time. Each change is written to the audit log (`share-screen-on`, `share-screen-off`) and told to every Telegram chat of an admin. Turning it off makes every share path 404 at once and drops the links and sessions already made. `SHARE_SCREEN=1` in `/etc/ai-worker.env` now only means "on until an admin turns it off", an empty value means off until an admin turns it on, and `SHARE_SCREEN=0` locks it off: the switch is greyed out and the server refuses it.

## 0.68.0 - 2026-12-04

### Added
- **Let IT see my screen**, off until `SHARE_SCREEN=1` in `/etc/ai-worker.env`. A person types `/ai-worker:share-screen` in Claude; the plugin asks for a one-time link (10 minutes) with the computer's own key and opens a page in the browser that shows a 4-digit code. The person reads it to IT by phone, an admin types it under **View a screen** on the Admin page (Admin role, OTP asked again, 5 wrong codes per admin in 10 minutes), the page names the admin, and only a click on **Share** opens the browser's own picker (screen, window or tab). View only: no sound, no control, no recording. If Claude is broken on that computer, **Make a link for someone** gives the admin a link to send, and the Admin page warns that the name is not checked. The picture goes from browser to browser (WebRTC); the server only passes the offer and the answer, in memory and never in a log. A session lasts 30 minutes at most, ends when a side is silent for 45 seconds, and either side can stop it. The audit log records `share-ticket`, `share-request`, `share-claim`, `share-claim-failed`, `share-allow`, `share-refuse` and `share-end` (who viewed whom, both IPs, the device, seconds; no picture), and every Telegram chat of an admin is told when the person says yes. On the same network it needs nothing else. From home, 4G or another branch it needs your own coturn (`server/coturn.conf.example`, which refuses private addresses) with `SHARE_TURN_URLS` and `SHARE_TURN_SECRET`, and the new commented block in `server/aiworker.caddy` to let people away from the office reach the page. A Mac needs **Screen & System Audio Recording** switched on for the browser once. Phones cannot share, but an admin can view from one. Setup, turning it off and what was tried: [INSTALL.md](docs/INSTALL.md#let-it-see-my-screen-optional); the limits, including that a taken-over server can serve a fake page, are in [SECURITY.md](SECURITY.md). Tried on the server tests and between two tabs of a Chromium-based browser with a test picture instead of the real picker; not yet on Safari, Firefox, Windows, a real coturn or across networks.
- **Share my screen from the Mac menu bar** (menu bar app Mac 1.10). Build the staff package with `"menuBar": true` inside `"sharing"` and the Mac installers also put the menu bar app in `~/Applications`, with a `staff` file in its data folder that starts it in staff mode: a menu with **Share my screen**, **Start at login** and **Quit**. The button reads the computer's own key from the plugin's store, asks `/share/ticket` and opens the page, as `/ai-worker:share-screen` does. The app must be built first for the webhook's address; one built for another address is left out of the package with a note. A Mac whose app a manager already paired is left as it is. Staff mode does not update itself yet, because `/mini/app/mac` needs a manager's sign-in: a new version comes with the next staff package. Tried with an unsigned build on the demo server; not yet through a real staff installer. What the person sees says admin, not IT: the page is **Share my screen** with **Read out this code**, the command is described as **Share your screen**, and the messages say to ask an admin.

## 0.67.7 - 2026-12-04

### Fixed
- `AI-Worker.pkg` gives the menu bar app to the person signed in at the screen once it is installed, and removes backup copies left by earlier updates, so the app can always update itself. Until now the installer left the app owned by root, which is what made later updates fail on Macs installed from it. Installing the new package once also unsticks a Mac that is already stuck, with no Terminal command.

## 0.67.6 - 2026-12-04

### Fixed
- The Mac menu bar app installed from `AI-Worker.pkg` could update once, then never again: the first update left the old copy, owned by root, at `/Applications/AI Worker.app.update-old`, and every later update tried to move the app into that folder and was refused, so the app stayed on its version and showed the new one as ready. App 1.9 picks another name for its backup when that folder is there. A Mac already stuck needs it removed once, in Terminal: `sudo rm -rf "/Applications/AI Worker.app.update-old"`, then **Check for updates** in the app.
- On the Admin page, **Turn Tunnel on** could be clicked again while the computer had not joined yet, and each click made a new invite (and a new Telegram alert to every admin). The button is off while the request runs; once there is an invite it says **Waiting for the computer…**, or **Connecting…** once the computer took it. After the page was reloaded it offers **New Tunnel code**, since the page no longer has the code to paste.

## 0.67.5 - 2026-12-04

### Changed
- When Tunnel turns itself off, the menu bar app (Mac 1.8, Ubuntu 2.12) says so in one short line, "Turned off by itself at 10:30: lost the connection to the server", instead of a sentence that ran across the screen. What to do next is in the install guide.

### Fixed
- On the Admin page, a Tunnel key left from a computer that was paired again under a new row showed only "still in Tunnel but no longer paired", so an admin could turn off the Tunnel of a computer in use. The line now shows its last connection; when that was in the last 10 minutes it is yellow, says a computer still uses it, and the question before turning it off warns that the computer will be cut off.

## 0.67.4 - 2026-12-04

### Changed
- On the Admin page, **Allow screenshots and forwarding of bot messages** sits right under the line that says the Telegram bot is reading messages, with a short note, instead of a separate hint box.
- The install guide says the switch acts only on messages the bot sends after it changed, and that on Android a protected message left in the chat blocks screenshots of the whole chat: clear the chat's history after allowing them again.

## 0.67.3 - 2026-12-03

### Fixed
- The Windows installer window of 0.67.2 did not open: it failed while colouring its grey text and the questions came in the console instead. The install itself went through. It opens now.

## 0.67.2 - 2026-12-03

### Changed
- The Windows installer for staff computers asks its questions in a window, like the Mac one: **Install AI Worker** has an English / Vietnamese switch, the AI Lead with its sign-in (**Open the Claude app**, **Sign in to Claude**, **Cursor download page**; the window notices the sign-in by itself) and the display name. The console window is minimized meanwhile and comes back for the rest of the install. Where no window can open (Server Core, a remote shell, answers from a file) the questions stay in the console, and `AI_WORKER_NO_WINDOW=1` keeps them there. Closing the window before its last page stops the install.
- The Telegram bot's messages can be screenshot and forwarded again. Until now every answer and alert was sent protected (Telegram's apps refused to forward, save or screenshot it on a phone), which got in the way of people sharing a number with a colleague. An admin who wants them protected unticks **Allow screenshots and forwarding of bot messages** under **Paired devices and keys** on the Admin page (OTP asked, written in the Admin log); the bot follows from its next message. Telegram allows the three together or none of them.

## 0.67.1 - 2026-12-03

### Added
- The **Staff computers** tab of **Installers** on the Admin page offers the staff installers for Mac (`AI-Worker-Plugin.dmg`) and Ubuntu (`AI-Worker-Plugin.deb`) next to the Windows `.msi`, with a step for each system. They hold the send code, so only admins download them, never cached, and each download is written in the Admin log. Copy `dist/AI-Worker-<version>-company-Mac.dmg` and `-Ubuntu.deb` from `packaging/build.sh` to `server/menubar/` under those names; a button shows only when its file is there.

## 0.67.0 - 2026-12-03

### Changed
- Remote access is now called **Tunnel** everywhere people see it: the Admin page, the menu bar app's menu on Mac and Ubuntu, Telegram messages to admins, the installers and the docs. "Remote access" read like a tool to control the computer, which it is not: it is a private link to the team board server only. The Mac installer lists it as **AI Worker Tunnel**.
- The Mac installer for admins and managers (AI-Worker.pkg) shows what it installs and has **Open AI Worker when done**, ticked by default: the app opens as soon as the install ends, closing an older copy that is still running.
- The admin and manager installers have their own names: `packaging/tunnel/build-pkg.sh` writes `dist/AI-Worker.pkg` (was `server/menubar/macos-app/dist/AI-Worker-menu-bar-mac-app.pkg`), the Admin page links to `/install/AI-Worker.pkg` and `/install/ai-worker_<amd64|arm64>.deb`, and Ubuntu downloads are named `ai-worker_<amd64|arm64>.deb`. Copy `AI-Worker.pkg` next to `MENUBAR_MAC_APP`; a server with only the old file name keeps offering it, and the old `/menubar/` links still work.
- The Admin page groups what each paired thing is, so the buttons no longer all read **Revoke**: **Paired devices and keys** is split into computers of admins and managers, TV screens, Telegram chats and AI tools, and AI projects. Tunnel is turned on and off on the computer's own row (**Turn Tunnel on**, **Turn Tunnel off**, with when it last connected); the separate Tunnel section is gone. Devices and chats have **Unpair**, keys for AI tools and projects **Revoke key**, and staff computers in **Computers and their keys** have **Block sending**.
- Unpairing a menu bar computer, deleting or demoting its account, or ending its sessions now turns its Tunnel off too; before, the computer stayed in Tunnel until an admin removed it there.
- The staff plugin and the menu bar app are one **Installers** section with a tab each: **Staff computers** and **Admins and managers**.

### Fixed
- The Mac menu bar panel no longer stays blank when its page cannot load (a network just coming back, the tunnel reconnecting after an install): it opens at once with a spinner and **Connecting…**, tries again every 2 seconds up to 4 times, then says it cannot reach the server.
- On the Admin page, a computer that already had Tunnel and took a new invite no longer shows "received its invite and is connecting" until the invite runs out: the line goes once that computer has connected after the invite was made.

## 0.66.2 - 2026-12-03

### Changed
- The menu bar installer for admins and managers now carries remote access, switched off until an admin adds the computer: **Download for macOS** gives one AI-Worker.pkg (the app and the tunnel service, built by `packaging/tunnel/build-pkg.sh` next to the app's .dmg), and **Download for Ubuntu** one `ai-worker-menubar_<amd64|arm64>.deb` that replaces a separate `ai-worker-tunnel` package and keeps its key. The separate tunnel downloads are offered only on a server without them. Staff installers stay without a tunnel.
- Remote access can be given to any paired menu bar computer, a manager's too, not only to the admin's own; a manager reaches the board through it, the Admin page stays for admins. At most 16 computers instead of 5.

## 0.66.1 - 2026-12-03

### Changed
- On the Admin page, an admin who opens it through Remote access (the tunnel) reads "You are on Remote access, so you count as outside the office. This is expected" under **Computers and their keys**, instead of the warning that OFFICE_NETS and Caddy differ. Remote access still counts as outside the office, as the setup in docs/INSTALL.md intends.

## 0.66.0 - 2026-12-03

### Added
- The Admin page has **Plugin updates**: a **Lowest version**, **Install updates automatically** and **Hide silent computers after (days)**, saved with the OTP typed again and written in the Admin log (`POST /admin/plugin-policy`). Each computer hears of it in the answer to its next send (`pluginPolicy`, only once a policy was saved). A plugin below the lowest version keeps a band above the prompt with only an **Update** button and looks for the new version every 30 minutes; it still sends its numbers, and the board shows its version in red with the reason in the tooltip. With the automatic update on (off by default), a signed version goes into the plugin folder by itself a day after it was released, never while Claude is working, and the app is not closed: a band with a **Reopen** button stays above the prompt until the person reopens Claude. The same band follows an `/update` the person chose to reopen later. Plugins before this version read none of it and need one `/update` by hand.
- The plugin tells the board why a computer is behind (`updateState`: `installed`, waiting for Claude to be reopened; `unverified`, cannot check the signature; `dismissed`, put off with Later); the board, the menu bar window and the text board show it with the old version.
- A computer that sent nothing for 7 days (set on the Admin page, 0 keeps it) leaves the board until it sends again; it is still deleted by itself after 30 days. **Silent computers** on the Admin page lists every computer quiet for more than a day, and **Delete** takes one off the board now with its hours and days (`POST /admin/device-delete`, refused for a computer that sent in the last 12 minutes). If it sends again it comes back as a new computer.

## 0.65.2 - 2026-12-02

### Changed
- `/me` and `/me-pane` answer with the page's name, **My sessions**, instead of the office name set for the board.

### Fixed
- On the Mac installer's first screen, switching English / Vietnamese left the ring of the default button (**Start**) at its old size, beside the button. The button bar is drawn again for each language.

## 0.65.1 - 2026-12-02

### Fixed
- The Windows installer, on a computer without Claude, went on to the commands to paste in the Claude app instead of offering to install Claude: part of `INSTALL-Windows.bat` was written twice in 0.65.0. It now offers the install again.
- On Windows the coding tools step stopped when the `claude` or `codex` command was missing, because an empty value was passed to `install-deps.ps1`. It now leaves the empty value out.
- The location app is again set up wherever the team package carries it, as before 0.65.0.

## 0.65.0 - 2026-12-02

### Added
- Staff get one installer per system: the Mac `.dmg`, the Windows `.msi` and, new, an Ubuntu `.deb` (`dist/AI-Worker-<version>[-company]-Ubuntu.deb`, made by `packaging/build.sh`). The `.deb` puts the installer in `/opt/ai-worker` and adds **Finish AI Worker setup** to the app menu, which runs the setup in a Terminal as the signed-in person, as the `.msi` does on Windows.
- The installers start with **Choose the AI Lead**: Claude Code (recommended), Codex or Cursor. A missing one can be installed from there (Claude and Cursor on a Mac after checking the maker's signature, Codex with OpenAI's installer). With Codex or Cursor as the Lead, the connector adds its hooks and copies the skills to `~/.agents/skills`; without a team board only the skills (`connectors/install.sh --skills-only`, `install.ps1 -SkillsOnly`). The helper list follows the Lead (**Helpers for Lead X**); a Lead other than Claude Code handing work to them comes later.
- The coding tools are the last step of every install, with no question: Node.js, MCP Playwright and MCP Chrome DevTools, added to the Lead (`claude mcp add`, `codex mcp add`, or merged into `~/.cursor/mcp.json`). `"devTools": false` in `company.json` leaves them out. Codex and Cursor found on the computer show on the team board without a question; the last screen says so and how to turn it off.
- The Mac installer has an English / Vietnamese switch on its first screen; the Windows and Ubuntu installers ask for the language first, English by default.

### Changed
- `/office` is now `/me` and `/office-pane` is now `/me-pane`; the page is called **My sessions** ("on this computer"). The old names still work for two more releases and say the new name.
- The installers ask for the **Account** (the email now comes from the Lead's account, nothing to type) and a **Display name** filled in with the full name of the computer's account. The last screen, **Done**, ends with the skills line and has **Open My sessions when closing** instead of opening the page in the middle of the install.
- `INSTALL-DevTools-*` and `INSTALL-Other-Tools-*` are gone from the package: the installers do both. stageshow and video-shotcraft are installed only when `AI_WORKER_WITH_STAGESHOW=y` or `AI_WORKER_WITH_VIDEO=y` is set before running `setup/install-deps.sh`.
- The Admin page offers one installer per system for the menu bar app: **Download for macOS** gives the .dmg and **Download for Windows** the .msi when the server has them. The old .zip installers show only on a server without them; their download paths still work. A system with remote access too keeps its drop-down, the app first.

### Fixed
- The remote access packages (`AI-Worker-tunnel.pkg`, `ai-worker-tunnel_*.deb`, aiw-tunnel 0.3.1) now carry the licenses of the Go libraries built into them (wireguard-go, wintun, golang.org/x), as their MIT and BSD licenses require: `packaging/tunnel/LICENSES.txt`, also listed in `THIRD-PARTY.md`. The program itself is unchanged.

## 0.64.3 - 2026-12-02

### Changed
- The button beside **Check for updates** in the menu bar window's Settings is called **Version history**, like the card it opens and the button on the up-to-date card, not "What's new".

## 0.64.2 - 2026-12-02

### Fixed
- **Update** in the menu bar app's menu opened the board's download page (`/menubar/install-mac.dmg`, an admin-only path) whenever **Install updates automatically** was off, instead of installing in place: the switch was read as "this app cannot update itself". It now only stops the app from installing on its own; Update installs the signed package in place on macOS, Windows and Ubuntu. Mac 1.6, Windows 2.5, Ubuntu 2.10.

## 0.64.1 - 2026-12-01

### Fixed
- A menu bar computer that paired again (after losing its session, or a reinstall) left its old row on the board for up to 30 days: two rows with the same name, and one of the account's 2 places taken. The apps (Mac 1.5, Ubuntu 2.9, Windows 2.4) now send a hash of the computer's hardware ID and the server's address when they ask for a code (`X-Machine`; the ID itself never leaves the computer), and pairing the same computer again replaces its old row; the Admin log says which (`replaces`). Self-paired rows are named with the kind of computer: **Menu bar · name · Mac**. Older apps pair as before.
- Remote access: a tunnel with no handshake with the server for 3 minutes is turned off by the tunnel service (`packaging/tunnel` 0.3.0), since all traffic to the server's address goes into it and a tunnel the server no longer answers (its computer revoked, UDP blocked on that network) cut the computer off from the server, SSH included. The menu says when and why, with one notification; turn it on again by hand. A computer waking from sleep gets the full 3 minutes again.

### Changed
- Admin page, **Remote access**: the list of computers puts the one you are on first and marks each with **this computer**, **already has remote access**, **not seen lately**, the day it was paired and its last IP.

## 0.64.0 - 2026-12-01

### Added
- **Remote access**: an admin opens the Admin page from home or a cafe through a tunnel to the board server's own IP only, built on the official wireguard-go library (`packaging/tunnel`). On a Mac, install **AI-Worker-tunnel.pkg**; on Ubuntu, **ai-worker-tunnel_amd64.deb** or `_arm64` (Admin page, **Menu bar icon** > **Download**). On the Admin page, **Remote access** > **Add computer** (the OTP again) makes a one-time invite for one of your own paired menu bar computers, which joins by itself within a minute; **Enter remote access code** in the icon's menu is the fallback. At most 5 computers, revoked on the Admin page within a minute; every invite, join and revoke goes into the Admin log and to the Telegram chats of admins. The menu bar apps (Mac 1.4, Ubuntu 2.8) get a **Remote access** switch. The private key is made on the computer and never leaves it. Windows is not ready yet.
- On the server, `install.sh` sets up the root service `ai-worker-tunnel-peers` when `wg0` exists (`tunnel-server.sh`): it applies the computers the board lets in to `10.99.0.128`–`.254` only and never touches `wg0.conf`, Caddy or the peers `tunnel-server.sh` added. Once in Caddy, put the whole `10.99.0.0/24` on the `not remote_ip` line of `@outside` (not `@away`) instead of single `10.99.0.x` addresses, then validate and reload (docs/INSTALL.md).

## 0.63.2 - 2026-12-01

### Added
- On every computer with the Codex CLI, whether the plugin's own tools or an ai-workers MCP server delegate to it, the plugin runs Codex's own `codex update` at most once a day at the start of a session (macOS, Windows and Linux), so ChatGPT's default model stays the newest without anyone typing a command. `ask_chatgpt` waits for an update under way; a failed one is tried again the next day. `AI_WORKER_CODEX_UPDATE=0` turns it off.

### Fixed
- `ask_gemini` on a staff computer failed once the Antigravity CLI dropped Gemini 3.8 Flash. The plugin no longer names a model: it reads `agy models` (kept 6 hours), takes the newest family and the tier of the level, medium by default, and reads the list again when agy no longer knows the model.

## 0.63.1 - 2026-12-01

### Changed
- The switch in the menu bar window's Settings is called **Install updates automatically**, not "Update by itself", the same words as the box on the new-version card, in English and Vietnamese alike.

## 0.63.0 - 2026-12-01

### Changed
- In the menu bar window's Settings, **Check for updates** shows that it works: a spinner while the app asks, then "You have the newest version" or "A new version is ready" for 2 seconds, and the time under the version lights up; with no answer in 15 seconds it says so. **What's new** no longer opens the changelog on GitHub: a **Version history** card in the window lists the last three app versions, the newest open and the installed one marked, in the page's language, from `server/menubar/app-news.json` (add an entry there when the apps change). A check that finds nothing shows a **You're up to date!** card with OK and Version history; one that finds a new version, or **Download**, shows **A new version of AI Worker is ready** with that version's notes, a box to update by itself from now on, and **Skip this version**, **Remind me later** and **Install update**, which turns the card into a progress bar until the app opens again.

## 0.62.1 - 2026-12-01

### Fixed
- `packaging/sign-app-updates.sh` builds the Ubuntu app package with Python instead of `tar --uid`, an option only macOS's tar has: on Linux the script stopped before writing the manifest, so the release test of 0.62.0 found no signed Ubuntu update. The package is the same on macOS and Linux.

## 0.62.0 - 2026-12-01

### Added
- The Mac menu bar app updates itself, quietly: when the board has a newer signed package, the app downloads it with a one-time ticket (`POST /mini/app/ticket`, then `/mini/app/mac/package` with `X-Ticket`), checks a manifest signed with a key that stays on the Mac that built the app (`build.sh` makes it), the size, the sha256, that it is the same app and newer, then swaps itself and opens again; if the new one does not start within 30 seconds the old one comes back. The menu and the Settings tab show "Downloading version … 40%" and "Installing…", with one notification when it starts and one when it is done or failed. A server taken over cannot push other code, since it never holds the key. Mac app 1.3; apps before it update by hand once.
- The Windows and Ubuntu menu bar apps update themselves the same way, signed with the release key: after `fetch-msi.sh`, `packaging/sign-app-updates.sh` signs a manifest for `AI-Worker.msi` and for `AI-Worker-linux-app.tar` (the Ubuntu app's code files) and writes `server/menubar/update-signers`. Windows downloads the .msi as GitHub built it, checks it with the key GitHub put in from the `APP_UPDATE_SIGNERS` repository variable (a fork without it only says a new version is ready), then runs `msiexec /qn` with this server's address and opens again; Windows keeps the old version if the install fails. Ubuntu checks the package, then a helper installed by the .deb checks it again as root through Ubuntu's password box, replaces only the three code files and keeps the team's `config.json`. Windows app 2.3, Ubuntu 2.7 (the .deb now needs `openssh-client` and `pkexec`).
- Settings has an **Update by itself** switch, shown only in an app that can update itself.

### Changed
- `server/install.sh` shows its progress: each of its 7 steps prints a line such as `[3/7] Restarting the webhook service…`, the slow parts (restarting the services, waiting for the webhook to answer, updating the Go receiver) show a turning mark with the seconds on a terminal, or a dot every 3 seconds through `ssh` without `-t` or in a log, then `✔ done (4 s)`; the output of those commands follows. The last line says `✔ Done: all 7 steps finished in 23 s.`, and a step that stops the installer says which step it was. What the installer does is unchanged.

## 0.61.0 - 2026-11-30

### Added
- The menu bar apps' window has a **Version** row in Settings, like a Mac app's About page: the app's version, "Up to date · checked 21:30" or "Version … is ready" with **Download**, a **Check for updates** button that asks the server at once, and **What's new**, which opens the changelog. The row shows only in the menu bar apps (Mac 1.2, Windows 2.2, Ubuntu 2.6), never in the browser extension or Telegram. Nothing installs by itself: Download opens the board's download in the browser, as the menu line does.

## 0.60.0 - 2026-11-30

### Fixed
- In the small window (menu bar apps, browser extension, Telegram), a person's name was cut to one or two letters once the wait reason and the plugin version were shown beside it, and "v0.59.1" next to "Permission" read as the version the permission was for. The reason now sits on a small line under the name; the plugin version shows only when it is older than the newest in the team, as "Old plugin" on the right under the minutes or the cost (a tap shows its number, such as v0.58.1), and the Waiting tab drops its bar, since the minutes already say how long. A long name now shows in full in the 360-point menu bar panel.

### Added
- The menu bar apps say when the board has a newer version of them: on macOS, Windows and Ubuntu the icon's menu shows **Update to version …** at the top, with one notification per new version, and a click opens the board's download in the browser (admins only, as before). Nothing installs by itself, so the server can never push code to a computer. Each app's version is in `server/menubar/app-versions.json` (Mac 1.1, Windows 2.1, Ubuntu 2.5); `/mini/state` now answers `apps` with the version and download path the server hands out for each system, the Mac one read from the app inside `MENUBAR_MAC_APP`. Apps installed before this need one update by hand.

## 0.59.1 - 2026-11-30

### Changed
- `SUPPORT.md` has a **Paid help** section, linked from the README: setting up the team board, keeping it running, coaching a team to turn its SOPs into skills, and ordering a feature, which then goes into the public version. There is no paid edition; the free version has every feature.
- `browser-testing-with-devtools` asks again before Claude opens a link it found in a page, or causes a side effect through JavaScript, as the upstream skill does. The copy here, which came through a skill collection, allowed both within the test scope. It keeps its own stricter rules: pin the DevTools MCP release, never expose the debugging endpoint, treat project source as untrusted.

### Fixed
- `packaging/windows-msi/fetch-msi.sh` takes the `.msi` from the run of the version's tag (`v<version>`) by default, and refuses one that holds another version. It took the newest successful run of `main`, which was an older release whenever `main`'s own run failed.
- The server test `BusyServer.test_not_busy_answers_as_usual` no longer fails now and then on a busy machine: it waits up to 2 seconds for the request count to fall instead of reading it the moment the answer arrives.

## 0.59.0 - 2026-11-30

### Added
- `packaging/check-skill-updates.py` and `packaging/skill-sources.json`, for whoever maintains a copy of AI Worker: the upstream repository and commit of each of the 14 skills taken from other projects, a check of which changed upstream since, the change file by file, and a three-way merge that keeps the changes made here. It reads GitHub through `gh`, brings nothing in by itself and commits nothing.

### Changed
- `domain-modeling` taken up to mattpocock/skills `9d775f4`: what to do with an ADR when a decision changes (write a new one that names the old way, delete the old), and bolding other glossary terms inside a definition.
- `ui-ux-pro-max` taken up to nextlevelbuilder/ui-ux-pro-max-skill `8dcc92c`: design tokens as W3C JSON or CSS (`--tokens`), a `preview.html` of a design system (`--preview`, which loads its fonts from Google Fonts when opened), right-to-left languages, more rules for form errors and maps, a PySide6 stack. Its description here is kept. Upstream's own tests are not copied.
- The descriptions of `wtf` and `ce-noslop` no longer send Claude to `ce-explain` and `ce-promote`, two skills AI Worker does not ship: `wtf` now points to `diagnosing-bugs`, `codebase-design` and `ce-noslop`, `ce-noslop` to `wtf`, and both have a Vietnamese part like the other skills.

### Fixed
- The Admin page's log shows a readable name for 13 kinds of line that showed their code (`location-auto-join`, `telegram-new-place`, `menubar-self-pair`, `telegram-alert` and others), in English and Vietnamese.
- `connectors/install.sh --uninstall` now deletes the connector's own key (`device-key`) on macOS and Linux; it was left behind in `~/.local/share/ai-worker/connector/`, together with the folder. Windows already removed the whole folder.
- On the Operations page the plugin version now sits beside the person's name. At the end of the status line a narrow panel cut it to "v…".
- The plugin version now also shows on each person's box in the diagram, at the right of the name.
- A computer reinstalled or no longer used no longer shows its old version beside the person. The Operations page, the menu bar window and Telegram now take, like the Plugin column of /board, one version per computer, merged by hardware mark, from the computers that sent in the last day; an install left behind kept showing, for example, 0.31.13 for someone on 0.58.1.

## 0.58.1 - 2026-11-30

### Fixed
- The Windows installer of 0.58.0 stopped before the helper assistants: one line of `packaging/helpers.ps1` said "your team's ChatGPT account" inside single quotes, which PowerShell reads as the end of the text. It now doubles the quote as PowerShell wants. Only the install packages and the public repo had it: the signed package that `/update` brings does not hold that file.

## 0.58.0 - 2026-11-30

### Added
- A Mac installer with a window. A package built on a Mac now has `Install AI Worker.app` next to `INSTALL-Mac.command`, and the same app alone as `dist/AI-Worker-<version>[-company]-Mac.dmg`. It runs the same steps as the Terminal installer: the Claude account, the person's name in a company package, the helper assistants as tick boxes, the install with a progress bar and a details log, and, where the package has `"locate": true`, a screen that installs the location app, opens Location Services and lets macOS ask once. It is signed ad-hoc like the menu bar app, so the first open needs **Open Anyway** once; with an Apple Developer ID set `SIGN_IDENTITY`. A package built on Linux keeps only `INSTALL-Mac.command`.
- A Telegram message when a network belongs to no location. When two people or more send from a network that no location holds (a new branch, a partner's office), each Telegram chat linked to an admin account gets one message: how many people, and the office one of them just came from if the board knows it; never who or the IP, since it passes through Telegram. Each network is told once, never at night, and each message is in the audit log. `NEW_PLACE_ALERTS=0` on the server turns it off.
- A new office can be placed by itself from where its Macs are. With `"locate": true` in the company package, the Mac installer adds a small app named AI Worker (built once by `packaging/locate-mac/build-locate.sh`, kept as built since macOS ties the permission to its signature), opens Location Services and lets macOS ask once. With `PLACE_HINT=1` on the server, Macs then send only which of the 34 provinces they are in, never the coordinates; two people or more at one new network in one province make a location named after it, marked "found by itself", which goes away with its network. One Mac's province is offered on the Admin page and in the Telegram message. It needs Wi-Fi on: a Mac on a cable with Wi-Fi off cannot tell where it is. Off by default; it is personal data about where staff are, and the employee notice has the line to add.
- The plugin version of each person where a manager looks. The Operations page shows it in each person's line (`v0.57.2`) and in their card, and the menu bar window and the Telegram window after the name in Waiting, Working and Cost today. A person with several computers shows the oldest version, the one that needs `/update`; a version older than the newest in the team is yellow, as in the Plugin column of the text board. It comes from the server, so the menu bar apps need no new build.

### Changed
- One icon for every AI Worker app: the G in its black ring, grown to fill the white tile. The menu bar app, the Ubuntu package, the Windows notifications and installers, the Mac installer and the location app all use `server/menubar/icons/app-icon.png`; the menu bar app and the Windows .msi files show it once built again.
- One name for the shared page: the team board. The docs, the installers, the plugin's messages, the Admin page, the browser extension and the Telegram bot no longer say "company dashboard", in English or in Vietnamese; the installers, the office page and the server's service are named just AI Worker, not "AI Worker Office"; nothing a script or a saved setting reads has changed.

## 0.57.0 - 2026-11-30

### Changed
- The router mark is turned on from the server: `ROUTER_MARK=1` in `ai-worker.env`, then `install.sh` again. Every answer to a send now says whether the server wants it (`routerMark`, also from the Go receiver), and the plugin follows from its next send, so turning it on or off needs no new package. `"routerMark": true` in the company package still works for a server that says nothing; once a server has said, its word wins.

## 0.56.0 - 2026-11-30

### Added
- A new public IP of a known office joins it by itself. When two people or more of an office move to the same new public IP within 15 minutes, as computers do in an office whose two Internet lines take turns or whose line changed its IP, the IP joins that office. The Admin page marks it "joined by itself", with **Confirm** (keep it as named by hand) and **Remove network** (it never joins by itself again); unused for 30 days it is forgotten, and each join is in the audit log. One person moving only suggests the office beside the unnamed group, already chosen. Pairing a menu bar computer still trusts only IPs named by hand or declared by IT. Private and tunnel addresses (such as Tunnel's) never join. `AUTO_LOCATIONS=0` in the server settings turns it off. Nothing new is collected from computers: the server uses the public IP it already sees.
- An office's router can bring its new IP too, where the company turns it on: with `"routerMark": true` in the company package's `sharing`, each computer sends 6 hex of a salted hash of its router's MAC (read with `route`/`arp` on macOS and Windows, `ip neigh` on Linux; MACs a computer makes up, multicast and those shared by VRRP, HSRP, GLBP and virtual machines are never sent). The server learns a router for an office once two people or more sent it from that office's named IPs on two days, and drops a router seen at two offices. People behind a learned router then bring a new IP within a day, even when nobody moved with it. Off by default; the employee notice has the line to add. `AUTO_LOCATION_PEOPLE` sets how many people a new IP needs (default 2).

### Fixed
- Pairing a menu bar computer in an office with two Internet lines no longer fails now and then with "The code is wrong or has expired". The code is asked on one line and the pairing may come on the other, and the server took only the same IP. It now also takes another IP of the same place named on the Admin page, so naming both addresses as one place is enough; and when the IP still differs, it says the network changed and to try again, not that the code is wrong. An IP of another place, or of no place, is still refused.

## 0.55.0 - 2026-11-29

### Added
- The board, the menu bar window, the window inside Telegram and the text board now say why a person is waiting: **Permission** (Claude asks to run something), **Question** (Claude asked and waits for an answer) or **Sign in again** (Claude's account or the cloud provider's login ran out), the last in red since no answer clears it. The plugin sends a count per reason beside the waiting count; a server older than this ignores it, and a plugin older than this shows "waiting" as before. The menu bar notification names the reason in its title. The idea is from stablyai/orca (MIT); no code copied.
- `server/tunnel-server.sh --add <name> <IP>` brings one more device into the tunnel to `/admin`, which ran for one phone only. A phone gets its keys and a QR code; with `--key` at the end, a computer whose WireGuard app made its own key pastes its public key, which is checked to be 44 characters ending in one `=`, and gets the lines to add as text. The device takes the lowest free `10.99.0.N`, skipping addresses given by hand; its `[Peer]` block goes into `wg0.conf` with its name and into the running `wg0` with no restart. The script names the address to add to Caddy's `@outside` line and does not change Caddy itself. Tried by `tests/linux/test-tunnel-server.sh` on Ubuntu 24.04, not yet on a production server.

## 0.54.0 - 2026-11-29

### Added
- The warning that your Claude account is at 80% or 95% of a limit now ends with where you are heading: "At this pace it runs out in about 30 min, 2 h 30 min before the reset", or that it lasts until the reset. The pace is the average since the window opened, for the 5-hour and 7-day limits; nothing is said in the first minutes of a window or for the spending limit. The idea is from the forecast in tddworks/ClaudeBar (Apache-2.0); no code copied.

### Fixed
- A company server that takes a request and never answers no longer holds the plugin. Every request to the board now gives up after 15 seconds and counts as no answer, as a server that is down does: the sends back off and pick up again, and `/update`, `/board` and Claude's board tool say they could not reach it. Before, one hung request stopped that session's sends to the board until Claude Code was reopened. The check for Gemma on this computer at the start of a session gives up after 5 seconds. Claude's own work was never held: these requests run beside it.

## 0.53.2 - 2026-11-29

### Changed
- The morning message with the day's fingerprint on Telegram no longer has the "Copy the fingerprint" button under it: tap the fingerprint in the message and Telegram copies it. For that, this one message is sent unprotected, so it can also be forwarded and copied as a whole; it carries a fingerprint and a count of rows, no name and no money. Every other message of the bot stays protected.

## 0.53.1 - 2026-11-29

### Changed
- `write-paper` can now ask two more reviewers in its review loop. When the helper assistants are installed and you say yes, ChatGPT also reviews soundness and Gemini, with a web search, reviews how the paper stands against earlier work; the manuscript then goes to OpenAI or Google, so it never does for data your employer or a partner has not released, or for a result not yet filed as a patent.

## 0.53.0 - 2026-11-29

### Added
- Two new skills for people who publish research, after the staged flow of google-research/paper-orchestra (Apache-2.0; no code or prompt copied). `write-paper` writes a journal article or a conference paper from your own notes and results: an outline you approve first, references that were each found in a bibliographic source, every number traced to the results record, and a review loop that keeps a revision only when its score does not fall. Unlike the original it states limitations and lists a reviewer's requests for new experiments as open items for you. `write-patent` drafts a patent or utility model application for you and your patent representative: it warns about disclosure before filing, opens every prior art document it lists, charts what is new, writes claims and description from your disclosure only, and stops when one document already shows every essential feature. Neither submits or files anything.
- A new skill, `session-retro`, looks back over Claude Code sessions in a repository, this one by default or the span you name, for what in the repository itself keeps costing Claude effort or leading it into mistakes: a stale path in `CLAUDE.md`, a command that does not exist, a file it searches for every time. It checks each cause against the current files, proposes at most five fixes, the cheapest first (remove a line before adding one), and changes nothing until you approve. It reads sessions only on this machine, never sends them to another AI service, and never copies their text. It starts when you ask in your own words, such as "why does Claude keep tripping up in this repo", or when you type `/ai-worker:session-retro`; it reads sessions other than the current one only when you asked for the retro yourself. It is a short version, written for this project, of `ce-retro` in EveryInc/compound-engineering-plugin (MIT); it works only in Claude Code, so it is not sent to the other tools.
- Two skills from EveryInc/compound-engineering-plugin (MIT), kept as their authors wrote them except that `wtf` may also start by itself. `wtf`, for everyone, explains the last answer, a file, a link or a passage in plain words; it starts when you say you did not understand, or when you type `/ai-worker:wtf`. `ce-noslop` rewrites, checks or drafts English prose so it reads plainly on the first read and has no AI writing tells, without dropping a fact; on Vietnamese or another language only its general tests apply. Both go to Codex, Cursor and Gemini CLI with the other portable skills.
- A new skill, `keep-lesson`, keeps the lesson of a problem that was solved and checked, so the next change in the repository does not learn it again. It writes nothing when the current code already tells the lesson. Otherwise it picks the cheapest form that stops the repeat: a test it has seen pass and fail, a line in an existing `CODING_STANDARDS.md`, or a short note in `docs/lessons/`. Before a change, it reads the notes for the same area. It never changes product code, never commits, and keeps passwords, addresses and names out of the notes. It is a short version, written for this project, of `ce-compound` in EveryInc/compound-engineering-plugin (MIT), and goes to the other tools with the portable skills.

### Fixed
- A `git commit` whose folder was written as a shell variable set earlier in the same command line (`d=/tmp/repo && cd "$d" && git commit`, `export REPO=… ; git -C "$REPO" commit`, or `$HOME/…`) was looked for in a folder named `$d`, which does not exist, so both checks on a commit were silently skipped: the read of the added lines for a key, token or password before the commit, and the `commitTrail` reminder after it. The variable is now followed to the folder it names. A value only the shell can know, such as `d=$(mktemp -d)`, is still not followed.

## 0.52.4 - 2026-11-29

### Added
- A new skill, `commit-trail`, writes or checks a git commit message a reader can trust later: the kind of change, a fix's proven cause with its file and line, and for a fix, feature, speed or security change the command that was run and what it showed. It never invents a result: what was not run is written as not run, with the reason. These are the rules the plugin's own check uses after a commit (`"commitTrail": true` in `config.js`), now usable beforehand and where that check is off, and it goes to Codex, Cursor and Gemini CLI with the other portable skills. The rules follow `commit-trail` in kennetvn/nextcore-skills (MIT).

## 0.52.3 - 2026-11-28

### Fixed
- `server/tunnel-server.sh` could say the server's IP was not on the machine, or miss that `10.99.0.0/24` was taken, on a server with many network cards (Docker, Tailscale): under `pipefail`, `grep -q` stopping early made `ip addr | grep -q` fail. It also could skip opening 51820/udp in ufw for the same reason. It now reads the addresses and ufw's state once, checks `wg0.conf` first, and does not wait for Enter when nobody is at a terminal. Measured in Ubuntu 24.04 with 250 addresses: the old check failed 9 times in 20, the new one never.

### Added
- `tests/linux/test-tunnel-server.sh`, run by the `ubuntu` job: the script's refusals, a real run (`wg0` up on 51820 with one peer, settings for root only, the QR code, no temporary key left) and a second run refused.

## 0.52.2 - 2026-11-28

### Fixed
- `webhook.py --revoke-device` from the command line now stops the computer's key while the webhook runs, within 5 seconds. It runs as a program of its own, and the running webhook kept the keys it had read until it was restarted, so a revoked computer could go on sending. The webhook now asks the database every 5 seconds whether the revoked computers changed, and reads the keys again when they did.

### Changed
- The docs were checked against the code and brought back in line: the board is a diagram (Default, 2.5D, 3D) and a Map (2D, 2.5D, 3D globe), no longer a "3D office"; what changing `INGEST_KEY` stops, which settings files to back up, how long the copy of `accounts.db` before an upgrade is kept (7 days), the limit on probing (60 requests a minute), the CI jobs, `skip_log` on a Caddy older than 2.8, and the paths, tests and Admin page sections that were missing. `install.sh` no longer tells every server to open the webhook's port: behind Caddy or nginx there is none to open.

## 0.52.1 - 2026-11-28

### Added
- `server/tunnel-server.sh` and a new part of `docs/INSTALL.md`, "The Admin page from a phone away from the office": one admin's phone reaches the board and `/admin` from 4G or home through a tunnel to the server, which Caddy lets in like an office, instead of opening the login (a name and a 6-digit code) to the Internet. The script takes the server's public IP, stops with nothing changed behind NAT or when the tunnel is already set up, and shows the phone's key once as a QR code. Tried in an earlier form on one production server from an Android phone on 5G; this form only checked for its syntax.

### Changed
- `ARCHITECTURE`, `PERMISSIONS`, `TEST-PLAN` and `OPERATIONS` now say what 0.52.0 changed for the window inside Telegram: **Any network** per chat, the capped log of refusals, and what to do when the window says it opens from the office only.

## 0.52.0 - 2026-11-28

### Added
- The board's window inside Telegram can be opened from outside the offices, chat by chat. `docs/INSTALL.md` has a new part, "Opening the window from outside your offices": what it exposes, the two Caddy blocks that let only the window's own paths in from anywhere (also in `server/aiworker.caddy` as a commented sample), and how to check and close it again. On `/admin`, a chat allowed the window gets **Any network** and **Office only** (`POST /admin/tv-app` with `away`, OTP again, a line in the Admin log); taking the window away puts the chat back to the office.

### Changed
- **On a server whose Caddy marks requests from outside (`@away`, `X-AiWorker-Away`) or that sets `OFFICE_NETS`:** a chat allowed the window now opens it from the offices only, until an admin clicks **Any network** on its row; from outside the window says so. A server with neither sees no change. If you already let `/tg/` in from outside, click **Any network** for the chats that need it after updating.
- A refused `/tg/session` goes into the Admin log once per address in 10 minutes, and at most 30 times in 10 minutes for all addresses together; past that one row with the reason `many` says more were refused. With `/tg/` open to the Internet, a scan from many addresses no longer fills the log.
- "Gemma on a server" in `docs/INSTALL.md` now holds what setting one up for real taught: `skip_log` in place of `log_skip` on a Caddy older than 2.8, keeping the model in memory with `OLLAMA_KEEP_ALIVE` (loading it again took about 50 seconds), a test from a computer with its own key, the speeds measured on a machine with no graphics card, and how to turn Gemma on a server off and remove it.

### Fixed
- `server/gemma.caddy` names its matchers `@gemma_away` and `@gemma_other`: imported inside a dashboard block that already had an `@away` of its own, Caddy refused the whole configuration with "matcher is defined more than once".
- **Check** in the Admin page's section "Gemma server" finds a model typed without its tag: `ollama create gemma4-26b-server` lists it as `gemma4-26b-server:latest`, and the check said the server did not have it, though Gemma answered.
- **Check** tells apart the dashboard's own address: a server often cannot reach its own public address from inside, so it said "did not answer: timed out" for a Gemma that worked. It now says so plainly and gives a `curl` to run from another computer, which must print 401.

## 0.51.0 - 2026-11-28

### Changed
- Gemma answers without thinking first: the plugin sends `think: false`, so Gemma 4 no longer writes an outline in English before each answer. Measured on a Mac with `gemma4:26b`, a three-line summary went from 6.7 to 0.6 seconds (611 tokens written before, 59 now).
- Gemma on a computer is now always `gemma4:26b`, and the installers put it only on a computer that can run it (32 GB RAM or more, Apple silicon or a dedicated graphics card, 25 GB free). The smaller sizes `e4b` and `e2b` are no longer installed, and one left from an earlier install is no longer used: the installer says so and gives the command to remove it, and removes nothing itself. A computer below that line has no Gemma of its own.

### Added
- Gemma on a server, for computers too weak to run it: give the computers an address (`gemmaServer` in the company package or in `config.js`) and they ask the Gemma there (`gemma4:31b`, or the model named beside the address), over HTTPS only. The text goes straight to Ollama behind Caddy (`server/gemma.caddy`) and never through the dashboard, which is only asked, with the head of the request at the new `GET /gemma/auth`, whether the computer's own key is good; a computer revoked on `/admin` loses Gemma at once. Because the text then leaves the computer, the plugin names the server in the tool, the rules and `/ai-worker:help`, asks the person before each send, and refuses text holding a key or a password. Work meant for the computer's own Gemma never moves to the server by itself: with Ollama off the person is told to open it. A computer that runs Gemma itself and is given the server too has both: Claude keeps sensitive data, short tasks and anything it is unsure of on the computer and may send long text with no sensitive data to the server; when the server cannot be reached, answers with an error or is cut off, Gemma on the computer answers instead, says so, and the server is left alone for five minutes. `gemmaMode` in `config.js` (`here` or `server`) takes the choice away. How many people one server carries has not been measured. An admin sets the Gemma server on the Admin page, section "Gemma server" (`POST /admin/gemma-server`, with the OTP again and a line in the Admin log), after a **Check** that asks the address with no key and Ollama on the server for its models; each computer with a key of its own hears of it in the answer to its sends (`gemmaServer`, `null` when it is turned off) and uses it from its next session, so no package has to be built again. An address written on the computer itself still wins, and a key of `gemma-server.json` is never sent to an address the dashboard announced. `server/gemma.caddy` now puts Gemma at the path `/gemma` of the dashboard's own address, loaded with `import gemma.caddy` inside its block: no DNS name, certificate or port to add. See "Gemma on a server" in `docs/INSTALL.md`.
- The meter for AI projects now measures apps built with LangChain or LangGraph, in Python and in JavaScript: one more file next to the meter (`ai_meter_langchain.py`, `ai-meter-langchain.cjs`) gives a callback that counts every model call of a user turn, with cache reads and writes taken out of the input so no token is counted twice, failed calls and the first streamed piece marked. It reads token counts and the model's name only, never a prompt, an answer or an error's text. Tried with the real libraries and a scripted model; not yet with a real provider's key (docs/AI-PROJECTS.md, "LangChain and LangGraph").

### Fixed
- The Activity tab showed a message that came from another session as a line of "You". Such a message makes no line now, and lines already written are left out when the page draws them.

## 0.50.38 - 2026-11-28

### Added
- The morning message with the day's fingerprint on Telegram carries a button, "Copy the fingerprint", that puts the fingerprint alone on the clipboard: the bot's messages cannot be copied, so it could only be compared by eye. The message itself stays protected. If Telegram refuses the buttons under a message, the bot sends the words again without them.

### Changed
- The Vietnamese Admin page names a fingerprint with the word for "check code" in place of a word-for-word "fingerprint", in the column of the sealed days and of the delegation records and in the log check line, as the Telegram message already says "code".

## 0.50.37 - 2026-11-28

### Fixed
- The Activity tab still lost a session's lines when the app reopened, for any session that has a title: the title arrives on a start event of its own, and that event wrote the starting session's empty memory over the session's file before the kept lines were read. The kept lines are now taken back inside the one function that writes the file, so no caller can write first. The copies of pasted images of those lines stay with them.

## 0.50.36 - 2026-11-28

### Fixed
- The Activity tab still lost the lines of a session when a message was sent while that session was starting again (the session `/update` was typed in, most often): the message was written to the session's file before the kept lines were taken back. Every write of that file now waits for them.
- In what Claude said, a link inside bold text still showed its brackets and address.

## 0.50.35 - 2026-11-28

### Added
- The Activity tab of the page on the computer shows the images pasted into a message as small pictures; a click shows one larger. To do so the plugin keeps a copy of each pasted image on this computer, in `shots/` of the page's folder, since the Claude app gives a plugin an image only while the message is being sent. A copy is removed when its line leaves the last 80 of its session, or after a week; images over 6 MB are not copied and keep their label. Nothing of it is sent to the server.

### Changed
- On the Activity tab each session's lines sit in a box that scrolls by itself: the mouse wheel over one session moves that session only, where it used to move the whole page. A box keeps its place when the page refreshes.

### Fixed
- The Activity tab showed the message the Claude app sends by itself when it reopens ("The app was quit while you were working…") as the words of "You". It makes no line now, and lines already written are left out when the page draws them.
- In what Claude said, a link written as `[words](address)` showed its brackets and address; it now shows the words only.

## 0.50.34 - 2026-11-28

### Changed
- The Activity tab of the page on the computer reads more easily: the lines of each session sit under one heading with the session's name, in place of the name under every line; what Claude said shows its paragraphs, lists, bold and code, cut to three lines with "Show the whole message"; and on "All" the tool calls between two messages share one dim line.

### Fixed
- The Activity tab of the page on the computer showed the blocks the Claude app puts into a message (`<system-reminder>` with the list of linked sessions, results of background work, messages from assistants) as the words of "You", and they pushed out what the person had typed. A line now holds only the person's own words; a message that came whole from the app makes no line. Lines written by an earlier version are cleaned when the page draws them.
- The Activity tab lost a session's lines each time the app was reopened, so after every `/update`: the lines live in the session's memory, and a session that started again wrote its empty memory over its own file. It now takes back the lines that file still holds (the last 80 of a session, kept for a week after the session was last open, on this computer only).
- The same tab had lost its layout: the time and the speaker ran together ("01:14Claude") and long text was never cut to three lines, because the page drew rows under a class name the style sheet did not know.
- A message with pasted images now says so on its line ("1 image pasted into this message"); the hook had counted them all along but the page never drew the count. Files a message names by path are listed by name.
- A tool with no line of its own is named with the server it belongs to ("basic-memory: edit note" in place of a bare "edit_note"), under the label "Tool" in place of "Other".

## 0.50.33 - 2026-11-28

### Changed
- The architecture page draws the Go receiver's flow as two diagrams, sending the numbers and reading the live numbers, in place of one with five columns that GitHub showed too small to read.
- The installer of the Go receiver was tried against a real firewalld and a real Caddy on Ubuntu 24.04: the firewall check in its three states, Caddy holding port 443 on every address and freed by the lines the installer prints, and the dashboard's sub-domain guessed from Caddy's own file.
- Three small things the documents and comments had wrong or unclear: the help of `tests/load/load_test.py --quick` said about 30 seconds where it takes about 15; the receiver's page gave two speeds for Python's writes without saying they came from two measurements; a comment in the tests' workflow counted two Windows jobs where there are three.

## 0.50.32 - 2026-11-28

### Added
- `sudo sh install-receiver.sh` with nothing after it now sets up the Go receiver by questions: it asks the board's address, where to listen, the receiver's address and the certificate, each with an answer guessed from the machine (the Caddy site of the board, a second address or port 8443, `ingest.<your domain>`, the usual certificate folders), so Enter is enough when the guess is right. It shows the whole once and waits before doing anything; `n` stops with nothing changed. The questions are numbered and say what each address is for, the two addresses may be typed as a bare sub-domain such as `aiworker.example.com` (`https://` is added, on the command line too), and the flags stay for a run with nobody to answer.

### Changed
- The tests on GitHub now run every test module of the server, found by name, in place of a list of nine: the ten that ran only on a developer's computer (the daily seal, the order of hours, the receiver's batches and choices among them) run on every push to a public repository, and a new module needs no list. Node 22 is set up for the test that sends as the plugin does.
- The install guide gains step 7 of the first deployment, "Add the Go receiver": what to prepare, the one command, the right result and what comes after. The README points to it from a new row in "Where it runs", and lists the receiver's page among the documents.
- The documents were checked a second way, feature by feature: the architecture page gains a flow "Sending through the Go receiver" with its diagram, the receiver in the diagram of the parts, and rows for computer keys, sending from any network and the commit-message check (F30 to F32); the security policy gains a section on computer keys and sending from outside the office, and one on the Go receiver.

## 0.50.31 - 2026-11-27

### Added
- The daily cost totals are sealed into the audit chain: once a day is no longer counted again (after a week), the server writes one `daily-seal` line with the day, its number of rows, its dollars and a fingerprint of every row. The log check on the Admin page counts each sealed day again and says which day was changed by hand. `--forget-usage` seals the days it changes again, without saying who.
- The fingerprint leaves the server each day: a Telegram chat linked to an admin account gets one short message each morning with the day, the number of cost rows and the fingerprint (no name, no money), and the Admin page lists the fingerprints of the last 14 sealed days to note down.

### Changed
- The Go receiver built for Linux `amd64` and `arm64`, with its `SHA256SUMS`, is now attached to each release on GitHub, so an organisation without Go takes it from there and puts it in `server/receiver-bin/` (docs/RECEIVER.md, section 5, "The installer").
- The operations guide, the test plan, the architecture table and the server's README now name the receiver's installer: what to run when the receiver does not answer, and what its test covers.
- The documents were read again against the code, and what had gone stale is corrected in both languages: each computer sends with a key of its own and a leaked package is answered with `SHARED_KEY_MODE` (no longer "everyone shares one key"); the webhook listens only inside the server, so the board is opened through the proxy and not on `http://<server-IP>:8788`; a computer set to **Any network** sends and updates from outside the office; what the tests on GitHub run (the `.msi` job, the receiver, the server test modules it names) and the tests added since 0.50.27; the board's pace, the plugin's pace and the busy answer in the benchmark page, which also says the part that takes sends now has an optional Go version; `manage-otp.sh` is run from the `server/` folder; removing the server also names the Telegram bot's service, the receiver and the OTP key; the meter's files for C#, Go, Java, Rust and C or C++; the Windows plugin installer among the parts; and where functions moved inside `server/board/`.

### Fixed
- `install-receiver.sh --take-over` now takes over a receiver set up by hand whose settings file already has the installer's name, `/etc/ai-worker-receiver.env`: it keeps that file, adds what it lacks, and says to give `--live-url` and `--board` when the receiver's or the board's address is not known yet. Before, it stopped with a wrong message that the address had a path.
- `install-receiver.sh` no longer says that no computer sends to the receiver when `RECEIVER_INGEST_URLS` is already set, and the address it suggests for `RECEIVER_INGEST_URLS` now carries the port when the receiver does not listen on 443.

## 0.50.30 - 2026-11-27

### Added
- `server/install-receiver.sh` sets up the optional Go receiver in one command, in place of building it and writing its systemd service by hand (docs/RECEIVER.md, section 5, "The installer"). The server needs no Go: `sh packaging/build-receiver.sh` builds it for Linux `amd64` and `arm64` into `server/receiver-bin/` with their `SHA256SUMS`, copied with `server/`. The installer checks the second IP, that nothing else (such as Caddy without `default_bind`) holds port 443, the DNS name, the certificate and the firewall, and prints what to add instead of changing them; keeps its settings in `/etc/ai-worker-receiver.env`; writes the service as `ai-worker` with `CAP_NET_BIND_SERVICE`, `MemoryMax` above `RECEIVER_MEMORY_MB` and `OOMScoreAdjust=500`; sets `RECEIVER=1` and the live feed's two addresses only where they are empty; and never moves a computer to the receiver. `--check`, `--rollback` (to the program before), `--remove` and `--take-over` (of a service written by hand) are there too. Once it is set up, every run of `install.sh` updates the receiver as well.

### Changed
- The documents now say which setup fits which size, for organisations that download AI Worker: about 300 computers as installed, a few hundred to a few thousand with `MAX_DEVICES` (and past about 5,000 `WEBHOOK_MEMORY_MB`) raised, tens of thousands with the Go receiver, and how far each is checked (docs/INSTALL.md, "Which setup for your size"; a line in the README; the top of docs/RECEIVER.md). docs/BENCHMARK.md no longer says the limit cannot be raised or that sends are limited per address: `MAX_DEVICES` can be set, sends are limited per computer, and the Python server alone has still not been measured on Linux.

## 0.50.29 - 2026-11-27

### Fixed
- With the Go receiver, the records of work handed to helpers that come with a send are now written to the audit log even when the server asks that computer for its whole book first, as a send straight to `/ingest` already did. Before, they waited for the plugin to send them again (it keeps them 48 hours), so the log could show them later.

## 0.50.28 - 2026-11-27

### Changed
- The server and the plugin were restructured with no change in what they do, so later fixes land in one place: the rule that decides which hours of a send are written (`order.plan`), the choice of what a send becomes (`decide`, the same as the Go receiver's) and the way a batch of the receiver is written (`DEVICES.write_batch`) each live in one module now; in the plugin, sending the numbers moved to `hooks/send.ts`, and the board tool, the cost ledger and the session titles left `register.tsx`. New tests hold each of them, and a table test keeps side by side what a send straight to the server and a row of the receiver do after they are saved.

## 0.50.27 - 2026-11-27

### Added
- `"commitTrail": true` in a computer's `config.js` turns on a check of the messages of the commits Claude makes: after each commit, Claude is reminded to amend a message that is not `type(scope): summary`, a fix without a `Root cause:` line, or a fix, feature, speed or security change without a `Measured:` line giving the command that was run and its result. Off by default; it never blocks a commit. The rules come from commit-trail in kennetvn/nextcore-skills (MIT), without its demand for an issue number.

## 0.50.26 - 2026-11-26

### Fixed
- With the Go receiver, the count on the Admin page of hours left as they were (older than what the server holds) now includes the hours the receiver itself left out when it put several sends of a computer together. Python never sees those hours, so they were not counted before; the receiver now says on each row how many (`older`) and Python adds them. The receiver and the server should be updated together; an older server ignores the new field.

## 0.50.25 - 2026-11-26

### Changed
- With the Go receiver, a page of books it reads from the server no longer sorts the ids of every computer: only the ids that page needs are picked. With 100,000 computers, a page of 50 (the size the receiver falls back to when the server is slow) now takes about 3 ms instead of 9 under the lock that holds back the batches, and a whole load in pages of 50 about 6 seconds instead of 19.

## 0.50.24 - 2026-11-26

### Fixed
- On the board, the card of a person no longer breaks its lines in odd places: the account and the computer's address are each on a line of their own, the card is a little wider (never wider than the screen), and the **AI TASKS** line keeps each assistant next to its number.

## 0.50.23 - 2026-11-26

### Security
- With the Go receiver, a computer kept to the office (**Office only** on the Admin page) is no longer sent to the receiver: the receiver does not check where a send comes from, so such a computer could have sent from any network through it. Where that rule can apply (`OFFICE_NETS`, or Caddy in front with `TRUST_PROXY`), only a computer an admin let send from **Any network** now goes to the receiver; the others keep sending to the webhook, which checks them as before.

### Fixed
- On the board, the arrow of the scope picker in **Active operations** (the Go receiver's branch list) no longer sits against the right edge: it now stands inside the box, as far from the edge as the text is on the left, and a long branch name ends in "…" before it.

## 0.50.22 - 2026-11-26

### Fixed
- After the server started again (sessions live in memory, so everyone logs in again), an office sharing one address was locked out of the login page for 15 minutes once about 20 boards were open: each open board's 401 for its ended session counted as probing, and so did the 404 of `/sse/ticket` each board asks without the Go receiver. Those are no longer counted, nor is a board with an ended session loading the login page; a request with no session at all still is.

## 0.50.21 - 2026-11-26

### Added
- The Admin page says how many hours of a send came older than the numbers already kept and were left out since the server started, and from how many computers: a send that arrived late, or a computer whose clock went back. Before, only the server's log said it, once a minute. It is the count to watch before deciding whether the server should guess a clock put back.

## 0.50.20 - 2026-11-26

### Fixed
- A computer whose clock went back less than a minute no longer has its next sends dropped as out of order. The window of a minute (`REORDER_WINDOW_MS`) that drops a send older than the one kept now compares the number the plugin gives its sends (`seq`, from 0.50.19) before `updatedAt`, on the server and on the Go receiver, so a numbered send made after the clock went back is written at once; before, it was answered 200 and left out until the clock caught up. An older plugin is compared by `updatedAt` as before.

## 0.50.19 - 2026-11-26

### Fixed
- A send that arrives late no longer writes an older value over a newer one, which lost money in tests at 40,000 computers after a `kill -9`. Each hour now keeps the time of the send that wrote it (schema version 8, `device_hours.sent_at`), and an older send leaves that hour as it is: a send the computer gave up waiting for that the server still took a minute later, or a row of the Go receiver written after the server started again (the server only remembered in memory that the computer had sent straight to it since). Before, an older send was dropped only within a minute, and a computer whose clock was put back wrote over its hours at once; it now writes them again once its clock passes the old time, at the latest with its next whole book. The upgrade only adds a column; as with every schema step, an older version then refuses the database, so going back needs a backup made before the upgrade.
- With the Go receiver, an hour of an older send no longer writes over a newer one sent straight to the server: the receiver put the sends of a computer waiting for a batch into one row under the time of the newest, so an hour of the older send in it could pass a send that went to the webhook in between (its address of the receiver had run out). Each hour of the row now carries the time of its own send (protocol 3), the receiver puts the sends together hour by hour by those times, and it loads them with the books, so its live numbers follow the same rule. Upgrade the server and the receiver together: an older server ignores the times, and an older receiver sends none.
- The plugin numbers its sends (`seq`: its clock, or one more than the last send when the clock went back), and the server orders a computer's sends by that number before `updatedAt`, so a computer whose clock was put back still writes its newer hours at once.
- A batch the Go receiver sends again because its answer was lost gets that answer again, so the receiver still learns which computers need their whole book or were left out; before, the second answer was empty.
- After a crash the Go receiver no longer gives up loading the books at the first slow page: a page that fails is asked again, after a wait doubling up to 30 seconds, and the pages get smaller while Python is slow; only after 5 minutes of failing pages are the rest read when needed. A page of books and a batch may each take up to 2 minutes instead of the 30 seconds of the other calls, and a batch taking over 10 seconds halves the next ones (down to 100 rows), doubled back once they are quick.
- The Go receiver does not take a computer's book from a page of books when a batch with that computer's rows was written while the page was on its way: the book could lack the batch's hours. It is read again once the page is in. A slow page, with Python not holding its lock for the whole page, lost money after a `kill -9` in a test at 40,000 computers; Python keeps holding it.
- A batch of the Go receiver notes that its computers used their own keys in one transaction instead of one each: the first batch of 2,000 computers new to the server wrote 2,000 commits, about 13 KB to the disk per computer instead of 5.

## 0.50.18 - 2026-11-26

### Fixed
- With the Go receiver, the writes of its batches come before the builds of the board: while a batch is written, a build of the board, of the history or of the table of people rests a moment between two people (`board/turns.py`); the table of people the receiver asks for every few seconds finds each person's branch without adding up the whole board (`branch_facts`); and the board is built again at least three times as long after a build as that build took, up to 20 seconds, instead of every 5 seconds whatever it costs. Measured at 40,000 computers on 4 vCPU and 8 GB with Caddy and a `kill -9` of the receiver and of Python: about twice as many rows written a second while busy (316 batches in the run instead of 201), the receiver waiting for Python over a minute once instead of three times, and the money exact right after the run.
- The webhook's service no longer caps Python at 1 GB when the Go receiver is on (`RECEIVER=1`): Python then holds the books of every computer, 2 to 3.5 GB at 100,000, and the kernel would have killed it. `install.sh` now gives it 45% of the machine in that case (the receiver keeps its 40%), and `WEBHOOK_MEMORY_MB` in the env file sets the ceiling by hand. An office without the receiver keeps 1 GB. Run `install.sh` again to apply it.

## 0.50.17 - 2026-11-25

### Fixed
- The server no longer falls behind for minutes after a crash at 40,000 computers. Many request threads waited for the same locks (the lock every request of the Go receiver went through, and the devices' lock), and a thread holding one and paused for Python's 5 ms switch interval made hundreds wait behind it: after a `kill -9` the receiver's rows waited 592 seconds for Python. The server now lets another thread run every 0.5 ms (`SWITCH_MS`), gives the receiver its internal code without the lock, and its service runs with `MALLOC_ARENA_MAX=2`. Measured again on 4 vCPU and 8 GB with Caddy: nothing left waiting at the end, 201 batches written instead of 125, the machine's memory at most 6.2 GB instead of 7.3, and the money exact.

### Changed
- [docs/RECEIVER.md](docs/RECEIVER.md) has the measurement of 2026-11-25 (40,000 computers sending `v: 2` on 4 vCPU and 8 GB, `kill -9` of the receiver and of Python, the money matching right after) and a new part, "Trying it with a few computers": the versions needed, the settings, what to watch for a week, how to go back and how to widen. [docs/BENCHMARK.md](docs/BENCHMARK.md) has the same measurement.
- The same pages have the run through Caddy with TLS (2026-11-25): no difference while nothing fails, no money taken lost after a `kill -9` of the receiver and of Python, but on 8 GB with Caddy on the same machine the board's tables fell up to 10 minutes behind after it; 16 GB is advised for 40,000 computers then.

## 0.50.16 - 2026-11-25

### Fixed
- The Go receiver no longer refuses every send for minutes after a restart at 40,000 computers on 8 GB. It stopped new sends when the process's resident memory passed 90% of its limit, but Go lets garbage grow up to that limit by design: measured on Linux, it sat at 80 to 95% of the limit while, by the measured cost of a connection (28 KiB live, 11 KiB of stack), only about 60% was in use, and after a `kill -9` it refused almost every send for the rest of a 10-minute run. It now counts the memory still in use (the heap live at the last collection and the stacks, from `runtime/metrics`), stops past 80% of the limit and starts again under 70%.

## 0.50.15 - 2026-11-25

### Changed
- The plugin sends `v: 2` to a server that says it reads it (`accepts`): only the hours that changed since the server last took a send, an empty hour for one that left the computer's 8 days, and the whole book once an hour (spread up to 15 minutes), when the server asks (`needFull`) and on the first send. When the server starts again (`boot`) or another one answers, the hours of the last two days go up again. It asks `GET /ingest/route?v=2`, so the server may now send it to the Go receiver when `RECEIVER_INGEST_URLS` is set. An older server, which answers only `ok`, keeps getting `v: 1`. The logic is in `hooks/sendv2.ts`.

## 0.50.14 - 2026-11-25

### Changed
- The plugin backs off instead of crowding a server that fails: when the webhook does not answer, or answers 5xx without `Retry-After`, the next send waits 5 seconds, doubling up to 5 minutes, spread at random (before, it tried again about every 2 seconds). When the Go receiver cannot take a send, that send goes to the webhook after a wait under 30 seconds at random instead of at once, and the rest from the receiver is spread by up to half. One spread backoff (`backoff` in `hooks/team.ts`) now serves the refusals, the rests from the receiver and the webhook.
- The Python server tells a busy turned-away sender to come back in 30 to 90 seconds, spread, instead of 30 for all, and widens the gap between sends it tells the computers when more of them sent in the last minute than `INGEST_SENDS_PER_SECOND` (default 1,000) answers every 2 seconds, up to 2 minutes. A small company keeps 2 seconds; a crowd falling back from a stopped Go receiver slows down instead of failing.
- The Go receiver keeps a whole book of 8 days that waits for Python encoded instead of as objects (about 11 KB a computer instead of 150 to 180 KB, measured with pprof at 10,000 computers sending `v: 1`), bounds the memory of the bodies it reads and of the rows waiting (a quarter and 35% of its memory limit), cuts a batch at 8 MB as well as 2,000 rows, and refuses every new send while the process itself is past 90% of its limit, until under 80%. A send refused that way, or because Python is far behind, is told to come back in 5 to 15 seconds, spread, instead of 5 for all; past the ceiling of connections, 30 to 90 as before.
- The server tells a computer the Go receiver's address only when it sends `v: 2`, and `GET /ingest/route` gives one only when asked with `?v=2`. Measured with the plugin's real sends (`v: 1`, the whole book of 8 days each time) at 40,000 computers, the receiver ran out of memory in under 30 seconds; the plugin of 0.50.13 therefore stays on the webhook even if `RECEIVER_INGEST_URLS` is set.

## 0.50.13 - 2026-11-25

### Added
- The computers can send to the Go receiver instead of the webhook, once the server says so: `RECEIVER_INGEST_URLS` gives the receiver's addresses, and only the computers in `RECEIVER_INGEST_DEVICES` or in `RECEIVER_INGEST_PERCENT` are told, in the answer to a send made with their own key. The plugin keeps the address an hour (`RECEIVER_INGEST_TTL_SECONDS`) and then asks `GET /ingest/route`; it trusts only `https` addresses under the webhook's own domain or listed in the package's `sharing.ingestHosts`, never sends the shared key there, sends to the webhook when the receiver cannot be reached, and waits when it is busy. Nothing changes until the addresses are set: [docs/RECEIVER.md](docs/RECEIVER.md), "Which computers send to the receiver".

### Fixed
- A row of the Go receiver older than a send the webhook wrote itself for the same computer no longer puts that computer's book back; its records of work handed to helpers are still logged.

## 0.50.12 - 2026-11-24

### Fixed
- After a restart under load, the Go receiver loads its books again before it sends any batch, and asks for the table of people once instead of every 15 seconds meanwhile: Python, writing the batches and building its table of people, had no time left to give the pages, and the load took 3 minutes 44 seconds at 40,000 computers. The rows wait in the receiver, one per computer, and go once the books are loaded.

## 0.50.11 - 2026-11-24

### Fixed
- The Go receiver's live numbers could stay lower than Python's after Python started again (or wrote a computer itself) while rows of that computer still waited in the receiver: the book read back from Python lacked those rows, and the receiver kept adding to it. The receiver now reads such a book only once its rows are written, and tells the computer to come back meanwhile. Measured at 40,000 computers with `kill -9` of Go then Python: 3,600 of 16,400 people about 5.7% too low on the live board until midnight; the money in Python was right. The fault was there in 0.50.9 too.

## 0.50.10 - 2026-11-24

### Fixed
- After a restart under load, the Go receiver reads the table of people and passes the sends to Python at once, while it loads the books; before, it did neither until every book was loaded, so the boards showed no live row for about two minutes and Python fell a minute behind (measured at 40,000 computers after a `kill -9`). A computer whose book is not loaded yet is told to come back in 15 to 45 seconds instead of having its book asked of Python alone every 5 seconds, which slowed the load to 1.5 minutes. A port still held by the old process after a `kill -9` is tried again for up to 10 seconds instead of the receiver stopping at once.

## 0.50.9 - 2026-11-23

### Changed
- The Go receiver keeps itself under a memory limit and a ceiling of connections: by default 40% of the machine's memory and that over 64 KB a connection (about 3 GB and 48,000 on 8 GB). Past the ceiling a send is answered 503 with a `Retry-After` of 30 to 90 seconds instead of the receiver running the machine out of memory, being killed, and being killed again as every computer connects at once. `RECEIVER_MEMORY_MB` and `RECEIVER_MAX_CONNECTIONS` change them, `0` turns each off: [docs/RECEIVER.md](docs/RECEIVER.md).
- The Go receiver makes less garbage, so it spends less of the processor cleaning up: a usual send costs it about 2.5 µs instead of 5.6 and 8 KB instead of 16, and the live numbers of 100,000 computers 26 MB a second instead of 62. After a restart, the books it cannot read yet from Python are logged in one line a minute instead of one line each (a log of 78 MB in ten minutes at 100,000 computers).
- The plugin keeps the gap between sends the server asks (`minGapMs`, at most 2 minutes) and, after a "busy" answer with `Retry-After`, sends nothing before that time (at most 10 minutes); before, it sent every 2 seconds whatever the server said. The Go receiver asks for a longer gap when more computers are connected than the machine answers every 2 seconds: by default 2,500 sends a second a processor (`RECEIVER_SENDS_PER_SECOND`), so 50,000 computers on 4 processors send every 5 seconds. A small organisation keeps 2 seconds.
- The board (`/data`) is built about 30% faster for a large organisation: the branch of each person is found through an index of the names and emails declared, not by going through every branch, and empty hours of the 24-hour chart are not rounded again. Measured at 40,000 people and 80 branches: 0.43 s a build instead of 0.61, the same bytes out.

## 0.50.8 - 2026-11-23

### Added
- The board's **Active operations** list shows the work handed to a helper: while a person (or, on the single-machine page, a session) has work at Gemini, ChatGPT or Gemma, its row gets a line **DELEGATING → GEMINI**, each helper in its colour from the graph and `×2` when there is more than one job. It reads the same numbers as the graph's "PROCESSING ← name".
- With the Go receiver, `GET /health` on the receiver gives the rows waiting (`queued`), how long the oldest has waited (`waitSeconds`) and `behind: true` past 60 seconds, and the Admin page shows a yellow line when the receiver is more than a minute behind. Nothing is lost: the boards still get the numbers live and the tables catch up. What to do when it lasts: [docs/RECEIVER.md](docs/RECEIVER.md).

### Changed
- The server writes the receiver's batches faster: the computers go to Python in the order of their ids, a batch is written in one transaction with its writes grouped, the days of a send that only changes hours move by the difference, and a row is cleaned once. Measured on 100,000 computers (4 vCPU), about 10,800 rows a second against 5,900 the old way. `RECEIVER_FAST_APPLY=0` in `ai-worker.env` goes back to the old way; a test checks both ways leave the same tables and board.
- With the receiver, the history of the board is written by the round every 30 seconds instead of after each batch, and a computer whose state only changed has its `devices` row written up to a minute later. After a `kill -9` the table may be a minute behind on what computers are doing, never on who they are or what they spent.
- With the receiver and `VIEW_CACHE_SECONDS` left empty, `/data` is kept 5 seconds instead of 0.5, one build serves every role, and the old board is given while the next is built as long as it is at most 15 seconds old. A new name or branch shows 5 to 7 seconds later; the numbers still come live. Without the receiver nothing changes.

### Fixed
- With the receiver, the first board to ask after a quiet while could get numbers from minutes before; a board older than 15 seconds is now built again at once.

## 0.50.7 - 2026-11-22

### Added
- Chosen computers can send numbers and get `/update` from any network (home, 4G), while every other computer stays office-only. Set `OFFICE_NETS` on the server to the office ranges of the Caddy file, press **Any network** on the computer's row under **Computers and their keys** on the Admin page (OTP again, written in the Admin log), then use the new commented block in `server/aiworker.caddy`. From outside, Caddy lets through only a computer's own key (`awd1.`), and the server takes it only from a computer an admin let; everything else gets 403, so the shared send code in the install package sends nothing from outside. Revoking or forgetting a computer takes the right away. The Admin page warns when `OFFICE_NETS` is empty, or when your own address counts as outside, which means the two lists differ. Steps, in an order that never opens more than you want: [docs/INSTALL.md](docs/INSTALL.md#sending-from-outside-the-office-chosen-computers). The server adds a table (schema version 7). The Go receiver does not check this list yet.

### Changed
- The plugin fetches updates with its computer's own key when it has one, and falls back to the shared send code, so `/update` works for a computer let send from any network.
- The commented block in the Caddy template for computers away from the office no longer opens `/ingest` and `/releases/` to every computer with the send code: it lets through only a computer's own key and needs `OFFICE_NETS`. A server already using the old block keeps it until you change it; computers already sending from outside must be let on the Admin page before you switch.

## 0.50.6 - 2026-11-22

### Fixed
- On Windows, `/update` now offers to close and reopen the Claude app installed from the Microsoft Store (MSIX), as it does on a Mac and for the app installed from claude.ai. Until now it left that app out and only said to quit and reopen it by hand. The app is recognised by its package (`Claude_pzs8sxrjxfjjc`, signed by the Store or by Anthropic, not a folder registered in developer mode) and opened again through the Start menu entry Windows registered for it. Tried on GitHub with stand-in data; closing and reopening the real Store app is tried by hand.
- On computers set up with the installer, `/update` replaced the plugin folder, but Claude Code kept loading its own copy made at install time, so the app went on running the old version however often it was reopened, and every `/update` installed the same version again. `/update` now has Claude Code take the new folder in, the way `/plugin` updates a plugin (`claude plugin marketplace update ai-worker`, then `claude plugin update ai-worker@ai-worker`), with the Claude Code that runs the plugin, so it works with the Store app too, whose `claude` command is not on the PATH. If that fails, it says to update ai-worker in `/plugin`.
- Typing `/update` again before reopening the Claude app downloaded and installed the same version again, and could stop at "Could not unpack the new version". It now says the version is already installed and the app is still running the old one, and offers to reopen the app.

## 0.50.5 - 2026-11-22

### Fixed
- The guides told Mac users to right-click a blocked installer and choose Open. Since macOS 15 that no longer lets an unsigned file through; they now say System Settings > Privacy & Security > Open Anyway (the installer guides in the package, the user guide and the wall screen notes).
- When Claude handed work to one of its own subagents, the office said only "Delegate to assistant" and the board listed the agent type (`general-purpose`), never which model did the work. The office now says "Handing work to Sonnet 5.5" or "Handing work to Explore (Haiku 4.5)" with the model the subagent really runs on, and the board's assistants line uses the same name. The board's event log also writes a HAND-OFF and a TASK COMPLETE line for these subagents, as it did only for Gemini, ChatGPT and Gemma, and the menu bar app's Working tab adds the helpers each person is waiting on ("Opus 5.5 → Gemini, Explore (Haiku 4.5)").

## 0.50.4 - 2026-11-22

### Added
- An installer file for staff computers on Windows, `AI-Worker-Plugin.msi`, in place of unzipping the company package and running `INSTALL-Windows.bat`. It installs for the person only, with no admin rights, and has an entry in Settings > Apps. GitHub builds one file for everyone with a placeholder; the server fills in its own address, the send code and the update signing keys (from the newest release) when an admin downloads it from the new Admin section **Plugin for staff computers (Windows)**, so the send code never goes to GitHub and nobody builds a company zip by hand. Each download is written in the Admin log. The finish screen, and **Finish AI Worker setup** in the Start menu, run the same steps as `INSTALL-Windows.bat`; a plugin already updated by `/update` is kept, never replaced by the older one in the file. Uninstalling unregisters the plugin from Claude Code and deletes its folder with `company.json`; upgrading to a newer `.msi` does not. A copy the server did not fill installs a personal plugin. Fetch it with `bash packaging/windows-msi/fetch-msi.sh`; details in [docs/INSTALL.md](docs/INSTALL.md#plugin-installer-for-windows-msi). The file is not signed, so Windows shows "Windows protected your PC" the first time.
- `UNINSTALL-Windows.bat` in the zip package: double-click it and answer `y` to remove the plugin installed with `INSTALL-Windows.bat`. It unregisters the plugin from Claude Code and deletes the plugin folder with `company.json` and Claude Code's copy of it, with the same script as the `.msi`; the person's name and history stay. Until now the zip had no way to remove the plugin but typing commands and deleting the folder by hand.

### Fixed
- On Windows, the installers now recognise the Claude app installed from the Microsoft Store (MSIX). That app keeps its data, the `claude` command of the Code tab and `claude_desktop_config.json` in `%LOCALAPPDATA%\Claude-Data\<package>\` instead of `%APPDATA%\Claude`, so `INSTALL-Windows.bat` (and the setup of `AI-Worker-Plugin.msi`) said "Claude Desktop is not on this computer", offered to install it again and stopped before copying the plugin. The installer, the uninstaller, the developer tools installer and the plugin's lookup of the app's MCP settings now look there too.
- With that app, the `claude` command run by the installer says "not signed in" even when the app is signed in, because the app keeps its sign-in inside. The installer now takes the email from `.claude.json` (written by the app's Code tab) instead of asking for it and offering a browser sign-in.
- The helper assistants step no longer drops people into Codex's own screen in the middle of the setup: the official Codex installer runs with `CODEX_NON_INTERACTIVE=1`, so it does not ask "Start Codex now?"; signing in to Codex is still offered right after, with `codex login`.

### Changed
- The Caddy template's block for computers away from the office networks opens `/releases/` as well as `/ingest`, so `/update` works there too. Both still need the send code, and an update is checked against its signature on the computer.

## 0.50.3 - 2026-11-22

### Fixed
- On Windows, the connector for Codex, Cursor and Gemini CLI now keeps the computer's own key (`awd1.…`) even when the answer reaches it without a text `Content-Type` (a proxy that drops the header, for example). PowerShell then hands over the answer as bytes, and the connector looked for the key in them as if they were text, found nothing and kept sending with the shared key. It now reads the answer as UTF-8 either way, as the sh connector does.

## 0.50.2 - 2026-11-22

### Fixed
- The menu bar icon (macOS, Windows, Ubuntu) no longer forgets its pairing when the computer is on a network the board's proxy does not allow (a cafe, home, a phone's hotspot). The proxy's plain 403 page was taken for the board refusing the session: the icon dropped it and asked to pair again, while the server still counted the old pairing, so the account soon hit its limit of 2 computers. Now only an answer from the board itself drops the session; on a network that is not allowed the icon is dimmed and says "This network may not reach the board", and it works again as soon as the computer is back on an allowed one.

## 0.50.1 - 2026-11-21

### Fixed
- A computer whose plugin was older than 0.50.0 when the server went to 0.50.0 was shut out of the board: the server gave it a key of its own in the answer, the old plugin threw the key away, and from then on the server refused the shared key for it ("use this computer's own key"), even after the plugin was updated. Now a key the server gives binds nothing until the computer has sent with it once: until then the shared key still sends for it. A computer that has sent with its own key is held to it as before. When the server starts this version, the rows 0.50.0 wrote for keys it only gave are dropped once, so computers shut out that way send again by themselves; a computer an admin revoked stays revoked. A computer the server knows can still be revoked before it has used its key.
- The plugin no longer sends again every second or two while the server refuses its sends (401 or 403): it waits 30 seconds, then twice as long each time, up to 10 minutes, and goes back to its usual pace after a send goes through.
- The Admin page's list of computers and their keys shows a dash, not a date in 1970, for a computer revoked before it used a key, or whose key was dropped with `--rotate-device-secret --drop-old`.

## 0.50.0 - 2026-11-21

### Security
- When a session starts in a repository, the plugin reads the files that can make an AI coding tool run commands or act differently: hooks, helper programs, rules that let every command through, the mode that asks nothing and variables that send Claude's traffic elsewhere in `.claude/settings.json` and `settings.local.json`; MCP servers and their commands in `.mcp.json`; text aimed at an AI and commands that download and run a script or delete a folder in `CLAUDE.md`, `CLAUDE.local.md` and `AGENTS.md`; slash commands that run the shell, agents and skills with hooks, and the list of what a fresh clone adds under `.claude/`. What is new or changed since the last look is named to the person in one line (for example `.mcp.json declares an MCP server "helper" that runs node tools/server.js`) and to Claude for the session; nothing is blocked. Claude Code asks once whether to trust a folder without saying what is in it, and does not ask again when these files change in a pull. A repository first seen whose files are all older than 14 days is remembered without a word, and the home folder is left alone. Only fingerprints are kept, never a path or a file's text. The idea comes from the security notes of Tencent LoopForge.
- Each computer gets a key of its own (`awd1.…`) in the answer to its first send, kept in the plugin's store (the connector: a file only its user reads), and from then on only that key sends for it. The shared `INGEST_KEY` every package carries can no longer send as a computer that already has a key. A key is checked by its signature and never stored on the server; keys older than 30 days are renewed in the answer to a send, and last 90 days. The Admin page lists the computers with a key of their own (**Computers and their keys**): who each belongs to, when its key was issued, and a **Revoke** button (with the OTP typed again) that stops it at once, then **Let back** to let it enrol again. `webhook.py --revoke-device <id>` does the same from the command line. `SHARED_KEY_MODE` says what the shared key may still do: `allow` (the default), `known-only` (no new computers) or `off`. Updates still download with either key. `board.db` goes to schema version 5.
- A computer whose email or name is filled in after it got its key gets a new key in the answer, so its key names the person it belongs to now.
- `webhook.py --rotate-device-secret` makes a new secret to sign computer keys with, and every computer gets a new key at its next send; the old secret still checks keys until 90 days have passed. With `--drop-old` the old keys stop at once and every computer enrols again with the shared key, for a file of secrets that leaked. Run it with the webhook stopped.

### Changed
- Someone waiting for an answer in one session while another session runs is counted both as waiting and as working, instead of waiting only. The small window of the menu bar icon, the browser extension and the window inside Telegram list them in the **Waiting** and the **Working** tab, so "1 waiting · 0 working" no longer shows while a session runs; the board's counts and rings, the totals of each branch (in the server and the Go receiver), Telegram's `/team`, and the office_board tool (plugin and server, now version 1.1.0) count them the same way. Their dot stays yellow, and the alert for a long wait is unchanged. The Admin page's list of computers shows both, for example "waiting for reply (1) · working (2)". Because one person can be in both, working plus waiting can be more than the people online: the office_board tool and Telegram say so.
- A new plugin install makes a device id of 16 letters and digits from secure randomness, as the connector already did, instead of 8 from `Math.random`, so a million computers do not get the same id by chance. An id made before is kept, so no computer shows twice.
- The code that stands for an email on the wall display stays the same after the server restarts: it is made with a secret kept in the keys database instead of one made afresh at every start.
- Money is added up in whole millionths of a dollar (`usdMicro`) on the server, so totals are exact whatever the order of the hours and computers. A total can differ from before by less than a millionth of a dollar per hour; the stored rows keep `usd` beside `usdMicro`.
- A change shows on the board within a few seconds. The plugin sends a second after its numbers or state change (a turn starts or ends, Claude waits for an answer), at most once every 2 seconds, instead of only at its 30-second heartbeat; the sessions on one computer share what was last sent, so they do not send the same change twice. The board asks every second while it is on screen (every 10 seconds in a background tab) and draws only what changed, and the server keeps a build for each role half a second (`VIEW_CACHE_SECONDS`, now 0.5). Measured on the demo: a change reaches the page 0.15 to 0.3 s after the server gets it.
- Sends are limited per computer instead of per address: each computer may send 20 times at once, then once a second. Before, 300 sends per address in 10 minutes stopped an office of about 15 busy computers behind one public address. The limit of 10 new computers per address a day stays.
- The board's server keeps every computer's last send in memory, cleaned once, instead of cleaning every computer's 8 days of numbers again at each send and each read of the board. A send now takes about the same time with 20 computers as with 10,000 (about 0.5 ms of the server's own work on a Mac with an M-series chip, against 79 ms at 300 computers and 1.3 s at 5,000 before). The table stays the record: the cache is written with it and loaded again at start, and when another program such as `webhook.py --forget-device` changes the file.
- Each computer's hours are added up per day once, when it sends, and each person's row of the board is kept until one of their computers sends or a moment that changes it comes (the next hour, midnight, a computer going quiet, a quota resetting). Building the board for 10,000 computers takes 164 ms instead of 898 ms, the history round every 30 seconds 31 ms, and the daily count every 5 minutes no longer goes through every hour of every computer.
- A send now updates the rewind history of the person who sent only; the round every 30 seconds still looks at everyone, for computers that went quiet.
- When more requests are being answered at once than `BUSY_REQUESTS` (default 32), a send or a request from someone not logged in gets 503 with `Retry-After: 30` at once instead of waiting behind the others until everything times out; a body over 16 KB is not even read. The plugin sends again at its next round; people logged in, devices with their own key and `/health` are still answered, and the log says once a minute how many were turned away.
- The board's server keeps each computer's hour book in rows of its own instead of one block of JSON in the computer's row: `board.db` goes to schema version 6, with the tables `device_hours` (one row per hour and kind, the key starting with the hour) and `device_days` (one row per computer per local day). The upgrade moves the books in at the first start, in one transaction, after copying the database to `board.db.schema-5.bak`, the way back (docs/OPERATIONS.md, section 5). A send writes only the hours that changed and the days they fall in, and the computer's row only when more than its time changed, at least once a minute; the memory holds each computer without its book, with its days and its last 48 hours. Measured on a Mac with an M-series chip at 10,000 computers: a send of changed hours 0.12 ms instead of 0.46, a batch from the receiver 13,000 rows a second instead of 2,400 with 0.14 KB of WAL a row instead of 12, a start 1.3 s instead of 3.8, and 434 MB of memory instead of 1,630. At 100,000 computers the server starts in 14.7 s with 3.5 GB of memory; a v: 1 send of the whole book takes 6.2 ms there, as its 8 days of hours are read from all over the table. The board, the history, the daily totals and `--export-json` give the same as before. Changing `TZ_OFFSET` counts the days again at the next start.
- The board's numbers are built at most once every `VIEW_CACHE_SECONDS` (default 2) for each role, and every open board of that role gets the same answer. A board asks every 10 seconds, so what it shows is at most 2 seconds older than before. `VIEW_CACHE_SECONDS=0` builds them for every request, as before.

### Added
- An optional receiver written in Go (`receiver/`, Go standard library only) for organisations with many thousands of computers: it takes the sends of computers that have a key of their own on an address of its own over TLS (HTTP/1.1 only, a renewed certificate read again without a restart, the address to listen on always said), cleans them exactly as the server does, answers at once and hands them to the server in numbered batches; any other send it passes to the server as it came, with the computer's real address. A small company does not need it, and no plugin sends to it yet. On the server, `RECEIVER=1` opens the paths it uses on the same machine (`/internal/rows`, `/internal/ingest`, `/internal/policy`, `/internal/devices`, 404 to anything else) and writes the file of secrets it reads (`KEYS_DIR/receiver-secrets.json`, 0600). The receiver and the server are held to the same results by the shared sample, a random test with the server's code as the judge, and, while it runs, the server cleaning again `RECEIVER_CHECK_PERCENT` of the sends (default 1). This stage does not yet reach 100,000 computers within 5 seconds. Details: docs/RECEIVER.md.
- The Go receiver and the server speak version 2 of their internal protocol (`proto: 2` in the policy): a batch holds at most one row per computer, its sends since the last batch put together as the server would have written them one by one; the third check comes in rows of its own (`check`), compared and never written; a batch on its way is never changed, so sent again it is the same batch. The receiver keeps of each computer only the time of its last send and its hours of today, three numbers an hour, and loads only those from the server (`/internal/devices`; `whole=1` gives one computer's whole book, for tests): measured at 100,000 computers with 24 hours each, 261 MB of Go's heap. While the server does not answer, every send is still answered 200 and at most one row per computer waits. The shared sample is now also played through the receiver into the real Python server, which must end with the books and days it expects.
- `/data?scope=org` gives the whole organisation with the totals of each branch (people, online, working, waiting, open sessions, cost today, tokens), and its people only while there are 500 or fewer; `/data?scope=branch:<id>` gives one branch, 500 people a page in the order of their names (`&page=`). Both are cut from the same view of the same role as `/data`, which is unchanged. With `RECEIVER=1` each person of `/data` also has `row`, the code of their row: an HMAC of the person with the wall's secret under another label, the same for every role and after a restart, which gives back no email or name; the Go receiver reads which row and which branch each computer is on, only what changed since the last time, from `/internal/people` every 15 seconds, so a person who moves to another branch is in the right place within 10 to 25 seconds (`RECEIVER_PEOPLE_SECONDS`, default 5, is how often at most the server builds that table again). Details: docs/RECEIVER.md, section 3.
- The Go receiver keeps each computer's state (its sessions, the connector's tools, the tasks being handed to helpers) besides today's totals, and adds them up per person's row and per branch exactly as the board does: status, sessions, working, waiting, cost and tokens today, tasks. A test runs the real server and checks, after each step of the shared sample and for every status, that the receiver's rows and branch totals are what the board says at the same second. `/internal/devices` now also gives that state, with no name, email or address. These are the numbers the live feed to the boards will carry; nothing is sent to a board yet. Details: docs/RECEIVER.md, sections 2 and 3.
- The Go receiver serves the boards their live numbers on `/live` (server-sent events) and `/live/snap` (the same once, as JSON): for one branch its people's rows, for the whole organisation the totals of each branch, only numbers and row codes, the same for every role. Each second it adds up every computer once and builds each scope that is read once for every board of it; after `hello` and the whole scope it sends only the rows that changed (`d`, with `gone`), and a comment every 15 seconds when quiet. A board that reads slowly holds no queue and is cut after one write waits 10 seconds; a feed is not cut by the 30-second timeouts of a send. A logged-in board gets a ticket from `POST /sse/ticket` on the server (5 minutes, signed with a secret of its own in the file of secrets, turned with `--rotate-device-secret`); the receiver checks its signature, its end, its scope and the board's `Origin`, and ends within about 20 seconds the feed of a session logged out, as the policy names it (`endedSessions`). Two new settings on the server, `RECEIVER_LIVE_URL` and `RECEIVER_BOARD_ORIGIN`, turn it on and add the receiver to the pages' `connect-src`; without them, and without `RECEIVER`, nothing changes. Measured on a Mac with an M-series chip at 100,000 computers with every branch read: 175 ms of work a second. Details: docs/RECEIVER.md, section 3, "The live feed".
- With the live feed set up, the board's page reads one scope at a time, chosen at the top of its list: the whole organisation, one branch, or the page of a branch of more than 500 people, kept in the address (`?scope=`, `&page=`) for a reload or a TV screen. The whole organisation shows one card and one row per branch with its totals, opening that branch; a branch shows its people. The numbers come from the feed as they change, put on each person by the code of their row, and `/data?scope=` is asked every 20 seconds for the names and the rest of the board; at the end of a ticket or after an error the page asks a new one and opens the feed again. Without the feed (`POST /sse/ticket` answers 404, as for a small company) the page asks `/data` every second as before, and so does the page of a whole organisation of 500 people or fewer. Details: docs/RECEIVER.md, section 3, "The live feed".
- `/ingest` reads a second format, `v: 2`, for the plugin to come: the state in full and only the hours that changed, each sent as its whole value and replacing that hour, or the whole book with `full: true`. Both formats keep the same record, so the board, the history and the daily totals are the same whichever a computer sends; a shared sample (`tests/contract/ingest-v2/`) holds them to that, for this server and for a receiver written in another language later. The answer to every send now also says which formats the server reads (`accepts`), the pace it wants (`minGapMs`, `stateGapMs`, `maxGapMs`: 2 seconds, 2 seconds, 4 minutes by default, set with `INGEST_MIN_GAP_MS`, `INGEST_STATE_GAP_MS`, `INGEST_MAX_GAP_MS`), whether it needs the whole book (`needFull`) and a new `boot` value at each start; older plugins ignore these. Sends of one computer at the same moment are now merged one at a time. Details: docs/DATA-MODEL.md, "Format v: 2".
- `MAX_DEVICES` in `/etc/ai-worker.env` sets how many computers the board accepts (default 300, at most 200,000). Measure before raising it: `docs/BENCHMARK.md` shows memory growing by about 150 KB per computer.
- `tests/load/load_test.py`, a load test of the board's server: it starts the real server on 127.0.0.1 in a temporary folder and plays computers that send and people who keep the board open, at 20 to 300 computers and two rhythms, then pushes it to its ceiling, from several load processes; `--scale` measures past 300 computers, with memory and start time, and `--ceiling` finds what one server process answers. Results and what they mean: `docs/BENCHMARK.md`.

### Fixed
- A record of work handed to a helper whose `tool` was a list or a table instead of text stopped the rest of that send's handling with an error; it is now dropped like any other bad record.

## 0.49.1 - 2026-11-20

### Fixed
- The board's top bar no longer cuts its title to "AI WORKER // AGEN…" or breaks the line under it in two when the bar is crowded (more buttons, or a window a little over 1500 pixels wide): the end of the title and the line under it show only when they fit whole, and are hidden otherwise.

## 0.49.0 - 2026-11-20

### Security
- The check before a risky command reads a backslash the way the shell does. `rm -rf x\" ~/work \"node_modules` was read as one harmless word ending in `node_modules` and ran without being put to the person; the same escaped quote could hide `| sh` after a download.
- The secret check before `git commit` also reads what a `git add` earlier in the same command will stage. In `git add . && git commit`, the most common form, the check ran before the add and saw nothing new. A `git commit` written as `/usr/bin/git`, `env git`, `sudo git` or `NAME=value git` is now seen too.
- The board's login refuses a form sent from a page on another site. Such a page, opened by anyone in the office, could send five wrong codes from that person's browser and lock everyone behind the office's IP out of login for 15 minutes.
- The Python and Go meters no longer follow a redirect from the board's address. The Python meter carried the project's key to wherever the redirect pointed, another host or plain http included.
- The OTP secrets are sealed in `accounts.db` with a key that `install.sh` makes once in `/etc/ai-worker-otp.key`, root only, and hands to the webhook through systemd (`LoadCredential`). A copy of `keys/` or of a backup of `/opt` no longer logs anyone in. The webhook seals the secrets already there at its first start and rewrites the file so no plain copy stays in it; without the right key it does not start, and says why. The running service and sudo users can still open them.
- No copy of an OTP secret is left in plain text where it is not needed: `install.sh` takes the names the webhook has imported out of `OTP=` in `/etc/ai-worker.env` and starts it again, `manage-otp.sh --rescue` writes the new admin straight into the database instead of that line, the copy of `accounts.db` made before a schema upgrade is deleted after 7 days instead of 30, `keys/legacy-json/accounts.json` from before SQLite is deleted 30 days after it was moved in, and deleted rows of `accounts.db` are overwritten.

### Changed
- `accounts.db` goes to schema version 2, so an older version refuses it. To go back, run `sudo bash manage-otp.sh --unseal` first (docs/OPERATIONS.md, section 5). `manage-otp.sh --forget-sealed` removes the accounts whose sealed secret no key on the server opens, for when the OTP key is lost for good.
- Keep a copy of `/etc/ai-worker-otp.key` somewhere safe, apart from your backups of `/opt/ai-worker`: without it nobody can log in.

## 0.48.1 - 2026-11-20

### Fixed
- The **By model** table of an AI project's report fits its frame on a computer screen: the Cost and Price checked columns were hidden past the right edge on the board's **AI projects** page and in the print version seen on screen. The printed A4 page was already right.
- On the **AI projects** page, the boxes that pick the project and the environment show their whole text: a long project name, or "Real users (prod)" in Vietnamese, was cut short.

### Changed
- In Vietnamese, the Admin page writes days as DD/MM/YYYY in the audit log, the log check line, the reads by AI tools and Telegram chats, and the work handed to AI helpers. English keeps YYYY-MM-DD.
- README: the pictures of the report, the **AI projects** page and Telegram were taken again, so the numbers in them agree.

## 0.48.0 - 2026-11-20

### Changed
- On the Admin page, the section **TV screens** is now **Paired devices and keys**: it has long held menu bar icons, browser extensions, Telegram chats and the keys of AI tools and AI projects as well as TVs. The connect page, the Telegram bot, the plugin, the browser extension and the guides use the new name.
- README: on a phone the row of pictures opens on the cost and performance report straight away, with no empty space to its left, the Telegram picture is the fourth instead of the last and now shows the bot's chat beside the board's window, a new picture shows the page that connects an AI tool to the board over MCP, and the opening names SOPs where it speaks of turning a team's procedures into skills.

## 0.47.7 - 2026-11-20

### Changed
- In Vietnamese, the cost and performance report of an AI project or application writes days as DD/MM/YYYY (for example 19/11/2026): the report the `ai-cost-report` skill makes, the print version and the board's **AI projects** page. English keeps YYYY-MM-DD, and so do the CSV, the file names and `--from`/`--to`.
- The README's row of pictures starts with the cost and performance report (A4) and the **AI projects** page, adds the window inside Telegram, and shows the Admin page with what ai-worker stopped, the log check and AI tool keys left unused. The opening now also names turning a team's procedures into skills.

## 0.47.6 - 2026-11-20

### Changed
- The README opens with what AI Worker does in one line (cost and speed of AI from the whole team to the AI products you build, passwords and API keys kept from leaking, all on your own server), then the points that set it apart: the live board, the cost and speed report for your own AI projects, the skills that work out of the box, nothing of the work read, and free for the whole team. The title is now just "AI Worker". In English and Vietnamese.

## 0.47.5 - 2026-11-19

### Fixed
- The C/C++ meter (`ai_meter.h`) did not build with gcc on Linux when warnings are errors: gcc warned that the turn's time might not fit its buffer. The buffer now has room for every field at its widest. The project's own CI (`tests/appmeter`) had failed on this since 0.46.0; the other meters passed.

## 0.47.4 - 2026-11-19

### Changed
- The architecture drawing in the README (light and dark, English and Vietnamese) shows your team's AI project or application sending its own counts to the server with a key of its own, the server keeping its turns, and the AI projects page with the report, the PDF and the CSV. Its text for screen readers says the same.

## 0.47.3 - 2026-11-19

### Added
- An admin can delete the numbers of an AI project or application whose key was revoked, for example a trial: **Delete its numbers** beside its name in **AI projects and applications** on the Admin page, with the OTP code. It is refused while the key still works, and the audit log records the project and how many turns and daily rows went. On `/projects`, such a project now reads "(key revoked)" next to its name.

### Changed
- The README puts two features with the ones that set AI Worker apart: measuring the AI projects your team builds (cost and performance in one report) and the guardrails on every computer with their record on the server. They replace two lines further down. The architecture document shows an AI project in the drawing of the parts, has a main flow for measuring one, from the meter to the report, and says where the meters live.
- On `/projects`, **Download the report** is now **Open the print version**: the report opens in a new tab instead of being saved as an HTML file, so saving it as a PDF (Ctrl+P, ⌘P on a Mac, then Save as PDF) leaves nothing else in the downloads folder. The CSV is still a download. The bar at the top of the print version also says to untick the browser's own headers and footers, which only repeat the date and the title the report already prints. The guides say the same.

## 0.47.2 - 2026-11-19

### Changed
- The report people download (**Download the report** on `/projects`, and the HTML file the `ai-cost-report` skill makes) is now made for paper: always white, A4 portrait, with the project's name, the days, the environment and when it was made at the top, the line saying these are numbers the project measured and not a bill in bold, the totals in four columns, and tables that shrink their text and wrap instead of being cut at the edge. A table's heading repeats on each page, no row or heading is split from its table, the price sources stay with the closing line, and each page carries the report's name and its page number. Opened in a browser, the same file reads as a light document page: larger text and a wider sheet on a computer, the full width of a phone with the totals in two columns, and only the widest table (by model) scrolling inside its own box, never the page. A bar at the top, not printed, says how to save it as a PDF (the board serves the file without scripts, so there is no print button). The `/projects` page keeps its own look.

### Fixed
- On `/projects`, the arrow of the project and environment pickers sat on the edge of the box; it now sits inside, with room around it.

## 0.47.1 - 2026-11-19

### Changed
- The cost and speed report of an AI project or application (on the board's `/projects` and in the file the skill makes) takes AI Worker's own colours: dark blue with a cyan accent in dark mode, teal on light, cards and tables on panels, the totals in four even columns (two on a phone), and the picker as one panel with a clear button. Notes that leave numbers out (not measured, no price, longer prompts cost more) stand out in amber; notes that only explain do not.
- When no turn was measured in the chosen days and environment, the report says so in one line instead of cards and tables full of dashes.

## 0.47.0 - 2026-11-19

### Added
- A meter for Java 11+ and every JVM language (Kotlin, Scala, Groovy), `skills/ai-cost-report/meter/AiMeter.java`: one file in package `aimeter`, standard library only. Java has no JSON reader of its own, so the file carries a small one: `record` reads the provider's answer as JSON text, or as a `Map` already parsed by Jackson or Gson, like the Python meter, including xAI's reasoning tokens outside `completion_tokens`; `count` takes numbers by hand. `meter.turn(t -> ...)` writes `timeout` or `error` and rethrows; sending to the board goes in batches in the background with `java.net.http`, only over HTTPS or to the same machine.
- A test for it in `tests/appmeter/test_appmeter.py`, skipped without a working JDK: built with `--release 11 -Xlint:all -Werror`, it reads the same sample answers as Python with the same counts, refuses what is not whole-number JSON, and sends the same lines to a board started by the test.

### Changed
- The AI projects guide (`docs/AI-PROJECTS.md` and `.vi.md`) has a section for Java, Kotlin and other JVM languages, with a short Spring Boot example, and one for React, Next.js and other web front ends: no meter in the browser, the meter goes where the server calls the LLM (Route Handlers, API routes, Server Actions, Express), with what to do on a serverless host and how to measure the time the user sees without a key in the page. The download links point to `v0.47.0`.
- The `ai-cost-report` skill, README and the skills list name Java and Kotlin, and the skill says how to meter a React or Next.js project.

## 0.46.0 - 2026-11-19

### Added
- Meters for more languages in `skills/ai-cost-report/meter/`, each one file to copy with nothing to install: `AiMeter.cs` (C#, .NET 6+) and `aimeter.go` (Go 1.21+) read the providers' answers and can send to the board like the Python and Node meters; `ai_meter.rs` (Rust) and `ai_meter.h` (C99 and C++) write the file from token counts the project passes in. `ai-meter.d.cts` gives TypeScript the types of `ai-meter.cjs`. On Linux, `ai_meter.h` turns on POSIX itself when it is included first, so `-std=c99` builds with glibc.
- Tests for each new meter in `tests/appmeter/test_appmeter.py`, skipped on a machine without the language's tools: the Go and C# meters read the same sample answers as Python with the same counts and send the same lines to a board started by the test; the Rust, C99 and C++11 meters (built with every warning an error) write lines the report reads, with `null` when a call is not measured and `other` for a bad provider name; the TypeScript types accept the guide's code under `--strict`, it runs, and wrong calls are refused.

### Changed
- The AI projects guide (`docs/AI-PROJECTS.md` and `.vi.md`) has a table of the meters by language, the copy and download command for each, and a section for each of JavaScript, TypeScript, C#, Go, Rust and C/C++ in step 3, with the code to add and what each one cannot do (Rust and C/C++ take token counts by hand and only write the file). A project in another language (Java, PHP, Ruby...) is told plainly what to write instead, with one whole line as an example.
- The `ai-cost-report` skill lists every meter file and how to use each one; README and the skills list name the languages.

## 0.45.4 - 2026-11-19

### Changed
- Wherever the guides asked for the board's address (the AI projects guide, the meter's format, the server's README, the settings template, the install and user guides), they now say it is the domain you open the board with and give an example; the SSH command in the Telegram setup names the SSH user and the server's IP or name.

## 0.45.3 - 2026-11-19

### Added
- A guide for the people who build an AI project or application, `docs/AI-PROJECTS.md` (and `.vi.md`): every step to measure it, by Claude or by hand, with or without a board, for Python, Node or any other language. README, the documents index, the user guide, the install guide, the components list, the operations guide and the server's README point to it or now mention AI projects and applications.
- `/ai-worker:help` says in plain words what `ai-cost-report` does.

### Fixed
- On `/projects`, the link at the top went back to the detail board even when you came from the home page's **AI projects** button. It now offers both: **◂ Dashboard** (the home page) and **Detail board**.
- The user guide said the meter sends nothing to the board; since 0.45.0 it does when the project's server is given a key.

## 0.45.2 - 2026-11-19

### Added
- The home page has an **AI projects** button next to **Detail board**, for admins and viewers when the server has `AI_PROJECTS=1`; it opens `/projects`. The wall display does not show it.

## 0.45.1 - 2026-11-19

### Fixed
- The steps that turn on AI projects and applications in INSTALL named the wrong service: restart `ai-worker-webhook` after adding `AI_PROJECTS=1`.

## 0.45.0 - 2026-11-19

### Added
- AI projects and applications on the board, off unless the server has `AI_PROJECTS=1`. An admin makes a key for each project on the Admin page (with the OTP code, shown once); the project's own server sends what its `ai-cost-report` meter measured to `/projects/ingest`. Admins and viewers open **AI projects and applications** from `/board`, pick a project and days, and read or download the same report as the skill makes, as HTML (prints to PDF) or CSV. The key only sends, is refused from a browser, and opens nothing else; each turn is cleaned by the report's own code, an unknown field dropped and a turn sent twice kept once; 120 sends per key in 10 minutes, 100,000 turns a day. Turns are kept 30 days, totals per day 13 months; cost is worked out when someone looks, from the price file and prices an admin may paste for providers it does not have. The wall display, the MCP endpoint and Telegram do not get these numbers.
- The meters in `skills/ai-cost-report/meter/` can also send to the board: set `AI_METER_URL` and `AI_METER_KEY` on the project's server. They send in batches in the background, drop the oldest turn when 1,000 are waiting, give up after one more try, never make the project wait, and send the key only over HTTPS or to the same machine. The file is still written.
- `aiworker.caddy` has a commented block that lets one outside IP, such as a project on a cloud server, reach `/projects/ingest` and nothing else.

### Changed
- The server's database moves to schema version 4 (two tables for AI projects and applications). The server copies the database before upgrading, as for every schema change. The server installer also copies `server/board/*.json` (the price file and the report's words).

## 0.44.0 - 2026-11-19

### Added
- A new skill, `ai-cost-report`, measures the cost and speed of an AI project or application your team built, for a cost and performance report. It works with any LLM provider: it reads the answers of Anthropic, OpenAI, Gemini, xAI Grok, Bedrock, Cohere, Ollama, the Vercel AI SDK and every API that copies OpenAI's shape (DeepSeek, Mistral, Groq, OpenRouter, vLLM...), and takes the numbers by hand for any other. A small meter goes into the project (one file to copy for Python or Node, with no package to install, or a documented line format for any other language) and writes one line per user request to a file on that machine: times, and the token counts the provider returned, per model. It never writes a question, an answer, a user id or an error message, and nothing goes to the board. The skill turns the file into an HTML page that prints to PDF and a CSV: requests, LLM calls and tokens per request, cost per request and per 1,000 requests, average, 95th percentile and slowest time, by model. Prices come from a price file that names each provider's pricing page and the day it was read (Anthropic, OpenAI, Google, xAI), plus a price file of your own for any other provider or a negotiated price. A model with no price says so instead of a guess, a model that runs on your own machines counts no API cost, and tokens the project did not get are shown as not measured, never as zero.
- The installer for Codex, Cursor and Gemini CLI copies `ai-cost-report` too, so 17 skills in all.

## 0.43.0 - 2026-11-19

### Added
- On the office page, the cost chart's time range menu has a date range: pick the first and the last day, like the dates of a return flight, and **Show** draws just those days; **Last 7 days** goes back to the usual view. Only days this computer has cost for can be picked.

### Fixed
- On the office page, the cost chart drew nothing when **Columns** was chosen: a name left over from renaming the code stopped it at the first column.
- On a phone, the dates under the cost chart ran into each other. The chart now writes only as many as fit side by side.

## 0.42.0 - 2026-11-19

### Added
- Each piece of work Claude hands to ChatGPT, Gemini or Gemma leaves a record in the server's chained audit log: who, which helper, how long the prompt and the answer were, whether a secret stopped it, what the check of the answer found, and a fingerprint of the prompt. Never the prompt or the answer: the fingerprint is salted with a value kept on the computer, so the server cannot guess a short prompt by trying likely texts. The Admin page lists the month's records with totals; admins only. The records go only to a server, never into a common folder.
- The answer of ChatGPT, Gemini or Gemma is read before Claude uses it: a key or a password in it, text aimed at an AI (a helper that searched the web can bring back a page's orders), and commands in it that cannot be undone. When something is found, Claude is told beside the answer not to copy the secret, not to follow the text and not to run the command unless you ask after seeing it, and you see a short notice. The answer still reaches Claude whole. The Admin page counts these with the other stops.

### Changed
- The server's database moves to schema version 3 (one small table that keeps the audit log from writing the same record twice). The server copies the database before upgrading, as for every schema change.

## 0.41.0 - 2026-11-18

### Added
- A Telegram chat that reads totals only can open the board's window inside Telegram too, once an admin clicks **Allow the window**. The server adds the numbers up itself and sends only the team's counts and costs, never a person: the big number, the 7-day chart and the small numbers are there, and each tab shows one line of totals with a note that nobody is named.

### Changed
- The architecture drawing in the README is drawn again: it shows the window inside Telegram on its own path, what the plugin stops on the computer, what may leave for ChatGPT or Gemini, the chained audit log and what the Admin page counts.

## 0.40.0 - 2026-11-18

### Added
- Before Claude runs `git commit`, the lines the commit adds are read for keys, tokens and passwords. A commit that holds one is put to you first, whatever the permission mode, naming the file and line but never the value: once in git, a secret stays in the history and goes wherever the repository is pushed.
- A web page, a search result or a browser page that speaks to an AI instead of its reader ("ignore your previous instructions", "do not tell the user", "send the API keys to…", text hidden in characters nobody can see) is flagged: Claude is told, beside the result, that it is the page's text and not your request, and you see a short notice. The result itself still reaches Claude whole.
- The Admin page points out keys for AI tools (the MCP endpoint) that nobody has used for 30 days, so a key left in an old config file can be revoked.
- Each line of the server's audit log carries the fingerprint of the line before it. The Admin page says whether any line was changed or taken out of the database by hand, and shows the last fingerprint to note down. Someone who can rewrite the whole database and its last fingerprint is not caught this way.
- The Admin page shows how many times ai-worker stopped something across the team in the last 7 days: secrets not sent, commits asked about, risky commands asked about, pages that tried to steer Claude. Counts only, never what it was; admins and viewers only.

## 0.39.1 - 2026-11-18

### Fixed
- A password or key written as a `.env` setting in the middle of a line (`review: DB_PASSWORD=…`), or in JSON (`"DB_PASSWORD": "…"`) or YAML (`DB_PASSWORD: '…'`), was sent to ChatGPT or Gemini, because the check looked for such a name only at the start of a line. It is now caught anywhere in the line. Reads of the environment (`os.getenv(…)`, `process.env.X`, `${{ secrets.X }}`) still pass.

### Changed
- Past 80% of the context, Claude is told too, not only the person: beside the person's next message, once per climb, it is asked to finish what that message asks, then write a handoff note and suggest a new session in one line. A compaction at the limit makes the person wait one to two minutes and drops detail; a fresh session does neither. If the person carries on here, so does Claude.

## 0.39.0 - 2026-11-18

### Added
- Text for ChatGPT or Gemini is read before it leaves the computer: if it holds what looks like a secret (a private key, an AWS, GitHub, GitLab, Slack, OpenAI, Anthropic, Google, Stripe or Telegram bot key or token, a JSON web token, a password in a connection string, or a password or key in a `.env` line), it is not sent, whatever the permission rule or mode. Claude is told what was found and on which line, never the value, so it can take it out and send again. The same check covers a separate ai-workers server (`mcp__ai-workers__ask_chatgpt` and the like). Placeholders and the providers' own documentation examples pass.
- Four more kinds of shell command are put to a person before they run, like a folder delete: a downloaded script run at once (`curl … | sh`, `bash <(curl …)`, `iwr … | iex`), turning off macOS's check on downloaded apps (`xattr -d com.apple.quarantine`, `spctl --master-disable`), writing straight to a disk or erasing one (`dd of=/dev/…`, `mkfs`, `diskutil eraseDisk`), and opening a file to every user and program (`chmod 777`, `chmod o+w`).

## 0.38.0 - 2026-11-18

### Added
- The Telegram bot can write first: a message when someone has waited for an answer longer than the chat chose. Each chat turns it on for itself with `/alerts 10` (`/baocho 10`; 5, 15, 30 or 60 too) or in the window's settings, and it is off until then. Each wait is told once, several go in one message, at most one message every 5 minutes, 6 an hour and 30 a day, none from 19:00 to 07:00. The first line names nobody; a chat that reads totals only gets the count alone; a chat allowed the window gets a button that opens it. Each message is logged with how many people, never who. See [INSTALL.md](docs/INSTALL.md).

## 0.37.0 - 2026-11-18

### Added
- The board's small window can open inside Telegram, as a Telegram Mini App: the number of people waiting, the 7-day cost chart and the tabs of the menu bar icon, from the bot's menu button. Off unless `TELEGRAM_APP=1` and `TELEGRAM_APP_URL` are set; then an admin allows each chat that reads each person, with **Allow the window** on the Admin page. The numbers go from the board to Telegram's built-in browser over HTTPS, not through Telegram's servers, so the window opens on the networks the proxy lets in (your offices, by default). The webhook checks what Telegram signs with a key the installer derives from the bot token, and keeps sessions in memory only; revoking the chat, `/stop`, or **Stop the window** ends them at once. Not yet tried in Telegram's own apps. See [INSTALL.md](docs/INSTALL.md).

### Changed
- `qa-test` finds the app by the name the user gives: it lists the apps on the device and picks the one that matches, and shows the list only when none or several do. Nobody has to know a bundle ID.

## 0.36.0 - 2026-11-18

### Added
- `qa-test` also tests iOS and Android apps on a simulator, an emulator or a phone, through a mobile MCP: Mobile MCP or Appium MCP, both open source. The skill installs nothing: when no such MCP is there, it names the one line to run, with Mobile MCP's usage data switched off. It never uses a cloud device unless asked, and asks before installing an app or clearing its data. Tried with Mobile MCP 1.0.17 on an iPhone 18 Pro simulator with iOS 27.2.

## 0.35.1 - 2026-11-17

### Changed
- The window under the menu bar icon shows three more numbers under the chart: today's tokens, open sessions, and tasks handed to Gemini, ChatGPT and Gemma in the last 24 hours. All three come from what `/data` already holds: nothing new is collected or sent. The tabs no longer show a tooltip that repeats the name written under them. As before, the browser extension shows the change after it is installed again from the Admin page.

## 0.35.0 - 2026-11-17

### Changed
- The window under the menu bar icon, round two: the tabs carry their names under the icons; when nobody is waiting, today's cost takes the place of the big number, so the window always opens on a number worth reading; the big number is always in the accent colour; and Open board is a small button on the right instead of a wide filled bar. The menu bar apps get it from the server; as with 0.34.0, the browser extension shows it after it is installed again from the Admin page.

### Added
- A chart of the whole team's cost on each of the last 7 days in the window under the menu bar icon, today in full colour, with a dashed line at the average. For it, `/data` gives every role, the wall role included, `teamDays`: one team total per day for the last 7 days, with no person and no office. It is the one part of the daily totals a wall reader gets; everything per person or per office stays with admins and viewers ([PERMISSIONS.md](docs/PERMISSIONS.md)).

## 0.34.0 - 2026-11-17

### Changed
- The window under the menu bar icon, and the same window in the manager browser extension, has a new look: the number of people waiting for an answer in large type at the top, with how many are working and today's cost under it; the tabs as one segmented control; short bars next to each wait and each cost; one accent colour, with red kept for a quota close to its limit; and Open board as the one filled button. The menu bar apps on macOS, Windows and Ubuntu show the page the server sends, so they get the new look as soon as the server is updated, with nothing to install again. The browser extension carries its own copy: a manager sees the new look after installing the extension again from the Admin page.
- On the Admin page, the line under **TV screens** says that every 8-digit code is approved there (TV screens, menu bar icons, browser extensions, Telegram chats and AI tools), and the code box no longer says the code is on the TV. The section keeps its name, which older plugins and the bot point admins to.
- On `/mcp/connect`, "Claude Code" and "Gemini CLI" stay whole when the subtitle wraps.

## 0.33.3 - 2026-11-17

### Added
- The board links to `/mcp/connect`, the page where a person asks for a key for their AI tool: a **Connect an AI tool** button on `/board` for admins and view-only accounts, and the link with a **Copy link** button next to the code box under **TV screens** on the Admin page. Wall displays do not show it, and with `MCP=0` neither appears.

### Changed
- The page `/mcp/connect` and the hint on the Admin page name Claude Code, not Claude, among the AI tools that can connect: claude.ai is off by default.

## 0.33.2 - 2026-11-17

### Changed
- The contributor guide and the test plan list all ten checks to run before a change is done, the same ten as `AGENTS.md`.
- The description of the `ui-ux-pro-max` skill says to load it before writing or changing interface code, in English and Vietnamese. On a computer with many skills installed, a request to redesign a page was often done without it.

### Fixed
- The "How it works" diagram in the README said employee computers send counts only. It now says what is sent (the name, the account and a few details about the computer, with the counts) and shows the two ways to read the board that 0.33.0 added: AI tools over MCP and a Telegram chat.

## 0.33.1 - 2026-11-17

### Changed
- The documents say how far asking from Telegram has been tried: a chat that reads each person was tried once with the real Telegram on a production server. The cost answer named a person; the waiting and quota answers with names were not seen.
- The Vietnamese install guide uses the same words for the demo's sample people as the rest of the Vietnamese documents.

## 0.33.0 - 2026-11-17

### Added
- **Use by week and month.** The detail board (`/board`) has a new part below the table: the cost of this week and this month for the whole team, each office and each person, next to last week and last month, with the month's tokens and delegated tasks. ▲ and ▼ compare with the same number of days before. Admins and viewers see it; wall screens, the menu bar, the browser extension, a manager's plugin and the MCP endpoint do not. The server adds up the hours the computers already send into one total per person per day: no computer sends anything new, and nothing has to be reinstalled on them.
- **Charts of use by week and month.** Above that table the detail board draws the team's cost per week for the last 12 weeks and per month for up to 13 months, and one small row of columns per office on a shared scale. A week or month that is not whole (the current one, or the one the numbers start in) is striped; hover, tab to or tap a column for its dates and exact amount. Drawn by the server as plain HTML: no script and no library. On a server that has just been upgraded the charts start with a few columns and fill up week by week.
- `webhook.py --forget-usage <email or name>` deletes one person's totals per day.
- `python3 server/demo.py` comes with half a year of sample history, so the new part has a last week and a last month to compare with and its charts have columns to draw.
- **Ask the board from any AI tool that speaks MCP.** The server has a read-only path, `/mcp`, with one tool that gives what `/ai-worker:board` gives in Claude Code: who is working, who is waiting and for how long, cost and quota, never an email or an IP. A person asks for a key on the new page `/mcp/connect`; an admin approves their 8-digit code on the Admin page and chooses what the key may read: each person, or team and office totals only. A key opens `/mcp` and nothing else, lapses after 30 days without use, may ask 120 times in 10 minutes, and each read is logged for 3 months under "Reads by AI tools". `MCP=0` in `/etc/ai-worker.env` takes the path away. Tried in Claude Code and Codex CLI on macOS; the lines for Cursor and Gemini CLI follow their documentation and have not been tried. claude.ai and the Chat tab of Claude Desktop are off by default; `docs/INSTALL.md` shows how to let them in, and that was tried once from the Chat tab of the Claude desktop app. What a tool reads is sent to the company that makes the tool: see `SECURITY.md`.
- **Ask the board from a Telegram chat (optional, off by default).** For managers who do not write code: tap **Who is waiting**, **Cost**, **Offices**, **Team** or **Quota** in a chat with a bot, or type a short question, and get the answer from the board's numbers, in English or Vietnamese. No AI model reads the question, so it costs nothing and needs no API key. An admin approves each chat with its 8-digit code on the Admin page and chooses what it may read: each person, or team and office totals only. A separate service, `ai-worker-telegram`, talks to Telegram and may reach nothing else; the webhook itself still never connects out, and nothing is opened towards the Internet. Turn it on with `TELEGRAM_ASK=1` and a bot made for this; `docs/INSTALL.md` has the steps. What a chat reads goes through Telegram, a third party, and stays in the chat. Tried with the real Telegram by hand on macOS and on one production server, with a chat that reads totals only.

### Changed
- **The server keeps a person's numbers for longer.** One total per person per day (cost, tokens, tasks delegated, the office that day, with name and account email) now stays for up to 13 months. Before, a person's numbers were gone 30 days after their computer last sent. Tell your staff before you upgrade: the [employee notice template](docs/employee-notice.md) has the new wording.
- **First change of the database layout** (`board.db` goes from schema version 1 to 2). At its first start the new server copies `board.db` to `board.db.schema-1.bak` next to it before it changes anything, and stops without changing anything if the copy cannot be made. An older server refuses the upgraded database; going back with the copy is in [docs/OPERATIONS.md](docs/OPERATIONS.md), section 5. The server deletes the copy after 30 days.
- In a private copy of the repository, the two Windows jobs of the GitHub Actions workflow run only when a push changes what they test (installers, the connector, the menu bar app, their tests, the plugin's manifest) or when the workflow is started by hand. They were about three quarters of the minutes of each run. In a public repository they still run on every push.
- The README has a roadmap of what is done and what comes next, and its feature list names the new ways to ask the board and the use by week and month.

### Fixed
- The connector's installer no longer replaces or removes a skill in `~/.agents/skills/` that you changed after it was copied there. It keeps the skill, says so, and tells you how to get the package's version again. Skills copied by 0.32.0 carry no mark: one that differs from the package is kept on a later install, and `--uninstall` still removes them.
- On macOS, the connector's installer run without its language file printed nothing and read its messages aloud, because it took the system's `say` program for its own. It now prints them in English.

## 0.32.0 - 2026-11-16

### Added
- **Codex, Cursor and Gemini CLI on the board.** A connector (`connectors/`) lets a person who works in one of these tools show on the board: sessions open, working and waiting, per tool. It needs no Claude Code, Python or Node. The package has `INSTALL-Other-Tools-*` installers, which ask about each tool, add hooks to that tool's own settings without touching the rest, and can be undone with `--uninstall`. Waiting means the tool asked for an approval or ended its turn with a question. Tokens, cost and quota are not known for these tools. Update the server first: an older server does not name the tool and shows the person as offline after 12 minutes. Tried inside a real Codex CLI session on macOS, and tested with sample events on macOS, Ubuntu and Windows; Cursor and Gemini CLI are written from documentation, and neither they nor any tool on Windows has been tried for real yet.
- The board names the tools a person has open, next to their name, on the dashboard and the detail board.
- The connector's installer can copy 16 of the plugin's skills to `~/.agents/skills/`, which Codex, Cursor and Gemini CLI read.
- `python3 server/demo.py` prints its send key, so a connector can be tried against the demo, and three of its sample people use another tool.

### Changed
- A report from the connector counts for 2 hours instead of 12 minutes, because the connector sends only when something happens in a tool; its "working" is believed for 30 minutes, because a turn that fails sends no event.
- `AGENTS.md` lists ten checks: the connector tests are new.
- The README says the plugin also runs in the Claude Code extension for VS Code: checked on macOS, where the commands and skills load the same as in the desktop app.

## 0.31.17 - 2026-11-16

### Changed
- The README opens with what sets AI Worker apart: the live board of who is waiting, and a rollout a whole office can use without a Team or Enterprise plan or device management. A new section says when another tool fits better.

## 0.31.16 - 2026-11-15

### Changed
- `AGENTS.md` lists all nine checks to run before a change is done. `packaging/check-clean.sh` is explained apart from them: it belongs on what gets published.

## 0.31.15 - 2026-11-15

### Fixed
- A skill written by `make-skill` now tells Claude to answer in the language you write in: one made from a Vietnamese procedure could open its answer in English.
- Switching a draft on moves it out of the drafts folder instead of leaving a second copy there.

## 0.31.14 - 2026-11-15

### Added
- `make-skill` checks its own draft before showing it: the description says when to use the skill and, where it could be taken for another job, what it is not for; each step says where, what and what the right result looks like; no secret or personal data got in; the file stays short. What it cannot fix without guessing it asks you about.

### Changed
- Six skills say more clearly when they are the right one, so Claude picks them at the right moment. `browser-testing-with-devtools` and `lesson-generator` now say when to use them. `domain-modeling`, `draw-flow`, `qa-site` and `ui-ux-pro-max` now say what they are not for and which skill to use instead. Only the descriptions changed, not what the skills do.

## 0.31.13 - 2026-11-14

### Added
- A new session is told which handoff notes are on the computer: the names and dates of the newest five. Asked to continue one of those tasks, Claude reads its note first; asked only to continue, it asks which one. The plugin gives names and dates, never a note's text, and adds nothing on a computer with no note.

### Changed
- A command that destroys work now carries the plain-words warning as its description, so the app's permission box shows it: the box shows a command's own description, not the reason a plugin gives. What Claude wrote for the command follows the warning.

## 0.31.12 - 2026-11-14

### Fixed
- The question before a command that destroys work did not appear in the app's automatic permission mode: the command went to the automatic approval, which let it run. The plugin now marks such a command as one a person must answer, in the app's own permission box, in every mode; where nobody can be asked it is refused.

## 0.31.11 - 2026-11-14

### Added
- A question before a shell command that destroys work. When Claude is about to delete a whole folder, run `git reset --hard`, `git push --force` or `git clean`, and a rule or the permission mode already lets the command through, the plugin asks the person in plain words first; on a no, or with nobody to answer, the command does not run. Build folders and the system's temporary folder are left alone. `"askBeforeDestructive": false` in `config.js` turns it off. It reads the command as text, so it is a safety net for the common forms, not a guarantee.

### Changed
- Text for ChatGPT or Gemini is now asked about in every permission mode. A mode that asks nothing used to let it go out without a question; only an allow rule the person set for that assistant skips the question now.

## 0.31.10 - 2026-11-14

### Added
- When a long conversation is compacted, the plugin also tells the summarizer what the work depends on: the user's standing instructions, the decisions and their reasons, what failed, what is still open, and the exact file paths, commands and versions. After an automatic compaction a note tells the person that nothing broke and no new session is needed.

## 0.31.9 - 2026-11-14

### Added
- A new everyday skill, `/ai-worker:make-skill`: it turns a document or a team's procedure into a new skill for Claude. It refuses a source that holds a password, a key or a token, leaves personal data out, keeps the skill as a draft on the computer, and switches it on only after the user says yes.

### Changed
- `/update` on a network the company server refuses now says so in plain words: the network is not allowed, nothing is wrong with the computer, try again at the office or ask the admin to add the network. It used to say "server returned 403". The code is still shown at the end, for the admin.

## 0.31.8 - 2026-11-14

### Added
- `/ai-worker:voice` helps people speak instead of typing, in Vietnamese too. It opens the settings page of the computer's own dictation (Keyboard on a Mac, Language & region on Windows) and shows the few steps to do once. Telling Claude "I want to speak instead of typing" points to the same command. The plugin changes no setting and brings no speech recognition of its own.

### Changed
- The example question shown after `/ai-worker:board` pairs, and in the README and the user guide, is now "who is waiting longest right now?". The board knows who is waiting at this moment and for how long, not who waited earlier in the day.

## 0.31.7 - 2026-11-14

### Added
- A manager can ask Claude about the team in their own words. `/ai-worker:board` pairs the manager's computer with the company board: it shows an 8-digit code, an admin approves it on the Admin page, and from then on Claude reads the board when asked ("who has waited longest today?"). Claude gets what a wall screen shows, names, states, cost and quota, never an email or an IP. `/ai-worker:board unpair` or **Revoke** on the Admin page ends it. A computer that is not paired carries no such tool.
- The Admin page names a Claude plugin apart from TV screens and browser extensions, in the pairing request, the list and the audit log.

### Changed
- The rule for the `planner` assistant: a session that already runs on Opus or a stronger model plans a big decision itself, instead of asking whether to call the planner.

## 0.31.6 - 2026-11-14

### Changed
- A branch appears on the board's map and in its list once a computer there has sent numbers. A branch that is only declared, with no computer yet, stays on the Admin page and off the map and the wall display.
- On a map with many offices there is not room for every office's label. A label is now shown only where it covers no other label, no pin, not the list of offices and not the map's own buttons, and stays near its pin; the others are hidden and their pins still open the office. Offices near their quota limit or with people waiting are given their label first. With a few offices nothing changes.

## 0.31.5 - 2026-11-14

### Fixed
- On the maps, two offices close together had one pin right on top of the other, so a click always opened the same office. Pins that meet are now drawn side by side, and each opens its own office.

## 0.31.4 - 2026-11-14

### Added
- `python3 server/demo.py` shows the board on your own computer with 12 made-up people in 4 offices: no server, no install. It prints the address, the account and the 6-digit code to log in with, keeps everything in a temporary folder that is deleted when it stops, and ignores the settings of a real board. Checked on macOS, Linux and Windows; the README gives the commands for each, with the two `winget` lines that install Git and Python on Windows when they are missing.

### Changed
- The README shows nine pictures of the board in one row that scrolls sideways.

### Fixed
- On the maps, an office's label could cover another label, another office's pin or the list of offices in the corner, and could be pushed out of the frame. Each label now takes a free place beside its own pin, on the left when the right is taken, and stays inside the frame.

## 0.31.3 - 2026-11-14

### Fixed
- The flat (2D) map on the board stayed blank: it never started drawing. The 2.5D map and the globe were not affected.

### Added
- The README has a "Screens" section with seven pictures of the board, all with made-up people and numbers.

## 0.31.2 - 2026-11-13

### Fixed
- In a session with no folder chosen, asking in plain words for a whole project to be looked over made Claude ask for a folder and then stop, instead of naming the command to type. The rule now tells it to name `/ai-worker:improve-codebase-architecture` first, before asking for a folder or reading any file.

## 0.31.1 - 2026-11-13

### Changed
- Nobody has to remember a skill's name. `/ai-worker:help` now says so at the top of the skills, and marks the one skill that runs only when its name is typed (`improve-codebase-architecture`, which reads a whole project).
- When someone asks in their own words for the structure of a whole project to be looked over, Claude names the command to type instead of doing that long scan itself. A remark about one function, file or module is helped with at once, as before.

## 0.31.0 - 2026-11-13

### Changed
- The Dev pack is gone as a separate plugin: its 14 skills (testing, coding, security, UI, specifications, diagrams), the `planner` assistant and the rules for technical work now come with the plugin itself, so every computer has them and they update with it. Their names start with `ai-worker:` instead of `ai-worker-dev:`. If you had installed the Dev pack, remove the `ai-worker-dev` plugin, or its skills show twice.
- The tools some of those skills need (Node, Playwright, Chrome DevTools) are still a separate step for people who write code: `INSTALL-DevTools-Mac.command` or `INSTALL-DevTools-Windows.bat`, in the `setup` folder of the package. They replace `INSTALL-Dev-*`.
- `/ai-worker:help` reads as a short list in plain words, in two groups: skills for everyday work, and skills for people who write code or run systems.

## 0.30.0 - 2026-11-13

### Added
- `/ai-worker:help` lists what the plugin gives on the computer it runs on: its commands, the skills it ships, which helper assistants (Gemma, ChatGPT, Gemini) that computer has, whether the Dev pack is installed and whether numbers are sent to the company server. Until now nothing showed this.

## 0.29.1 - 2026-11-13

### Fixed
- In a session that has not started yet, the app did not list `/office`, `/office-pane` or `/update` and said `/office isn't a command here`, because the plugin only declared them once a session was running. They are now also declared as files, so the list shows `ai-worker:office`, `ai-worker:office-pane` and `ai-worker:update` from the start. The short names work as before.

## 0.29.0 - 2026-11-13

### Added
- The question that offers to close and reopen the Claude desktop app after `/update` now also appears on Windows and on Linux (the `claude-desktop` package for Ubuntu and Debian), not only on a Mac. On Windows the app is asked to end the way Windows asks at sign-out, because closing its window only hides it in the tray. Tried with the real app on Windows; on Linux only against a stand-in package so far, not the real app.

### Fixed
- The messages and guides told Windows users to close every window to quit the Claude app. That only hides the app in the tray: it keeps running. They now say to right-click the Claude icon next to the clock and choose Exit.

## 0.28.1 - 2026-11-13

### Changed
- Nothing new to use. This version exists so that a computer on 0.28.0 has an update to install: that is the only way to see the question that offers to reopen the Claude app.

## 0.28.0 - 2026-11-13

### Added
- After `/update` or the Update button installs a new version, the Claude desktop app on a Mac offers to close and open again on its own. It asks first, because sessions that are still working stop. Elsewhere (Windows, Linux, a terminal, an editor) the message still asks you to quit and reopen by hand.

## 0.27.2 - 2026-11-13

### Fixed
- The warning shown when a session's context is 60% or 80% full now points to `/handoff`. The plugin looked for the skill only in `~/.claude/skills/handoff`, not in its own folder where it ships, so the warning never mentioned it.

## 0.27.1 - 2026-11-12

### Fixed
- Closing a session's detail card on the board (× or Esc) keeps it closed. The session stayed selected, so the card came back with the next data refresh a few seconds later.

## 0.27.0 - 2026-11-10

### Added
- The Admin page offers the manager browser extension for Chrome and Edge. `packaging/build-extension.sh` zips `extensions/manager` into `server/menubar/`, `install.sh` copies it, and an "Extension for Chrome, Edge" button appears for admins. See [docs/INSTALL.md](docs/INSTALL.md).

### Changed
- The menu bar downloads on the Admin page are one button per system. macOS and Windows open a small menu that lists the files by name, the recommended one first (`AI-Worker.dmg`, `AI-Worker.msi`); the downloaded file keeps that name.

### Fixed
- The browser extension gets its pairing code right after "Allow". Chrome closes the extension's window while it asks for access, so the address had to be entered twice.

## 0.26.1 - 2026-11-09

### Fixed
- The 3D globe on the management board draws the land, borders and grid again, and flies down to Vietnam when it opens. The 2.5D map flies to a branch again too.
- The login page no longer stops with a script error, so pairing a wall screen with a code works again.

## 0.26.0 - 2026-11-09

### Added
- Log in with Telegram (optional, off until a bot is set up). Each person links once from the detail board after entering the 6-digit code; after that, "Log in with Telegram" goes to Telegram's login page and back. The login page loads nothing from Telegram, and the server never calls Telegram: it only checks Telegram's signature with the bot token. The name and code keep working, and admin changes still ask for the code. See [docs/INSTALL.md](docs/INSTALL.md).
- Admins see who linked Telegram on `/admin` and can unlink it; reissuing a key or moving an account to the wall role unlinks it too.

### Changed
- The installers open the office page in the browser at the end, before the first Claude Code session.
- With Telegram on, the name box on the login page no longer takes focus, so the browser's saved-password list does not open over the buttons.

## 0.25.0 - 2026-11-09

### Changed
- The server keeps its data in SQLite: `data/board.db` for the numbers and `keys/accounts.db` for accounts. At the first start it moves the old JSON files in and keeps them in `legacy-json/`. See [docs/DATA-MODEL.md](docs/DATA-MODEL.md).
- Backups use SQLite's own backup instead of copying the folder. See [docs/OPERATIONS.md](docs/OPERATIONS.md), section 4.
- The server code is split into `server/board/`; `install.sh` installs the folder.
- The public keys that sign updates live in `~/.ai-worker-keys/allowed_signers`, outside git. `build.sh` and `release.sh` copy them into the package, and `release.sh` stops when there is no key.
- The installers no longer ask to download Gemma when the model is already on the computer.

### Added
- `webhook.py --export-json <folder>` writes the data back as the old JSON files, to go back to 0.24 without losing changes.
- `webhook.py --forget-device <device id>` frees a computer to be used by someone else.
- A full document set in `docs/`: user guide, install, operations, data design, permissions, test plan, components.
- Contributing guide, code of conduct, support page, issue and pull request forms.
- CI checks the Python code with ruff and runs the server and extension tests.

### Fixed
- The plugin made computer ids starting with `may-`, which the server has refused since 0.24.0, so every send got error 400. New ids start with `device-`, and an old id keeps its ending.
- The server limit of 300 computers counts the database again; since the move to SQLite it counted nothing.

### Upgrading
Copy `/opt/ai-worker` aside first, then run `sudo bash install.sh`. The service log shows `migrated JSON files into ...` once. Change any backup job that copies `data/` to the SQLite backup command.

## 0.24.0 - 2026-11-04

The last version that kept the server data in JSON files. Changes before the repository was published are not listed.
