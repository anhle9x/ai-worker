[Tiếng Việt](COMPONENTS.vi.md) | English <!-- i18n-allow -->

# Components and versions

Every part of AI Worker, where it runs, what it needs and which version is pinned. Licenses of outside code are in [THIRD-PARTY.md](../THIRD-PARTY.md).

## 1. Parts we build

| Part | Runs on | Language | Version |
|---|---|---|---|
| Plugin (hooks, `/me`, skills) | Staff computers, inside Claude Code | TypeScript | `version` in `.claude-plugin/plugin.json` (now 0.75.4) |
| Team board server (webhook) | Linux server | Python, standard library only; data in SQLite | Same as the plugin release |
| Board page (the diagram in Default, 2.5D or 3D view, and the map of offices in 2D, 2.5D or a 3D globe) | Browser | JavaScript, three.js for the 3D diagram and the 2.5D and 3D maps | Same as the plugin release |
| Menu bar icon | macOS, Windows, Ubuntu | Python (SwiftBar on Mac, Ubuntu), Swift app (`macos-app/`), PowerShell and C# (Windows) | Built by the server for each download |
| Manager browser extension | Chrome, Edge | JavaScript | `version` in `extensions/manager/manifest.json` (now 0.1.0) |
| Receiver in Go (`receiver/`, set up by `server/install-receiver.sh`), optional, for tens of thousands of computers | Linux server, beside the webhook, as a service of its own | Go 1.22 or later, standard library only; built on the packaging computer, so the server needs no Go | Same as the plugin release |
| Telegram bot (`server/telegram_bot.py`), optional | Linux server, as a service of its own | Python, standard library only | Same as the plugin release |
| The board's window inside Telegram (`/tg/app`, `server/static/tg-app.js`), optional | Telegram's built-in browser on a phone or a computer | JavaScript, the menu bar window's own `mini.js`; no script from Telegram | Same as the plugin release |
| Connector for Codex, Cursor and Gemini CLI (`connectors/`) | Staff computers, as a hook inside each tool | sh and PowerShell; its installer also uses `osascript` or Node to merge JSON | Inside the package; updated by running its installer again |
| Meter for AI projects and applications (`skills/ai-cost-report/meter/`), optional | Inside a project a team built, on the machine that runs it | Python 3.8+ (standard library only) and Node 18+ (no package), with TypeScript types; one file each for C#, Go, Java, Rust and C or C++; one more file for apps built with LangChain or LangGraph (Python and Node); any other language by the line format | Same as the plugin release; copied into the project by hand |
| Price file for those reports (`skills/ai-cost-report/prices.json`, copied to `server/board/prices.json`) | Read by the skill and by the server | JSON, prices read from each provider's pricing page with the day | Same as the plugin release |
| Installers | macOS, Windows, Linux | Bash, PowerShell; shared steps in `packaging/install-steps.sh`; one installer per system for staff: a `.dmg` with `Install AI Worker.app` (Swift, `packaging/macos-installer/`), an `.msi` (below) and an Ubuntu `.deb` (`packaging/build.sh`, `packaging/build-plugin-deb.py`); and, with `"locate": true`, the location app (`packaging/locate-mac/`, built once and kept as built) | Inside the package |
| Plugin installer for Windows (`AI-Worker-Plugin.msi`, `packaging/windows-msi/`), handed out by the Admin page | Staff computers on Windows | WiX 5.0.2 around the package's zip and its `.bat` installer; built on GitHub (job `plugin-msi`) | Same as the plugin release; fetched with `packaging/windows-msi/fetch-msi.sh` after each release |

## 2. What each machine needs

| Machine | Needs | Installed by |
|---|---|---|
| Server | Linux with systemd, Python 3.8 or newer with its built-in `sqlite3` module, Caddy or nginx for HTTPS | The admin, by hand; then `server/install.sh` |
| Staff computer | An AI Lead: Claude Code (desktop app or CLI, with a Claude account), Codex or Cursor; the installer can install a missing one | The staff member, or the installer |
| Staff computer, optional helpers | Ollama with a Gemma model, Codex CLI (ChatGPT), Antigravity CLI `agy` (Gemini) | The installer asks |
| Tools for the coding and testing skills | Node.js 20.19 or newer, MCP Playwright, MCP Chrome DevTools; Python, Chrome, ffmpeg when missing | The last step of the staff installer (`setup/install-deps.sh`, `install-deps.ps1`; `winget` on Windows, Homebrew on Mac); off with `"devTools": false` |
| Ubuntu menu bar | `python3`, `python3-gi`, `python3-gi-cairo`, GTK 3, AyatanaAppIndicator3 (or AppIndicator3), WebKit2 4.1 (or 4.0) | `apt`, from the `.deb` dependencies |
| macOS menu bar without the built app | SwiftBar | `install-mac.command`, from Homebrew or its GitHub release |
| Windows menu bar | WebView2 runtime (built into Windows 10 and 11) | Windows |
| A manager using the Telegram bot | Telegram on a phone or a computer; for the window, a network the server lets in | The manager |

## 3. Pinned outside code

| Component | Version | Where |
|---|---|---|
| three.js | r186 | `web/three.js`, `server/static/three.js` |
| qrcode-generator | 2.0.4 | `server/static/qrcode.js` |
| Microsoft WebView2 SDK | 1.0.4314.35 | `server/menubar/webview2/` |
| Natural Earth boundaries | | `server/static/land.json` |
| `stageshow`, `video-shotcraft` (optional downloads) | Pinned commit | `install-deps`, only with `AI_WORKER_WITH_STAGESHOW=y` or `AI_WORKER_WITH_VIDEO=y` |

## 4. Tools used to check the code

| Tool | Version | Used in |
|---|---|---|
| Claude Code CLI (`plugin test`) | 2.1.319 | GitHub Actions, `code-check` |
| ruff | 0.17.4, rules in `ruff.toml` | GitHub Actions, `code-check` |
| Go (`go vet`, `go test` of the receiver; builds it in the `ubuntu` job) | the version in `receiver/go.mod` (1.22) or later | GitHub Actions, `code-check` and `ubuntu` |
| WiX (`wix build` of the two `.msi` files) | 5.0.2 | GitHub Actions, `windows-app` and `plugin-msi` |
| TypeScript (`tsc`) | run locally only | Developer computer |
| GitHub runners | `ubuntu-latest`, `windows-latest` | `.github/workflows/test-install.yml` |

## 5. When to update

- **Server Python:** follows the server's OS updates; the webhook uses no outside package.
- **Pinned outside code:** check the source for security fixes each release; update the version here and in THIRD-PARTY.md together.
- **Claude Code CLI in CI:** raise the pinned version when a new Claude Code changes the plugin format.
