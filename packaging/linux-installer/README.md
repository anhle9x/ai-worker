# Ubuntu installer with a window

Vietnamese: [README.vi.md](README.vi.md).

`setup-window.py` is the setup window of the staff Ubuntu installer. It shows the same screens, words and order as `Install AI Worker.app` on the Mac ([../macos-installer/README.md](../macos-installer/README.md)) and the Windows window (`packaging/install-window.ps1`):

1. **Introduction**, with the English / Vietnamese switch.
2. **AI Lead**: Claude Code (Recommended), Codex or Cursor, each with its state (signed in, not installed...). A missing Claude Code or Codex is installed from here with the official installer; Cursor opens cursor.com/download, then **Look again**. Claude not signed in: **Sign in to Claude** opens the browser, and the window looks again by itself every 3 seconds; **Later** goes on.
3. **Account** (team package, no name yet): the Lead's email, and the display name filled in with the computer account's full name.
4. **Helper assistants**: ChatGPT (Codex), Gemma, Gemini, as on the Mac.
5. **Installation**: one line per step, a progress bar and **Details** with the log.
6. **Done**: what was installed, the notes, **Sign in to ChatGPT**, **Open My sessions when closing**.

The left column stays dark; the right side follows the light or dark theme of Ubuntu, like the Mac window.

## What it needs

Only what Ubuntu 22.04 and 24.04 desktops have: Python 3 and GTK 3 for Python (`python3-gi`, `gir1.2-gtk-3.0`). The `.deb` depends on both, so apt brings them if they are missing. Drawing uses GTK widgets and CSS only: `python3-gi-cairo` is not on a stock 24.04.

## How it runs

- The `.deb` (built by `packaging/build-plugin-deb.py`) puts it in `/opt/ai-worker/setup/` with `setup-strings.vi.json`, the dictionary of all three setup windows (Mac, Windows, Ubuntu; [../../docs/SETUP-WINDOW.md](../../docs/SETUP-WINDOW.md)). Text the Mac never shows (Claude Code installed from the command line, Cursor downloaded by hand) is in that same file.
- The menu entry **Finish AI Worker setup** runs `INSTALL-Linux.sh --window` with no Terminal. `INSTALL-Linux.sh` opens the window when there is a screen and GTK 3 works; with `--window` and no GTK it opens a Terminal with the old questions. Run by hand in a Terminal on a desktop, it opens the window too. `AI_WORKER_NO_WINDOW=1`, no screen, or answers piped in (the tests): the text questions, as before (`ask-install.sh`).
- After `sudo apt install ./file.deb` the postinst opens the window for the person who typed it. sudo drops `WAYLAND_DISPLAY`, so the postinst finds it again in `/run/user/<uid>/`.
- The window runs `install-steps.sh` next to it, exactly as the Mac app: `probe` for what is on the computer, `claude-code` or `codex` to install a missing Lead, then `install` with the answers as `AI_WORKER_*` variables. Lines starting with `@@` change the screen; the others go to **Details**.
- Passwords go through Ubuntu's own box (pkexec): remote support (`viewer/install-linux.sh`) and Ollama for Gemma (`helpers.sh` runs the official script through pkexec when there is no terminal).

## Tests

```bash
python3 tests/linux-installer/test_setup_window.py
```

They check the logic without a screen: the pages, the `@@` lines, the answers given to `install-steps.sh`, that every English text has its Vietnamese in `setup-strings.vi.json`, and that the `.deb` carries the window and opens it with no Terminal.

The window itself is checked by hand on an Ubuntu desktop: open **Finish AI Worker setup**, go through every screen, in English and Vietnamese, light and dark. Without touching the desktop, GTK's Broadway backend shows the window in a browser:

```bash
broadwayd --address 127.0.0.1 :5 &
GDK_BACKEND=broadway BROADWAY_DISPLAY=:5 python3 /opt/ai-worker/setup/setup-window.py
```

Then open `http://127.0.0.1:8085/`.
