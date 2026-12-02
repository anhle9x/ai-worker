[Tiếng Việt](BENCHMARK.vi.md) | English <!-- i18n-allow -->

# Benchmark

How many computers one board server carries, measured, what happens past that, and what to do when you need more. The numbers of the Python server alone come from [`tests/load/load_test.py`](../tests/load/load_test.py): run it on your own server to get yours. The numbers on Linux with the Go receiver come from tools outside the repository, named in that section.

## In short

| | Before (0.49.1) | After (0.50.0 and later) |
|---|---|---|
| Server work for one send, 300 computers | 79 ms | 0.5 ms |
| Server work for one send, 10,000 computers | (not measured, 1.3 s at 5,000) | 0.6 ms |
| Building the board, 10,000 computers | (not measured, 1.4 s at 5,000) | 164 ms, at most once every 2 s for each role when measured (every 0.5 s since 0.50.0, `VIEW_CACHE_SECONDS`) |
| 300 computers sending every 10 s, 30 boards open | Falls over: answers take 19–24 s, 20% of sends and 33% of reads cut off | p95 5 ms for a send, 43 ms for a read, 0 errors, 10% of one core |
| Sends per second it can take, 300 computers | about 12 | 400–600 |
| When more arrives than it can take | Every request waits until all of them time out | Sends and people not logged in get 503 with `Retry-After` at once; people logged in still get the board |

**One send no longer costs more as the number of computers grows.** Before, each send and each read of the board cleaned the last 8 days of every computer again, so the work grew with every computer added. Now each computer's last send is cleaned once and kept in memory.

**The default stays at 300 computers (`MAX_DEVICES`); it can be raised in `/etc/ai-worker.env`.** A computer is one row: a person with a laptop, a desktop and Codex counts as three, so 300 computers is about 100 to 150 people. The code carries far more: up to 10,000 computers it was measured on a Mac only (below), and the Python server alone, with no Go receiver, has not been measured on a Linux server yet; the Linux numbers further down are with the Go receiver. Which setup for which size: [INSTALL.md](INSTALL.md#which-setup-for-your-size).

## How it was measured

```bash
python3 tests/load/load_test.py --json load.json
```

```bash
python3 tests/load/load_test.py --scale 20,300,1000,3000,5000,10000
```

- The test starts the real server (`server/webhook.py`) on 127.0.0.1 in a temporary folder, in its own process, and talks to nothing else. It cannot be pointed at a real board.
- Each made-up computer sends what the plugin sends, in size and shape: 8 days of cost per hour, about 12 KB.
- Each open board reads `/data` every 10 seconds, as the page did when this was measured. Since 0.50.0 a board on screen asks every second (every 10 seconds in a background tab), so 30 open boards now ask ten times as often as in these runs; the build they share is still made at most once every `VIEW_CACHE_SECONDS`.
- **office** runs: 20, 50, 150 and 300 computers, each sending every 10 seconds (three times the most the plugin did when this was measured, which was every 30 seconds) or every 60 seconds (an ordinary day). Since 0.50.0 the plugin sends a second after its numbers or state change, at most once every 2 seconds, and since 0.50.15 only the hours that changed, so a busy computer now sends more often and less each time than in these runs. One open board for every ten computers.
- **stress** runs: a fixed number of clients send, or read, again as soon as they get an answer, to find the ceiling.
- **scale**: past 300 computers the server refuses a new computer over HTTP, so this calls the server's own code in the same process and times one send and one build of the board.
- Each made-up computer enrols with the shared key and sends with its own key afterwards, as the plugin does. The stress and ceiling runs lift the limit of sends per computer (`INGEST_BURST`, `INGEST_PER_SECOND`), so they measure the server and not that limit.
- p95 means 95% of requests finished within that time.

Machine: a Mac with an Apple M-series chip, 15 cores, Python 3.15, server and test on the same computer.

## Results before the change (0.49.1)

| Computers | Every 10 s | Every 60 s |
|---|---|---|
| 20 | p95 16 ms, CPU 3% | p95 17 ms, CPU 1% |
| 50 | p95 30 ms, CPU 11% | p95 29 ms, CPU 3% |
| 150 | p95 236 ms, CPU 67% | p95 77 ms, CPU 20% |
| 300 | falls over (see above), CPU 100% | p95 494 ms, CPU 67% |

The stress runs topped out at about 12 requests a second whether 4, 16 or 32 clients asked: one core was full.

| Computers | 300 | 1,000 | 3,000 | 5,000 |
|---|---|---|---|---|
| One send | 79 ms | 293 ms | 821 ms | 1,339 ms |
| One build of the board | 81 ms | 312 ms | 861 ms | 1,446 ms |

A profile at 300 computers put about 90% of the time in cleaning again data that had already been cleaned when it arrived.

## Results after the change

**office**, sends and reads, all with 0 errors and 0 late sends:

| Computers | Every 10 s: send p95 / read p95 / CPU | Every 60 s: send p95 / read p95 / CPU |
|---|---|---|
| 20 | 5 ms / 6 ms / 0.6% | 5 ms / 7 ms / 0.3% |
| 50 | 5 ms / 12 ms / 1.8% | 5 ms / 12 ms / 0.4% |
| 150 | 5 ms / 27 ms / 4.9% | 5 ms / 26 ms / 1.7% |
| 300 | 5 ms / 43 ms / 9.5% | 5 ms / 43 ms / 3.2% |

Server memory stayed between 42 and 64 MB.

**stress**, 300 computers known:

| Clients | Sends per second | p95 | Note |
|---|---|---|---|
| 4 | 629 | 12 ms | |
| 16 | 416 | 54 ms | |
| 32 | 429 | 101 ms | 34 of 13,000 got 503: the server was busy and said so |

Reads of the board ran at 2,700 to 6,000 a second, since every open board of one role now shares one build every 2 seconds (the setting when this was measured; 0.5 seconds now). The errors in those runs are the test's own: one Mac opening thousands of new connections a second runs out of local ports. The server returned no error.

**scale**, after the change and after the hours added up once and the rows kept per person:

| Computers | One send | First build of the board after the sends | Next builds | A read that finds the kept build |
|---|---|---|---|---|
| 20 | 0.63 ms | 1 ms | under 1 ms | under 0.01 ms |
| 300 | 0.58 ms | 8 ms | 4 ms | under 0.01 ms |
| 1,000 | 0.53 ms | 25 ms | 14 ms | under 0.01 ms |
| 3,000 | 0.61 ms | 69 ms | 47 ms | under 0.01 ms |
| 5,000 | 0.57 ms | 167 ms | 77 ms | under 0.01 ms |
| 10,000 | 0.63 ms | 241 ms | 164 ms | under 0.01 ms |

A send stays flat. The first build after many sends counts every person again; later builds count only the people who changed, plus the parts of the board every person shows in (the 24-hour chart of each row, the branches). At 10,000 computers the history round every 30 seconds takes about 31 ms and the daily count every 5 minutes about 250 ms, most of it writing the day's rows. The board is built at most once every `VIEW_CACHE_SECONDS` for each role, whatever the number of open boards: 2 seconds when this was measured, 0.5 by default now, and 5 with the Go receiver.

## Past 10,000 computers

Measured the same way (`--scale`), with `MAX_DEVICES` raised for the test:

| Computers | One send | Next builds of the board | Start (load and clean every computer) | Memory |
|---|---|---|---|---|
| 10,000 | 0.8 ms | 154 ms | 3.4 s | 1.5 GB |
| 30,000 | 0.7 ms | 596 ms | 11 s | 4.4 GB |
| 50,000 | 0.7 ms | 1.0 s | 19 s | 7.3 GB |
| 100,000 | 0.8 ms | 2.1 s | 40 s | 14.6 GB |

A send still costs the same. Memory does not: each computer's 8 days of hours kept as Python dicts take about 150 KB, so 100,000 computers need 14.6 GB and 40 seconds to start. This was the limit of the design at the time, not of a send. The table is that older measurement: since then each computer's hours are rows of their own in the database and a send carries only the hours that changed, and on Linux the Python server held the books of 100,000 computers with the machine at 6.4 GB in all ([On Linux, with the Go receiver](#on-linux-with-the-go-receiver)). The table has not been measured again on the Mac.

The ceiling of one server process (`--ceiling`, 8 load processes):

| What | Answers per second | Server CPU |
|---|---|---|
| `/health` alone, the HTTP layer with nothing behind it | over 4,500 | about 65% of one core |
| Sends of 12 KB | 650 to 810 | about 95% of one core |
| Sends with 112 clients at once | 3,400 answered, 19,000 told 503 | the server stayed up |

The `/health` number is held down by the test itself: the server speaks HTTP/1.0, so every request is a new connection, and one computer opening thousands a second runs out of local ports. Caddy in front of the server would meet the same thing on Linux: without connections kept open between Caddy and the server, a few hundred new connections a second already use up its ports for a while.

100,000 computers sending every 30 seconds is about 3,300 sends a second, and 40 MB a second at 12 KB each. That is about five processes like this one on this Mac, and more on a small Linux server. So 100,000 computers needed, in this order: a smaller send (only the hours that changed), a pace the server sets, a key per computer, the hours kept on disk with only the day totals in memory, connections kept open, and several processes that take sends. The first three are built, the hours are rows of their own in the database, and the optional Go receiver keeps the computers' connections open in front of Python; several processes that take sends are not. What was done and what is left: [What is next](#what-is-next).

## On Linux, with the Go receiver

Measured on 2026-11-23 on two rented Hetzner machines in one private network: the server (CPX32: 4 AMD vCPU, 8 GB, Ubuntu 26.04, Python 3.14) ran the Python server and the Go receiver ([RECEIVER.md](RECEIVER.md)); the load came from a second machine (CPX42: 8 vCPU, 16 GB). Each fake computer keeps a TLS connection open and sends `v: 2` every 2 seconds, or as often as the receiver asks; every send changes money (the worst case). The Python server holds 100,000 computers with an 8-day book (a 2.4 GB database). The tools are outside the repository: a load generator in Go and the measure of Python's writes alone.

| | 40,000 computers, 100 boards | 100,000 computers, 300 boards |
|---|---|---|
| Kept connected | 40,000 | about 49,500 (the rest told to come back: 503) |
| Gap the receiver asks between sends | 4 s | 5 s |
| Live numbers on a board, p99 | 1.5 s | 1.7 s |
| `/data`, p95 over the run | 0.9 s (most seconds 45 to 240 ms) | 0.6 s |
| CPU of the machine | 56% (receiver 1.2 cores, Python 0.97) | 67% (receiver 1.7, Python 0.93) |
| Memory used | 6.0 GB | 6.4 GB |
| Python behind (rows waiting over a minute) | at times | 35 to 75 s, on and off |

Python's writes alone, 100,000 computers, batches of 2,000 rows in the order of the computers' ids: 5,100 rows a second with no board reading, 1,650 with a board reading `/data` all the time. That is the limit left on such a machine; the live numbers do not wait for it.

Before the fixes of this round, the same machine let the receiver run out of memory at about 60,000 connections (killed by the kernel 13 times in ten minutes, as every computer connected again after each start), and at 40,000 computers the CPU was at 94% with live numbers at p99 3.1 s and `/data` at p95 4.2 s. What changed: the receiver keeps under a memory limit and a ceiling of connections, makes less garbage, and asks the computers to send less often when they are many; the board finds each person's branch through an index. After a `kill -9` of the receiver and then of Python at 40,000 computers, the money of every person matched the load generator to the micro-dollar (measured before these fixes; the write path did not change since).

Measured again on 2026-11-25 on the same kind of machines, with the plugin's real sends. As 0.50.13 sent them (`v: 1`, the whole book of 8 days each time) the receiver ran out of memory in under 30 seconds at 40,000 computers, and the computers falling back together were too many for Python; with the hard memory bounds of 0.50.14 it no longer died but took about 800 sends a second where the computers wanted about 20,000. With `v: 2` as the plugin of 0.50.15 sends it (the hours that changed, the whole book once an hour) and the receiver of 0.50.16 (it refuses on the memory really in use, not on the garbage Go keeps until it collects): every send taken before the `kill -9`, about 12,850 a second at p99 0.15 to 0.4 s; the receiver back to full speed about 2.5 minutes after its restart; refusals left only while Python was stopped; and right after the run the money of all 16,000 people matched what the computers held, to the micro-dollar, in Python and in the receiver.

The same run with Caddy 2.6 in front of Python on the same machine, set up as `server/aiworker.caddy` (TLS, compression, the log, the list of networks let in), the boards and the sends that fall back going through it: while nothing failed, the same as without it (every send taken, about 12,000 a second, live numbers p99 1.3 to 1.6 s). Memory rose to 7.0 to 7.4 GB of 7.7 (Caddy 0.2 to 0.5 GB), and after the `kill -9` of the receiver and of Python, Python wrote batches about 10 times slower with too little memory left to cache its database: the receiver's rows waited up to 10 minutes, so the board's tables and `/data` were that late, while the live numbers stayed on time. No money a server answered for was lost: the people whose server held less than the sends it took were 0. With Caddy on the same machine, 40,000 computers want 16 GB.

## What changed

- `DeviceCache` in `server/board/devices.py`: each computer's last send, cleaned once, kept in memory. The table is still the record: the cache is written together with it, loaded again when the server starts, and loaded again when another program such as `webhook.py --forget-device` changes the file (`PRAGMA data_version`).
- `hours_of` in `server/board/devices.py`: each computer's hours added up per local day once, when it is stored, and reused by the board, the history and the daily count instead of going through every hour of every computer each time. A local day is found by arithmetic, since the server's time zone is a fixed offset.
- `_person_row` in `server/board/devices.py`: each person's row of the board is kept until one of their computers sends or a moment that changes it comes: the next hour, the next local midnight, a computer going quiet, a connector's work going stale, a quota window resetting. A test compares kept rows with a fresh count across those moments.
- A send updates the rewind history of the person who sent only. The round every 30 seconds still looks at everyone, for computers that went quiet.
- `ViewCache` in `server/board/views.py`: the board is built at most once every `VIEW_CACHE_SECONDS` for each role (2 seconds when this was measured; 0.5 by default since 0.50.0, 5 with the Go receiver), and every board of that role gets the same bytes. A role never gets another role's build. A board on screen asks every second, so what it shows is at most that much older.
- `Load` and `Handler.shed` in `server/webhook.py`: past `BUSY_REQUESTS` (default 32) requests answered at once, a send or a request from someone not logged in gets 503 at once with a `Retry-After` of 30 to 90 seconds, spread at random so a crowd of computers does not come back in the same second. The plugin sends nothing before that time. People logged in, devices with their own key and `/health` are still answered, and the log says once a minute how many were turned away.

## What these numbers do not show

- **A Linux server, for Python alone.** The board runs on Linux; a small cloud server is slower than this Mac. Linux was measured only with the Go receiver in front ([On Linux, with the Go receiver](#on-linux-with-the-go-receiver)). Run the test on your server before trusting these numbers for your size.
- **One address for many computers.** The test gives each computer its own address. Sends are now limited per computer, not per address (`INGEST_BURST`, `INGEST_PER_SECOND`), so an office behind one public address no longer shares one limit; only new computers are still counted per address each day.
- **HTTPS and Caddy.** The test talks to the server directly, without TLS.
- **The test as the bottleneck.** The load comes from one Python process on the same computer. Past a few hundred requests a second the test, not the server, may be what tops out.

## Python, Rust or Go

The Python server was not rewritten. The measurements above show where the time went: cleaning the same data again and again, which a faster language would have done faster but still again and again. Fixed in Python, the server's own work for one send is about 0.5 ms. What is left is the HTTP layer of one Python process. Rust is memory-safe where C and C++ are not; Python already is. A rewrite would also give up what the server is built on: the standard library only, one command to install, code anyone in an IT team can read.

The signal to change was a sustained need above about 500 sends a second that more processes cannot meet, and even then only the part that takes sends, held to shared test data that proves it cleans exactly as the Python one does. That part now exists, and it is optional: the receiver in `receiver/` ([RECEIVER.md](RECEIVER.md)), written in Go for a single file to install, checked against Python by the shared sample in `tests/contract/ingest-v2/`. Python stays the record and still takes every send itself in an office.

## Why SQLite, not PostgreSQL

The board keeps its data in SQLite, in WAL mode (readers do not wait for the writer), with one connection that every write goes through in turn (`server/board/db.py`). It stays that way, for three reasons:

- **The database is not where the time goes.** The measurements above put the limit in the HTTP layer of one Python process. When there are many computers, the Go receiver takes their sends, answers at once and hands Python one batch at a time, written in one transaction ([RECEIVER.md](RECEIVER.md)), so SQLite sees a few large writes instead of many small ones.
- **PostgreSQL alone would not let the server grow sideways.** The server also keeps state in memory (each computer's cleaned record, login sessions, one lock per computer), so two servers side by side would need that redesigned first, whatever the database. The way to grow that exists is the split above: the receiver in front, Python behind, talking over HTTP with numbered batches that are never written twice. The two run on one machine today; moving the receiver to a machine of its own is planned as a change of DNS but has not been tried.
- **It keeps the server small to run.** Python comes with SQLite, so `install.sh` is one command with nothing else to install, and a backup is a copy of a file ([OPERATIONS.md](OPERATIONS.md)). PostgreSQL adds a service to install, secure, back up and upgrade, a library from outside the standard library, and a second database every release has to be tested on.

What would change this: an organisation that must keep its data in a central database, or needs two servers in front of one database. If that is you, open an issue with your size and your requirement.

## What is next

1. **Measure on Linux**: done with the Go receiver ([On Linux, with the Go receiver](#on-linux-with-the-go-receiver)); through Caddy with TLS too (2026-11-25).
2. **A board page per branch** for large teams, instead of every person in one answer: done (`/data?scope=`, [RECEIVER.md](RECEIVER.md#rows-and-scopes)).
3. **Raise `MAX_DEVICES`**: it can be set in `/etc/ai-worker.env`; the default stays 300 until Python alone is measured on Linux.
4. **Past one process**, for organisations of 100,000 computers and more: several processes that take sends feeding one that serves people. Built and measured so far: a smaller send from the plugin (only the hours that changed, 0.50.15), a pace the server sets, a key per computer, and one Go receiver in front of Python ([On Linux, with the Go receiver](#on-linux-with-the-go-receiver)).
