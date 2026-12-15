#!/usr/bin/env python3
# Runs the shared @@ cases (cases/*.json) through the line reader of each setup window, with no screen, and checks they all end in
# the state the case expects: Ubuntu (Model.take in setup-window.py), Mac (StepLines.swift, built with swiftc), Windows (Read-StepLine
# in install-window.ps1, with pwsh, and with Windows PowerShell 5 when it is there). The rules: docs/SETUP-WINDOW.md.
# Chạy các ca @@ dùng chung (cases/*.json) qua bộ đọc dòng của từng cửa sổ cài, không cần màn hình, và kiểm mọi cửa sổ đều ra đúng
# trạng thái ca đó chờ: Ubuntu (Model.take trong setup-window.py), Mac (StepLines.swift, dựng bằng swiftc), Windows (Read-StepLine
# trong install-window.ps1, bằng pwsh, và bằng Windows PowerShell 5 khi máy có). Quy tắc: docs/SETUP-WINDOW.vi.md.
# Run: python3 tests/setup-window/run_cases.py [--strict] [--only ubuntu,mac,windows,ui]
# Chạy: python3 tests/setup-window/run_cases.py [--strict] [--only ubuntu,mac,windows,ui]
# A reader whose tool is missing here (swiftc, pwsh) is skipped and said so; --strict (CI) makes that a failure.
# Bộ đọc nào thiếu công cụ trên máy này (swiftc, pwsh) thì bỏ qua và báo rõ; --strict (CI) coi đó là lỗi.
import glob
import importlib.util
import json
import os
import shutil
import subprocess
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
DEFAULT = {"steps": [], "manual": [], "notes": [], "codex": "", "gemini": "", "page": "", "locate": "", "skills": 0, "board": "",
           "chrome": False, "outcome": None, "log": []}


def load_cases():
    cases = []
    for path in sorted(glob.glob(os.path.join(HERE, "cases", "*.json"))):
        with open(path, encoding="utf-8") as f:
            for case in json.load(f)["cases"]:
                unknown = set(case["expect"]) - set(DEFAULT)
                if unknown:
                    raise SystemExit("%s: %s: unknown keys %s" % (os.path.basename(path), case["name"], sorted(unknown)))
                cases.append((os.path.basename(path), case))
    return cases


def as_list(v):
    if v is None:
        return []
    return v if isinstance(v, list) else [v]


def normal(state):
    """One window's state in the shape of the cases: the outcome as ok, manual or fail; the log as its lines.
    Trạng thái của một cửa sổ theo dạng của các ca: kết quả là ok, manual hoặc fail; nhật ký là các dòng của nó."""
    out = dict(DEFAULT)
    out.update({k: state[k] for k in DEFAULT if k in state})
    for k in ("steps", "manual", "notes"):
        out[k] = as_list(out[k])
    log = out["log"] if isinstance(out["log"], str) else "\n".join(as_list(out["log"]))
    lines = log.replace("\r\n", "\n").split("\n")
    out["log"] = lines[:-1] if lines and lines[-1] == "" else lines
    out["outcome"] = {"failed": "fail", "": None}.get(out["outcome"], out["outcome"])
    out["skills"] = int(out["skills"] or 0)
    out["chrome"] = bool(out["chrome"])
    return out


def run_ubuntu(all_lines):
    spec = importlib.util.spec_from_file_location("setup_window", os.path.join(ROOT, "packaging", "linux-installer", "setup-window.py"))
    w = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(w)
    out = []
    for lines in all_lines:
        m = w.Model()
        m.start_install()
        for line in lines:
            m.take(line)
        out.append({"steps": ["%s=%s" % (s[0], s[1]) for s in m.steps], "manual": m.manual, "notes": m.notes,
                    "codex": m.codex_command, "gemini": m.gemini_command, "page": m.office_page, "locate": m.locate_path,
                    "skills": m.skills, "board": m.board_names, "chrome": m.chrome_missing, "outcome": m.outcome, "log": m.log})
    return out


def run_mac(all_lines, cases_file, work):
    swiftc = shutil.which("swiftc")
    if not swiftc:
        return None, "swiftc not found"
    exe = os.path.join(work, "driver")
    # with more than one file, swiftc runs top-level code only from a file named main.swift
    # khi có nhiều file, swiftc chỉ chạy mã ở cấp ngoài cùng trong file tên main.swift
    main_file = os.path.join(work, "main.swift")
    shutil.copyfile(os.path.join(HERE, "driver.swift"), main_file)
    build = subprocess.run([swiftc, "-o", exe, os.path.join(ROOT, "packaging", "macos-installer", "StepLines.swift"), main_file],
                           capture_output=True, text=True)
    if build.returncode != 0:
        raise SystemExit("swiftc failed:\n" + build.stdout + build.stderr)
    return json.loads(subprocess.run([exe, cases_file], capture_output=True, check=True).stdout.decode("utf-8")), ""


def run_powershell(shell, cases_file):
    exe = shutil.which(shell)
    if not exe:
        return None, shell + " not found"
    args = [exe, "-NoProfile", "-NonInteractive"]
    if shell == "powershell":
        args += ["-ExecutionPolicy", "Bypass"]
    # -Words: the window must also read every word of the dictionary, keys that differ only in case included
    # -Words: cửa sổ cũng phải đọc đủ mọi chữ của từ điển, kể cả các khoá chỉ khác hoa thường
    with open(os.path.join(ROOT, "packaging", "setup-strings.vi.json"), encoding="utf-8") as f:
        words = len(json.load(f))
    done = subprocess.run(args + ["-File", os.path.join(HERE, "run-cases.ps1"), "-Cases", cases_file, "-Words", str(words)],
                          capture_output=True)
    if done.returncode != 0:
        raise SystemExit("%s failed:\n%s%s" % (shell, done.stdout.decode("utf-8", "replace"), done.stderr.decode("utf-8", "replace")))
    return json.loads(done.stdout.decode("utf-8-sig")), ""


def main():
    args = sys.argv[1:]
    strict = "--strict" in args
    only = None
    if "--only" in args:
        only = set(args[args.index("--only") + 1].split(","))
    cases = load_cases()
    all_lines = [c["lines"] for _, c in cases]
    failures = 0
    skipped = []
    with tempfile.TemporaryDirectory() as work:
        cases_file = os.path.join(work, "cases.json")
        with open(cases_file, "w", encoding="utf-8") as f:
            json.dump(all_lines, f)
        readers = [("ubuntu", "Ubuntu (setup-window.py)", lambda: (run_ubuntu(all_lines), "")),
                   ("mac", "Mac (StepLines.swift)", lambda: run_mac(all_lines, cases_file, work)),
                   ("windows", "Windows (install-window.ps1, pwsh)", lambda: run_powershell("pwsh", cases_file))]
        if os.name == "nt":
            readers.append(("windows", "Windows (install-window.ps1, Windows PowerShell 5)", lambda: run_powershell("powershell", cases_file)))
        for key, name, run in readers:
            if only and key not in only:
                continue
            states, why = run()
            if states is None:
                print("SKIP  %s: %s" % (name, why))
                skipped.append(name)
                continue
            bad = 0
            for (file, case), state in zip(cases, states):
                want = dict(DEFAULT, **case["expect"])
                got = normal(state)
                if got != want:
                    bad += 1
                    diff = {k: (got[k], want[k]) for k in DEFAULT if got[k] != want[k]}
                    print("FAIL  %s: %s: %s\n      got / expected: %s" % (name, file, case["name"], json.dumps(diff, ensure_ascii=False)))
            print("%s  %s: %d cases" % ("ok  " if not bad else "FAIL", name, len(cases)))
            failures += bad
    # the rules of the pages of the Tauri window (packaging/setup-ui/logic.js), with Node
    # các quy tắc của trang cửa sổ Tauri (packaging/setup-ui/logic.js), bằng Node
    if not only or "ui" in only:
        node = shutil.which("node")
        if not node:
            print("SKIP  setup-ui/logic.js: node not found")
            skipped.append("setup-ui")
        else:
            done = subprocess.run([node, os.path.join(HERE, "check-ui.js")], capture_output=True, text=True)
            print((done.stdout + done.stderr).rstrip())
            failures += done.returncode != 0
    if strict and skipped:
        print("--strict: %d reader(s) not run" % len(skipped))
        return 1
    return 1 if failures else 0


if __name__ == "__main__":
    sys.exit(main())
