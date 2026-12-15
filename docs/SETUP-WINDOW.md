# The staff setup window

Vietnamese: [SETUP-WINDOW.vi.md](SETUP-WINDOW.vi.md).

AI Worker has one setup window for staff, written three times:

| System | File | Toolkit | Runs |
|---|---|---|---|
| macOS | `packaging/macos-installer/main.swift`, with `StepLines.swift` | SwiftUI | `install-steps.sh` inside `Install AI Worker.app` |
| Windows | `packaging/install-window.ps1` | Windows Forms (PowerShell) | `INSTALL-Windows.bat` again, hidden, with `AI_WORKER_STEPS=1` |
| Ubuntu | `packaging/linux-installer/setup-window.py` | Python 3 + GTK 3 | `install-steps.sh` next to it |

The three ask the same questions, show the same pages in the same order, and read the same `@@` lines that the steps print. This page is what they must agree on. A change to one window changes this page first, then the other two.

## One window for all three: the setup shell

The three windows are being replaced, one system at a time, by one: a thin [Tauri](https://tauri.app) shell built in its own public repository, [ai-worker-setup-shell](https://github.com/anhle9x/ai-worker-setup-shell), around pages that live here in `packaging/setup-ui/` (`index.html`, `style.css`, `logic.js`, `app.js`). A change of words or pages needs no new shell.

| Part | Where | What it does |
|---|---|---|
| Shell | ai-worker-setup-shell, pinned by `packaging/setup-shell-lock.json`, fetched by `packaging/fetch-setup-shell.sh` with its SHA-256 checked | the window; runs `install-steps.sh` (`install`, `probe`, `desktop`, `codex`, `cursor`) and the sign-in commands, reads the `@@` lines with its crate `aiw-steps` (the same cases as below), never asks for a password |
| Pages | `packaging/setup-ui/` | the pages of the table below; `logic.js` holds the rules (which pages show, step names, the main button), `app.js` draws them |
| Words | `packaging/setup-strings.vi.json`, copied next to the pages | as below |

Where it is used: macOS, when a shell is pinned. `macos-installer/build.sh` then puts the shell in the app as `Installer` and the pages in `Contents/Resources/ui/`, and keeps the Swift window as `Installer-classic`: `AIW_SETUP_WINDOW=classic` opens it (`open --env AIW_SETUP_WINDOW=classic "Install AI Worker.app"`). With no shell pinned, or `AIW_SETUP_SHELL=none`, the app has the Swift window alone, as before. 

Windows, when a shell is pinned: `packaging/build.sh` puts it in `setup\ai-worker-setup.exe`, with the pages in `setup\ui\` and the version in `setup\version`. `INSTALL-Windows.bat` (double-clicked from the zip, or run by the `.msi` through `setup.cmd`) opens it: double-clicked, its console window then closes; from the `.msi` it waits, since `setup.cmd` cleans up after. The shell runs `setup\install-steps.ps1` for `probe`, `desktop` (winget), `claude-app` and `install`; `install` writes `user.json` and runs `INSTALL-Windows.bat` again with `AI_WORKER_STEPS=1`, which prints the `@@` lines. On Windows a missing Codex does not stop the AI Lead page (the helpers step installs it), Cursor has only its download page, and there is no location page. The older window (`install-window.ps1`) opens instead when the shell or WebView2 is missing, when the shell exits with 9 (it could not open), with `AIW_SETUP_WINDOW=classic`, and in the tests that drive it (`AI_WORKER_WINDOW_AUTO`, `AI_WORKER_ANSWERS_FILE`).

Ubuntu, when shells are pinned: `packaging/build.sh` fetches both chips and puts them only in the `.deb` (kept out of the zip, like the Ubuntu Viewer), as `setup/ai-worker-setup-linux-amd64` and `-arm64`, with the same `setup/ui/`; the `.deb` recommends `libwebkit2gtk-4.1-0` (Ubuntu 24.04 has it, 22.04 gets about 27 MB from apt). `INSTALL-Linux.sh` (the menu entry "Finish AI Worker setup", or run in a Terminal on a desktop) opens the shell for its chip, with `WEBKIT_DISABLE_DMABUF_RENDERER=1` so virtual machines do not draw a blank page; the shell runs `setup/install-steps.sh` as on the Mac. The GTK window (`setup-window.py`) opens instead when the shell, its pages or WebKitGTK 4.1 is missing, when the shell exits with 9 (it could not open) or 127 and above (a library is missing), and with `AI_WORKER_SETUP_WINDOW=classic`. `tests/linux-installer/test-setup-shell.sh` clicks through it under Xvfb in CI.

The old windows go once two releases in a row needed no one to fall back.

## Words

All three windows take their Vietnamese from one file, `packaging/setup-strings.vi.json`: the English text is the key, `{name}` marks a value filled in at run time (`"AI Worker for {lead}": "AI Worker cho {lead}"`). A text with no entry is shown in English.

- Mac: `tx("…")`; `macos-installer/build.sh` copies the file into `Contents/Resources/`.
- Ubuntu: `tx("…")`; `packaging/build.sh` copies it into `setup/`, which the `.deb` carries to `/opt/ai-worker/setup/`.
- Windows: `T '…' @{ name = … }`, and the English text given to `New-Label` / `New-Button`; the file sits next to `install-window.ps1` in `setup/`, so the `.zip` and the `.msi` carry it. It is read when the script is loaded.

`tests/check-i18n.py` checks that every text the three windows show has an entry, that every entry is shown by at least one window, and that an entry keeps the `{names}` of its key. `packaging/check-staff-installers.sh` (Mac `.app`, Ubuntu `.deb`) and `tests/windows/test-msi.ps1` check that the file in each installer is there.

Brand and product names are shown as they are in both languages: Claude Code, Codex, Cursor, ChatGPT, Gemini, Gemma, AI Worker, Tunnel.

## Pages

| # | Page | Shown when | Mac | Windows | Ubuntu |
|---|---|---|---|---|---|
| 1 | Introduction ("Install AI Worker"), the English / Vietnamese switch, the version | always | yes | yes | yes |
| 2 | AI Lead ("Choose the AI Lead"): Claude Code (Recommended), Codex, Cursor, each with a tag (signed in, not signed in, installed, not installed) and a note with buttons for what is missing | always | yes | yes | yes |
| 3 | Account: the Lead's account, the display name | company package (`ASK-NAME`) and no name saved yet | yes | yes | yes |
| 4 | Helper assistants ("Helpers for Lead {lead}"): never the Lead itself; Gemma greyed out on a computer that cannot run it | unless `AI_WORKER_SKIP_HELPERS` | yes | yes (also "Open My sessions when the install is done") | yes |
| 5 | Installation: one row per step, a progress bar, Details (the log) | after Install | yes | yes | yes |
| 6 | Location: turn on Location Services, allow the location app | the steps sent `@@locate` and the install did not fail | yes | no (no location app) | no (no location app) |
| 7 | Done: what was installed, the notes, the sign-ins, Google Chrome missing | after the install | own page | the Installation page changes into it | own page |

The left column lists the pages that will be shown, the current one in bold. The bottom bar: Go Back (not on page 1, not from the Installation page on), then Start on page 1, Install on the last page before Installation, Continue elsewhere, Close on Done.

The AI Lead page lets the person go on only when the chosen Lead is on the computer. Claude chosen but not signed in: a button opens the Claude app (or `claude auth login` in the browser), Later goes on, and the window looks again by itself every 3 seconds.

What each window asks the computer before page 2:

- Mac and Ubuntu: `install-steps.sh probe` prints `key=value` lines: `os`, `claude`, `app`, `account`, `codex`, `codexin`, `codexaccount`, `cursor`, `cursoraccount`, `fullname`, `login`, `askname`, `hasname`, `board`, `devtools`, `skiphelpers`, `locate`, `gemma=weak`.
- Windows: the functions of `ask-name.ps1` (`Find-Claude`, `Signed-In-Email`, `Find-Codex`, `Codex-Email`, `Has-Cursor`, `Full-Name`) and its own Gemma check.

The answers go to the steps as `AI_WORKER_LEAD`, `AI_WORKER_NAME`, `AI_WORKER_CODEX`, `AI_WORKER_GEMMA`, `AI_WORKER_GEMINI`, `AI_WORKER_DEVTOOLS` (and on Windows `AI_WORKER_STEPS=1`).

## The `@@` lines

The steps print ordinary lines for the log and `@@` lines for the window. A line is read like this, in this order:

1. A NUL, a byte order mark and a line end of `\r` are taken off.
2. A line that does not start with `@@` goes to the log, as it is.
3. Otherwise the word after `@@`, up to the first space, is the key (case counts); the rest, without the spaces around it, is the value.
4. A key no window knows: the whole line goes to the log.

| Line | Sent by | What the window keeps |
|---|---|---|
| `@@steps a b c` | `install-steps.sh`, `INSTALL-Windows.bat` | the list of steps, all waiting; it replaces any list before |
| `@@step a` | all step scripts | the running step becomes done; `a` runs. A step not in the list goes in before the first waiting step (at the end when none waits) |
| `@@manual <command>` | `install-steps.sh`, `INSTALL-Windows.bat` (the Claude app but no `claude` command) | one more command to paste; an empty one is left out |
| `@@note <text>` | all step scripts | one more note for the Done page; an empty one is left out |
| `@@codex-login <path>` | `install-steps.sh`, `helpers.ps1` | the Codex command for the ChatGPT sign-in button (Windows starts the sign-in at once) |
| `@@gemini-login <path>` | `helpers.ps1` (Windows only for now) | the agy command for the Gemini sign-in button |
| `@@page <file>` | `install-steps.sh`, `after-install.ps1` | My sessions, opened when the window closes |
| `@@locate <app>` | `install-steps.sh` (Mac, company package with `"locate": true`) | the location app, for the Location page |
| `@@skills <n>` | `install-steps.sh` | the number of skills installed; anything but digits is 0 |
| `@@board <names>` | `install-steps.sh` | the tools now shown on the team board |
| `@@chrome` | `install-deps.sh`, `install-deps.ps1` | Google Chrome is missing: the Done page offers the download |
| `@@done ok\|manual\|fail` | all | how the install ended; any other word is `fail` |

`@@done` closes the list of steps. Only the first `@@done` counts; lines after it are still read. With `ok` or `manual` the running step becomes done and the steps still waiting (they did not run) leave the list. With `fail` the running step becomes failed and the waiting ones stay.

Every window reads every line in the table, so a step script may start sending one on another system without a change to the window. Today some are read but not shown: Windows keeps `@@locate`, `@@skills` and `@@board`, which no Windows step sends yet; Mac and Ubuntu keep `@@gemini-login`, which `helpers.sh` does not send yet; Ubuntu keeps `@@locate` and has no Location page.

When the steps stop without an `@@done` line:

- Mac and Ubuntu: the install did not succeed, whatever the exit code. The running step becomes done with exit code 0, waiting otherwise.
- Windows: exit code 0 is `ok`, any other is `fail`, then as `@@done`.

### Step names on the Installation page

A step with no name here is quick and not shown.

| Step | Mac and Ubuntu | Windows |
|---|---|---|
| `lead` | AI Worker for {lead} | AI Worker for {lead} |
| `skills` | Skills | not sent |
| `helpers` | Helper assistants: {names} | Helper assistants |
| `board` | Show {tools} on the team board | Show the other AI tools on the team board |
| `node`, `playwright`, `chromedevtools` | one row each | not sent |
| `devtools` | not sent | Coding tools: Node.js, MCP Playwright, MCP Chrome DevTools |
| `copy`, `plugin`, `network` | not shown (`name`, `copy`, `network`) | shown |
| `locate` | Install the location app (Mac) | not sent |
| `menubar` | Menu bar app (Share my screen) | not sent |
| `viewer` | Remote support (asks for the admin password) | Remote support (Windows asks for admin rights) |
| `tunnel` | Tunnel and remote support (asks for the admin password) | not sent |

## Tests

```bash
python3 tests/setup-window/run_cases.py
```

The cases in `tests/setup-window/cases/*.json` are lines and the state they must leave: the steps, the notes, the commands, the values and the log. The script runs them through the three readers with no screen: `Model.take` (Ubuntu), `StepLines.swift` built with `swiftc` (Mac), and `Read-StepLine` with `pwsh` (Windows; on Windows also in Windows PowerShell 5, where the window runs). A reader whose tool is not on the computer is skipped and said so; CI runs them all with `--strict`. A new `@@` line or rule gets a case here first.

It also runs `tests/setup-window/check-ui.js` with Node: the rules of `packaging/setup-ui/logic.js`. The shell's own repository runs the same `@@` cases through `aiw-steps` (`cargo test`); its `cases/` folder is a copy of the one here and must stay equal.

The windows themselves are looked at by hand: Mac on a Mac, Ubuntu on an Ubuntu desktop (or GTK Broadway, see `packaging/linux-installer/README.md`), Windows through the pictures `tests/windows/test-install.ps1` keeps in CI.
