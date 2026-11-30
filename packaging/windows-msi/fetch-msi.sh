#!/bin/bash
# Fetches AI Worker plugin.msi built by GitHub (job plugin-msi, latest successful run) into server/menubar/AI-Worker-Plugin.msi,
# which the server then hands out to admins with its address, send code and update keys filled in. Needs gh, logged in.
# Lấy AI Worker plugin.msi do GitHub dựng (job plugin-msi, lượt chạy đạt mới nhất) về server/menubar/AI-Worker-Plugin.msi,
# để máy chủ phát cho quản trị kèm địa chỉ, mã gửi và khoá cập nhật của nó. Cần lệnh gh đã đăng nhập.
# Usage: fetch-msi.sh [owner/repository [branch]]. By default the published repository, where Actions run for free; a fork passes its own.
# Cách dùng: fetch-msi.sh [chủ/repo [nhánh]]. Mặc định là repo phát hành, nơi Actions chạy miễn phí; bản fork truyền repo của mình.
# The branch defaults to the tag of the version in .claude-plugin/plugin.json (v<version>), then main; the .msi must hold that version.
# Nhánh mặc định là tag của bản ghi trong .claude-plugin/plugin.json (v<bản>), rồi tới main; gói .msi phải chứa đúng bản đó.
# The .msi carries the plugin of the version it was built from: fetch it again after each release, then copy server/ to the server as usual.
# Gói .msi mang plugin của phiên bản lúc dựng: lấy lại sau mỗi lần phát hành, rồi chép server/ lên máy chủ như thường lệ.
set -euo pipefail
cd "$(dirname "$0")"
repo="${1:-anhle9x/ai-worker}"
version=$(sed -n 's/.*"version": *"\([^"]*\)".*/\1/p' ../../.claude-plugin/plugin.json | head -n 1)
# by default the run of this version's tag: the newest successful run of main can be an older commit when main's own run failed
# mặc định lấy lượt chạy của tag bản này: lượt đạt mới nhất của main có thể là commit cũ hơn khi lượt của main bị trượt
branch="${2:-v$version}"
run=$(gh run list -R "$repo" --workflow test-install.yml --branch "$branch" --status success --limit 1 --json databaseId -q '.[0].databaseId')
if [ -z "$run" ] && [ -z "${2:-}" ]; then
  branch=main
  run=$(gh run list -R "$repo" --workflow test-install.yml --branch main --status success --limit 1 --json databaseId -q '.[0].databaseId')
fi
[ -n "$run" ] || { echo "No successful GitHub run on $repo, branch $branch, yet"; exit 1; }
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
# a run whose Windows jobs were skipped (nothing they test changed) has no .msi: say so instead of failing later
# lượt chạy bỏ qua các việc Windows (không đổi thứ chúng kiểm) thì không có .msi: báo rõ thay vì hỏng ở bước sau
gh run download -R "$repo" "$run" -n ai-worker-plugin-msi -D "$tmp" ||
  { echo "Run $run of $repo has no ai-worker-plugin-msi: open the run, or start the workflow by hand and fetch again"; exit 1; }
# the same placeholder as build-msi.ps1 and server/board/packages.py, exactly once
# đúng chuỗi giữ chỗ của build-msi.ps1 và server/board/packages.py, đúng một lần
placeholder="AIWORKER-COMPANY-$(printf '0%.0s' $(seq 1 2031))"
count=$(LC_ALL=C grep -c -a -o -F "$placeholder" "$tmp/AI Worker plugin.msi" || true)
[ "$count" = "1" ] || { echo "The .msi does not hold the company placeholder exactly once ($count)"; exit 1; }
# the plugin inside must be this version, or the Admin page would hand out an older one under a newer name
# plugin bên trong phải là bản này, nếu không trang Quản trị sẽ phát một bản cũ hơn dưới tên bản mới
LC_ALL=C grep -q -a -F "$version" "$tmp/AI Worker plugin.msi" ||
  { echo "Run $run ($branch) holds no plugin $version: release first, wait for its run, or name a run's branch"; exit 1; }
cp "$tmp/AI Worker plugin.msi" ../../server/menubar/AI-Worker-Plugin.msi
echo "Fetched AI-Worker-Plugin.msi from run $run of $repo, branch $branch ($(wc -c < ../../server/menubar/AI-Worker-Plugin.msi | tr -d ' ') bytes)"
