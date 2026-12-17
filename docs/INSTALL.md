[Tiếng Việt](INSTALL.vi.md) | English <!-- i18n-allow -->

# Install and configure

For the admin who deploys AI Worker: what you need, the first deployment, releasing updates, the data sent, settings and protection. Using it day to day is in [USER-GUIDE.md](USER-GUIDE.md); running the server is in [OPERATIONS.md](OPERATIONS.md).

## What you need

To look at the board before deploying anything, run `python3 server/demo.py` (on Windows: `py server\demo.py`) on your own computer: it shows the board with sample people and needs no server (see the [README](../README.md#quick-start)).

- **A Linux server** with `python3` 3.8 or newer and systemd. The webhook needs no outside libraries.
- **A dedicated subdomain**, for example `aiworker.example.com`, with a DNS `A` record pointing to the server IP.
- **Caddy** (or nginx) on the server for HTTPS. The webhook listens only inside the server; Caddy takes the outside connections.
- **An allow-list of IPs:** the network IPs of the offices. A computer outside the list cannot see the team board, send numbers or download updates, unless an admin lets that computer send from any network ([Sending from outside the office](#sending-from-outside-the-office-chosen-computers)).
- **One signing computer** with `ssh-keygen` to keep the update signing key.

Real addresses, the `INGEST_KEY` and the keys do not go into git. The repo only uses sample addresses such as `https://aiworker.example.com`.

## Which setup for your size

The server counts computers, not people: a laptop, a desktop and a connector for Codex are three, so 300 computers is about 100 to 150 people.

| Computers | What to set up | How far it is checked |
|---|---|---|
| Up to about 300 | Nothing more: the default (`MAX_DEVICES=300`) | The default; measured with 300 computers sending every 10 seconds and 30 boards open: a send p95 5 ms, 10% of one core ([BENCHMARK.md](BENCHMARK.md)) |
| A few hundred to a few thousand | Raise `MAX_DEVICES` in `/etc/ai-worker.env`, then run `install.sh` again. Python alone is still enough. Its memory ceiling is 1 GB by default, and it keeps about 20 to 35 KB a computer in memory (2 to 3.5 GB at 100,000), so past about 20,000 computers also raise `WEBHOOK_MEMORY_MB` | Measured on a Mac only, in one process: up to 10,000 computers a send costs 0.8 ms and the board 154 ms ([BENCHMARK.md, Past 10,000 computers](BENCHMARK.md#past-10000-computers)). Python alone has not been measured on a Linux server: run `tests/load/load_test.py` on yours first |
| Tens of thousands | The optional Go receiver beside the webhook: `sudo sh install-receiver.sh` ([RECEIVER.md](RECEIVER.md)) | Measured on rented Linux machines with fake computers: up to about 40,000 to 50,000 on 4 vCPU and 8 GB. In real use so far: one organisation, a few computers, for a week from late November 2026. Try it with a few computers of your own first ([Trying it with a few computers](RECEIVER.md#trying-it-with-a-few-computers)) |

When the limit is reached, a new computer is refused (`507 device limit reached` in the log, [OPERATIONS.md](OPERATIONS.md)); computers already on the board keep sending.

## First deployment

1. **Install the webhook.** Copy `server/` to the server and run `sudo bash install.sh`. The first time, the script prints the `INGEST_KEY` and creates the first admin account. Details in [`server/README.md`](../server/README.md).
2. **Turn on HTTPS.** Add a Caddy block for the domain with the allow-list of IPs (template: `server/aiworker.caddy`, change it to your domain and IPs), then add `TRUST_PROXY=1` to `/etc/ai-worker.env` and run `install.sh` again.
3. **Make the signing keys**, on the signing computer:
   ```bash
   mkdir -p ~/.ai-worker-keys && chmod 700 ~/.ai-worker-keys
   ssh-keygen -t ed25519 -C ai-worker-main -f ~/.ai-worker-keys/main
   ssh-keygen -t ed25519 -C ai-worker-backup -f ~/.ai-worker-keys/backup
   ```
   Put the two public keys into `~/.ai-worker-keys/allowed_signers`, one per line like `ai-worker ssh-ed25519 AAAA...`. `build.sh` and `release.sh` copy that file into the package; `keys/allowed_signers` in git stays comments only, so the public repository never carries your keys. Private keys do not go to the server or into git; keep the backup one off this computer.
4. **Build the package.** Copy `packaging/company.example.json` to `packaging/company.json` (this file does not go into git), fill in `webhook` and `ingestKey` (and the `viewer` part only for [remote support](#remote-support-with-ai-worker-viewer-optional); left as in the example, it is skipped), then run:
   ```bash
   bash packaging/build.sh packaging/company.json
   ```
   This makes `dist/AI-Worker-<version>-company.zip`. Built on a Mac with Apple's Command Line Tools (`xcode-select --install`), it also makes the Mac installer with a window: `Install AI Worker.app` at the top of the zip, and the same app alone as `dist/AI-Worker-<version>-company-Mac.dmg`. Elsewhere the zip has only `INSTALL-Mac.command`. The same script also makes `dist/AI-Worker-<version>-company-Ubuntu.deb` (the installer in `/opt/ai-worker`, with an app-menu entry **Finish AI Worker setup**). How the Mac app works, its signature and what staff see the first time: [packaging/macos-installer/README.md](../packaging/macos-installer/README.md).

   The staff installer also puts the coding tools (Node.js, MCP Playwright, MCP Chrome DevTools) into the chosen AI Lead by default, as the last step. To turn that off for your team, set `"devTools": false` at the top level of `packaging/company.json` before building.

   To let the board know an office's new IP even when nobody moves with it (a line that changed its IP at night), set `ROUTER_MARK=1` in the server's `ai-worker.env` and run `install.sh` again, after telling staff (the line in brackets in `docs/employee-notice.md`); computers with plugin 0.57.0 or later follow it from their next send, with no new package. `"routerMark": true` inside `"sharing"` does the same from the package, for an older server. Each computer then sends 6 characters from a one-way hash of its router's MAC; the board learns a router once two people or more sent it from an office's named network on two days. Off by default.
   To let the board place a new office by itself, add `"locate": true` inside `"sharing"` before building (the Mac installers then install a small app named AI Worker, open Location Services and let macOS ask once), and set `PLACE_HINT=1` on the server. Macs then send only the province they are in, never the coordinates; two people or more at one new network in one province make a location named after it, marked "found by itself". It needs Wi-Fi on (not connected): a Mac on a cable with Wi-Fi off cannot tell where it is. Build the app once with `bash packaging/locate-mac/build-locate.sh` and keep `packaging/locate-mac/build/`: a rebuilt app is a new app to macOS and every Mac is asked again. This is personal data about where staff are: tell them first.
5. **Employees install.** One installer per system, also offered on the Admin page (**Installers**, tab **Staff computers**) once copied to the server as `server/menubar/AI-Worker-Plugin.dmg` and `AI-Worker-Plugin.deb`, each download logged: on a Mac, send the `.dmg` and they open `Install AI Worker` (a window); on Windows, the `.msi` ([below](#plugin-installer-for-windows-msi)); on Ubuntu, the `.deb` (`sudo apt install ./AI-Worker-<version>-company-Ubuntu.deb` from a Terminal opens the setup window right away, with the same screens as the Mac window; from App Center, use **Finish AI Worker setup** in the app menu. Remote support and Gemma ask for the computer's password in Ubuntu's own box; how the window works: [packaging/linux-installer/README.md](../packaging/linux-installer/README.md)). The unzipped package works too, in a Terminal: `INSTALL-Mac.command`, `INSTALL-Windows.bat`, `bash INSTALL-Linux.sh`. The first choice is the **AI Lead**: Claude Code (recommended), Codex or Cursor; a missing one can be installed from the installer. The email comes from the Lead's account, so there is nothing to type; the display name is filled in from the computer account's full name and can be changed. The package contains the send code, so give it out inside your team only.
   `apt remove ai-worker` removes the installer; the plugin in the home folder stays.
6. **View the team board.** Open the board in a browser: `https://<board domain>` behind your HTTPS proxy (for example `https://aiworker.example.com`). The webhook listens only inside the server, so there is no address to open before the proxy is set up. Sign in with the OTP code. The `/board` page has a Plugin column showing which computers are not on the latest version yet.
7. **Add the Go receiver** (optional; only with tens of thousands of computers, see [Which setup for your size](#which-setup-for-your-size)). An office skips this step.
   - **Before:** a second IP for the server, or another port of the same IP such as 8443; a DNS record for the receiver's sub-domain (for example `ingest.example.com`) when it has a name of its own; a TLS certificate for that name under `/etc`, readable by the account `ai-worker`; the port open in the firewall. On the computer with the repository run `sh packaging/build-receiver.sh`, then copy `server/` to the server again (without Go, take the three files from the project's Releases page on GitHub and put them in `server/receiver-bin/`).
   - **Where:** on the server, in the `server/` folder. **Do:**
     ```bash
     sudo sh install-receiver.sh
     ```
     It asks five questions, each with an answer guessed from the server (Enter takes it), shows the whole and waits for Enter before it changes anything.
   - **Right result:** five lines with ✔, then `✔ The receiver answers on https://<the receiver's sub-domain>:<port>/health`. A line with ✘ says what is missing and the command that fixes it; nothing was changed, so fix it and run the same command again.
   - **After:** no computer sends to the receiver yet. Choosing which do, trying it with a few first, going back and taking it away are in [RECEIVER.md](RECEIVER.md#the-installer). From then on every `sudo bash install.sh` updates the receiver too.

## Commands on an employee's computer

- `/me`: opens the control panel of the sessions on this computer.
- `/me-pane`: opens the 2D view next to the chat box. `/office` and `/office-pane` still work for now as the old names.
- `/ai-worker:update`: checks for a new version and installs it.
- `/ai-worker:board`: the team's numbers from the board, in the chat.
- `/ai-worker:voice`: opens the computer's dictation settings and shows the steps.
- `/ai-worker:share-screen`: only when the server has [Let IT see my screen](#let-it-see-my-screen-optional) on: opens a page in the browser with a 4-digit code to read to IT; view only, you choose what to show.
- `/ai-worker:help`: what the plugin does and its commands.

## Codex, Cursor and Gemini CLI on the board

Someone who works in Codex, Cursor or Gemini CLI can show on the same board, with or without Claude Code on their computer. A small connector (`connectors/`) does it: a hook that each tool runs when a session starts, a prompt is sent, the tool asks for an approval, a turn ends and the session closes.

**Install on one computer.** The staff installers do it by themselves: Codex and Cursor found on the computer are connected to the board with the team package, with no question (the Done screen says so, and how to turn it off). Pick Codex or Cursor as the AI Lead and the installer also copies the portable skills to `~/.agents/skills`. To run only the connector, from the plugin folder: `bash ai-worker/connectors/install.sh` (Windows: `connectors\install.ps1`). Without a team board, `--skills-only` (Windows `-SkillsOnly`) copies only the skills.

From a copy of this repository instead of a package: `bash connectors/install.sh --server https://aiworker.example.com` (Windows: `powershell -ExecutionPolicy Bypass -File connectors\install.ps1 -Server https://aiworker.example.com`); it asks for the send key.

The connector installer asks about each tool it finds on the computer (the staff installers answer for you). It adds its hooks to that tool's own settings (`~/.codex/hooks.json` or `config.toml`, `~/.cursor/hooks.json`, `~/.gemini/settings.json`) and leaves everything else in them alone; a copy of the file as it was is kept next to it, ending in `.ai-worker-backup`. A settings file it cannot read as plain JSON is not changed: the installer prints the hooks to add by hand. It uses the name and email the plugin already has on that computer, so one person stays one row on the board. When asked, it also copies the plugin's portable skills to `~/.agents/skills/`, the folder all three tools read; `make-skill`, `improve-codebase-architecture` and `session-retro` lean on Claude Code and are not copied. A skill you changed after it was copied is yours: a later run does not replace it and `--uninstall` does not remove it, and the installer says so. To get the package's version again, delete that skill's folder and run the installer.

**Codex asks once.** Codex runs a hook only after its owner has looked at it: open Codex, type `/hooks`, and trust the seven hooks whose command ends in `ai-worker-hook.sh`. Cursor and Gemini CLI pick the hooks up at their next start.

**Check and remove.** `bash ~/.local/share/ai-worker/connector/install.sh --status` shows what is installed and what the board last answered; the same command with `--uninstall` takes the hooks, the skills and the connector's folder out again. On Windows: `powershell -ExecutionPolicy Bypass -File "$env:USERPROFILE\.local\share\ai-worker\connector\install.ps1" -Status` or `-Uninstall`.

**What the board shows for these tools:** sessions open, working and waiting, per tool. Waiting means the tool asked for an approval, or ended its turn with a question. Tokens, cost, quota and model are not known for them and show as a dash.

**Limits to know:**

- The connector sends only when something happens in a tool. A session with no event for 2 hours is no longer counted, and a tool closed without its end event (a closed laptop lid, a killed terminal) can stay on the board for up to 2 hours. A turn that ends in an error sends no event: that session shows as working until its next event, for 30 minutes at most.
- Each computer with the connector counts as one more device for the limits in [ARCHITECTURE.md](ARCHITECTURE.md): 300 devices in all, 10 new ones per IP per day. An office behind one shared public IP that installs it for many people on one day will see some computers refused until the next day.
- The connector does not update itself: after a new version of AI Worker, run the installer again.
- The server must be this version or newer. An older server accepts the report but shows the person as offline after 12 minutes and does not name the tool.
- **How far it is tested.** The hook and the installer pass their tests with sample events and a temporary home folder on macOS, on Ubuntu and on Windows (the last two on GitHub's test machines); in a real Codex CLI 0.164.0 session on macOS the start, prompt, stop and end hooks ran, a question from Codex showed on a sample board as waiting, and cutting a turn short with Esc was seen to send `Interrupt` and no `Stop`, after which the session showed as idle; the approval and tool hooks have not been seen in a real session yet. Cursor and Gemini CLI are written from their documentation and have not been tried inside the real tools, and no real tool has been tried on Windows or Linux yet. On Windows each hook costs the start of PowerShell, about half a second on the test machine. If you try one, please tell us what you see.

The report format, for writing a connector for another tool: [connectors/README.md](../connectors/README.md).

## Ask the board from an AI tool (MCP)

The server has an MCP endpoint at `/mcp`. MCP (Model Context Protocol) is the common way an AI tool calls a tool on another server. With a key, an AI tool such as Claude Code, Codex CLI, Cursor or Gemini CLI can answer "who is waiting longest right now?" from the board's numbers, the way `/ai-worker:board` does in Claude Code. The endpoint only reads, and it gives what a wall screen gets: names, states, cost and quota, never an email, an IP or a device id.

**It is on, and it gives nothing out until an admin approves a key.** To take the endpoint and its pages away, add `MCP=0` to `/etc/ai-worker.env` and restart the service.

**Getting a key.**

1. The person opens `https://aiworker.example.com/mcp/connect` in a browser on your organisation's network and clicks **Get a code**. The page shows an 8-digit code. Admins and view-only accounts reach this page from the **Connect an AI tool** button on `/board`, and the Admin page shows the link with a **Copy link** button under **Paired devices and keys**.
2. An admin opens `/admin`, goes to **Paired devices and keys**, types the code and clicks **View request**. The card says it is a key for an AI tool. The admin chooses what the key may read (team and office totals only, or each person too), names the key and clicks **Approve**.
3. The person's page then shows the key once, with the line to paste into each tool. Approve only a code the person read to you themselves: the code says nothing about who is asking.

**What to know about a key.**

- It works on `/mcp` only, and no other key works there: not a TV's, an extension's or a plugin's, nor the send key.
- The server stores a hash of it, never the key. The Admin page shows its first characters, what it reads and when it was last used, and **Revoke key** stops it at once. A key that is lost cannot be shown again: revoke it and ask for a new one.
- It lapses after 30 days without use, and after 1 year at most.
- One key may ask 120 times in 10 minutes. At most 50 keys.
- Each read is logged for 3 months and shown on the Admin page under **Reads by AI tools and Telegram chats**: which key, which tool, from which IP. The question itself never reaches the server.
- What the tool reads is sent to the company that makes the tool, as part of the person's question. A key that reads totals only keeps people's names out of that.

**Tried so far.** In the real tools, on macOS: Claude Code 2.1.318 and Codex CLI 0.164.0 each read the board and answered from it. Claude Code spoke protocol revision 2026-07-28 and, when told to, the older handshake that opens with `initialize`; Codex spoke revision 2025-06-18. A key that reads totals only was tried with Claude Code: it said that each person's numbers exist but its key may not read them. The `claude mcp add` and `codex mcp add` lines the page gives were run as written. Cursor and Gemini CLI have not been tried in the real tools yet, and no tool has been tried on Windows or Linux; those lines follow each tool's documentation. The Chat tab of the Claude desktop app was tried as well, through a claude.ai connector: see the next section.

### claude.ai and the Chat tab of Claude Desktop: off by default

The Caddy template (`server/aiworker.caddy`) lets only your networks in, and that covers `/mcp`: an AI tool reaches it only from a computer on those networks. claude.ai, the Chat tab of Claude Desktop and the Claude mobile app are different. They connect from Anthropic's servers, not from the person's computer, and they need the address to answer on the public Internet on port 443 ([Anthropic's help page on custom connectors](https://support.claude.com/en/articles/11175166-getting-started-with-custom-connectors-using-remote-mcp)). So they are refused unless you open that door yourself.

To open it for `/mcp` and nothing else, replace the lines `@outside not remote_ip ...`, `header @outside ...` and `respond @outside ...` in the Caddy block with:

```
	# your networks reach everything; Anthropic's outbound addresses reach /mcp and nothing else
	@outside {
		not remote_ip 203.0.113.0/24 198.51.100.0/24
		not {
			remote_ip 160.79.104.0/21 153.61.208.0/20
			path /mcp
		}
	}
	respond @outside "Forbidden" 403
```

Then run `caddy validate` on the file and `sudo systemctl reload caddy`. If you opened `/ingest` and `/releases/` for chosen computers ([Sending from outside the office](#sending-from-outside-the-office-chosen-computers)), keep that `not { path ... header ... }` block inside `@outside` as well, and its `@away` lines. If your file names the matcher something other than `@outside`, keep your name. To close the door again, put the two lines back and reload.

The two ranges in the block are Anthropic's outbound IPv4 addresses as published on [platform.claude.com/docs/en/api/ip-addresses](https://platform.claude.com/docs/en/api/ip-addresses), read on 2026-11-16. Read that page yourself before you use them, and again from time to time: the ranges can change.

Before you open it:

- **`/mcp` then takes connections from outside the office.** Anyone on claude.ai who types your address arrives from those same Anthropic addresses, so the key is the only thing between them and the numbers. Every other path stays closed, `/mcp/connect` included: a key is still asked for from inside your networks.
- **In claude.ai:** Customize > Connectors > Add custom connector, and the address `https://aiworker.example.com/mcp`. Claude first marks "Sign in now" as detected, because the board answers that it wants a key: choose **No sign-in** instead. Under **Request headers** add the header `authorization` with the value `Bearer`, a space, and the key. Leave the transport on **Streamable HTTP**.
- **Claude may call the tool without asking.** The connector's page lists the board's tool as read-only with "Needs approval", and says that this setting applies in Manual mode. In the test Claude called the tool with no question. What the tool reads is decided by the key alone, so approve a key that reads totals only unless people's names are meant to go out.
- **The log shows Anthropic's address, not the person's,** and the key's row gets a line saying it was used from a new IP.
- **Tried once, on 2026-11-17, from the Chat tab of the Claude desktop app,** against a board behind Caddy 2.6.2 with the block above and a key that reads totals only: the connector was added, and Claude answered from the board's numbers. Three things were seen. The first attempt to add the connector said the address could not be reached and the second went through; the reason was not found. Claude also asked three `/.well-known/oauth-...` paths, which this block keeps closed (403), and that did not stop it. Request headers were offered on the account used. claude.ai in a browser and the mobile app use the same connector and were not tried.

## AI projects and applications (optional)

A project or application your team built can send what its `ai-cost-report` meter measures (times and tokens per turn, never a question or an answer) to the board, where admins and viewers read and download the report. Off until you turn it on.

1. **Where:** the server, as root. **Do:** add `AI_PROJECTS=1` to `/etc/ai-worker.env`, then `sudo systemctl restart ai-worker-webhook`. **Right result:** the Admin page has a section **AI projects and applications**, and `/board` a link to `/projects`.
2. **Where:** the Admin page. **Do:** type the project's name, click **Make a key**, enter your OTP code. **Right result:** two lines, `AI_METER_URL=…/projects/ingest` and `AI_METER_KEY=prj_…`, shown once.
3. **Where:** the project's own server (never a web page or a phone app). **Do:** put those two lines in its environment, next to the meter from `skills/ai-cost-report/meter/`. **Right result:** after a few requests, the project shows on `/projects`.
4. **A project on a cloud server:** its requests come from outside your networks, so the proxy refuses them. In `aiworker.caddy`, use the commented block that lets one IP reach `/projects/ingest` only, put the project's IP in it, and run `sudo systemctl reload caddy`.

What the project's developers do: [AI-PROJECTS.md](AI-PROJECTS.md).

Prices come from `server/board/prices.json`, a copy of the skill's price file that ships with each release. For a provider it does not have, a negotiated price, or a model on your own machine, paste a price file of your own under **Prices of your own** on the Admin page.

## Sending from outside the office (chosen computers)

By default only your office networks reach the server, so a laptop at home or on 4G neither sends numbers nor gets `/update`. You can let chosen computers do both from any network, and keep every other computer to the office:

- From outside the office, Caddy lets through only a request to `/ingest` or `/releases/` that carries a computer's own key (`awd1.`). The shared send code in the install package sends nothing from outside.
- The server then takes it only from a computer an admin let send from any network on the Admin page. Every other computer gets 403, and keeps its own key.
- The board's pages, login, `/mcp` and the rest stay office-only, with OTP as before.

A computer gets its own key at its first send from the office, so each computer you want to let must have sent from the office once, with a plugin newer than 0.50.6 for `/update`. Do the steps in this order: at no step is the server open wider than you want.

1. **Back up** the database folders and the Caddy file, for example `sudo cp -a /opt/ai-worker/data /opt/ai-worker/data.bak` and `sudo cp /etc/caddy/aiworker.caddy /etc/caddy/aiworker.caddy.bak`. A newer version may take the database to a newer schema (version 8 since 0.50.19), and an older server refuses the upgraded file.
2. **Install the new server version** as usual, with `OFFICE_NETS` still empty: nothing changes yet.
3. **Tell the server the office networks.** Add `OFFICE_NETS=` with exactly the ranges of `remote_ip` in the Caddy block, separated by commas, to `/etc/ai-worker.env` (IPv6 ranges too, if the domain has an AAAA record), then `sudo systemctl restart ai-worker-webhook`. Caddy is still closed, so every request still comes from the office. Open the Admin page from the office: under **Computers and their keys** there must be no warning that your address counts as outside. If there is, the two lists differ: fix them before going on.
4. **Let the computers.** On the Admin page, **Computers and their keys**, press **Any network** on the row of each chosen computer and type the OTP again. Each change goes into the Admin log.
5. **Open Caddy.** In the Caddy block, replace the lines `@outside not remote_ip ...`, `header @outside ...` and `respond @outside ...` with the commented block in `server/aiworker.caddy` that starts with `# @outside {` and has `header Authorization "Bearer awd1.*"`, with your own ranges in both `remote_ip` lines. Run `caddy validate --config /etc/caddy/Caddyfile`, then `sudo systemctl reload caddy`.
6. **Check from outside**, on a phone's 4G for example: `curl -s -o /dev/null -w '%{http_code}\n' https://aiworker.example.com/` answers `403`, and so does `curl -s -o /dev/null -w '%{http_code}\n' -H 'Authorization: Bearer <send code>' https://aiworker.example.com/releases/latest.json`. On the chosen computer, away from the office, `/update` answers and the board shows it sending.

To close again: put the two old Caddy lines back and `sudo systemctl reload caddy`; empty `OFFICE_NETS` only after that. To take one computer back, press **Office only** on its row.

Before you open it:

- **A lost or stolen computer:** press **Block sending**, not **Let back**. Blocking takes the right to send from outside away too; letting a computer back makes its old key good again, though no longer from outside.
- **Home addresses show on the board.** The board keeps the last addresses each computer sent from, and admins see them. Tell the person before you let their computer.
- **A key lasts 90 days without a send.** A computer off for longer, or every computer after `--rotate-device-secret --drop-old`, has to send from the office once again.
- **A CDN or another proxy in front of Caddy** (Cloudflare, for example) makes every request look like it comes from the CDN, so every computer counts as outside. This setup is not for that case.
- **With the Go receiver** (`RECEIVER=1`, [RECEIVER.md](RECEIVER.md)) the receiver does not check this list itself. With `OFFICE_NETS` set (or `TRUST_PROXY` with Caddy in front), a computer kept **Office only** is never told the receiver's address and keeps sending to the webhook, which checks the list; only a computer let send from **Any network** goes to the receiver.

## The Admin page from a phone away from the office (optional)

On 4G or at home, the phone of an admin comes from an IP that is not on Caddy's list, so the board and `/admin` answer *Forbidden*. Do not open `/login` and `/admin` to the Internet for this: the login is a name and a 6-digit code, with no password, and the code is tried at most 20 times per account in 15 minutes. Someone who knows an account's name could guess its code from many addresses over the months, and could also lock that account out on purpose, wherever its owner is. Give that one phone a private way in instead: a tunnel from the phone to the server (Tunnel), which Caddy lets in like an office.

**What it changes.** The server gets a small network of its own for the tunnel (`10.99.0.1`, the phone `10.99.0.2`, each device added later `10.99.0.3`, `10.99.0.4` and so on) and one open UDP port, 51820. The tunnel answers nothing to a packet without the right key. On the phone, only traffic to the server's IP goes through the tunnel; everything else stays on the phone's network. The board still asks for the name and code. The server's end of the tunnel is AI Worker's own program, `aiw-tunnel server` (the same program as the computers' tunnel), run by the service `ai-worker-tunnel-server` as a user of its own that keeps only the right to change the network (`CAP_NET_ADMIN`) and reads only `/etc/ai-worker-tunnel-server/` and the board's list. Its card is `aiws0`.

**The program.** It travels with `server/` in `server/tunnel-bin/`: on the computer that copies `server/` to the server, `sh packaging/build-tunnel-server.sh` builds it for `amd64` and `arm64` with its `SHA256SUMS` (needs Go 1.24 or later there). Without Go, take `aiw-tunnel-linux-amd64` (or `-arm64`) and `aiw-tunnel-SHA256SUMS` of your version from the project's Releases page on GitHub and put them in `server/tunnel-bin/`, the second one named `SHA256SUMS`, as for the Go receiver ([RECEIVER.md](RECEIVER.md), section 5). Each `sudo bash install.sh` then puts the program of that copy in place and restarts the tunnel only when it changed.

1. **On the phone,** install the **WireGuard** app (Google Play or the App Store, by WireGuard Development Team).
2. **On the server,** in the `server/` folder, with the IP the board's name points to (`dig +short aiworker.example.com`):
   ```bash
   sudo bash tunnel-server.sh 203.0.113.10
   ```
   It stops with nothing changed when that IP is not on the machine (a server behind NAT, which it does not handle), when `/etc/ai-worker-tunnel-server/server.conf` exists, when `10.99.0.0/24` is taken, when the program is not in `server/tunnel-bin/`, or when the server still runs the tunnel set up before 0.71.0 (see below). Otherwise it installs `qrencode` if needed, makes the keys, opens 51820/udp in ufw when ufw runs, starts `ai-worker-tunnel-server` and shows a QR code. In the app, tap **+**, **Scan from QR code**, scan it and name the tunnel; then press Enter, and the script shreds the keys it kept. Do not photograph or send that QR code: it holds the phone's key. If your provider has a firewall of its own in front of the server, open UDP 51820 there too.
3. **Check the tunnel.** Turn the tunnel on in the app, on 4G, then on the server run `sudo bash tunnel-server.sh --status`. Correct result: the phone's line says `last handshake 5s ago` or so. `never` means the phone's packets do not arrive: a firewall in front of the server, most likely.
4. **Let the phone past Caddy.** Copy the file (`sudo cp /etc/caddy/aiworker.caddy /etc/caddy/aiworker.caddy.bak-tunnel`), add `10.99.0.2` at the end of the `not remote_ip` line of `@outside`, run `sudo caddy validate --config /etc/caddy/Caddyfile` and `sudo systemctl reload caddy`. Do not add it to `@away`: the phone then still counts as outside the office, the Admin page says so, and the board's window inside Telegram follows the chat's own **Any network** or **Office only** ([Opening the window from outside your offices](#opening-the-window-from-outside-your-offices)).
5. **Try it on 4G.** Tunnel on: the board's address shows the login, and `/admin` works with your code. Tunnel off: *Forbidden*.

**One more device** (a second admin's phone, your own laptop), once the tunnel runs. On the server, in the `server/` folder, with a short name for the device and the same IP:

- **A phone:** `sudo bash tunnel-server.sh --add phone-an 203.0.113.10`. The script makes the phone's keys and shows a QR code, as in step 2.
- **A computer** whose tunnel app makes its own key (the same app as on the phone, on macOS: **+**, **Add Empty Tunnel…**, which shows the tunnel's **Public key**): `sudo bash tunnel-server.sh --add mac-an 203.0.113.10 --key`, then paste that public key when asked and press Enter. Copy and paste it, do not type it: the script refuses anything that is not 44 characters ending in one `=`, since a key typed by hand once had an `l` for a `1` and an extra `=`. It prints the lines to add to the tunnel in the app: an `Address` line under `[Interface]`, below the app's own `PrivateKey`, and a `[Peer]` block. The computer's private key never leaves it.

- **A Mac with the AI Worker Tunnel package** (instead of that app; switched on and off from the AI Worker icon in the menu bar, and it follows the Mac when the network changes): on the Admin page, **Installers** section, tab **Admins and managers** > **Download for macOS** > **AI-Worker-tunnel.pkg (Tunnel)**. The line shows only when the server has `server/menubar/AI-Worker-tunnel.pkg` (built with `packaging/tunnel/build-pkg.sh`). Open the package on the Mac, click **Install** and type the Mac's password; the package is not signed, so if macOS blocks it the first time, click **Open Anyway** in **System Settings > Privacy & Security**. Once installed, hold **Option** and click the AI Worker icon with the right button (without Option the menu offers only **Enter Tunnel code**), choose **Copy public key**, then on the server run `sudo bash tunnel-server.sh --add mac-an 203.0.113.10 --key` and paste that key. Copy the lines the script prints (the `Address` line and the `[Peer]` block), then in the menu choose **Paste server settings**; after the Caddy step below, click **Tunnel** to turn it on. The private key is made by the service on the Mac and never leaves it; the pasted text gives only the `Address` line and the `[Peer]` block, and is refused when it holds a private key or `AllowedIPs` that is not one `/32` address. The menu lines need the AI Worker app 1.4 or newer. To remove it: `sudo bash "/Library/Application Support/AI Worker Tunnel/uninstall.sh"` (add `--purge` to shred the key too).

Each way the device gets the lowest free address from `10.99.0.3` to `10.99.0.127`, skipping any address already in the list, devices written in by hand included. Its block goes into `/etc/ai-worker-tunnel-server/devices.conf` with a `# name` line; the file is checked by the service's own reader before it replaces the old one, and the running tunnel takes it within seconds without a restart, so the devices already in keep their tunnel. The script refuses, with nothing changed, a name already in the file, a key already in the tunnel (a device's or a board computer's), the server's own key, and a Tunnel server that is not running. It does not touch Caddy: as in step 4, add the new address (the script's last line names it) to the `not remote_ip` line of `@outside`, not to `@away`, then validate and reload.

**Tunnel without a command for each computer** (for admins and managers: a Mac with the menu bar installer AI-Worker.pkg, or Ubuntu with `ai-worker_<amd64|arm64>.deb`, which carry the tunnel; tunnel 0.2.0 or newer, with the AI Worker icon and its Tunnel lines; not Windows yet). The Tunnel server also reads the board's list of computers (`/opt/ai-worker/data/tunnel/peers`, written by the board, mounted read-only into the service): it takes only `10.99.0.128` to `.254`, one `/32` each, at most 64 lines, and keeps the computers it had when a single line is wrong; a key that is the server's own or an admin device's is skipped. Its state for the board (key, port, last handshakes, never a private key) is in `/run/ai-worker-tunnel-server/status`. Once in Caddy: replace the single `10.99.0.x` addresses on the `not remote_ip` line of `@outside` with the whole range `10.99.0.0/24` (still not in `@away`), validate and reload. Only a computer whose key was let in gets an address in that range, so from then on revoking a computer is enough, with no Caddy change. To add a computer:

1. On that computer, install the AI Worker menu bar app and pair it with the account of the admin or manager who uses it. Its installer includes Tunnel, switched off: **AI-Worker.pkg** on a Mac (Admin page, **Installers** section, tab **Admins and managers** > **Download for macOS**; it asks for the Mac login password once), or **ai-worker_amd64.deb** (or `_arm64`) on Ubuntu (**Download for Ubuntu**), installed with `sudo apt install ./ai-worker_amd64.deb`; it replaces a separate `ai-worker-tunnel` package already there and keeps its key. On Ubuntu only people in the `sudo` group can turn it on and off. Staff computers get it only from the Windows installer, below.
2. At the office, on the Admin page, **Paired devices and keys**, find the computer's row under **Computers of admins and managers**, click **Turn Tunnel on** and type your 6-digit code again. The server makes a one-time invite that ends after 15 minutes.
3. Within a minute the app on that computer takes the invite, its tunnel service sends only its public key with it to `/tunnel/enroll`, gets its address back and turns on. The app says "This computer joined" and the row shows "Tunnel on, last connected …" with a **Turn Tunnel off** button. If it does not, choose **Enter Tunnel code** in its menu and paste the code the Admin page shows. When the server stops answering for 3 minutes (no network, or its key was taken out), Tunnel turns itself off and the menu says "Turned off by itself at …: lost the connection to the server": turn it on again once the network is back, and if it still fails, ask an admin to click **Turn Tunnel on** on that computer's row again. A computer paired again under a new row keeps its old Tunnel key, and the Admin page lists that key as "still in Tunnel but no longer paired" with its last connection; when it connected in the last 10 minutes the line is yellow and says a computer still uses it, so check which one before turning it off.

Each invite, join and turn-off goes into the audit log and to every Telegram chat of an admin, so an admin account taken over that adds a computer is seen by the other admins at once. Any paired menu bar computer can be invited, an admin's or a manager's, never a TV screen; a manager reaches the board through it, and the Admin page stays for admins. At most 64 computers in all, up to 63 of them staff computers (`MAX_DEVICES` in `server/board/tunnel.py`, the same ceiling the Tunnel server holds); click **Turn Tunnel off** on its row (or **Unpair** it, which turns Tunnel off too, as does deleting or demoting its account or ending its sessions) and it leaves the tunnel within seconds. `/tunnel/enroll` sits behind Caddy's office gate like the rest of the board, so by default a computer is added only from the office.

**Tunnel on a staff computer (Windows).** A staff computer away from the office can send its numbers through Tunnel, so it does not need the office network, and an admin can help on it with the Viewer. On the Admin page, **Installers**, **Plugin for staff computers**, click **Download for Windows**, type who the computer is for, click **Download** and type your 6-digit code again (when Tunnel is not set up on the server, the button gives the plain `.msi`). The server makes a key pair for that one computer, keeps only the public half, gives it the next free address from `10.99.0.192` to `.254` (63 computers, apart from the admins' and managers' `.128` to `.191`) and writes the private key, the address and the server's key into that one `.msi`, so send the file only to that person. Installing it asks for the computer's admin password once (the same prompt as the Viewer); a service `AIWorkerTunnel` (LocalSystem) then holds the key in `C:\ProgramData\AIWorkerTunnel`, readable only by SYSTEM and Administrators, and Tunnel is on at once. Tunnel stays on, so an admin can always reach the computer with the Viewer: the AI Worker icon next to the clock shows **Tunnel** with "Connected at …" under it, and the person cannot turn it off (the item only turns it back on when it is off); when the server stops answering for a while, Tunnel is taken down and tried again every 10 seconds. Turning it off and setting it up again stay with admins. In **Computers and their keys** each such computer shows its Tunnel address, who made its installer and when it last connected, on its own row (from its first send through Tunnel; an installer not used yet is a line under the table, with **Cancel installer**); **Turn Tunnel off** on the row, **Block sending** or deleting the computer takes it out of the tunnel within seconds. Removing AI Worker from the computer (Settings > Apps) does the same by itself: before Tunnel goes, it tells the board through Tunnel (`POST /ingest/leave`, answered only for a staff address and only for its own place), so an old copy of its `.msi` no longer works; with Tunnel off or no network at that moment, turn it off on the Admin page. A staff address never counts as outside the office on the board, even though Caddy marks the whole tunnel with `@away`. Each download goes into the audit log and to every Telegram chat of an admin. The installer needs `server/menubar/AI-Worker-Plugin.msi` built with Tunnel (`build-msi.ps1 -Tunnel <folder from packaging/tunnel/build-windows.sh>`, as the CI does), and the Tunnel program on the server 0.4.0 or newer (the one in `server/tunnel-bin/`), which takes up to 64 computers from the board.

**Tunnel on a staff Mac or Ubuntu computer.** The same, with **Download for macOS** or **Download for Ubuntu (.deb)**: type who the computer is for, then your 6-digit code. The Mac file is `AI-Worker-Plugin-Mac.zip` with `Install AI Worker` inside: the server writes that computer's lines into a file of fixed size in the app and updates the two hashes of the app's own ad hoc signature that cover it, so macOS still finds the app intact (with a Developer ID signature this cannot work, and the server answers 404). The installer asks for the Mac's admin password once, for Tunnel and the Viewer together, before it checks the connection: the program, `uninstall.sh` and the lines go to `/Library/Application Support/AI Worker Tunnel` (the lines readable by root only), the service `com.ai-worker.tunnel` starts, Tunnel is on, and the menu bar app shows **Tunnel** and only turns it back on. The Ubuntu file is the staff `.deb` with the Tunnel service of `ai-worker-tunnel` for both chips and the lines in `/var/lib/ai-worker-tunnel` (root only); apt starts it before the setup window opens, and the icon shows it the same way. On both, the service's socket lets every account in for `on` and `status` only. To remove: on Ubuntu `sudo apt remove ai-worker` tells the board first (`POST /ingest/leave` through Tunnel), then stops Tunnel and takes the key away; on a Mac `sudo bash "/Library/Application Support/AI Worker Tunnel/uninstall.sh" --purge` does the same for Tunnel. The server needs `server/menubar/AI-Worker-Plugin-Mac.zip` (made next to the `.dmg` by `packaging/build.sh` with a company package, when Go is installed) and, for Ubuntu, `AI-Worker-Plugin.deb` with `ai-worker-tunnel_amd64.deb` and `ai-worker-tunnel_arm64.deb` (`packaging/tunnel/build-deb.py`, Tunnel 0.4.1 or newer).

**AI Worker Viewer updates on staff computers.** The Viewer runs as a system service, so the plugin and the menu bar app cannot replace it; the Tunnel service on a staff computer can (it runs as SYSTEM or root and is always on), so it does: 10 to 40 minutes after it starts and then every 5 to 7 hours it asks the board through Tunnel (`GET /app/staff/viewer/<windows-amd64|mac-arm64|mac-x64|linux-amd64>`, answered only for an address a staff place holds), and installs the Viewer offered when the manifest is signed with a key compiled into that Tunnel, is for this system, and has a serial number higher than the last one it installed. It never installs while someone is controlling the computer (the Viewer's connection window is open), it keeps the Viewer's role file, and it leaves an admin's Viewer alone. After each round it tells the board the version and how it went (`POST /app/staff/viewer/state`), and the **Viewer** column of **Computers and their keys** shows it. The key is not the release key: make it once on the signing computer, with a password, `ssh-keygen -t ed25519 -C ai-worker-viewer-update -f ~/.ai-worker-keys/viewer-update`, then `echo "ai-worker-viewer $(cut -d' ' -f1,2 ~/.ai-worker-keys/viewer-update.pub)" > ~/.ai-worker-keys/viewer-update-signers`, and put that same line in the Actions variable `VIEWER_UPDATE_SIGNERS` of the repository GitHub builds the Windows installer from. The Tunnel builds compile it in (`packaging/tunnel/viewer-signers.sh`; without it they print a Note and that Tunnel never updates the Viewer, and `packaging/check-staff-installers.sh` fails). To offer the Viewer that `packaging/viewer-lock.json` pins, run `bash packaging/sign-viewer-updates.sh` (it asks for the key's password) and copy `server/` to the server as usual; `server/menubar/viewer-updates/` is not in git. The Tunnel needs the board's address next to its settings (`board`, written by the installers); a computer installed before this, or whose Tunnel was built without the key, takes updates only once it is installed again.

**Tunnel updates on staff computers.** From Tunnel 0.7.0 the Tunnel on a staff computer also replaces itself, with a program signed with the same Viewer update key (or the spare key), under a namespace of its own. A second service runs a copy of the program that does the swap, writes each step in a journal so a kill or a power cut ends on the old or the new program, never none, and puts the old one back when the new one does not reach the board within 10 minutes. A new Tunnel goes first to the computers ticked **Try first** in the Tunnel column, then to all when an admin clicks **Open to all computers**. Build, sign with `bash packaging/sign-tunnel-updates.sh` and copy `server/` as usual; `server/menubar/tunnel-updates/` is not in git. Make the spare key once with `bash packaging/make-spare-key.sh <folder>`. Everything else, and the day a key is lost: [TUNNEL-UPDATES.md](TUNNEL-UPDATES.md). Viewer updates on Ubuntu now run apt outside the Tunnel service's own limits (`systemd-run`), since that service may not write `/usr`.

A staff computer reaches only what it needs through the tunnel. The board answers it on `/health`, `/ingest`, `/ingest/route`, `/gemma/auth`, `/releases/…` and `/app/staff/…` and refuses everything else with 403, whatever Caddy says, since Caddy lets the whole `10.99.0.0/24` in. On the server, let `10.99.0.192/26` reach only 443 (the board), 8443 (the Go receiver, when the plugin sends there) and the Viewer ports, and nothing else (SSH included), above every other ufw rule:

```bash
sudo ufw insert 1 deny from 10.99.0.192/26 comment 'ai-worker-staff-tunnel'
sudo ufw insert 1 allow from 10.99.0.192/26 to any port 21116 proto udp comment 'ai-worker-staff-tunnel'
sudo ufw insert 1 allow from 10.99.0.192/26 to any port 21115:21117 proto tcp comment 'ai-worker-staff-tunnel'
sudo ufw insert 1 allow from 10.99.0.192/26 to any port 8443 proto tcp comment 'ai-worker-staff-tunnel'
sudo ufw insert 1 allow from 10.99.0.192/26 to any port 443 proto tcp comment 'ai-worker-staff-tunnel'
sudo ufw route deny from 10.99.0.192/26 comment 'ai-worker-staff-tunnel'
```

Update the Tunnel program before the board when you copy a new `server/`: `sudo bash tunnel-server.sh --update-service`, then `sudo bash install.sh` (install.sh also does the first step, but an older Tunnel program refuses a board list of more than 16 computers). Tried on a real staff Windows computer; the Mac and Ubuntu installers are tested by the CI and on a Mac's signature check, not yet on a real staff computer.

**A server set up before 0.71.0** ran the tunnel on a kernel card set up by other tools, from `/etc/wireguard/wg0.conf`, with a root service `ai-worker-tunnel-peers`. The next `sudo bash install.sh` with the program in `server/tunnel-bin/` moves it by itself: it reads that file (the server's key, port and address, each device with its name, and any device added by hand on the running card only), checks it with the program, stops the older card and its service, starts `ai-worker-tunnel-server` with the same key and port, and checks within 10 seconds that `aiws0` has `10.99.0.1/24`, the port is open and the status names the same key. The phones and computers need nothing; their tunnel drops for about 15 seconds: the server itself switches in under a second, then each device connects again on its own, which the protocol does after up to 15 seconds of no answer. The switch runs apart from your SSH session (`systemd-run`), so it goes to the end even when that session itself goes through Tunnel and freezes meanwhile; install.sh says so before it starts. If the program does not come up, it goes back to the older tunnel by itself, says why, and does not try again by itself. Without the program in `server/tunnel-bin/`, install.sh keeps the older setup and says how to get it. By hand, in the `server/` folder:

- `sudo bash tunnel-server.sh --migrate`: the same switch (for example after a failed one, once the cause is fixed).
- `sudo bash tunnel-server.sh --rollback`: back to the older tunnel; the devices added since the switch are written into the older file first. install.sh then keeps the older setup until the next `--migrate`.
- `sudo bash tunnel-server.sh --cleanup-legacy`: once everything runs well for a few days, shreds the older file and removes its services. It does not remove the older tools: it prints the `apt-get remove` line, to run if nothing else uses them. After it, `--rollback` has nothing to go back to.

Order on a production server: copy `server/` with `server/tunnel-bin/` in it; if your SSH session goes through Tunnel, open a second way in first (from the office, or the provider's console); run `sudo bash install.sh`; check with `sudo bash tunnel-server.sh --status` and from a phone and a computer; a few days later run `--cleanup-legacy`.

**If the phone is lost:** put the Caddy file back from `aiworker.caddy.bak-tunnel` and reload, run `sudo systemctl disable --now ai-worker-tunnel-server` and `sudo ufw delete allow 51820/udp`, then give that admin a new code (the code app was on the same phone). The same commands close the way in for good. To take out one device and keep the others: delete its block from `/etc/ai-worker-tunnel-server/devices.conf` (the tunnel drops it within seconds; `sudo bash tunnel-server.sh --status` lists them), and take its address off the Caddy line. Running the script without `--add` a second time is refused while `server.conf` exists.

**Tried so far.** On 2026-11-28, on one production server with its public IP on the machine and ufw on, from an Android phone on 5G, with the tunnel set up before 0.71.0: the handshake came, `/admin` worked with the tunnel on and answered *Forbidden* with it off, and the board's window inside Telegram, with **Any network**, opened with the tunnel on or off. On 2026-12-01, the AI Worker tunnel on a Mac (version `0.1.0`), joined to that server with `--add --key`: on a phone's Wi-Fi hotspot, `/admin` answered 200 with it on and *Forbidden* with it off, `/tg/app` 200 both times; pulling or plugging the network cable while it ran moved the tunnel to the new network within about a second; installing the package over an older copy kept the key. On 2026-12-08, on Ubuntu 26.04 (arm64) with systemd: `tests/linux/test-tunnel-server.sh` (63 checks: the refusals, also on a machine with 250 addresses; the service as its own user with only `CAP_NET_ADMIN`; the QR code and no key left behind; `--add` for a phone and a pasted key; a phone played by the kernel's own tunnel from the printed lines, and the aiw-tunnel client let in through the board's list, both reaching the server through it; a bad board list changing nothing; `--add` dropping none of the devices already in; every device back after a restart), `tests/linux/test-tunnel-migrate.sh` (33 checks: a server made by the script of 0.70, with a phone, a device added by hand and a board computer, moved by `install.sh`: same key and port, both devices back with nothing changed on them; `--rollback`; a failed switch going back by itself; `--cleanup-legacy`; the server switched in 578 ms, the phone and the computer had no answer for 15.7 and 15.4 seconds) and `tests/linux/test-tunnel-linux.sh` (the Ubuntu client against the Tunnel server, also as installed from the `.deb`); the board's list rules are tried in Go (`packaging/tunnel/server_test.go`) and the board's side in `server/test_webhook.py` (class `RemoteAccess`). Not tried: the switch on a production server, an Intel Mac, a restart with the tunnel on, an iPhone, a server behind NAT, Ubuntu amd64, the icon menu on Ubuntu, and the board's live numbers through the tunnel (the Go receiver checks the board's ticket and the page's `Origin`, not the IP, so they should arrive).

## Gemma on a server (for computers too weak to run it)

Gemma on an employee's computer is always `gemma4:26b`. The installer puts it only on a computer that can run it: 32 GB RAM or more, Apple silicon or a dedicated graphics card (NVIDIA on Linux; NVIDIA or Radeon on Windows), and 25 GB free. The smaller sizes (`e4b`, `e2b`) are no longer installed or used. A computer below that line has no Gemma of its own; it can use one Gemma on a server instead.

What changes for the person: Gemma on their own computer keeps the data on that computer and is never asked about. Gemma on a server is another machine, so the text leaves the computer: the plugin names the server, asks before each send (unless the person has allowed that tool with a rule of their own), and refuses text that holds a key or a password. Work meant for this computer never moves to the server by itself: if Ollama here is off, the person is told to open Ollama.

**A computer that runs Gemma itself and is given the server too** has both, and Claude chooses per task. Anything with sensitive data, short tasks, and anything Claude is not sure about stay on the computer. Long text, careful work or a batch with no sensitive data may go to the server, and the person is still asked before each send. If the server cannot be reached, answers with an error or is cut off, Gemma on the computer answers instead and the answer opens with a line saying so; the server is then left alone for five minutes. To take the choice away, set `"gemmaMode"` in that computer's `config.js`: `"here"` never uses the server, `"server"` asks the server first (and still answers here when it fails); leaving it out means Claude chooses. Waiting in the server's queue does not yet count as a failure: that limit has to be measured on a real server first.

The text goes from the computer straight to Ollama through Caddy. It does not pass the team board's program, and that block of Caddy keeps no access log.

**On the server.** These steps put Gemma on the team board's own server, at the path `/gemma` of the team board's address: no DNS name, certificate or port to add.

1. Install Ollama with its official Linux installer (ollama.com/download) and pull the model: `ollama pull gemma4:31b`, or `gemma4:26b`, which is much lighter on a server with no graphics card. Leave Ollama listening on `127.0.0.1` (its default); do not set `OLLAMA_HOST=0.0.0.0`.
2. Keep the team board's share of the machine. A limit on Ollama's CPU (`CPUQuota=` in a file under `/etc/systemd/system/ollama.service.d/`) must come with as many threads: Ollama starts one per core, and in one measurement 16 threads on 8 cores' worth ran about four times slower than 8 threads. Make a copy of the model that keeps to that count, and use its name on the Admin page: a file `Modelfile` holding the two lines `FROM gemma4:26b` and `PARAMETER num_thread 8`, then `ollama create gemma4-26b-server -f Modelfile`.
3. Copy `server/gemma.caddy` next to your Caddyfile, put the team board's port in place of `8788` and your office ranges in place of the two sample ones (the same as in `aiworker.caddy`), add the line `import gemma.caddy` **inside** the team board's block, then `sudo systemctl reload caddy`. Caddy asks the team board at `GET /gemma/auth` with the head of each request only: a computer passes with its own key (`awd1.…`), one blocked on `/admin` loses Gemma at once, and from outside the office only a computer let send from "Any network" passes. No new key to hand out. The line `log_skip` needs Caddy 2.8 or later (`caddy version`); on an older Caddy write `skip_log` in its place, its name before 2.8.

4. Keep the model in memory between questions. Ollama unloads it after about five minutes with no question, and loading it again took about 50 seconds on a server with no graphics card. Add the line `Environment="OLLAMA_KEEP_ALIVE=1h"` under `[Service]` in the same file under `/etc/systemd/system/ollama.service.d/`, then `sudo systemctl daemon-reload && sudo systemctl restart ollama`. The model then holds its memory (about 17 GB for `gemma4:26b`) for an hour after each question.

**On the Admin page.** In the section **Gemma server**, type `https://<the team board's address>/gemma` and the model (empty means `gemma4:31b`; for the copy above, `gemma4-26b-server`), then press **Check**. A good result says the address refused a request with no key (the gate is on) and that Ollama on this server has the model; an address that answers with no key is not safe to save. A server often cannot reach its own public address from inside; the check then says so and gives a `curl` to run from another computer, which must print 401. Press **Save** and type the OTP code again: the change is written in the Admin log. Each computer with a key of its own hears of it in the answer to its next send and uses it from its next Claude session; `/ai-worker:help` then says "Gemma, runs on the server …". An empty address and **Save** turns it off for every computer.

An address written on a computer itself (`"gemmaServer": {"url": "…", "model": "…"}` in its `config.js`, or in the team package's `company.json` next to `"sharing"`) always wins over the one the Admin page announces. The address must be `https://`; plain `http://` is accepted only for the computer itself, and never from the team board. A separate machine for Gemma is not covered by this template yet.

**Try it from a computer.** The Check button asks from the server itself, and many servers cannot reach their own public address, so the sure test is one question from a computer with a key of its own, on a network the server counts as the office (or a computer let send from "Any network"). On macOS or Linux, in a terminal; the key goes through a file, never on the command line, and the text sent is two words:

```bash
H=$(mktemp) && python3 -c "import glob,json,os;print('Authorization: Bearer '+json.load(open(glob.glob(os.path.expanduser('~/.claude/plugins/store/ai-worker_ai-worker-*.json'))[0]))['deviceKey'])" > "$H" && curl -s -m 600 -H @"$H" -w '\nHTTP %{http_code}, %{time_total} s\n' https://aiworker.example.com/gemma/api/chat -d '{"model":"gemma4-26b-server","stream":false,"think":false,"messages":[{"role":"user","content":"Reply with two words: hello there"}]}'; rm -f "$H"
```

A good result ends with `HTTP 200` under an answer from Gemma. `401`: the team board did not take the key. `403`: the computer counts as outside the office and is not let send from any network. `502`: Caddy could not reach Ollama. The first answer can take a minute while the model is loaded into memory.

**How many people one server carries** has not been measured: it depends on the server's graphics card. With no graphics card, expect a few tokens a second at best: time one answer with `ollama run <model> --verbose --think=false "…"` before telling people to rely on it. Measured on a virtual machine with 16 virtual cores and no graphics card: `gemma4:26b` wrote about 3.5 tokens a second with 8 threads and read about 16, so a paragraph of 150 words took about two minutes; `gemma4:31b` wrote 0.4 tokens a second and took ten. On such a machine Gemma serves short tasks for one person at a time; for more, use a machine with a graphics card. Ollama answers one request per model at a time unless `OLLAMA_NUM_PARALLEL` is set higher (each parallel request needs more memory), and queues the rest in order, up to `OLLAMA_MAX_QUEUE` (512 by default). The plugin waits nine minutes for an answer, then says the server is busy. Measure on your own server before telling people to rely on it: time one request with `curl` against `/api/chat`, then several at once.

**When the server cannot be reached** from a computer with no Gemma of its own, the person is told so by name, and Claude does the work itself. Nothing is sent to another assistant instead.

**Turning it off and removing it.** Empty the address on the Admin page and press **Save**: every computer drops it at its next send. Then delete the line `import gemma.caddy` from the team board's block (only that line: a backup copy of the file may miss later changes), run `caddy validate`, then `sudo systemctl reload caddy`. To remove Ollama and its models, follow "Uninstall" in Ollama's Linux documentation, and delete the folder `/etc/systemd/system/ollama.service.d/` if you made one. Removing the models cannot be undone.

## Plugin installer for Windows (.msi)

Instead of the zip, staff computers on Windows can install from one file, `AI-Worker-Plugin.msi`. It installs for the person only, with no admin rights, and has an entry in Settings > Apps. The file itself is the same for every team: GitHub builds it with a placeholder, and your server fills in its own address, the send code (`INGEST_KEY`) and the update signing keys at the moment an admin downloads it. So the send code never goes to GitHub, and you do not build anything on your own computer.

1. **Fetch the file**, on the computer with the repository and the `gh` command signed in. It takes the newest successful run of the published repository (the job `plugin-msi`), where Actions run for free; a fork passes its own: `bash packaging/windows-msi/fetch-msi.sh owner/repository branch`.
   ```bash
   bash packaging/windows-msi/fetch-msi.sh
   ```
   Right result: `Fetched AI-Worker-Plugin.msi ...`, and the file is in `server/menubar/` (it is not kept in git). Copy `server/` to the server and run `install.sh` as usual. The file carries the plugin of the version it was built from: fetch it again after each release.
2. **Release once** with `packaging/release.sh` before handing the file out: the server takes the update signing keys from the newest release. Without a release the plugin installs but does not update itself with `/update`.
3. **Download:** the Admin page, section **Installers**, tab **Staff computers**, button **Download for Windows**. The button shows only when the server has the file. Every download is written in the Admin log ("Downloaded the staff plugin installer"). The file holds the send code, like the team zip: give it out inside your team only.
4. **On the staff computer:** open the file and click **Install**. If Windows says "Windows protected your PC" (the file is not signed), click **More info**, then **Run anyway**. Leave **Finish the setup now** ticked and click **Finish**: `AIWorkerSetup.exe` starts `INSTALL-Windows.bat` with no console window, and a window titled **Install AI Worker** asks the language (English / Vietnamese), the AI Lead (with the sign-in) and, in a company package, the display name, like the Mac installer. After **Install** the same window installs and lists the steps (copy, plugin, helpers, remote support...), with the last line printed and **Show the log**; the ChatGPT sign-in, the Gemini sign-in, the two `/plugin` commands to paste when there is no `claude` command, and an error with **Copy the log** all show there, never in a console. Where no window can open (Server Core, a remote shell, answers from a file) the same questions are asked in a console, as before; `AI_WORKER_NO_WINDOW=1` asks them there too. Right result: the window ends on **AI Worker is installed** with a **Close** button, and My sessions opens when it is closed (if ticked). The window can be run again from the Start menu, **Finish AI Worker setup**, for example after a silent install (`msiexec /i AI-Worker-Plugin.msi /qn`, which shows no finish screen).
5. **Updates** still come with `/ai-worker:update`. Installing a newer `.msi` over the old one keeps the plugin; running the setup again never puts back a plugin older than the one `/update` installed.
6. **To remove it:** Settings > Apps > **AI Worker plugin** > Uninstall. This unregisters the plugin from Claude Code and deletes the plugin folder with its `company.json`; the person's own data in `%USERPROFILE%\.local\share\ai-worker` stays.
7. **The icon next to the clock (Share my screen).** When the `plugin-msi` job is given the menu bar app built in the same run (`build-msi.ps1 -TrayApp`), the file also carries `AI-Worker.msi`, and in a company copy the setup installs it in staff mode once the window closes: for the person only, no admin rights, pointed at the board. A computer whose app a manager paired keeps it. Without it the `.msi` installs as before. See [Let IT see my screen](#let-it-see-my-screen-optional) for the menu and its updates.

What to keep in mind: the file is not signed, and it cannot be signed as it is, since the server changes it after the build. Once every computer has installed, you can set `SHARED_KEY_MODE=known-only` in `/etc/ai-worker.env` so that a copy of the file that leaks cannot add new computers. The zip and its `.bat` stay available, as a fallback and for macOS and Linux.

## Menu bar icon for managers

Managers see in the menu bar how many people are waiting for an answer, without opening the board: a native app on macOS, an app next to the clock on Windows (installed from an .msi, no admin rights), a top bar icon on Ubuntu (a .deb package). A click opens a small window with Waiting, Working, Quota, Cost today and Settings. Details: [docs/menu-bar-spec.md](menu-bar-spec.md).

- **Download:** the Admin page, section **Installers**, tab **Admins and managers**: "Download for macOS" (AI-Worker.pkg, the app with Tunnel, when `dist/AI-Worker.pkg` from `packaging/tunnel/build-pkg.sh` was copied next to `MENUBAR_MAC_APP`; else the .dmg when the server has the built app, else the .zip, with AI-Worker-tunnel.pkg beside it when Tunnel is there), "Download for Windows" (the .msi when the server has it, else the old PowerShell installer "AI-Worker-windows.zip"), "Download for Ubuntu (.deb)" (one package for each architecture the server has a tunnel package for, the icon with Tunnel; else the icon alone). The old .zip files are offered only on a server without the .dmg or .msi. Without `MENUBAR_MAC_APP`, "Download for macOS" gives the SwiftBar-based installer instead of the app.
- **Ubuntu:** open the .deb with App Center, or `sudo apt install ./ai-worker-menubar.deb`; apt adds the AppIndicator libraries, the icon starts at every login, and `sudo apt remove ai-worker-menubar` takes it away.
- **Pairing:** the manager clicks the icon and enters their own account and 6-digit code; an account may pair 2 computers. A manager without an account reads the icon's code to an admin, who enters it under Paired devices and keys.
- **The macOS app is built once per team** on a Mac with Apple's Command Line Tools, then served by the server:

```bash
bash server/menubar/macos-app/build.sh https://your-board-address auto "AI Worker"
```

Copy `server/menubar/macos-app/dist/*-menu-bar-mac-app.zip` to the server and set `MENUBAR_MAC_APP` to its path in the env file. The app has an ad-hoc signature, so the first launch needs System Settings > Privacy & Security > Open Anyway once.

- **Version history** in the window's Settings lists `server/menubar/app-news.json`: one entry per release of the apps, newest first, with the app version on each system and short notes in English and Vietnamese; add one when the apps change.
- **New versions:** each app has its own version in `server/menubar/app-versions.json` (`mac`, `windows`, `linux`); raise it when that app changes (the Windows one must equal `AppVersion` in `server/menubar/windows-app/Program.cs`, a test checks it). Installed apps compare it with what the server hands out and show **Update to version …** in their menu, with one notification. The Mac version is read from the .zip itself, so after a Mac change build the app again and copy the new .zip; the Windows one counts only while `AI-Worker.msi` is on the server, so fetch it again with `fetch-msi.sh`; the .deb is built by the server and always matches. The apps only point to the download: nothing installs by itself, except the Mac app below.
- **The Mac app updates itself** when the server has a signed package. `build.sh` makes a signing key on the Mac that builds the app (`~/.ai-worker/mac-app-signing-key`, with a passphrase it asks for once), puts its public half inside the app, and writes `*.zip.manifest` (version, sha256, size) and `*.zip.manifest.sig` next to the .zip. Copy both next to the .zip on the server. A paired app then downloads the package with a one-time ticket, checks the signature with the key it carries, the size, the sha256, that it is the same app and newer, swaps itself and opens again, and puts the old one back if the new one does not start; the menu and Settings show the progress. The key never goes to the server, so a server taken over cannot make an app install anything else. Keep the key: an app signed with a new key has to be installed by hand once.
- **Windows and Ubuntu update themselves** with the release key (`~/.ai-worker-keys/main`, as for `packaging/release.sh`). After `fetch-msi.sh`, run `bash packaging/sign-app-updates.sh`: it signs `AI-Worker.msi` and `AI-Worker-linux-app.tar` and writes `server/menubar/update-signers`, then copy `server/` to the server. The Windows app carries the public key GitHub writes from the repository variable `APP_UPDATE_SIGNERS` (Settings > Secrets and variables > Actions > Variables; the content of your `allowed_signers`); without it the app only says a new version is ready. Ubuntu asks for the computer's password for each update.

## Browser extension for managers

A Chrome or Edge extension shows, on its icon, how many people are waiting for an answer; a click opens the same small window as the menu bar apps. It reads only part of what a wall screen sees, and holds no password, OTP or login cookie. Details: [docs/chrome-extension-spec.md](chrome-extension-spec.md).

1. **Package** on the computer with the repository: `bash packaging/build-extension.sh` makes `server/menubar/AI-Worker-extension.zip`; copy `server/` to the server and run `install.sh`, and the Admin page shows an **Extension for Chrome, Edge** button in the **Installers** section, tab **Admins and managers**. Run it again after changing the extension.
2. **Install by hand** on the manager's computer: unzip that file (or copy the `extensions/manager/` folder), open `chrome://extensions` (Edge: `edge://extensions`), turn on Developer mode, click "Load unpacked" and choose the folder.
3. **Pair:** click the icon, type the address you open the board with (for example `https://aiworker.example.com`), allow access to that one site when the browser asks, and read the 8-digit code to an admin.
4. **The admin approves** it on the Admin page under Paired devices and keys, like a screen; the row is marked "Browser extension". Unpairing it there makes the extension show "not paired" within a minute.

Once paired, the popup is the same small window as the menu bar apps (five tabs, Settings with notifications, language and unpair). It runs copies of `server/static/mini.js`, `mini.css` and the logos kept in `extensions/manager/mini/`: after changing those files, copy them again (`cp server/static/mini.js server/static/mini.css extensions/manager/mini/`, and `server/menubar/icons/generic-black.png` and `generic-white.png` to `extensions/manager/mini/logo-black.png` and `logo-white.png`), then hand out the folder again.

Test: `node tests/extension/check-extension.js` (runs a local webhook with sample people, and fails when the copies differ).

## Log in with Telegram (optional)

People who use Telegram every day can log in to the board with Telegram's button instead of typing their name and code. Off until you set it up; the name and 6-digit code always keep working, and admin changes still ask for the code.

1. **Make a bot** (in the Telegram app, phone or computer):
   1. Search for **@BotFather** and open the account with the blue check mark.
   2. Send `/newbot`. BotFather asks for a name: type the name people will see when they confirm a login, for example `AI Worker`.
   3. BotFather asks for a username: type one that ends in `bot` and is not taken, for example `yourteam_aiworker_bot`. If it says the name is taken, try another.
   4. BotFather replies "Done! Congratulations on your new bot" with the line **"Use this token to access the HTTP API:"** followed by the **token**, which looks like `1234567890:AAH...`. Keep this message open for step 3. The token can sign a login for anyone: do not post it in a chat or a screenshot.
   5. Optional: send `/setuserpic`, pick the bot and send your logo, so people recognise it when they confirm.
2. **Tie the bot to the board's address** (still in @BotFather): send `/setdomain`, pick the bot, and send the board's domain without `https://`, for example `aiworker.example.com`. Correct result: "Success! Domain updated."
3. **Give the server the token and the username.** From your computer, run this; it asks for the token without showing it on screen:
   ```bash
   ssh -t <ssh-user>@<server-IP-or-name> 'read -rsp "Bot token: " T; echo; read -rp "Bot username (no @): " N; printf "TELEGRAM_BOT_TOKEN=%s\nTELEGRAM_BOT_NAME=%s\n" "$T" "$N" | sudo tee -a /etc/ai-worker.env >/dev/null && sudo systemctl restart ai-worker-webhook && echo DONE'
   ```
   At `Bot token:` paste the token from step 1.4 and press Enter (nothing shows, that is expected). At `Bot username (no @):` type the username from step 1.3, for example `yourteam_aiworker_bot`. Correct result: `DONE`, and the login page shows a **Log in with Telegram** button under "or".
   Or edit the file by hand with `sudo nano /etc/ai-worker.env`, add the two lines below, save, and run `sudo systemctl restart ai-worker-webhook`:
   ```
   TELEGRAM_BOT_TOKEN=<the token>
   TELEGRAM_BOT_NAME=<the bot's username, without @>
   ```
4. **Each person links once:** log in with name and code, open `/telegram` (or **Telegram** on the detail board), enter the 6-digit code, press **Log in with Telegram** and confirm in Telegram. Next time they press the button on the login page.

For this the server never calls Telegram: the button takes the browser to Telegram's login page and back, and the server only checks the signature with the token. The login page loads nothing from Telegram. A signed login is accepted for 5 minutes and once. If Telegram cannot be reached from the office, people log in with name and code. Admins see who linked Telegram on `/admin` and can unlink it there; reissuing a key or making an account a wall account also unlinks it.

## Ask the board from Telegram (optional)

A manager who does not write code can ask the board from a Telegram chat on their phone: tap **Who is waiting** or **Cost**, or type "who is waiting longest?", and a bot answers from the board's numbers. No AI model reads the question. A button, a command or a keyword picks one of five fixed answers, so it costs nothing, needs no API key and cannot make a number up. Off until you turn it on.

**What you agree to by turning it on.** For each chat an admin approves, what the chat reads goes through Telegram's servers and stays in that chat on the person's phone: team and office totals, or each person's name, state, cost and quota when the admin chose that. Never an email, an IP or a device id. Telegram is a third party, and a chat with a bot is not end-to-end encrypted.

**How it is built.** A second small service on the server, `ai-worker-telegram`, asks Telegram for new messages. It only connects out, so nothing is opened in Caddy or in the firewall, and a board with no public address can use it. The webhook itself still never connects out: the bot process hands each message to the webhook on the same machine and sends back what the webhook answers. The bot process runs under its own user, holds the bot's token and nothing of the board, and may reach only this machine, its DNS servers and Telegram's networks.

1. **Make a bot for this** (in the Telegram app, phone or computer): search for **@BotFather**, send `/newbot`, type a name and then a username that ends in `bot`. BotFather replies with the token, which looks like `1234567890:AAH...`. Then send `/setjoingroups`, pick the bot and choose **Disable**: the bot answers in private chats only. Make a bot of its own, do not reuse the bot for logging in: the login bot's token can sign a login for anyone, and it should not sit with a process that talks to the Internet.
2. **Turn it on.** On the server, add the line `TELEGRAM_ASK=1` to `/etc/ai-worker.env` (`sudo nano /etc/ai-worker.env`), then run `sudo bash install.sh` in the `server/` folder. Correct result: it says there is no bot token yet and names the file `/etc/ai-worker-telegram.env`.
3. **Give it the token.** In the `server/` folder, run this; it asks for the token without showing it on screen:
   ```bash
   printf "Bot token: "; read -rs T; echo; sudo sed -i "s|^TELEGRAM_ASK_TOKEN=.*|TELEGRAM_ASK_TOKEN=$T|" /etc/ai-worker-telegram.env; unset T; sudo bash install.sh
   ```
   At `Bot token:` paste the token from step 1 and press Enter (nothing shows, that is expected). Or edit the file by hand with `sudo nano /etc/ai-worker-telegram.env` and run `sudo bash install.sh` again. Correct result: `✔ The Telegram bot process is running.`, and on `/admin`, under **Paired devices and keys**, a line says the bot is reading messages and names it.
4. **Each person connects once.** They open the bot in Telegram, press **Start** and read the 8-digit code it shows to an admin. The admin opens `/admin`, goes to **Paired devices and keys**, types the code and clicks **View request**. The card shows the person's Telegram name and number, and the board account that Telegram is linked to, if any. The admin chooses what the chat may read, names it and clicks **Approve**. The person then sends any message: the bot greets them and shows the buttons.

**What to know.**

- **Commands:** `/waiting`, `/cost`, `/offices`, `/team`, `/quota`, `/alerts`, `/help` and `/stop`. Vietnamese speakers also have `/cho`, `/chiphi`, `/vanphong`, `/tongquan`, `/hanmuc` and `/baocho`. A typed question works when it holds a keyword such as "waiting", "cost" or "office"; anything else gets the list of commands. The answer follows the language of the message, then the language of the person's Telegram app.
- **What a chat reads** is the admin's choice at approval: team and office totals only, or each person too. With totals, offices of fewer than 3 people share one row.
- **A chat that no admin approved reads nothing.** `/stop` in the chat, or **Unpair** on the Admin page, ends a chat at once. A chat lapses after 30 days without use, and after 1 year at most. At most 50 chats, and 20 messages per chat in 10 minutes.
- **Each answer with numbers is logged for 3 months** and shown on the Admin page under **Reads by AI tools and Telegram chats**: which chat and which command. The words a person typed are never stored or logged.
- **On the phone:** the first line never names a person, since a phone shows it on the lock screen. People can screenshot and forward the bot's messages. To stop that, untick **Allow screenshots and forwarding of bot messages** under **Paired devices and keys** on the Admin page: Telegram's apps then refuse to forward, save or screenshot them (Telegram allows all three or none). The switch acts on messages sent after it changed. On Android, Telegram's app blocks screenshots of the whole chat while a protected message is still in it: after allowing screenshots again, clear the chat's history in the app (tap the bot's name, **Clear history**) and send a command again. That is not a promise: on a computer the screen can still be captured, and any screen can be photographed.
- **The bot never asks for a login code or a password.** Tell people so: someone who got hold of the token could write to them in the bot's name.
- **If the Admin page says the server cannot reach Telegram:** check from the server with `curl -sS -m 10 -o /dev/null -w "%{http_code}\n" https://api.telegram.org`. A number means Telegram is reachable, and the limit on the bot's service is what stops it: Telegram may have moved. Put your own list in `TELEGRAM_NETS=` in `/etc/ai-worker-telegram.env`, with commas between the addresses, or `any` for no limit, and run `install.sh` again. The default list is Telegram's own, from [core.telegram.org/resources/cidr.txt](https://core.telegram.org/resources/cidr.txt), read on 2026-11-16.
- **If the token leaks:** send `/revoke` to @BotFather, put the new token in as in step 3. Someone with the token can read what people send the bot from then on and write to them in its name. They cannot read the board: the server answers only chats an admin approved.
- **To turn it off:** change the line to `TELEGRAM_ASK=0` in `/etc/ai-worker.env` and run `install.sh` again. The service is removed. Delete `/etc/ai-worker-telegram.env` too if you will not use it again, and send `/deletebot` to @BotFather.

**Try it on your own computer first.** With the sample board, in one terminal window:

```bash
python3 -c "import secrets; print(secrets.token_urlsafe(32))" > /tmp/ai-worker-ask-key && TELEGRAM_ASK=1 TELEGRAM_ASK_KEY="$(cat /tmp/ai-worker-ask-key)" python3 server/demo.py
```

and in a second one, where it asks for the token without showing it:

```bash
printf "Bot token: "; read -rs TELEGRAM_ASK_TOKEN; echo; export TELEGRAM_ASK_TOKEN; TELEGRAM_ASK_KEY="$(cat /tmp/ai-worker-ask-key)" PORT=8799 python3 server/telegram_bot.py
```

The sample people's names then go through Telegram. Log in to `http://127.0.0.1:8799` as `demo` with the code the first window shows, and approve your chat on `/admin`.

**Tried so far.** With the real Telegram, by hand on macOS as above: pairing a chat, the buttons, the command menu, and answers in both languages. The service the installer sets up, with its own user and its network limit, is covered by the install test on Ubuntu (`tests/linux/test-server.sh`) and has been installed on one production server, where the bot reached Telegram through the limit and a chat that reads totals only was paired. On a phone, Telegram's app refused to forward an answer. A chat that reads each person was tried there once, on 2026-11-17: the cost answer named the person with the highest cost and gave each office its own line. The waiting and quota answers with names in them were not seen, because nobody was waiting and nobody was near a quota.

### The board's window inside Telegram (optional)

An approved chat can also open the small window of the menu bar icon inside Telegram: the number of people waiting, the 7-day cost chart, and the Waiting, Working, Quota and Cost tabs. It is a Telegram Mini App: Telegram shows the bot's menu button as **AI Worker**, and tapping it opens the window. Off until you turn it on, and then only for the chats an admin allows one by one.

**What changes by turning it on.** The window is a page of the board, opened by Telegram's built-in browser on the person's phone or computer. The numbers go straight from the board to that browser over HTTPS, not through Telegram's servers; Telegram knows only that the window was opened. So the phone must reach the board: with the template's Caddy block that means a network on its list of allowed IPs (your offices). Outside them the window says it cannot reach the server, and the chat's buttons still work, unless you open the window's own paths to every network ([below](#opening-the-window-from-outside-your-offices)).

1. **Turn it on.** Asking from Telegram must already work (above). Add these two lines to `/etc/ai-worker.env`, with your own board domain in place of `aiworker.example.com`, then run `sudo bash install.sh` in the `server/` folder:
   ```
   TELEGRAM_APP=1
   TELEGRAM_APP_URL=https://aiworker.example.com/tg/app
   ```
   The installer writes `TELEGRAM_APP_KEY` next to them: a key it derives from the bot's token by Telegram's rule. The webhook checks with it what Telegram signs for the window, and cannot use it to drive the bot; the token itself stays with the bot process. Correct result: no line about `TELEGRAM_APP_URL`, and on `/admin`, under **Paired devices and keys**, each Telegram chat has an **Allow the window** button.
2. **Allow a chat.** Click **Allow the window** on the chat's row and confirm. Correct result: the row says *opens the window*, and within a minute the chat's menu button in Telegram turns into **AI Worker**. In Telegram, close the chat and open it again if the old menu still shows.
3. **Open it.** In the chat, tap **AI Worker** next to the message field. Correct result: the window shows the same numbers as the menu bar icon.

**What to know.**

- **Who may open it:** only a chat an admin approved and allowed the window. A chat that reads each person sees each name, as a wall screen does; a chat that reads totals only gets the team's counts and costs, added up on the server, with no name, and each tab shows one line of totals.
- **How it is checked:** Telegram signs a few fields for the window (who opened it, and when) and puts them after the `#` of the address, so they never reach a log. The page trades them once for a session that lives an hour after its last use, 12 hours at most, in the server's memory only: no cookie. Fields older than 5 minutes are refused.
- **Ending it:** **Stop the window** or **Unpair** on the Admin page, `/stop` in the chat, or **Disconnect this chat** in the window's settings end every open window of that chat at once. A restart of the server ends the sessions too: close the window and open it again.
- **In the log:** each opening, each refusal, and each time an admin allows or stops a chat, or lets it in from any network. A wrong or old signature is written once per address in 10 minutes, and at most 30 times in 10 minutes for all addresses together; past that one row with the reason `many` says more were refused, so a scan from many addresses cannot bury the log. Never the fields Telegram signed.
- **To turn it off:** remove the line `TELEGRAM_APP=1` and run `install.sh` again. The paths under `/tg/` answer 404, and the menu buttons go back to the plain menu the next time the bot process runs.
- **If the window shows *Forbidden*:** that word comes from Caddy, not from the board: the phone reached the server from an IP that is not on the list. An office with more than one Internet line may send Telegram out through a line the list does not have, even when the phone's browser gets in. Find the IP Caddy refused with `sudo grep '/tg/app' /var/log/caddy/aiworker.log | tail -3` (the `remote_ip` field), and add it to the `remote_ip` line only if it is one of your own lines; if it is not (a proxy set in Telegram, a VPN), turn that off instead.
- **Opening it from outside your offices:** see the next part.

#### Opening the window from outside your offices

On 4G, or at home, the phone comes from an IP that is not on Caddy's list, so the window shows *Forbidden*. You can let the window's own paths in from anywhere and keep everything else of the board behind the list. This is a decision about exposing part of the board to the Internet: take it knowingly.

**What it exposes.** Without a session these paths give no numbers: the page and its three files hold none, and a session is given only for fields Telegram signed for a chat an admin allowed the window, at most 5 minutes old. A wrong signature is refused and counted against the IP, which is blocked for a while after repeated refusals; the IP the server counts is the one Caddy saw, so a sender cannot pick it. What changes is that the bot's token, and the `TELEGRAM_APP_KEY` derived from it, become the only thing between the Internet and what the allowed chats read, where the IP list stood in front of them before. Someone who knows that the board exists can also fill the log with refusals from many IPs.

1. **Keep a copy:** `sudo cp /etc/caddy/aiworker.caddy /etc/caddy/aiworker.caddy.bak-tg`.
2. **Add three blocks inside your `@outside` block**, next to the `not remote_ip` line and any `not { ... }` block it already has. The commented block in `server/aiworker.caddy` that has `method GET` shows them in place:
   ```
   	not {
   		method GET
   		path /tg/app /tg/app.js /tg/mini.js /tg/mini.css /tg/data /tg/state /tg/phone
   	}
   	not {
   		method POST
   		path /tg/session /tg/settings /tg/unpair /tg/phone-pair /tg/phone-unpair /tg/approve
   	}
   	not {
   		method POST
   		path /phone/code /approve/away /approve/open /approve/poll
   		header Authorization "Bearer awd1.*"
   	}
   ```
   The third block lets a computer away from the offices pair with the phone (`/ai-worker:phone`) and, with `PHONE_APPROVE=1`, ask it in away mode; it takes only a computer's own key.
   Name the paths one by one, not `/tg/*`: a path added under `/tg/` later then stays behind the list until you choose otherwise. If your `@outside` is still the one line of the template, turn it into a block first, as in that commented block.
3. **Check and reload:** `sudo caddy validate --config /etc/caddy/Caddyfile` (correct result: `Valid configuration`), then `sudo systemctl reload caddy`.
4. **Let the chat in from outside:** on `/admin`, on the chat's row, click **Any network** and confirm with your code. Correct result: the row says *opens the window · Any network*. A chat you do not let in keeps opening the window from the offices only, and from outside it says so. The board knows a request comes from outside when Caddy marks it (the `@away` lines of the template, `X-AiWorker-Away`) or when `OFFICE_NETS` is set in `/etc/ai-worker.env`; with neither, every allowed chat opens the window from wherever Caddy lets it, and the button changes nothing. **Office only** on the same row, or **Stop the window**, takes it back.
5. **Try it from a phone on 4G:** in the chat, tap **AI Worker**; correct result: the window shows the numbers. In the phone's browser, open the board's address; correct result: still *Forbidden*.
6. **Keep it narrow:** allow the window only for the chats that need it, and **Any network** only for the people who need it away from the office, and ask the people in them to turn on Telegram's two-step verification. Keep `/etc/ai-worker.env` readable by root only. If you think the bot's token leaked, send `/revoke` to @BotFather, put the new token in and run `install.sh` again: it writes a new `TELEGRAM_APP_KEY`.

To close it again, copy `aiworker.caddy.bak-tg` back and reload Caddy. To stop one chat at once without touching Caddy, click **Stop the window** on the Admin page. Telegram's web version, which runs inside a page of web.telegram.org, cannot open the window: the board refuses to be shown inside another site's page. Telegram's apps on phones and computers can.

**Tried so far.** The checks of Telegram's signature, the sessions, the limits and the menu buttons are covered by the server tests (`server/test_webhook.py`, `TelegramApp`; `server/test_telegram_bot.py`, `MenuButtons`), and the installer's key by the install test on Ubuntu. The window itself has been looked at in a browser at phone and computer width, with fields signed by the tests. On 2026-11-18 it was turned on on one production server: after an admin allowed a chat, the bot's menu button turned into **AI Worker**, and in Telegram Desktop on a Mac on the office network the window opened with the board's numbers. On an Android phone on the office Wi-Fi it first showed the proxy's *Forbidden*: the office has several Internet lines, and Telegram went out through one that was missing from Caddy's list, while the phone's browser went through another. With that line's IP added, the window opened on the phone too. On 2026-11-28 the two blocks above were added on that server: a phone on 5G opened the window with the numbers, and from a network on the list a signature made up by hand was refused. Not yet tried on an iPhone, and the board's own page was not opened from that phone afterwards to see it still refused.

### Messages when someone waits too long (optional, per chat)

Once a chat is connected (above), it can ask the bot to write first: a message when someone has waited for an answer longer than the chat chose. Nothing to turn on on the server; each chat turns it on for itself, and it is off until then.

- **Turn it on:** send `/alerts 10` to the bot (or `/baocho 10`; 5, 15, 30 or 60 also work), or, in the board's window inside Telegram, open **Settings** and tick **Message me when a wait passes**. `/alerts off` (`/baocho tat`) or the same box turns it off; `/alerts` alone says how it stands.
- **What comes:** one message for each wait, told once. Several waits go into one message. At most one message every 5 minutes, 6 an hour and 30 a day per chat, and none from 19:00 to 07:00 in the board's time zone; a wait that passes the line at night is not told the next morning. A wait longer than 4 hours, or a person offline, is taken for a session left open and not told.
- **What it says:** the first line names nobody (a phone shows it on its lock screen): how many people have waited longer than the chat's minutes. Then, for a chat that reads each person, each name as a wall screen shows it with its minutes; a chat that reads totals only gets the number alone. A chat allowed the window gets an **AI Worker** button under the message that opens it.
- **In the log:** each message, with the chat and how many people, never who.
- **What it changes:** the bot now writes to a chat without being asked. The names and minutes in these messages go through Telegram's servers and stay in the chat, as the answers to the chat's own questions already do. What the bot has told is kept in memory: after the server restarts, a wait still going may be told once more.

**Tried so far.** Covered by the server tests (`server/test_webhook.py`, `AlertRules` and `TelegramAlerts`; `server/test_telegram_bot.py`, `MenuButtons`) and tried on the sample board; not yet on a production server.

### The day's fingerprint for admins (automatic)

Each day of cost totals is sealed into the audit log a week later (see [OPERATIONS.md](OPERATIONS.md)). Once the bot runs, a chat whose Telegram is linked to an **admin** account on the board gets one short message the first morning after a day is sealed (07:00 or later in the board's time zone): `Log up to the end of <day>: fingerprint <16 characters>, <n> cost rows`. No name, no money. Nothing to turn on: link your Telegram to your admin account (Telegram login, above) and connect a chat. Keep the messages: if the Admin page later shows another fingerprint for that day, the log was rewritten. Tap the fingerprint in the message to copy it. This message is never protected, even when screenshots of bot messages are blocked, since Telegram copies on a tap only in a message that is not protected, and it carries no name and no money.

**Tried so far.** Covered by the server tests (`server/test_daily_seal.py`, `server/test_telegram_bot.py`). On a real chat the message arrived at 07:00 and its fingerprint matched the Admin page; the tap that copies it has not been tried on a real chat yet. If Telegram refuses the formatting, the bot sends the words again as plain text.

### A network that belongs to no location (automatic)

When a network with two people or more (`AUTO_LOCATION_PEOPLE`) belongs to no location, each chat linked to an **admin** account gets one message, for example `📍 AI Worker · A new network with 3 people belongs to no location yet. Open the Admin page, Locations, to name it.` It may add the office one of them just came from, or the province a Mac there reported. Never who or the IP, since it passes through Telegram. Each network is told once per chat, never at night, and each message is a line of the audit log (`telegram-new-place`). `NEW_PLACE_ALERTS=0` in `/etc/ai-worker.env` turns it off.

## Let IT see my screen (optional)

Off until you turn it on. A person shows their screen to one admin, in the browser, for a phone call about a problem. It is **view only**: no sound, no control of the computer, no recording, and nothing is installed. The browser asks the person each time what to show (the whole screen, a window or a tab) and shows its own "sharing" mark while it lasts.

**What it changes.** While it is on, the server answers a page, `/share`, and a few paths under `/share` and `/admin/share-*`. With anything else, every one of them is 404 and nothing else changes. The picture goes from the person's browser straight to the admin's (WebRTC); the server only passes the two short descriptions the browsers trade to find each other, keeps them in memory and never writes them to a log.

**Turn it on.** On the Admin page, under **View a screen**, tick **Screen sharing** and type your OTP (Admin role only). Every Telegram chat of an admin is told, and the audit log records `share-screen-on`. `SHARE_SCREEN=1` in `/etc/ai-worker.env` starts it on; `SHARE_SCREEN=0` locks it off, and the switch cannot turn it on. Set up the TURN relay below as well: without it the picture only gets through when both browsers sit on the very same network segment, and an admin on wired network or Tunnel with the person on Wi-Fi is already two networks.

**How a person and an admin use it:**

1. **The person,** on their computer, types `/ai-worker:share-screen` in Claude. The plugin asks the server for a one-time link with the computer's own key (`awd1.`, never the shared send code, never from a web page) and opens `https://<board>/share#t=…` in the browser. The link works once, for 10 minutes. The page shows a 4-digit code and says nothing is shared yet.
   On a Mac the person can click instead of typing: build the staff package with `"menuBar": true` inside `"sharing"`, and the Mac installers also put the menu bar app in `~/Applications` in staff mode, where its menu has **Share my screen**. It reads the same key from the plugin's store and opens the same page. Build the app first, for the webhook's own address: `bash server/menubar/macos-app/build.sh https://<board>`, then `bash packaging/build.sh packaging/company.json`; an app built for another address is left out with a note. A Mac where a manager already paired the app keeps it as it is. Its menu also shows when this computer's usage last reached the board, and it updates itself with the computer's own key from `/app/staff/mac`, checking the release key's signature as the managers' app does.
   On Ubuntu the same package with `"menuBar": true` carries the menu bar icon's Python files (no app to build first): the setup copies them into `~/.local/share/ai-worker/menubar`, with no admin password, writes the staff mark (`~/.config/ai-worker/menubar-staff`) and starts the icon at login from `~/.config/autostart`. Its menu has **Share my screen**, when this computer's usage last reached the board, **Start at login** and **Quit**. It updates itself with the computer's own key from `/app/staff/linux`, checking the release key's signature as the managers' icon does, so `server/menubar/update-signers` (from `packaging/sign-app-updates.sh`) must exist when the package is built. The installer package asks apt for the AppIndicator libraries the icon needs. A computer whose icon a manager already paired, or with the managers' `ai-worker-menubar` package installed, is left as it is.
   On Windows the staff `AI-Worker-Plugin.msi` carries the managers' `AI-Worker.msi` when GitHub built it with one ([Plugin installer for Windows](#plugin-installer-for-windows-msi)): at the end of the setup it installs that app for the person only (no admin rights) with the board's address, writes the staff mark (`%APPDATA%\ai-worker\menubar-staff`) and starts it; it starts at login too. Its menu (left or right click on the icon next to the clock) has **Share my screen**, when this computer's usage last reached the board, **Start at login** and **Quit**. It updates itself with the computer's own key from `/app/staff/windows`, checking the release key's signature as the managers' app does, so sign `AI-Worker.msi` with `packaging/sign-app-updates.sh` as usual. A computer whose app a manager already paired keeps it as it is; uninstalling **AI Worker plugin** removes a staff app too.
2. **The person reads the code to IT,** by phone. Nobody types it for them.
3. **The admin** opens the Admin page, **View a screen**, types the code and the OTP again, and clicks **View**. Only the Admin role can; wrong codes are counted, and after 5 in 10 minutes that admin has to wait.
4. **The person's page now names the admin** and asks **Share** or **Refuse**. Only **Share** opens the browser's own picker. The admin sees the screen when the person has chosen.
5. **It ends** when either side clicks Stop or closes the page, after 30 minutes at most, or when one side has been silent for 45 seconds (a closed tab, a computer asleep). A code nobody took, or a request the person did not answer, ends after 10 minutes.

**If Claude does not work on that computer,** the admin clicks **Make a link for someone** (OTP asked) and sends the link to the person, who opens it in the browser. The link is the same kind, one use and 10 minutes, but nothing has proven whose computer it is, so the Admin page warns that the name is not checked: make sure it is the person on the phone.

**What is written down.** Each step goes into the Admin log: `share-ticket`, `share-request`, `share-claim`, `share-claim-failed`, `share-allow`, `share-refuse` and `share-end`, with who viewed whom, both IPs, the device and how many seconds. Never the picture, and never the offer or the answer. When the person says yes, every Telegram chat linked to an admin account is told "{admin} is looking at the screen of {name}", so an admin account that was taken over and looks at screens is seen by the others at once.

**On a Mac,** the browser needs a right once: **System Settings > Privacy & Security > Screen & System Audio Recording**, switch the browser on, then open it again. IT can do it when handing out a company laptop; a management profile (MDM) cannot grant it. The page says so when the Mac refuses. A phone cannot share its screen from the browser; an admin can still view from a phone.

### Across networks (home, 4G, a coffee shop, another branch)

Without a relay the two browsers find each other only on the very same network segment: Wi-Fi and wired in one office, two floors, an admin on Tunnel or a virtual machine are already apart (tried 2026-12-04: a Windows virtual machine on the office network could not reach an admin on Tunnel until coturn ran). From home or 4G they usually cannot either, and the picture needs a relay that you run: **coturn**, a TURN server. It only forwards packets that stay encrypted from browser to browser, so it never sees the picture. Without it, a person away from the office sees "could not connect". Run your own: the board gives each session a password made from the secret that only your server and your coturn know, so a public relay of someone else's cannot be used.

1. **Install it** on the server (or on another machine with a public IP): `sudo apt install coturn`. If `/etc/default/coturn` has `TURNSERVER_ENABLED=1` commented out, remove the `#`.
2. **Make the secret** that the board and coturn will share: `openssl rand -hex 32`.
3. **Copy** `server/coturn.conf.example` to `/etc/turnserver.conf` and change three values: `external-ip` (the server's public IP), `realm` (the board's name) and `static-auth-secret` (the secret of step 2). Leave `use-auth-secret` and the `denied-peer-ip` lines as they are: they stop the relay from ever reaching the private ranges of your own networks, the tunnel's range included. Without them a person could use your relay to reach the inside of your network.
4. **Open the ports,** in ufw and in the provider's firewall if it has one: 3478 on UDP and TCP, and 49160 to 49200 on UDP.
   ```bash
   sudo ufw allow 3478/udp
   sudo ufw allow 3478/tcp
   sudo ufw allow 49160:49200/udp
   ```
5. **Tell the board.** In `/etc/ai-worker.env`, with your own board name:
   ```
   SHARE_TURN_URLS=turn:board.example.com:3478?transport=udp,turn:board.example.com:3478?transport=tcp
   SHARE_TURN_SECRET=<the secret of step 2>
   ```
   Separate the addresses with commas and no spaces: `install.sh` reads this file as shell lines, and a space breaks it at step 4. The secret needs 32 characters or more, or the line is ignored (and the server says so in its log). `SHARE_STUN_URLS` is optional, and empty by default: nothing goes out to a public STUN server unless you fill it in.
6. **Restart both:** `sudo systemctl restart coturn ai-worker-webhook`.

### People away from the office: the Caddy block

By default only your office networks reach the server, so a person at home gets *Forbidden* before the page loads. `server/aiworker.caddy` has a commented block "Let IT see my screen" for this: three `not` blocks that let in only `GET /share` and `/share.js`, `POST` to `/share/open`, `/share/poll`, `/share/allow`, `/share/refuse` and `/share/end`, and `POST /share/ticket` with a computer's own key (`awd1.`). Add them inside your `@outside` block, next to the ones it has (if you let chosen computers send from outside, it is the same block). Then `caddy validate --config /etc/caddy/Caddyfile` and `sudo systemctl reload caddy`.

Nothing else opens. The Admin page, the login and the admin paths stay behind your IP list, so an admin views from the office or from Tunnel. The page does nothing without a one-time link, and only a computer's own key or an admin with the OTP can make one. Only `/share` may ask the browser to capture the screen: every other page of the server sends `Permissions-Policy: display-capture=()`.

### Turn it off

Untick **Screen sharing** on the Admin page: every path above answers 404 at once, and the links and sessions already made are dropped. To lock it off so that nobody can turn it on from the page, set `SHARE_SCREEN=0` and `sudo systemctl restart ai-worker-webhook`. A browser that was sharing ends within about 45 seconds, once the page gets no answer. Then remove the Caddy block, and if you no longer need it, `sudo systemctl disable --now coturn` and close its ports.

**Tried so far.** The server's unit tests (`class ShareScreen` in `server/test_webhook.py`), and one run between two tabs of a Chromium-based browser on the demo server, with the browser's own picker replaced by a test picture. On 2026-12-04, on the company server with coturn: a Windows 11 virtual machine shared its screen with the browser's own picker to an admin on Tunnel, and the picture came through. Not tried yet: Safari and Firefox, and a person at home or on 4G. Try it with a colleague, on the office network first, before telling anyone to use it from home.

## Remote support with AI Worker Viewer (optional)

Off until you set it up. An admin sees and controls a staff computer to fix a problem, and gets in only after the person at that computer clicks **Accept**. This is a separate program, AI Worker Viewer: a renamed build of an open-source remote desktop program, under the AGPL-3.0, with its source in its own repository ([THIRD-PARTY.md](../THIRD-PARTY.md)). The AI Worker installers carry the build that `packaging/viewer-lock.json` pins and check it by SHA-256: there is nothing to compile.

**What it changes.** Two computers find each other through an **ID server**, and when they cannot reach each other directly the picture goes through a **relay**. Both run on your board's server in Docker, on ports 21115–21117/tcp and 21116/udp, and refuse any computer that does not hold the server's public key; nothing goes through a public server. A staff computer can only be controlled, never control another. Until `VIEWER_SERVER` and `VIEWER_KEY` are set, the installers stay as they are.

1. **Install Docker** on the server: `sudo apt install docker.io`.
2. **Set up the ID server and the relay.** On the server, in the `server/` folder, with the board's name:
   ```bash
   sudo bash viewer-server.sh aiworker.example.com
   ```
   It stops with nothing changed when `/etc/ai-worker.env` is missing, or when it has no `OFFICE_NETS` and the server has no Tunnel. Otherwise it builds the image `ai-worker-viewer-server` on the server from `server/viewer-server/Dockerfile` (the open-source server programs, pinned by digest and renamed `aiwv-id` and `aiwv-relay`, so nothing running on the server carries the original name; it downloads a few MB and needs Docker Hub reachable), then opens the ports in ufw only to the networks in `OFFICE_NETS` and to Tunnel (`10.99.0.0/24`) when the server has it (rules marked `ai-worker-viewer`), starts the containers `ai-worker-viewer-id` and `ai-worker-viewer-relay` (they start again with the server), waits for the public key in `/var/lib/ai-worker-viewer-server/id_ed25519.pub`, writes `VIEWER_SERVER` and `VIEWER_KEY` into `/etc/ai-worker.env` and restarts the webhook. Correct result: both containers say `running` and the last lines show the public key. If your provider has a firewall of its own in front of the server, open the same ports there too.
   Staff who work from home or 4G cannot reach the ports opened only to the office. To support them too, run it with `--everywhere` at the end: the ports open to every network, and the server's key and the **Accept** click still guard each session.
   `OFFICE_NETS` often holds a provider's whole range (a `/16` is 65,536 addresses) so that an office's changing IP stays inside. The script says so when it sees a public IPv4 range of `/20` or wider (IPv6 `/40` or wider). To open the ports only to the office itself, give the networks: `--nets "203.0.113.10,10.99.0.0/24"` (Tunnel's range is added by itself when the server has Tunnel).
   From the moment `VIEWER_SERVER` and `VIEWER_KEY` are written, the installers the board hands out set up the Viewer on staff computers; the script says so before it starts. To run the servers first and hand out the Viewer later, add `--server-only`: it leaves `/etc/ai-worker.env` as it is. Run it again without it when you are ready.
3. **Staff computers on Windows:** download the `.msi` again from the Admin page (**Installers**, tab **Staff computers**, **Download for Windows**): the server writes the Viewer settings into it. Installed, it asks once for the computer's administrator rights for the Viewer; saying No skips only the Viewer.
4. **Staff computers on a Mac:** fill in the `viewer` part of your `packaging/company.json` (it is in `packaging/company.example.json`), then build the staff package again and copy the `.dmg` to the server, as in [First deployment](#first-deployment):
   ```json
   "viewer": {"server": "aiworker.example.com", "key": "<the public key the script printed>"}
   ```
   The same build puts the Viewer in the staff Ubuntu `.deb` (x86_64 computers): `packaging/build.sh` takes the package `packaging/viewer-lock.json` pins (`linux-deb`; `VIEWER_DEB_AMD64=<file>` for a test build) into `/opt/ai-worker/setup/viewer/`, with the staff role file and `install-linux.sh`. A `.deb` cannot install another one while apt runs, so it goes in two steps: the package's postinst writes `/etc/ai-worker-viewer/ai-worker-viewer.json` (staff, readable by all, written by root only; a file that says `admin` is left alone), and the setup window's **Remote support** step installs `ai-worker-viewer` through `pkexec`, so Ubuntu asks for the computer's password once (it waits while apt is still busy). It is skipped when that version is already installed. Without a desktop session, or to do it later: `sudo bash /opt/ai-worker/setup/viewer/install-linux.sh`. The Ubuntu file the server makes with Tunnel takes the server's own `VIEWER_SERVER` and `VIEWER_KEY` into the role file. The Viewer installs as `aiworkerviewer` (program, service, menu entry) under `/usr/share/aiworkerviewer`; `sudo apt remove ai-worker` leaves it, `sudo apt purge ai-worker-viewer` removes it. On Ubuntu with Wayland, Ubuntu asks the person to share the screen at each connection; on Xorg it does not. Arm64 Ubuntu computers do not get the Viewer yet.
5. **The admin's Mac** (the side that controls): build `AI-Worker.pkg` with the same two values, `VIEWER_SERVER=aiworker.example.com VIEWER_KEY=<the key> bash packaging/tunnel/build-pkg.sh`, and copy it next to `MENUBAR_MAC_APP` on the server ([Menu bar icon for managers](#menu-bar-icon-for-managers)). For now the Viewer build runs on Apple silicon Macs only; on an Intel Mac the installer leaves the Viewer out. Installed, a right click on the AI Worker icon in the menu bar offers **Open AI Worker Viewer**.
6. **Check.** Once a staff computer has the new installer, it sends its Viewer ID with its next numbers. On the Admin page, **Computers and their keys**, its row shows a **Control** button. Click it on the admin's Mac: the Viewer opens, the person sees the request and clicks **Accept**, and the admin sees the screen.

**Let admins in without asking.** Off until you allow it. On the Admin page, **Computers and their keys**, set **Staff may let admins in without asking** to up to 1, 4, 8 or 12 hours (it asks for your OTP again). A person then picks, in the AI Worker icon of their own computer, 1, 4 or 8 hours or until the end of the day, never longer than you allow. The computer needs the Tunnel and a Viewer of this version or later. While it is on, the **Control** button on its row reads **Control without asking** and opens the session with a password made for that time alone, and **Close door** ends it. Every kind of Viewer connection works, files and terminal too. When the time is up no new session starts, but one already open goes on until it ends; turning it off at either end cuts it at once. Setting 0 closes every door. Each step is in the audit log and every admin chat on Telegram is told. Tell staff before you allow it: [employee-notice.md](employee-notice.md) has a paragraph for it.

**Run it again** to update: the key and the computers' IDs stay, since they live in `/var/lib/ai-worker-viewer-server`. On a server set up by an earlier version, running it again builds the new image and replaces the two containers with ones running `aiwv-id` and `aiwv-relay`; the ports, the ufw rules and the key stay. Keep that folder: with a new key, every installer has to be handed out again. After changing the board's name, run it with the new name and hand out the installers again too.

**Turn it off.** `sudo bash viewer-server.sh --remove` stops both containers, deletes the image and its ufw rules, takes `VIEWER_SERVER` and `VIEWER_KEY` out of `/etc/ai-worker.env` and restarts the webhook; the key is kept (add `--purge` to delete it). The installers handed out from then on no longer set up the Viewer; computers that have it keep it until it is uninstalled there.

**Tried so far.** The script with stand-in `docker`, `ufw` and `systemctl` commands on a Mac: setup, the refusals, `--everywhere`, `--nets`, `--server-only`, the note on wide ranges, running again, and `--remove`. On 2026-12-07, on one production server that already ran the ID server and relay by hand: the key stayed the same, the old ufw rules were replaced by the script's, both containers ran and the webhook restarted. Not tried: IPv6 networks on a real server, and a staff computer reached through the relay from home.

## Releasing an update

1. Change `version` in `.claude-plugin/plugin.json`.
2. On the signing computer, type the key password when asked:
   ```bash
   bash packaging/release.sh
   ```
   This makes the package, manifest and signature in `server/releases/` (outside git).
3. Copy `server/` to the server and run `sudo bash install.sh`.

Employee computers ask the server at most once every 4 hours, and 30 minutes later if it failed. When there is a new version, the bar above the input box shows an `Update` button; after clicking, the Claude desktop app offers **Reopen now**, and elsewhere quit the app completely and open it again. A release only reaches computers installed with version 0.23.0 or newer.

**Safety:** an employee computer installs only when the signature and the checksum are correct, so even a hijacked server cannot hand out a bad package. A computer that cannot check the signature (OpenSSH too old) is only told there is a new version and does not install it. A folder with `.git` never self-updates.

**Rolling back:** release the old version again with a new signature, or on that computer rename the `ai-worker.old` folder next to the plugin folder back to the old name.

**Changing keys:** add the new key to `~/.ai-worker-keys/allowed_signers`, release one version, then sign with the new key from the next version. If the main key leaks, sign at once with the backup key and drop the old key in that version.

## Data sent to the server

Only the team package sends; the normal package sends nothing. The numbers go to the team's own server, not to outsiders.

**Sent:** full name, the email of the AI Lead's account (Claude, Codex or Cursor), a random computer ID, a hardware mark (the computer's own id after a one-way hash, so a reinstalled plugin is still the same computer; never shown on the board), internal IP, number of open sessions, working, waiting for an answer, the model in use, the Claude account quota, tokens and cost per hour, number of tasks given to each assistant, the kinds of helper assistants running, the assistants present on the computer, the plugin version, how many times per hour the plugin stopped or asked about something, and, only where it is turned on, a router mark (6 hex of a salted hash of the router's MAC; `ROUTER_MARK=1` or `"routerMark": true`) and the province a Mac with the location app is in (`PLACE_HINT=1`, never the coordinates) (counts only, never what it was). The server also records the public IP of the sending computer by itself, and keeps the internal IPs each computer used in the last 30 days. It adds cost, tokens and tasks up into one total per person per day and keeps those totals for up to 13 months.

**The connector for Codex, Cursor and Gemini CLI sends:** the full name and email the installer saved, a random computer ID, the time, and for each tool the number of sessions open, working and waiting. The server records the public IP of the sending computer by itself. Nothing else is sent. On the computer, `~/.local/share/ai-worker/connector/` holds the send key (a file only that account can read), one line per open session with the tool's own session id, and the last report. Each tool hands the hook its event, which holds the prompt or the answer; the hook reads the session id and whether the last message ends with a question mark, and keeps neither the prompt nor the answer.

**Not sent:** chat content, questions, answers, chat titles, file names, file contents, project folder names, descriptions of the tasks given to assistants.

**Who can see it:** admins and viewers see names, emails and IPs; the wall screen shows shortened names only. Anyone with sudo on the server can read all the numbers. See `server/README.md`.

On the computer, the session history and numbers are in `~/.local/share/ai-worker/`. Files that look like they hold secrets (.env, key, token...) are recorded by name only, never by content.

To turn sending off on one computer: add `"sharing": { "enabled": false }` to `~/.local/share/ai-worker/config.js`.

## Language

The product comes in English and Vietnamese.

- **Pages** (the on-computer My sessions page, the team board, the admin page): each page has an EN / VI switch, and the choice is remembered in the browser. The first time, the page follows the browser language.
- **Plugin:** the installer saves the `language` field (`"en"` or `"vi"`) in `~/.local/share/ai-worker/user.json`, and the plugin reads it. You can edit that field by hand. The environment variable `AI_WORKER_LANG` (`en` or `vi`) wins over the file.
- **Installers:** `AI_WORKER_LANG=en` or `vi` forces the language. The Mac app has an English / Vietnamese switch on its first screen, set to the Mac's language at first. The Windows installer has the same switch on the first page of its window, set to the Windows language at first; without a window, it and the Ubuntu installer ask for the language first (default English).
- **Server:** the language of each page is the visitor's choice first; `DEFAULT_LANG` (`en` or `vi`) in `/etc/ai-worker.env` sets the language for visitors who have not chosen, otherwise the browser language is used, then English.

## Settings and cost

`~/.local/share/ai-worker/config.js` is created once and is not overwritten by updates: change display names, `usdRate` (default 26000, used only for the Vietnamese display), and turn each assistant on or off with `workers`.

Cost is the figure Claude Code calculates at API prices. On a subscription plan it is a converted cost for comparison, not the money actually charged.

Without Gemini, ChatGPT or Gemma the plugin still runs with Claude alone. The installer asks which helpers to install (the list depends on the AI Lead; with Codex or Cursor as Lead, handing jobs to helpers comes in a later version); Gemma is installed only on a computer that can run `gemma4:26b` (see "Gemma on a server").

No server but a shared drive: leave out `webhook` and set `folders` to the path of the mounted drive. This way there is no admin page and no self-update.

## Protecting against floods (DDoS)

The server limits what one client can use: connections in all and per IP, header size, the life of a connection, memory and threads (`MemoryMax`, `TasksMax`, `LimitNOFILE` in the service file; memory 1 GB, or 45% of the machine with the Go receiver, `WEBHOOK_MEMORY_MB` to set it). So a flood makes this service slow or stops it, without taking the whole server down. No software on the server can stop a large flood, because the traffic fills the network before it arrives.
- **Best:** keep it reachable only from your organisation's network, as the template `server/aiworker.caddy` does.
- **If it must be open to the Internet:** put it behind a protection service such as Cloudflare.
- **nginx instead of Caddy:** set `proxy_set_header X-Forwarded-For $remote_addr;` and `proxy_set_header X-Forwarded-Proto $scheme;`, otherwise visitors can fake their IP and get past the login limits. The webhook trusts these headers from a local proxy; `TRUST_PROXY=0` turns that off.
- **One limit that remains:** everyone in the install package shares `INGEST_KEY`. A computer that already has its own key can no longer be sent for with it, but while `SHARED_KEY_MODE` is `allow` someone holding the package can still enrol a new computer under a false name. If a package leaks, set `SHARED_KEY_MODE=known-only` (no new computer gets in) and revoke on the Admin page any computer that should not be there.
