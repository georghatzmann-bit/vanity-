# VELOX 4 step E — Tempo, Hinweispunkte, Einweisung (phase 1: backend)

Contract for the UI work of phase 2. Structure rules stay in `docs/V4-ARCHITECTURE.md` (this adds one capability,
`app.hints`, owner `shell`, and the module `Probes` to `system.scan`; both are in `data/register.json`).

> **VELOX 4.1:** the seven-picture tour of this step is gone. The ONE introduction is **"Dein Plan"** (section 8 below,
> `core/Roadmap.ps1`, `ui/js/roadmap.js`, `GET/POST /api/roadmap`, capability `app.hints`). Wherever 4.0 text below says "tour",
> read section 8; `/api/tour`, `data/tour/` and `ui/js/tour.js` no longer exist.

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
  "naReasons": { "<tweak id>": "Nur für Laptops." },     // why a tweak is "na" on this PC (the UI patches its catalog with it)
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
               "seen": false, "dismissed": false,
               "covered": false } ],                             // 4.1: true = an open step of "Dein Plan" already says it (section 8); visible ones only, most important first
  "dismissed": [ "restart" ],                                    // ids hidden right now
  "first": { ...the top hint that is not covered... } | null,   // the card "Hier zuerst"
  "areas": { "start": { "count": 1, "unseen": 1, "badge": 1, "dot": true, "level": "important", "ids": ["restart"] }, "optimize": {...}, ... },
  "pages": { "doctor": { ...same... }, ... } }                   // dots on the tabs (only pages that have a hint)
```

`areas` always lists every hub of the register (`start, optimize, games, network, health, ki, undo, settings`), so the sidebar can
draw `dot` (an unseen visible hint) and `badge` (their count) without checking for missing keys; `level` is the worst severity of the
visible hints (colour of the dot).

* `POST /api/hints/seen { id }` or `{ area }` (also a page id) – the dot goes quiet, the card stays. Call it when the user opens the area/tab.
* `POST /api/hints/dismiss { id }` – hidden until the **finding itself changes** (new `fingerprint` brings it back). `games.new` also marks those games as known.
* `POST /api/hints/reset` – forget seen + dismissed. All three answer `{ ok, hints: <the new GET /api/hints body> }`.

### The introduction

There is no tour any more: "Dein Plan" (section 8) is the first-start introduction. Its state lives in the same file as the hints
(`hints-<real|sim>.json`, key `roadmap`), so `settings.json` stays untouched.

## 4. Files

`core/Probes.ps1` (probes, workers, cache, prefetch, memo, latency model) · `core/Scan.ps1` (`Invoke-VxScanJob`) · `core/Hints.ps1` · `core/Roadmap.ps1` ·
`core/System.ps1` (`Wait-VxPrefetch` + 5 reader hooks) · `core/Catalog.ps1` (faster import, `Get-VxTweakStatus -PsStates`) ·
`core/Jobs.ps1` (`partial` in the job DTO, `Update-VxHintsFromJob` after a finished job) · `core/Server.ps1` (one route line) ·
`data/hints/hints.json`, `data/roadmap/roadmap.json` · `tests/perf/*`, `tests/Perf.Tests.ps1`, `tests/Hints.Tests.ps1`, `tests/Roadmap.Tests.ps1`, `tests/fixtures/perf/*`.

## 5. Tests and budgets

* **Identity:** staged scan == committed golden files of the 3.x scan (desktop, laptop, desktop with changes; fixture catalog), and
  parallel == sequential == the old `Get-VxProfile` + `Update-VxStatuses` path with the real 474-tweak catalog.
* **Timing, robust on a loaded box:** (a) modelled waits at 1/5 scale, sequential and parallel run back to back: parallel <= 75 % of
  sequential, first result within the first half of the old total, hard hang guard 60 s; (b) CPU-only scan <= 25 x a fixed 1 M-iteration loop
  measured right before it (measured 12-14 x on the dev box under load). Absolute milliseconds are never asserted.
* Pieces: prefetch wait, memo wrapper (hit / different args / pipeline / error / wrong module), detect grouping + guards, fallbacks
  (no workers, lost result, cancel leaves no runspace), cache invalidation, latency model only without Windows, hints per source, dismiss/seen persistence,
  the roadmap data against the register, HTTP handlers.

## 6. Phase 2 (UI) - what was built

| plan item | what the UI does now |
|---|---|
| no full bootstrap after a scan | `app.js` `applyResultLocally` takes `profile`, `statuses` and `naReasons` from the scan result and patches `tweak.applicable / naReason`; `reloadCatalog()` is no longer called after a scan (UI test: the mock counts bootstraps) |
| progress from `job.partial` | `onScanUpdate` (app.js): the splash / chip say „Scan: 120 von 418“ once the hardware is read, the profile appears on Start as the hardware stage grows, the quick statuses are applied once (`stage = statuses`), the rest comes with the result |
| tweak list | `renderList().update()` repaints at most once per frame and only rows whose signature (status, applicable, pending, effective, reason) changed; the page's rail counts and head follow once per frame; rows use `content-visibility: auto` (tempo.css); the category rail already shows one category at a time and builds it in chunks |
| long tasks | `ui/js/perf.js` records `window.__veloxPerf` (longtask observer); the UI test visits 12 pages and the whole 470-row list and fails above 350 ms for one task (measured: <= 81 ms on the dev box, mock). Non-urgent work runs in `idle()` (the hints fetch) |
| intro | the first start of a window profile plays the long intro, later starts play the short one even when the setting says „Lang“ (`localStorage velox.introPlayed`); the app waits at most 1.4 s for the short one (VELOX 4.2: the intro is a rendered video - the first scan starts while it plays, its heavy result is applied after the motion); Einstellungen › Abspielen still plays the long one; the label of the setting says so |
| animations | `html.is-hidden` (window hidden) and `html.has-layer` (dialog / job overlay open) pause every endless animation of the page behind (tempo.css); the long covers' blurred backdrop is baked once on a 28 px canvas (`preBlur`, `gamekit.js`), the CSS blur is off then |
| polling | `pollJob` polls every 2 s while the window is hidden and at once when it comes back |
| hint dots | `hints.js` (`ctx.hints`): dots on the sidebar areas (`hints.areas[hub]`) and tabs (`hints.pages[page]`), coloured by level, number when more than one is unseen; opening a page marks its hints seen; refreshed after the first page, after every finished job and when the window returns |
| „Hier zuerst“ | card on Start (home.js hunk) from `hints.first`: one button to the owner page, „Weg damit“, „Alle Hinweise (n)“ |
| first-start introduction | 4.0: `tour.js`, a card beside the sidebar. **4.1: replaced by "Dein Plan"** (section 8) |

The register lists `ui/js/hints.js`, `roadmap.js` and `perf.js` as services; the UI calls only `api.hints*` / `api.roadmap*` (ui/js/api.js), the routes belong to `app.hints`.

## 7. What only real Windows can confirm

1. The real probes under Windows PowerShell 5.1 (they are the old code moved into functions): `perf.probes[].ms` of a cold and a repeat scan, `perf.timeouts = 0`, `perf.cache` = `hit` on the second scan and `miss` after switching XMP/EXPO or a GPU driver.
2. Worker runspaces on 5.1 (MTA) and the memo wrappers around `Get-NetAdapter`, `Get-NetAdapterAdvancedProperty`, `Get-NetAdapterBinding`, `Get-ScheduledTask`, `Get-DnsClientServerAddress`, `Get-MMAgent`:
   statuses of the 30 detect tweaks must equal a `VELOX_SCAN_SEQUENTIAL=1` scan (the tests prove this for the scheduling, not for the cmdlets).
3. `MSFT_MpComputerStatus` gives the same `defenderRealtime` as `Get-MpComputerStatus` (also with a third-party antivirus).
4. The SMBIOS fingerprint value (`HKLM\SYSTEM\CurrentControlSet\Services\mssmbios\Data`) is readable as the elevated process; if not the cache is simply off (`perf.cache = "off"`).
5. Real timings against the model: replace `tests/fixtures/perf/latency-windows-typical.json` with measured numbers.

## 8. "Dein Plan" — the ONE introduction (VELOX 4.1)

The owner's wish: when a new version starts for the first time, a good, not annoying tutorial that says what to do first and then what.
The 4.0 tour explained the menu; a new user needs an **order of things to do on this PC**. So the tour is replaced (nothing is doubled):
`core/Roadmap.ps1` builds a personal plan from the real findings, `ui/js/roadmap.js` draws it as a card on Start. The first-start wizard
(Einrichtungs-Assistent) does not list a second "what next" any more: its last page has one card, "Dein Plan".

### Rules

* **One plan per version.** The first start of a version newer than the stored one (`roadmap.version`) opens a cycle (`pending`); a fresh
  install is `kind: "fresh"`, a user who already did the wizard is `kind: "update"` (`fromVersion` = the version the wizard ran in, `""` for 3.x).
  The plan is **built** (`POST { action: "build" }`) when the first scan has results and nothing is in the way: after the intro, after the wizard,
  with the games already detected (their names are part of a step). Never modal, never blocking - it is a card on Start.
* **Steps come from findings, nothing else** (`data/roadmap/roadmap.json`, `Select-VxRoadmapSteps`), at most six, in a FIXED chain ordered by `weight`:
  reset foreign tweaks -> clean up -> optimise (package) -> games -> BIOS -> network; the PC-Doktor only when an area is really red (after the package).
  The idea: VELOX starts from a clean state (no old tweaks of other tools fighting with it), on a cleaned PC, and everything stays one click away from undo.

  | step | finding | done when | button |
  |---|---|---|---|
  | `detweak` 110 | the last read-only Fremd-Tweaks scan (`detweak-scan`, started by the UI before the plan is built when `foreignCount` is still unknown) found >= 1 foreign tweak - 0 or "never scanned" gives NO step (0: "Schon erledigt: Keine Fremd-Tweaks gefunden"). The text says why first and that VELOX only knows known foreign tweaks | none left, or a reset run (`detweak` job with `reset > 0`) after the plan was built | Fremd-Tweaks page, scan starts at once (its list is the preview) |
  | `cleanup` 105 | the scan's temp folder is >= 500 MB (`profile.tempMB`, text names the size) | a clean-up ran after the plan (`run-action`, or the clean-up part of a `plan-apply`, with at least one ok result) or the temp folder is small after a new scan | Aufräumen page (it scans and shows what would go) |
  | `package` 100 | >= 3 safe tweaks of the fitting package are still off (`Get-VxRecommendOpen`, the same count as the hint `recommend`) | fewer than 3 are left (wherever applied) | opens the preview of "PC optimieren" in place; on a desktop the text also names "Maximum" (only when that package exists) |
  | `doctor` 90 | the last PC-Doktor report grades an area *bad* | the area is not bad any more | PC-Doktor |
  | `bios` 70 | RAM profile off in the scan (XMP/EXPO) and/or open points of the last BIOS-Check | no open point left | BIOS-Check |
  | `games` 80 | detected games that are not boosted yet | the first three (all, when there are fewer) are boosted | Spiele |
  | `network` 50 | never tested, or the last test is >= 30 days old | a test newer than the plan exists | Netzwerk |

  "Schon erledigt" (a line) names what would have been a step but already is none (a package applied by the wizard, boosted games, a clean BIOS-Check).
* **A step ticks itself.** Every `GET` re-reads the findings; a step whose finding is gone is `done` (`doneAt`), wherever the user did it. A step is
  `todo | done | skipped`; "Doch machen" undoes a skip. When nothing is `todo` any more the plan is `done` and the card shows its closing words once
  (`state.closing`, only in the run of VELOX that completed it); `close` ends it. Nothing repeats after that; the "?" starts a new plan from today's findings.
* **User states** (all remembered): `later` (a slim bar: "Dein Plan - 1 von 4 erledigt - Als Nächstes: ..."), `hide` ("Nicht mehr zeigen", also for
  later versions: `neverShow`), `close`, `skip-step`, `unskip-step`, `dismiss-new`, `restart`. Esc inside the card folds it (= Später).
* **No doubling with "Hier zuerst".** A hint an open (or skipped) step covers (`kinds.<step>.hints`: `recommend`, `games.new`, `bios.*`, `net.old`, `doctor.*`)
  gets `covered: true` in `GET /api/hints`; `first` and the card leave it out. Hints no step speaks about (restart, update, `net.bad`) stay.
* **KI only words.** With a provider set up (never a guess: `defaultProvider`), the UI starts the job `roadmap-words { provider }` once per state of the
  findings: the provider layer (`Invoke-VxAiStructured`) gets the plan's facts and this PC's hardware (no names) and may only re-phrase the OPEN steps and the
  welcome line. Every text is validated (known step ids, 12-260 characters, no markdown, no `%`/FPS promise, every number from that step's own facts) and
  tied to the facts it was written for (`sig`): when the finding changes the rule text is back. A failed or unusable answer leaves the rule texts, is
  remembered (`wordsTried`, no retry loop) and nothing claims KI: the card says "Formuliert von <Anbieter>" only when AI text is really shown (`ai.used`).
* **"Neu in 4.1"** (`releases` in the data file): only for `kind: "update"`, only the newest release between the stored version and this one, only items
  whose feature exists (`requires`: `preset:<id>`, `job:<type>`), inside the same card, once (`dismiss-new`).

### `GET /api/roadmap`

```jsonc
{ "version": "4.1.0",
  "state": { "status": "pending|open|later|done|hidden", "offered": true, "kind": "fresh|update", "fromVersion": "4.0.0",
             "createdAt": "...", "neverShow": false, "closing": false },
  "title": "Dein Plan", "intro": "...",
  "steps": [ { "id": "package", "kind": "package", "title": "...", "text": "...", "cta": "Jetzt machen", "page": "presets",
               "action": "package|page", "state": "todo|done|skipped", "weight": 100, "ai": false, "doneAt": "", "evidence": { ... } } ],
  "progress": { "done": 1, "skipped": 0, "total": 4, "left": 3 },
  "already": [ "Dein Paket „Gaming“ ist schon angewendet." ],
  "whatsNew": { "title": "Neu in 4.1", "since": "4.1.0", "items": [ { "id", "title", "text", "page" } ] } | null,
  "outro": { "text": "Fragen? Frag VELOX ...", "cta": "Frag VELOX", "page": "assistant" },
  "closing": { "title": "Geschafft", "text": "...", "doneCount": 3 } | null,
  "ai": { "used": false, "provider": "", "providerName": "", "model": "", "at": "" },
  "wording": { "needed": false, "steps": [ "package", "games" ] } }
```

`offered` = the card is on Start (open, folded, or showing its closing words). `POST /api/roadmap { action, id? }` answers with the same body (400 on an
unknown action). `build` is idempotent. The test hook `VELOX_ROADMAP_VERSION` (environment) fakes the version in simulate mode only.

### Files and tests

`core/Roadmap.ps1` · `data/roadmap/roadmap.json` · `ui/js/roadmap.js` + `ui/css/roadmap.css` · `core/Hints.ps1` (`Get-VxRecommendOpen`, `covered`, the BIOS facts
`todoIds` / `games`) · register: capability `app.hints` (module `Roadmap`, route `/api/roadmap`, job `roadmap-words`, launcher `service:ui/js/roadmap.js`) ·
`tests/Roadmap.Tests.ps1` (cycle, steps from findings, ticking, states, covered, Neu-Karte, KI wording, HTTP) · `tests/ui/roadmap-tests.mjs` (+ `mock-roadmap.mjs`)
for the screen: appearance, ways out, the button, ticking, closing, no doubling, once per version, wizard order, "Neu in", KI wording, accessibility.
