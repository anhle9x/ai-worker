# Mac installer with a window

Vietnamese: [README.vi.md](README.vi.md).

`Install AI Worker.app` installs the AI Worker plugin on a Mac without a Terminal window. It does the same steps as `packaging/INSTALL-Mac.command`, in this order:

1. **Introduction**: what will be installed; a team package also says that only usage numbers go to the team board.
2. **Claude account**: checks the `claude` command, the Claude app and the signed-in account. Without Claude Desktop it offers to install it (`install-desktop.sh`, which checks Anthropic's signature). Not signed in: a button opens the Claude app; going on and signing in later also works.
3. **Your name** (team package only, when `user.json` has no name yet): the full name, and the email only when Claude is not signed in.
4. **Helper assistants**: ChatGPT (Codex CLI, ticked), Gemma (ticked; installed only on a computer strong enough, the same rule as `helpers.sh`), Gemini (not ticked).
5. **Installation**: one line per step, with a progress bar and a **Details** log.
6. **Location** (team package with `"sharing": {"locate": true}` only): installs the location app from `packaging/locate-mac/build/`, then a button opens **System Settings > Privacy & Security > Location Services** (turn it on, and Wi-Fi: it does not need to connect), and **Allow location** runs the app once (`open -W -n <app> --args <file>`) so macOS asks. The screen says whether the province was found, the permission was refused, or no place was found. It can be skipped.
7. **Summary**: done, or the two commands to paste in the Code tab when the Mac has the Claude app but no `claude` command, or the failure with the log open. Buttons: **Sign in to ChatGPT** (runs `codex login`, which opens the browser), **Open the office page**.

The language follows the Mac (Vietnamese or English); `AI_WORKER_LANG=en|vi` overrides it.

## How it is built

`packaging/build.sh` builds the app when it runs on a Mac with `swiftc` (Apple's Command Line Tools: `xcode-select --install`). It puts:

- `Install AI Worker.app` at the top of the zip, next to `INSTALL-Mac.command`;
- the same app alone in `dist/AI-Worker-<version>[-company]-Mac.dmg`.

On Linux (CI) the zip has only `INSTALL-Mac.command`. `AI_WORKER_NO_MAC_APP=1` skips the app on a Mac too.

To build the app alone from a `setup/` folder made by `build.sh`:

```bash
bash packaging/macos-installer/build.sh <setup-folder> <out-folder> [file.dmg]
```

| File | What it does |
|---|---|
| `main.swift` | the window (SwiftUI), for macOS 13 or newer, Apple chip and Intel |
| `install-steps.sh` | the steps, without questions: `probe`, `desktop`, `install`; talks to the window through `@@` lines |
| `vi.json` | the Vietnamese text of the window, keyed by the English text |
| `build.sh` | compiles, puts the plugin inside the app, signs, makes the `.dmg` |

The plugin, `company.json` and `ASK-NAME` go **inside** the app (`Contents/Resources/setup/`) before it is signed. A downloaded app that is not signed with an Apple Developer ID runs from a random read-only folder (App Translocation), so it cannot use a `setup/` folder next to it.

`helpers.sh` takes the window's tick boxes as `AI_WORKER_CODEX`, `AI_WORKER_GEMMA`, `AI_WORKER_GEMINI` and `AI_WORKER_CODEX_LOGIN` (`y` or `n`). Without them it asks in the Terminal as before.

## The location app

`packaging/build.sh` copies the one `.app` in `packaging/locate-mac/build/` into `setup/locate/` when `company.json` has `"locate": true`, with `ditto`, so its signature stays the same: macOS ties the location permission to that signature, and an app signed again would be asked again on every computer. Not built: the package skips it, with a note. The installers copy it under its own name to `~/Library/Application Support/AI Worker/` and remove the download flag. `INSTALL-Mac.command` does the same in the Terminal (Enter shows the Allow box, `n` leaves it for later).

## Signature and Gatekeeper

The app is signed ad-hoc, like the menu bar app. The first time a person opens it, macOS shows "Apple could not verify…". They click **Done**, open **System Settings > Privacy & Security**, scroll down, click **Open Anyway** next to "Install AI Worker", then confirm. Since macOS 15, right-click > Open no longer lets it through.

With an Apple Developer ID, set `SIGN_IDENTITY` before `packaging/build.sh` to sign with it. That alone is not enough to open without the warning: the app (or the `.dmg`) must also be notarized by Apple (`xcrun notarytool submit … --wait`, then `xcrun stapler staple`). This is not done here.

## Tests

```bash
bash tests/macos-installer/test-install-steps.sh
```

It runs `install-steps.sh` with a fake `claude` command and a throwaway HOME: a team install, a second install, a missing name, a failed plugin install, a Mac without the `claude` command, and the location app with the switch on and off. The window itself is checked by hand: build the package on a Mac, open the app, go through every screen.

## Not here yet

- Uninstall: as before, `claude plugin uninstall ai-worker@ai-worker`, `claude plugin marketplace remove ai-worker`, then delete `~/claude-plugins-ai-worker`.
