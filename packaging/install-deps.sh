#!/bin/bash
# The coding tools, the last part of the install (macOS and Ubuntu): Node.js, then the Playwright and Chrome DevTools MCP servers,
# added to the AI Lead chosen: Claude Code (claude mcp add), Codex (codex mcp add) or Cursor (~/.cursor/mcp.json, merged).
# It must not break the install: anything missing is reported at the end, and as @@note lines for the installer's last screen.
# Công cụ lập trình, phần cuối của việc cài (macOS và Ubuntu): Node.js, rồi hai máy chủ MCP Playwright và Chrome DevTools,
# thêm vào AI Lead đã chọn: Claude Code (claude mcp add), Codex (codex mcp add) hoặc Cursor (~/.cursor/mcp.json, gộp vào).
# Không làm hỏng việc cài: thiếu gì thì báo ở cuối, và thành dòng @@note cho màn hình cuối của bộ cài.
# Use: AI_WORKER_LEAD=claude|codex|cursor CLAUDE=<claude> CODEX=<codex> bash install-deps.sh
# Dùng: AI_WORKER_LEAD=claude|codex|cursor CLAUDE=<claude> CODEX=<codex> bash install-deps.sh
# Lines starting with @@ (@@step node|playwright|chromedevtools, @@note, @@chrome) are for the installer; a Terminal shows them as they are.
# Dòng bắt đầu bằng @@ (@@step node|playwright|chromedevtools, @@note, @@chrome) là cho bộ cài; Terminal hiện nguyên như vậy.
# Two extras are installed only when asked beforehand: AI_WORKER_WITH_STAGESHOW=y, AI_WORKER_WITH_VIDEO=y.
# Hai phần thêm chỉ cài khi được yêu cầu trước: AI_WORKER_WITH_STAGESHOW=y, AI_WORKER_WITH_VIDEO=y.
HERE="$(cd "$(dirname "$0")" && pwd)"
[ -f "$HERE/lang.sh" ] || { echo "lang.sh is missing next to install-deps.sh. / Thiếu lang.sh cạnh install-deps.sh."; exit 1; } # i18n-allow
. "$HERE/lang.sh"
LEAD="${AI_WORKER_LEAD:-claude}"
BIN="$HOME/.local/bin"
mkdir -p "$BIN"
export PATH="$BIN:$HOME/.local/node/bin:/opt/homebrew/bin:/usr/local/bin:$PATH"
MISSING=()
miss() { MISSING+=("$1"); echo "@@note $1"; }
# Reviewed commits: do not take the latest, because this is third-party code that runs on staff computers
# Commit đã rà: không lấy bản mới nhất, vì đây là mã của bên thứ ba chạy trên máy nhân viên
VIDEO_COMMIT=43bd349a136651865ecfa6ea1cf012f6e957d304
STAGESHOW_COMMIT=299140fafd08df55a9c234e610c3f64af3f45531

# If the account cannot write to Homebrew, do not call it: it only shows a red error that worries the user
# Tài khoản không có quyền ghi vào Homebrew thì đừng gọi: chỉ ra lỗi đỏ làm người dùng hoang mang
brew_ok() {
  command -v brew >/dev/null 2>&1 && [ -w "$(brew --prefix)/Cellar" ]
}

node_ok() {
  command -v npm >/dev/null 2>&1 && node -e 'const [a,b]=process.versions.node.split(".").map(Number);process.exit(a>20||(a===20&&b>=19)?0:1)' >/dev/null 2>&1
}

install_node() {
  # stageshow and chrome-devtools-mcp need Node 20.19 or newer: if the computer has an older one, install a new one
  # stageshow và chrome-devtools-mcp cần Node từ 20.19: máy có bản cũ hơn thì cài thêm bản mới
  node_ok && return 0
  if brew_ok; then
    say "Installing Node.js with Homebrew ..." "Cài Node.js bằng Homebrew ..."
    brew install node && hash -r && node_ok && return 0
  fi
  # No admin rights needed: the official build goes to ~/.local/node, and the checksum published by nodejs.org is verified
  # Không cần quyền quản trị: bản chính thức vào ~/.local/node, kiểm mã băm do nodejs.org công bố
  say "Installing Node.js from nodejs.org into ~/.local/node ..." "Cài Node.js từ nodejs.org vào ~/.local/node ..."
  case "$(uname -m)" in arm64 | aarch64) A=arm64 ;; *) A=x64 ;; esac
  case "$(uname -s)" in Darwin) OS=darwin ;; *) OS=linux ;; esac
  DIST_URL=https://nodejs.org/dist/latest-v22.x
  T=$(mktemp -d)
  curl -fsSL -m 60 "$DIST_URL/SHASUMS256.txt" -o "$T/sum" || { rm -rf "$T"; return 1; }
  F=$(sed -n "s/.*\(node-v[0-9.]*-$OS-$A\.tar\.gz\)$/\1/p" "$T/sum" | head -1)
  [ -n "$F" ] && curl -fsSL -m 300 "$DIST_URL/$F" -o "$T/$F" || { rm -rf "$T"; return 1; }
  if [ "$( (sha256sum "$T/$F" 2>/dev/null || shasum -a 256 "$T/$F") | cut -d' ' -f1)" != "$(grep "  $F\$" "$T/sum" | cut -d' ' -f1)" ]; then
    say "The Node.js download does not match its checksum, skipped." "Tải Node.js không khớp mã kiểm tra, bỏ qua."; rm -rf "$T"; return 1
  fi
  rm -rf "$HOME/.local/node"; mkdir -p "$HOME/.local/node"
  tar -xzf "$T/$F" -C "$HOME/.local/node" --strip-components=1 || { rm -rf "$T"; return 1; }
  rm -rf "$T"
  for b in node npm npx; do ln -sf "$HOME/.local/node/bin/$b" "$BIN/$b"; done
  PROFILE="$HOME/.zprofile"; [ "$OS" = linux ] && PROFILE="$HOME/.profile"
  grep -qs '\.local/bin' "$PROFILE" || echo 'export PATH="$HOME/.local/bin:$PATH"' >> "$PROFILE"
  hash -r
  node_ok
}

has_python() { python3 -c 'import sys; sys.exit(0 if sys.version_info[0]==3 else 1)' >/dev/null 2>&1; }

echo
say "== Coding tools ==" "== Công cụ lập trình =="
echo "@@step node"
install_node || miss "$(
say "Node.js: download it from https://nodejs.org, then run the installer again" "Node.js: tải tại https://nodejs.org rồi chạy lại file cài"
)"
if ! has_python; then
  if brew_ok; then brew install python || true; fi
  has_python || miss "$(
say "Python 3 (for ui-ux-pro-max): on a Mac run  xcode-select --install, on Ubuntu  sudo apt install python3" "Python 3 (cho ui-ux-pro-max): trên Mac chạy  xcode-select --install, trên Ubuntu  sudo apt install python3"
)"
fi
# Google Chrome is only checked, never installed (it needs an admin password and, on Ubuntu, Google's own package source);
# @@chrome lets the installer window show it on the Done screen with a download button, in place of an @@note line
# that would say it twice; the list at the end still names it for the Terminal installer
# Google Chrome chỉ được kiểm, không cài (cần mật khẩu quản trị và, trên Ubuntu, kho gói riêng của Google);
# @@chrome để cửa sổ cài hiện nó ở màn Hoàn tất kèm nút tải, thay cho một dòng @@note
# sẽ báo nó hai lần; danh sách cuối bài vẫn ghi nó cho bộ cài Terminal
if ! { [ -d /Applications/"Google Chrome.app" ] || [ -d "$HOME/Applications/Google Chrome.app" ] || command -v google-chrome >/dev/null 2>&1; }; then
  echo "@@chrome"
  MISSING+=("$(
say "Google Chrome (for the web testing skill): download it from https://www.google.com/chrome" "Google Chrome (cho skill kiểm thử web): tải tại https://www.google.com/chrome"
)")
fi

# One MCP server added to the AI Lead. $1 name, $2 the npm package with its version, the rest its own arguments.
# Pinned to the versions tried (2026-11-04): @latest can change how it runs without notice.
# Một máy chủ MCP thêm vào AI Lead. $1 tên, $2 gói npm kèm phiên bản, phần còn lại là tham số của nó.
# Ghim đúng bản đã thử (04/11/2026): @latest có thể đổi cách chạy mà không báo.
add_mcp() {
  local name="$1" pkg="$2" npx path_dir
  shift 2
  npx=$(command -v npx) || return 1
  # The Claude app and the installer window do not have the Terminal PATH: name it, so npx finds the Node just checked
  # App Claude và cửa sổ bộ cài không có PATH của Terminal: ghi rõ, để npx gặp đúng bản Node vừa kiểm
  path_dir="$(dirname "$npx"):/usr/bin:/bin"
  case "$LEAD" in
    codex)
      [ -n "${CODEX:-}" ] || return 1
      "$CODEX" mcp remove "$name" >/dev/null 2>&1 || true
      "$CODEX" mcp add "$name" --env "PATH=$path_dir" -- "$npx" -y "$pkg" "$@" >/dev/null 2>&1
      ;;
    cursor)
      local args="" a
      for a in -y "$pkg" "$@"; do args="$args${args:+,}\"$a\""; done
      mkdir -p "$HOME/.cursor"
      if [ "$(uname -s)" = Darwin ]; then
        /usr/bin/osascript -l JavaScript "$HERE/merge-mcp.js" "$HOME/.cursor/mcp.json" "$name" "{\"command\":\"$npx\",\"args\":[$args],\"env\":{\"PATH\":\"$path_dir\"}}" >/dev/null
      else
        node "$HERE/merge-mcp.js" "$HOME/.cursor/mcp.json" "$name" "{\"command\":\"$npx\",\"args\":[$args],\"env\":{\"PATH\":\"$path_dir\"}}" >/dev/null
      fi
      ;;
    *)
      [ -n "${CLAUDE:-}" ] || return 1
      "$CLAUDE" mcp remove --scope user "$name" >/dev/null 2>&1 || true
      "$CLAUDE" mcp add --scope user "$name" -e "PATH=$path_dir" -- "$npx" -y "$pkg" "$@" >/dev/null 2>&1
      ;;
  esac
}
case "$LEAD" in codex) LEAD_NAME=Codex ;; cursor) LEAD_NAME=Cursor ;; *) LEAD_NAME="Claude Code" ;; esac

echo "@@step playwright"
if command -v npx >/dev/null 2>&1; then
  say "Adding MCP Playwright (web testing) to $LEAD_NAME ..." "Thêm MCP Playwright (test web) vào $LEAD_NAME ..."
  add_mcp playwright @playwright/mcp@0.0.84 --browser chrome || miss "$(
say "MCP Playwright: could not be added to $LEAD_NAME, take a screenshot of this window and send it to your admin" "MCP Playwright: chưa thêm được vào $LEAD_NAME, chụp cửa sổ này gửi người quản trị"
)"
fi
echo "@@step chromedevtools"
if command -v npx >/dev/null 2>&1; then
  say "Adding MCP Chrome DevTools (console, network) to $LEAD_NAME ..." "Thêm MCP Chrome DevTools (xem console, mạng) vào $LEAD_NAME ..."
  add_mcp chrome-devtools chrome-devtools-mcp@1.12.0 || miss "$(
say "MCP Chrome DevTools: could not be added to $LEAD_NAME, take a screenshot of this window and send it to your admin" "MCP Chrome DevTools: chưa thêm được vào $LEAD_NAME, chụp cửa sổ này gửi người quản trị"
)"
fi

# stageshow (sample UI images and animations, from benjitaylor/skills): the source code is MIT, but the app icons and logos
# that come with it belong to their owners (NOTICE.md), so it is installed only when asked for
# stageshow (ảnh và hoạt cảnh giao diện mẫu, từ benjitaylor/skills): mã nguồn MIT, nhưng biểu tượng ứng dụng và logo
# kèm theo thuộc chủ của chúng (NOTICE.md), nên chỉ cài khi được yêu cầu
answer="${AI_WORKER_WITH_STAGESHOW:-n}"
if [ "$answer" = y ] || [ "$answer" = Y ]; then
  D="$HOME/.claude/skills/stageshow"
  if [ -e "$D" ]; then
    say "$D already exists, left as it is." "Đã có $D, giữ nguyên."
  else
    T=$(mktemp -d)
    if curl -fsSL -m 300 "https://codeload.github.com/benjitaylor/skills/tar.gz/$STAGESHOW_COMMIT" -o "$T/s.tgz" \
      && mkdir -p "$D" && tar -xzf "$T/s.tgz" -C "$D" --strip-components=2 "skills-$STAGESHOW_COMMIT/stageshow"; then
      say "Installed stageshow into $D" "Đã cài stageshow vào $D"
      if command -v npm >/dev/null 2>&1; then
        (cd "$D" && npm ci --no-audit --no-fund --loglevel=error) || miss "$(
say "stageshow: go to $D and run  npm ci" "stageshow: vào $D chạy  npm ci"
)"
      else
        miss "$(
say "stageshow: needs Node, then go to $D and run  npm ci" "stageshow: cần Node rồi vào $D chạy  npm ci"
)"
      fi
    else
      rm -rf "$D"; miss "$(
say "stageshow: could not be downloaded, run the installer again when you have internet" "stageshow: tải không được, chạy lại file cài khi có mạng"
)"
    fi
    rm -rf "$T"
  fi
fi

# video-shotcraft (product videos, about 70 MB): the Remotion video tool has its own license and some audio files have an unclear
# source, so it is installed only when asked for
# video-shotcraft (video sản phẩm, khoảng 70 MB): công cụ dựng Remotion có giấy phép riêng và một số file âm thanh chưa rõ
# nguồn, nên chỉ cài khi được yêu cầu
answer="${AI_WORKER_WITH_VIDEO:-n}"
if [ "$answer" = y ] || [ "$answer" = Y ]; then
  D="$HOME/.claude/skills/video-shotcraft"
  if [ -e "$D" ]; then
    say "$D already exists, left as it is." "Đã có $D, giữ nguyên."
  else
    T=$(mktemp -d)
    if curl -fsSL -m 600 "https://codeload.github.com/Vincentwei1021/video-shotcraft/tar.gz/$VIDEO_COMMIT" -o "$T/v.tgz" \
      && mkdir -p "$D" && tar -xzf "$T/v.tgz" -C "$D" --strip-components=1; then
      say "Installed video-shotcraft into $D" "Đã cài video-shotcraft vào $D"
    else
      rm -rf "$D"; miss "$(
say "video-shotcraft: could not be downloaded, run the installer again when you have internet" "video-shotcraft: tải không được, chạy lại file cài khi có mạng"
)"
    fi
    rm -rf "$T"
  fi
  if ! command -v ffmpeg >/dev/null 2>&1; then
    if brew_ok; then brew install ffmpeg || true; fi
    command -v ffmpeg >/dev/null 2>&1 || miss "$(
say "ffmpeg (for video-shotcraft): install Homebrew from https://brew.sh, then run  brew install ffmpeg" "ffmpeg (cho video-shotcraft): cài Homebrew từ https://brew.sh rồi chạy  brew install ffmpeg"
)"
  fi
fi

echo
if [ ${#MISSING[@]} -eq 0 ]; then
  say "All libraries are in place." "Đã đủ thư viện."
else
  say "Still missing, so the related skills cannot run yet:" "Còn thiếu, các skill liên quan chưa chạy được:"
  for x in "${MISSING[@]}"; do echo "  - $x"; done
fi
exit 0
