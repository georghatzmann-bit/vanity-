# VELOX 4 — Structure contract ("jede Funktion nur einmal")

**Binding for every agent that works on VELOX 4.** `docs/ARCHITECTURE.md` stays the contract for everything it
describes (PowerShell 5.1 rules, catalog schema, journal, API security, design system, native host). This file
decides the things VELOX 3 left open and that made the app grow sideways: **who owns a capability, where it lives
in the UI, and how a change reaches the PC.** Where the two files disagree about navigation, pages, Einfach/Profi
or the way tweaks are applied, **this file wins** (ARCHITECTURE.md §7e "Navigation", §7f and the "Pages" list of
§10 describe VELOX 3).

Why: the owner looked at 3.0.0 and found the same job reachable through many parallel features — seven ways to
choose tweaks, four to improve a game, three places for network tests, four undo places. The cure is structural,
and it is enforced by tests, so it cannot grow back.

---

## 1. The six rules

1. **One owner.** Every capability has exactly ONE backend module and exactly ONE page that owns it
   (`data/register.json`). Other places may **link** to it, **launch** it through its shared service, or show a
   **summary** — and only if the register names them. They never get controls of their own for it.
2. **One interface, no global mode.** There is no Einfach/Profi any more. Every area opens **simple** (the few
   things most people need, plain words). Deeper controls sit **in place** behind the area's one **"Erweitert"**
   switch. Never a second navigation, never a "this is a Profi page" screen, never a mode setting to explain (§3).
3. **One short sidebar.** At most 7 areas plus Einstellungen at the foot — the same list for everyone. Everything
   else is a tab inside an area (§3).
4. **One way to change tweaks.** Whoever decides *what* should change builds a **plan object** and hands it to the
   **Plan-Motor** (§4): preview → restore point → apply → verify → report → undo. Pages do not start `apply`,
   `revert` or `restore` jobs.
5. **One undo.** The list of what VELOX changed, with "Rückgängig", exists once (Rückgängig › Verlauf). A
   confirmation (toast, result card) may offer "Rückgängig" for exactly the run it just made — through the same
   service.
6. **Register first.** A new job type, route, page, core module or catalog category is entered in
   `data/register.json` **before** the code is written. The tests of §6 fail otherwise.

Everything from the v2 context still holds: PowerShell 5.1 only, strict CSP, every system change journalled and
revertible, a simulate path with fixtures for every feature, honest UI (no promised FPS, no invented numbers).

---

## 2. The capability register (`data/register.json`)

Machine-readable, one file, read by the backend (`core/Register.ps1`), sent to the UI in `GET /api/bootstrap` as
`register` (hubs, aliases, catalog homes) and checked by the tests of §6.

```jsonc
{
  "hubs": [                                   // the sidebar, in order; "foot": true = at the foot (Einstellungen)
    { "id": "optimize", "label": "Optimieren", "icon": "bolt",
      "pages": [                              // the tabs of the area, simple ones first
        { "id": "tweaks", "label": "Anpassungen", "advanced": false, "deep": true },
        { "id": "presets", "label": "Pakete", "advanced": true } ] } ],
  "aliases": { "backups": "timeline", "lab/net": "network" },   // old addresses -> new home
  "overlays": [ { "id": "setup", "file": "ui/js/pages/setup.js" } ],
  "ui": { "shell": [...], "services": { "ui/js/plan.js": "…" }, "components": { "ui/js/pages/home.js": "overview" } },
  "catalog": { "default": "tweaks", "homes": { "cleanup": "cleanup", "repair": "cleanup", "apps": "apps" } },
  "infrastructure": { "modules": [...], "routes": [...] },
  "capabilities": [
    { "id": "net.test", "name": "…", "modules": ["Network", "LabNet"], "page": "network",
      "jobs": ["net-test", "net-mtu", "lab-dns-bench", "lab-net", "lab-bufferbloat"],
      "primitives": ["lab-net", "lab-bufferbloat"],          // jobs no UI file may start (building blocks)
      "routes": ["/api/net/state", "/api/net/probe", "/api/net/history"],   // prefixes
      "launchers": [], "summaries": [], "note": "…" } ]
}
```

Field meanings:

| field | meaning |
|---|---|
| `hubs[].pages[].advanced` | `true` = the tab only shows while "Erweitert" of the area is open |
| `hubs[].pages[].deep` | `true` = the page itself has an Erweitert part (it calls `ctx.isSimple()`) |
| `capabilities[].modules` | the core files that implement it; every job's `Invoke-Vx…Job` function must be defined in one of them |
| `capabilities[].page` | the ONE owner: a page id, `shell` (ui/js/app.js), `service:<file>` or `overlay:<id>` |
| `jobs` / `routes` | each job type and each route prefix belongs to exactly one capability (or to `infrastructure`) |
| `primitives` | jobs that stay in the HTTP API but must not be started by any UI file |
| `launchers` | who else may start the capability's jobs: page ids, `shell`, `service:<file>`, or a component file name |
| `summaries` | who else may read the capability's routes to show a summary |
| `ui.services` | shared modules; a service may use what the capabilities list it for |
| `ui.components` | a file that is part of a page (same rights as the page) |
| `catalog.homes` | catalog category → the ONE page that renders its switches / buttons; everything else belongs to `default` |

### The capabilities today

| capability | backend owner | page owner | jobs | routes | may launch / summarise |
|---|---|---|---|---|---|
| `system.scan` PC erkennen | Scan | Start (`overview`) | scan | – | shell, optimize.js, setup |
| `system.needs` Neustart / Abmelden / Explorer | Extras | shell (chip + banner) | reboot, explorer-restart | – | doctor |
| `plan.engine` Plan-Motor | Plan, Engine | `service:ui/js/plan.js` | plan-preview, plan-apply, *apply*, *revert* | /api/plan | nobody (everyone goes through `ctx.plan`) |
| `plan.packages` Pakete, "automatisch passend" | Presets | `presets` | – | – | overview, tweaks, setup, assistant, detweak |
| `plan.single` Einzel-Anpassungen, Vormerken-Leiste | Catalog | `tweaks` | – | – | shell, games, network, bios, doctor, advisor, assistant, presets (link or "vormerken" only) |
| `plan.ai` KI-Vorschlag aus Ziel + Wunsch | Advisor, Claude | `advisor` | advisor, claude, ai | – | overview, assistant (links) |
| `plan.profile` Profil teilen / übernehmen | Profile | `share` | profile-export, profile-preview, profile-apply | /api/profile | – |
| `setup.wizard` Einrichtungs-Assistent | Setup | `overlay:setup` | – | /api/setup | shell, settings |
| `undo.restore` Rückgängig + Verlauf | Timeline, Engine, Plan | `timeline` | plan-undo, *restore* | /api/timeline, /api/backups | plan.js (service); summary: overview |
| `undo.restorepoints` Windows-Wiederherstellungspunkte | Engine | `restorepoints` | restorepoint, restorepoint-list, restorepoint-clean | – | shell (palette) |
| `undo.foreign` Fremd-Tweaks (Detweak) | Detweak | `detweak` | detweak-scan, detweak | – | summary: overview |
| `game.library` Spiele erkennen / boosten | Extras | `games` | games-detect, game-boost, pick-file | /api/game-art | gamekit.js (service), overview, lab, setup, optimize.js |
| `game.tuner` KI-Spiel-Tuner | Tuner, TunerAi | `tuner` | tuner-* | /api/tuner | summary: gamekit.js, overview |
| `game.mode` Spielmodus | LabMon, Lab | `gamemode` | – | /api/lab/rules, /api/lab/gamemode, /api/lab/sim, /api/lab/processes | games (one switch), shell (chip) |
| `measure.lab` Messen: FPS, Live-Monitor, Latenz | Lab, LabMon | `lab` | lab-tool-install, lab-bench, lab-latency | /api/lab/state, /api/lab/monitor, /api/lab/runs, /api/lab/compare | summary: gamemode, games |
| `net.test` Netzwerk testen | Network, LabNet | `network` | net-test, net-mtu, lab-dns-bench, *lab-net*, *lab-bufferbloat* | /api/net/* | – |
| `net.optimize` Netzwerk einstellen | Network | `network` | net-apply, net-reset | – | – |
| `health.doctor` PC-Doktor | Doctor, DoctorReport | `doctor` | doctor-scan, doctor-space, doctor-export | /api/doctor | share (open folder only) |
| `health.score` PC-Score | Score | `doctor` | score-check | /api/score | shell (palette); summary: overview, setup |
| `health.cleanup` Aufräumen + Reparatur | Clean | `cleanup` | clean-scan, run-action | – | tweaks (one-shot buttons of other categories) |
| `health.apps` Autostart & Apps | Extras | `apps` | startup-list, startup-set | – | – |
| `bios.check` BIOS-Check, BIOS-Plan, Alles vorbereiten | Bios, BiosVendor, BiosVendorLedger, BiosPlan | `bios` | bios-scan, bios-reboot, bios-settings*, bios-recheck, bios-plan, bios-oneclick-plan | /api/bios | advisor, bios-update, shell; summary: overview |
| `bios.update` BIOS-Update (Datei holen, Stick, Hersteller-Update) | BiosUpdate*, BiosBoard, BiosFlash | `bios-update` | bios-update-check, bios-update-apply, bios-usb-list, bios-usb-prepare, bios-tool-open, bios-download-poll, bios-file-fetch | – | bios |
| `health.maintenance` Geplante Wartung | Maintenance | `maintenance` | maintenance-run | /api/maintenance | – |
| `ai.assistant` Frag VELOX | Assistant | `assistant` | assistant | – | – |
| `ai.providers` KI-Anbieter | Claude | `settings` | ai-status, cc-install, cc-login | /api/ai/key, /api/claude/key | ai.js (service) |
| `app.settings` Einstellungen | Common | `settings` | – | /api/settings | shell |

*Italic* jobs are primitives: they exist in the HTTP API, no UI file starts them.

### How to add something

- **A new control for an existing capability** → on its owner page. Anywhere else: a link (`ctx.navigate`), or —
  if the other place really must start it — add that place to `launchers` and use the capability's service.
- **A new capability** → new entry: one module, one page, its jobs and routes. If no existing page fits, it is a
  new **tab** of an existing area (`hubs[].pages`), `advanced: true` unless most people need it. A new sidebar
  area needs the owner's yes (the limit is 8 since 4.2.3: the owner asked for "BIOS" as an area of its own).
- **A new job type / route / core file** → add it to the capability's `jobs` / `routes` / `modules` in the same
  change. `tests/Register.Tests.ps1` fails on any job type, route or core file the register does not know.
- **A new catalog category** → its switches appear on Optimieren › Anpassungen automatically; give it another home
  only by adding it to `catalog.homes` (then it is NOT shown on Anpassungen — one home).

---

## 3. Page map

### The sidebar (one list for everyone)

| area (hub id) | tabs — simple | tabs — behind "Erweitert" | what it is for |
|---|---|---|---|
| **Start** (`start`) | Start (`overview`) | – (the page adds "Dein System") | state, the three ways in, the first games, the last change |
| **Optimieren** (`optimize`) | Anpassungen (`tweaks`), KI-Vorschlag (`advisor`) | Pakete (`presets`), Profil (`share`) | everything that decides which tweaks are on |
| **Spiele** (`games`) | Spiele (`games`) | KI-Tuner (`tuner`), Spielmodus (`gamemode`), Messen (`lab`) | everything per game |
| **Netzwerk** (`network`) | Netzwerk (`network`) | – (the page adds Adapter, DNS, TCP/IP, MTU, Spiel, Verlauf, Zurücksetzen) | the only place for network tests and network settings |
| **BIOS** (`bios`, 4.2.3) | BIOS-Check (`bios`), BIOS-Update (`bios-update`) | – (each page has its own "Erweitert" depth) | what to set in the BIOS, the newest BIOS onto a stick |
| **Gesundheit** (`health`) | PC-Doktor (`doctor`), Aufräumen (`cleanup`) | Autostart & Apps (`apps`), Wartung (`maintenance`) | is the PC healthy, what to clean, what to fix |
| **KI** (`ki`) | Frag VELOX (`assistant`) | – | ask, explain, diagnose — it links and stages, it never applies |
| **Rückgängig** (`undo`) | Verlauf (`timeline`) | Fremd-Tweaks (`detweak`), Wiederherstellungspunkte (`restorepoints`) | the only undo place |
| *foot:* **Einstellungen** (`settings`) | Einstellungen (`settings`) | – (the page adds the KI providers) | look, start, safety |

Reasons, where this differs from the plan's proposal (Start, Optimieren, Spiele, Netzwerk, Gesundheit, Zurück, KI,
Einstellungen; "Einfach 5 / Profi 8"):

- **No two lists.** The owner dropped the global mode, so the question "which areas does Einfach hide" is gone:
  everyone sees the same eight (seven until 4.2.3; the owner then asked for BIOS as an area of its own). Depth is inside the areas. That also removes the VELOX 3 pattern of pages that
  exist but are in no menu.
- **"Rückgängig" instead of "Zurück"/"Verlauf".** "Zurück" reads like a back button. "Rückgängig" is the word on
  every toast and button already (V3-IDENTITY f.6: the same words everywhere); the tab inside is still "Verlauf".
- **KI-Vorschlag lives in Optimieren, not in KI.** It produces a plan — it is a way to optimise. KI is the
  conversation; when the conversation leads to changes it stages tweaks or opens the owner page. One owner each.
- **Detweak lives in Rückgängig** (as "Fremd-Tweaks"): it puts values back to the Windows default.
- **Einstellungen is not an area** but sits at the foot of the sidebar, apart, in the same place for everyone
  (VELOX 3: a gear in the header in Einfach, a sidebar item in Profi — two places for one thing).
- **The Gaming Lab is dissolved.** Its network tests went to Netzwerk (they existed twice). Its Spielmodus is the
  tab "Spielmodus" of Spiele (it is a per-game rule). What remains — FPS-Messung, Live-Monitor, Latenz-Check — is
  the tab **"Messen"** of Spiele: measuring is something you do with a game, and the KI-Tuner next to it measures
  with the same engine. One module (`ui/js/pages/lab.js`) exports both pages.
- **The PC-Score card moved from Start to Gesundheit › PC-Doktor**; Start keeps the number as a link.
- **Start lost its ten quick tiles** (a second navigation) and the findings card (belongs to KI-Vorschlag).

### "Simple first, Erweitert in place" — the rule

- **One affordance, one place:** the bar under the top bar shows the tabs of the open area on the left and the
  area's **"Erweitert"** switch on the right (`#hub-advanced`). That switch is the only way depth is revealed. It
  (a) shows the area's `advanced` tabs and (b) makes the area's `deep` pages render their detailed part.
- **Per area, remembered, not a mode:** `settings.advanced` = the hub ids where it is open (array;
  `POST /api/settings { advanced: [...] | 'all' | 'none' }`). Nothing else in the app depends on it. There is no
  setting for it in Einstellungen and nothing to explain.
- **In code:** a page asks `ctx.isSimple()` (true while its area is simple) and builds on top of ONE layout: the
  simple view is always the base, the detailed part adds to it. `ctx.words()` gives "Anpassung" (simple) or
  "Tweak" (Erweitert). A page must work — and be useful — in the simple view.
- **Links into depth:** `ctx.openAdvanced(pageId, navOpts)` (or `ctx.moreControlLink(pageId, label)`) opens
  "Erweitert" of that page's area and then the page. `ctx.navigate(id, { category | query | advanced: true })`
  does the same. A plain `ctx.navigate(id)` to an `advanced` tab just shows that tab next to the simple ones —
  there is **never** a dead end or an explanation screen.
- **Never:** a global switch, a second sidebar, a page that says "this is for experts", a wizard step that asks
  how to operate VELOX, different places for the same thing depending on a setting.
- **Budget:** an area shows at most 3 tabs without Erweitert; the sidebar has at most 7 areas (tests).
- **The Einrichtungs-Assistent** follows the same rule: Dein PC → Dein Ziel → Vorschau → Fertig; with "Erweitert"
  open in Einstellungen it also walks through Aussehen and KI.

Migration of the VELOX 3 setting: a stored `uiMode: "profi"` becomes `advanced` = every area (once, on load);
`uiMode` and `uiHintSeen` are then gone from `settings.json` and from the settings DTO; a POST that still carries
them is ignored.

### Addresses

`#/<pageId>[/<sub>]` — the page id is the address, as before, so every old deep link works: `#/tweaks`,
`#/doctor`, `#/lab/live`. Areas have no address of their own (the sidebar links to the area's first page).
`aliases` map retired ids: `#/backups` → `#/timeline`, `#/lab/net` → `#/network`, `#/lab/mode` → `#/gamemode`; the
router rewrites the address. The top bar names the **area**; the tab bar names the page.

### What Start is

Start owns only the scan and the picture of the PC. Everything else on it is a door or a summary:
"PC optimieren" launches the Plan-Motor with the package that fits (source `auto`); "Sag, was du willst" opens
KI-Vorschlag; "Frag die KI" opens Frag VELOX; the game tiles are `gamekit.js`; the status line shows the last
change (with its "Rückgängig") and the PC-Score number. Step B turns the hero into the package chooser — it stays
a launcher of `ctx.plan`.

---

## 4. Plan-Motor — one plan, one pipeline

### The plan object

```jsonc
plan = {
  "v": 1,
  "source": "auto|package|setup|manual|ai|assistant|profile|apps|network|game|maintenance",
  "label":  "PC optimieren",            // what the user called it / what the source is called; "" = generated for 'manual'
  "ref":    "gaming+fivem",             // optional provenance: package key, KI provider, profile name
  "items": [
    { "kind": "tweak",  "id": "gaming.gamedvr-off", "op": "on" },     // op: on | off
    { "kind": "action", "id": "cleanup.temp-user" }                    // catalog kind "action": one-shot, not undoable
  ],
  "options": { "allowRisky": false, "restorePoint": "policy", "confirmOptIn": false }
}
```

Reserved item kinds — NOT executed yet, the engine rejects them with a reason: `netcfg`, `gamecfg`, `gameboost`,
`startup`, `maintask`. They are how the remaining executors (below) join the engine.

Sources (`core/Plan.ps1 Get-VxPlanSources`, `GET /api/plan/sources`): each has a journal label format (so the
Verlauf keeps telling them apart), a restore point bucket and whether risky tweaks may ever be in it.

| source | journal label | restore point bucket | risky allowed |
|---|---|---|---|
| `auto` PC optimieren, `package` Paket | `Preset: {label}` | preset | never |
| `maximum` Paket Maximum (VELOX 4.1) | `Preset: {label}` | preset | only its optional row "Noch mehr, mit Risiko", and only with `allowRisky` (see below) |
| `setup` Einrichtungs-Assistent | `Einrichtung: {label}` | preset | never |
| `manual` Vormerken-Leiste, single switch | `{label}` (generated: `Tweaks: 3 aktiviert, 1 zurückgesetzt`) | toggles | with `allowRisky` (the UI asked when it was staged) |
| `ai` KI-Vorschlag, `assistant` Frag VELOX | `KI-Plan ({label})` | plan | `ai`: with `allowRisky`; `assistant`: never |
| `profile` | `Profil: {label}` | preset | never |
| `apps` Apps entfernen | `{label}` | toggles | never |
| `network`, `game`, `maintenance` | `{label}` / `Wartung: {label}` | plan / toggles / toggles | never |
| `doctor` PC-Doktor „Alles beheben“ (VELOX 4.2) | `Doktor: {label}` | plan | never (the Doktor only offers safe and moderate repairs, see §7c) |

**The package "Maximum - alles rausholen" and its risk row (VELOX 4.1).** `data/presets.json` base `maximum` extends `competitive`
(Esport) and holds every safe and moderate performance tweak - never a risky one and never one that lowers protection (`ids` is checked
like every package). A base may also carry `optional` = `{ id, name, tagline, desc, ids }`, the row **"Noch mehr, mit Risiko"**: trade-off
tweaks (CPU idle states off, timer policy, NTFS options, Speicher-Integrität off ...) that are NOT in `ids`, so they are never automatic and
never part of "Automatisch passend" or a count. `tools/Validate-Catalog.ps1` enforces: ids exist, are toggles, are not safe, are not already
in the package, no conflict with the package, only on a base that is not recommended for laptops. The Pakete page builds the plan with the
source `maximum` and `allowRisky` so that the ONE preview can list the row - **off**: `previewBody` (`ui/js/planview.js`, option `optional`)
leaves its changes unticked, one switch ticks the non-protection ones, protection switches (tag `security-off`) need their own tick, and
`plan()` hands the plan back as source `package` with `allowRisky: false` when nothing of the row is ticked - so a plain package can never
carry a risky tweak. The conflict rules (exclusive groups, X3D, `when` of desktop-only switches) apply to the row like to everything else.

### The pipeline (job `plan-apply`, `core/Plan.ps1 Invoke-VxPlanApplyJob`)

1. **Preview** (`ConvertTo-VxPlanPreview`, also job `plan-preview`, read-only): every item is checked against the
   catalog and this PC → `will` (changes now), `done` (already so), `na` (does not fit, with the reason),
   `rejected` (unknown id, wrong kind, risky without permission, on and off at once, reserved kind) and `actions`;
   plus `counts`, `maxRisk`, `needs`, `undoable`, `journalLabel`, `purpose` and the restore point forecast. The
   apply job runs the same function again — what the preview did not list as `will` / `actions` never runs.
2. **Restore point** by the policy of `settings.restorePoints` (ARCHITECTURE §8), bucket from the source.
3. **Apply**: all `on` items (power plans first), then all `off` items (power plans last), in **ONE journal**
   (`Invoke-VxTweakRun`, the building block the old `apply` / `revert` jobs use too). Then the `action` items
   through the Reinigung's executor (its own journal; deleted files do not come back).
4. **Verify**: every changed tweak is read back; a tweak that was set but reads differently is listed in
   `verify.mismatches` and logged — honest, not hidden.
5. **Report** (the job result):
   `{ runId, source, label, journalLabel, plan, results:[{ id, op, ok, status, error }], actions:{ results, freedBytes }|null,
   counts:{ ok, failed, on, off, actions, done, na, rejected }, verify:{ checked, ok, mismatches }, skipped:{ done, na, rejected },
   backupId, backupIds, undoable, needs, restorePoint:{ created, forecast }, timing, durationMs }`
   and a **run record** (`plan-runs-<real|sim>.json`, newest 40; `GET /api/plan/runs`).
6. **Undo** (job `plan-undo { runId }` or `{ backupIds }`): ONE job replays every journal of the run through the
   normal restore, newest first, and marks the run `undone`.

### UI API (`ui/js/plan.js`, installed as `ctx.plan`)

```js
const plan = ctx.plan.make({ source: 'package', label: comp.name, ref: comp.key, on: ids, off: ids2, actions: ids3 });
const pv   = await ctx.plan.preview(plan);          // job plan-preview
const run  = await ctx.plan.run(plan, { title });   // job plan-apply -> { ok, job, result }
await ctx.plan.undo({ runId: run.result.runId });   // or { backupIds }; ctx.undoBackups(ids) is the toast-ready wrapper
```

The standard result toast, the job overlay summary, the confirmation moment and "Rückgängig" on the toast come
from `ui/js/app.js` for the job type `plan-apply`; a caller that shows its own report passes `{ quiet: true }`.
A caller whose report appears right behind the job overlay (the Start button's result card) also passes
`{ autoClose: true }`: the overlay then never stays open for warnings in the log — the report carries them.

**Owner link** (`.owner-link` in `ui/css/hub.css`): where a page used to embed switches that belong to another
page (the "games" tweaks on Spiele, the TCP/IP switches and the adapter power switch on Netzwerk), it now shows
their state in one line and a button to the owning page (`ctx.navigate('tweaks', { category })`). A page never
renders another capability's switches itself; `tests/ui/register-test.mjs` fails on `renderList` outside the
catalog homes.

### How existing code maps onto it

| entry point | VELOX 3 | VELOX 4 step A (done) |
|---|---|---|
| Start "PC optimieren" (`ui/js/optimize.js`) | `apply` + `run-action` (2 jobs, 2 journals) | ONE plan, source `auto` |
| Empfehlungen switch (`tweaks-einfach.js`), Vormerken-Leiste, palette | `apply` then `revert` (2 jobs) | ONE plan, source `manual` (`applyPending`) |
| Pakete (`presets.js applyPreset`) | `apply` + `revert` (Streamer-Modus) + `run-action` (3 jobs) | ONE plan, source `package` |
| Einrichtungs-Assistent | `applyPreset` with a label | ONE plan, source `setup` |
| KI-Vorschlag (`advisor.js`) | `apply` labelled "KI-Plan" | ONE plan, source `ai` |
| Frag VELOX (`assistant.js`) | stages tweaks / links | unchanged — stays a launcher of `plan.single` |
| Apps entfernen (`apps.js`, `tweakrow.js`) | `apply` | ONE plan, source `apps` |
| every "Rückgängig" (toasts, Start, Verlauf, Netzwerk) | a `restore` job per journal | ONE `plan-undo` job |
| Gaming Lab "schnellsten DNS setzen" | `apply` / `revert` | removed with the tab (Netzwerk › DNS does it) |
| backend `apply` / `revert` jobs | own loop | thin wrappers around `Invoke-VxTweakRun` (kept for the HTTP API) |
| Profil übernehmen (`profile-apply`) | own job: tweaks + theme + tuner | **own executor still** — its tweak part runs through `Invoke-VxTweakRun` |
| Netzwerk optimieren (`net-apply`, `net-reset`) | own job, journal op `netcfg` | **own executor still** |
| Spiele-Boost (`game-boost`), KI-Tuner (`tuner-apply/-revert`), Autostart (`startup-set`), Detweak (`detweak`) | own jobs | **own executors still** (each journalled, each undone through `plan-undo`) |
| Geplante Wartung (`maintenance-run`) | own job | **own executor still** |

### What step B did (VELOX 4 step B)

1. **Pakete** is the simple first tab of Optimieren (`ui/js/pages/presets.js`): "Automatisch passend" (= the Start button's package, source
   `auto`), four bases and the modules, each card with its risk and "Neustart"; the old composer in `ui/js/optimize.js` is gone, `recommend()`
   is `autoPackage()` of the Pakete page, the word "Dein Preset" is gone.
2. **ONE preview** (`ui/js/planview.js`, `ctx.plan.review`): will / extras / clean-up / conflicts / already so / n.a. / rejected, risk, restart, restore
   point, a tick per change; it replaced the dialog of `optimize.js`, the drawer of `presets.js` and the plan list of `advisor.js`.
3. **ONE report** (`ctx.plan.report`, `ctx.plan.go` = preview -> run -> report): counts, failures, what Windows read back differently, the measuring
   step, "Alles rückgängig" by `runId`. Used by Pakete, Start, KI-Vorschlag and the profile import.
4. **Sag, was du willst**: the field of KI-Vorschlag is the first thing on the page; its plan is a plan of the source `ai` (`label` carries the wish);
   only catalog tweaks get through (`Select-VxClaudePlan`, and the Plan-Motor checks every id again).
5. **`profile-apply` is a plan** of the source `profile` (one journal for on + off); theme and game values hang on the same run (`Add-VxPlanRunJournals`).
6. **The reserved kinds are in** (`core/PlanKinds.ps1`): `startup`, `netcfg`, `gameboost`, `gamecfg`, `maintask` - thin fronts for the existing executors
   (startup-set, net-apply, game-boost, game-profile-apply, maintenance-run); each keeps its journal, the run record collects them.
7. **Autopilot**: option `autopilot` (implies `measure`): the Start button's plan reads the PC-Score before and after (`measure` in the report, with the honest
   note that it measures configuration, not FPS). The scan before the plan stays the caller's job (it is skipped when younger than 30 minutes).
8. **Conflict rules in the preview** (`ConvertTo-VxPlanPreview`): `exclusive` groups (one winner: the active one, else the first), the X3D rule (every source
   but the single switch), `replaces` as information; `conflicts` in the preview and the report.
9. **One Verlauf event per run** (`core/Timeline.ps1`): id `run:<runId>`, the run's journals (`journalIds`, incl. the clean-up journal) folded into it,
   `undone`, `backupIds` for the one undo.

Extra item shapes (`core/PlanKinds.ps1`): `{kind:'startup', id:'<Ort>|<Name>', op}`, `{kind:'netcfg', id:'autotuning'|'flushdns'|'dns'|'mtu'|'qos'|'qos-remove', value?}`,
`{kind:'gameboost', id:'<Spiel-ID>', op, priority?, gpu?, fso?}`, `{kind:'gamecfg', id:'<Spiel-ID>', level:'auto'|'custom'|'off', effects?}`, `{kind:'maintask', id}`.
Preview: `extras:[{kind,id,op,name,detail,risk,needs,category}]`, `conflicts:[{rule:'exclusive'|'x3d'|'replaces',...}]`, `counts.extras`, `counts.conflicts`.
Report: `extras:{results}`, `journalIds`, `measure`, `conflicts`, `durationMs`.

Open: the scheduled re-check (a maintenance item that builds an `auto` plan), UI callers for the extra kinds besides the API (Netzwerk, Spiele and Autostart
still start their own jobs - moving them onto `ctx.plan.go` is a UI step of their pages), and the Verlauf wording "Presets" in the group chip.

---

## 5. Migration — where everything went

| VELOX 3 | VELOX 4 | what happened |
|---|---|---|
| Header switch Einfach \| Profi, `settings.uiMode`, `uiHintSeen`, the one-time hint, the wizard step "Bedienung", Einstellungen › Bedienung, the "Das ist eine Profi-Seite" note | — | **removed**; "Erweitert" per area (`settings.advanced`); stored `profi` → Erweitert open everywhere |
| Profi sidebar: 19 pages in 6 groups; Einfach sidebar: 6 items + gear | 7 areas + Einstellungen at the foot | **merged** into one list; groups, page numbers, the folding state `velox.navgroups` are gone |
| Start (Einfach) | Start | plus the two doors "Sag, was du willst" and "Frag die KI" |
| Start (Profi): PC-Score card | Gesundheit › PC-Doktor | **moved** |
| Start (Profi): "Wichtigste Befunde" | — | **removed as a duplicate** (KI-Vorschlag shows its findings) |
| Start (Profi): "Schnellzugriff" (10 tiles) | — | **removed as a duplicate** of the navigation |
| Start (Profi): Dein System, Mainboard & BIOS, three numbers | Start › Erweitert | kept |
| Tweaks (Profi) / Empfehlungen (Einfach) | Optimieren › Anpassungen (simple = Empfehlungen, Erweitert = every switch) | one page, two depths |
| Presets | Optimieren › Pakete (Erweitert) | re-housed; applies through the Plan-Motor |
| KI-Optimierer | Optimieren › KI-Vorschlag | re-housed, renamed; applies through the Plan-Motor |
| Profil teilen | Optimieren › Profil (Erweitert) | re-housed |
| Detweak | Rückgängig › Fremd-Tweaks (Erweitert) | re-housed |
| Spiele | Spiele › Spiele | the embedded list of "Spiele-spezifisch" tweaks is **removed as a duplicate** → link to Anpassungen |
| KI-Spiel-Tuner | Spiele › KI-Tuner (Erweitert) | re-housed |
| Gaming Lab › FPS-Benchmark, Live-Monitor, Latenz | Spiele › Messen (Erweitert) | re-housed, renamed |
| Gaming Lab › Spielmodus | Spiele › Spielmodus (Erweitert) | **its own page** (`gamemode`); `#/lab/mode` → `#/gamemode` |
| Gaming Lab › Netz-Check (Ping, Bufferbloat, DNS-Vergleich, "schnellsten DNS setzen") | Netzwerk | **removed as a duplicate**; `#/lab/net` → `#/network`; jobs `lab-net` / `lab-bufferbloat` are primitives of `net-test` |
| Netzwerk | Netzwerk | the TCP/IP tab's embedded catalog switches are **removed as a duplicate** → link to Anpassungen (auto-tuning stays) |
| BIOS (door cards on Spiele and Gesundheit in Einfach) | BIOS › BIOS-Check, BIOS › BIOS-Update (4.2.3; until then Gesundheit › BIOS-Check) | an area of its own; the door cards are **removed**; old links (`#/bios`, Strg K) still lead there |
| PC-Doktor | Gesundheit › PC-Doktor | plus the PC-Score card |
| Reinigung / Aufräumen | Gesundheit › Aufräumen | re-housed (was a sidebar item of its own in Einfach) |
| Apps | Gesundheit › Autostart & Apps (Erweitert) | re-housed; removing apps is a plan |
| Wartung | Gesundheit › Wartung (Erweitert) | re-housed |
| Frag VELOX | KI › Frag VELOX | re-housed; its network checks lead to Netzwerk |
| Verlauf | Rückgängig › Verlauf | **the one undo list**; shows up to 200 values per entry |
| Sicherungen: the journal list with "Wiederherstellen" | — | **removed as a duplicate** of the Verlauf; `#/backups` → `#/timeline` |
| Sicherungen: Windows restore points, "Ordner öffnen" | Rückgängig › Wiederherstellungspunkte (Erweitert) | **its own page** (`restorepoints`) |
| Einstellungen | Einstellungen (foot of the sidebar) | "Bedienung" removed; KI providers behind Erweitert |
| Einrichtungs-Assistent | unchanged place (overlay) | step "Bedienung" removed; one plan of source `setup` |

**Old data keeps working:** journals in `backups\` are untouched and every one of them is still listed and
restorable in the Verlauf (kinds and labels of new journals are the same as before, so old and new sort and
filter alike). `settings.json` of VELOX 2 / 3 loads as before (unknown keys are ignored; `uiMode` is migrated as
described). `state.json`, score history, lab runs, tuner sessions, maintenance schedules and tasks, net history:
unchanged formats. Deep links: every page id of VELOX 3 still resolves (table above for the three retired ones).
The HTTP API only grew (`plan-*` jobs, `/api/plan/*`, `bootstrap.register`, `settings.advanced`); `apply`,
`revert`, `restore` still answer.

---

## 6. Guard rails (tests that fail when duplication comes back)

- `tests/Register.Tests.ps1` (group `register`, part of `pwsh tests/Run-Tests.ps1`):
  the register is well-formed (`Get-VxRegisterProblems`: no page in two areas, no job or route with two owners, no
  capability without module and page, every page owns a capability, ≤ 7 areas, ≤ 3 simple tabs, aliases resolve);
  every job type of `Get-VxJobTypes` belongs to exactly one capability and its function is defined in one of that
  capability's modules; every route of `core/Server.ps1` and of the `Invoke-Vx…Api` functions is covered; every
  core file is owned by a capability or is infrastructure; mutating job types are registered; the mock
  (`tests/ui/mock-server.mjs`) knows every job type.
- `tests/Register.Tests.ps1` (group `plan`): the Plan-Motor — preview rules, one journal for on + off, labels per
  source, verify, run record, one undo for a run, the `apply` / `revert` wrappers give the old result shape.
- `tests/ui/register-test.mjs` (runs first in `node tests/ui/run-ui-tests.mjs`, both modes; also standalone):
  every page of the register has exactly one module and the other way round; **a UI file may start a job only if
  its page owns the job's capability or the register lists it as launcher**; primitives are started by nobody;
  routes likewise (owner, launcher or summary); the catalog's switch renderer (`renderList` / `tweakRow`) is only
  used by pages that are a catalog home; no file names the removed mode (`uiMode`, `isEinfach`, …); every
  `ctx.navigate` / `openAdvanced` target is a page or an alias.
- UI end-to-end (`tests/ui/v3-tests.mjs` and the others): the sidebar is the same with and without Erweitert,
  every page is reachable by clicking (area → Erweitert → tab), old addresses land on their new home, Erweitert is
  per area and survives a reload.

---

## 7. For the agents that build on this (steps B–G)

- **Read §1 and §2 first.** Before writing code: which capability is it, who owns it? If it is new, register it.
- **Step C (Spiele):** the area is `games`. "Pro Spiel EIN Profil" is the page `games`; when Boost, Tuner,
  Spielmodus-Regel and Netz-Regel become one card, the pages `tuner` and `gamemode` turn into its Erweitert part
  and leave the register — do not add a third page. New detection code stays in the capability `game.library`
  (add new core files to its `modules`). Game changes become plan items `gameboost` / `gamecfg` (§4, item 6).
- **Step D (Gesundheit + BIOS):** the area was `health`; since 4.2.3 the BIOS is the area `bios` (between Netzwerk and
  Gesundheit) with the capabilities `bios.check` (page `bios`) and `bios.update` (page `bios-update`). BIOS automation
  extends these two (new core files into their `modules`; a new job type into their `jobs`). The PC-Score as "Kopfzahl des Doktors" is
  already on the page — **decided: merge the two heads into ONE head number** (the Doktor's hero and the score
  card of `ui/js/pages/score.js`; the card stays one component, the hero embeds it). `doctor-space`
  (Speicher-Analyse) belongs next to Aufräumen — **decided: move it** to the page `cleanup` and to the capability
  `health.cleanup`. Step D does both in its UI phase, register entry and UI in ONE commit (otherwise
  `tests/ui/register-test.mjs` fails, which is its job). The journal op `biosset` is dispatched by
  `core/Engine.ps1` (restore, label, allow-list) to `core/BiosVendor.ps1`, so a BIOS entry is undone in the
  Verlauf like every other entry.
- **Step E (Tempo, Tour, Hinweispunkte):** hints are a new capability (module `Hints`, owner `shell`); the dots
  belong on the sidebar areas and on the tabs (`renderNav` / `renderHubBar` in `ui/js/app.js` already draw
  badges). (VELOX 4.1: the tour is replaced by the ONE introduction "Dein Plan" — a personal order of things to do on this PC, built from the same findings (`core/Roadmap.ps1`, `ui/js/roadmap.js`, `docs/V4-SPEED-HINTS.md` section 8); it is part of `app.hints`, so nothing exists twice.)
- **Step F (Politur):** every page gets a real simple view; `advisor` and `assistant` still show their provider
  chips in the simple view — hide them behind Erweitert there (mark the pages `deep`).
- **Shared files** (`core/Jobs.ps1`, `core/Server.ps1`, `Velox.ps1`, `tests/Run-Tests.ps1`, `ui/js/app.js`,
  `ui/index.html`, `tests/ui/mock-server.mjs`): additive blocks as before — **plus the register entry**.
- **Words:** area and tab names are the register's `label`s; a page module's `title` equals its tab label (test).
  Say "Rückgängig" (never "Sicherungen"), "Anpassungen" for the page, "Pakete" (never "Presets" in new text),
  "Erweitert" (never "Profi"/"Einfach"/"Mehr Kontrolle").

---

## 7b. Claude-Code-Freischaltung und KI-Analyse (VELOX 4.1)

Full contract: `docs/ARCHITECTURE.md` section 9b. Structure only:

- **A gate, not a mode.** The one table of what needs Claude Code (installed AND logged in) is `Get-VxCcGateFeatures` (`core/AiGate.ps1`, capability `ai.providers`); the
  job runner enforces it in the backend (`gate = { needsClaudeCode, state, feature }` on the refused job). Pages never decide - they show `ccGuard` / `ccUnlockCard` /
  `ccRequire` (`ui/js/pages/settings-ai.js`, the card "Mit Claude Code freischalten") where the table says a button is locked. One interface, no new mode, no new page.
- **One analysis.** The capability `plan.analyze` (module `AiAnalyze`, page `advisor` = KI-Vorschlag, jobs `ai-analyze`, `ai-analyze-apply`, route `/api/ai/analysis`) is the ONLY
  place that reads the PC for a KI plan: tweaks, BIOS goals with their way, game profiles. The BIOS-Check mounts its card (`analysisCard`, component `ui/js/pages/analysis.js`
  of the page `advisor`) - it never analyses on its own. The old tweak-only `ai` job stays for the HTTP API (locked too), the KI-Vorschlag page no longer offers provider
  chips: Claude API / Groq / Smart-Analyse live in "Frag VELOX" and "Dein Plan" wording.
- **Execution goes through the owners.** Windows tweaks + game profiles = one plan of the source `ai` through the Plan-Motor (one undo); BIOS goals through
  `health.bios`' executors (`advisor` is a registered launcher of `bios-settings-revert` only, for the undo of its own run); nothing is applied by a second engine.
- **Free ways stay**, named in the card of every locked spot: single switches, packages, undo, Aufräumen, PC-Doktor, Netzwerk, the BIOS-Plan (with "Neustart ins BIOS",
  print, phone, re-check), "Dein Plan" step by step.

---

## 7c. PC-Doktor repariert (VELOX 4.2)

The Doktor finds problems and - where there is a safe, real solution - repairs them with ONE click, **through the Plan-Motor and nothing else**.
No repair job, no second executor, no new journal op: the register has no new job type for it.

- **Data, not code.** `data/doctor/fixes.json` maps a finding to one or more repairs (`findings`), and a repair to plan items (`fixes`):
  catalog actions (`repair.*`, `cleanup.*`, `memory.trim-now`, `games.*`), catalog tweaks (`power.fast-startup-off`) and Autostart entries (kind `startup`, found
  by a name pattern). Each repair says `risk`, `reversible`, `deletes`, `reboot`, `duration`, `long`, `preselect`, `auto`, `admin`, `verify`. New system
  commands (Defender definitions / real-time protection, firewall, BitLocker resume, power plan) are **catalog actions** in `data/tweaks/repair.json`
  (documented Windows cmdlets only, ASCII scripts, run in their own powershell.exe with a timeout - exactly like every other repair action).
  Drivers, BIOS, hardware and Windows versions have **no** repair: the finding's `manual` text names the exact next step and links (vendor page, BIOS-Check).
- **The report only describes.** `Add-VxDoctorRepairs` (core/DoctorReport.ps1) appends a fix of kind `repair` (`{ kind, fix, label, why, risk, reversible, deletes,
  reboot, duration, long, preselect, auto, admin, verify }`) to every finding that has one; `report.fixable` counts them. Doctor.ps1 / DoctorReport.ps1 still hold
  no mutating command (`tests/Doctor.Tests.ps1` guards it, and that the repairs only name catalog ids of allowed commands).
- **One plan.** `GET /api/doctor/fixplan` (`Get-VxDoctorFixPlan`) -> `{ plan (source 'doctor'), entries:[ repair + findings + items with reason ], manual:[ finding +
  next ], counts }`. The UI (`ui/js/pages/doctor-fix.js`, component of the page doctor) shows it in the ONE preview (`ctx.plan.review` with `groups` = a card per
  repair: reason, risk, duration, restart yes/no, "Nicht rückgängig", "Löscht Dateien"; only `preselect` cards ticked; a section "Das kannst nur du"), runs it with
  `ctx.plan.run` (restore point by policy, journal, verify) and asks the Doktor to look again: `doctor-scan { mode:'full', verify:{ fixIds } }` adds
  `report.verify = Compare-VxDoctorReports before after fixIds`: `fixed`, `done` (the repair ran but its effect cannot be measured - history findings, repair tools),
  `open` (`notFixed` = tried, still reported; `needsYou` = no repair) with `next`, `new`, counts and the headline "x von y Problemen behoben, z brauchen dich".
  A finding's own "Beheben" is the same flow with `only`. "Alles rückgängig" is `plan-undo` of that run (what is not undoable says so on the card).
- **Test mode.** `Add-VxDoctorSimDone` (called by the Plan-Motor in Simulate only) remembers what ran; `Update-VxDoctorSimHeal` lets the fixture PC heal in the next scan -
  never on a real PC. What cannot be healed by the repair in real life (Windows Update reset installs no updates) stays open in the simulation too.
- **Automatic.** The Doktor's Wartungsaufgabe has the flag `autofix` (default OFF, only that item has it; `POST /api/maintenance/schedule { item:'doctor', autofix }`).
  A run (`Invoke-VxDoctorAutoFix`) scans, builds the plan with `auto:true` (fixes with `auto`: safe, nothing deleted, no restart, not long) and - for a scheduled run, which
  never elevates - without what needs administrator rights ("wartet auf dich" in the log); then plan, re-scan, summary in the Wartungsprotokoll and Verlauf. The
  report that the re-scan saves feeds the area dots (`core/Hints.ps1`).
- **Honest by construction.** No registry cleaner, no driver install, no restart by itself, nothing that deletes files without the preview; nothing risky is ever
  in the plan (`doctor` is a source with `risky:false`); the preselection is safe-only; long or restart repairs are ticked by the user.

## 8. Offene Entscheidungen (owner)

| # | question | recommendation (implemented) |
|---|---|---|
| 1 | Name of the undo area: "Rückgängig", "Verlauf" or "Zurück"? | **Rückgängig** — the word already on every button; "Zurück" reads like a back button |
| 2 | Is KI its own area with one page, or a tab of Optimieren? | **Own area** — "frag die KI" is one of the three ways in and must be findable without knowing where it belongs |
| 3 | Should "Pakete" be visible without Erweitert? | **Not yet** — today's page is a builder for people who know the modules; step B's chooser becomes the simple first tab |
| 4 | Does "Erweitert" stay open per area (remembered) or close with the app? | **Remembered per area** — an expert opens it once where he works; a beginner never sees it open |
| 5 | Category switches on their domain page (Netzwerk TCP/IP, Spiele-Tweaks) or only on Anpassungen? | **Only on Anpassungen**, domain pages link with the category preselected — one switch, one place |
| 6 | Remove the HTTP job types `apply` / `revert` / `restore` / `lab-net` / `lab-bufferbloat` entirely? | **Keep as primitives** for one release (older callers, tests), no UI use; remove in 4.1 |

## 9. What only real Windows can confirm

Nothing in step A adds a new kind of system access: the Plan-Motor calls the same engine functions as the old
`apply` / `revert` / `restore` jobs. To confirm on the owner's PC: a mixed plan (on + off + clean-up) under
Windows PowerShell 5.1 writes ONE journal and "Alles rückgängig" restores it in one job; the restore point policy
fires once per run exactly as before; a `settings.json` written by 3.0.0 with `uiMode: "profi"` opens with
Erweitert on everywhere; the tray menu of VELOX.exe (jobs `score-check`, `maintenance-run`) is unaffected; the
sidebar and the tab bar at 125 % / 150 % display scaling in WebView2.
