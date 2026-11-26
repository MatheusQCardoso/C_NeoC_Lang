# NeoC Standard Library (`neo::*`)

All 30 bundled standard library modules live under `stdlib/neo/` and are imported with:

```nc
include <neo::name>
```

Modules are resolved automatically in this order:
1. `$NEOC_HOME/stdlib/`
2. `<neoc_exe_dir>/../share/neoc/stdlib/`
3. `<neoc_exe_dir>/../stdlib/`
4. `./stdlib/`

Every public function and method in `stdlib/neo/*.nc` also carries inline `///` docstrings.

## Memory & Collections

| Module | Include | Summary |
| --- | --- | --- |
| [`neo::arena`](./arena.md) | `include <neo::arena>` | 8-byte-aligned bump arena allocator |
| [`neo::mem`](./mem.md) | `include <neo::mem>` | Typed generic copy, move, zero, fill, compare, swap |
| [`neo::list`](./list.md) | `include <neo::list>` | Generic dynamic list (heap or arena) with functional ops |
| [`neo::collections`](./collections.md) | `include <neo::collections>` | Generic `Stack<T>`, ring-buffer `Queue<T>`, and `Set<T>` |
| [`neo::sort`](./sort.md) | `include <neo::sort>` | Generic sorting, search bounds, deduplication, comparators |
| [`neo::iter`](./iter.md) | `include <neo::iter>` | `map`, `filter`, `reduce`, and queries for slices, arrays, and maps |

## I/O, Filesystem & System

| Module | Include | Summary |
| --- | --- | --- |
| [`neo::fs`](./fs.md) | `include <neo::fs>` | File handles and filesystem operations |
| [`neo::io`](./io.md) | `include <neo::io>` | Stream read/write helpers and buffered `BufWriter` |
| [`neo::path`](./path.md) | `include <neo::path>` | POSIX/Win32 path splitting, joining, and normalization |
| [`neo::env`](./env.md) | `include <neo::env>` | Cross-platform environment variable access |
| [`neo::os`](./os.md) | `include <neo::os>` | Working directory, temp dir, PID, sleep, shell exec, platform |
| [`neo::process`](./process.md) | `include <neo::process>` | Shell-free process spawn, run, and stdout capture |
| [`neo::console`](./console.md) | `include <neo::console>` | TTY detection, ANSI colors/styles, screen clear, prompts |
| [`neo::cli`](./cli.md) | `include <neo::cli>` | Declarative CLI flag, option, and positional argument parser |

## Time & Date

| Module | Include | Summary |
| --- | --- | --- |
| [`neo::time`](./time.md) | `include <neo::time>` | Value-returning Unix and monotonic clock helpers |
| [`neo::datetime`](./datetime.md) | `include <neo::datetime>` | Civil calendar dates, epoch conversion, and ISO-8601 |

## Networking

| Module | Include | Summary |
| --- | --- | --- |
| [`neo::net`](./net.md) | `include <neo::net>` | Portable POSIX/Win32 TCP and UDP sockets |
| [`neo::http`](./http.md) | `include <neo::http>` | HTTP/1.1 URL/request/response parser, builder, client, server helpers |

## Data Formats, Text & Encoding

| Module | Include | Summary |
| --- | --- | --- |
| [`neo::csv`](./csv.md) | `include <neo::csv>` | RFC 4180 CSV parser and formatter |
| [`neo::json`](./json.md) | `include <neo::json>` | RFC 8259 recursive-descent JSON parser and serializer |
| [`neo::regex`](./regex.md) | `include <neo::regex>` | Linear-time Thompson NFA regular expressions |
| [`neo::encoding`](./encoding.md) | `include <neo::encoding>` | Hex, Base64, Base64URL, and URL percent-encoding |
| [`neo::hash`](./hash.md) | `include <neo::hash>` | FNV-1a, DJB2, CRC-32, SHA-256, HMAC-SHA256, constant-time compare |
| [`neo::uuid`](./uuid.md) | `include <neo::uuid>` | UUID v4 and time-ordered RFC 9562 UUID v7 |

## Math, Random & SIMD

| Module | Include | Summary |
| --- | --- | --- |
| [`neo::math`](./math.md) | `include <neo::math>` | Scalar constants/helpers, integer math, and `Complex` arithmetic |
| [`neo::random`](./random.md) | `include <neo::random>` | `xoshiro256**` PRNG with OS seeding and Fisher-Yates shuffle |
| [`neo::vec`](./vec.md) | `include <neo::vec>` | 2D (`Vec2`) and 3D (`Vec3`) vector arithmetic |
| [`neo::simd`](./simd.md) | `include <neo::simd>` | Portable 4-lane `f32x4` vector helpers |

## Concurrency

| Module | Include | Summary |
| --- | --- | --- |
| [`neo::thread`](./thread.md) | `include <neo::thread>` | OS thread spawning and joining |
| [`neo::sync`](./sync.md) | `include <neo::sync>` | Guard-based `Mutex<T>` synchronization |
