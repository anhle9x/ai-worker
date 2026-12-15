// Runs the shared @@ cases through the Mac window's reader (packaging/macos-installer/StepLines.swift), with no window.
// Chạy các ca @@ dùng chung qua bộ đọc của cửa sổ Mac (packaging/macos-installer/StepLines.swift), không cần cửa sổ.
// run_cases.py builds it as main.swift: swiftc -o <out> packaging/macos-installer/StepLines.swift <copy>/main.swift
// run_cases.py dựng nó dưới tên main.swift: swiftc -o <out> packaging/macos-installer/StepLines.swift <bản chép>/main.swift
// Input: a JSON file, a list of cases, each a list of lines. Output: one JSON list of states on stdout.
// Đầu vào: một file JSON, danh sách các ca, mỗi ca là danh sách dòng. Đầu ra: một danh sách JSON các trạng thái ra stdout.
import Foundation

let input = try! Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[1]))
let cases = try! JSONSerialization.jsonObject(with: input) as! [[String]]
var out: [[String: Any]] = []
for lines in cases {
  var run = StepRun()
  for line in lines { run.take(line) }
  out.append([
    "steps": run.steps.map { "\($0.id)=\($0.state.rawValue)" },
    "manual": run.manual, "notes": run.notes,
    "codex": run.codexCommand, "gemini": run.geminiCommand, "page": run.officePage, "locate": run.locatePath,
    "skills": run.skills, "board": run.boardNames, "chrome": run.chromeMissing,
    "outcome": run.outcome?.rawValue ?? NSNull(), "log": run.log,
  ])
}
FileHandle.standardOutput.write(try! JSONSerialization.data(withJSONObject: out))
