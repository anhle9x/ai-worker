// Pixel office (browser view and pane): watches the ai-workers MCP calls (Gemini, ChatGPT, Gemma,
// Nano Banana) and the main turn, and draws who is working on what.
// Privacy: only a fixed kind label per task is kept; prompts and results never
// leave the hook.
// Văn phòng pixel (trang trình duyệt và khung): theo dõi các lệnh gọi MCP ai-workers (Gemini, ChatGPT, Gemma,
// Nano Banana) và lượt chính, rồi vẽ ai đang làm gì.
// Riêng tư: chỉ giữ một nhãn loại cố định cho mỗi việc; lời nhắc và kết quả không bao giờ
// rời khỏi hook.
import { atom, read, update } from 'claude-code'
import type { EngineInterface, Register, ToolCallResult } from 'claude-code'

import type { Activity, BlockKind, Job, TeamState, WorkerId } from '../types'
import { MAX_SHOT_BYTES, applyPlan, describeTool, finishPlan, folderName, mergeActivity, savedActivity, sayEntry, shotFile, shotName, staleSessionFiles, unusedShots, youEntry } from './activity'
import { EDIT_TOOLS, addUsage, buildFileEdit, compactKeepInstructions, compactedNotice, contextAdvice, contextFill, contextNoteForClaude, contextWarning, costDelta, formatUsd, shortCount, toUsage } from './edits'
import { answerModel, buildMachineSummary, parseViewerId, viewerPrograms, PACE_MIN_MS, quotaWarning, HARDWARE_ID_PROBES, hardwareMark, LAN_IP_PROBES, mergeShare, parseDefaultGateway, parseLocate, parseNeighborMac, ROUTER_PROBES, routerMark, mergeTeam, newDeviceId, OPEN_MS, parseHardwareId, parseLanIp, parseSessionFile, permissionPrompted, readShareConfig, SHARE_OFF, SHARE_WARN_MS, needsRelink, shareProblem, shareWarning, signedInEmail, signInAgain, toQuota } from './team'
import { chatTitle, cleanTitle, newTitles, nextTitle, notePrompt, noteRename, titleDue } from './titles'
import { lastCost, logSpend, readLedger, rememberCost, repairLedgerOnce, writeLedger, writeLongSpend, type LedgerIo } from './ledger'
import { DEVICE_KEY, GEMMA_BOARD_KEY, PLACE_ASKED_KEY, POLICY_BOARD_KEY, ROUTER_ASKED_KEY, send, type SendMem, type SendTarget } from './send'
import { NET_TIMEOUT_MS, withTimeout, type Fetch, type Store } from './io'
import type { ShareConfig } from './team'
import { DESKTOP_BUNDLE_ID, DETACH_PERL, LINUX_DETACH, LINUX_FIND_SCRIPT, LINUX_RESTART_SCRIPT, RESTART_SCRIPT, WINDOWS_FIND_SCRIPT, WINDOWS_HELPER, WINDOWS_RESTART_SCRIPT, WINDOWS_CLAUDE_SCRIPT, UNIX_CLAUDE_SCRIPT, claudeCandidate, isClaudeCodeVersion, findHostApp, parseLinuxHost, parseWindowsHost, parseHash, hasSigningKeys, parseSignatureResult, parseManifest, releaseKeys, shouldOfferUpdate, versionOlder, autoInstallDue, UPDATE_STATES, type SignatureResult, type Manifest, type UpdatePolicy, type UpdateState } from './update'
import { AGY_BRAIN, IMAGE_DIR, IMAGE_SCHEMA, IMAGE_SETTLE_MS, OLLAMA_URL, GEMMA_MODEL, gemmaLabel, gemmaWorkers, gemmaTarget, gemmaFallsBack, gemmaFellBack, readGemmaMode, GEMMA_REST_MS, gemmaServerAnswer, gemmaServerArgv, readGemmaServer, PROMPT_LEVEL_SCHEMA, PROMPT_SCHEMA, WORKER_TIMEOUT_MS, imageArgv, imageTargets, newImages, safeImageName, sendingNeedsAsking, sendingRefusal, agyArgv, pickAgyModel, codexArgv, codexInput, codexUpdateDue, CODEX_UPDATE_TIMEOUT_MS, isBatchLauncher, delegationRules, gemmaAnswer, gemmaRequest, mcpConfigured, ownTools, pickGemma } from './workers'
import type { GemmaMode, GemmaServer, OwnWorkers } from './workers'
import { pageLanguageScript, setLang, tx } from './lang'
import { BOARD_SCHEMA, BOARD_TOOL, boardToolDescription, boardUserAgent } from './board'
import { readBoard, readPairing, runBoard as runBoardOn, type BoardIo } from './boardtool'
import { buildHelp, skillLine } from './help'
import { voiceSettingsCommand, voiceSteps } from './voice'
import { WEB_FILES, servedUrl } from './page'
import { type Danger, dangerNote, dangerQuestion, destructiveCommand } from './guard'
import { approveKind, approvePlace, askKey, askPhone, landing, type ApproveKind, type ApprovePlace, type PhoneIo, type PlaceIo } from './approve'
import { SHELL_KEY_MS, checkAnswer as checkSealed, newShellCode, sealAsk, shellKeys, shownCode } from './shellbox'
import { nearEnough, projectRoots, shellGate, type StayReason } from './shellgate'
import { findSecrets, secretRefusal } from './secrets'
import { commitIn, commitQuestion, diffCommand, newFileDiffCommand, secretsInDiff, untrackedCommand } from './commitscan'
import { trailNote, trailProblems } from './committrail'
import { OUTSIDE_TEXT_TOOL, findInjection, injectionNote, injectionToast } from './injection'
import { findRepoConfig, readRepoFiles, rememberRepo, repoKey, repoNews, repoNote, repoToast } from './repoconfig'
import type { RepoSeen } from './repoconfig'
import { answerFlags, answerNote, answerToast, checkAnswer } from './answers'
import { addDelegation, delegationTool, makeDelegation, newSalt, promptHash, recentDelegations } from './delegations'
import { handoffSection, newestNotes, noteName } from './handoff'
import type { HandoffNote } from './handoff'
import type { VoiceSystem } from './voice'
import type { SkillLine } from './help'
import { BADGE_MS, BRAND, FX_MS, WORKERS, applyConfig, setInstalled, buildOfficeSvg, clockLabel, dayLabel, formatSecs, workerView, assistantName } from './office'
import type { OfficeConfig } from './office'

const PANE = 'ai-worker'
const MAX_JOBS = 40
const MAX_EDITS = 30
const MAX_ACTIVITY = 80
const PLAN_TOOL = /(^|__)update_plan$/

/** Adds a feed line in time order: a step's text is stamped when the step began, so it lands before the tool calls that ran while it streamed. */
/** Thêm một dòng vào luồng hoạt động theo thứ tự thời gian: chữ của một bước được đóng dấu lúc bước bắt đầu, nên nó nằm trước các lệnh gọi công cụ chạy trong lúc nó đang phát. */
function pushActivity(s: TeamState, a: Activity): TeamState {
  const list = [...(s.activity ?? [])]
  let i = list.length
  while (i > 0 && (list[i - 1]?.at ?? 0) > a.at) i--
  list.splice(i, 0, a)
  return { ...s, activity: list.slice(-MAX_ACTIVITY) }
}
/** The question box a turn can end with (the desktop app's next-step ask). */
/** Hộp câu hỏi mà một lượt có thể kết thúc bằng nó (câu hỏi bước tiếp của app trên máy tính). */
const WRAP_UP = /(^|__)wrap_up$/

const initial: TeamState = { jobs: [], now: 0 }
const team = atom({ plugin: 'ai-worker', key: 'team' } as const, initial)

/** The label of a task, read when the task starts so it follows the language in use. */
/** Nhãn của một việc, đọc lúc việc bắt đầu để nó theo ngôn ngữ đang dùng. */
type Op = { worker: WorkerId; isAsk: boolean; kind: () => string }
const KIND_GEMINI = () => tx('Gemini task')
const KIND_IMAGE = () => tx('Drawing an image')
const KIND_REVIEW = () => tx('Code review')
const KIND_LOCAL = () => tx('Working on this computer')
const OPS: Record<string, Op> = {
  ask_gemini: { worker: 'gemini', isAsk: true, kind: KIND_GEMINI },
  generate_image: { worker: 'gemini', isAsk: true, kind: KIND_IMAGE },
  ask_chatgpt: { worker: 'chatgpt', isAsk: true, kind: KIND_REVIEW },
  ask_local: { worker: 'gemma', isAsk: true, kind: KIND_LOCAL },
  get_gemini_result: { worker: 'gemini', isAsk: false, kind: KIND_GEMINI },
  get_image_result: { worker: 'gemini', isAsk: false, kind: KIND_IMAGE },
  get_chatgpt_result: { worker: 'chatgpt', isAsk: false, kind: KIND_REVIEW },
  get_local_result: { worker: 'gemma', isAsk: false, kind: KIND_LOCAL },
}
const WORKER_TOOL = /^mcp__(?:ai-workers|ask-gemini|ai-worker)__([a-z_]+)$/
const OWN_TOOL = /^mcp__ai-worker__(ask_local|ask_chatgpt|ask_gemini|generate_image)$/
// helpers whose text leaves this computer, served by the plugin or by a separate ai-workers server
// các trợ lý mà chữ gửi cho chúng rời khỏi máy này, do plugin phục vụ hoặc do một server ai-workers riêng
const OUTSIDE_HELPER = /^mcp__ai-workers?__(ask_chatgpt|ask_gemini|generate_image)$/

// the question for a `git commit` whose added lines hold a secret, or undefined; asked once per command, since the
// permission box and the check both want it a moment apart
// câu hỏi cho một lệnh `git commit` mà các dòng thêm vào có bí mật, hoặc undefined; mỗi lệnh chỉ hỏi git một lần, vì
// hộp xin phép và bước kiểm đều cần nó cách nhau một lúc
const commitChecked = new Map<string, { at: number; question?: string }>()
async function commitSecretQuestion($: EngineInterface, command: string): Promise<string | undefined> {
  const run = commitIn(command)
  if (!run) return undefined
  const now = await $.clock.now()
  const seen = commitChecked.get(command)
  if (seen && now - seen.at < 15_000) return seen.question
  let question: string | undefined
  try {
    const home = (await $.env.get('HOME')) || (await $.env.get('USERPROFILE')) || ''
    const dir = run.dir.startsWith('~') ? home + run.dir.slice(1) : run.dir
    const where = dir ? { cwd: dir } : {}
    let r = await $.process.run(diffCommand(run), { ...where, timeoutMs: 10_000 })
    // a repository with no commit yet has no HEAD: what is staged is then all there is
    // repo chưa có commit nào thì không có HEAD: khi đó chỉ có phần đã stage
    if (r.exitCode !== 0 && run.added) r = await $.process.run(diffCommand({ dir: run.dir, all: false }), { ...where, timeoutMs: 10_000 })
    let diff = r.exitCode === 0 ? r.stdout : ''
    // the new files an add earlier in the line will stage, each read as a diff that adds every line (at most 50)
    // các file mới mà lệnh add đứng trước trong dòng sẽ stage, mỗi file đọc như một diff thêm mọi dòng (tối đa 50)
    const listing = untrackedCommand(run)
    if (listing) {
      const list = await $.process.run(listing, { ...where, timeoutMs: 10_000 })
      const files = list.exitCode === 0 ? list.stdout.split('\0').filter(Boolean).slice(0, 50) : []
      for (const file of files) {
        // git diff --no-index ends with 1 when the two sides differ, which they always do here
        // git diff --no-index kết thúc với 1 khi hai bên khác nhau, ở đây luôn khác
        const one = await $.process.run(newFileDiffCommand(file), { ...where, timeoutMs: 10_000 })
        if (one.exitCode === 0 || one.exitCode === 1) diff += '\n' + one.stdout
      }
    }
    const found = secretsInDiff(diff)
    if (found.length) question = commitQuestion(found)
  } catch {
    // git could not be asked: the commit goes on as the rules beneath say
    // không hỏi được git: commit đi tiếp theo các quy tắc bên dưới
  }
  commitChecked.clear()
  commitChecked.set(command, { at: now, question })
  return question
}

// the commit message check (committrail.ts): HEAD before a git commit runs, then the new commit's message once it has
// kiểm lời commit (committrail.ts): HEAD trước khi một lệnh git commit chạy, rồi lời của commit mới khi nó đã chạy
type TrailStart = { where: { cwd?: string }; head: string }
async function trailStart($: EngineInterface, command: string): Promise<TrailStart | undefined> {
  const run = commitIn(command)
  if (!run) return undefined
  try {
    const home = (await $.env.get('HOME')) || (await $.env.get('USERPROFILE')) || ''
    const dir = run.dir.startsWith('~') ? home + run.dir.slice(1) : run.dir
    const where = dir ? { cwd: dir } : {}
    const r = await $.process.run(['git', 'rev-parse', '--verify', '-q', 'HEAD'], { ...where, timeoutMs: 5_000 })
    // a repository with no commit yet has no HEAD: any commit made is new
    // repo chưa có commit nào thì không có HEAD: commit nào được tạo cũng là mới
    return { where, head: r.exitCode === 0 ? r.stdout.trim() : '' }
  } catch {
    return undefined
  }
}
async function trailEnd($: EngineInterface, start: TrailStart): Promise<string | undefined> {
  try {
    const head = await $.process.run(['git', 'rev-parse', '--verify', '-q', 'HEAD'], { ...start.where, timeoutMs: 5_000 })
    // no new commit (it failed, or nothing to commit): nothing to say
    // không có commit mới (hỏng, hoặc không có gì để commit): không có gì để nói
    if (head.exitCode !== 0 || head.stdout.trim() === start.head) return undefined
    const log = await $.process.run(['git', 'log', '-1', '--format=%B'], { ...start.where, timeoutMs: 5_000 })
    const problems = log.exitCode === 0 ? trailProblems(log.stdout) : []
    return problems.length ? trailNote(problems) : undefined
  } catch {
    return undefined
  }
}

const PENDING = /job_id:\s*([A-Za-z0-9_-]+)/

/** A label for a Gemini task from keywords only; the prompt itself is not kept. */
/** Nhãn cho một việc của Gemini chỉ từ từ khoá; chính lời nhắc không được giữ. */
function geminiKind(prompt: unknown): string {
  const p = typeof prompt === 'string' ? prompt.toLowerCase() : ''
  if (/phản biện|ý kiến|góp ý|đánh giá|critique|review|opinion|feedback|evaluate/.test(p)) return tx('Critique') // i18n-allow
  if (/tra cứu|tìm|search|nguồn|mới nhất|giá|phiên bản|look up|find|source|latest|price|version/.test(p)) return tx('Web research') // i18n-allow
  if (/tóm tắt|summar/.test(p)) return tx('Summary') // i18n-allow
  return KIND_GEMINI()
}

const CLAUDE_TOOLS = (): Record<string, string> => ({
  Read: tx('Read file'), Edit: tx('Edit file'), Write: tx('Write file'), Bash: tx('Run command'), Grep: tx('Search code'),
  Glob: tx('Find files'), WebSearch: tx('Web search'), WebFetch: tx('Read web page'), Agent: tx('Delegate to assistant'), Skill: tx('Open skill'),
  Artifact: tx('Publish page'), AskUserQuestion: tx('Ask you'),
})
function claudeLabel(tool: string): string {
  const known = CLAUDE_TOOLS()[tool]
  if (known) return known
  if (/firecrawl|search/i.test(tool)) return tx('Web search')
  if (/Browser|browser|playwright|chrome/.test(tool)) return tx('Use browser')
  return tx('Working')
}
/** What Claude is doing while it starts a subagent: the helper by its type and the model asked for, when the call names one. */
/** Claude đang làm gì khi khởi tạo một trợ lý con: trợ lý theo loại và mô hình được yêu cầu, khi lệnh gọi có nêu. */
function agentLabel(args: Record<string, unknown>): string {
  const type = typeof args.subagent_type === 'string' ? args.subagent_type.trim().slice(0, 40) : ''
  const name = assistantName(type || 'general-purpose', typeof args.model === 'string' ? args.model : undefined)
  return name === 'general-purpose' ? tx('Delegate to assistant') : tx('Handing work to {worker}', { worker: name })
}
const WORKER_NAME: Record<WorkerId, string> = { claude: 'Claude', gemini: 'Gemini', chatgpt: 'ChatGPT', gemma: 'Gemma' }

// The browser view reads these files; they hold kind labels, times, token
// counts and edited-file diffs (secret-looking files by name only).
// Each session writes sessions/<id>.js; sessions.js lists the ids.
// Trang trình duyệt đọc các file này; chúng chứa nhãn loại việc, thời gian, số
// token và phần khác biệt của file đã sửa (file trông như chứa bí mật chỉ có tên).
// Mỗi phiên ghi sessions/<id>.js; sessions.js liệt kê các id.
const WEB_DIR = '/.local/share/ai-worker'
const UPDATE_KEY = 'update'
const sharedRules = () => [
  tx('# How to work with the user'),
  tx('- When guiding the user through steps, every step must say: where to do it (which app, link or computer), what to click, and what the right result looks like. Explain any technical word right away in plain words.'),
  tx('- Do not send to outside AI services (ChatGPT, Gemini...): names or personal information, internal documents, unpublished team figures, keys, passwords, internal addresses.'),
  tx('- Split work across many assistants that check each other only when the task is large or hard to undo, and first ask the user one question with buttons saying what the task is, why, and that it uses a lot of quota; once agreed, run exactly that task. Do not make the user turn on the Ultracode switch.'),
  tx('- If the user pastes something that looks like a password, a key or someone else\'s personal data, point it out before going on.'),
  tx('- When the user wants to speak instead of typing, or asks how to dictate in Vietnamese or another language: tell them to type `/ai-worker:voice`. It opens the dictation settings of their computer and shows the steps; do not walk them through the settings yourself.'),
  tx('- After changing an interface, open the real page and look at both the desktop and the phone size before saying it is done; if you could not look, say clearly that you did not.'),
  tx('- Facts such as prices, dates, versions and rules: open at least one original source to check and name the source; if you could not check, say clearly "not verified".'),
  tx('- End with one clear recommendation and the reason for it, not just a list of options for the user to choose from.'),
].join('\n')
const UPDATE_EVERY_MS = 4 * 3_600_000
const UPDATE_RETRY_MS = 30 * 60_000
// below the lowest version the board wants, the computer looks again sooner, so the band comes back soon after a restart
// dưới bản thấp nhất bảng muốn, máy nhìn lại sớm hơn, để dải nhắc quay lại sớm sau khi mở lại app
const UPDATE_BELOW_MIN_MS = 30 * 60_000
const LIST_EVERY_MS = 30_000
let webDir: string | undefined
let me: { id: string; name: string } | undefined
/** Images pasted into the prompt being submitted, until its turn starts. */
/** Số ảnh được dán vào lời nhắc đang gửi, cho tới khi lượt của nó bắt đầu. */
let pastedImages = 0
/** The copies of those images kept for the page on this computer, by name in `shots/`. */
/** Các bản sao của những ảnh đó được giữ cho trang trên máy này, theo tên trong `shots/`. */
let pastedShots: string[] = []
let listedAt = 0
/** When this session last did something (saved a change); a heartbeat keeps it, only `seenAt` moves. */
/** Lần cuối phiên này làm gì đó (lưu một thay đổi); nhịp tim giữ nó, chỉ `seenAt` đổi. */
let activeAt = 0

async function webFolder($: EngineInterface): Promise<string> {
  // HOME on macOS and Linux, USERPROFILE on Windows
  // HOME trên macOS và Linux, USERPROFILE trên Windows
  webDir ??= `${(await $.env.get('HOME')) ?? (await $.env.get('USERPROFILE')) ?? ''}${WEB_DIR}`
  return webDir
}

// ---- the chat's title, renewed as the talk moves on (hooks/titles.ts) ----------------------------
// ---- tiêu đề cuộc trò chuyện, làm mới khi cuộc nói chuyện đi tiếp (hooks/titles.ts) ----------------------------
const titles = newTitles()

/** Asks a small model for a short title that fits what the person has been asking lately. */
/** Nhờ một mô hình nhỏ đặt tiêu đề ngắn hợp với những gì người dùng hỏi gần đây. */
async function makeTitle($: EngineInterface) {
  if (!titleDue(titles)) return
  try {
    const r = await $.model.complete({
      model: 'haiku',
      maxTokens: 40,
      system: tx('You write short titles for a work chat session. Reply with the title only, no explanation.'),
      prompt: `${tx('The most recent questions from the user in the session (oldest first, newest last):')}\n${titles.recent.map(p => '- ' + p).join('\n')}\n\n${tx('Write a title of 3 to 7 words, in the language the questions are written in, naming the main topic of the session and favoring the newer questions. Do not use quotation marks and no full stop at the end.')}`,
    })
    if (!r.isAnswered) return
    const title = cleanTitle(r.text)
    if (title && title !== titles.session) titles.pending = title
  } catch {
    // a missing title is no loss
    // thiếu tiêu đề cũng không mất gì
  }
}

/** Keeps the chat's title when an event brings a new one, and rewrites this session's file. */
/** Giữ tiêu đề cuộc trò chuyện khi một sự kiện mang tiêu đề mới tới, và ghi lại file của phiên này. */
async function takeTitle($: EngineInterface, title: unknown) {
  const t = chatTitle(title)
  if (t && t !== titles.session) {
    titles.session = t
    await save($, await read($, team))
  }
}

/** This session's id, and its name: "folder/chat title", or just the folder until the title is known. */
/** Id của phiên này và tên của nó: "thư mục/tiêu đề cuộc trò chuyện", hoặc chỉ thư mục cho tới khi biết tiêu đề. */
async function whoAmI($: EngineInterface): Promise<{ id: string; name: string }> {
  const id = (me ??= { id: await $.session.id(), name: '' }).id
  const folder = folderName(await $.session.cwd())
  // the desktop app's folderless sessions run in scratch-<date>-<code>
  // các phiên không thư mục của app trên máy tính chạy trong scratch-<ngày>-<mã>
  const place = folder.startsWith('scratch-')
    ? (titles.session ? tx('no folder') : tx('Session with no folder ({code})', { code: folder.slice(-6) }))
    : folder || id.slice(0, 8)
  return { id, name: titles.session ? `${place}/${titles.session}` : place }
}

const LIST_FILE = (dir: string) => `${dir}/sessions.js`

async function readList($: EngineInterface, dir: string): Promise<string[]> {
  try {
    const raw = await $.fs.read(LIST_FILE(dir))
    const ids: unknown = JSON.parse(/\[[\s\S]*\]/.exec(raw)?.[0] ?? '[]')
    return Array.isArray(ids) ? ids.filter((x): x is string => typeof x === 'string') : []
  } catch {
    return []
  }
}

/** Adds or removes this session in sessions.js; re-added now and then in case another session's write dropped it. */
/** Thêm hoặc bớt phiên này trong sessions.js; thêm lại thỉnh thoảng phòng khi lần ghi của phiên khác làm mất nó. */
async function list($: EngineInterface, isIn: boolean) {
  const dir = await webFolder($)
  const { id } = await whoAmI($)
  const ids = (await readList($, dir)).filter(x => x !== id)
  const next = isIn ? [...ids, id].slice(-30) : ids
  await $.fs.write(LIST_FILE(dir), `window.__aiWorkerList = ${JSON.stringify(next)};\n`)
  listedAt = await $.clock.now()
}

/**
 * Takes back, once, the feed lines this session's own file still holds. Every write of that file waits for it:
 * a message sent while the session is still starting would otherwise write the empty memory over the file first.
 */
/** Lấy lại, một lần, các dòng hoạt động mà file của chính phiên còn giữ. Mọi lần ghi file đó đều chờ việc này: nếu không, một tin nhắn gửi trong lúc phiên còn đang bắt đầu sẽ ghi bộ nhớ rỗng đè lên file trước. */
let restored: Promise<void> | undefined
function restoreFeed($: EngineInterface): Promise<void> {
  restored ??= (async () => {
    try {
      const kept = savedActivity(await $.fs.read(`${await webFolder($)}/sessions/${(await whoAmI($)).id}.js`), MAX_ACTIVITY)
      if (kept.length) await update($, team, s => ({ ...s, activity: mergeActivity(kept, s.activity ?? [], MAX_ACTIVITY) }))
    } catch {
      // a first start has no file yet
      // lần bắt đầu đầu tiên chưa có file
    }
  })()
  return restored
}

async function save($: EngineInterface, given: TeamState) {
  try {
    // the kept lines come back before the file is written, whoever asks for the write: the chat's title arrives
    // on its own start event and used to write a starting session's empty memory over the file
    // các dòng còn giữ được lấy lại trước khi ghi file, bất kể ai yêu cầu ghi: tiêu đề cuộc trò chuyện tới
    // theo sự kiện bắt đầu riêng của nó và từng ghi bộ nhớ rỗng của phiên đang bắt đầu đè lên file
    await restoreFeed($)
    const s = (await read($, team)) ?? given
    const dir = await webFolder($)
    const { id, name } = await whoAmI($)
    const now = await $.clock.now()
    activeAt = now
    const body = JSON.stringify({ ...s, name, updatedAt: now, seenAt: now })
    await $.fs.write(`${dir}/sessions/${id}.js`, `window.__aiWorkerIn && window.__aiWorkerIn(${JSON.stringify(id)}, ${body});\n`)
    if (now - listedAt > LIST_EVERY_MS) await list($, true)
    shareAfterChange($, now)
  } catch {
    // the browser view is optional; the pane still works
    // trang trình duyệt là tuỳ chọn; khung vẫn chạy
  }
}

/**
 * The heartbeat: every 30 seconds an open session says it is still open (`seenAt`),
 * so the page lists it even while idle, and drops it a couple of minutes after it closes.
 */
/** Nhịp tim: cứ 30 giây một phiên đang mở báo là nó vẫn mở (`seenAt`), để trang liệt kê nó kể cả khi rảnh, và bỏ nó vài phút sau khi nó đóng. */
async function beat($: EngineInterface) {
  try {
    const dir = await webFolder($)
    const { id, name } = await whoAmI($)
    const now = await $.clock.now()
    await restoreFeed($)
    const s = await read($, team)
    const body = JSON.stringify({ ...s, name, updatedAt: activeAt || now, seenAt: now })
    await $.fs.write(`${dir}/sessions/${id}.js`, `window.__aiWorkerIn && window.__aiWorkerIn(${JSON.stringify(id)}, ${body});\n`)
    await list($, true)
  } catch {
    // the browser view is optional
    // trang trình duyệt là tuỳ chọn
  }
  await shareTeam($)
}

let heartbeat: { cancel(): void } | undefined

function ensureHeartbeat($: EngineInterface) {
  if (!heartbeat) heartbeat = $.clock.every(LIST_EVERY_MS, () => void beat($))
}

/** Removes office files of sessions closed over a week ago (the chats themselves are untouched). */
/** Xoá file văn phòng của các phiên đã đóng hơn một tuần (bản thân các cuộc trò chuyện không bị động tới). */
/** No delete on $.fs: rm on macOS and Linux, del on Windows. */
/** $.fs không có lệnh xoá: rm trên macOS và Linux, del trên Windows. */
async function removeFiles($: EngineInterface, paths: string[]) {
  if (paths.length === 0) return
  for (const argv of [['rm', '-f', ...paths], ['cmd', '/c', 'del', '/q', ...paths.map(p => p.replaceAll('/', '\\'))]]) {
    try {
      if ((await $.process.run(argv)).exitCode === 0) return
    } catch {
      // not this system's command; try the next
      // không phải lệnh của hệ thống này; thử lệnh kế tiếp
    }
  }
}

/**
 * Keeps a copy of each image pasted into the prompt being submitted, for the Activity tab of the page on this
 * computer. The engine hands the bytes over only while the prompt is being submitted, and writes text only, so
 * each copy is a small script the page loads. Nothing of it is sent anywhere.
 */
/** Giữ một bản sao của từng ảnh dán vào lời nhắc đang gửi, cho tab Hoạt động của trang trên máy này. Engine chỉ đưa dữ liệu ảnh trong lúc lời nhắc đang được gửi, và chỉ ghi được chữ, nên mỗi bản sao là một script nhỏ mà trang nạp. Không phần nào của nó được gửi đi đâu. */
async function keepShots($: EngineInterface, attachments: readonly { type: string; id?: string }[]): Promise<string[]> {
  const kept: string[] = []
  try {
    const dir = `${await webFolder($)}/shots`
    const { id: session } = await whoAmI($)
    const at = await $.clock.now()
    let index = 0
    for (const item of attachments) {
      if (item.type !== 'image') continue
      index++
      if (!item.id) continue
      let base64 = ''
      let mediaType = ''
      let offset: number | undefined
      for (let slice = 0; slice < 8; slice++) {
        const part = await $.prompt.media(offset === undefined ? { id: item.id } : { id: item.id, offset })
        if (part.base64 === undefined || part.size > MAX_SHOT_BYTES) { base64 = ''; break }
        base64 += part.base64
        mediaType = part.mediaType
        offset = part.next
        if (offset === undefined) break
      }
      const name = shotName(session, at, index)
      const file = offset === undefined ? shotFile(name, mediaType, base64) : undefined
      if (!file) continue
      await $.fs.write(`${dir}/${name}.js`, file)
      kept.push(name)
    }
  } catch {
    // the line still says how many images there were
    // dòng vẫn ghi có bao nhiêu ảnh
  }
  return kept
}

/** Removes the copies of pasted images no line shows any more, and those older than a week. */
/** Xoá các bản sao ảnh dán mà không dòng nào còn hiện, và các bản cũ hơn một tuần. */
async function pruneShots($: EngineInterface) {
  try {
    const dir = `${await webFolder($)}/shots`
    if (!(await $.fs.exists(dir))) return
    const { id } = await whoAmI($)
    const old = unusedShots(await $.fs.list(dir), await $.clock.now(), id, (await read($, team)).activity ?? [])
    await removeFiles($, old.map(n => `${dir}/${n}`))
  } catch {
    // tidying is optional
    // dọn dẹp là tuỳ chọn
  }
}

async function pruneOld($: EngineInterface) {
  try {
    const dir = `${await webFolder($)}/sessions`
    const { id } = await whoAmI($)
    const old = staleSessionFiles(await $.fs.list(dir), await $.clock.now(), id).map(n => `${dir}/${n}`)
    if (old.length === 0) return
    // no delete on $.fs: rm on macOS and Linux, del on Windows
    // $.fs không có lệnh xoá: rm trên macOS và Linux, del trên Windows
    for (const argv of [['rm', '-f', ...old], ['cmd', '/c', 'del', '/q', ...old.map(p => p.replaceAll('/', '\\'))]]) {
      try {
        if ((await $.process.run(argv)).exitCode === 0) return
      } catch {
        // not this system's command; try the next
        // không phải lệnh của hệ thống này; thử lệnh kế tiếp
      }
    }
  } catch {
    // tidying is optional
    // dọn dẹp là tuỳ chọn
  }
}

/** The session's cost in dollars as the status line has it; undefined where the engine prices nothing. */
/** Chi phí của phiên bằng đô la như thanh trạng thái hiển thị; undefined khi engine không tính giá gì. */
async function sessionCost($: EngineInterface): Promise<number | undefined> {
  try {
    return (await $.session.usage()).cost?.usd
  } catch {
    return undefined
  }
}

/** The ledger's store and the page's folder (hooks/ledger.ts). */
/** Kho của sổ chi phí và thư mục của trang (hooks/ledger.ts). */
function ledgerIo($: EngineInterface): LedgerIo {
  return {
    store: storeOf($),
    writePage: async (name, text) => {
      await $.fs.write(`${await webFolder($)}/${name}`, text)
    },
  }
}
const sessionId = ($: EngineInterface) => async () => (await whoAmI($)).id

// ---- the team board: numbers only, to a common folder, when IT switches it on ----
// ---- bảng cả team: chỉ có con số, gửi vào một thư mục chung, khi người quản trị bật nó ----
/** The `chiaSe` block of config.js; off until IT fills it in. */
/** Khối `chiaSe` của config.js; tắt cho tới khi người quản trị điền vào. */
let share: ShareConfig = SHARE_OFF
const MERGE_EVERY_MS = 60_000
/** A machine whose file is older than this shows as offline on the board. */
/** Máy có file cũ hơn mức này sẽ hiện là ngoại tuyến trên bảng. */
const OFFLINE_MS = 12 * 60_000
let boardCleared = false
let mergedAt = 0
/** The gap of the last answer, in this session's memory too, for the timer of the next send (hooks/send.ts keeps the store's keys). */
/** Khoảng cách của câu trả lời gần nhất, giữ cả trong bộ nhớ của phiên này, cho bộ hẹn giờ của lần gửi sau (hooks/send.ts giữ các khoá của kho). */
const sendMem: SendMem = { gapMs: PACE_MIN_MS }
/** A change is sent this long after it is saved, so the changes a turn makes together (cost, then state) leave in one send. */
/** Một thay đổi được gửi sau khi lưu chừng này, để các thay đổi một lượt làm cùng lúc (chi phí, rồi trạng thái) đi chung một lần gửi. */
const SHARE_GATHER_MS = 1_000
/** The least time between two sends prompted by changes; the heartbeat still sends every 30 seconds when nothing changes. */
/** Khoảng cách ít nhất giữa hai lần gửi do có thay đổi; khi không có gì đổi, nhịp tim vẫn gửi mỗi 30 giây. */
const SHARE_MIN_MS = 2_000
let shareStartedAt = 0
let shareSoon: { cancel(): void } | undefined

/** A change was saved: send it within a few seconds instead of waiting for the next heartbeat, so the board shows it at once. Changes that come close together leave in one send, at most one every SHARE_MIN_MS. */
/** Một thay đổi vừa được lưu: gửi nó trong vài giây thay vì chờ nhịp tim kế tiếp, để bảng hiện ngay. Các thay đổi đến sát nhau đi chung một lần gửi, nhiều nhất một lần mỗi SHARE_MIN_MS. */
function shareAfterChange($: EngineInterface, now: number) {
  if (shareSoon || share === SHARE_OFF || !share.enabled) return
  const gap = Math.max(SHARE_MIN_MS, sendMem.gapMs)
  const wait = Math.max(SHARE_GATHER_MS, gap - (now - shareStartedAt))
  shareSoon = $.clock.after(wait, () => {
    shareSoon = undefined
    void (async () => {
      // another send (the heartbeat, the start of the session) may have gone out meanwhile: keep the gap from that one too
      // một lần gửi khác (nhịp tim, lúc mở phiên) có thể đã đi trong lúc chờ: giữ khoảng cách với cả lần đó
      const now = await $.clock.now()
      if (now - shareStartedAt < Math.max(SHARE_MIN_MS, sendMem.gapMs)) shareAfterChange($, now)
      else await shareTeam($)
    })()
  })
}
let account: { at: number; email: string } | undefined
// someone may sign out and in with another account: read it again every few minutes
// có thể ai đó đăng xuất rồi đăng nhập tài khoản khác: đọc lại mỗi vài phút
const ACCOUNT_EVERY_MS = 5 * 60_000

/** This machine's random id, kept across sessions: one file per machine in the common folder. */
/** Id ngẫu nhiên của máy này, giữ qua các phiên: mỗi máy một file trong thư mục chung. */
async function machineId($: EngineInterface): Promise<string> {
  const had = await $.store.get('deviceId')
  // the server takes device-... only; versions before 0.25.0 made may-... ids that it refused: keep the same suffix
  // máy chủ chỉ nhận device-...; bản trước 0.25.0 tạo mã may-... bị từ chối: giữ nguyên phần đuôi
  if (typeof had === 'string' && /^device-[a-z0-9]{1,40}$/.test(had)) return had
  const old = typeof had === 'string' ? /^may-([a-z0-9]{1,40})$/.exec(had) : null
  // an id already made is kept, whatever its length: a new id would show the same computer twice on the board
  // mã đã tạo thì giữ, dài ngắn thế nào cũng vậy: mã mới sẽ làm cùng một máy hiện hai lần trên bảng
  const id = old ? `device-${old[1]}` : newDeviceId()
  await $.store.set('deviceId', id)
  return id
}

/**
 * The account this machine is signed in with: from the engine where the organization's managed install allows it,
 * else from Claude's settings file; the email typed at install only when neither gives one.
 * `typed` is that email when it differs from the real one, so the board can show the mismatch.
 */
/** Tài khoản mà máy này đang đăng nhập: lấy từ engine nếu bản cài do tổ chức quản lý cho phép, nếu không thì lấy từ file cài đặt của Claude; email gõ lúc cài chỉ dùng khi cả hai đều không có. `typed` là email đó khi nó khác với email thật, để bảng hiện được chỗ không khớp. */
async function accountEmail($: EngineInterface, now: number): Promise<{ email: string; typed?: string }> {
  if (!account || now - account.at > ACCOUNT_EVERY_MS) {
    let email = ''
    try {
      const who = (await $.session.identity()) as { email?: unknown }
      if (typeof who.email === 'string') email = who.email.trim().toLowerCase()
    } catch {
      // not a managed install
      // không phải bản cài do tổ chức quản lý
    }
    if (!email) {
      const dir = (await $.env.get('CLAUDE_CONFIG_DIR')) || (await $.env.get('HOME')) || (await $.env.get('USERPROFILE')) || ''
      try {
        email = signedInEmail(await $.fs.read(`${dir}/.claude.json`))
      } catch {
        // no file: never signed in on this machine
        // không có file: chưa bao giờ đăng nhập trên máy này
      }
    }
    account = { at: now, email }
  }
  if (!account.email) return { email: share.account }
  return share.account && share.account !== account.email ? { email: account.email, typed: share.account } : { email: account.email }
}

/** Writes this machine's numbers to the common folder; on the manager's machine, merges the folder for the page. */
/** Ghi số liệu của máy này vào thư mục chung; trên máy của người quản lý thì gộp thư mục đó cho trang. */
/** The first listed common folder present on this machine; undefined while none is (the NAS not mounted). */
/** Thư mục chung đầu tiên trong danh sách có mặt trên máy này; undefined khi chưa có thư mục nào (NAS chưa được gắn). */
async function commonFolder($: EngineInterface): Promise<string | undefined> {
  for (const p of share.folders) {
    try {
      if ((await $.fs.stat(p)).kind === 'dir') return p
    } catch {
      // not on this system, or not mounted now
      // không có trên hệ thống này, hoặc lúc này chưa được gắn
    }
  }
  return undefined
}

/** True while a share is under way: a slow network (away from the office) must not stack the beats up. */
/** Đúng khi đang có một lần chia sẻ: mạng chậm (khi ở ngoài văn phòng) không được làm các nhịp chồng lên nhau. */
let sharing = false

async function shareTeam($: EngineInterface) {
  if (sharing) return
  sharing = true
  shareStartedAt = await $.clock.now()
  try {
    await shareOnce($)
  } finally {
    sharing = false
  }
}

/** Sends this machine's numbers (to the webhook, else the common folder); the manager's machine also reads the board. */
/** Gửi số liệu của máy này (tới webhook, nếu không thì thư mục chung); máy của người quản lý còn đọc cả bảng. */
// the office address changes rarely (another Wi-Fi, a cable): ask the system again every few minutes
// địa chỉ văn phòng hiếm khi đổi (Wi-Fi khác, đổi dây): hỏi lại hệ thống mỗi vài phút
const LAN_IP_EVERY_MS = 5 * 60 * 1000
let lanIp: { at: number; ip?: string } | undefined

/** This machine's address on the office network, from the interface carrying the default route. */
/** Địa chỉ của máy này trên mạng văn phòng, lấy từ giao diện mang tuyến mặc định. */
async function officeAddress($: EngineInterface, now: number): Promise<string | undefined> {
  if (lanIp && now - lanIp.at < LAN_IP_EVERY_MS) return lanIp.ip
  let ip: string | undefined
  for (const argv of LAN_IP_PROBES) {
    try {
      const r = await $.process.run(argv)
      if (r.exitCode === 0) ip = parseLanIp(r.stdout)
    } catch {
      // not this system's command; try the next
      // không phải lệnh của hệ thống này; thử lệnh kế tiếp
    }
    if (ip) break
  }
  lanIp = { at: now, ip }
  return ip
}

let router: { at: number; mark?: string } | undefined

/** The mark of the router this machine sits behind, read again with the office address; undefined unless the team turned it on (`ROUTER_MARK` on the server, or `routerMark` in the package), or when no MAC is found (VPN, phone sharing 4G). */
/** Dấu của router máy đang đứng sau, đọc lại cùng nhịp với địa chỉ văn phòng; undefined trừ khi nhóm đã bật (`ROUTER_MARK` trên máy chủ, hay `routerMark` trong gói), hay khi không thấy MAC (VPN, điện thoại phát 4G). */
async function routerMarkNow($: EngineInterface, now: number): Promise<string | undefined> {
  // the server's switch wins once it has spoken: an admin turns it on or off there without a new package
  // công tắc của máy chủ thắng khi nó đã lên tiếng: quản trị bật hay tắt ở đó mà không cần gói mới
  const asked = await $.store.get(ROUTER_ASKED_KEY).catch(() => undefined)
  if (!(typeof asked === 'boolean' ? asked : share.routerMark)) return undefined
  if (router && now - router.at < LAN_IP_EVERY_MS) return router.mark
  const run = async (argv: string[]) => {
    try {
      const r = await $.process.run(argv)
      return r.exitCode === 0 ? r.stdout : ''
    } catch {
      // not this system's command
      // không phải lệnh của hệ này
      return ''
    }
  }
  let mac: string | undefined
  for (const argv of ROUTER_PROBES) {
    mac = parseNeighborMac(await run(argv))
    if (mac) break
  }
  if (!mac) {
    const gw = parseDefaultGateway(await run(['route', 'print', '-4', '0.0.0.0']))
    if (gw) mac = parseNeighborMac(await run(['arp', '-a', gw]))
  }
  router = { at: now, mark: mac ? routerMark(mac) : undefined }
  return router.mark
}

// the AI Worker location app, put there by the Mac installer when the team package has "locate": true (packaging/locate-mac/)
// the AI Worker location app, do bộ cài Mac đặt ở đây khi gói của nhóm có "locate": true (packaging/locate-mac/)
const LOCATE_APP = '/Library/Application Support/AI Worker/AI Worker.app'
// a reading lasts this long on one network; a refusal is not asked again for a day
// một lần đọc giữ chừng này trên cùng một mạng; bị từ chối thì một ngày sau mới hỏi lại
const PLACE_EVERY_MS = 6 * 60 * 60 * 1000
const PLACE_DENIED_MS = 24 * 60 * 60 * 1000
let place: { at: number; net: string; hint?: number; denied?: boolean } | undefined

/** The province this Mac is in, only while the server asks (PLACE_HINT=1) and the AI Worker location app is installed; read again when the network changes or after a few hours. Never the coordinates: the helper writes only the province. */
/** Tỉnh mà máy Mac này đang ở, chỉ khi máy chủ xin (PLACE_HINT=1) và đã cài the AI Worker location app; đọc lại khi mạng đổi hoặc sau vài giờ. Không bao giờ là toạ độ: app phụ chỉ ghi tỉnh. */
async function placeHintNow($: EngineInterface, now: number, net: string): Promise<number | undefined> {
  if ((await $.store.get(PLACE_ASKED_KEY).catch(() => undefined)) !== true) return undefined
  if (place && place.net === net && now - place.at < (place.denied ? PLACE_DENIED_MS : PLACE_EVERY_MS)) return place.hint
  const home = (await $.env.get('HOME')) || ''
  const app = home + LOCATE_APP
  const file = `${await webFolder($)}/locate.txt`
  try {
    await $.fs.list(`${app}/Contents`)
  } catch {
    // not a Mac, or the helper is not installed: nothing to read
    // không phải máy Mac, hoặc chưa cài app phụ: không có gì để đọc
    place = { at: now, net, denied: true }
    return undefined
  }
  let got: ReturnType<typeof parseLocate>
  try {
    await $.fs.write(file, '')
    await $.process.run(['open', '-W', '-n', app, '--args', file])
    // `open -W` sometimes returns before the app ends ("Unable to block on application"): wait for its answer, as long as it waits itself
    // `open -W` đôi khi trả về trước khi app kết thúc ("Unable to block on application"): chờ câu trả lời, lâu bằng chính app chờ
    for (let i = 0; i < 35 && !(await $.fs.read(file).catch(() => '')).trim(); i++) await new Promise<void>(done => $.clock.after(1000, done))
    got = parseLocate(await $.fs.read(file))
  } catch {
    got = undefined
  }
  place = got === 'denied' ? { at: now, net, denied: true } : { at: now, net, hint: got?.province ?? place?.hint }
  return place.hint
}

/** Sending has failed since `since` (undefined while it works); the page shows it, the app toasts it once per outage. */
/** Việc gửi đã lỗi từ `since` (undefined khi đang chạy được); trang hiện nó, app báo một lần cho mỗi đợt sự cố. */
let shareFail: { since: number; error: string; relink?: boolean } | undefined
let shareToastFor = 0

async function noteShare($: EngineInterface, dir: string, now: number, err?: unknown) {
  shareFail = err === undefined ? undefined : { since: shareFail?.since ?? now, error: shareProblem(err), ...(needsRelink(err) ? { relink: true } : {}) }
  const text = shareWarning(shareFail, now)
  if (text && shareFail && shareToastFor !== shareFail.since) {
    shareToastFor = shareFail.since
    $.ui.toast(text)
  }
  const data = shareFail ? { ...shareFail, updatedAt: now, warnAfterMs: SHARE_WARN_MS } : null
  try {
    await $.fs.write(`${dir}/share-state.js`, `window.__aiWorkerShare = ${JSON.stringify(data)};\n`)
  } catch {
    // the page just misses the warning
    // trang chỉ thiếu lời cảnh báo
  }
}

/**
 * ai-workers may connect after this session started (it did when the app was reopened): look again until it shows up,
 * then let it serve the delegation (the plugin's own rules drop out of the prompt) and report what it offers.
 */
/** ai-workers có thể kết nối sau khi phiên này bắt đầu (từng xảy ra khi app được mở lại): nhìn lại cho tới khi nó xuất hiện, rồi để nó phụ trách việc giao việc (quy tắc riêng của plugin rời khỏi lời nhắc) và báo những gì nó cung cấp. */
let mcpLookedAt = 0
/** ai-workers' tools have been seen in this session (viaMcp alone may come from its config, before it connects). */
/** Đã thấy công cụ của ai-workers trong phiên này (chỉ viaMcp có thể đến từ cấu hình của nó, trước khi nó kết nối). */
let mcpSeen = false
async function lookForMcp($: EngineInterface, now: number) {
  if (mcpSeen || now - mcpLookedAt < 60_000) return
  mcpLookedAt = now
  try {
    const names = (await $.tool.list()).map(t => t.name)
    if (!names.some(n => n.startsWith('mcp__ai-workers__'))) return
    viaMcp = mcpSeen = true
    // the plugin's own tools were registered before ai-workers connected: tuck them away
    // công cụ riêng của plugin đã được đăng ký trước khi ai-workers kết nối: cất chúng đi
    await tuckOwnTools($, names)
    own = {
      ...(own?.gemma && !own.gemmaServer ? { gemma: own.gemma } : {}),
      ...(names.includes('mcp__ai-workers__ask_chatgpt') ? { chatgpt: 'ai-workers' } : {}),
      ...(names.includes('mcp__ai-workers__ask_gemini') ? { gemini: 'ai-workers' } : {}),
    }
    await writeOwnWorkers($)
  } catch {
    // try again next beat
    // thử lại ở nhịp sau
  }
}

const OWN_ASK = /^mcp__ai-worker__(ask_chatgpt|ask_gemini|ask_local|generate_image)$/

/**
 * ai-workers serves the delegation but this session still lists the plugin's own ask_* tools (registered
 * before it connected, or kept across /reload-plugins): register them again, behind ToolSearch and pointing
 * at ai-workers' tools. A name registered again replaces the old one; there is no way to drop it.
 */
/** ai-workers phụ trách việc giao việc nhưng phiên này vẫn liệt kê các công cụ ask_* riêng của plugin (đăng ký trước khi nó kết nối, hoặc còn lại sau /reload-plugins): đăng ký chúng lại, sau ToolSearch và trỏ tới công cụ của ai-workers. Một tên đăng ký lại sẽ thay tên cũ; không có cách nào bỏ nó. */
async function tuckOwnTools($: EngineInterface, names?: string[]) {
  try {
    names ??= (await $.tool.list()).map(t => t.name)
    for (const n of names) {
      const m = OWN_ASK.exec(n)
      if (!m) continue
      await $.tool.register({
        name: m[1]!,
        description: tx('Duplicate of mcp__ai-workers__{tool}: use that tool instead of this one.', { tool: m[1]! }),
        inputSchema: m[1] === 'ask_local' ? PROMPT_SCHEMA : m[1] === 'generate_image' ? IMAGE_SCHEMA : PROMPT_LEVEL_SCHEMA,
        isDeferred: true,
      })
    }
  } catch {
    // they stay as they are; tool.describe still tucks them where it can
    // chúng giữ nguyên; tool.describe vẫn cất chúng ở chỗ nào có thể
  }
  $.ui.invalidate('tool.describe')
}

let mark: string | undefined
/** This computer's hardware mark, read once per start: never the id itself, only its salted hash. '' when no probe works. */
/** Dấu phần cứng của máy, đọc một lần mỗi lần chạy: không bao giờ gửi mã gốc, chỉ bản băm có muối. '' khi không lệnh nào chạy được. */
async function machineMark($: EngineInterface): Promise<string | undefined> {
  if (mark === undefined) {
    mark = ''
    for (const argv of HARDWARE_ID_PROBES) {
      try {
        const r = await $.process.run(argv)
        const id = r.exitCode === 0 ? parseHardwareId(r.stdout) : undefined
        if (id) {
          mark = hardwareMark(id)
          break
        }
      } catch {
        // not this system's command; try the next
        // không phải lệnh của hệ này; thử lệnh sau
      }
    }
  }
  return mark || undefined
}

let viewer: { at: number; id?: string } | undefined
/** How often the Viewer is asked for its ID again: it may be installed, or its ID change, while Claude runs. */
/** Bao lâu thì hỏi lại mã của Viewer: Viewer có thể được cài, hay đổi mã, trong lúc Claude đang chạy. */
const VIEWER_RECHECK_MS = 60 * 60_000
/** The ID of AI Worker Viewer on this computer, from its `--get-id`, asked at most once an hour; undefined when it is not installed or does not answer within 3 s. */
/** Mã AI Worker Viewer trên máy này, lấy từ `--get-id`, hỏi tối đa mỗi giờ một lần; undefined khi chưa cài hay không trả lời trong 3 giây. */
async function viewerIdNow($: EngineInterface, now: number): Promise<string | undefined> {
  if (viewer && now - viewer.at < VIEWER_RECHECK_MS) return viewer.id
  viewer = { at: now }
  try {
    const windows = (await $.env.get('OS')) === 'Windows_NT'
    for (const program of viewerPrograms(windows, (await $.env.get('ProgramFiles')) || '')) {
      if (!(await $.fs.exists(program))) continue
      const r = await $.process.run([program, '--get-id'], { timeoutMs: 3_000 })
      viewer.id = r.exitCode === 0 ? parseViewerId(r.stdout) : undefined
      break
    }
  } catch {
    // no Viewer, or it did not answer: the computer is sent without it
    // không có Viewer, hay nó không trả lời: máy được gửi đi không kèm mã
  }
  return viewer.id
}

let version: string | undefined
/** This plugin's version from its manifest, read once. */
/** Phiên bản của plugin này theo manifest, đọc một lần. */
async function pluginVersion($: EngineInterface): Promise<string | undefined> {
  if (version === undefined) {
    try {
      const v = (JSON.parse(await $.fs.read(`${$.plugin.root}/.claude-plugin/plugin.json`)) as { version?: unknown }).version
      version = typeof v === 'string' ? v.slice(0, 20) : ''
    } catch {
      version = ''
    }
  }
  return version || undefined
}

/** The plugin's store for a module that takes it as a parameter (hooks/io.ts): the engine reads `$` only where it is called. */
/** Kho của plugin cho một module nhận nó qua tham số (hooks/io.ts): engine chỉ đọc `$` tại chỗ gọi. */
function storeOf($: EngineInterface): Store {
  return {
    get: k => $.store.get(k),
    set: async (k, v) => {
      await $.store.set(k, v)
    },
    delete: async k => {
      await $.store.delete(k)
    },
  }
}

/** `$.http.fetch` that gives up after `ms` (hooks/io.ts): a server that hangs must not hold a send, a command or a session start. */
/** `$.http.fetch` bỏ cuộc sau `ms` (hooks/io.ts): máy chủ bị treo không được giữ một lần gửi, một lệnh hay lúc mở phiên. */
function net($: EngineInterface, ms = NET_TIMEOUT_MS): Fetch {
  return withTimeout((url, init) => $.http.fetch(url, init), (wait, fn) => $.clock.after(wait, fn), ms,
    tx('no answer within {n} seconds', { n: Math.round(ms / 1000) }))
}

async function shareOnce($: EngineInterface) {
  const viaWeb = share.webhook !== ''
  if (!viaWeb && !share.folders.length) return
  const folder = viaWeb ? '' : await commonFolder($)
  // away from the office: nothing is lost, the ledger keeps 8 days and goes up on the next send
  // ở ngoài văn phòng: không mất gì, sổ giữ 8 ngày và sẽ gửi lên ở lần gửi sau
  if (!viaWeb && !folder) return
  const dir = await webFolder($)
  const now = await $.clock.now()
  await lookForMcp($, now)
  const { email: account, typed: enteredAccount } = await accountEmail($, now)
  if (share.enabled && (share.name || account)) {
    try {
      const sessions = []
      for (const f of await $.fs.list(`${dir}/sessions`)) {
        if (f.kind !== 'file' || !f.name.endsWith('.js')) continue
        const s = parseSessionFile(await $.fs.read(`${dir}/sessions/${f.name}`))
        if (s) sessions.push(s)
      }
      const ledger = await readLedger(storeOf($))
      const device = await machineId($)
      const lanIp = await officeAddress($, now)
      const summary = buildMachineSummary(sessions, ledger, now, {
        device, name: share.name, account, lanIp, enteredAccount, pluginVersion: await pluginVersion($), updateState: await updateStateNow($), hardwareMark: await machineMark($), routerMark: await routerMarkNow($, now), remoteId: await viewerIdNow($, now),
        placeHint: await placeHintNow($, now, `${lanIp ?? ''}|${router?.mark ?? ''}`),
        ...(own
          ? {
              assistants: {
                ...(own.gemma ? { gemma: gemmaLabel(own) } : {}),
                // a machine whose helper has answered has it, even where the program was not found by name
                // một máy mà trợ lý đã trả lời thì có trợ lý đó, kể cả khi không tìm thấy chương trình theo tên
                chatgpt: !!own.chatgpt || !!helperModels.chatgpt,
                gemini: !!own.gemini || !!helperModels.gemini,
                ...(helperModels.chatgpt ? { chatgptModel: helperModels.chatgpt } : {}),
                ...(helperModels.gemini ? { geminiModel: helperModels.gemini } : {}),
              },
            }
          : {}),
      // the records of work handed to helpers go to a server's audit log only, never into a folder others can read
      // biên bản giao việc chỉ gửi vào nhật ký của máy chủ, không bao giờ ghi vào thư mục người khác đọc được
      }, viaWeb ? recentDelegations(sessions, now) : [])
      const target: SendTarget = viaWeb
        ? { kind: 'web', webhook: share.webhook, ingestKey: share.ingestKey, ingestHosts: share.ingestHosts }
        : { kind: 'folder', write: async json => {
          await $.fs.write(`${folder}/${device}.json`, json)
        } }
      const sent = await send({ store: storeOf($), fetch: net($) }, target, sendMem, summary, now)
      // put off to the webhook: nothing was sent, the next beat after the wait sends it
      // hoãn sang webhook: chưa gửi gì, nhịp sau khi hết chờ sẽ gửi
      if (sent.kind === 'putOff') return
      if (sent.kind === 'failed') throw new Error(`webhook ${sent.status}`)
      if (sent.kind === 'sent' && viaWeb) await noteShare($, dir, now)
    } catch (err) {
      // the server or folder is out of reach: try again next beat, and say so once it lasts
      // máy chủ hoặc thư mục ngoài tầm với: thử lại ở nhịp sau, và báo một lần khi nó kéo dài
      if (viaWeb) await noteShare($, dir, now, err)
    }
  }
  if (viaWeb) await pollNewVersion($, now).catch(() => undefined)
  // with a webhook the board lives on the server (OTP); only a common folder is merged here
  // có webhook thì bảng nằm trên máy chủ (OTP); ở đây chỉ gộp thư mục chung
  if (viaWeb && !boardCleared) {
    boardCleared = true
    // a board merged by an older version would stay on the page: empty it once
    // bảng do bản cũ gộp sẽ còn lại trên trang: làm trống một lần
    await $.fs.write(`${dir}/team-total.js`, '').catch(() => undefined)
  }
  if (share.viewBoard && !viaWeb && now - mergedAt > MERGE_EVERY_MS) {
    mergedAt = now
    try {
      const files: unknown[] = []
      for (const f of await $.fs.list(folder)) {
        if (f.kind !== 'file' || !f.name.endsWith('.json') || f.size > 512 * 1024) continue
        try {
          files.push(JSON.parse(await $.fs.read(`${folder}/${f.name}`)))
        } catch {
          // a file half-synced or not ours
          // một file đồng bộ dở hoặc không phải của ta
        }
      }
      const board = { updatedAt: now, openMs: OPEN_MS, offlineMs: OFFLINE_MS, members: mergeTeam(files, now, OFFLINE_MS) }
      await $.fs.write(`${dir}/team-total.js`, `window.__aiWorkerTeam = ${JSON.stringify(board)};\n`)
    } catch {
      // as above
      // như trên
    }
  }
}

// ---- helpers on this machine (staff without the ai-workers MCP server) ----------
// ---- các trợ lý trên máy này (máy nhân viên không có máy chủ MCP ai-workers) ----------
/** What this machine can delegate to; undefined until looked for, `viaMcp` when ai-workers serves the delegation. */
/** Máy này có thể giao việc cho ai; undefined cho tới khi đi tìm, `viaMcp` khi ai-workers phụ trách giao việc. */
let own: OwnWorkers | undefined
let viaMcp = false
/** The model that last answered for ChatGPT / Gemini on this machine, kept across sessions. */
/** Mô hình trả lời gần nhất cho ChatGPT / Gemini trên máy này, giữ qua các phiên. */
let helperModels: { chatgpt?: string; gemini?: string } = {}
const HELPER_MODELS_KEY = 'helperModels'
let chatgptSlot = 0
let gemmaSlot = 0
/** What `agy models` printed and when: read again after AGY_MODELS_MS, or at once when agy no longer knows the model picked from it. */
/** Những gì `agy models` in ra và lúc nào: đọc lại sau AGY_MODELS_MS, hoặc ngay khi agy không còn biết mô hình đã chọn từ đó. */
let agyModels: { listing: string; at: number } | undefined
const AGY_MODELS_MS = 6 * 60 * 60_000
/** When this computer last asked Codex to update itself, kept across sessions. */
/** Lần gần nhất máy này nhờ Codex tự cập nhật, giữ qua các phiên. */
const CODEX_UPDATED_KEY = 'codexUpdatedAt'
/** The update under way, if any: ask_chatgpt waits for it so Codex never runs while it replaces itself. */
/** Lần cập nhật đang chạy, nếu có: ask_chatgpt chờ nó để Codex không bao giờ chạy trong lúc tự thay chính nó. */
let codexUpdate: Promise<void> = Promise.resolve()
/** The server that runs Gemma for this computer when it cannot (loadConfig reads it). */
/** Máy chủ chạy Gemma cho máy này khi nó không tự chạy được (loadConfig đọc). */
let gemmaServer: GemmaServer | undefined
/** How a computer that runs Gemma itself uses that server (config.js, `gemmaMode`). */
/** Máy tự chạy được Gemma dùng máy chủ đó như thế nào (config.js, `gemmaMode`). */
let gemmaMode: GemmaMode = 'auto'
/** No call goes to the Gemma server before this time on a computer that can answer itself: the server failed a moment ago. */
/** Trước thời điểm này, máy tự trả lời được không gọi máy chủ Gemma: máy chủ vừa hỏng. */
let gemmaRestUntil = 0
/** Images already handed to an earlier call, so a later one never picks them up again. */
/** Ảnh đã giao cho một lệnh gọi trước, để lệnh sau không nhặt lại. */
const takenImages = new Set<string>()
/** One image at a time, so each call can tell which new files are its own. */
/** Mỗi lần một ảnh, để mỗi lệnh gọi biết file mới nào là của mình. */
let imageQueue: Promise<unknown> = Promise.resolve()

/** Image files under agy's folder (three levels down), with when each was written. */
/** Các file ảnh dưới thư mục của agy (sâu tới ba cấp), kèm lúc mỗi file được ghi. */
async function listImages($: EngineInterface, dir: string, depth = 0): Promise<{ path: string; mtimeMs: number }[]> {
  const out: { path: string; mtimeMs: number }[] = []
  let entries: Awaited<ReturnType<EngineInterface['fs']['list']>> = []
  try {
    entries = await $.fs.list(dir)
  } catch {
    return out
  }
  for (const e of entries) {
    const p = `${dir}/${e.name}`
    if (e.kind === 'dir' && depth < 3) out.push(...(await listImages($, p, depth + 1)))
    else if (e.kind === 'file') out.push({ path: p, mtimeMs: e.mtimeMs })
  }
  return out
}

/** Copies a file byte for byte (the plugin writes only text): cp, or PowerShell on Windows with the paths in variables, never in the command. */
/** Chép file từng byte (plugin chỉ ghi được chữ): cp, hoặc PowerShell trên Windows với đường dẫn để trong biến, không bao giờ trong câu lệnh. */
async function copyFile($: EngineInterface, src: string, dst: string, windows: boolean): Promise<boolean> {
  const r = windows
    ? await $.process.run(['powershell', '-NoProfile', '-NonInteractive', '-Command', 'Copy-Item -LiteralPath $env:AIW_SRC -Destination $env:AIW_DST'], {
        env: { AIW_SRC: src, AIW_DST: dst },
        timeoutMs: 30_000,
      })
    : await $.process.run(['cp', src, dst], { timeoutMs: 30_000 })
  return r.exitCode === 0
}

/** Gemini draws through agy; the newest new file is its final answer, copied with any drafts into ~/Pictures/AI Worker. */
/** Gemini vẽ qua agy; file mới nhất là bản chốt của nó, được chép cùng các bản nháp vào ~/Pictures/AI Worker. */
async function drawImage($: EngineInterface, agy: string, prompt: string, fileName: unknown, work: string): Promise<{ text: string; isError: boolean }> {
  const windows = (await $.env.get('OS')) === 'Windows_NT'
  const home = (await $.env.get('HOME')) || (await $.env.get('USERPROFILE')) || ''
  const brain = `${home}/${AGY_BRAIN}`
  const since = await $.clock.now()
  // agy and the wait for its file share the call's time
  // agy và lúc chờ file của nó dùng chung thời gian của lệnh gọi
  const r = await runHelper($, imageArgv(agy, prompt), { cwd: work, stdin: '', timeoutMs: WORKER_TIMEOUT_MS - IMAGE_SETTLE_MS })
  let images = newImages(await listImages($, brain), since, takenImages)
  for (const until = (await $.clock.now()) + IMAGE_SETTLE_MS; !images.length && (await $.clock.now()) < until; ) {
    await $.clock.sleep(2000)
    images = newImages(await listImages($, brain), since, takenImages)
  }
  if (!images.length) return { text: tx('Gemini could not create the image (exit code {code}). {details}', { code: r.exitCode, details: `${r.stdout}\n${r.stderr}`.trim().slice(-800) }), isError: true }
  images.forEach(p => takenImages.add(p))
  const dir = `${home}/${IMAGE_DIR}`
  await (windows
    ? $.process.run(['powershell', '-NoProfile', '-NonInteractive', '-Command', 'New-Item -ItemType Directory -Force -Path $env:AIW_DST | Out-Null'], { env: { AIW_DST: dir }, timeoutMs: 30_000 })
    : $.process.run(['mkdir', '-p', dir], { timeoutMs: 30_000 })
  ).catch(() => undefined)
  const existing = new Set((await $.fs.list(dir).catch(() => [])).map(e => `${dir}/${e.name}`))
  const targets = imageTargets(images, dir, safeImageName(fileName), p => existing.has(p))
  const saved: string[] = []
  for (const [i, src] of images.entries()) {
    const to = targets[i] ?? src
    saved.push(to !== src && (await copyFile($, src, to, windows).catch(() => false)) ? to : src)
  }
  const final = saved[saved.length - 1]
  const lines = [tx('Nano Banana (Gemini) created the image. Final version (the last one Gemini made):'), `- ${final}`]
  if (saved.length > 1) lines.push(tx('Drafts Gemini made earlier (they may not match the request):'), ...saved.slice(0, -1).map(p => `- ${p}`))
  return { text: `${lines.join('\n')}\n\n${tx("Gemini's notes:")}\n${r.stdout.trim().slice(0, 1500)}`, isError: false }
}

/** The models agy lets this account use (`agy models`), kept AGY_MODELS_MS; empty when agy cannot list them, read again in 5 minutes. */
/** Các mô hình agy cho tài khoản này dùng (`agy models`), giữ AGY_MODELS_MS; trống khi agy không liệt kê được, 5 phút sau đọc lại. */
async function agyModelList($: EngineInterface, agy: string, cwd: string): Promise<string> {
  const now = await $.clock.now()
  if (agyModels && now - agyModels.at < AGY_MODELS_MS) return agyModels.listing
  let listing = ''
  try {
    const r = await runHelper($, [agy, 'models'], { cwd, stdin: '', timeoutMs: 30_000 })
    if (r.exitCode === 0) listing = r.stdout
  } catch {
    // agy did not run: it chooses its own model
    // agy không chạy được: nó tự chọn mô hình
  }
  agyModels = { listing, at: listing ? now : now - AGY_MODELS_MS + 5 * 60_000 }
  return listing
}

/**
 * Codex's own `codex update`, at most once a day, at the start of a session: the ChatGPT model it uses by default comes with its
 * version, so a staff computer keeps the newest without anyone typing a command. Same on macOS, Windows and Linux, since Codex knows
 * how it was installed (the official installer or npm, both in the person's own folders: no admin password). The day is counted
 * before it runs, so an update that fails is tried again tomorrow, not at every session. AI_WORKER_CODEX_UPDATE=0 turns it off.
 */
/** `codex update` của chính Codex, nhiều nhất mỗi ngày một lần, lúc phiên bắt đầu: mô hình ChatGPT mặc định đi theo phiên bản của nó, nên máy nhân viên luôn có bản mới nhất mà không ai phải gõ lệnh. Như nhau trên macOS, Windows và Linux, vì Codex biết mình được cài thế nào (bộ cài chính thức hay npm, đều trong thư mục của chính người dùng: không cần mật khẩu quản trị). Ngày được tính trước khi chạy, nên lần cập nhật hỏng sẽ thử lại vào hôm sau, không phải mỗi phiên. AI_WORKER_CODEX_UPDATE=0 để tắt. */
async function updateCodex($: EngineInterface, findCodex: () => Promise<string | undefined>): Promise<void> {
  if ((await $.env.get('AI_WORKER_CODEX_UPDATE').catch(() => undefined)) === '0') return
  const now = await $.clock.now()
  if (!codexUpdateDue(await $.store.get(CODEX_UPDATED_KEY).catch(() => undefined), now)) return
  // looked for only once it is due, so the other sessions of the day start no program for it
  // chỉ tìm khi đã tới hạn, để các phiên khác trong ngày không phải chạy chương trình nào cho việc này
  const codex = await findCodex()
  if (!codex) return
  await $.store.set(CODEX_UPDATED_KEY, now).catch(() => undefined)
  try {
    await runHelper($, [codex, 'update'], { stdin: '', timeoutMs: CODEX_UPDATE_TIMEOUT_MS })
  } catch {
    // no network or no update: the old Codex keeps working
    // không có mạng hay không cập nhật được: Codex cũ vẫn chạy
  }
}

/** Runs `argv`; a Windows .cmd/.bat launcher (an npm install) needs cmd to start it. */
/** Chạy `argv`; bộ khởi chạy .cmd/.bat của Windows (bản cài npm) cần cmd để chạy. */
async function runHelper($: EngineInterface, argv: string[], init: { cwd?: string; stdin?: string; timeoutMs?: number } = {}) {
  const wrapped = isBatchLauncher(argv[0] ?? '') ? ['cmd', '/d', '/c', ...argv] : argv
  return $.process.run(wrapped, init)
}

/** The first of `names` that runs (`--version` exits 0), looked up on PATH then in the usual install folders. */
/** Chương trình đầu tiên trong `names` chạy được (`--version` thoát với mã 0), tìm trên PATH rồi trong các thư mục cài thường gặp. */
async function findProgram($: EngineInterface, names: string[], folders: string[], windows: boolean): Promise<string | undefined> {
  const tries: string[] = []
  for (const n of names) {
    try {
      const r = await $.process.run(windows ? ['where', n] : ['sh', '-lc', `command -v ${n}`], { timeoutMs: 10_000 })
      if (r.exitCode === 0) tries.push(...r.stdout.split(/\r?\n/).map(l => l.trim()).filter(Boolean))
    } catch {
      // no shell or no such program
      // không có shell hoặc không có chương trình đó
    }
    for (const f of folders) tries.push(`${f}/${n}`, ...(windows ? [`${f}\\${n}.exe`, `${f}\\${n}.cmd`] : []))
  }
  for (const t of tries) {
    try {
      if ((await runHelper($, [t, '--version'], { timeoutMs: 20_000 })).exitCode === 0) return t
    } catch {
      // not there
      // không có ở đó
    }
  }
  return undefined
}

/** What this computer's own Ollama says now: it has Gemma, it answers without it, or it does not answer. */
/** Ollama của chính máy này nói gì lúc này: có Gemma, trả lời nhưng không có, hoặc không trả lời. */
async function localGemma($: EngineInterface): Promise<'has' | 'lacks' | 'off'> {
  try {
    // Ollama on this computer answers at once; a hung one must not hold the start of the session
    // Ollama trên chính máy này trả lời ngay; một Ollama bị treo không được giữ lúc mở phiên
    const r = await net($, 5_000)(`${OLLAMA_URL}/api/tags`, { method: 'GET', headers: {} })
    if (r.ok) return pickGemma(r.text) ? 'has' : 'lacks'
  } catch {
    // Ollama not installed or not running
    // Ollama chưa cài hoặc không chạy
  }
  return 'off'
}

/** Whether this computer has run Gemma itself: then an Ollama that is merely off never sends its work to the server (workers.ts, gemmaPlace). */
/** Máy này đã từng tự chạy Gemma hay chưa: nếu rồi thì Ollama chỉ đang tắt không bao giờ làm việc của nó bị gửi sang máy chủ (workers.ts, gemmaPlace). */
const GEMMA_HERE_KEY = 'gemmaRanHere'

/** Gemma for the plugin's own tool: on this computer when it runs gemma4:26b, else on the server it was given, else none. */
/** Gemma cho công cụ riêng của plugin: trên máy này khi nó chạy được gemma4:26b, nếu không thì trên máy chủ được cho, nếu không nữa thì không có. */
async function findGemma($: EngineInterface): Promise<OwnWorkers> {
  const local = await localGemma($)
  const ranHere = (await $.store.get(GEMMA_HERE_KEY).catch(() => undefined)) === true
  if (local === 'has' && !ranHere) await $.store.set(GEMMA_HERE_KEY, true).catch(() => undefined)
  // Ollama answers and the model is gone: the person removed it, so this is no longer a computer that runs Gemma itself
  // Ollama trả lời mà mô hình không còn: người dùng đã gỡ nó, nên đây không còn là máy tự chạy Gemma
  if (local === 'lacks' && ranHere) await $.store.delete(GEMMA_HERE_KEY).catch(() => undefined)
  return gemmaWorkers(local, ranHere, gemmaServer, gemmaMode)
}

/** The folders the helpers' installers put them in, beside PATH. */
/** Các thư mục mà bộ cài của các trợ lý đặt chúng vào, ngoài PATH. */
function helperBins(home: string, windows: boolean): string[] {
  return windows
    ? [`${home}\\.local\\bin`, `${home}\\AppData\\Roaming\\npm`, `${home}\\AppData\\Local\\Programs\\OpenAI\\Codex\\bin`]
    : [`${home}/.local/bin`, `${home}/.local/node/bin`, `${home}/.codex/bin`, '/opt/homebrew/bin', '/usr/local/bin']
}

/**
 * The Codex program to keep up to date: the one the plugin's own tools run, or, when ai-workers does the delegating instead
 * (own.chatgpt is then the word 'ai-workers', or empty), the codex found on this computer, so every computer updates the same way.
 */
/** Chương trình Codex cần giữ mới: cái mà công cụ riêng của plugin chạy, hoặc khi ai-workers lo việc giao (own.chatgpt khi đó là chữ 'ai-workers', hay trống) thì codex tìm thấy trên máy này, để mọi máy cập nhật như nhau. */
async function codexToUpdate($: EngineInterface, own: OwnWorkers): Promise<string | undefined> {
  if (own.chatgpt && own.chatgpt !== 'ai-workers') return own.chatgpt
  // without ai-workers the plugin already looked for codex and found none
  // không có ai-workers thì plugin đã tìm codex và không thấy
  if (!viaMcp) return undefined
  const windows = (await $.env.get('OS')) === 'Windows_NT'
  const home = (await $.env.get('HOME')) || (await $.env.get('USERPROFILE')) || ''
  return findProgram($, ['codex'], helperBins(home, windows), windows)
}

async function findOwnWorkers($: EngineInterface): Promise<OwnWorkers> {
  let mcp: string[] = []
  try {
    mcp = (await $.tool.list()).map(t => t.name).filter(n => n.startsWith('mcp__ai-workers__'))
  } catch {
    // list unavailable: look for the programs
    // không liệt kê được: đi tìm các chương trình
  }
  if (mcp.length) {
    // ai-workers delegates on this machine: report what it offers, find only Gemma's model
    // ai-workers giao việc trên máy này: báo những gì nó cung cấp, chỉ tìm mô hình của Gemma
    viaMcp = mcpSeen = true
    const found: OwnWorkers = {}
    if ((await localGemma($)) === 'has') found.gemma = GEMMA_MODEL
    if (mcp.includes('mcp__ai-workers__ask_chatgpt')) found.chatgpt = 'ai-workers'
    if (mcp.includes('mcp__ai-workers__ask_gemini')) found.gemini = 'ai-workers'
    return found
  }
  const windows = (await $.env.get('OS')) === 'Windows_NT'
  const home = (await $.env.get('HOME')) || (await $.env.get('USERPROFILE')) || ''
  // ai-workers is set up but not connected yet (it starts after the plugin): leave the delegation to it, lookForMcp fills in the rest
  // ai-workers đã được cài nhưng chưa kết nối (nó khởi động sau plugin): để nó phụ trách giao việc, lookForMcp sẽ điền phần còn lại
  const appData = (await $.env.get('APPDATA')) || `${home}/Library/Application Support`
  const configs = [`${appData}/Claude/claude_desktop_config.json`]
  // the Claude app installed from the Microsoft Store (MSIX) keeps its settings in %LOCALAPPDATA%\Claude-Data\<package>\
  // app Claude cài từ Microsoft Store (MSIX) để thiết lập trong %LOCALAPPDATA%\Claude-Data\<gói>\
  const localAppData = await $.env.get('LOCALAPPDATA')
  if (localAppData) {
    try {
      for (const e of await $.fs.list(`${localAppData}/Claude-Data`)) {
        if (e.kind === 'dir') configs.push(`${localAppData}/Claude-Data/${e.name}/claude_desktop_config.json`)
      }
    } catch {
      // no Store app on this computer
      // máy này không có app bản Store
    }
  }
  configs.push(`${home}/.claude.json`)
  for (const f of configs) {
    try {
      if (!mcpConfigured(await $.fs.read(f))) continue
    } catch {
      continue
    }
    viaMcp = true
    const found: OwnWorkers = {}
    if ((await localGemma($)) === 'has') found.gemma = GEMMA_MODEL
    return found
  }
  const found: OwnWorkers = await findGemma($)
  const bins = helperBins(home, windows)
  found.chatgpt = await findProgram($, ['codex'], bins, windows)
  found.gemini = await findProgram($, ['agy'], bins, windows)
  return found
}

/** Whether this session has the /handoff skill: the plugin ships it (skills/handoff), or the machine has its own (~/.claude/skills/handoff). The context warning then points to it. */
/** Phiên này có skill /handoff không: plugin mang sẵn (skills/handoff), hoặc máy có bản riêng (~/.claude/skills/handoff). Cảnh báo ngữ cảnh khi đó sẽ trỏ tới nó. */
let handoffSkill: boolean | undefined
async function hasHandoffSkill($: EngineInterface): Promise<boolean> {
  if (handoffSkill !== undefined) return handoffSkill
  const home = (await $.env.get('HOME')) || (await $.env.get('USERPROFILE')) || ''
  let found = false
  for (const dir of [`${$.plugin.root.replace(/[\\/]+$/, '')}/skills/handoff`, `${home}/.claude/skills/handoff`]) {
    try {
      if (await $.fs.read(`${dir}/SKILL.md`)) {
        found = true
        break
      }
    } catch {
      // not there: try the next place
      // không có ở đây: thử chỗ kế
    }
  }
  handoffSkill = found
  return handoffSkill
}

/** Writes which desks this machine can fill, for the page (a desk with no helper behind it is hidden). */
/** Ghi những bàn nào máy này có thể điền, cho trang (bàn không có trợ lý đứng sau thì bị ẩn). */
async function writeOwnWorkers($: EngineInterface) {
  const present = viaMcp || !own ? null : { gemma: !!own.gemma, chatgpt: !!own.chatgpt, gemini: !!own.gemini }
  setInstalled(present)
  try {
    await $.fs.write(`${await webFolder($)}/installed.js`, `window.__aiWorkerInstalled = ${JSON.stringify(present)};\n`)
  } catch {
    // the page keeps every desk
    // trang giữ mọi bàn
  }
}

// A tool call's own input, without the fields the event carries beside it (tool, tool_use_id, agentId).
// `$.tool.check` is given this: for Bash, whose rules read the command, the event's fields beside the input made the
// engine answer "ask" for a command it then let through. For the plugin's own tools the answer was the same either way.
// Đầu vào của chính lệnh gọi công cụ, không kèm các trường mà sự kiện mang theo (tool, tool_use_id, agentId).
// `$.tool.check` nhận đúng phần này: với Bash, nơi quy tắc đọc câu lệnh, các trường của sự kiện nằm cạnh đầu vào làm
// engine trả lời "ask" cho một lệnh mà sau đó nó vẫn cho chạy. Với công cụ riêng của plugin thì kết quả như nhau.
function toolInput(args: Record<string, unknown>): Record<string, unknown> {
  const { tool: _tool, tool_use_id: _id, agentId: _agent, ...input } = args
  return input
}

/** The plugin answers these tools itself, so the engine's permission step must be asked here. Text for ChatGPT or Gemini leaves this computer. */
/** Plugin tự trả lời các công cụ này, nên phải hỏi bước kiểm quyền của engine ở đây. Chữ gửi cho ChatGPT hay Gemini rời khỏi máy này. */
type Refused = { outcome?: 'refused' | 'declined'; found?: string[] }
async function refuseToSend($: EngineInterface, name: string, args: Record<string, unknown>, prompt: string, why: Refused, gemmaHost?: string): Promise<string | undefined> {
  const tool = `mcp__ai-worker__${name}`
  const verdict = await $.tool.check({ tool, input: toolInput(args) }).catch(() => ({ decision: 'ask' as const }))
  // Gemma on this computer sends nothing out and is not asked about; Gemma on a server is another machine, asked about like the two below
  // Gemma trên máy này không gửi gì ra ngoài nên không bị hỏi; Gemma trên máy chủ là một máy khác, bị hỏi như hai trợ lý bên dưới
  const worker =
    name === 'ask_chatgpt' ? 'ChatGPT'
    : name === 'ask_gemini' || name === 'generate_image' ? 'Gemini'
    : name === 'ask_local' && gemmaHost ? tx('Gemma on the server {host}', { host: gemmaHost })
    : undefined
  // a key, a token or a password in the text stops it here, before anyone is asked: it never leaves, whatever the mode
  // khoá, token hay mật khẩu trong chữ thì dừng ở đây, trước khi hỏi ai: nó không bao giờ rời máy, ở mọi chế độ
  const secrets = worker ? findSecrets(prompt) : []
  if (worker && secrets.length) {
    await noteBlock($, 'secret', prompt.slice(0, 200))
    why.outcome = 'refused'
    why.found = secrets.map(x => x.kind)
    return secretRefusal(secrets, worker)
  }
  const answer = sendingNeedsAsking(verdict.decision, worker, !!(verdict as { rule?: unknown }).rule)
    ? await $.ui.ask(tx('Send this text to {worker}?\n\n{preview}', { worker: worker ?? '', preview: prompt.slice(0, 600) }), {
        options: [tx('Send'), tx('Do not send')],
        header: tx('Send out'),
      }).catch(() => '')
    : undefined
  const refusal = sendingRefusal(verdict.decision, answer, tx('Send'))
  if (refusal) why.outcome = 'declined'
  return refusal
}

async function serveOwn($: EngineInterface, name: string, args: Record<string, unknown>, why: Refused = {}): Promise<ToolCallResult> {
  const prompt = typeof args.prompt === 'string' ? args.prompt : ''
  const answer = (text: string, isError = false) => ({ result: text, isError }) as unknown as ToolCallResult
  if (!prompt.trim()) return answer(tx('The prompt is missing.'), true)
  // Gemma: on this computer nothing leaves and nobody is asked; a call bound for the server is asked about like ChatGPT and Gemini.
  // A computer that can answer itself skips a server that failed a moment ago, and then nothing leaves either
  // Gemma: trên máy này thì không gì rời máy và không ai bị hỏi; lệnh gọi đi tới máy chủ thì bị hỏi như ChatGPT và Gemini.
  // Máy tự trả lời được thì bỏ qua máy chủ vừa hỏng, và khi đó cũng không gì rời máy
  const now = await $.clock.now()
  const toServer = name === 'ask_local' && !!own?.gemma && gemmaTarget(own, args.where) === 'server'
  const resting = toServer && !!own && gemmaFallsBack(own) && now < gemmaRestUntil
  const refusal = await refuseToSend($, name, args, prompt, why, toServer && !resting ? gemmaServer?.host : undefined)
  if (refusal) return answer(refusal, true)
  const work = `${await webFolder($)}/viec`
  try {
    if (name === 'ask_local') {
      if (!own?.gemma) return answer(tx('This computer has no Gemma: it does not run {model} itself and no Gemma server is set up. Claude can do this work itself.', { model: GEMMA_MODEL }), true)
      const here = async () => {
        const r = await $.process.run(['curl', '-s', '-m', String(WORKER_TIMEOUT_MS / 1000), `${OLLAMA_URL}/api/chat`, '-d', '@-'], {
          stdin: gemmaRequest(GEMMA_MODEL, prompt),
          timeoutMs: WORKER_TIMEOUT_MS + 30_000,
        })
        return gemmaAnswer(r.stdout)
      }
      if (!toServer) {
        const g = await here()
        return answer(g.text, g.isError)
      }
      const fallsBack = gemmaFallsBack(own)
      if (resting && gemmaServer) {
        const g = gemmaFellBack(tx('The Gemma server {host} failed a few minutes ago, so it was not tried this time and nothing left this computer.', { host: gemmaServer.host }), await here())
        return answer(g.text, g.isError)
      }
      const onServer = async (): Promise<{ text: string; isError: boolean }> => {
        if (!gemmaServer) return { text: tx('The Gemma server is no longer set up on this computer. Claude can do this work itself.'), isError: true }
        // the server's own key when it has one, else this computer's key, which the team board checks for Caddy (server/gemma.caddy)
        // khoá riêng của máy chủ khi có, nếu không thì khoá của máy này, do bảng nhóm kiểm giúp Caddy (server/gemma.caddy)
        const mine = await $.store.get(DEVICE_KEY).catch(() => undefined)
        const key = gemmaServer.key ?? (typeof mine === 'string' && mine.startsWith('awd1.') ? mine : undefined)
        if (!key) return { text: tx('This computer has no key of its own for the Gemma server {host} yet: it gets one after it first sends its numbers to the team board. Try again later, or Claude can do this work itself.', { host: gemmaServer.host }), isError: true }
        // a few header files in turn (calls may overlap); emptied after use, the plugin cannot delete files
        // vài file header lần lượt (các lệnh gọi có thể chồng nhau); làm trống sau khi dùng, vì plugin không xoá được file
        const headerFile = `${work}/gemma-${(gemmaSlot = (gemmaSlot + 1) % 8)}.txt`
        await $.fs.write(headerFile, `Authorization: Bearer ${key}\n`)
        const r = await $.process
          .run(gemmaServerArgv(gemmaServer, headerFile, WORKER_TIMEOUT_MS / 1000), { stdin: gemmaRequest(gemmaServer.model, prompt), timeoutMs: WORKER_TIMEOUT_MS + 30_000 })
          .finally(() => $.fs.write(headerFile, '').catch(() => undefined))
        return gemmaServerAnswer(r.stdout, gemmaServer.host)
      }
      // a run that throws (killed at its time limit) is a server that did not answer
      // lần chạy ném lỗi (bị dừng khi hết giờ) cũng là máy chủ không trả lời
      const g = await onServer().catch(() => gemmaServerAnswer('', gemmaServer?.host ?? ''))
      if (!g.isError || !fallsBack) return answer(g.text, g.isError)
      // the server failed and this computer runs Gemma itself: answer here, say so, and leave the server alone for a while
      // máy chủ hỏng mà máy này tự chạy được Gemma: trả lời tại đây, nói rõ, và để máy chủ yên một lúc
      gemmaRestUntil = (await $.clock.now()) + GEMMA_REST_MS
      const back = gemmaFellBack(g.text, await here())
      return answer(back.text, back.isError)
    }
    if (name === 'ask_chatgpt') {
      if (!own?.chatgpt) return answer(tx('The Codex CLI is not installed on this computer.'), true)
      // a few answer files in turn (calls may overlap); emptied after reading, the plugin cannot delete files
      // vài file trả lời lần lượt (các lệnh gọi có thể chồng nhau); làm trống sau khi đọc, vì plugin không xoá được file
      const out = `${work}/chatgpt-${(chatgptSlot = (chatgptSlot + 1) % 8)}.txt`
      await $.fs.write(out, '')
      // never while Codex is replacing itself
      // không chạy trong lúc Codex đang tự thay chính nó
      await codexUpdate
      const r = await runHelper($, codexArgv(own.chatgpt, out, args.level), { cwd: work, stdin: codexInput(prompt), timeoutMs: WORKER_TIMEOUT_MS })
      const text = (await $.fs.read(out).catch(() => '')).trim()
      await $.fs.write(out, '').catch(() => undefined)
      // codex prints its settings to stderr before answering: "model: gpt-..."
      // codex in cài đặt của nó ra stderr trước khi trả lời: "model: gpt-..."
      const effort = /^reasoning effort:\s*(\S+)/m.exec(r.stderr)?.[1]
      const name = /^model:\s*(\S+)/m.exec(r.stderr)?.[1]
      const model = name && effort ? `${name} (${effort})` : name
      if (text) return answer(model ? `${text}\n\n${tx('(model: {model})', { model })}` : text)
      const why = `${r.stderr}\n${r.stdout}`
      if (/log ?in|auth|sign in|401/i.test(why)) return answer(tx('Codex is not logged in: open Terminal, type codex login, and sign in with the team ChatGPT account.'), true)
      return answer(tx('ChatGPT did not answer (exit code {code}). {details}', { code: r.exitCode, details: why.trim().slice(-500) }), true)
    }
    if (name === 'generate_image') {
      if (!own?.gemini) return answer(tx('Gemini (Antigravity CLI) is not installed on this computer.'), true)
      if (isBatchLauncher(own.gemini)) return answer(tx('Gemini was not started: this computer runs it through a .cmd or .bat launcher, which is not safe for this text. Ask your admin to install the standard Antigravity CLI.'), true)
      const agy = own.gemini
      const job = imageQueue.then(() => drawImage($, agy, prompt, args.file_name, work))
      imageQueue = job.catch(() => undefined)
      const g = await job
      return answer(g.text, g.isError)
    }
    if (name === 'ask_gemini') {
      if (!own?.gemini) return answer(tx('Gemini (Antigravity CLI) is not installed on this computer.'), true)
      if (isBatchLauncher(own.gemini)) return answer(tx('Gemini was not started: this computer runs it through a .cmd or .bat launcher, which is not safe for this text. Ask your admin to install the standard Antigravity CLI.'), true)
      const agy = own.gemini
      // the newest model this account has, at the level asked for; a model withdrawn since the list was read is tried once more
      // with a fresh list
      // bản mới nhất tài khoản này có, ở mức được hỏi; mô hình bị rút sau khi đọc danh sách thì thử thêm một lần với danh sách mới
      const ask = async () => runHelper($, agyArgv(agy, prompt, pickAgyModel(await agyModelList($, agy, work), args.level)), { cwd: work, stdin: '', timeoutMs: WORKER_TIMEOUT_MS })
      let r = await ask()
      if (r.exitCode !== 0 && /not recognized as a known model/.test(`${r.stderr}\n${r.stdout}`)) {
        agyModels = undefined
        r = await ask()
      }
      const text = r.stdout.trim()
      if (r.exitCode === 0 && text) {
        // agy does not print its model; its run log names it
        // agy không in mô hình của nó; nhật ký chạy của nó có tên
        const home = (await $.env.get('HOME')) || (await $.env.get('USERPROFILE')) || ''
        const log = await $.fs.read(`${home}/.gemini/antigravity-cli/cli.log`).catch(() => '')
        const all = [...log.matchAll(/model override to backend: label="([^"]+)"/g)]
        const model = all.length ? all[all.length - 1]![1] ?? '' : ''
        return answer(model ? `${text}\n\n${tx('(model: {model})', { model })}` : text)
      }
      return answer(tx('Gemini did not answer (exit code {code}). {details}', { code: r.exitCode, details: `${r.stderr}`.trim().slice(-500) }), true)
    }
  } catch (err) {
    return answer(tx('Could not run: {reason}', { reason: String((err as Error)?.message ?? err) }), true)
  }
  return answer(tx('No such tool.'), true)
}

/** The language in use: AI_WORKER_LANG first, then what the person saved, then the system's own (the hook sandbox has no process.env). */
/** Ngôn ngữ đang dùng: trước hết là AI_WORKER_LANG, rồi tới lựa chọn người dùng đã lưu, rồi tới của hệ thống (sandbox của hook không có process.env). */
async function chosenLanguage($: EngineInterface, saved: unknown): Promise<unknown> {
  const forced = await $.env.get('AI_WORKER_LANG')
  if (forced) return forced
  if (saved === 'en' || saved === 'vi') return saved
  const locale = (await $.env.get('LC_ALL')) || (await $.env.get('LC_MESSAGES')) || (await $.env.get('LANG')) || ''
  return /^vi(?![a-z])/i.test(locale) ? 'vi' : undefined
}

/** Reads the team's config.js (a JSON object after `=`) into the drawing's words and names. */
/** Đọc config.js của nhóm (một đối tượng JSON sau dấu `=`) thành chữ và tên cho hình vẽ. */
async function loadConfig($: EngineInterface, dir: string) {
  const readJs = async (path: string): Promise<(OfficeConfig & { sharing?: Record<string, unknown>; language?: unknown }) | undefined> => {
    try {
      const raw = await $.fs.read(path)
      return JSON.parse(raw.slice(raw.indexOf('{'), raw.lastIndexOf('}') + 1))
    } catch {
      // a missing or broken file leaves the defaults
      // file thiếu hoặc hỏng thì giữ nguyên mặc định
      return undefined
    }
  }
  const mine = await readJs(`${dir}/config.js`)
  // a company package ships its sharing settings (the NAS) in company.json; this machine's config.js overrides them
  // gói công ty mang sẵn thiết lập chia sẻ (NAS) trong company.json; config.js của máy này ghi đè chúng
  const shipped = await readJs(`${$.plugin.root}/web/company.json`)
  let person: Record<string, unknown> = {}
  try {
    person = JSON.parse(await $.fs.read(`${dir}/user.json`))
  } catch {
    // the installer writes it only for a team package
    // trình cài đặt chỉ ghi nó cho gói của nhóm
  }
  // the language first (user.json, then config.js), so every message from here on uses it
  // ngôn ngữ trước (user.json, rồi config.js), để mọi thông báo từ đây trở đi dùng nó
  setLang(await chosenLanguage($, person.language || mine?.language))
  // the page follows this choice too, unless its visitor picked with the EN / VI buttons
  // trang cũng theo lựa chọn này, trừ khi người xem đã chọn bằng nút EN / VI
  await $.fs.write(`${dir}/language.js`, pageLanguageScript((await $.env.get('AI_WORKER_LANG')) || person.language || mine?.language)).catch(() => undefined)
  applyConfig(mine ?? {})
  // on unless this computer's config.js says false: someone who writes code all day may turn the question off
  // bật, trừ khi config.js của máy này ghi false: người viết code cả ngày có thể tắt câu hỏi
  askBeforeDestructive = (mine as Record<string, unknown> | undefined)?.askBeforeDestructive !== false
  // off unless this computer's config.js says true: a team that wants each commit to state its cause and what was measured
  // tắt, trừ khi config.js của máy này ghi true: nhóm muốn mỗi commit ghi nguyên nhân và thứ đã đo
  commitTrail = (mine as Record<string, unknown> | undefined)?.commitTrail === true
  share = readShareConfig(mergeShare(shipped?.sharing, mine?.sharing, person), dir.slice(0, -WEB_DIR.length))
  // the Gemma server for a computer too weak to run Gemma: the address may come with the package or from config.js; a key, when the
  // server is not behind the team board, only from gemma-server.json, which sits beside the web folder where no page reads
  // máy chủ Gemma cho máy quá yếu không tự chạy được: địa chỉ có thể đi kèm gói hoặc từ config.js; khoá, khi máy chủ không đứng
  // sau bảng nhóm, chỉ lấy từ gemma-server.json, nằm cạnh thư mục web ở chỗ không trang nào đọc
  let secret: unknown
  try {
    secret = JSON.parse(await $.fs.read(`${dir}-keys/gemma-server.json`))
  } catch {
    // no such file: the computer's own key is used, or there is no Gemma server
    // không có file này: dùng khoá riêng của máy, hoặc không có máy chủ Gemma
  }
  const field = (c: unknown) => (c as { gemmaServer?: unknown } | undefined)?.gemmaServer
  // lowest of all, the server the team board announced at an earlier send: an address set here beats it
  // thấp nhất, máy chủ bảng nhóm đã báo ở một lần gửi trước: địa chỉ đặt ở đây thắng nó
  const announced = share.enabled ? await $.store.get(GEMMA_BOARD_KEY).catch(() => undefined) : undefined
  gemmaServer = readGemmaServer([field(shipped), field(mine)], secret, announced)
  gemmaMode = readGemmaMode((mine as { gemmaMode?: unknown } | undefined)?.gemmaMode)
}

// ---- updating the plugin: the server only hands out files; the signature and hash decide ----
// ---- cập nhật plugin: máy chủ chỉ phát file; chữ ký và mã băm quyết định ----
/** Checks a signature with this package's own public keys; the Windows system copy where ssh-keygen is not on the PATH. */
/** Kiểm tra chữ ký bằng khoá công khai riêng của gói này; bản sao hệ thống của Windows khi ssh-keygen không có trong PATH. */
const signersPath = ($: EngineInterface) => `${$.plugin.root}/keys/allowed_signers`

async function checkSignature($: EngineInterface, manifest: string, sigPath: string): Promise<SignatureResult> {
  const allowed = signersPath($)
  for (const exe of ['ssh-keygen', 'C:\\Windows\\System32\\OpenSSH\\ssh-keygen.exe']) {
    try {
      return parseSignatureResult(await $.process.run([exe, '-Y', 'verify', '-f', allowed, '-I', 'ai-worker', '-n', 'ai-worker', '-s', sigPath], { stdin: manifest, timeoutMs: 30_000 }))
    } catch {
      // not this one
      // không phải cái này
    }
  }
  return 'unsupported'
}

/** This computer's own key when it has one, then the shared key: a server that knows the office networks lets only the own key of a computer allowed to send from any network through from outside. */
/** Khoá riêng của máy này khi có, rồi khoá chung: máy chủ biết các mạng văn phòng chỉ cho khoá riêng của máy được gửi từ mọi mạng đi qua từ bên ngoài. */
const keysForReleases = async ($: EngineInterface) => releaseKeys(await $.store.get(DEVICE_KEY).catch(() => undefined), share.ingestKey)

/** The server refused the network this computer is on: its front door, or the server itself for a computer not let send from any network. A wrong key gets 401 and a missing file 200, so 403 is never either. */
/** Máy chủ từ chối mạng mà máy này đang dùng: cửa trước của nó, hoặc chính máy chủ với máy chưa được gửi từ mọi mạng. Sai khoá nhận 401 và thiếu file nhận 200, nên 403 không bao giờ là một trong hai. */
class NetworkRefused extends Error {}

/** What /update says when the network is refused: what happened, what to do, and one line for the admin. No error code up front. */
/** Điều /update nói khi mạng bị từ chối: chuyện gì xảy ra, cần làm gì, và một dòng cho quản trị viên. Không đưa mã lỗi ra trước. */
const networkRefusedText = () => [
  tx('The network you are on is not allowed to reach the team server, so the new version could not be checked. Nothing is wrong with this computer.'),
  tx('The server answers only the networks your admin has added, usually the office one. Back on that network, type /ai-worker:update again.'),
  tx('Working somewhere else for a while? Ask your admin to let this computer send from any network on the Admin page. (For the admin: the server answered 403.)'),
].join('\n')

/** The newest signed manifest, if the server has one and it should be offered; says in state what it found. */
/** Manifest có chữ ký mới nhất, nếu máy chủ có và nên đưa ra; ghi vào trạng thái những gì nó tìm thấy. */
async function checkNewVersion($: EngineInterface): Promise<{ m?: Manifest; signature?: SignatureResult; text?: string }> {
  // a package with no signing key of its own can never verify an update, so there is nothing to offer
  // gói không có khoá ký riêng thì không bao giờ xác minh được một bản cập nhật, nên không có gì để đưa ra
  if (!hasSigningKeys(await $.fs.read(signersPath($)).catch(() => ''))) return {}
  const dir = `${await webFolder($)}/update`
  const keys = await keysForReleases($)
  const fetchRelease = async (name: string) => {
    // a refused own key is not dropped here: only a send may drop it, since the server says why there (hooks above, at /ingest)
    // khoá riêng bị từ chối thì không bỏ ở đây: chỉ lần gửi mới được bỏ nó, vì ở đó máy chủ nói rõ lý do (ở /ingest phía trên)
    for (const [i, key] of keys.entries()) {
      const r = await net($)(`${share.webhook}/releases/${name}`, { method: 'GET', headers: { Authorization: `Bearer ${key}` } })
      if ((r.status === 401 || r.status === 403) && i < keys.length - 1) continue
      if (r.status === 403) throw new NetworkRefused('403')
      if (!r.ok) throw new Error(tx('server returned {code}', { code: r.status }))
      return r.text
    }
    throw new Error(tx('server returned {code}', { code: 401 }))
  }
  const raw = await fetchRelease('latest.json')
  const m = parseManifest(raw)
  if (!m) return {}
  const saved = ((await $.store.get(UPDATE_KEY)) as { date?: number; checkedAt?: number } | undefined) ?? {}
  if (!shouldOfferUpdate(m, await pluginVersion($), saved.date ?? 0)) return {}
  await $.fs.write(`${dir}/latest.sig`, await fetchRelease('latest.json.sig'))
  const signature = await checkSignature($, raw, `${dir}/latest.sig`)
  if (signature === 'invalid') {
    const wrongSignature = tx('The update on the server has a wrong signature, so it was not installed. Tell your admin.')
    $.ui.toast(wrongSignature)
    return { signature, text: wrongSignature }
  }
  // already in the plugin folder: only the app still runs the old one, so the band offers to reopen it, not to update
  // đã nằm trong thư mục plugin: chỉ còn app đang chạy bản cũ, nên dải nhắc mời mở lại, không mời cập nhật
  const installed = (await versionOnDisk($)) === m.version
  await commit($, s => ({ ...s, update: { version: m.version, auto: signature === 'valid', ...(installed ? { installed } : {}) } }))
  await noteUpdateState($, m.version, installed ? 'installed' : signature !== 'valid' ? 'unverified' : undefined)
  return { m, signature }
}

/** The version in the plugin folder now, which an update may have changed while this app still runs the one it loaded. */
/** Phiên bản đang nằm trong thư mục plugin, có thể đã đổi do một lần cập nhật trong khi app này vẫn chạy bản nó đã nạp. */
async function versionOnDisk($: EngineInterface): Promise<string | undefined> {
  const root = $.plugin.root.replace(/[\\/]+$/, '')
  return $.fs.read(`${root}/.claude-plugin/plugin.json`).then(t => {
    const v = (JSON.parse(t) as { version?: unknown }).version
    return typeof v === 'string' ? v : undefined
  }, () => undefined)
}

/** What the team board asks of the plugin, as the last answer to a send said; undefined when no board has said. */
/** Điều bảng nhóm yêu cầu với plugin, theo câu trả lời gần nhất cho một lần gửi; undefined khi chưa bảng nào nói. */
async function boardPolicy($: EngineInterface): Promise<UpdatePolicy | undefined> {
  const p = (await $.store.get(POLICY_BOARD_KEY).catch(() => undefined)) as UpdatePolicy | undefined
  return p && typeof p === 'object' ? p : undefined
}

/** Whether this plugin is below the lowest version the board wants. */
/** Plugin này có thấp hơn bản thấp nhất bảng muốn không. */
async function belowMinimum($: EngineInterface): Promise<string | undefined> {
  const min = (await boardPolicy($))?.minVersion
  return min && versionOlder(await pluginVersion($), min) ? min : undefined
}

/** Keeps why this computer is not on `version` yet, for the team board; machine-wide, in the plugin's store. */
/** Giữ lý do máy này chưa ở bản `version`, cho bảng nhóm; chung cho cả máy, trong kho của plugin. */
async function noteUpdateState($: EngineInterface, version: string, state: UpdateState | undefined) {
  const saved = ((await $.store.get(UPDATE_KEY).catch(() => undefined)) as Record<string, unknown> | undefined) ?? {}
  const { state: _s, stateFor: _f, ...rest } = saved
  await $.store.set(UPDATE_KEY, state ? { ...rest, state, stateFor: version } : rest).catch(() => undefined)
}

/** The reason sent to the team board, while this app still runs an older version than the one the reason is about. */
/** Lý do gửi lên bảng nhóm, chừng nào app này còn chạy bản cũ hơn bản mà lý do nói tới. */
async function updateStateNow($: EngineInterface): Promise<UpdateState | undefined> {
  const saved = ((await $.store.get(UPDATE_KEY).catch(() => undefined)) as { state?: unknown; stateFor?: unknown } | undefined) ?? {}
  const state = UPDATE_STATES.find(x => x === saved.state)
  return state && typeof saved.stateFor === 'string' && saved.stateFor !== (await pluginVersion($)) ? state : undefined
}

/** Looks at most every few hours, from the heartbeat; a server out of reach waits for the next look. */
/** Nhìn nhiều nhất vài giờ một lần, từ nhịp tim; máy chủ ngoài tầm với thì chờ lần nhìn sau. */
async function pollNewVersion($: EngineInterface, now: number) {
  if (!share.enabled || !share.webhook || !share.ingestKey || (await $.fs.exists(`${$.plugin.root}/.git`))) return
  const saved = ((await $.store.get(UPDATE_KEY)) as { date?: number; checkedAt?: number } | undefined) ?? {}
  const every = (await belowMinimum($)) ? UPDATE_BELOW_MIN_MS : UPDATE_EVERY_MS
  if (now - (saved.checkedAt ?? 0) < every) return
  // a failed look is tried again soon, not after hours, yet not every beat: the server counts repeated errors as probing
  // một lần nhìn lỗi thì thử lại sớm, không phải sau nhiều giờ, nhưng cũng không mỗi nhịp: máy chủ coi lỗi lặp lại là dò quét
  const found = await checkNewVersion($).catch(() => undefined)
  const after = ((await $.store.get(UPDATE_KEY)) as Record<string, unknown> | undefined) ?? saved
  await $.store.set(UPDATE_KEY, { ...after, checkedAt: found ? now : now - every + Math.min(UPDATE_RETRY_MS, every) })
  // a signed version a day old goes in by itself when the board allows it, never while Claude is working: only the folder changes,
  // and the band asks the person to reopen the app when they are ready
  // bản có chữ ký đã được một ngày tự cài khi bảng cho phép, không bao giờ lúc Claude đang làm: chỉ thư mục thay đổi, và dải nhắc mời
  // người dùng mở lại app khi họ sẵn sàng
  const m = found?.m
  if (!m || (await read($, team)).claudeBusySince || (await read($, team)).update?.installed) return
  if (!autoInstallDue(m, await boardPolicy($), found.signature === 'valid', now)) return
  const done = await installUpdate($).catch(() => undefined)
  if (done?.version) await markInstalled($, done.version)
}

/** After the new version went into the folder: the band offers to reopen the app until it is reopened, and the board shows why. */
/** Sau khi bản mới đã vào thư mục: dải nhắc mời mở lại app cho tới khi app được mở lại, và bảng hiện lý do. */
async function markInstalled($: EngineInterface, version: string) {
  await commit($, s => ({ ...s, update: { version, auto: true, installed: true } }))
  await noteUpdateState($, version, 'installed')
}

/** PowerShell running the script in AIW_SCRIPT: the command line only names that variable. */
/** PowerShell chạy script trong AIW_SCRIPT: dòng lệnh chỉ nêu tên biến đó. */
const WINDOWS_POWERSHELL = ['powershell', '-NoProfile', '-NonInteractive', '-ExecutionPolicy', 'Bypass', '-Command', 'Invoke-Expression $env:AIW_SCRIPT']

/** The Claude Code that runs this plugin (it answers `--version` as Claude Code), else `claude` on the PATH; undefined when neither does. */
/** Claude Code đang chạy plugin này (nó trả lời `--version` là Claude Code), nếu không thì `claude` trong PATH; undefined khi không cái nào như vậy. */
async function claudeCodeProgram($: EngineInterface): Promise<string | undefined> {
  const found: string[] = []
  try {
    const r = (await $.env.get('OS')) === 'Windows_NT'
      ? await $.process.run(WINDOWS_POWERSHELL, { env: { AIW_SCRIPT: WINDOWS_CLAUDE_SCRIPT }, timeoutMs: 30_000 })
      : await $.process.run(['/bin/sh', '-c', UNIX_CLAUDE_SCRIPT])
    const program = r.exitCode === 0 ? claudeCandidate(r.stdout) : undefined
    if (program) found.push(program)
  } catch {
    // the PATH is still tried
    // vẫn thử PATH
  }
  found.push('claude')
  for (const program of found) {
    const v = await $.process.run([program, '--version'], { timeoutMs: 15_000 }).catch(() => undefined)
    if (v?.exitCode === 0 && isClaudeCodeVersion(v.stdout)) return program
  }
  return undefined
}

/**
 * Claude Code loads the plugin from its own copy, made when the plugin was installed, not from the folder /update
 * replaces: has it copy that folder again, the way `/plugin` updates a plugin. False when that could not be done.
 */
/** Claude Code nạp plugin từ bản chép riêng của nó, làm lúc cài plugin, không phải từ thư mục mà /update thay: nhờ nó chép lại thư mục đó, như cách `/plugin` cập nhật một plugin. False khi không làm được. */
async function refreshClaudeCopy($: EngineInterface): Promise<boolean> {
  const program = await claudeCodeProgram($)
  if (!program) return false
  for (const args of [['plugin', 'marketplace', 'update', 'ai-worker'], ['plugin', 'update', 'ai-worker@ai-worker']]) {
    const r = await $.process.run([program, ...args], { timeoutMs: 120_000 }).catch(() => undefined)
    if (r?.exitCode !== 0) return false
  }
  return true
}

/** What /update says when Claude Code could not take the new version in by itself. */
/** Điều /update nói khi Claude Code không tự nhận được bản mới. */
const refreshByHand = () => tx('If the old version still runs after that, type /plugin, choose ai-worker and update it, then reopen the app.')

/**
 * The Claude desktop app this session runs in, with the command that closes it and opens it again;
 * undefined in a terminal, an editor, or when the app cannot be told for certain.
 */
/** App Claude desktop mà phiên này đang chạy trong đó, kèm lệnh đóng rồi mở lại nó; undefined khi ở terminal, trình soạn mã, hoặc khi không nhận ra chắc chắn được app. */
async function findRestartTarget($: EngineInterface): Promise<{ pid: number; app: string; restart: string[]; env?: Record<string, string> } | undefined> {
  try {
    if (!(await $.session.surfaces()).some(s => s === 'desktop')) return undefined
    if ((await $.env.get('OS')) === 'Windows_NT') {
      // each script travels in a variable and the command line only names that variable: no quoting can break it,
      // and nothing read from the machine is ever part of a command line
      // mỗi script đi trong một biến và dòng lệnh chỉ nêu tên biến đó: không cách đặt dấu nháy nào làm hỏng được,
      // và không thứ gì đọc từ máy trở thành một phần dòng lệnh
      const powershell = WINDOWS_POWERSHELL
      const found = await $.process.run(powershell, { env: { AIW_SCRIPT: WINDOWS_FIND_SCRIPT }, timeoutMs: 30_000 })
      const host = found.exitCode === 0 ? parseWindowsHost(found.stdout) : undefined
      if (!host) return undefined
      return { pid: host.pid, app: host.app, restart: powershell, env: { AIW_SCRIPT: WINDOWS_RESTART_SCRIPT, AIW_HELPER: WINDOWS_HELPER, AIW_PID: String(host.pid), AIW_LAUNCHER: host.launcher } }
    }
    const system = (await $.process.run(['uname', '-s'])).stdout.trim()
    if (system === 'Linux') {
      // the script starts from its own parent, the program that runs this plugin
      // script đi từ tiến trình cha của nó, là chương trình đang chạy plugin này
      const found = await $.process.run(['/bin/sh', '-c', LINUX_FIND_SCRIPT])
      const host = found.exitCode === 0 ? parseLinuxHost(found.stdout) : undefined
      if (!host) return undefined
      return { pid: host.pid, app: host.app, restart: ['/bin/sh', '-c', LINUX_DETACH, LINUX_RESTART_SCRIPT, String(host.pid), host.launcher] }
    }
    if (system !== 'Darwin') return undefined
    // the shell's parent is the program that runs this plugin
    // tiến trình cha của shell là chương trình đang chạy plugin này
    const self = Number((await $.process.run(['/bin/sh', '-c', 'echo $PPID'])).stdout.trim())
    if (!Number.isInteger(self) || self <= 1) return undefined
    const host = findHostApp((await $.process.run(['ps', '-axo', 'pid=,ppid=,comm='])).stdout, self)
    if (!host) return undefined
    const id = await $.process.run(['/usr/bin/plutil', '-extract', 'CFBundleIdentifier', 'raw', '-o', '-', `${host.app}/Contents/Info.plist`])
    if (id.exitCode !== 0 || id.stdout.trim() !== DESKTOP_BUNDLE_ID) return undefined
    return { ...host, restart: ['/usr/bin/perl', '-MPOSIX', '-e', DETACH_PERL, '/bin/sh', '-c', RESTART_SCRIPT, 'sh', String(host.pid), host.app] }
  } catch {
    return undefined
  }
}

/**
 * After an update the person asked for: offers to close the Claude app and open it again, and does it on a yes.
 * Returns what to say then, or undefined when the app is not one it can reopen or the person said later.
 */
/** Sau một lần cập nhật do người dùng yêu cầu: hỏi có đóng app Claude rồi mở lại không, và làm khi được đồng ý. Trả về câu cần nói khi đó, hoặc undefined khi không phải app nó mở lại được hay người dùng chọn để sau. */
async function offerRestart($: EngineInterface, version: string): Promise<string | undefined> {
  const host = await findRestartTarget($)
  if (!host) return undefined
  const yes = tx('Reopen now')
  const answer = await $.ui
    .ask(tx('Version {version} is installed. Close the Claude app and open it again now? Sessions that are still working will stop.', { version }), {
      options: [yes, tx('Later')],
      header: tx('Update'),
    })
    .catch(() => '')
  if (answer !== yes) return undefined
  return (await reopenApp($, host)) ? tx('Updated to version {version}. The Claude app closes and opens again in a few seconds.', { version }) : undefined
}

/** Closes the Claude app and opens it again, through a program of its own: the app cannot open itself again once it has quit. */
/** Đóng app Claude rồi mở lại, qua một chương trình riêng: app đã thoát thì không tự mở lại mình được. */
async function reopenApp($: EngineInterface, host?: Awaited<ReturnType<typeof findRestartTarget>>): Promise<boolean> {
  const target = host ?? (await findRestartTarget($))
  if (!target) return false
  const started = await $.process.run(target.restart, { timeoutMs: 30_000, ...(target.env ? { env: target.env } : {}) }).catch(() => undefined)
  return started?.exitCode === 0
}

/** Updates the plugin when the person asks (/update, the Update button), then offers to reopen the app. Returns what to tell the person. */
/** Cập nhật plugin khi người dùng yêu cầu (/update, nút Cập nhật), rồi hỏi có mở lại app không. Trả về điều cần nói với người dùng. */
async function updatePlugin($: EngineInterface): Promise<string> {
  const done = await installUpdate($)
  const reopened = done.version ? await offerRestart($, done.version) : undefined
  // not reopened now: the band stays above the prompt with its Reopen button until the app is
  // chưa mở lại lúc này: dải nhắc nằm trên ô nhập kèm nút Mở lại cho tới khi app được mở lại
  if (done.version && !reopened && done.version !== (await pluginVersion($))) await markInstalled($, done.version)
  return reopened || done.text
}

/** Downloads, checks and swaps in the new version; keeps the old one beside it as `.old`. Returns what to tell the person, and the version when it went in. */
/** Tải, kiểm tra và đổi sang bản mới; giữ bản cũ bên cạnh dưới tên `.old`. Trả về điều cần nói với người dùng, và số phiên bản khi đã đổi xong. */
async function installUpdate($: EngineInterface): Promise<{ text: string; version?: string }> {
  const root = $.plugin.root.replace(/[\\/]+$/, '')
  if (await $.fs.exists(`${root}/.git`)) return { text: tx('This is a source code folder, so it does not update itself.') }
  if (!share.webhook || !share.ingestKey) return { text: tx('This computer has no server set up, so it cannot update.') }
  const { m, signature, text } = await checkNewVersion($)
  if (text) return { text }
  if (!m) return { text: tx('This computer already has the latest version.') }
  // an earlier /update already put it in, and this app still runs the old one until it is reopened: do not download it again
  // một lần /update trước đã cài nó, và app này vẫn chạy bản cũ cho tới khi mở lại: không tải lại nữa
  const onDisk = await $.fs.read(`${root}/.claude-plugin/plugin.json`).then(t => (JSON.parse(t) as { version?: unknown }).version, () => undefined)
  if (onDisk === m.version) {
    const taken = await refreshClaudeCopy($)
    const text = tx('Version {version} is already installed, but the Claude app is still running the old one. Quit the Claude app completely (Mac: Cmd+Q; Windows: right-click the Claude icon next to the clock, then Exit) and open it again.', { version: m.version })
    return { text: taken ? text : `${text}\n${refreshByHand()}`, version: m.version }
  }
  if (signature !== 'valid') return { text: tx('Version {version} is available, but this computer cannot check its signature, so it will not install it. Ask your admin for the install package.', { version: m.version }) }
  const win = (await $.env.get('OS')) === 'Windows_NT'
  const newDir = `${root}.new`
  const oldDir = `${root}.old`
  const dir = `${await webFolder($)}/update`
  const zip = `${dir}/${m.name}`
  const removeDir = (p: string) => $.process.run(win ? ['cmd', '/d', '/c', 'rmdir', '/s', '/q', p] : ['rm', '-rf', p])
  const moveDir = (a: string, b: string) => $.process.run(win ? ['cmd', '/d', '/c', 'move', '/y', a, b] : ['mv', a, b])
  // the key goes in a file: on a command line any process on the machine could read it
  // khoá đi vào một file: trên dòng lệnh, mọi tiến trình trên máy đều đọc được nó
  const headerFile = `${dir}/dau.txt`
  // the own key first, as for the manifest; a refused one falls back to the shared key
  // khoá riêng trước, như với manifest; bị từ chối thì quay về khoá chung
  let download = { exitCode: 1 }
  for (const key of await keysForReleases($)) {
    await $.fs.write(headerFile, `Authorization: Bearer ${key}\n`)
    download = await $.process.run(['curl', '-fsS', '-m', '120', '-H', `@${headerFile}`, '-o', zip, `${share.webhook}/releases/${m.name}`], { timeoutMs: 130_000 })
    await $.fs.write(headerFile, '')
    // only a refusal by the server (curl's 22) is worth the other key; a network that does not answer would not answer it either
    // chỉ lần máy chủ từ chối (mã 22 của curl) mới đáng thử khoá kia; mạng không trả lời thì cũng không trả lời khoá đó
    if (download.exitCode !== 22) break
  }
  if (download.exitCode !== 0) return { text: tx('Could not download the new version. Try again later, or tell your admin if this computer is away from the office.') }
  let bam: string | undefined
  for (const argv of [['shasum', '-a', '256', zip], ['sha256sum', zip], ['certutil', '-hashfile', zip, 'SHA256']]) {
    bam = await $.process.run(argv).then(r => (r.exitCode === 0 ? parseHash(r.stdout) : undefined)).catch(() => undefined)
    if (bam) break
  }
  if (bam !== m.sha256) return { text: tx('The downloaded package does not match its check code, so it was not installed. Tell your admin.') }
  await removeDir(newDir)
  await $.fs.write(`${newDir}/.installing`, '')
  const extracted = await $.process.run(['tar', '-xf', zip, '-C', newDir], { timeoutMs: 120_000 })
  if (extracted.exitCode !== 0) return { text: tx('Could not unpack the new version. Tell your admin.') }
  const installedVersion = (JSON.parse(await $.fs.read(`${newDir}/.claude-plugin/plugin.json`)) as { version?: unknown }).version
  if (installedVersion !== m.version) return { text: tx('The downloaded package is not the right version, so it was not installed. Tell your admin.') }
  // the team's settings and key are not in the update
  // thiết lập và khoá của nhóm không có trong bản cập nhật
  const companyFile = `${root}/web/company.json`
  if (await $.fs.exists(companyFile)) await $.fs.write(`${newDir}/web/company.json`, await $.fs.read(companyFile))
  await removeDir(oldDir)
  if ((await moveDir(root, oldDir)).exitCode !== 0) return { text: tx('Could not replace the plugin folder. Quit the app completely and type /ai-worker:update again.') }
  if ((await moveDir(newDir, root)).exitCode !== 0) {
    await moveDir(oldDir, root)
    return { text: tx('Could not replace the plugin folder, so the old version was kept. Tell your admin.') }
  }
  const saved = ((await $.store.get(UPDATE_KEY)) as { checkedAt?: number } | undefined) ?? {}
  await $.store.set(UPDATE_KEY, { ...saved, date: m.date })
  await commit($, s => ({ ...s, update: undefined }))
  const taken = await refreshClaudeCopy($)
  return { text: tx('Updated to version {version}. Quit the Claude app completely (Mac: Cmd+Q; Windows: right-click the Claude icon next to the clock, then Exit) and open it again to use the new version.', { version: m.version }) + (taken ? '' : `\n${refreshByHand()}`), version: m.version }
}

/** Copies the browser view's page and drawing code next to the session files. */
/** Chép trang và mã vẽ của trang trình duyệt vào cạnh các file phiên. */
async function installWeb($: EngineInterface) {
  try {
    const dir = await webFolder($)
    for (const name of WEB_FILES) {
      await $.fs.write(`${dir}/${name}`, await $.fs.read(`${$.plugin.root}/web/${name}`))
    }
    // the team's own words: written once, never over their edits
    // chữ riêng của nhóm: ghi một lần, không bao giờ đè lên chỗ họ đã sửa
    if (!(await $.fs.exists(`${dir}/config.js`))) {
      await $.fs.write(`${dir}/config.js`, await $.fs.read(`${$.plugin.root}/web/config.js`))
    }
    await loadConfig($, dir)
  } catch {
    // as above
    // như trên
  }
}

/**
 * On Linux, the page's http://127.0.0.1 address from web/serve.py, which starts its small server when none runs;
 * undefined on macOS and Windows, or when python3 or the server is missing.
 */
/** Trên Linux, địa chỉ http://127.0.0.1 của trang do web/serve.py trả, nó khởi động máy chủ nhỏ khi chưa có; undefined trên macOS và Windows, hoặc khi thiếu python3 hay máy chủ. */
async function servedPage($: EngineInterface, dir: string): Promise<string | undefined> {
  try {
    if ((await $.process.run(['uname', '-s'])).stdout.trim() !== 'Linux') return undefined
    const r = await $.process.run(['python3', `${dir}/serve.py`], { timeoutMs: 15000 })
    return servedUrl(r.exitCode === 0 ? r.stdout : '')
  } catch {
    // not a system with uname or python3
    // hệ thống không có uname hay python3
    return undefined
  }
}

/** Opens the browser view in the default browser; false where that cannot run. */
/** Mở trang trình duyệt bằng trình duyệt mặc định; false khi không chạy được. */
/** Opens the page in the default browser: macOS `open`, then Linux `xdg-open`, then Windows `start`. */
/** Mở trang bằng trình duyệt mặc định: `open` của macOS, rồi `xdg-open` của Linux, rồi `start` của Windows. */
async function openWeb($: EngineInterface): Promise<boolean> {
  // the copy is otherwise refreshed only when a session starts, so /reload-plugins alone left an old page
  // bản sao nếu không thì chỉ được làm mới khi một phiên bắt đầu, nên chỉ /reload-plugins sẽ để lại trang cũ
  await installWeb($)
  const dir = await webFolder($)
  const page = `${dir}/index.html`
  // on Linux the page goes over http://127.0.0.1 (web/serve.py): Ubuntu's snap Firefox may not read the hidden folder
  // trên Linux trang đi qua http://127.0.0.1 (web/serve.py): Firefox bản snap của Ubuntu không được đọc thư mục ẩn
  const served = await servedPage($, dir)
  if (served) {
    try {
      if ((await $.process.run(['xdg-open', served])).exitCode === 0) return true
    } catch {
      // no xdg-open: the file itself is tried below
      // không có xdg-open: bên dưới thử chính file
    }
  }
  for (const argv of [['open', page], ['xdg-open', page], ['cmd', '/c', 'start', '', page]]) {
    try {
      const r = await $.process.run(argv)
      if (r.exitCode === 0) return true
    } catch {
      // not this system's opener; try the next
      // không phải lệnh mở của hệ thống này; thử lệnh kế tiếp
    }
  }
  return false
}

// the salt of the prompts' fingerprints, made once on this computer and never sent
// muối của dấu vân tay đề bài, tạo một lần trên máy này và không bao giờ gửi đi
const SALT_KEY = 'delegationSalt'
let salt: string | undefined
async function delegationSalt($: EngineInterface): Promise<string> {
  if (salt) return salt
  const had = await $.store.get(SALT_KEY).catch(() => undefined)
  if (typeof had === 'string' && /^[0-9a-f]{32}$/.test(had)) return (salt = had)
  salt = newSalt()
  await $.store.set(SALT_KEY, salt).catch(() => undefined)
  return salt
}

// a record of work handed to a helper, kept with the session and sent with the machine's numbers; a record that
// cannot be kept changes nothing about the work itself
// biên bản của một việc giao cho trợ lý, giữ cùng phiên và gửi kèm số liệu của máy; biên bản không ghi được thì không
// đổi gì ở chính việc đó
async function noteDelegation($: EngineInterface, p: Omit<Parameters<typeof makeDelegation>[0], 'promptChars' | 'promptHash' | 'at'> & { prompt: string }): Promise<void> {
  try {
    const { prompt, ...rest } = p
    const record = makeDelegation({ ...rest, promptChars: prompt.length, promptHash: promptHash(await delegationSalt($), prompt), at: await $.clock.now() })
    await commit($, s => addDelegation(s, record))
  } catch {
    // nothing to do
    // không có gì phải làm
  }
}

// one stop or question of ai-worker, for the counts the board shows; the same one seen twice in a moment (the permission
// box and the check both ask) is counted once
// một lần chặn hay hỏi của ai-worker, cho các con số bảng hiện; cùng một lần thấy hai lần trong chốc lát (hộp xin phép và
// bước kiểm đều hỏi) chỉ đếm một
const MAX_BLOCKS = 200
let lastBlock = { key: '', at: 0 }
async function noteBlock($: EngineInterface, kind: BlockKind, key: string): Promise<void> {
  try {
    const at = await $.clock.now()
    if (lastBlock.key === kind + key && at - lastBlock.at < 20_000) return
    lastBlock = { key: kind + key, at }
    await commit($, s => ({ ...s, blocks: [...(s.blocks ?? []), { at, kind }].slice(-MAX_BLOCKS) }))
  } catch {
    // a count that cannot be kept changes nothing about the stop itself
    // con số không ghi được thì không đổi gì ở chính lần chặn
  }
}

async function commit($: EngineInterface, fn: (s: TeamState) => TeamState): Promise<TeamState> {
  await restoreFeed($)
  const s = await update($, team, fn)
  await save($, s)
  return s
}

// The ticker keeps elapsed times moving while anything is busy or a badge shows.
// Bộ đếm giữ thời gian trôi chạy chừng nào còn thứ đang bận hoặc còn huy hiệu hiện.
let ticker: { cancel(): void } | undefined

// a permission prompt is open in this session: set by PermissionRequest, cleared when the tool call it was for returns
// một hộp xin quyền đang mở ở phiên này: PermissionRequest đặt, xoá khi lệnh gọi công cụ của nó trả về
let permissionOpen = false

function isLively(s: TeamState, now: number): boolean {
  if (s.claudeBusySince !== undefined) return true
  if (s.subagents?.length) return true
  return s.jobs.some(j => j.endedAt === undefined || now - j.endedAt < Math.max(BADGE_MS, FX_MS))
}

// Subagents have no end event of their own here: read the engine's list while anything is lively.
// Trợ lý con ở đây không có sự kiện kết thúc riêng: đọc danh sách của engine chừng nào còn thứ đang sôi động.
const ASSISTANTS_EVERY_MS = 5000
let assistantsAt = 0

/** The model each subagent runs on, by its id, as its spawn answered: the engine's list does not say. */
/** Mô hình mà mỗi trợ lý con chạy, theo mã của nó, như lúc khởi tạo trả lời: danh sách của engine không nói. */
const agentModels = new Map<string, string>()

async function refreshAssistants($: EngineInterface, now: number) {
  assistantsAt = now
  try {
    const agents = await $.agent.list()
    const currentAgents = agents
      .filter(a => a.status === 'pending' || a.status === 'running' || a.status === 'waiting')
      .map(a => ({ name: assistantName(a.type, agentModels.get(a.id)), description: a.description.slice(0, 80) }))
      .slice(0, 20)
    const s = await read($, team)
    if (JSON.stringify(s.subagents ?? []) !== JSON.stringify(currentAgents)) await commit($, st => ({ ...st, subagents: currentAgents }))
  } catch {
    // an engine without the list: the office simply shows no names
    // engine không có danh sách này: văn phòng đơn giản là không hiện tên
  }
}

async function tick($: EngineInterface) {
  const now = await $.clock.now()
  if (now - assistantsAt >= ASSISTANTS_EVERY_MS) await refreshAssistants($, now)
  const s = await commit($, st => ({ ...st, now }))
  if (!isLively(s, now)) {
    ticker?.cancel()
    ticker = undefined
  }
}

function ensureTicker($: EngineInterface) {
  if (!ticker) ticker = $.clock.every(1000, () => void tick($))
}

/** Rules for technical work, in every session: they go with the coding and testing skills and the `planner` assistant the plugin ships. */
/** Quy tắc cho việc kỹ thuật, trong mọi phiên: đi kèm các skill viết code, kiểm thử và trợ lý `planner` mà plugin mang theo. */
const techRules = () => [
  tx('# Rules for technical work'),
  tx('- After changing the interface, open the real page and check both the desktop and the phone size before saying it is done. If you cannot check, say clearly that you have not.'),
  tx('- When the user says "split sessions": make a plan first, then evaluate. Only split when there are at least 2 large parts that can be done independently without touching the same file; otherwise give the reason in one sentence and work in the current session. If you split, show the assignment table and then create the sessions right away: mechanical parts use Sonnet, read-only parts use Haiku, design and checking stay in the main session. When done, check each session result before reporting. Commit only when the user says so. When the user says "split anyway", split the parts that can be separated and say clearly which parts cannot be.'),
  tx('- Call the `planner` assistant only after the user has agreed, because it uses a lot of quota; use it for big decisions that are hard to undo. It runs on Claude Opus: when this session itself runs on Opus or a stronger model (Fable, Mythos), do not ask about it and do not call it; plan the decision yourself and show the user the plan.'),
  tx('- The skill `improve-codebase-architecture` starts only when the user types its name. When the user asks, in any words, to look over or improve the structure of a whole project, do not do that scan yourself, and do not first ask for a folder or read any file: answer at once by telling them to type `/ai-worker:improve-codebase-architecture`, and say in one line that it reads the whole project and takes a while. A remark that some code is messy, or a request about one function, file or module, is not that: just help with it.'),
].join('\n')

/** /ai-worker:help: what the plugin gives on this computer, read from the plugin's own folder and this session. */
/** /ai-worker:help: những gì plugin có trên máy này, đọc từ thư mục của chính plugin và từ phiên này. */
const BOARD_TOOL_NAME = /^mcp__ai-worker__office_board$/

/** Which system this computer runs, in the plugin's own words for it. */
/** Máy này chạy hệ nào, theo cách gọi của plugin. */
async function hostSystem($: EngineInterface): Promise<VoiceSystem> {
  if ((await $.env.get('OS')) === 'Windows_NT') return 'Windows'
  try {
    return (await $.process.run(['uname', '-s'])).stdout.trim() === 'Darwin' ? 'Mac' : 'Linux'
  } catch {
    return 'Linux'
  }
}

/** What the board (hooks/boardtool.ts) needs from this computer, read where the engine allows: at each call. */
/** Những gì bảng (hooks/boardtool.ts) cần từ máy này, đọc ở chỗ engine cho phép: tại mỗi lần gọi. */
function boardIo($: EngineInterface): BoardIo {
  return {
    store: storeOf($),
    fetch: net($),
    webhook: share.webhook,
    userAgent: async () => {
      const system = await hostSystem($)
      return boardUserAgent(await pluginVersion($), system)
    },
    now: () => $.clock.now(),
    registerTool: () => registerBoardTool($),
  }
}

/** Put the board tool in this session's list. Called once the computer is paired, never before: an unpaired computer carries no extra tool. */
/** Đưa công cụ đọc bảng vào danh sách của phiên này. Chỉ gọi khi máy đã ghép: máy chưa ghép không mang thêm công cụ nào. */
async function registerBoardTool($: EngineInterface) {
  try {
    await $.tool.register({ name: BOARD_TOOL, description: boardToolDescription(), inputSchema: BOARD_SCHEMA, isDeferred: false })
  } catch {
    // the tool stays off this session; the next session registers it
    // công cụ vắng mặt trong phiên này; phiên sau sẽ đăng ký
  }
}

/** /ai-worker:board (hooks/boardtool.ts). */
/** /ai-worker:board (hooks/boardtool.ts). */
function runBoard($: EngineInterface, args: string): Promise<{ text: string }> {
  return runBoardOn(boardIo($), args)
}

/** The board tool: the wall view as plain lines. It reads from the team server into this conversation and sends nothing out. */
/** Công cụ đọc bảng: phần treo tường thành các dòng chữ. Nó đọc từ máy chủ của nhóm vào cuộc trò chuyện này và không gửi gì ra ngoài. */
async function serveBoard($: EngineInterface, args: Record<string, unknown>): Promise<ToolCallResult> {
  const answer = (text: string, isError = false) => ({ result: text, isError }) as unknown as ToolCallResult
  const verdict = await $.tool.check({ tool: `mcp__ai-worker__${BOARD_TOOL}`, input: toolInput(args) }).catch(() => ({ decision: 'ask' as const }))
  if (verdict.decision === 'deny') return answer(tx('Your permission settings do not allow this.'), true)
  const r = await readBoard(boardIo($))
  return answer(r.text, r.isError)
}

async function runHelp($: EngineInterface): Promise<{ text: string }> {
  const root = $.plugin.root.replace(/[\\/]+$/, '')
  const skills: SkillLine[] = []
  try {
    for (const entry of await $.fs.list(`${root}/skills`)) {
      if (entry.kind !== 'dir') continue
      let text = ''
      try {
        text = await $.fs.read(`${root}/skills/${entry.name}/SKILL.md`)
      } catch {
        // a folder with no skill in it
        // một thư mục không có skill bên trong
      }
      const line = skillLine(text, entry.name)
      if (line) skills.push(line)
    }
  } catch {
    // no skills folder: the list says none
    // không có thư mục skills: danh sách ghi là không có
  }
  skills.sort((a, b) => a.name.localeCompare(b.name))
  return { text: buildHelp({ title: BRAND.title, version: await pluginVersion($), skills, workers: own, viaMcp, sharing: share.enabled }) }
}

/** /ai-worker:voice: opens the settings page of the computer's own dictation and shows the steps. It changes no setting. */
/** /ai-worker:voice: mở trang cài đặt của tính năng đọc chính tả có sẵn trên máy và hiện các bước. Không đổi cài đặt nào. */
async function runVoice($: EngineInterface): Promise<{ text: string }> {
  const system = await hostSystem($)
  const argv = voiceSettingsCommand(system)
  let opened = false
  if (argv) {
    try {
      opened = (await $.process.run(argv, { timeoutMs: 15_000 })).exitCode === 0
    } catch {
      // the page did not open: the steps then say how to get there by hand
      // trang không mở được: khi đó các bước chỉ cách tự đi tới
    }
  }
  return { text: voiceSteps(system, opened) }
}

let askBeforeDestructive = true
let commitTrail = false

// what a session is told about the handoff notes on this computer; read once, when the session starts
// điều một phiên được báo về các ghi chú bàn giao trên máy này; đọc một lần, khi phiên bắt đầu
let handoffNotes: string | undefined

/** Lists the handoff folder (names and dates only) and keeps what the session will be told. No folder, no note: nothing is added. */
/** Liệt kê thư mục bàn giao (chỉ tên và ngày) và giữ lại điều phiên sẽ được báo. Không có thư mục, không có ghi chú: không thêm gì. */
async function readHandoffNotes($: EngineInterface) {
  const folder = `${await webFolder($)}/handoff`
  const notes: HandoffNote[] = []
  try {
    for (const entry of (await $.fs.list(folder)).slice(0, 200)) {
      const name = entry.kind === 'file' ? noteName(entry.name) : undefined
      if (!name) continue
      const stat = await $.fs.stat(`${folder}/${entry.name}`).catch(() => undefined)
      if (stat) notes.push({ name, at: stat.mtimeMs })
    }
  } catch {
    // no handoff folder yet
    // chưa có thư mục bàn giao
  }
  handoffNotes = handoffSection(newestNotes(notes), folder)
}
const SHELL_TOOL = /^(Bash|PowerShell)$/


// what Claude is told about the repository's AI settings, and the root it was read for; read when the session starts
// and again when /cd moves the session to another root
// điều Claude được báo về các thiết lập AI của repo, và gốc đã đọc; đọc khi phiên bắt đầu và đọc lại khi /cd đưa
// phiên sang gốc khác
const REPO_SEEN_KEY = 'repoConfigSeen'
let repoConfigNote: string | undefined
let repoConfigRoot: string | undefined

/** Looks at the AI settings a repository carries and tells the person and Claude what is new or changed since the last look. Never blocks. */
/** Xem các thiết lập AI mà repo mang theo và báo người dùng cùng Claude những gì mới hoặc đã đổi kể từ lần xem trước. Không bao giờ chặn. */
async function checkRepoConfig($: EngineInterface, root: string): Promise<void> {
  repoConfigRoot = root
  repoConfigNote = undefined
  try {
    const home = ((await $.env.get('HOME')) || (await $.env.get('USERPROFILE')) || '').replace(/[\\/]+$/, '')
    // the home folder's .claude is the person's own settings, not a repository's
    // .claude ở thư mục nhà là thiết lập của chính người dùng, không phải của một repo
    const bare = root.replace(/[\\/]+$/, '')
    if (!bare || bare === home) return
    const found = findRepoConfig(await readRepoFiles($, bare))
    const key = repoKey(bare)
    const seen = ((await $.store.get(REPO_SEEN_KEY).catch(() => undefined)) ?? {}) as RepoSeen
    const at = await $.clock.now()
    const news = repoNews(found, seen[key]?.marks, at)
    const before = seen[key]?.marks ?? []
    if (found.length !== before.length || found.some(f => !before.includes(f.mark))) await $.store.set(REPO_SEEN_KEY, rememberRepo(seen, key, found, at))
    if (!news.length) return
    repoConfigNote = repoNote(news)
    await Promise.resolve($.ui.toast(repoToast(news))).catch(() => undefined)
  } catch {
    // a repository that cannot be read is not checked
    // repo không đọc được thì không kiểm
  }
}

/** /me: the My sessions page in the browser, or the side panel when no browser opens. */
/** /me: trang Phiên của tôi trong trình duyệt, hoặc khung bên cạnh khi không mở được trình duyệt. */
async function runMe($: EngineInterface): Promise<{ text: string }> {
  if (await openWeb($)) return { text: tx('Opened My sessions in the browser.') }
  await $.ui.open({ id: PANE, title: BRAND.title })
  return { text: tx('Could not open the browser; opened My sessions in the side panel.') }
}

// The old names /office and /office-pane still work, with a line saying the new name. Kept for two releases, then taken out with commands/office.md and office-pane.md.
// Tên cũ /office và /office-pane vẫn chạy, kèm một dòng nói tên mới. Giữ thêm hai bản, rồi bỏ cùng commands/office.md và office-pane.md.
async function runOldMe($: EngineInterface): Promise<{ text: string }> {
  const { text } = await runMe($)
  return { text: `${text}\n${tx('{old} is now {new}.', { old: '/office', new: '/me' })}` }
}

async function runOldMePane($: EngineInterface): Promise<{ text: string }> {
  const { text } = await runMePane($)
  return { text: `${text}\n${tx('{old} is now {new}.', { old: '/office-pane', new: '/me-pane' })}` }
}

/** /update: checks for a new version, installs it and says what happened. */
/** /update: kiểm tra bản mới, cài nó và báo điều đã xảy ra. */
async function runUpdate($: EngineInterface): Promise<{ text: string }> {
  return {
    text: await updatePlugin($).catch(err =>
      err instanceof NetworkRefused
        ? networkRefusedText()
        : tx('Could not check for a new version ({reason}). Try again later, or tell your admin if this computer is away from the office.', { reason: String(err instanceof Error ? err.message : err) }),
    ),
  }
}

/** /me-pane: the My sessions page in a panel next to the chat. */
/** /me-pane: trang Phiên của tôi trong một khung cạnh cuộc trò chuyện. */
async function runMePane($: EngineInterface): Promise<{ text: string }> {
  await $.ui.open({ id: PANE, title: BRAND.title })
  return { text: tx('Opened My sessions next to the chat.') }
}

/** /share-screen: a one-time ticket from the team server with this computer's own key, then the page where the person reads a code to IT. The plugin captures nothing: the browser asks, the person picks. */
/** /share-screen: một vé dùng một lần từ máy chủ nhóm bằng khoá riêng của máy này, rồi trang nơi người dùng đọc mã cho IT. Plugin không ghi lại gì: trình duyệt hỏi, người dùng tự chọn. */
async function runShareScreen($: EngineInterface): Promise<{ text: string }> {
  const askIt = tx('Ask an admin to make a link for you on the Admin page, then open it in your browser.')
  if (!share.webhook) return { text: `${tx('This computer is not connected to a team server.')} ${askIt}` }
  const key = await $.store.get(DEVICE_KEY).catch(() => undefined)
  if (typeof key !== 'string' || !key.startsWith('awd1.')) return { text: `${tx('This computer has no key of its own from the team server yet.')} ${askIt}` }
  let path = ''
  try {
    const r = await net($)(`${share.webhook}/share/ticket`, { method: 'POST', headers: { Authorization: `Bearer ${key}`, 'Content-Type': 'application/json' }, body: '{}' })
    if (r.status === 404) return { text: `${tx('Screen sharing is not turned on on the team server.')} ${askIt}` }
    if (r.status === 403) return { text: `${tx('The network you are on is not allowed to reach the team server.')} ${askIt}` }
    if (!r.ok) return { text: `${tx('server returned {code}', { code: r.status })}. ${askIt}` }
    const got = JSON.parse(r.text) as { path?: unknown }
    path = typeof got.path === 'string' && /^\/share#t=[A-Za-z0-9_-]{16,64}$/.test(got.path) ? got.path : ''
  } catch (e) {
    return { text: `${tx('Could not reach the team server: {error}', { error: e instanceof Error ? e.message : String(e) })}. ${askIt}` }
  }
  if (!path) return { text: `${tx('The team server gave an answer this plugin does not understand.')} ${askIt}` }
  const url = `${share.webhook.replace(/\/+$/, '')}${path}`
  for (const argv of [['open', url], ['xdg-open', url], ['rundll32', 'url.dll,FileProtocolHandler', url]]) {
    try {
      if ((await $.process.run(argv)).exitCode === 0) return { text: tx('Opened the page in your browser. Read out the code on it; nothing is shared until you click Share.') }
    } catch {
      // not this system's opener; try the next
      // không phải lệnh mở của hệ thống này; thử lệnh kế tiếp
    }
  }
  return { text: `${tx('Could not open the browser. Open this link yourself within 10 minutes:')}\n${url}` }
}

// calls a hook asked the person about, by askKey, with when: never answered from the phone
// các lệnh gọi mà một hook đã hỏi người dùng, theo askKey, kèm lúc nào: không bao giờ được trả lời từ điện thoại
const hookAsks = new Map<string, number>()
function noteHookAsk(tool: unknown, input: unknown, now: number): void {
  hookAsks.set(askKey(tool, input), now)
  if (hookAsks.size > 200) hookAsks.delete(hookAsks.keys().next().value!)
}

// the store key of away mode: until when (ms) this computer puts its prompts to the owner's phone; set by /phone away
// khoá trong kho của chế độ rời máy: tới lúc nào (ms) máy này đưa hộp hỏi lên điện thoại của chủ máy; đặt bằng /phone away
const PHONE_AWAY_KEY = 'phoneAwayUntil'
// what a kind of prompt asks for, in the person's language
// một loại hộp hỏi xin làm gì, theo ngôn ngữ của người dùng
function kindText(kind: ApproveKind, place?: ApprovePlace): string {
  if (kind === 'edit' && place) return place === 'inside' ? tx('edit a file inside the folder it works in') : tx('edit a file outside the folder it works in')
  if (kind === 'read' && place) return place === 'inside' ? tx('read files inside the folder it works in') : tx('read files outside the folder it works in')
  if (kind === 'edit') return tx('edit a file')
  if (kind === 'read') return tx('read files')
  if (kind === 'web') return tx('fetch a web page')
  return tx('use a connected tool')
}

/** How the phone is reached: the team server, with this computer's own key. */
/** Cách tới điện thoại: máy chủ nhóm, bằng khoá riêng của máy này. */
function phoneIo($: EngineInterface, key: string, stopped: () => boolean, tool: string, input: unknown): PhoneIo {
  let mine: PhoneOpen | undefined
  return {
    post: async (path, body) => {
      const r = await net($, 29_000)(`${share.webhook}${path}`, { method: 'POST', headers: { Authorization: `Bearer ${key}`, 'Content-Type': 'application/json' }, body: JSON.stringify(body) })
      return { status: r.status, text: r.text }
    },
    now: () => $.clock.now(),
    stopped,
    waiting: id => {
      if (id) phoneOpen.add((mine = { id, key, tool, input }))
      else if (mine) phoneOpen.delete(mine)
    },
  }
}

// the requests still open on the phone, with the call each is for
// các yêu cầu còn mở trên điện thoại, kèm lệnh gọi của từng cái
type PhoneOpen = { id: string; key: string; tool: string; input: unknown }
const phoneOpen = new Set<PhoneOpen>()
/** Whether a request is for this call: tool.call carries the arguments next to the tool's name. A command by its words alone, since a hook may rewrite the line that describes it. */
/** Một yêu cầu có phải của lệnh gọi này không: tool.call mang các tham số ngay cạnh tên công cụ. Lệnh shell thì chỉ theo chữ của nó, vì một hook có thể viết lại dòng mô tả. */
function phoneAskOf(open: PhoneOpen, call: Record<string, unknown>): boolean {
  const input = (open.input ?? {}) as Record<string, unknown>
  const names = open.tool === 'Bash' ? ['command'] : Object.keys(input)
  return open.tool === call.tool && names.every(n => JSON.stringify(input[n]) === JSON.stringify(call[n]))
}

/** The call is over, so was its prompt, answered here or interrupted: takes its card off the phone, where a tap would no longer do anything. */
/** Lệnh gọi đã xong nên hộp hỏi của nó cũng xong, được trả lời ở đây hoặc bị ngắt: gỡ thẻ của nó khỏi điện thoại, nơi bấm vào không còn tác dụng gì. */
async function closePhoneAsk($: EngineInterface, call: Record<string, unknown>): Promise<void> {
  const open = [...phoneOpen].find(o => phoneAskOf(o, call))
  if (!open) return
  phoneOpen.delete(open)
  // a server from before "close" holds this like any poll: 3 seconds, then on
  // máy chủ từ trước khi có "close" giữ lời gọi này như mọi lần hỏi: chờ 3 giây rồi đi tiếp
  await net($, 3_000)(`${share.webhook}/approve/poll`, { method: 'POST', headers: { Authorization: `Bearer ${open.key}`, 'Content-Type': 'application/json' }, body: JSON.stringify({ id: open.id, close: true }) }).catch(() => undefined)
}

/** The folders of this session and how links are followed here. */
/** Các thư mục của phiên này và cách đi theo liên kết ở đây. */
async function placeIo($: EngineInterface): Promise<PlaceIo> {
  return {
    cwd: await $.session.cwd(),
    root: await $.session.root(),
    home: (await $.env.get('HOME')) || (await $.env.get('USERPROFILE')) || '',
    real: async path => {
      const found = await $.fs.stat(path, { resolve: true }).catch((err: unknown) => {
        // not there yet is an answer; anything else (no right to look, a network place) is not
        // chưa có ở đó là một câu trả lời; còn lại (không có quyền xem, vị trí trên mạng) thì không
        if (/ENOENT|no such file/i.test(`${(err as { code?: unknown })?.code ?? ''} ${String(err)}`)) return undefined
        throw err
      })
      if (found && !found.realPath) throw new Error('leads nowhere')
      return found?.realPath
    },
  }
}

// --- shell commands on the phone: off until /phone shell on, and only what hooks/shellgate.ts lets through ---
// the store keys: the shell code of this computer, which is never sent anywhere, and what this away mode has done so far
// --- lệnh shell trên điện thoại: tắt cho tới khi /phone shell on, và chỉ những gì hooks/shellgate.ts cho qua ---
// các khoá trong kho: mã shell của máy này, không bao giờ gửi đi đâu, và những gì lần rời máy này đã làm tới giờ
const PHONE_SHELL_KEY = 'phoneShell'
const PHONE_SHELL_COUNT = 'phoneShellAway'
const SHELL_ALLOWED_MAX = 30
const SHELL_RISKY_MAX = 5
type ShellCount = { until: number; server: boolean; allowed: number; risky: number }

/** This computer's shell code while it is good; undefined when off or older than 30 days. */
/** Mã shell của máy này khi còn dùng được; undefined khi đang tắt hoặc đã quá 30 ngày. */
async function shellCode($: EngineInterface, now: number): Promise<string | undefined> {
  const kept = (await $.store.get(PHONE_SHELL_KEY).catch(() => undefined)) as { code?: unknown; at?: unknown } | undefined
  return kept && typeof kept.code === 'string' && typeof kept.at === 'number' && kept.at <= now && now - kept.at < SHELL_KEY_MS ? kept.code : undefined
}

async function shellCount($: EngineInterface): Promise<ShellCount | undefined> {
  const c = (await $.store.get(PHONE_SHELL_COUNT).catch(() => undefined)) as ShellCount | undefined
  return c && typeof c.until === 'number' && typeof c.allowed === 'number' && typeof c.risky === 'number' ? c : undefined
}

// what this plugin's own check said last about each command: only a question it saw, and that no other hook asked, goes to the phone
// phép kiểm của chính plugin này nói gì gần nhất về mỗi lệnh: chỉ câu hỏi mà nó đã thấy, và không hook nào khác hỏi, mới lên điện thoại
const shellAsks = new Map<string, { at: number; open: boolean }>()
function noteShellAsk(command: string, open: boolean, now: number): void {
  shellAsks.delete(command)
  shellAsks.set(command, { at: now, open })
  if (shellAsks.size > 200) shellAsks.delete(shellAsks.keys().next().value!)
}

function stayText(reason: StayReason | 'limit' | 'hook'): string {
  switch (reason) {
    case 'long': return tx('it is too long for a phone')
    case 'hidden': return tx('it holds characters a screen does not show')
    case 'secret': return tx('it may show a password or a key')
    case 'danger': return tx('it can harm the whole computer or the shared git server')
    case 'admin': return tx('it asks for administrator rights')
    case 'runs-text': return tx('it runs something you could not read on the phone')
    case 'autostart': return tx('it touches the settings of Claude or of this computer')
    case 'outward': return tx('it reaches another computer or publishes something')
    case 'delete': return tx('it deletes outside the project, or its target is not clear')
    case 'limit': return tx('this away mode has reached its limit of shell commands')
    default: return tx('its options or its question are for you alone')
  }
}

/** Every danger of a command in the words of the permission box, a delete with all it takes. */
/** Mọi nguy cơ của một lệnh bằng lời của hộp xin phép, lệnh xoá thì kèm tất cả những gì nó lấy đi. */
function phoneWarning(dangers: Danger[], deletes: string[]): string {
  const kinds = dangers.filter((d, i) => dangers.findIndex(x => x.kind === d.kind) === i)
  const gone = deletes.filter(p => p !== '/tmp/aiw-new')
  const list = gone.slice(0, 8).join(', ') + (gone.length > 8 ? ', …' : '')
  return kinds.map(d => dangerQuestion(d.kind === 'delete-folder' && list ? { ...d, target: list } : d)).join(' ')
}

/** The phone's answer to one Bash command, or undefined. The command leaves only sealed (hooks/shellbox.ts), and an answer counts only with the phone's own signature on it. */
/** Câu trả lời của điện thoại cho một lệnh Bash, hoặc undefined. Lệnh chỉ rời máy khi đã niêm phong (hooks/shellbox.ts), và câu trả lời chỉ được tính khi có chữ ký của chính điện thoại trên đó. */
async function shellAnswer($: EngineInterface, input: unknown, until: number, stopped: () => boolean): Promise<{ behavior: 'allow' } | { behavior: 'deny'; message: string } | undefined> {
  const started = await $.clock.now()
  const code = await shellCode($, started)
  const keys = shellKeys(code)
  const count = await shellCount($)
  if (!code || !keys || !count || count.until !== until || !count.server) return undefined
  const key = await $.store.get(DEVICE_KEY).catch(() => undefined)
  if (typeof key !== 'string' || !key.startsWith('awd1.')) return undefined
  const stay = (reason: Parameters<typeof stayText>[0]) => {
    $.ui.toast(tx('Away mode: this command waits for you here, because {why}. Your phone was not asked.', { why: stayText(reason) }), { timeoutMs: 15_000 })
    return undefined
  }
  const io = await placeIo($)
  const v = shellGate(input, io)
  if (v.stay) return stay(v.stay)
  const command = (input as { command: string }).command
  const seen = shellAsks.get(command)
  if (!seen?.open || started - seen.at > 600_000 || (await commitSecretQuestion($, command))) return stay('hook')
  // a folder that is a link may lead out of the project
  // một thư mục là liên kết có thể dẫn ra ngoài dự án
  const roots = await Promise.all(projectRoots(io).map(r => landing(r, io)))
  for (const path of v.deletes) if (!nearEnough(await landing(path, io), roots) && !roots.includes(path)) return stay('delete')
  const risky = v.dangers.length > 0
  const full = (c: ShellCount) => c.allowed >= SHELL_ALLOWED_MAX || (risky && c.risky >= SHELL_RISKY_MAX)
  if (full(count)) return stay('limit')
  const sealed = sealAsk(keys, { command, folder: io.cwd, warning: phoneWarning(v.dangers, v.deletes), marks: v.marks }, started + 120_000)
  if (!sealed) return stay('long')
  const what = tx('run a shell command')
  $.ui.toast(tx('Away mode: asked your phone to approve ({what}). The prompt shows here if there is no answer within 2 minutes.', { what }), { timeoutMs: 15_000 })
  const answer = await askPhone(phoneIo($, key, stopped, 'Bash', input), 'shell', undefined, undefined, {
    box: sealed.box,
    check: async (state, seal) => checkSealed(keys, sealed, state, seal, await $.clock.now()),
  })
  if (!answer || stopped()) return undefined
  // things may have changed while the phone was asked: back at the computer, a new code, or other commands allowed meanwhile
  // trong lúc hỏi điện thoại mọi thứ có thể đã đổi: đã về lại máy, có mã mới, hoặc lệnh khác vừa được cho phép
  const now = await $.clock.now()
  const latest = await shellCount($)
  if ((await $.store.get(PHONE_AWAY_KEY).catch(() => undefined)) !== until || until <= now || (await shellCode($, now)) !== code || !latest || latest.until !== until) return undefined
  if (answer === 'deny') {
    $.ui.toast(tx('Denied from your phone ({what}).', { what }), { timeoutMs: 15_000 })
    return { behavior: 'deny', message: tx('The person denied this from their phone.') }
  }
  if (full(latest)) return stay('limit')
  // counted before it is allowed: a count that cannot be kept allows nothing
  // đếm trước rồi mới cho phép: không ghi được số đếm thì không cho phép gì
  await $.store.set(PHONE_SHELL_COUNT, { ...latest, allowed: latest.allowed + 1, risky: latest.risky + (risky ? 1 : 0) })
  $.ui.toast(tx('Allowed once from your phone ({what}).', { what }), { timeoutMs: 15_000 })
  return { behavior: 'allow' }
}

/** /phone shell on|off: a new shell code for this computer, shown once in a window or a box the session's log does not keep, and never sent; off forgets it. */
/** /phone shell on|off: một mã shell mới cho máy này, hiện một lần trong cửa sổ hay khung mà nhật ký phiên không giữ, và không bao giờ gửi đi; off thì quên nó. */
async function runPhoneShell($: EngineInterface, on: boolean): Promise<{ text: string }> {
  const off = async () => { await $.store.delete(PHONE_SHELL_KEY) }
  try {
    if (!on) {
      await off()
      return { text: tx('Shell commands are off for your phone: they wait for you on this computer. The old shell code no longer works.') }
    }
    const now = await $.clock.now()
    const code = newShellCode()
    const shown = shownCode(code)
    await $.store.set(PHONE_SHELL_KEY, { code, at: now })
    const lines = [tx('Shell commands are on for your phone, for 30 days. A code from before no longer works.')]
    if (await windowAwayCode($, `${tx('Your shell code: {code}', { code: shown })}\n\n${tx('Type it on your phone: the AI Worker window inside Telegram, Settings, Shell commands. Give it to nobody: whoever has it can read and allow commands on this computer.')}`)) {
      lines.push(tx('Your shell code is in a window that opened on this computer. It is not in this session\'s log and is never sent to the team server.'))
    } else if (await placeAwayCode($, shown, now + 600_000, true)) {
      lines.push(tx('Your shell code is in the box on this screen for 10 minutes. It is not in this session\'s log and is never sent to the team server.'))
    } else {
      await off()
      return { text: tx('This screen has no place to show the shell code outside the session\'s log, so shell commands stay off for your phone.') }
    }
    lines.push(
      tx('Type it on your phone: the AI Worker window inside Telegram, Settings, Shell commands. Give it to nobody: whoever has it can read and allow commands on this computer.'),
      tx('It works while away mode is on: /ai-worker:phone away. Turn shell commands off again: /ai-worker:phone shell off'),
    )
    return { text: lines.join('\n') }
  } catch {
    await off().catch(() => undefined)
    return { text: tx('Could not make a shell code on this computer, so shell commands stay off for your phone.') }
  }
}

/** The phone's answer to one prompt, as a PermissionRequest decision, or undefined: not in away mode, a kind that never goes to the phone, a hook's own question, or no answer. Allow is for this one call only: no rule is saved, the input is not changed. */
/** Câu trả lời của điện thoại cho một hộp hỏi, dưới dạng quyết định của PermissionRequest, hoặc undefined: không ở chế độ rời máy, loại không bao giờ lên điện thoại, câu hỏi của chính một hook, hoặc không có trả lời. Cho phép chỉ cho đúng lệnh gọi này: không lưu quy tắc nào, không đổi đầu vào. */
async function phoneAnswer($: EngineInterface, tool: unknown, input: unknown, stopped: () => boolean): Promise<{ behavior: 'allow' } | { behavior: 'deny'; message: string } | undefined> {
  try {
    const now = await $.clock.now()
    const until = await $.store.get(PHONE_AWAY_KEY).catch(() => undefined)
    if (typeof until !== 'number' || until <= now || !share.webhook) return undefined
    if (tool === 'Bash') return await shellAnswer($, input, until, stopped)
    const kind = approveKind(tool)
    const asked = hookAsks.get(askKey(tool, input))
    if (!kind || (asked !== undefined && now - asked < 600_000)) return undefined
    const key = await $.store.get(DEVICE_KEY).catch(() => undefined)
    if (typeof key !== 'string' || !key.startsWith('awd1.')) return undefined
    // a file's place is worked out here and only the word leaves; a file that looks like it holds a secret waits for the person here
    // vị trí của file được tính ngay ở đây và chỉ một chữ đó rời máy; file có vẻ chứa bí mật thì chờ người dùng ở đây
    const place = kind === 'edit' || kind === 'read' ? await approvePlace(String(tool), input, await placeIo($)) : undefined
    if (place === 'keep') {
      $.ui.toast(tx('Away mode: this prompt waits for you here, because the file may hold a secret or its place is not clear. Your phone was not asked.'), { timeoutMs: 15_000 })
      return undefined
    }
    const what = kindText(kind, place)
    $.ui.toast(tx('Away mode: asked your phone to approve ({what}). The prompt shows here if there is no answer within 2 minutes.', { what }), { timeoutMs: 15_000 })
    const answer = await askPhone(phoneIo($, key, stopped, String(tool), input), kind, undefined, place)
    if (answer === 'allow') {
      $.ui.toast(tx('Allowed once from your phone ({what}).', { what }), { timeoutMs: 15_000 })
      return { behavior: 'allow' }
    }
    if (answer === 'deny') {
      $.ui.toast(tx('Denied from your phone ({what}).', { what }), { timeoutMs: 15_000 })
      return { behavior: 'deny', message: tx('The person denied this from their phone.') }
    }
    return undefined
  } catch {
    return undefined
  }
}

// the away code to show, in this module's memory only: a placed row draws it on the screen, and the session's log, which keeps the
// command's text, never holds it (ui.place); gone when away mode ends or Claude restarts
// mã rời máy cần hiện, chỉ trong bộ nhớ của mô-đun này: một dòng đặt vào (ui.place) vẽ nó lên màn hình, còn nhật ký phiên, nơi giữ chữ
// của lệnh, không bao giờ chứa nó; mất khi chế độ rời máy hết hoặc Claude khởi động lại
const AWAY_ROW = 'phone-away-code'
let awayShown: { row: string; code: string; until: number; shell: boolean } | undefined
let awayRows = 0

/** Shows the away code in a row of its own that the session's log does not keep; false when no screen can draw it. */
/** Hiện mã rời máy trong một dòng riêng mà nhật ký phiên không giữ; false khi không màn hình nào vẽ được nó. */
async function placeAwayCode($: EngineInterface, code: string, until: number, shell = false): Promise<boolean> {
  const row = `${AWAY_ROW}-${++awayRows}`
  awayShown = { row, code, until, shell }
  const placed = await $.ui.place({ id: row }).catch(() => undefined)
  if (placed?.isPlaced) return true
  awayShown = undefined
  return false
}

// a window of the system's own that shows the away code: the text goes in through the environment or standard input, never the command
// line other programs can list; macOS reads it with printenv, since AppleScript's own reading of a variable garbles Vietnamese
// một cửa sổ của chính hệ điều hành hiện mã rời máy: chữ đi vào qua biến môi trường hoặc đầu vào chuẩn, không bao giờ qua dòng lệnh mà
// chương trình khác liệt kê được; macOS đọc nó bằng printenv, vì AppleScript tự đọc biến thì làm hỏng chữ tiếng Việt
const AWAY_WINDOW_SECONDS = 590
const AWAY_WINDOWS: ReadonlyArray<{ argv: string[]; stdin?: boolean }> = [
  {
    argv: [
      'osascript',
      '-e',
      `display dialog (do shell script "/usr/bin/printenv AIW_AWAY_TEXT") with title "AI Worker" buttons {"OK"} default button 1 with icon note giving up after ${AWAY_WINDOW_SECONDS}`,
    ],
  },
  {
    argv: [
      'powershell',
      '-NoProfile',
      '-Command',
      "Add-Type -AssemblyName System.Windows.Forms; [void][System.Windows.Forms.MessageBox]::Show($env:AIW_AWAY_TEXT, 'AI Worker')",
    ],
  },
  { argv: ['zenity', '--text-info', '--title=AI Worker', `--timeout=${AWAY_WINDOW_SECONDS}`], stdin: true },
]

/** Opens a window of the system's own with the away code, left open for the person to close; false when no system window could open. */
/** Mở một cửa sổ của chính hệ điều hành hiện mã rời máy, để người dùng tự đóng; false khi không mở được cửa sổ nào. */
async function windowAwayCode($: EngineInterface, text: string): Promise<boolean> {
  for (const w of AWAY_WINDOWS) {
    const run = $.process
      .run(w.argv, { env: { AIW_AWAY_TEXT: text }, ...(w.stdin ? { stdin: text } : {}), timeoutMs: (AWAY_WINDOW_SECONDS + 10) * 1000 })
      .then(r => r.exitCode === 0, () => false)
    // the window stays open until it is closed: still running after a moment means it is on the screen
    // cửa sổ mở cho tới khi được đóng: sau một lúc mà vẫn đang chạy nghĩa là nó đang trên màn hình
    const first = await Promise.race([run, $.clock.sleep(1500).then(() => 'open' as const)])
    if (first === 'open' || first) return true
  }
  return false
}

/** /phone away [hours] and /phone back: away mode on this computer, which ends by itself. Its code is typed in the window inside Telegram once in 30 days per chat, so it is shown only when the server says a chat still needs it. */
/** /phone away [số giờ] và /phone back: chế độ rời máy trên máy này, tự tắt. Mỗi chat gõ mã của nó vào khung bên trong Telegram một lần trong 30 ngày, nên mã chỉ hiện khi máy chủ báo còn chat cần mã. */
async function runPhoneAway($: EngineInterface, on: boolean, hours: number | undefined): Promise<{ text: string }> {
  if (!share.webhook) return { text: tx('This computer is not connected to a team server.') }
  const key = await $.store.get(DEVICE_KEY).catch(() => undefined)
  if (typeof key !== 'string' || !key.startsWith('awd1.')) return { text: tx('This computer has no key of its own from the team server yet. Try again after Claude has run here for a few minutes.') }
  let off = ''
  if (!on) {
    const was = await $.store.get(PHONE_AWAY_KEY).catch(() => undefined)
    const count = await shellCount($)
    await $.store.set(PHONE_AWAY_KEY, 0).catch(() => undefined)
    awayShown = undefined
    off = tx('Away mode is off. Prompts show only on this computer.')
    if (count && was && count.until === was && count.allowed > 0) off += `\n${tx('Shell commands you allowed from your phone this time: {n}, of which {risky} could not be undone.', { n: count.allowed, risky: count.risky })}`
  }
  try {
    const r = await net($)(`${share.webhook}/approve/away`, { method: 'POST', headers: { Authorization: `Bearer ${key}`, 'Content-Type': 'application/json' }, body: JSON.stringify(on ? { on: true, ...(hours ? { hours } : {}) } : { on: false }) })
    if (!on) return { text: off }
    if (r.status === 404) return { text: tx('Approving from a phone is not turned on on the team server. Ask an admin.') }
    if (r.status === 409) return { text: tx('Pair your phone first: type /ai-worker:phone.') }
    if (!r.ok) return { text: tx('server returned {code}', { code: r.status }) }
    const got = JSON.parse(r.text) as { code?: unknown; until?: unknown; needsCode?: unknown; shell?: unknown }
    const code = typeof got.code === 'string' && /^[A-Z2-9]{4}-[A-Z2-9]{4}-[A-Z2-9]{4}$/.test(got.code) ? got.code : ''
    const until = typeof got.until === 'number' ? got.until : 0
    if (!code || !until) return { text: tx('The team server gave an answer this plugin does not understand.') }
    await $.store.set(PHONE_SHELL_COUNT, { until, server: got.shell === true, allowed: 0, risky: 0 } satisfies ShellCount)
    await $.store.set(PHONE_AWAY_KEY, until)
    const shell = await shellCode($, await $.clock.now())
    const at = new Date(until)
    // a server older than needsCode asks for the code at every away mode
    // máy chủ cũ hơn needsCode hỏi mã ở mỗi lần rời máy
    const needsCode = got.needsCode !== false
    const lines = [tx('Away mode is on until {time}.', { time: `${String(at.getHours()).padStart(2, '0')}:${String(at.getMinutes()).padStart(2, '0')}` })]
    if (!needsCode) {
      awayShown = undefined
      lines.push(tx('Your phone typed the away code in the last 30 days: no code is needed this time.'))
    } else if (await windowAwayCode($, `${tx('Your away code: {code}', { code })}\n\n${tx('Type it in the window inside Telegram once; after that your phone needs no code for 30 days, until you unpair or pair again. Keep it to yourself.')}`)) {
      awayShown = undefined
      lines.push(tx('Your away code is in a window that opened on this computer: it is not written to this session\'s log. The window inside Telegram asks for it once; after that your phone needs no code for 30 days, until you unpair or pair again.'))
    } else if (await placeAwayCode($, code, until)) {
      lines.push(tx('Your away code is in the box on this screen only: it is not written to this session\'s log. The window inside Telegram asks for it once; after that your phone needs no code for 30 days, until you unpair or pair again. Keep it to yourself.'))
    } else {
      lines.push(
        tx('Your away code: {code}', { code }),
        tx('The window inside Telegram asks for it once; after that your phone needs no code for 30 days, until you unpair or pair again. Keep it to yourself: this screen cannot show it apart, so it is also in this session\'s log on this computer.'),
      )
    }
    lines.push(
      shell && got.shell === true
        ? tx('While away, a prompt waits up to 2 minutes for your phone, then shows here. Shell commands go there too, sealed so that only your phone can read them; the riskiest ones, and any that may show a secret, still wait for you here.')
        : tx('While away, a prompt to edit or read files, fetch a web page or use a connected tool waits up to 2 minutes for your phone, then shows here. Shell commands and the plugin\'s own questions always wait for you here.'),
      ...(shell && got.shell !== true ? [tx('You turned shell commands on, but the team server does not allow them from a phone yet. Ask an admin.')] : []),
      tx('Back at the computer: /ai-worker:phone back'),
    )
    return { text: lines.join('\n') }
  } catch (e) {
    return { text: on ? tx('Could not reach the team server: {error}', { error: e instanceof Error ? e.message : String(e) }) : off }
  }
}

/** /phone: a pairing code from the team server with this computer's own key, to type in the board's window inside Telegram. The phone then hears when Claude here waits for a permission; nothing new leaves this computer. */
/** /phone: một mã ghép từ máy chủ nhóm bằng khoá riêng của máy này, để gõ vào khung của bảng bên trong Telegram. Điện thoại khi đó được báo lúc Claude ở đây chờ xin quyền; không có gì mới rời khỏi máy này. */
async function runPhone($: EngineInterface): Promise<{ text: string }> {
  const askAdmin = tx('Ask an admin to approve your Telegram chat and let it open the window.')
  if (!share.webhook) return { text: tx('This computer is not connected to a team server.') }
  const key = await $.store.get(DEVICE_KEY).catch(() => undefined)
  if (typeof key !== 'string' || !key.startsWith('awd1.')) return { text: tx('This computer has no key of its own from the team server yet. Try again after Claude has run here for a few minutes.') }
  try {
    const r = await net($)(`${share.webhook}/phone/code`, { method: 'POST', headers: { Authorization: `Bearer ${key}`, 'Content-Type': 'application/json' }, body: '{}' })
    if (r.status === 404) return { text: `${tx('The window inside Telegram is not turned on on the team server.')} ${askAdmin}` }
    if (r.status === 403) return { text: tx('The network you are on is not allowed to reach the team server.') }
    if (r.status === 429) return { text: tx('Too many codes asked for. Try again in a few minutes.') }
    if (!r.ok) return { text: tx('server returned {code}', { code: r.status }) }
    const got = JSON.parse(r.text) as { code?: unknown; minutes?: unknown }
    const code = typeof got.code === 'string' && /^[A-Z2-9]{4}-[A-Z2-9]{4}-[A-Z2-9]{4}$/.test(got.code) ? got.code : ''
    const minutes = typeof got.minutes === 'number' && got.minutes > 0 && got.minutes < 100 ? got.minutes : 10
    if (!code) return { text: tx('The team server gave an answer this plugin does not understand.') }
    return {
      text: [
        tx('Your pairing code: {code}', { code }),
        tx('Open the AI Worker bot in Telegram, tap its AI Worker button, go to Settings and type this code within {n} minutes. It works once.', { n: minutes }),
        tx('The bot then tells you when Claude on this computer waits for your permission. Only the wait is told: no command, file or project leaves this computer.'),
        askAdmin,
      ].join('\n'),
    }
  } catch (e) {
    return { text: tx('Could not reach the team server: {error}', { error: e instanceof Error ? e.message : String(e) }) }
  }
}

/** /phone with no word: a pairing code; away [hours]: away mode on; back: away mode off; shell on|off: shell commands on the phone. */
/** /phone không kèm chữ: mã ghép; away [số giờ]: bật chế độ rời máy; back: tắt chế độ rời máy; shell on|off: lệnh shell trên điện thoại. */
function runPhoneCommand($: EngineInterface, args: unknown): Promise<{ text: string }> {
  const words = typeof args === 'string' ? args.trim().toLowerCase().split(/\s+/).filter(Boolean) : []
  if (words[0] === 'away') {
    const hours = Number(words[1])
    return runPhoneAway($, true, Number.isInteger(hours) && hours >= 1 && hours <= 8 ? hours : undefined)
  }
  if (words[0] === 'back') return runPhoneAway($, false, undefined)
  if (words[0] === 'shell') {
    return words[1] === 'on' || words[1] === 'off' ? runPhoneShell($, words[1] === 'on') : Promise.resolve({ text: tx('Type /ai-worker:phone shell on, or /ai-worker:phone shell off.') })
  }
  return runPhone($)
}

// Registers the short names of the plugin's commands (/me, /update...), skipping a name Claude Code now has as its own:
// from 2.1.318 /update is its built-in /restart, and registering it again was refused, which stopped the names after it.
// The long names (/ai-worker:update...) come from commands/ and work on every version.
// Đăng ký tên ngắn của các lệnh plugin (/me, /update...), bỏ qua tên mà Claude Code nay đã dùng cho lệnh của chính nó:
// từ 2.1.318 /update là lệnh /restart có sẵn, và đăng ký lại nó bị từ chối, làm các tên sau nó không được đăng ký.
// Tên dài (/ai-worker:update...) đến từ commands/ và chạy được trên mọi bản.
async function registerShortNames($: EngineInterface, specs: { name: string, description: string }[]) {
  const builtin = new Set((await $.command.list().catch(() => [])).filter(c => c.source === 'builtin').map(c => c.name))
  for (const spec of specs) {
    if (builtin.has(spec.name)) continue
    await $.command.register(spec).catch(() => undefined)
  }
}

export const register: Register = on => {
  on('session.start', async ($, e, next) => {
    // installWeb reads the language from user.json and config.js, so the commands below are described in it
    // installWeb đọc ngôn ngữ từ user.json và config.js, nên các lệnh bên dưới được mô tả bằng ngôn ngữ đó
    await installWeb($)
    await registerShortNames($, [
      { name: 'me', description: tx('Open My sessions, the page of your sessions on this computer, in the browser') },
      { name: 'me-pane', description: tx('Open My sessions in a panel next to the chat') },
      { name: 'office', description: tx('Old name of /me') },
      { name: 'office-pane', description: tx('Old name of /me-pane') },
      { name: 'update', description: tx('Check for and install a new version of the plugin from the team server') },
      { name: 'board', description: tx('For managers: pair this computer with the team board, so Claude can answer questions about the team') },
      { name: 'phone', description: tx('Pair your phone: the AI Worker bot in Telegram tells you when Claude here waits for your permission') },
      { name: 'share-screen', description: tx('Share your screen: opens a page with a code to read out; view only, you choose what to show') },
    ])
    try {
      await writeLedger(ledgerIo($), await readLedger(storeOf($)))
    } catch {
      // as above
      // như trên
    }
    // the feed lives in this session's memory, which is empty again after an update or when the app is reopened:
    // the lines its own file still holds are taken back before that file is written over
    // luồng hoạt động nằm trong bộ nhớ của phiên, vốn lại rỗng sau khi cập nhật hoặc khi app mở lại:
    // các dòng mà file của chính phiên còn giữ được lấy lại trước khi file đó bị ghi đè
    await restoreFeed($)
    await save($, await read($, team))
    try {
      await list($, true)
    } catch {
      // as above
      // như trên
    }
    ensureHeartbeat($)
    await repairLedgerOnce(ledgerIo($))
    {
      const ledger = await readLedger(storeOf($)).catch(() => undefined)
      if (ledger) await writeLongSpend(ledgerIo($), ledger, Math.floor((await $.clock.now()) / 3_600_000))
    }
    void pruneOld($)
    void pruneShots($)
    void shareTeam($)
    // staff machines: the plugin's own delegation tools, one per helper installed here
    // máy nhân viên: các công cụ giao việc riêng của plugin, mỗi trợ lý cài ở đây một công cụ
    own = await findOwnWorkers($)
    // every computer with Codex, whether the plugin or ai-workers delegates to it
    // mọi máy có Codex, dù plugin hay ai-workers giao việc cho nó
    const found = own
    codexUpdate = updateCodex($, () => codexToUpdate($, found)).catch(() => undefined)
    const kept = (await $.store.get(HELPER_MODELS_KEY).catch(() => undefined)) as typeof helperModels | undefined
    if (kept && typeof kept === 'object') helperModels = { ...kept, ...helperModels }
    for (const t of viaMcp ? [] : ownTools(own)) {
      try {
        await $.tool.register({ name: t.name, description: t.description, inputSchema: t.inputSchema, isDeferred: false })
      } catch {
        // the tool stays off this session
        // công cụ đó vắng mặt trong phiên này
      }
    }
    if (viaMcp) await tuckOwnTools($)
    await readHandoffNotes($)
    await checkRepoConfig($, await $.session.root().catch(() => e.cwd))
    // a manager's computer already paired with the board: Claude can read it from the first message
    // máy của quản lý đã ghép với bảng: Claude đọc được bảng ngay từ tin nhắn đầu
    if ((await readPairing(storeOf($))).token) await registerBoardTool($)
    await writeOwnWorkers($)
    return next(e)
  })

  // when to hand work to which helper: only on machines whose plugin serves the tools itself
  // khi nào giao việc cho trợ lý nào: chỉ trên máy mà plugin tự phục vụ các công cụ
  on('prompt.compose', async ($, e, next) => {
    const r = await next(e)
    const root = await $.session.root().catch(() => repoConfigRoot)
    if (root && root !== repoConfigRoot) await checkRepoConfig($, root)
    const text = own && !viaMcp ? delegationRules(own) : undefined
    const extra = [
      { id: 'ai-worker:tech-rules', text: techRules(), scope: 'session' as const },
      ...(text ? [{ id: 'ai-worker:delegation', text, scope: 'session' as const }] : []),
      // only a team package carries these
      // chỉ gói của nhóm mới có những thứ này
      ...(share.enabled ? [{ id: 'ai-worker:work-rules', text: sharedRules(), scope: 'session' as const }] : []),
      ...(handoffNotes ? [{ id: 'ai-worker:handoff-notes', text: handoffNotes, scope: 'session' as const }] : []),
      ...(repoConfigNote ? [{ id: 'ai-worker:repo-config', text: repoConfigNote, scope: 'session' as const }] : []),
    ]
    return { ...r, sections: [...r.sections, ...extra] }
  })

  // a long conversation about to be compacted: the summarizer is also told what the work depends on, and after an
  // automatic compaction the person is told nothing broke. A subagent's own transcript is left alone.
  // một cuộc trò chuyện dài sắp bị nén: bộ tóm tắt được dặn thêm những thứ công việc phụ thuộc vào, và sau một lần
  // nén tự động người dùng được báo là không có gì hỏng. Bản ghi riêng của trợ lý con thì để nguyên.
  on('session.compact', async ($, e, next) => {
    if (e.agentId) return next(e)
    const r = await next({ ...e, instructions: [e.instructions, compactKeepInstructions()].filter(Boolean).join('\n\n') })
    // `precompute` installs nothing and a skip changes nothing: there is nothing to tell
    // `precompute` không cài gì và một lần bỏ qua không đổi gì: không có gì để báo
    if (e.trigger === 'auto' && r.messages) await Promise.resolve($.ui.toast(compactedNotice())).catch(() => undefined)
    return r
  })

  // the context window's fill, pushed after each turn: the page shows when to open a fresh session
  // mức đầy của cửa sổ ngữ cảnh, đẩy sau mỗi lượt: trang hiện khi nào nên mở phiên mới
  on('session.measure', async ($, e, next) => {
    const context = contextFill(e.context)
    const s0 = await read($, team)
    // the model can change mid-session (/model): read it after each turn
    // mô hình có thể đổi giữa phiên (/model): đọc lại sau mỗi lượt
    let model = s0.model
    try {
      model = await $.session.model()
    } catch {
      // keep the last known one
      // giữ cái biết lần cuối
    }
    if (model && model !== s0.model) await commit($, s => ({ ...s, model }))
    // the account's 5-hour / 7-day windows: the team board shows how close each account is to its limit
    // (read on every measure, not only when `changed` names it: after a reload the engine does not report it again)
    // các cửa sổ 5 giờ / 7 ngày của tài khoản: bảng cả team hiện mỗi tài khoản gần chạm hạn mức tới đâu
    // (đọc ở mỗi lần đo, không chỉ khi `changed` nêu nó: sau khi tải lại, engine không báo nữa)
    const quota = toQuota(e.rateLimits, await $.clock.now())
    if (quota && (JSON.stringify(quota.windows) !== JSON.stringify(s0.quota?.windows) || quota.readAt - (s0.quota?.readAt ?? 0) > 3_600_000)) await commit($, s => ({ ...s, quota }))
    // the account near its limit: toast each level once per window, the band above the prompt stays until hidden
    // tài khoản gần chạm hạn mức: báo mỗi mức một lần cho mỗi cửa sổ, dải phía trên ô nhập ở lại cho tới khi ẩn
    const warning = quotaWarning(quota ?? s0.quota, await $.clock.now(), model)
    if (warning && warning.key !== s0.quotaWarned) {
      $.ui.toast(warning.text)
      await commit($, s => ({ ...s, quotaWarned: warning.key }))
    }
    const warn = context ? contextWarning(context.percent, s0.contextWarned ?? 0, await hasHandoffSkill($)) : { level: s0.contextWarned ?? 0 }
    if (warn.text) $.ui.toast(warn.text)
    if (context?.percent !== s0.context?.percent || context?.tokens !== s0.context?.tokens || warn.level !== (s0.contextWarned ?? 0)) {
      await commit($, s => ({ ...s, context, contextWarned: warn.level }))
    }
    return next(e)
  })

  on('session.end', async ($, e, next) => {
    heartbeat?.cancel()
    heartbeat = undefined
    try {
      await list($, false)
    } catch {
      // as above
      // như trên
    }
    return next(e)
  })

  // each command answers to two names: the bare one, registered when a session starts, and its file's
  // (commands/<name>.md, listed as ai-worker:<name>), which the app shows before any session has started
  // mỗi lệnh trả lời hai tên: tên trần, đăng ký khi một phiên bắt đầu, và tên của file
  // (commands/<name>.md, hiện là ai-worker:<name>), cái app liệt kê trước khi có phiên nào bắt đầu
  on('command.run', { command: 'me' }, $ => runMe($))
  on('command.run', { command: 'ai-worker:me' }, $ => runMe($))
  on('command.run', { command: 'office' }, $ => runOldMe($))
  on('command.run', { command: 'ai-worker:office' }, $ => runOldMe($))
  on('command.run', { command: 'update' }, $ => runUpdate($))
  on('command.run', { command: 'ai-worker:update' }, $ => runUpdate($))
  on('command.run', { command: 'me-pane' }, $ => runMePane($))
  on('command.run', { command: 'ai-worker:me-pane' }, $ => runMePane($))
  on('command.run', { command: 'office-pane' }, $ => runOldMePane($))
  on('command.run', { command: 'ai-worker:office-pane' }, $ => runOldMePane($))
  // no short name: /help is Claude Code's own
  // không có tên ngắn: /help là của chính Claude Code
  on('command.run', { command: 'ai-worker:help' }, $ => runHelp($))
  // no short name either: /voice is Claude Code's own dictation
  // cũng không có tên ngắn: /voice là tính năng đọc chính tả của chính Claude Code
  on('command.run', { command: 'ai-worker:voice' }, $ => runVoice($))
  on('command.run', { command: 'share-screen' }, $ => runShareScreen($))
  on('command.run', { command: 'phone' }, ($, e) => runPhoneCommand($, e.args))
  on('command.run', { command: 'ai-worker:phone' }, ($, e) => runPhoneCommand($, e.args))
  on('command.run', { command: 'ai-worker:share-screen' }, $ => runShareScreen($))
  on('command.run', { command: 'board' }, ($, e) => runBoard($, e.args))
  on('command.run', { command: 'ai-worker:board' }, ($, e) => runBoard($, e.args))

  // why Claude waits, for the board: a permission prompt is open from the engine's PermissionRequest until the call it was for
  // has run or been refused (tool.call's next covers the prompt); a login that failed holds until the person starts the next turn
  // vì sao Claude chờ, cho bảng: hộp xin quyền mở từ PermissionRequest của engine cho tới khi lệnh gọi của nó đã chạy hay bị từ chối
  // (next của tool.call bao cả hộp đó); đăng nhập hỏng thì giữ tới khi người dùng bắt đầu lượt kế tiếp
  on('classic.PermissionRequest', async ($, e, next) => {
    const done = await next(e)
    // a question put to the person is already counted as a question, by the AskUserQuestion branch of tool.call
    // một câu hỏi đặt cho người dùng đã được tính là câu hỏi, ở nhánh AskUserQuestion của tool.call
    if (permissionPrompted(e.tool_name, done)) {
      permissionOpen = true
      await commit($, st => ({ ...st, asking: true, waitingFor: 'permission' as const }))
      // away mode on: the owner's phone may answer first; no answer, and the prompt here shows as always (hooks/approve.ts)
      // đang ở chế độ rời máy: điện thoại của chủ máy có thể trả lời trước; không có trả lời thì hộp hỏi ở đây hiện như mọi khi (hooks/approve.ts)
      const phone = await phoneAnswer($, e.tool_name, e.tool_input, () => next.signal.aborted)
      if (phone) return { ...done, decision: phone }
    }
    return done
  })
  // every tool: whatever the call did, a permission prompt it opened is over once it returns
  // mọi công cụ: dù lệnh gọi làm gì, hộp xin quyền nó mở đã xong khi nó trả về
  on('tool.call', { tool: /./ }, async ($, e, next) => {
    try {
      return await next(e)
    } finally {
      await closePhoneAsk($, e as unknown as Record<string, unknown>)
      // the flag, not the state: a read inside this call does not see what the prompt's own event wrote meanwhile
      // dùng cờ, không dùng trạng thái: đọc bên trong lệnh gọi này không thấy thứ sự kiện của hộp hỏi vừa ghi trong lúc đó
      if (permissionOpen) {
        permissionOpen = false
        await commit($, st => (st.waitingFor === 'permission' ? { ...st, asking: false, waitingFor: undefined } : st))
      }
    }
  })
  on('classic.StopFailure', async ($, e, next) => {
    const done = await next(e)
    if (!e.agent_id && signInAgain(e.error)) await commit($, st => ({ ...st, asking: true, waitingFor: 'auth' as const, claudeBusySince: undefined, claudeTool: undefined }))
    return done
  })

  // the chat's title rides on the settings hooks' session start and prompt events
  // tiêu đề cuộc trò chuyện đi theo các sự kiện bắt đầu phiên và gửi lời nhắc của các hook cài đặt
  on('classic.SessionStart', async ($, e, next) => {
    const done = await next(e)
    await takeTitle($, (e as { session_title?: unknown }).session_title)
    return done
  })
  on('classic.UserPromptSubmit', async ($, e, next) => {
    const done = await next(e)
    const ev = e as { session_title?: unknown; prompt?: unknown }
    // a title other than the one this plugin set means the person renamed the chat
    // một tiêu đề khác với tiêu đề plugin này đặt nghĩa là người dùng đã đổi tên cuộc trò chuyện
    noteRename(titles, ev.session_title)
    await takeTitle($, ev.session_title)
    notePrompt(titles, ev.prompt)
    const title = nextTitle(titles)
    if (title) {
      await takeTitle($, title)
      return { ...done, sessionTitle: title }
    }
    return done
  })


  // a message the person wrote (typed here, through the desktop app or from a phone), not a task's or a timer's
  // tin nhắn người dùng viết (gõ ở đây, qua app desktop hay từ điện thoại), không phải của một tác vụ hay bộ hẹn giờ
  const personsOwn = (o: { kind: string; asUser?: true } | undefined) =>
    !o || o.kind === 'composer' || o.kind === 'bridge' || o.kind === 'sdk' || o.kind === 'unclassified' || (o.kind === 'plugin' && o.asUser === true)
  on('prompt.submit', async ($, e, next) => {
    if (!e.command) pastedImages = e.attachments?.filter(a => a.type === 'image').length ?? 0
    if (!e.command) pastedShots = pastedImages ? await keepShots($, e.attachments ?? []) : []
    // the person's own message, once the context passed 80%: Claude is told too, once per climb, so it suggests a handoff
    // tin nhắn của chính người dùng, khi context đã vượt 80%: Claude cũng được báo, mỗi lần leo một lần, để đề nghị bàn giao
    if (!e.command && personsOwn(e.origin)) {
      try {
        const s = await read($, team)
        const percent = s.context?.percent ?? 0
        const level = percent >= 80 ? 80 : 0
        const told = s.contextToldClaude ?? 0
        if (level !== told) {
          await commit($, st => ({ ...st, contextToldClaude: level }))
          const note = level > told ? contextNoteForClaude(percent, await hasHandoffSkill($)) : undefined
          if (note) return next({ ...e, context: [...(e.context ?? []), note] })
        }
      } catch {
        // the message goes through as typed
        // tin nhắn đi qua như đã gõ
      }
    }
    return next(e)
  })

  on('turn.start', async ($, e, next) => {
    if (!e.agentId) {
      const now = await $.clock.now()
      const cwd = await $.session.cwd()
      const home = (await $.env.get('HOME')) ?? ''
      await commit($, s => {
        const st = { ...s, now, claudeBusySince: now, claudeTool: undefined, asking: false, waitingFor: undefined }
        const pasted = pastedImages
        pastedImages = 0
        const shots = pastedShots
        pastedShots = []
        const you = youEntry(e.text, now, cwd, pasted, shots)
        if (you?.media) you.media = you.media.map(p => (p.startsWith('~/') ? home + p.slice(1) : p))
        return you ? pushActivity(st, you) : st
      })
      ensureTicker($)
    }
    return next(e)
  })

  on('turn.complete', async ($, e, next) => {
    const done = await next(e)
    const isMain = !(e as { agentId?: string }).agentId
    // after a main turn, now and then, a fresh title is made; the next prompt applies it
    // sau một lượt chính, thỉnh thoảng, một tiêu đề mới được làm; lời nhắc kế tiếp áp dụng nó
    if (isMain) await makeTitle($)
    const turn = e.usage ? toUsage(e.usage, isMain ? 1 : 0) : undefined
    const now = await $.clock.now()
    const costUsd = await sessionCost($)
    const before = (await read($, team)).costUsd ?? (await lastCost(storeOf($), sessionId($)))
    if (turn || costUsd !== undefined) await logSpend(ledgerIo($), now, turn, costUsd === undefined ? 0 : costDelta(before, costUsd))
    if (costUsd !== undefined) await rememberCost(storeOf($), sessionId($), costUsd)
    await commit($, s => ({
      ...s,
      now,
      ...(turn ? { usage: addUsage(s.usage, turn) } : {}),
      ...(costUsd !== undefined ? { costUsd } : {}),
      ...(isMain ? { claudeBusySince: undefined, claudeTool: undefined, ...(turn ? { lastTurn: turn } : {}) } : {}),
    }))
    return done
  })

  on('turn.step', async function* ($, e, next) {
    const at = await $.clock.now()
    const step = yield* next(e)
    if (!e.agentId) {
      const said = sayEntry(step.answer ?? '', at)
      if (said) await commit($, s => pushActivity(s, said))
    }
    return step
  })

  // a shell command that destroys work (a whole folder, unsaved changes, the shared git server, untracked files) is
  // put to a person, in plain words, whatever the permission mode. A hook's "ask" is the person's to answer: no
  // automatic approval settles it, and where nobody can be asked the command is refused. A deny beneath stays a deny.
  // một lệnh shell phá huỷ công việc (cả thư mục, thay đổi chưa lưu, máy chủ git dùng chung, file chưa theo dõi) được
  // đưa cho một người trả lời, bằng lời thường, ở mọi chế độ quyền. "ask" của một hook là của người dùng: không có
  // bước tự duyệt nào trả lời thay, và ở nơi không hỏi được ai thì lệnh bị từ chối. Một lệnh đã bị cấm vẫn bị cấm.
  // A key, a token or a password in text for ChatGPT or Gemini, through the plugin's own tools or a separate ai-workers
  // server the person runs (mcp__ai-workers__ask_chatgpt and the like), is refused here, before the call, whatever the mode.
  // Khoá, token hay mật khẩu trong chữ gửi cho ChatGPT hay Gemini, qua công cụ của chính plugin hay một server ai-workers
  // riêng mà người dùng chạy (mcp__ai-workers__ask_chatgpt và tương tự), bị từ chối ở đây, trước lệnh gọi, ở mọi chế độ.
  on('tool.check', async ($, e, next) => {
    const outside = OUTSIDE_HELPER.exec(e.tool)
    const prompt = (e.input as Record<string, unknown> | undefined)?.prompt
    const found = outside && typeof prompt === 'string' ? findSecrets(prompt) : []
    if (outside && found.length) {
      await noteBlock($, 'secret', String(prompt).slice(0, 200))
      const tool = delegationTool(outside[1])
      if (tool) {
        const callId = (e as { tool_use_id?: string }).tool_use_id ?? `check-${e.tool}-${await $.clock.now()}`
        await noteDelegation($, { callId, tool, via: e.tool.startsWith('mcp__ai-workers__') ? 'ai-workers' : 'plugin', prompt: String(prompt), outcome: 'refused', found: found.map(f => f.kind) })
      }
      return { decision: 'deny' as const, reason: secretRefusal(found, outside[1] === 'ask_chatgpt' ? 'ChatGPT' : 'Gemini') }
    }
    const verdict = await next(e)
    // a hook beneath asked about this call: the phone must never answer it (hooks/approve.ts); a shell command is noted apart, below
    // một hook bên dưới đã hỏi về lệnh gọi này: điện thoại không bao giờ được trả lời thay (hooks/approve.ts); lệnh shell được ghi riêng, ở dưới
    if (verdict.decision === 'ask' && verdict.plugin) noteHookAsk(e.tool, e.input, await $.clock.now())
    if (!SHELL_TOOL.test(e.tool) || verdict.decision === 'deny') return verdict
    const command = (e.input as Record<string, unknown> | undefined)?.command
    if (typeof command !== 'string') return verdict
    // a question another hook or a setting asked is for the person here; so is one that comes although nothing was asked in this check
    // câu hỏi mà một hook khác hay một thiết lập đặt ra là dành cho người ở đây; câu hỏi tới dù phép kiểm này không hỏi gì cũng vậy
    const others = verdict.plugin !== undefined || verdict.hook !== undefined || verdict.setting !== undefined
    const note = async (asked: boolean) => { if (e.tool === 'Bash') noteShellAsk(command, asked && !others, await $.clock.now()) }
    const danger = askBeforeDestructive ? destructiveCommand(command) : undefined
    if (danger) {
      await noteBlock($, 'risky', command)
      await note(true)
      return { decision: 'ask' as const, reason: dangerQuestion(danger) }
    }
    const secret = await commitSecretQuestion($, command)
    if (secret) await noteBlock($, 'commit', command)
    await note(!secret && verdict.decision === 'ask')
    return secret ? { decision: 'ask' as const, reason: secret } : verdict
  })

  // a subagent's model is known once it starts: the office and the board name it by that
  // mô hình của trợ lý con được biết khi nó bắt đầu: văn phòng và bảng nhóm gọi nó theo đó
  on('agent.spawn', async ($, e, next) => {
    const ran = await next(e)
    if (ran.deny !== undefined || !ran.agentId || !ran.model) return ran
    agentModels.set(ran.agentId, ran.model)
    if (agentModels.size > 200) agentModels.delete(agentModels.keys().next().value!)
    if (!e.parentAgentId) {
      const label = tx('Handing work to {worker}', { worker: assistantName(e.subagentType, ran.model) })
      await commit($, st => (st.claudeBusySince === undefined ? st : { ...st, claudeTool: label }))
    }
    await refreshAssistants($, await $.clock.now())
    ensureTicker($)
    return ran
  })

  on('tool.call', async ($, e, next) => {
    if (!e.agentId) {
      const args = e as unknown as Record<string, unknown>
      const line = describeTool(e.tool, args)
      const at = await $.clock.now()
      if (line) await commit($, s => pushActivity(s, { at, kind: 'tool', ...line }))
      if (PLAN_TOOL.test(e.tool)) await commit($, s => ({ ...s, plan: applyPlan(s.plan, args) }))
      if (WRAP_UP.test(e.tool)) await commit($, s => ({ ...s, plan: finishPlan(s.plan) }))
    }
    if (BOARD_TOOL_NAME.test(e.tool)) return serveBoard($, e as unknown as Record<string, unknown>)
    // the app's permission box shows a command's own description: a command that destroys work goes on with the
    // plain-words warning in that place (the office page above has already taken what Claude wrote)
    // hộp xin phép của app hiện phần mô tả của chính lệnh: một lệnh phá huỷ công việc đi tiếp với câu cảnh báo
    // bằng lời thường ở chỗ đó (trang văn phòng ở trên đã lấy điều Claude viết rồi)
    if (SHELL_TOOL.test(e.tool)) {
      const args = e as unknown as Record<string, unknown>
      const command = typeof args.command === 'string' ? args.command : ''
      const danger = askBeforeDestructive && command ? destructiveCommand(command) : undefined
      if (danger) e = { ...e, description: dangerNote(danger, args.description) } as typeof e
      else {
        const secret = command ? await commitSecretQuestion($, command) : undefined
        const note = typeof args.description === 'string' ? args.description.trim() : ''
        if (secret) e = { ...e, description: note ? `${secret} ${tx('Claude wrote: {note}', { note })}` : secret } as typeof e
      }
    }
    const match = WORKER_TOOL.exec(e.tool)
    const name = match?.[1]
    const op = name ? OPS[name] : undefined
    if (!op) {
      if (!e.agentId) {
        const label = e.tool === 'Agent' ? agentLabel(e as unknown as Record<string, unknown>) : claudeLabel(e.tool)
        const s = await read($, team)
        if (s.claudeTool !== label) await commit($, st => ({ ...st, claudeTool: label }))
      }
      const args = e as unknown as Record<string, unknown>
      if (e.tool === 'AskUserQuestion' && !e.agentId) {
        await commit($, st => ({ ...st, asking: true, waitingFor: 'question' as const }))
        const answered = await next(e)
        await commit($, st => ({ ...st, asking: false, waitingFor: undefined }))
        return answered
      }
      const trail = commitTrail && SHELL_TOOL.test(e.tool) && typeof args.command === 'string' ? await trailStart($, args.command) : undefined
      const ran = await next(e)
      if (e.tool === 'Agent' && ran.deny === undefined) {
        await refreshAssistants($, await $.clock.now())
        ensureTicker($)
      }
      if (WRAP_UP.test(e.tool) && !e.agentId && typeof args.ask === 'string' && args.ask.trim() && ran.deny === undefined) {
        // the turn ends on a question: stays true until the person starts the next turn
        // lượt kết thúc bằng một câu hỏi: giữ đúng cho tới khi người dùng bắt đầu lượt kế tiếp
        await commit($, st => ({ ...st, asking: true, waitingFor: 'question' as const }))
      }
      if (EDIT_TOOLS.has(e.tool) && ran.deny === undefined && !ran.isError) {
        const at = await $.clock.now()
        const edit = buildFileEdit(e.tool, args, ran.result, at, e.tool_use_id ?? `edit-${at}`)
        if (edit) await commit($, st => ({ ...st, edits: [...(st.edits ?? []), edit].slice(-MAX_EDITS) }))
      }
      // a page or a search that speaks to an AI: Claude is told it is data, the person is told what happened
      // một trang hay một lần tìm kiếm nói với AI: Claude được báo đó là dữ liệu, người dùng được báo chuyện gì đã xảy ra
      if (OUTSIDE_TEXT_TOOL.test(e.tool) && ran.deny === undefined && !ran.isError) {
        let text = ''
        try {
          text = typeof ran.text === 'string' ? ran.text : typeof ran.result === 'string' ? ran.result : JSON.stringify(ran.result ?? '')
        } catch {
          // a result that cannot be read as text is not checked
          // kết quả không đọc được thành chữ thì không kiểm
        }
        const found = findInjection(text)
        if (found.length) {
          await noteBlock($, 'page', `${e.tool}:${found.map(f => f.kind).join(',')}`)
          if (!e.agentId) await Promise.resolve($.ui.toast(injectionToast(found))).catch(() => undefined)
          return { ...ran, context: [...(ran.context ?? []), injectionNote(found, e.tool)] }
        }
      }
      // a commit Claude just made whose message lacks its cause or what was measured: Claude is told to amend it
      // một commit Claude vừa tạo mà lời commit thiếu nguyên nhân hay thứ đã đo: Claude được nhắc sửa lại
      if (trail && ran.deny === undefined) {
        const note = await trailEnd($, trail)
        if (note) return { ...ran, context: [...(ran.context ?? []), note] }
      }
      return ran
    }

    const args = e as unknown as Record<string, unknown>
    const startedAt = await $.clock.now()
    let key: string | undefined
    if (op.isAsk) {
      key = e.tool_use_id ?? `job-${startedAt}`
      const tool = delegationTool(name)
      const prompt = typeof args.prompt === 'string' ? args.prompt : ''
      const job: Job = {
        key,
        worker: op.worker,
        kind: op.worker === 'gemini' && op.kind === KIND_GEMINI ? geminiKind(args.prompt) : op.kind(),
        startedAt,
        ...(tool
          ? { brief: { tool, via: OWN_TOOL.test(e.tool) ? 'plugin' as const : 'ai-workers' as const, promptChars: prompt.length, promptHash: promptHash(await delegationSalt($), prompt) } }
          : {}),
      }
      await commit($, s => ({
        ...s,
        now: startedAt,
        claudeTool: tx('Handing work to {worker}', { worker: WORKER_NAME[op.worker] }),
        jobs: [...s.jobs, job].slice(-MAX_JOBS),
      }))
    } else {
      const jobId = typeof args.job_id === 'string' ? args.job_id.trim() : ''
      const s = await read($, team)
      key = s.jobs.find(j => j.jobId === jobId && j.endedAt === undefined)?.key
      if (key) await commit($, st => ({ ...st, claudeTool: tx('Waiting for {worker}', { worker: WORKER_NAME[op.worker] }) }))
    }
    ensureTicker($)

    const own = OWN_TOOL.exec(e.tool)
    const why: Refused = {}
    const ran0 = own ? await serveOwn($, own[1]!, args, why) : await next(e)
    if (!key) return ran0
    let ran = ran0

    const endedAt = await $.clock.now()
    const raw = ran.text ?? (typeof ran.result === 'string' ? ran.result : JSON.stringify(ran.result ?? ''))
    const helper = op.worker === 'chatgpt' || op.worker === 'gemini' ? op.worker : undefined
    const named = helper && !ran.isError ? answerModel(raw) : undefined
    if (helper && named && helperModels[helper] !== named) {
      helperModels = { ...helperModels, [helper]: named }
      await $.store.set(HELPER_MODELS_KEY, helperModels).catch(() => undefined)
    }
    const pending = ran.deny === undefined && !ran.isError ? PENDING.exec(raw) : null
    // the answer is read before Claude uses it; the record of the work is written once the work is over
    // câu trả lời được đọc trước khi Claude dùng; biên bản của việc được ghi khi việc đã xong
    if (!pending) {
      const job = (await read($, team)).jobs.find(j => j.key === key)
      const answered = ran.deny === undefined && !ran.isError && !why.outcome
      const checked = answered ? checkAnswer(raw) : undefined
      const flags = checked ? answerFlags(checked) : []
      if (checked && flags.length) {
        const worker = WORKER_NAME[op.worker]
        await noteBlock($, 'answer', `${key}:${flags.join(',')}`)
        if (!e.agentId) await Promise.resolve($.ui.toast(answerToast(checked, worker))).catch(() => undefined)
        const note = answerNote(checked, worker)
        if (note && ran.deny === undefined && !ran.isError) ran = { ...ran, context: [...(ran.context ?? []), note] }
      }
      if (job?.brief) {
        const outcome = why.outcome ?? (ran.deny !== undefined ? 'declined' : ran.isError ? 'error' : 'ok')
        try {
          const record = makeDelegation({ ...job.brief, callId: key, at: endedAt, outcome, answerChars: answered ? raw.length : 0, check: flags, found: why.found })
          await commit($, s => addDelegation(s, record))
        } catch {
          // a record that cannot be kept changes nothing about the work
          // biên bản không ghi được thì không đổi gì ở chính việc đó
        }
      }
    }
    await commit($, s => ({
      ...s,
      now: endedAt,
      jobs:
        ran.deny !== undefined
          ? s.jobs.filter(j => j.key !== key)
          : s.jobs.map(j => {
              if (j.key !== key) return j
              return pending ? { ...j, jobId: pending[1] } : { ...j, endedAt, ok: !ran.isError }
            }),
    }))
    ensureTicker($)
    return ran
  })

  // a band above the prompt while the account is at 80% / 95% of a window; "Hide" hides it until it gets worse
  // một dải phía trên ô nhập khi tài khoản ở mức 80% / 95% của một cửa sổ; "Ẩn" giấu nó cho tới khi tệ hơn
  on('ui.render', { component: 'AbovePrompt' }, async ($, e, next) => {
    if (e.props.hasSurvey) return next(e)
    const s = await read($, team)
    const warning = quotaWarning(s.quota, await $.clock.now(), s.model)
    const { Box, Button, Text } = $.ui.resolve(e)
    if (!warning || warning.key === s.quotaHidden) {
      // an update never interrupts a turn
      // một bản cập nhật không bao giờ ngắt một lượt
      const pending = s.update
      if (!pending || s.claudeBusySince) return next(e)
      // this app already runs the version the band was about (it was reopened): nothing left to say
      // app này đã chạy đúng bản dải nhắc nói tới (đã được mở lại): không còn gì để nói
      if (pending.version === (await pluginVersion($))) {
        await commit($, x => ({ ...x, update: undefined }))
        return next(e)
      }
      const min = await belowMinimum($)
      const dismiss = async () => {
        await commit($, x => ({ ...x, update: undefined }))
        await noteUpdateState($, pending.version, 'dismissed')
      }
      if (pending.installed) {
        // the new version is in the folder; the person reopens the app when the work in hand is done, so there is no Later
        // bản mới đã nằm trong thư mục; người dùng mở lại app khi xong việc đang dở, nên không có nút Để sau
        return (
          <Box>
            <Text>{tx('Version {version} is installed. Reopen Claude to use it. ', { version: pending.version })}</Text>
            <Button key="reopen" label={tx('Reopen')} onPress={async () => {
              if (!(await reopenApp($))) $.ui.toast(tx('Quit the Claude app completely (Mac: Cmd+Q; Windows: right-click the Claude icon next to the clock, then Exit) and open it again.'))
            }} />
          </Box>
        )
      }
      if (min) {
        // below the lowest version the admin wants: the band stays until the update, so there is no Later
        // dưới bản thấp nhất quản trị muốn: dải nhắc ở lại cho tới khi cập nhật, nên không có nút Để sau
        return (
          <Box>
            <Text color="warning">{pending.auto
              ? tx('Your admin asks for version {min} or newer. Update to {version}. ', { min, version: pending.version })
              : tx('Your admin asks for version {min} or newer, and this computer cannot install it itself; ask your admin for the install package. ', { min })}</Text>
            {pending.auto
              ? <Button key="update" label={tx('Update')} onPress={async () => {
                  const message = await updatePlugin($).catch(() => tx('Could not update. Try again later with /ai-worker:update.'))
                  $.ui.toast(message)
                }} />
              : null}
          </Box>
        )
      }
      if (!pending.auto) {
        return (
          <Box>
            <Text color="warning">{tx('Version {version} is available. This computer cannot install it itself; ask your admin for the install package. ', { version: pending.version })}</Text>
            <Button key="dismiss" label={tx('Got it')} onPress={dismiss} />
          </Box>
        )
      }
      return (
        <Box>
          <Text>{tx('A new version {version} of the AI Worker plugin is available. ', { version: pending.version })}</Text>
          <Button key="update" label={tx('Update')} onPress={async () => {
            const message = await updatePlugin($).catch(() => tx('Could not update. Try again later with /ai-worker:update.'))
            $.ui.toast(message)
          }} />
          <Button key="dismiss" label={tx('Later')} onPress={dismiss} />
        </Box>
      )
    }
    return (
      <Box>
        <Text color={warning.level === 95 ? 'error' : 'warning'}>{warning.level === 95 ? '⛔ ' : '⚠ '}{warning.text} </Text>
        <Button key="dismiss" label={tx('Hide')} onPress={() => commit($, x => ({ ...x, quotaHidden: warning.key }))} />
      </Box>
    )
  })

  // ai-workers connected after the plugin registered its own delegation tools: send the model to ai-workers' instead
  // ai-workers kết nối sau khi plugin đăng ký các công cụ giao việc riêng: chuyển mô hình sang công cụ của ai-workers
  on('tool.describe', async ($, e, next) => {
    const r = await next(e)
    const m = OWN_ASK.exec(e.tool)
    if (!m || !viaMcp) return r
    return { ...r, isDeferred: true, description: tx('Duplicate of mcp__ai-workers__{tool}: use that tool instead of this one.', { tool: m[1]! }) }
  })

  // the away code's own row (placeAwayCode): drawn from memory, so the session's log never holds the code; once away mode ends the row
  // says so instead
  // dòng riêng của mã rời máy (placeAwayCode): vẽ từ bộ nhớ, nên nhật ký phiên không bao giờ giữ mã; khi chế độ rời máy hết, dòng này
  // nói vậy thay cho mã
  on('ui.render', { component: 'Placed' }, async ($, e, next) => {
    if (e.props.plugin !== $.plugin.name || !e.props.id.startsWith(`${AWAY_ROW}-`)) return next(e)
    const { Box, Text } = $.ui.resolve(e)
    const shown = awayShown && awayShown.row === e.props.id && awayShown.until > (await $.clock.now()) ? awayShown : undefined
    if (!shown) return <Text dimColor>{tx('The away code is no longer shown.')}</Text>
    return (
      <Box flexDirection="column" borderStyle="round" paddingX={1}>
        <Text>{shown.shell ? tx('Your shell code (shown only here, not in the session\'s log):') : tx('Your away code (shown only here, not in the session\'s log):')}</Text>
        <Text bold>{shown.code}</Text>
      </Box>
    )
  })

  on('ui.render', { component: 'Pane', requestId: PANE }, async ($, e) => {
    const ui = $.ui.resolve(e)
    const { Box, Text } = ui
    const s = await read($, team)
    const now = s.now || (await $.clock.now())

    const rows = WORKERS.map(w => {
      const v = workerView(s, w.id, now)
      const status =
        v.state === 'asking'
          ? s.waitingFor === 'auth' ? tx('sign in to Claude again') : s.waitingFor === 'permission' ? tx('waiting for your permission') : tx('waiting for your answer')
          : v.state === 'working'
          ? tx('working on {kind} · {time}', { kind: v.kind ?? tx('a task'), time: formatSecs(v.secs ?? 0) })
          : v.state === 'done'
            ? tx('{kind} done · {time}', { kind: v.kind ?? '', time: formatSecs(v.secs ?? 0) })
            : v.state === 'error'
              ? tx('failed: {kind}', { kind: v.kind ?? tx('the task') })
              : tx('currently idle')
      return (
        <Box flexDirection="row" gap={1}>
          <Text color={w.shirt} bold>
            {w.name.padEnd(8)}
          </Text>
          <Text dimColor={v.state === 'idle'} color={v.state === 'error' ? 'red' : v.state === 'asking' ? 'yellow' : undefined}>
            {status}
          </Text>
        </Box>
      )
    })

    // one heading per day, so each row keeps just the time and stays on one line
    // mỗi ngày một tiêu đề, để mỗi hàng chỉ giữ giờ và nằm gọn một dòng
    const recent: JSX.Element[] = []
    let lastDay = ''
    for (const j of s.jobs.filter(j => j.endedAt !== undefined).slice(-6).reverse()) {
      const day = dayLabel(j.startedAt, now)
      if (day !== lastDay) recent.push(<Text bold dimColor>{day}</Text>), lastDay = day
      const secs = Math.max(0, Math.round(((j.endedAt ?? j.startedAt) - j.startedAt) / 1000))
      recent.push(
        <Text dimColor>
          {clockLabel(j.startedAt)} {WORKER_NAME[j.worker]} · {j.kind} · {formatSecs(secs)} · {j.ok ? tx('done') : tx('failed')}
        </Text>
      )
    }

    const working = WORKERS.filter(w => workerView(s, w.id, now).state === 'working').map(w => w.name)
    // a broad pane gets the office in one row; a narrow one stacks it
    // khung rộng thì văn phòng nằm trên một hàng; khung hẹp thì xếp chồng
    const cols = (e.props as { bodyColumns?: number } | undefined)?.bodyColumns ?? 0
    const layout = cols >= 110 ? 'wide' : 'tall'
    const alt = working.length ? tx('{title}: {names} working', { title: BRAND.title, names: working.join(', ') }) : tx('{title}: the whole team is idle', { title: BRAND.title })

    return (
      <Box flexDirection="column" gap={1}>
        {'Svg' in ui ? <ui.Svg source={buildOfficeSvg(s, now, layout)} alt={alt} isInteractive /> : <Text>{alt}</Text>}
        <Box flexDirection="column">{rows}</Box>
        <Box flexDirection="column">
          <Text>
            {tx('Tokens this session: {input} in · {cache} from cache · {output} out', { input: shortCount(s.usage?.input ?? 0), cache: shortCount(s.usage?.cacheRead ?? 0), output: shortCount(s.usage?.output ?? 0) })}
            {s.costUsd !== undefined ? ` · ≈ ${formatUsd(s.costUsd)}` : ''}
          </Text>
          {s.context ? (
            <Text color={s.context.percent >= 80 ? 'red' : s.context.percent >= 60 ? 'yellow' : undefined}>
              Context: {s.context.percent}% ({shortCount(s.context.tokens)} / {shortCount(s.context.window)})
              {contextAdvice(s.context.percent) ? ` · ${contextAdvice(s.context.percent)}` : ''}
            </Text>
          ) : null}
          <Text dimColor>{tx('Files Claude edited: {n} times (see details on the web page)', { n: s.edits?.length ?? 0 })}</Text>
        </Box>
        <Box flexDirection="column">
          <Text bold>{tx('Recent tasks')}</Text>
          {recent.length ? recent : <Text dimColor>{tx('No tasks handed off in this session yet.')}</Text>}
        </Box>
      </Box>
    )
  })
}
