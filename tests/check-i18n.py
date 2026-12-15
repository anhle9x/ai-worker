#!/usr/bin/env python3
"""Checks the two-language rules. Usage: python3 tests/check-i18n.py [--comments] [path prefix ...]
Kiểm các quy tắc hai ngôn ngữ. Cách dùng: python3 tests/check-i18n.py [--comments] [đầu đường dẫn ...]

1. Vietnamese appears only in dictionaries, comments, *.vi.* documents, say "en" "vi" lines, or lines marked i18n-allow.
   Tiếng Việt chỉ nằm trong từ điển, chú thích, tài liệu *.vi.*, dòng say "en" "vi", hoặc dòng có dấu i18n-allow.
2. Every tx("...") text has a Vietnamese entry, and every entry is used.
   Mọi chữ trong tx("...") đều có bản tiếng Việt, và mọi mục trong từ điển đều được dùng.
   The three setup windows (Mac, Windows, Ubuntu) share packaging/setup-strings.vi.json: every text they show is in it, every entry is
   shown by one of them, and an entry keeps the {names} of its English text.
   Ba cửa sổ cài (Mac, Windows, Ubuntu) dùng chung packaging/setup-strings.vi.json: mọi chữ chúng hiện đều có trong đó, mục nào cũng
   được một cửa sổ hiện, và mỗi mục giữ đúng các {tên} của chữ tiếng Anh.
3. With --comments: every comment has an English line followed by a Vietnamese line.
   Khi có --comments: mọi chú thích đều có dòng tiếng Anh rồi đến dòng tiếng Việt.
"""
import ast
import json
import os
import re
import subprocess
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
VI_CHARS = "àáảãạăằắẳẵặâầấẩẫậèéẻẽẹêềếểễệìíỉĩịòóỏõọôồốổỗộơờớởỡợùúủũụưừứửữựỳýỷỹỵđ"
VI_RE = re.compile("[" + VI_CHARS + VI_CHARS.upper() + "]")
SKIP = re.compile(r"(^|/)(three\.js|three\.LICENSE|qrcode\.js|.*\.json)$|^skills/(ui-ux-pro-max|security-audit|browser-testing-with-devtools|codebase-design|diagnosing-bugs|domain-modeling|grilling|improve-codebase-architecture|interview-me|tdd)/")
DICT = re.compile(r"(\.vi\.(js|ts|md|txt|svg)$|webhook_vi\.py$|/vi\.lproj/)")
LINE_COMMENT = {".js": "//", ".cjs": "//", ".mjs": "//", ".go": "//", ".rs": "//", ".h": "//", ".cts": "//", ".ts": "//", ".tsx": "//", ".py": "#", ".sh": "#", ".command": "#", ".ps1": "#", ".caddy": "#", ".yml": "#", ".bat": "::", ".cmd": "::", ".example": "#", ".swift": "//", ".cs": "//", ".java": "//", ".toml": "#"}
TEXT_T = re.compile(r"""\btx\(\s*(?:'((?:\\.|[^'\\])*)'|"((?:\\.|[^"\\])*)"|`((?:\\.|[^`\\])*)`)""")
GROUPS = {
    "server/webhook_vi.py": ["server/webhook.py"] + sorted("server/board/" + f for f in os.listdir(os.path.join(ROOT, "server", "board")) if f.endswith(".py")),
    "server/static/ops.vi.js": ["server/static/ops.js", "server/static/ops3d.js", "server/static/page.js", "server/static/map-common.js",
                                "server/static/map2d.js", "server/static/map25d.js", "server/static/map3d.js"],
    "server/static/admin.vi.js": ["server/static/admin.js"],
    "web/index.vi.js": ["web/index.html"],
    "hooks/lang.vi.ts": ["hooks/activity.ts", "hooks/board.ts", "hooks/boardtool.ts", "hooks/edits.ts", "hooks/guard.ts", "hooks/handoff.ts", "hooks/help.ts", "hooks/office.ts", "hooks/register.tsx", "hooks/team.ts", "hooks/secrets.ts", "hooks/commitscan.ts", "hooks/committrail.ts", "hooks/injection.ts", "hooks/repoconfig.ts", "hooks/answers.ts", "hooks/delegations.ts", "hooks/update.ts", "hooks/voice.ts", "hooks/workers.ts"],
}


SETUP_STRINGS = "packaging/setup-strings.vi.json"
SETUP_SWIFT = ["packaging/macos-installer/main.swift", "packaging/macos-installer/StepLines.swift"]
SETUP_PY = "packaging/linux-installer/setup-window.py"
SETUP_PS = "packaging/install-window.ps1"
# The Windows window: T 'text', New-Label / New-Button <parent> 'text', $W.texts.Add(@(<control>, 'text', ...)), the rows of its choice
# lists @('<id>', 'text', 'text'), and the steps of its left column (welcome = 'text')
# Cửa sổ Windows: T 'chữ', New-Label / New-Button <cha> 'chữ', $W.texts.Add(@(<nút>, 'chữ', ...)), các dòng của danh sách lựa chọn
# @('<mã>', 'chữ', 'chữ'), và các bước ở cột trái (welcome = 'chữ')
PS_STR = r"'((?:[^']|'')*)'"
PS_TEXTS = [re.compile(r"(?:\bT|New-Label\s+\$\w+|New-Button\s+\$\w+)\s+" + PS_STR),
            re.compile(r"texts\.Add\(@\(\$\w+,\s*" + PS_STR),
            re.compile(r"^\s*@\('\w+',\s*" + PS_STR + r",\s*" + PS_STR + r"\)", re.M),
            re.compile(r"\$steps = \[ordered\]@\{ welcome = " + PS_STR)]
# The pages of the Tauri window: t('text'), the left column (TITLES), the helpers (HELPERS) and the main button (text = 'text')
# Các trang của cửa sổ Tauri: t('chữ'), cột trái (TITLES), các trợ lý (HELPERS) và nút chính (text = 'chữ')
SETUP_UI = ["packaging/setup-ui/app.js", "packaging/setup-ui/logic.js"]
JS_STR = r"'((?:[^'\\]|\\.)*)'"
JS_TEXTS = [re.compile(r"\bt\(" + JS_STR), re.compile(r"\btext(?::| =) " + JS_STR),
            re.compile(r"^\s*\w+: \[" + JS_STR + r", " + JS_STR + r"\],?$", re.M)]
# names the windows show as they are, in both languages
# tên các cửa sổ hiện nguyên như vậy, ở cả hai ngôn ngữ
SETUP_NAMES = {"", "Claude Code", "Codex", "Cursor"}


def setup_texts():
    """Every text the three setup windows show, by file.
    Mọi chữ ba cửa sổ cài hiện, theo từng file."""
    out = {}
    for path in SETUP_SWIFT + [SETUP_PY]:
        out[path] = texts_in(path)
    with open(os.path.join(ROOT, SETUP_PS), encoding="utf-8") as f:
        src = f.read()
    steps = re.search(r"\$steps = \[ordered\]@\{([^}]*)\}", src)
    found = set(re.findall(r"= " + PS_STR, steps.group(1))) if steps else set()
    for pattern in PS_TEXTS:
        for m in pattern.findall(src):
            for t in (m if isinstance(m, tuple) else (m,)):
                found.add(t.replace("''", "'"))
    out[SETUP_PS] = found
    for path in SETUP_UI:
        with open(os.path.join(ROOT, path), encoding="utf-8") as f:
            src = f.read()
        found = set()
        titles = re.search(r"const TITLES = \{([^}]*)\}", src)
        if titles:
            found |= set(re.findall(r": " + JS_STR, titles.group(1)))
        for pattern in JS_TEXTS:
            for m in pattern.findall(src):
                found |= set(m if isinstance(m, tuple) else (m,))
        out[path] = {re.sub(r"\\(.)", r"\1", t) for t in found}
    return {path: texts - SETUP_NAMES for path, texts in out.items()}


def check_setup_strings(problems):
    with open(os.path.join(ROOT, SETUP_STRINGS), encoding="utf-8") as f:
        vi = json.load(f)
    used = set()
    for path, texts in sorted(setup_texts().items()):
        used |= texts
        for missing in sorted(texts - set(vi)):
            problems.append("%s: missing Vietnamese for: %s (%s)" % (SETUP_STRINGS, missing[:90], path))
    for extra in sorted(set(vi) - used):
        problems.append("%s: entry no setup window shows: %s" % (SETUP_STRINGS, extra[:90]))
    for key, value in vi.items():
        if VI_RE.search(key):
            problems.append("%s: key is not English: %s" % (SETUP_STRINGS, key[:90]))
        if not value.strip():
            problems.append("%s: empty Vietnamese for: %s" % (SETUP_STRINGS, key[:90]))
        if sorted(re.findall(r"\{\w+\}", key)) != sorted(re.findall(r"\{\w+\}", value)):
            problems.append("%s: the {names} differ in: %s" % (SETUP_STRINGS, key[:90]))


def unescape(s):
    return s.replace("\\'", "'").replace('\\"', '"').replace("\\`", "`").replace("\\n", "\n")


def texts_in(path):
    with open(os.path.join(ROOT, path), encoding="utf-8") as f:
        src = f.read()
    return {unescape(a or b or c) for a, b, c in TEXT_T.findall(src)}


def keys_in(path):
    with open(os.path.join(ROOT, path), encoding="utf-8") as f:
        src = f.read()
    if path.endswith(".py"):
        return set(ast.literal_eval(src[src.index("VI = {") + 5:].strip()).keys())
    keys = re.findall(r"""^\s*(?:'((?:\\.|[^'\\])*)'|"((?:\\.|[^"\\])*)"|`((?:\\.|[^`\\])*)`)\s*:""", src, re.M)
    return {unescape(a or b or c) for a, b, c in keys}


def comment_of(line, marker):
    s = line.strip()
    if s.startswith(marker):
        return s[len(marker):].strip()
    return None


def check_comments(path, lines, marker, out):
    i = 0
    while i < len(lines):
        if comment_of(lines[i], marker) is None or lines[i].lstrip().startswith("#!"):
            i += 1
            continue
        start = i
        block = []
        while i < len(lines) and comment_of(lines[i], marker) is not None:
            block.append(comment_of(lines[i], marker))
            i += 1
        vi = [bool(VI_RE.search(b)) for b in block]
        if not any(vi) or all(vi):
            out.append("%s:%d comment needs English then Vietnamese: %s" % (path, start + 1, block[0][:70]))
        elif vi[0]:
            out.append("%s:%d comment must start with English: %s" % (path, start + 1, block[0][:70]))


def main():
    args = [a for a in sys.argv[1:] if a != "--comments"]
    want_comments = "--comments" in sys.argv
    files = subprocess.check_output(["git", "ls-files", "-co", "--exclude-standard"], cwd=ROOT, text=True).split("\n")
    problems = []
    for path in files:
        if not path or SKIP.search(path) or (args and not any(path.startswith(a) for a in args)):
            continue
        full = os.path.join(ROOT, path)
        if not os.path.isfile(full) or path == "tests/check-i18n.py":
            continue
        try:
            with open(full, encoding="utf-8-sig") as f:
                lines = f.read().split("\n")
        except UnicodeDecodeError:
            continue
        ext = os.path.splitext(path)[1]
        marker = "#" if os.path.basename(path) in (".gitignore", ".gitattributes", "allowed_signers", "Dockerfile") else LINE_COMMENT.get(ext)
        if not DICT.search(path):
            in_block = False
            for n, line in enumerate(lines, 1):
                if not VI_RE.search(line) or "i18n-allow" in line:
                    pass
                elif marker and comment_of(line, marker) is not None:
                    pass
                elif ext == ".css" or in_block:
                    pass
                elif re.match(r"\s*(say|Say-Text|call :say)\b", line):
                    pass
                elif ext == ".py" and ('"""' in line or line.startswith(" ")) and path.endswith(".py") and is_docstring_line(lines, n - 1):
                    pass
                elif re.match(r"\s*(<!--|/\*)", line):
                    pass
                elif path.endswith((".md",)) and line.startswith("description:"):
                    pass
                else:
                    problems.append("%s:%d Vietnamese in code: %s" % (path, n, line.strip()[:80]))
        if want_comments and marker and not DICT.search(path):
            check_comments(path, lines, marker, problems)
    if not args or any(p.startswith(a) for a in args for p in [SETUP_STRINGS, SETUP_PY, SETUP_PS] + SETUP_SWIFT + SETUP_UI):
        check_setup_strings(problems)
    for dict_path, sources in GROUPS.items():
        if args and not any(p.startswith(a) for a in args for p in [dict_path] + sources):
            continue
        keys = keys_in(dict_path)
        used = set()
        for src in sources:
            if os.path.isfile(os.path.join(ROOT, src)):
                used |= texts_in(src)
        for missing in sorted(used - keys):
            problems.append("%s: missing Vietnamese for: %s" % (dict_path, missing[:90]))
        for extra in sorted(keys - used):
            problems.append("%s: entry not used in code: %s" % (dict_path, extra[:90]))
        for key in keys:
            if VI_RE.search(key):
                problems.append("%s: key is not English: %s" % (dict_path, key[:90]))
    print("\n".join(problems) if problems else "OK")
    print("%d problem(s)" % len(problems))
    return 1 if problems else 0


def is_docstring_line(lines, idx):
    quotes = sum(line.count('"""') for line in lines[:idx])
    return quotes % 2 == 1 or '"""' in lines[idx]


if __name__ == "__main__":
    sys.exit(main())
