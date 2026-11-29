// The few ways out of a hook module that are not pure: the plugin's store and the network. register.tsx hands them in from `$`;
// tests hand in fakes. A module that takes these instead of `$` can be tested without the engine.
// Vài lối ra không thuần của một module hook: kho của plugin và mạng. register.tsx đưa chúng vào từ `$`;
// test đưa vào bản giả. Module nhận chúng thay cho `$` thì test được mà không cần engine.

/** The plugin's store, shared by every session on this computer. */
/** Kho của plugin, dùng chung cho mọi phiên trên máy này. */
export type Store = { get(k: string): Promise<unknown>; set(k: string, v: unknown): Promise<void>; delete(k: string): Promise<void> }

/** An answer over the network; `headers` with lower-case names. */
/** Một câu trả lời qua mạng; `headers` với tên viết thường. */
export type Answer = { ok: boolean; status: number; headers?: Record<string, string>; text: string }

/** One request; it rejects when no answer came at all. */
/** Một yêu cầu; nó báo lỗi khi không có câu trả lời nào. */
export type Fetch = (url: string, init: { method: string; headers: Record<string, string>; body?: string }) => Promise<Answer>

/** How long a request to the board may wait for its answer. The engine's fetch has no limit of its own. */
/** Một yêu cầu tới bảng được chờ câu trả lời bao lâu. Lệnh fetch của engine không có giới hạn riêng. */
export const NET_TIMEOUT_MS = 15_000

/** A timer that can be called off, as `$.clock.after` gives. */
/** Một bộ hẹn giờ huỷ được, như `$.clock.after` đưa ra. */
export type After = (ms: number, fn: () => void) => { cancel(): void }

/**
 * `fetch` that gives up after `ms`: a server that takes the connection and never answers then reads as no answer
 * (a rejection), as one that is down does, instead of holding the caller forever. The request itself may go on in the
 * engine; only the wait for it ends.
 */
/** `fetch` bỏ cuộc sau `ms`: máy chủ nhận kết nối rồi không bao giờ trả lời khi đó được đọc như không có câu trả lời (một lỗi), giống máy chủ đã tắt, thay vì giữ nơi gọi mãi mãi. Bản thân yêu cầu có thể vẫn chạy trong engine; chỉ việc chờ nó là dừng. */
export function withTimeout(fetch: Fetch, after: After, ms: number, message: string): Fetch {
  return (url, init) => new Promise<Answer>((resolve, reject) => {
    const timer = after(ms, () => reject(new Error(message)))
    fetch(url, init).then(
      answer => { timer.cancel(); resolve(answer) },
      err => { timer.cancel(); reject(err) },
    )
  })
}
