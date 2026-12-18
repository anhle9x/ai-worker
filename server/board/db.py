"""SQLite storage of the board server: two files, the schema and its upgrades, moving the old JSON files in, exporting back to JSON.
Lưu trữ SQLite của máy chủ bảng nhóm: hai file, lược đồ và các bước nâng cấp, chuyển file JSON cũ vào, xuất ngược ra JSON."""

import contextlib
import glob
import json
import os
import shutil
import sqlite3
import sys
import threading
import time

from board.settings import DATA_DIR, KEYS_DIR

DATA_DB_NAME = "board.db"
KEYS_DB_NAME = "accounts.db"
# where the old JSON files go after they are moved into the database; they are kept, never deleted
# nơi đặt file JSON cũ sau khi đã chuyển vào cơ sở dữ liệu; giữ lại, không xoá
LEGACY_DIR_NAME = "legacy-json"
# the copy made before a schema upgrade sits next to the database: board.db.schema-1.bak holds the database as it was at schema version 1.
# The server deletes it after this many days, so an old copy of people's numbers does not stay on the disk for good.
# bản sao làm trước khi nâng lược đồ nằm cạnh cơ sở dữ liệu: board.db.schema-1.bak là cơ sở dữ liệu lúc còn ở lược đồ phiên bản 1.
# Máy chủ xoá nó sau ngần này ngày, để một bản sao cũ của số liệu mọi người không nằm mãi trên đĩa.
UPGRADE_BACKUP_SUFFIX = ".schema-%d.bak"
UPGRADE_BACKUP_KEEP_DAYS = 30
# the accounts' copy holds the OTP secrets as they were, unsealed: it is kept only long enough to go back after an upgrade
# bản sao của tài khoản chứa khoá OTP như cũ, chưa niêm phong: chỉ giữ đủ lâu để quay lui sau một lần nâng cấp
KEYS_BACKUP_KEEP_DAYS = 7
# keys/legacy-json/accounts.json, the accounts before SQLite, holds plain OTP secrets: deleted this long after they were moved in
# keys/legacy-json/accounts.json, tài khoản của bản trước SQLite, chứa khoá OTP dạng thường: xoá sau ngần này ngày kể từ lúc chuyển vào
LEGACY_ACCOUNTS_KEEP_DAYS = 30

def split_hour_books(c) -> None:
    """Step 6: take each good record's hour book out of its devices row into device_hours, add up its days into device_days, and keep the
    rest of the row as it was. A row the board cannot read is left whole. Runs inside the upgrade's transaction: if it fails, nothing changed.
    Bước 6: lấy sổ giờ của mỗi bản ghi tốt ra khỏi dòng devices sang device_hours, cộng các ngày của nó vào device_days, và giữ nguyên
    phần còn lại của dòng. Dòng bảng không đọc được thì để nguyên. Chạy trong giao dịch của lần nâng: hỏng thì không gì đổi."""
    from board import devices, devicestore
    now = time.time()
    for device, body in c.execute("SELECT device, body FROM devices").fetchall():
        try:
            d = json.loads(body)
        except (ValueError, RecursionError):
            continue
        cleaned = devices.clean_payload(d, now) if isinstance(d, dict) else None
        if not cleaned or cleaned["device"] != device:
            continue
        devices.write_book(c, device, devices.book_of(cleaned))
        devicestore.set_body(c, device, dumps({k: v for k, v in d.items() if k not in devices.HOUR_KINDS}))
    devicestore.set_days_zone(c, devices.zone_seconds())


# Each step upgrades the schema by one version, in one transaction. Never change a step that has shipped: add a new one.
# A step is a list of SQL statements; an item may also be a Python function given the connection, run in the same transaction.
# Mỗi bước nâng lược đồ lên một phiên bản, trong một giao dịch. Không sửa bước đã phát hành: thêm bước mới.
# Một bước là danh sách câu SQL; một mục cũng có thể là hàm Python nhận kết nối, chạy trong cùng giao dịch.
DATA_STEPS = [
    [
        "CREATE TABLE devices (device TEXT PRIMARY KEY, account TEXT NOT NULL DEFAULT '', name TEXT NOT NULL DEFAULT '', seen_at INTEGER NOT NULL, body TEXT NOT NULL)",
        "CREATE INDEX devices_seen_at ON devices (seen_at)",
        "CREATE TABLE identities (device TEXT PRIMARY KEY, account TEXT NOT NULL DEFAULT '', name TEXT NOT NULL DEFAULT '')",
        "CREATE TABLE history (id INTEGER PRIMARY KEY, at INTEGER NOT NULL, name TEXT NOT NULL, account TEXT NOT NULL DEFAULT '', status TEXT, delegating TEXT)",
        "CREATE INDEX history_at ON history (at)",
        "CREATE TABLE audit (id INTEGER PRIMARY KEY, at TEXT NOT NULL, month TEXT NOT NULL, action TEXT, body TEXT NOT NULL)",
        "CREATE INDEX audit_month ON audit (month, id)",
        "CREATE TABLE screens (id TEXT PRIMARY KEY, hash TEXT, name TEXT, owner TEXT, kind TEXT, expires_at INTEGER, body TEXT NOT NULL)",
        "CREATE INDEX screens_hash ON screens (hash)",
        "CREATE TABLE revoked (hash TEXT PRIMARY KEY, name TEXT, kind TEXT, revoked_at INTEGER, body TEXT NOT NULL)",
        "CREATE TABLE documents (name TEXT PRIMARY KEY, body TEXT NOT NULL, updated_at INTEGER)",
        "CREATE TABLE meta (key TEXT PRIMARY KEY, value TEXT)",
    ],
    # version 2: one row per person per day (the day follows LOCAL_TZ), so use can be compared over weeks and months
    # phiên bản 2: mỗi người mỗi ngày một dòng (ngày tính theo LOCAL_TZ), để so được mức dùng theo tuần và theo tháng
    [
        "CREATE TABLE daily (day TEXT NOT NULL, person TEXT NOT NULL, name TEXT NOT NULL DEFAULT '', account TEXT NOT NULL DEFAULT '', "
        "branch TEXT NOT NULL DEFAULT '', branch_name TEXT NOT NULL DEFAULT '', usd REAL NOT NULL DEFAULT 0, tokens_in INTEGER NOT NULL DEFAULT 0, "
        "tokens_out INTEGER NOT NULL DEFAULT 0, gemini INTEGER NOT NULL DEFAULT 0, chatgpt INTEGER NOT NULL DEFAULT 0, gemma INTEGER NOT NULL DEFAULT 0, "
        "PRIMARY KEY (day, person))",
    ],
    # version 3: the records of work handed to ChatGPT, Gemini or Gemma already written to the audit log, so a record a
    # computer sends again on its next beats is written once. Kept a few days: a computer stops sending a record after two
    # phiên bản 3: các biên bản giao việc cho ChatGPT, Gemini hay Gemma đã ghi vào nhật ký, để biên bản mà một máy gửi lại
    # ở các nhịp sau chỉ được ghi một lần. Giữ vài ngày: máy thôi gửi một biên bản sau hai ngày
    [
        "CREATE TABLE delegations_seen (key TEXT PRIMARY KEY, seen_at INTEGER NOT NULL)",
        "CREATE INDEX delegations_seen_at ON delegations_seen (seen_at)",
    ],
    # version 4: what AI projects and applications measured themselves (skills/ai-cost-report). Each turn as the meter wrote it, cleaned,
    # kept PROJECT_TURN_KEEP_DAYS; and one row per project, day, environment and model, kept like the people's daily totals. The project is
    # the id of its key, so a turn sent twice is kept once. Never a prompt or an answer: the meter does not have them
    # phiên bản 4: những gì dự án hay ứng dụng AI tự đo (skills/ai-cost-report). Từng lượt như bộ đo đã ghi, đã làm sạch, giữ
    # PROJECT_TURN_KEEP_DAYS ngày; và mỗi dự án, ngày, môi trường và model một dòng, giữ như tổng theo ngày của từng người. Dự án là id
    # của khoá, nên lượt gửi hai lần chỉ được giữ một lần. Không bao giờ có câu hỏi hay câu trả lời: bộ đo không có chúng
    [
        "CREATE TABLE project_turns (project TEXT NOT NULL, turn_id TEXT NOT NULL, at INTEGER NOT NULL, day TEXT NOT NULL, env TEXT NOT NULL, "
        "body TEXT NOT NULL, PRIMARY KEY (project, turn_id))",
        "CREATE INDEX project_turns_at ON project_turns (project, at)",
        "CREATE TABLE project_daily (project TEXT NOT NULL, name TEXT NOT NULL DEFAULT '', day TEXT NOT NULL, env TEXT NOT NULL, provider TEXT NOT NULL, "
        "model TEXT NOT NULL, turns INTEGER NOT NULL DEFAULT 0, calls INTEGER NOT NULL DEFAULT 0, errors INTEGER NOT NULL DEFAULT 0, "
        "retries INTEGER NOT NULL DEFAULT 0, unmeasured INTEGER NOT NULL DEFAULT 0, input INTEGER NOT NULL DEFAULT 0, output INTEGER NOT NULL DEFAULT 0, "
        "cache_read INTEGER NOT NULL DEFAULT 0, cache_write INTEGER NOT NULL DEFAULT 0, cache_write_long INTEGER NOT NULL DEFAULT 0, "
        "PRIMARY KEY (project, day, env, provider, model))",
    ],
    # version 5: which computers have a key of their own and which were revoked (board/devicekeys.py). Only the time of the newest key
    # and of a revocation: the keys themselves are never stored, they are checked by their signature
    # phiên bản 5: máy nào đã có khoá riêng và máy nào bị thu hồi (board/devicekeys.py). Chỉ có lúc cấp khoá mới nhất và lúc thu hồi:
    # bản thân khoá không bao giờ được lưu, chúng được kiểm bằng chữ ký
    [
        "CREATE TABLE device_keys (device TEXT PRIMARY KEY, iat INTEGER NOT NULL, revoked_at INTEGER NOT NULL DEFAULT 0)",
    ],
    # version 6: a computer's hour book leaves its devices row for rows of its own, one per hour and kind, with the key starting with the
    # hour, so a send writes only the hours that changed and the newest hours sit together at the end of the table; and its totals per local
    # day (the day follows TZ_OFFSET, written in meta). split_hour_books moves the books of version 5 in the same transaction
    # phiên bản 6: sổ giờ của một máy rời dòng devices sang các dòng riêng, mỗi giờ mỗi loại một dòng, khoá bắt đầu bằng giờ, để một lần
    # gửi chỉ ghi các giờ đã đổi và các giờ mới nhất nằm cạnh nhau ở cuối bảng; và tổng của nó theo từng ngày địa phương (ngày tính theo
    # TZ_OFFSET, ghi trong meta). split_hour_books chuyển sổ của phiên bản 5 sang, trong cùng giao dịch
    [
        "CREATE TABLE device_hours (hour INTEGER NOT NULL, kind TEXT NOT NULL, device TEXT NOT NULL, body TEXT NOT NULL, "
        "PRIMARY KEY (hour, kind, device)) WITHOUT ROWID",
        "CREATE INDEX device_hours_device ON device_hours (device, kind, hour)",
        "CREATE INDEX device_hours_blocks ON device_hours (hour) WHERE kind = 'blocks'",
        "CREATE TABLE device_days (day TEXT NOT NULL, device TEXT NOT NULL, usd_micro INTEGER NOT NULL DEFAULT 0, tokens_in INTEGER NOT NULL DEFAULT 0, "
        "tokens_out INTEGER NOT NULL DEFAULT 0, gemini INTEGER NOT NULL DEFAULT 0, chatgpt INTEGER NOT NULL DEFAULT 0, gemma INTEGER NOT NULL DEFAULT 0, "
        "PRIMARY KEY (day, device)) WITHOUT ROWID",
        "CREATE INDEX device_days_device ON device_days (device, day)",
        split_hour_books,
    ],
    # version 7: the computers an admin let send numbers and fetch updates from any network, not only from the office (OFFICE_NETS):
    # since when and by which admin. Only the computer's id: no address is kept here
    # phiên bản 7: các máy quản trị cho gửi số liệu và tải bản cập nhật từ mọi mạng, không chỉ từ văn phòng (OFFICE_NETS): từ lúc nào
    # và do quản trị nào. Chỉ có mã máy: không giữ địa chỉ nào ở đây
    [
        "CREATE TABLE device_roaming (device TEXT PRIMARY KEY, since INTEGER NOT NULL, by TEXT NOT NULL DEFAULT '')",
    ],
    # version 8: each hour keeps the updatedAt of the send that wrote it, so an older send that arrives late (a send left waiting, a row of
    # the Go receiver after a restart of this server) never writes over a newer hour; 0 for the hours written before, which any send replaces
    # phiên bản 8: mỗi giờ giữ updatedAt của lần gửi đã ghi nó, để một lần gửi cũ hơn tới muộn (lần gửi bị treo, dòng của bộ nhận Go sau khi
    # máy chủ này khởi động lại) không bao giờ ghi đè một giờ mới hơn; 0 cho các giờ ghi từ trước, lần gửi nào cũng thay được
    [
        "ALTER TABLE device_hours ADD COLUMN sent_at INTEGER NOT NULL DEFAULT 0",
    ],
    # version 9: the Telegram chats that typed a right away code (board/approvals.py), and when: such a chat answers its own computers'
    # requests without the code for 30 days. Only the chat's id on the board and a time: no code, no hash of one, no Telegram number
    # phiên bản 9: các chat Telegram đã gõ đúng mã rời máy (board/approvals.py), và lúc nào: chat đó trả lời yêu cầu của chính các máy
    # của nó mà không cần mã trong 30 ngày. Chỉ có mã của chat trên bảng và một thời điểm: không có mã, không có băm, không có số Telegram
    [
        "CREATE TABLE phone_verified (chat TEXT PRIMARY KEY, at INTEGER NOT NULL)",
    ],
]
KEYS_STEPS = [
    [
        "CREATE TABLE accounts (name TEXT PRIMARY KEY, role TEXT NOT NULL, secret TEXT NOT NULL, created_at INTEGER, created_by TEXT, last_login_at INTEGER, body TEXT NOT NULL)",
        "CREATE TABLE imported (name TEXT PRIMARY KEY)",
        "CREATE TABLE meta (key TEXT PRIMARY KEY, value TEXT)",
    ],
    # version 2: the OTP secrets may be sealed with the OTP key (board/sealing.py). Nothing in the tables changes, but an older
    # program would read a sealed secret as base32 and no login would work, so it must refuse the file; manage-otp.sh --unseal goes back
    # phiên bản 2: khoá OTP có thể đã niêm phong bằng khoá OTP (board/sealing.py). Các bảng không đổi gì, nhưng chương trình cũ sẽ
    # đọc khoá đã niêm phong như base32 và không ai đăng nhập được, nên nó phải từ chối file; manage-otp.sh --unseal để quay lui
    [],
]


class Database:
    """One SQLite file with one connection shared by all threads behind a lock; every write goes through tx().
    Một file SQLite, một kết nối dùng chung cho mọi luồng sau một khoá; mọi lần ghi đi qua tx()."""

    def __init__(self, path: str, steps: list, synchronous: str, backup_keep_days: int = UPGRADE_BACKUP_KEEP_DAYS, secure_delete: bool = False):
        self.path = path
        self.backup_keep_days = backup_keep_days
        self.lock = threading.RLock()
        self.depth = 0
        folder = os.path.dirname(path)
        os.makedirs(folder, mode=0o700, exist_ok=True)
        # create the file readable by its owner only; SQLite gives the -wal and -shm files the same mode
        # tạo file chỉ chủ sở hữu đọc được; SQLite cho file -wal và -shm cùng quyền đó
        if not os.path.exists(path):
            os.close(os.open(path, os.O_WRONLY | os.O_CREAT, 0o600))
        self.conn = sqlite3.connect(path, check_same_thread=False, isolation_level=None, timeout=10)
        self.conn.execute("PRAGMA journal_mode=WAL")
        self.conn.execute("PRAGMA busy_timeout=10000")
        self.conn.execute("PRAGMA synchronous=" + synchronous)
        # deleted or rewritten rows are overwritten with zeros, so an old secret does not linger in a free page
        # dòng đã xoá hay viết lại được ghi đè bằng số không, để khoá cũ không nằm lại trong một trang trống
        if secure_delete:
            self.conn.execute("PRAGMA secure_delete=ON")
        try:
            self._upgrade(steps)
        except SystemExit:
            # refusing to run on this file: let go of it first, so nothing holds it while the admin puts things right
            # từ chối chạy trên file này: nhả nó ra trước, để không gì giữ nó trong lúc quản trị xử lý
            self.conn.close()
            raise

    def _upgrade(self, steps: list) -> None:
        version = self.conn.execute("PRAGMA user_version").fetchone()[0]
        if version > len(steps):
            # an older program on a newer database would lose data: refuse to start
            # chương trình cũ chạy trên cơ sở dữ liệu mới sẽ làm mất dữ liệu: không cho chạy
            sys.exit("%s has schema version %d, newer than this program (%d). Install the newer version again." % (self.path, version, len(steps)))
        # after the upgrade the older program refuses this file, so the way back is a copy made now; a new, empty file needs none
        # nâng xong thì chương trình cũ từ chối file này, nên đường lui là một bản sao làm ngay lúc này; file mới, còn trống thì không cần
        if 0 < version < len(steps):
            self._backup_before_upgrade(version, len(steps))
        for n in range(version, len(steps)):
            with self.tx() as c:
                for sql in steps[n]:
                    if callable(sql):
                        sql(c)
                    else:
                        c.execute(sql)
                c.execute("PRAGMA user_version=%d" % (n + 1))

    def _backup_before_upgrade(self, version: int, target: int) -> None:
        """Copy the database next to itself before its schema changes; if the copy cannot be made or does not check out, stop and change nothing.
        Chép cơ sở dữ liệu ra cạnh nó trước khi lược đồ đổi; không chép được hoặc bản chép không đạt thì dừng và không đổi gì."""
        path = self.path + UPGRADE_BACKUP_SUFFIX % version
        # written under another name first, so a copy that fails half way never replaces a good one from an earlier try
        # ghi dưới tên khác trước, để bản chép hỏng giữa chừng không bao giờ đè lên bản tốt của lần thử trước
        partial = path + ".partial"
        try:
            for leftover in (partial, partial + "-wal", partial + "-shm"):
                if os.path.exists(leftover):
                    os.remove(leftover)
            os.close(os.open(partial, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600))
            self.backup(partial)
            copy = sqlite3.connect(partial)
            try:
                sound = copy.execute("PRAGMA quick_check").fetchone()[0] == "ok" and copy.execute("PRAGMA user_version").fetchone()[0] == version
            finally:
                copy.close()
            if not sound:
                raise sqlite3.DatabaseError("the copy does not pass its check")
            os.replace(partial, path)
            for leftover in (partial + "-wal", partial + "-shm"):
                with contextlib.suppress(OSError):
                    os.remove(leftover)
        except (OSError, sqlite3.Error) as e:
            for leftover in (partial, partial + "-wal", partial + "-shm"):
                with contextlib.suppress(OSError):
                    os.remove(leftover)
            sys.exit("Cannot back up %s before upgrading its schema from version %d to %d (%s). Nothing was changed. "
                     "Free some disk space or fix the folder's permissions, then start again." % (self.path, version, target, e))
        sys.stderr.write("backed up %s (schema version %d) to %s before upgrading to schema version %d\n" % (self.path, version, path, target))

    def drop_old_upgrade_backups(self, now: float) -> list:
        """Delete the copies made before a schema upgrade once they are older than backup_keep_days; returns the paths deleted.
        Xoá các bản sao làm trước khi nâng lược đồ khi chúng cũ hơn backup_keep_days; trả về các đường dẫn đã xoá."""
        dropped = []
        for path in glob.glob(glob.escape(self.path) + ".schema-*.bak"):
            try:
                if now - os.path.getmtime(path) > self.backup_keep_days * 86400:
                    os.remove(path)
                    dropped.append(path)
            except OSError as e:
                sys.stderr.write("cannot delete the old upgrade backup %s: %s\n" % (path, e))
        for path in dropped:
            sys.stderr.write("deleted the upgrade backup %s, older than %d days\n" % (path, self.backup_keep_days))
        return dropped

    def compact(self) -> None:
        """Rewrite the file and empty its WAL, so no copy of a row written before stays in it.
        Viết lại file và làm rỗng WAL của nó, để không bản chép nào của dòng đã ghi trước đó còn nằm lại."""
        with self.lock:
            self.conn.execute("VACUUM")
            self.conn.execute("PRAGMA wal_checkpoint(TRUNCATE)")

    @contextlib.contextmanager
    def tx(self):
        """A write transaction; nested calls join the outer one.
        Một giao dịch ghi; gọi lồng nhau thì nhập vào giao dịch ngoài."""
        with self.lock:
            if self.depth:
                self.depth += 1
                try:
                    yield self.conn
                finally:
                    self.depth -= 1
                return
            self.conn.execute("BEGIN IMMEDIATE")
            self.depth = 1
            try:
                yield self.conn
            except BaseException:
                self.conn.execute("ROLLBACK")
                raise
            else:
                self.conn.execute("COMMIT")
            finally:
                self.depth = 0

    def rows(self, sql: str, args=()) -> list:
        with self.lock:
            return self.conn.execute(sql, args).fetchall()

    def get_meta(self, key: str) -> str:
        r = self.rows("SELECT value FROM meta WHERE key = ?", (key,))
        return r[0][0] if r else ""

    def backup(self, path: str) -> None:
        """Copy the database while the server runs; a plain file copy could catch a half-written WAL.
        Chép cơ sở dữ liệu khi máy chủ đang chạy; chép file thường có thể dính WAL đang ghi dở."""
        target = sqlite3.connect(path)
        try:
            with self.lock:
                self.conn.backup(target)
        finally:
            target.close()


_OPEN = {}
_OPEN_LOCK = threading.Lock()


def data_db() -> Database:
    """The numbers database in DATA_DIR, opened once; old JSON files there are moved in the first time.
    Cơ sở dữ liệu số liệu trong DATA_DIR, mở một lần; file JSON cũ ở đó được chuyển vào ở lần đầu."""
    with _OPEN_LOCK:
        if "data" not in _OPEN:
            db = Database(os.path.join(DATA_DIR, DATA_DB_NAME), DATA_STEPS, "NORMAL")
            migrate_data_json(db, DATA_DIR)
            _OPEN["data"] = db
        return _OPEN["data"]


def keys_db() -> Database:
    """The accounts database in KEYS_DIR, apart from the numbers so a backup of DATA_DIR carries no OTP secret.
    Cơ sở dữ liệu tài khoản trong KEYS_DIR, tách khỏi số liệu để bản sao lưu DATA_DIR không mang mã bí mật OTP."""
    with _OPEN_LOCK:
        if "keys" not in _OPEN:
            db = Database(os.path.join(KEYS_DIR, KEYS_DB_NAME), KEYS_STEPS, "FULL", backup_keep_days=KEYS_BACKUP_KEEP_DAYS, secure_delete=True)
            migrate_keys_json(db, KEYS_DIR)
            _OPEN["keys"] = db
        return _OPEN["keys"]


def dumps(v) -> str:
    return json.dumps(v, ensure_ascii=False, separators=(",", ":"))


def _load_json(path: str):
    try:
        with open(path, encoding="utf-8") as f:
            return json.load(f)
    except (OSError, ValueError, RecursionError) as e:
        sys.stderr.write("migrate: skipped %s (%s)\n" % (os.path.basename(path), e))
        return None


def _jsonl(path: str) -> list:
    out = []
    try:
        with open(path, encoding="utf-8") as f:
            for line in f:
                try:
                    d = json.loads(line)
                except ValueError:
                    continue
                if isinstance(d, dict):
                    out.append(d)
    except OSError as e:
        sys.stderr.write("migrate: skipped %s (%s)\n" % (os.path.basename(path), e))
    return out


def _move_to_legacy(folder: str, paths: list) -> None:
    legacy = os.path.join(folder, LEGACY_DIR_NAME)
    os.makedirs(legacy, mode=0o700, exist_ok=True)
    for p in paths:
        shutil.move(p, os.path.join(legacy, os.path.basename(p)))


def screen_row(k: str, v: dict) -> tuple:
    return (k, v.get("hash"), v.get("name"), v.get("owner", ""), v.get("kind", ""), v.get("expiresAt"), dumps(v))


def revoked_row(k: str, v: dict) -> tuple:
    return (k, v.get("name"), v.get("kind", ""), v.get("revokedAt"), dumps(v))


def account_row(k: str, v: dict) -> tuple:
    return (k, v.get("role", ""), v.get("secret", ""), v.get("createdAt"), v.get("createdBy"), v.get("lastLoginAt"), dumps(v))


def device_row(d: dict, seen_at: int) -> tuple:
    return (d["device"], str(d.get("account") or ""), str(d.get("name") or ""), seen_at, dumps(d))


def migrate_data_json(db: Database, folder: str) -> dict:
    """Move the old JSON files of DATA_DIR into the database once: rows already there win, broken files are skipped,
    the files go to legacy-json/. Returns how many rows of each kind were moved.
    Chuyển file JSON cũ trong DATA_DIR vào cơ sở dữ liệu một lần: dòng đã có thì giữ, file hỏng thì bỏ qua,
    file được dời sang legacy-json/. Trả về số dòng đã chuyển của từng loại."""
    names = ("identities.json", "history.jsonl", "tv.json", "tv-revoked.json", "locations.json", "team-csv.json")
    paths = [os.path.join(folder, n) for n in names if os.path.isfile(os.path.join(folder, n))]
    paths += sorted(glob.glob(os.path.join(folder, "device-*.json")) + glob.glob(os.path.join(folder, "audit-*.jsonl")))
    if not paths:
        return {}
    counts = {}
    with db.tx() as c:
        for p in paths:
            name = os.path.basename(p)
            if name == "identities.json":
                d = _load_json(p)
                for k, v in (d.items() if isinstance(d, dict) else []):
                    if isinstance(v, list) and len(v) == 2:
                        c.execute("INSERT OR IGNORE INTO identities VALUES (?, ?, ?)", (k, str(v[0] or ""), str(v[1] or "")))
                        counts["identities"] = counts.get("identities", 0) + 1
            elif name.startswith("device-"):
                d = _load_json(p)
                if isinstance(d, dict) and d.get("device") == name[:-5]:
                    c.execute("INSERT OR IGNORE INTO devices VALUES (?, ?, ?, ?, ?)", device_row(d, int(os.path.getmtime(p))))
                    counts["devices"] = counts.get("devices", 0) + 1
            elif name == "history.jsonl":
                for d in _jsonl(p):
                    if isinstance(d.get("at"), int) and isinstance(d.get("name"), str):
                        c.execute("INSERT INTO history (at, name, account, status, delegating) VALUES (?, ?, ?, ?, ?)",
                                  (d["at"], d["name"], d.get("account", ""), d.get("status"), dumps(d.get("delegating"))))
                        counts["history"] = counts.get("history", 0) + 1
            elif name in ("tv.json", "tv-revoked.json"):
                d = _load_json(p)
                table, row = ("screens", screen_row) if name == "tv.json" else ("revoked", revoked_row)
                for k, v in (d.items() if isinstance(d, dict) else []):
                    if isinstance(v, dict):
                        r = row(k, v)
                        c.execute("INSERT OR IGNORE INTO %s VALUES (%s)" % (table, ", ".join("?" * len(r))), r)
                        counts[table] = counts.get(table, 0) + 1
            elif name in ("locations.json", "team-csv.json"):
                d = _load_json(p)
                if isinstance(d, dict):
                    c.execute("INSERT OR IGNORE INTO documents VALUES (?, ?, ?)", (name[:-5], dumps(d), int(time.time() * 1000)))
                    counts["documents"] = counts.get("documents", 0) + 1
            elif name.startswith("audit-"):
                month = name[len("audit-"):-len(".jsonl")]
                for d in _jsonl(p):
                    c.execute("INSERT INTO audit (at, month, action, body) VALUES (?, ?, ?, ?)", (str(d.get("at", "")), month, d.get("action"), dumps(d)))
                    counts["audit"] = counts.get("audit", 0) + 1
        c.execute("INSERT OR REPLACE INTO meta VALUES ('migrated_from_json_at', ?)", (str(int(time.time())),))
        c.execute("INSERT OR REPLACE INTO meta VALUES ('migrated_counts', ?)", (dumps(counts),))
    _move_to_legacy(folder, paths)
    sys.stderr.write("migrated JSON files into %s: %s\n" % (db.path, dumps(counts)))
    return counts


def migrate_keys_json(db: Database, folder: str) -> int:
    """Move keys/accounts.json into the accounts database once, then to keys/legacy-json/.
    Chuyển keys/accounts.json vào cơ sở dữ liệu tài khoản một lần, rồi dời sang keys/legacy-json/."""
    path = os.path.join(folder, "accounts.json")
    if not os.path.isfile(path):
        return 0
    d = _load_json(path)
    d = d if isinstance(d, dict) else {}
    n = 0
    with db.tx() as c:
        for k, v in (d.get("accounts") or {}).items():
            if isinstance(v, dict) and v.get("role") and isinstance(v.get("secret"), str):
                c.execute("INSERT OR IGNORE INTO accounts VALUES (?, ?, ?, ?, ?, ?, ?)", account_row(k, v))
                n += 1
        for k in d.get("imported") or []:
            if isinstance(k, str):
                c.execute("INSERT OR IGNORE INTO imported VALUES (?)", (k,))
        c.execute("INSERT OR REPLACE INTO meta VALUES ('migrated_from_json_at', ?)", (str(int(time.time())),))
    _move_to_legacy(folder, [path])
    sys.stderr.write("migrated %d accounts into %s\n" % (n, db.path))
    return n


def drop_old_legacy_accounts(db: Database, folder: str, now: float) -> bool:
    """Delete keys/legacy-json/accounts.json once its accounts have been in the database for LEGACY_ACCOUNTS_KEEP_DAYS; True when deleted.
    Xoá keys/legacy-json/accounts.json khi tài khoản của nó đã nằm trong cơ sở dữ liệu được LEGACY_ACCOUNTS_KEEP_DAYS ngày; True khi đã xoá."""
    path = os.path.join(folder, LEGACY_DIR_NAME, "accounts.json")
    moved = db.get_meta("migrated_from_json_at")
    if not os.path.isfile(path) or not moved.isdigit() or now - int(moved) < LEGACY_ACCOUNTS_KEEP_DAYS * 86400:
        return False
    try:
        os.remove(path)
    except OSError as e:
        sys.stderr.write("cannot delete %s: %s\n" % (path, e))
        return False
    sys.stderr.write("deleted %s, the accounts before SQLite: they have been in the database for %d days\n" % (path, LEGACY_ACCOUNTS_KEEP_DAYS))
    return True


def export_json(out_dir: str) -> list:
    """Write the databases back as the old JSON files, to go back to a version before SQLite without losing data.
    Ghi cơ sở dữ liệu ngược ra file JSON cũ, để quay về bản trước SQLite mà không mất dữ liệu."""
    data, keys = data_db(), keys_db()
    os.makedirs(os.path.join(out_dir, "data"), mode=0o700, exist_ok=True)
    os.makedirs(os.path.join(out_dir, "keys"), mode=0o700, exist_ok=True)
    written = []

    def write(rel: str, text: str) -> None:
        path = os.path.join(out_dir, rel)
        with open(os.open(path, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600), "w", encoding="utf-8") as f:
            f.write(text)
        written.append(rel)

    from board import devices
    for device, seen_at, body in data.rows("SELECT device, seen_at, body FROM devices"):
        # the hour book lives in rows of its own since schema version 6: put it back into the record, as the old file had it
        # sổ giờ nằm ở các dòng riêng từ lược đồ phiên bản 6: đặt nó lại vào bản ghi, như file cũ đã có
        write("data/%s.json" % device, devices.whole_record(device, body))
        os.utime(os.path.join(out_dir, "data", device + ".json"), (seen_at, seen_at))
    write("data/identities.json", dumps({k: [a, n] for k, a, n in data.rows("SELECT device, account, name FROM identities")}))
    write("data/history.jsonl", "".join(dumps({"at": at, "name": n, "account": a, "status": s, "delegating": json.loads(g) if g else None}) + "\n"
                                        for at, n, a, s, g in data.rows("SELECT at, name, account, status, delegating FROM history ORDER BY id")))
    write("data/tv.json", dumps({k: json.loads(b) for k, b in data.rows("SELECT id, body FROM screens")}))
    write("data/tv-revoked.json", dumps({k: json.loads(b) for k, b in data.rows("SELECT hash, body FROM revoked")}))
    for name, body in data.rows("SELECT name, body FROM documents"):
        write("data/%s.json" % name, body)
    months = {}
    for month, body in data.rows("SELECT month, body FROM audit ORDER BY id"):
        months.setdefault(month, []).append(body + "\n")
    for month, lines in months.items():
        write("data/audit-%s.jsonl" % month, "".join(lines))
    write("keys/accounts.json", dumps({"accounts": {k: json.loads(b) for k, b in keys.rows("SELECT name, body FROM accounts")},
                                       "imported": [r[0] for r in keys.rows("SELECT name FROM imported ORDER BY name")]}))
    return written
