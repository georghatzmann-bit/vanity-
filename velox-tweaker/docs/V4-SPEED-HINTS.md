# VELOX 4 step E — Tempo, Hinweispunkte, Einweisung (phase 1: backend)

Contract for the UI work of phase 2. Structure rules stay in `docs/V4-ARCHITECTURE.md` (this adds one capability,
`app.hints`, owner `shell`, and the module `Probes` to `system.scan`; both are in `data/register.json`).

## 1. What was measured, what was slow, what changed

### Method (reproducible)

| tool | what it measures |
|---|---|
| `pwsh tests/perf/Measure-Scan.ps1 [-Runs 3] [-Latency typical] [-LatencyScale 1] [-Sequential] [-Out f.json]` | core load, context + catalog load, the scan job cold and repeat, in-process, simulate mode. Prints `result.perf` (stage times, per-probe ms, worker). On a Windows PC read `result.perf` of the scan job (`GET /api/jobs/<id>`) instead. |
| `node tests/perf/measure-startup.mjs [--runs 3] [--latency typical] [--sequential] [--out f.json]` | the real server (`Velox.ps1 -Simulate -NoBrowser`) from outside: time to `VELOX_READY`, `GET /api/bootstrap` (ms + bytes), `POST /api/jobs scan`, polling like the UI: first progress, first `partial`, done. |
| `tests/perf/baseline-before.json`, `baseline-after.json` | the numbers below (median of 3), host noted in the file. |
| `tests/Perf.Tests.ps1` (group `perf`) | identity of the result, cache, partial results, timing budgets (relative, see §5). |

The Linux sandbox has no CIM, no processes to start, no registry: it only measures the CPU work of the code. What a
real Windows PC pays is **modelled** by `tests/fixtures/perf/latency-windows-typical.json` (estimates from reading the
code, NOT measurements – the file says so). The same scheduler code runs in both; `-Latency typical` injects the
modelled waits into the simulated probes. A Windows tester replaces the model with real numbers from `result.perf.probes[].ms`.

### Numbers (Linux sandbox, load average 4-10 on 4 cores, so noisy; same-block comparisons only)

| | before (3.x code) | after |
|---|---|---|
| **Modelled Windows scan, cold**, 1.0 x model | 25.1 s (every read one after the other) | **6.8 s**, first result **0.96 s** |
| **Modelled Windows scan, repeat** (hardware cache hit) | 23.2 s | **4.8-5.0 s**, first result **0.3-0.5 s** |
| Scan in the Testmodus (CPU only, no waits), in-process, repeat, min of 18 | 0.55 s | 0.50-0.51 s (same work, now one catalog pass) |
| Catalog import on Windows (JSON + defaults; `ctx.Windows=true` in-process) | ~1.3 s | **~0.28 s** (no Add-Member per tweak, no simulated-registry seed) |
| Server start to `VELOX_READY` (Linux sim, includes the seed that Windows no longer builds) | 2.7 s | 3.2 s (+ 4 new core files from other steps; noise) |
| `GET /api/bootstrap` (427 KB, 474 tweaks) | 0.53 s | 0.55-0.7 s (unchanged – see §6) |

The scan target "**< 3 s first usable result**" is met in the model with margin (hardware stage 0.34-1.6 s cold,
0.3-0.6 s with cache); the "full scan well under the current time" is 25 s -> ~7 s cold / ~5 s repeat in the model.
The test enforces the *shape* (parallel <= 75 % of sequential, first result <= half of the old total, same box,
back to back), never an absolute number – see §5.

### What is slow on a real Windows PC (code reading) and what was done

| cost (Windows PowerShell 5.1) | where | now |
|---|---|---|
| ~14 sequential CIM queries (`Get-VxCim`: first one loads the CimCmdlets, each 50-500 ms; storage and net classes are the slowest) | `Get-VxRealProfile` | one probe per query (`core/Probes.ps1`), run on 2-3 worker runspaces; hardware facts (CPU, GPU, RAM, board, disks, chassis, firmware) cached with a registry fingerprint |
| `Add-Type` of the display P/Invoke = `csc.exe` start, 0.5-1.5 s (and a second one for the firmware type in the BIOS code) | `Get-VxDisplayInfo` | ONE compile (`VeloxNative.ScanNative`: display + firmware) inside a worker, off the critical path |
| `Get-MpComputerStatus` (module load) 1-2 s | security block | reads the CIM class the cmdlet wraps (`MSFT_MpComputerStatus`), cmdlet only as fallback; same property |
| `Get-AppxPackage -AllUsers` 2-6 s, `bcdedit /enum`, `powercfg /qh` (processes) | first `appx` / `bcd` / power read | **prefetch** on a worker at scan start; the System.ps1 readers wait for it (`Wait-VxPrefetch`) |
| 30 catalog `detect` scripts (`Get-NetAdapter` 13x, `Get-NetAdapterAdvancedProperty` 7x, `Get-ScheduledTask` 4x, `Get-DnsClientServerAddress` 4x, `Get-MMAgent` 3x, ...) run one after the other in the job runspace: the biggest block (10-20 s) | `Get-VxPsState` -> `Update-VxStatuses` | split into groups, run on the workers, with **memoised read-only cmdlets** (same call once per worker instead of 13x); results go into `Get-VxTweakStatus -PsStates` |
| quick temp-folder walk (up to 3 s) | `Get-VxQuickFolderMB` | on a worker |
| 15 sequential steps = one progress bar that crawls | scan job | stages + `job.partial` |
| catalog import: `Add-Member` x4 per tweak, simulated-registry seed index | `Import-VxCatalog` | `PSNoteProperty` directly; seed only when `ctx.Windows` is false |

Fail-safe: no worker can start (e.g. policy) -> the executor falls back to **sequential in-process** and records `perf.note`;
a worker result that does not arrive within its timeout is computed in-process (`perf.timeouts`); `Params.mode = 'sequential'`
or the environment variable `VELOX_SCAN_SEQUENTIAL=1` switches parallelism off; `Params.fresh = true` ignores the cache.
In the Testmodus on Linux without a latency model the scan is sequential (nothing to hide, workers would only cost start-up time).

## 2. The scan job (existing job type `scan`, same result + `perf`)

`POST /api/jobs { type: "scan", params: { mode?: "parallel"|"sequential", fresh?: bool, workers?: 1-6 } }` – the UI sends `{}`.

Result (unchanged `profile` and `statuses`, proved byte-identical against the 3.x output by `tests/fixtures/perf/golden-scan-*.json`):

```jsonc
{ "profile": {...}, "statuses": { "<tweak id>": "applied|default|custom|partial|na|unknown" },
  "perf": { "mode": "parallel|sequential", "workers": 3, "cache": "hit|miss|off",
            "totalMs": 5034, "firstResultMs": 510, "timeouts": 0, "note": "",
            "stagesMs": { "hardware": 601, "statusesFast": 2190, "details": 2481, "statusesSlow": 4964 },   // cumulative ms since start
            "probes": [ { "id": "cpu", "ms": 120, "worker": "w2", "cached": false }, ... ] },
  "durationMs": 5040 }
```

### `job.partial` – results while the scan runs (`GET /api/jobs/<id>`; field `partial`, `null` for other jobs)

```jsonc
"partial": { "seq": 12,                     // +1 per publication; render only when it grew
             "stage": "hardware|statuses|details|done",
             "atMs": 510,                   // since the scan started
             "hardwareCached": true,        // the slow-changing facts came from the cache
             "profile": { ...same shape as result.profile, fields not read yet are null / empty },
             "statuses": { "<id>": "..." }, // ONLY the tweaks decided so far (the rest keeps its old value in state)
             "done": 120, "total": 418, "pending": 298 }
```

Stages: `hardware` (once per probe: os, cpu, gpu, ram, board, disks, chassis, then gaming flags + autostart count) -> `statuses`
(all tweaks that need nothing slow, ~85 %) -> `details` (display, security, network, power plan, firmware, temp) -> `done`
(after the app-list tweaks and the tweaks with detect scripts; `pending` = 0). Each `partial` is a copy that never changes
afterwards. `state.profile` (GET /api/state) follows the partial profile during the scan.
Existing `progress` / `step` stay and rise monotonically (0.03 -> 1).

### Hardware cache

`<data root>\scan-cache-<real|sim>.json`: `{ version, fingerprint, savedAt, probes: { cpu, gpu, ram, board, disks, chassis, firmware } }`.
The fingerprint (registry only, a few ms): VELOX version, cache version, Windows build + UBR + edition, a hash of the **SMBIOS table**
(BIOS version, board, memory modules **with their configured speed** – an XMP/EXPO change is a new fingerprint), BIOS strings,
CPU name, GPU adapter + driver version, the disk device list, the memory map. A mismatch, a file older than 30 days or a broken file =
everything is read again. Always re-read (never cached): Windows build/uptime (`os`), VBS/HVCI, Defender, display, network, temp, power plan.

## 3. Hints: "Hier zuerst" and the dots

A hint exists **only while a real finding says so**; nothing is invented, no scan is started to make one.

| id | comes from | area / page | severity (priority) | goes away when |
|---|---|---|---|---|
| `restart` | `state.needs` (reboot / logoff / explorer) | `start` / `overview` | important (80) | the flag is cleared (new boot) |
| `doctor.<areaId>` (max 3) | last PC-Doktor report: areas graded bad / warn (`doctor.bad` critical 90, `doctor.warn` important 60) | `health` / `doctor` | critical / important | the area is good again or the report is older than 90 days |
| `update` | the `velox` area of the same report: `newer = true` | `health` / `doctor` | important (70) | the version is current |
| `bios.high` / `bios.open` | last `bios-scan` / `bios-recheck` result (remembered by `Update-VxHintsFromJob`): points needed by the user's games / open points | `health` / `bios` | important (65 / 55) | todo = 0 |
| `games.new` | `games-detect` results: games not seen before (the first detection is only the baseline) | `games` / `games` | info (40) | dismissed (the games are then "known") |
| `net.bad` / `net.old` | newest entry of the network history: verdict tone bad/warn, or older than 30 days | `network` / `network` | important (58) / info (30) | a newer good test |
| `recommend` | after a scan: tweaks of the chosen package (setup goal, else „Sicherer Boost“), risk `safe`, status `default`, >= 3 | `optimize` / `tweaks` | info (45) | fewer than 3 are left |

Texts, weights, areas and pages live in `data/hints/hints.json` (German, plain, checked against the register by the tests).

### Routes (all with `X-Velox-Token`, owner capability `app.hints`)

`GET /api/hints`:

```jsonc
{ "generatedAt": "...",
  "hints": [ { "id": "doctor.drivers", "kind": "doctor.bad", "severity": "critical|important|info", "priority": 90,
               "area": "health", "page": "doctor", "title": "...", "text": "...", "cta": "Ansehen",
               "fingerprint": "bad|...", "evidence": { "source": "doctor", "grade": "bad", "scanned": "...", "ageHours": 3.5 },
               "seen": false, "dismissed": false } ],            // visible ones only, most important first
  "dismissed": [ "restart" ],                                    // ids hidden right now
  "first": { ...the top hint... } | null,                        // the card "Hier zuerst"
  "areas": { "start": { "count": 1, "unseen": 1, "badge": 1, "dot": true, "level": "important", "ids": ["restart"] }, "optimize": {...}, ... },
  "pages": { "doctor": { ...same... }, ... },                    // dots on the tabs (only pages that have a hint)
  "tour": { "done": false, "skipped": false, "step": 0, "at": "", "offered": true } }
```

`areas` always lists every hub of the register (`start, optimize, games, network, health, ki, undo, settings`), so the sidebar can
draw `dot` (an unseen visible hint) and `badge` (their count) without checking for missing keys; `level` is the worst severity of the
visible hints (colour of the dot).

* `POST /api/hints/seen { id }` or `{ area }` (also a page id) – the dot goes quiet, the card stays. Call it when the user opens the area/tab.
* `POST /api/hints/dismiss { id }` – hidden until the **finding itself changes** (new `fingerprint` brings it back). `games.new` also marks those games as known.
* `POST /api/hints/reset` – forget seen + dismissed. All three answer `{ ok, hints: <the new GET /api/hints body> }`.

### Tour – `data/tour/tour.json`

`GET /api/tour` -> `{ skippable, steps: [ { id, area, title, text } x7 ], state: { done, skipped, step, at, offered } }`.
Steps (area key = hub id of the register): `start`, `optimize`, `games`, `network`, `health`, `undo`, `ai` (area `ki`). The first step
explains the one „Erweitert“ switch and the dots. `POST /api/tour { action: "step", step: n | "skip" | "done" | "reset" }` -> the same body.
`offered` = not done and not skipped: show it once at first start (after the setup overlay, never forced); the „?“ in the header calls `reset` and opens it again.
State is stored in `hints-<real|sim>.json` (not in settings, so settings.json is untouched).

## 4. Files

`core/Probes.ps1` (probes, workers, cache, prefetch, memo, latency model) · `core/Scan.ps1` (`Invoke-VxScanJob`) · `core/Hints.ps1` ·
`core/System.ps1` (`Wait-VxPrefetch` + 5 reader hooks) · `core/Catalog.ps1` (faster import, `Get-VxTweakStatus -PsStates`) ·
`core/Jobs.ps1` (`partial` in the job DTO, `Update-VxHintsFromJob` after a finished job) · `core/Server.ps1` (one route line) ·
`data/hints/hints.json`, `data/tour/tour.json` · `tests/perf/*`, `tests/Perf.Tests.ps1`, `tests/Hints.Tests.ps1`, `tests/fixtures/perf/*`.

## 5. Tests and budgets

* **Identity:** staged scan == committed golden files of the 3.x scan (desktop, laptop, desktop with changes; fixture catalog), and
  parallel == sequential == the old `Get-VxProfile` + `Update-VxStatuses` path with the real 474-tweak catalog.
* **Timing, robust on a loaded box:** (a) modelled waits at 1/5 scale, sequential and parallel run back to back: parallel <= 75 % of
  sequential, first result within the first half of the old total, hard hang guard 60 s; (b) CPU-only scan <= 25 x a fixed 1 M-iteration loop
  measured right before it (measured 12-14 x on the dev box under load). Absolute milliseconds are never asserted.
* Pieces: prefetch wait, memo wrapper (hit / different args / pipeline / error / wrong module), detect grouping + guards, fallbacks
  (no workers, lost result, cancel leaves no runspace), cache invalidation, latency model only without Windows, hints per source, dismiss/seen persistence,
  tour data against the register, HTTP handlers.

## 6. Phase-2 plan (UI; read from `ui/**`, nothing edited)

Performance problems seen by reading the UI:

1. **A full `/api/bootstrap` after every scan** (`app.js` `initialScan` and the `follow(..)` branch call `reloadCatalog()`): 427 KB, 474 tweak DTOs, and on
   Windows PowerShell 5.1 `ConvertTo-Json` of that is the slowest single response (seconds). The scan result already carries `profile` + `statuses`
   (`app.js` applies them at line ~1000). Plan: after `scan` only call `refreshState()` (small `/api/state`); keep `reloadCatalog()` for catalog changes. Also
   serve the tweak list once and cache it per `catalog generation` (backend follow-up: cache the serialized `tweaks` string, ask me).
2. **Use `job.partial`**: render the hardware cards / PC-Score head from `partial.profile` as soon as `seq` grows, instead of the splash waiting for `done`;
   fill statuses progressively (`partial.statuses`) and show a thin „x von y geprüft“ line from `done/total` – no new spinner.
3. **Tweak list (470 rows)**: `tweakrow.js` already builds in chunks (30 first, 80 per frame) – good; keep, but (a) turn the list into a virtual/lazy
   list for the collapsed categories (build rows when a category opens), (b) the enter animation touches `el.style.setProperty('--i')` per row – cap at the
   18 rows that are visible (already), (c) `update()` loops all rows on every `statuses` event: debounce to one frame and only update rows whose status changed.
4. **Long tasks on page build**: pages mount synchronously (doctor 688 lines, lab 894, tuner 721): build above-the-fold first, `requestIdleCallback` the rest
   (charts, history lists). Measure with a `PerformanceObserver('longtask')` in the UI test (`tests/ui`) and fail the test above 120 ms per page.
5. **Splash / intro timing** (`splash.js`): the long intro plays on every launch (`introMode: 'long'`) and `whenCalm()` delays the first render; with the
   cached scan the first page can be ready in < 1 s, so default the intro to `short` after the first run (keep the setting) and never hold the UI for it.
6. **Animations**: 22 `infinite` CSS animations; the ones that run while a page is idle (`shimmer` gradients with `background-size: 250 %` on large cards,
   `radar-sweep` conic-gradient, `.switch[aria-busy]` pulse) repaint every frame – restrict to `transform/opacity`, pause under `.is-busy` overlays and when
   `document.hidden`; `games.css` blurs full-size covers with `filter: blur(18px)` per card (expensive on 125-150 % scaling) – pre-blur once into a small canvas/thumb.
   Respect `data-motion="reduced|off"` everywhere (already used by the newer CSS).
7. **Polling** (`pollJob`): keep one poll per job at ~250 ms and stop polling while `document.hidden`; the heartbeat BroadcastChannel in `api.js` is fine.

Hints and tour UI (inside the architect's page map, nothing new to navigate):

* Sidebar (`renderNav`): per hub draw a dot from `hints.areas[hub.id].dot` (colour by `level`: critical = `--err`, important = `--accent`, info = muted) and a
  number badge when `badge > 1`; on tabs (`renderHubBar`) from `hints.pages[page.id]`. Fetch `GET /api/hints` after bootstrap, after every job that ends, and on `visibilitychange`.
  Opening an area/tab calls `POST /api/hints/seen { area }`. Respect `prefers-reduced-motion` (no pulsing dot).
* **„Hier zuerst“ card** on Start (`overview`): `hints.first` with title, text, one button (`cta` -> `navigate(page)`), a small „Weg damit“ (`dismiss`) and a link „Alle Hinweise (n)“
  opening a list of `hints.hints`. No card when `first` is null.
* **Tour**: a skippable overlay (Esc = skip) after the setup overlay, only when `tour.state.offered`; one step at a time, highlights the sidebar item of `step.area`,
  „Weiter / Überspringen“, remember `step` with `POST /api/tour`; the „?“ in the header (settings page also) calls `reset` and opens it. Words: „Erweitert“, „Rückgängig“.

## 7. What only real Windows can confirm

1. The real probes under Windows PowerShell 5.1 (they are the old code moved into functions): `perf.probes[].ms` of a cold and a repeat scan, `perf.timeouts = 0`, `perf.cache` = `hit` on the second scan and `miss` after switching XMP/EXPO or a GPU driver.
2. Worker runspaces on 5.1 (MTA) and the memo wrappers around `Get-NetAdapter`, `Get-NetAdapterAdvancedProperty`, `Get-NetAdapterBinding`, `Get-ScheduledTask`, `Get-DnsClientServerAddress`, `Get-MMAgent`:
   statuses of the 30 detect tweaks must equal a `VELOX_SCAN_SEQUENTIAL=1` scan (the tests prove this for the scheduling, not for the cmdlets).
3. `MSFT_MpComputerStatus` gives the same `defenderRealtime` as `Get-MpComputerStatus` (also with a third-party antivirus).
4. The SMBIOS fingerprint value (`HKLM\SYSTEM\CurrentControlSet\Services\mssmbios\Data`) is readable as the elevated process; if not the cache is simply off (`perf.cache = "off"`).
5. Real timings against the model: replace `tests/fixtures/perf/latency-windows-typical.json` with measured numbers.
