// Add one MCP server to Cursor's ~/.cursor/mcp.json without touching anything else in it (install-deps.sh calls it).
// Thêm một máy chủ MCP vào ~/.cursor/mcp.json của Cursor mà không đụng tới thứ gì khác trong file (install-deps.sh gọi).
//
//   merge-mcp.js <mcp.json> <name> <server as JSON>
//
// A server of that name already there stays as it is: it may be the person's own. Prints "added" or "kept".
// A file that is not plain JSON, for example one with comments, is left as it is and the program fails.
// Máy chủ cùng tên đã có thì giữ nguyên: có thể là của chính người dùng. In ra "added" hoặc "kept".
// File không phải JSON thuần, ví dụ có chú thích, thì được để nguyên và chương trình báo lỗi.
//
// Runs with what the computer already has: `osascript -l JavaScript` on macOS, `node` elsewhere.
// Chạy bằng thứ máy đã có sẵn: `osascript -l JavaScript` trên macOS, `node` ở nơi khác.

function isObject(v) {
  return !!v && typeof v === 'object' && !Array.isArray(v)
}

// The new text of the file, or null when nothing changes.
// Nội dung mới của file, hoặc null khi không có gì thay đổi.
function merge(text, name, serverText) {
  let data = {}
  if (text !== null && text.trim()) {
    try {
      data = JSON.parse(text.replace(/^﻿/, ''))
    } catch (e) {
      throw new Error('the file is not plain JSON: ' + e.message)
    }
    if (!isObject(data)) throw new Error('the file does not hold a JSON object')
  }
  if (data.mcpServers !== undefined && !isObject(data.mcpServers)) throw new Error('"mcpServers" is not an object')
  const server = JSON.parse(serverText)
  if (!isObject(server)) throw new Error('the server is not a JSON object')
  data.mcpServers = data.mcpServers || {}
  if (data.mcpServers[name] !== undefined) return null
  data.mcpServers[name] = server
  return JSON.stringify(data, null, 2) + '\n'
}

function main(argv, io) {
  const [file, name, serverText] = argv
  if (!file || !name || !serverText) throw new Error('usage: merge-mcp.js <mcp.json> <name> <server as JSON>')
  const out = merge(io.read(file), name, serverText)
  if (out === null) return 'kept'
  io.write(file, out)
  return 'added'
}

if (typeof ObjC !== 'undefined') {
  // macOS: osascript calls run() with the arguments and prints what it returns
  // macOS: osascript gọi run() với các tham số và in ra giá trị trả về
  ObjC.import('Foundation')
  var run = argv =>
    main(argv, {
      read: path => {
        const s = $.NSString.stringWithContentsOfFileEncodingError(path, $.NSUTF8StringEncoding, null)
        return s.isNil() ? null : s.js
      },
      write: (path, text) => {
        if (!$(text).writeToFileAtomicallyEncodingError(path, true, $.NSUTF8StringEncoding, null)) throw new Error('cannot write ' + path)
      },
    })
} else {
  const fs = require('fs')
  try {
    console.log(
      main(process.argv.slice(2), {
        read: path => {
          try {
            return fs.readFileSync(path, 'utf8')
          } catch (e) {
            return null
          }
        },
        write: (path, text) => fs.writeFileSync(path, text),
      }),
    )
  } catch (e) {
    console.error(e.message)
    process.exit(1)
  }
}
