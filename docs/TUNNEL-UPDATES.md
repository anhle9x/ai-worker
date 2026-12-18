[Tiếng Việt](TUNNEL-UPDATES.vi.md) | English <!-- i18n-allow -->

# Tunnel updates on staff computers

From Tunnel 0.7.0 the Tunnel on a staff computer replaces itself with a newer one the board offers, signed, so a computer is installed by hand only once more. This page says how it works, how to send a new Tunnel, how it goes back on its own, and what to do the day a key is lost.

## How it works

Two programs share the work, so the one being replaced is never the one replacing it.

1. **The Tunnel service** (`aiw-tunnel serve`) asks the board through Tunnel 10 to 40 minutes after it starts, then every 5 to 7 hours (`GET /app/staff/tunnel/<target>`, where target is `windows-amd64`, `windows-arm64`, `mac-arm64`, `mac-x64`, `linux-amd64` or `linux-arm64`). It takes an offer only when the manifest is signed with a key compiled into it, is for its own system and chip, and has both a higher version than its own and a higher serial than the last one installed. It downloads the program, checks its size and SHA-256, runs it with `version` and checks the answer, then hands it over and starts the updater.
2. **The updater** (`aiw-tunnel-update self-update <settings>`) is a copy of the program run by a service of its own (`AIWorkerTunnelUpdate` on Windows, `com.ai-worker.tunnel-update` on a Mac, `ai-worker-tunnel-update.service` on Ubuntu). It writes each step in a journal (`tunnel-update.journal`, next to the settings) before doing it: checked, stopped, backed up, swapped, started. It stops Tunnel, keeps the old program as `.old`, puts the new one in place, starts Tunnel and waits.
3. **Confirmation.** The new Tunnel tells the board how it went (`POST /app/staff/tunnel/state`). An answer from the board can only come through Tunnel, so the answer is the proof: Tunnel then writes `tunnel-confirmed`, and the updater keeps the new program, refreshes its own copy and ends.
4. **Going back.** No confirmation within 10 minutes (time asleep does not count), or a new program that does not start: the updater puts the `.old` program back and starts it. That update is tried again a day later, three times at most.

Tunnel never restarts while someone controls the computer, while "Let admins in without asking" is open (a restart closes the door), or while the Viewer is being updated: it waits and asks again within 20 to 40 minutes.

**Killed or cut off halfway.** The updater's service starts with the computer. After a crash, a kill or a power cut it reads the journal and either goes on or puts the old program back, depending on the step written. Stopped more than three times in the same update, it gives up and goes back. A journal that does not read is treated as a reason to go back, never to go on.

## Sending a new Tunnel

1. Build the programs on the signing computer: `bash packaging/tunnel/build.sh` (Mac and Ubuntu, into `packaging/tunnel/dist`) and `bash packaging/tunnel/build-windows.sh <folder>` (Windows, both chips).
2. Sign them: `WINDOWS_DIR=<folder> bash packaging/sign-tunnel-updates.sh`. It asks for the Viewer update key's password. It checks every program first (system, chip, version, the keys compiled in) and signs nothing if one is missing or wrong. The result goes into `server/menubar/tunnel-updates/`, which is not in git.
3. Copy `server/` to the server as usual.
4. On the Admin page, **Computers and their keys**, tick **Try first** in the Tunnel column of one or two computers. Only those take the update.
5. When their Tunnel column shows the new version running, click **Open to all computers** (asks for the OTP again). Every staff computer takes it at its next check, within 7 hours.

A computer whose new Tunnel went back shows it in red in the Tunnel column, with the reason.

## Keys

Tunnel updates are signed with the **Viewer update key** (`~/.ai-worker-keys/viewer-update`, see [INSTALL.md](INSTALL.md)), under a namespace of their own (`ai-worker-tunnel-update`): a signature made for a Viewer update is refused for a Tunnel update and the other way round.

**The spare key.** A Tunnel built with a spare key also takes an update signed with it. Make it once, on a computer of your choice:

```bash
bash packaging/make-spare-key.sh <folder>
```

It asks you for a password, writes the private half into that folder and the public line into `~/.ai-worker-keys/tunnel-spare-signers`, which every later Tunnel build compiles in. Put the same line into the Actions variable `TUNNEL_SPARE_SIGNERS` of the public repository. Then move the private half off the computer and keep it apart from the Viewer update key. Without a spare key the builds print a Note and only the Viewer update key can sign Tunnel updates.

**The day the Viewer update key is lost or leaks.**

1. Make a new Viewer update key (see [INSTALL.md](INSTALL.md)) and put its line in `~/.ai-worker-keys/viewer-update-signers` and in `VIEWER_UPDATE_SIGNERS`, in place of the old one.
2. Build Tunnel with a higher version: it carries the new key and the spare key.
3. Sign it with the spare key: `KEY=<folder>/tunnel-spare WINDOWS_DIR=<folder> bash packaging/sign-tunnel-updates.sh`.
4. Send it as above. Once every computer runs it, the old key opens nothing: Viewer and Tunnel updates are signed with the new key from then on.

Without a spare key, a lost Viewer update key means installing every computer by hand again.

## Files on a staff computer

Next to the Tunnel settings, in a folder only an administrator writes:

| File | What it holds |
|---|---|
| `tunnel-serial` | The serial of the last update installed |
| `tunnel-update.journal` | The step the updater reached; gone when it ends |
| `tunnel-confirmed` | Written by the new Tunnel once the board answered |
| `tunnel-update.result` | How the last update ended, told to the board at the next start |
| `tunnel-failed` | Serial, tries and time of an update that went back |
| `tunnel.log`, `tunnel-update.log` | Windows only: what the service and the updater did, one older `.old` file kept |
| `update/` | The program downloaded and its manifest, until the updater takes them |

Installing Tunnel by hand stops the updater first and removes these files, so an update in progress never runs over a new install.

## Tests on a Windows virtual machine

Before the first release, on a Windows VM with Tunnel installed and a newer Tunnel signed and ticked **Try first**. Each case ends with Tunnel running, the board reached, and the Tunnel column telling the truth.

| Case | How | Correct result |
|---|---|---|
| Normal update | Wait for the check, or restart the Tunnel service | The new version within a few minutes; **Try first** computers only |
| Not ticked | Untick **Try first**, sign a newer one | No update until **Open to all computers** |
| Kill at each step | `taskkill /f /im aiw-tunnel-update.exe` right after each step appears in the journal (checked, stopped, backed-up, swapped, started) | The service starts the updater again; it goes on or goes back; Tunnel ends running |
| Power off while swapping | Turn the VM off hard while the journal says `backed-up` or `swapped` | After boot, the old or the new Tunnel runs, never none |
| Bad program | Sign a program that exits at once, or one that cannot reach the board (wrong board address compiled in) | Back to the old one within 10 minutes; red in the Tunnel column; tried again after a day, three times at most |
| Bad signature | Change one byte of the manifest on the server | Refused, nothing downloaded or stopped; "update refused: bad signature" |
| Network cut while waiting | Disconnect the VM's network after `started` | Back to the old one after 10 minutes |
| Sleep while waiting | Put the VM to sleep after `started`, wake it after 30 minutes | Time asleep does not count; the update finishes |
| Door open | Open "Let admins in without asking" from the tray | The update waits until the door closes |
| Someone in control | Connect with AI Worker Viewer | The update waits until the session ends |
| Install by hand while waiting | Run the MSI while the journal says `started` | The install wins; no journal left; the updater does not put anything back |
| Older offer | Sign an older version with a newer serial | Not taken |
