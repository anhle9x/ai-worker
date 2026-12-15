// The My sessions page as /me opens it: its files, and on Linux its address from web/serve.py.
// Trang Phiên của tôi như /me mở nó: các file của trang, và trên Linux địa chỉ của nó do web/serve.py trả.

/** The page's files the plugin copies next to the session files on every system (config.js is copied once, apart). */
/** Các file của trang plugin chép vào cạnh các file phiên trên mọi hệ thống (config.js chép riêng, một lần). */
export const WEB_FILES = ['index.html', 'i18n.js', 'index.vi.js', 'ops.vi.js', 'ops.js', 'ops.css', 'ops3d.js', 'three.js', 'three.LICENSE', 'serve.py'] as const

/**
 * The page's address in what web/serve.py printed, or undefined when it printed anything else: only
 * http://127.0.0.1:<port>/<secret>/index.html is ever handed to the browser.
 */
/** Địa chỉ trang trong những gì web/serve.py in ra, hoặc undefined khi nó in thứ khác: chỉ http://127.0.0.1:<cổng>/<mã bí mật>/index.html mới được đưa cho trình duyệt. */
export function servedUrl(out: string): string | undefined {
  const line = out.trim()
  const m = /^http:\/\/127\.0\.0\.1:(\d{1,5})\/[A-Za-z0-9_-]{16,64}\/index\.html$/.exec(line)
  return m && Number(m[1]) > 0 && Number(m[1]) < 65536 ? line : undefined
}
