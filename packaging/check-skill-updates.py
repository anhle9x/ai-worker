#!/usr/bin/env python3
"""Compare each skill taken from another project with its upstream, and bring a change in when a person has said yes.

  python3 packaging/check-skill-updates.py check [--json]   which skills changed upstream since the commit in skill-sources.json
  python3 packaging/check-skill-updates.py diff <skill>     what changed upstream, file by file
  python3 packaging/check-skill-updates.py merge <skill>    bring it in: a three-way merge that keeps the changes made here

Reads GitHub through the gh command (signed in or not), changes only skills/<skill>/ and the commit in skill-sources.json, and
commits nothing. Nothing comes in by itself: a skill is a set of instructions Claude follows, so a person reads each change first.

  So sánh từng skill lấy từ dự án khác với bản gốc, và đưa thay đổi vào khi đã có người đồng ý.

  python3 packaging/check-skill-updates.py check [--json]   skill nào bên gốc đã đổi kể từ commit ghi trong skill-sources.json
  python3 packaging/check-skill-updates.py diff <skill>     bên gốc đã đổi gì, từng file
  python3 packaging/check-skill-updates.py merge <skill>    đưa vào: ghép ba bên, giữ các chỗ đã sửa ở đây

  Đọc GitHub qua lệnh gh (đăng nhập hay không đều được), chỉ đổi skills/<skill>/ và commit trong skill-sources.json, không commit gì.
  Không có gì tự vào: skill là lời dặn Claude làm theo, nên mỗi thay đổi đều phải có người đọc trước.
"""
import base64
import difflib
import json
import os
import subprocess
import sys
import tempfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SOURCES = os.path.join(ROOT, "packaging", "skill-sources.json")


def gh(path: str):
    """One call of the GitHub API through gh; None when GitHub says no (a missing file, a moved repository).
    Một lần gọi API GitHub qua gh; None khi GitHub từ chối (file không còn, repo đã chuyển)."""
    run = subprocess.run(["gh", "api", path], capture_output=True, text=True)
    if run.returncode != 0:
        return None
    return json.loads(run.stdout)


def load() -> dict:
    with open(SOURCES, encoding="utf-8") as f:
        return json.load(f)


def entry(doc: dict, name: str) -> dict:
    for s in doc["skills"]:
        if s["skill"] == name:
            return s
    sys.exit("No skill named %s in packaging/skill-sources.json" % name)


def upstream_file(repo: str, path: str, ref: str):
    """The bytes of one upstream file at a commit, or None when it is not there.
    Nội dung một file bên gốc tại một commit, hoặc None khi không có."""
    got = gh("repos/%s/contents/%s?ref=%s" % (repo, path, ref))
    if not isinstance(got, dict) or got.get("type") != "file":
        return None
    if got.get("encoding") == "base64":
        return base64.b64decode(got["content"])
    # a file over 1 MB comes without its content: read it through its blob
    # file trên 1 MB không kèm nội dung: đọc qua blob của nó
    blob = gh("repos/%s/git/blobs/%s" % (repo, got["sha"]))
    return base64.b64decode(blob["content"]) if blob else None


def compare(s: dict) -> dict:
    """What changed upstream under the skill's folder since its pinned commit.
    Bên gốc đã đổi gì trong thư mục của skill kể từ commit đã ghi."""
    meta = gh("repos/%s" % s["repo"])
    if not meta:
        return {"skill": s["skill"], "state": "repository not found", "files": []}
    branch = meta["default_branch"]
    license_id = (meta.get("license") or {}).get("spdx_id") or "none"
    head = gh("repos/%s/commits/%s" % (s["repo"], branch))
    diff = gh("repos/%s/compare/%s...%s" % (s["repo"], s["commit"], head["sha"]))
    prefix = s["path"].rstrip("/") + "/"
    files = [f for f in (diff or {}).get("files", []) if f["filename"].startswith(prefix) or f.get("previous_filename", "").startswith(prefix)]
    commits = [c for c in (diff or {}).get("commits", []) if any(f["filename"].startswith(prefix) for f in files)]
    # a file whose upstream content is already the one here changed nothing for this copy (it was taken later than its pin)
    # file mà nội dung bên gốc đã giống hệt bản ở đây thì không đổi gì cho bản này (nó được lấy về muộn hơn commit đã ghi)
    here = os.path.join(ROOT, "skills", s["skill"])
    fresh = []
    for f in files:
        local = os.path.join(here, f["filename"][len(prefix):])
        if f["status"] != "removed" and os.path.isfile(local):
            with open(local, "rb") as h:
                if h.read() == upstream_file(s["repo"], f["filename"], head["sha"]):
                    continue
        fresh.append(f)
    files = fresh
    still = gh("repos/%s/contents/%s/SKILL.md?ref=%s" % (s["repo"], s["path"], head["sha"])) is not None
    state = "folder moved or removed upstream" if not still else ("changed" if files else "up to date")
    return {"skill": s["skill"], "repo": s["repo"], "state": state, "license": license_id, "head": head["sha"],
            "headDate": head["commit"]["committer"]["date"], "pinned": s["commit"], "pinnedHow": s.get("pinned", ""),
            "commitsAhead": (diff or {}).get("ahead_by", 0), "commits": len(commits),
            "files": [{"file": f["filename"][len(prefix):], "status": f["status"], "added": f["additions"], "removed": f["deletions"]} for f in files]}


def cmd_check(as_json: bool) -> None:
    doc = load()
    rows = [compare(s) for s in doc["skills"]]
    if as_json:
        print(json.dumps(rows, indent=1, ensure_ascii=False))
        return
    for r in rows:
        if r["state"] != "changed":
            print("%-30s %s" % (r["skill"], r["state"]))
            continue
        print("%-30s changed: %d files, licence %s, newest %s" % (r["skill"], len(r["files"]), r["license"], r["headDate"][:10]))
        for f in r["files"]:
            print("    %-9s %s (+%d -%d)" % (f["status"], f["file"], f["added"], f["removed"]))


def cmd_diff(name: str) -> None:
    s = entry(load(), name)
    r = compare(s)
    print("%s: %s → %s (%s), licence %s" % (name, s["commit"][:7], r.get("head", "")[:7], r["state"], r.get("license")))
    for f in r["files"]:
        path = s["path"] + "/" + f["file"]
        old = upstream_file(s["repo"], path, s["commit"]) or b""
        new = upstream_file(s["repo"], path, r["head"]) or b""
        try:
            lines = difflib.unified_diff(old.decode().splitlines(True), new.decode().splitlines(True), "upstream@" + s["commit"][:7] + "/" + f["file"], "upstream@" + r["head"][:7] + "/" + f["file"])
            sys.stdout.writelines(lines)
        except UnicodeDecodeError:
            print("(binary file %s changed)" % f["file"])


def cmd_merge(name: str) -> None:
    """For each upstream change: base = upstream at the pinned commit, theirs = upstream now, ours = the file here.
    git merge-file keeps both sides where they do not touch; where they do, it leaves conflict marks to resolve by hand.
    Với mỗi thay đổi bên gốc: base = bản gốc ở commit đã ghi, theirs = bản gốc bây giờ, ours = file ở đây.
    git merge-file giữ cả hai bên khi không đụng nhau; chỗ đụng nhau thì để dấu xung đột cho người sửa tay."""
    doc = load()
    s = entry(doc, name)
    r = compare(s)
    if r["state"] != "changed":
        sys.exit("%s: %s, nothing to bring in" % (name, r["state"]))
    here = os.path.join(ROOT, "skills", name)
    conflicts, removed, skipped = [], [], []
    with tempfile.TemporaryDirectory() as tmp:
        for f in r["files"]:
            target = os.path.join(here, f["file"])
            if f["status"] == "removed":
                removed.append(f["file"])
                continue
            new = upstream_file(s["repo"], s["path"] + "/" + f["file"], r["head"])
            if new is None:
                continue
            old = upstream_file(s["repo"], s["path"] + "/" + f["file"], s["commit"])
            # a new file in a folder this copy does not have (upstream's own tests, say) is told, not added
            # file mới trong thư mục mà bản ở đây không có (ví dụ bộ kiểm riêng của bên gốc) thì báo, không thêm
            if not os.path.exists(target) and not os.path.isdir(os.path.dirname(target)):
                skipped.append(f["file"])
                continue
            if old is None or not os.path.exists(target):
                os.makedirs(os.path.dirname(target), exist_ok=True)
                with open(target, "wb") as out:
                    out.write(new)
                continue
            base, theirs = os.path.join(tmp, "base"), os.path.join(tmp, "theirs")
            for p, data in ((base, old), (theirs, new)):
                with open(p, "wb") as out:
                    out.write(data)
            run = subprocess.run(["git", "merge-file", "-L", "here", "-L", "upstream before", "-L", "upstream now", target, base, theirs])
            if run.returncode:
                conflicts.append(f["file"])
    s["commit"] = r["head"]
    s["pinned"] = "same content"
    with open(SOURCES, "w", encoding="utf-8") as out:
        out.write(json.dumps(doc, indent=2, ensure_ascii=False) + "\n")
    print("%s: brought in up to %s" % (name, r["head"][:7]))
    for f in conflicts:
        print("    conflict to resolve by hand: skills/%s/%s" % (name, f))
    for f in removed:
        print("    removed upstream, kept here (delete it yourself if it should go): skills/%s/%s" % (name, f))
    for f in skipped:
        print("    new upstream in a folder this copy does not have, not added: %s" % f)


def main() -> None:
    args = sys.argv[1:]
    if args[:1] == ["check"]:
        cmd_check("--json" in args)
    elif len(args) == 2 and args[0] in ("diff", "merge"):
        (cmd_diff if args[0] == "diff" else cmd_merge)(args[1])
    else:
        sys.exit(__doc__.split("\n\n")[1])


if __name__ == "__main__":
    main()
