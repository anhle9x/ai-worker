#!/bin/bash
# Sets up AI Worker Viewer on a staff Ubuntu computer, as root. packaging/build.sh puts it in setup/viewer/ next to the Viewer package
# (ai-worker-viewer-amd64.deb) and the role file (ai-worker-viewer.json: staff, the ID server and its key).
#   install-linux.sh --role-only   the plugin .deb's postinst: write the role file, nothing else (dpkg holds its lock then)
#   install-linux.sh               the setup window's Viewer step, through pkexec: the role file, then the Viewer package
# The role file goes to /etc/ai-worker-viewer, where only root writes; one that says admin is left as it is, so the plugin never turns an
# admin's Viewer into a staff one. apt may still be busy (the setup window opens while apt finishes installing the plugin): it waits.
# Exit 0: done. 4: no Viewer package next to it. Other: apt failed, its last lines are printed.
# Cài AI Worker Viewer trên máy Ubuntu nhân viên, bằng root. packaging/build.sh đặt file này vào setup/viewer/ cạnh gói Viewer
# (ai-worker-viewer-amd64.deb) và file vai trò (ai-worker-viewer.json: staff, máy chủ ID và khoá của nó).
#   install-linux.sh --role-only   postinst của gói .deb plugin: chỉ ghi file vai trò (lúc đó dpkg đang giữ khoá)
#   install-linux.sh               bước Viewer của cửa sổ thiết lập, qua pkexec: file vai trò, rồi gói Viewer
# File vai trò vào /etc/ai-worker-viewer, chỉ root ghi được; file ghi admin thì để nguyên, để plugin không bao giờ biến Viewer của quản
# trị thành Viewer nhân viên. apt có thể còn bận (cửa sổ thiết lập mở khi apt chưa cài xong plugin): script chờ.
# Thoát 0: xong. 4: không có gói Viewer cạnh nó. Khác: apt hỏng, in mấy dòng cuối của nó.
set -u
HERE="$(cd "$(dirname "$0")" && pwd)"
ROLE_SRC="$HERE/ai-worker-viewer.json"
ROLE="/etc/ai-worker-viewer/ai-worker-viewer.json"
DEB="$HERE/ai-worker-viewer-amd64.deb"
[ "$(id -u)" = 0 ] || { echo "install-linux.sh: run it as root"; exit 1; }

changed=""
if [ -s "$ROLE_SRC" ] && ! grep -q '"role"[[:space:]]*:[[:space:]]*"admin"' "$ROLE" 2>/dev/null && ! cmp -s "$ROLE_SRC" "$ROLE"; then
  install -d -m 755 "$(dirname "$ROLE")" && install -m 644 "$ROLE_SRC" "$ROLE" && changed=1
fi
# a running Viewer reads the role file once, when it starts
# Viewer đang chạy chỉ đọc file vai trò một lần, lúc khởi động
[ -n "$changed" ] && systemctl try-restart aiworkerviewer.service >/dev/null 2>&1
[ "${1:-}" = --role-only ] && exit 0

[ -f "$DEB" ] || { echo "install-linux.sh: no $DEB"; exit 4; }
# DPkg::Lock::Timeout waits on apt 1.9.11 and later; older apt (Ubuntu 18.04) says the lock is taken, so try again, 10 minutes at most
# DPkg::Lock::Timeout chờ được từ apt 1.9.11; apt cũ hơn (Ubuntu 18.04) báo khoá đang bị giữ, nên thử lại, nhiều nhất 10 phút
# A list of packages that is too old names files the mirror no longer has (404): read the lists again once, then try again
# Danh sách gói quá cũ trỏ tới file máy chủ gói không còn (404): đọc lại danh sách một lần, rồi thử lại
tries=0
updated=""
while :; do
  out=$(DEBIAN_FRONTEND=noninteractive apt-get install -y -o DPkg::Lock::Timeout=60 "$DEB" 2>&1) && exit 0
  rc=$?
  tries=$((tries + 1))
  case "$out" in
    *"Could not get lock"*|*"Unable to acquire the dpkg"*|*"Unable to lock"*) [ "$tries" -lt 10 ] && { sleep 5; continue; } ;;
    *"Failed to fetch"*|*"Unable to fetch"*|*"Unable to locate package"*|*"unmet dependencies"*)
      if [ -z "$updated" ]; then
        updated=1
        apt-get update -qq -o DPkg::Lock::Timeout=60 >/dev/null 2>&1
        continue
      fi ;;
  esac
  printf '%s\n' "$out" | tail -5
  exit "$rc"
done
