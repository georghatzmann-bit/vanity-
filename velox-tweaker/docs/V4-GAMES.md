# VELOX 4 – Spiele (Schritt C, Backend)

Capability `game.library` (page `games`, `data/register.json`): detection v2, own names/logos/manual games, the boost
profile per game (Auto / Angepasst / KI) and the fully automatic KI pipeline. Core files: `core/Extras.ps1` (store
sources, art, `game-boost`), `core/Games.ps1`, `core/GamesBoost.ps1`, `core/GamesAuto.ps1`; data: `data/games/*.json`,
`data/tuner/families/*.json`; tests: `tests/Games.Tests.ps1` (group `gamesv2`), fixtures `tests/fixtures/games/pc4`.

## 1. Detection v2

`games-detect` = the old store sources + two new ones: `signature` (bounded walk, max 7000 folders / 10 s, never into
links, skips Windows/system/cache folders, does not re-enter folders of games already found; roots = every fixed
drive + Downloads/Desktop/Documents/Games of the desktop user + `%LOCALAPPDATA%` + `%APPDATA%`) and `procsig` (running
processes by exe signature, no window needed). Signatures: Unreal `…-Win64/WinGDK/Win32-Shipping.exe` next to
`Engine`/`Content`, known game exe names (tuner schemas + known list), Unity `UnityPlayer.dll` + `<name>_Data`.
Afterwards `Resolve-VxGameIdentity` classifies every game:

* **Family** (`data/games/families.json`: unreal, source, rage, minecraft, unity, generic) – by the tuner schema's `family`
  field, else by weighted markers (exe glob, path regex, dir/file above/beside).
* **Variant** – a known game (tuner schema) found with source `other`/`manual`, i.e. outside its store: keeps the base
  game's family and schema, gets `name = "<Basis> – <Ordnername> (<Staffel>, Version x)"` (folder label with the game's own words
  cut out, version from `Engine\Build\Build.version` `BranchName`, season map in `families.json`). Nothing launcher-specific.
* `detectedBy`: `store:<src>`, `dir-scan`, `exe`, `folder`, `version`, `config`, `process`, `manual`.
* `config`: `{ project, projects[], found, path }` – the Unreal settings folder in the desktop user's profile.
* `tunerKey`: tuner schema id / `f-<family>-<id>` (family template, see below) / `g-<id>`.
* `suggestions[]` in the job result: settings folders in the profile without any exe ("Füge das Spiel von Hand hinzu").

Game DTO additions (old fields unchanged): `family, familyName, familyGame, variant{of,baseName,label,version,season,engine,origin}|null,
version{engine,branch,game,season}, config, detectedBy[], autoName, own{name,logo,family}, hidden, tunerKey, art.source
(store|exe|base|own|none), art.baseId`. Result: `{ games, suggestions, stats{ms,dirsScanned,truncated}, families[] }`.

Tuner: `data/tuner/families/unreal.json` is the schema template for unknown Unreal games (`{project}` in the paths; only keys that
exist in the file are touched); `Get-VxTunerGame('f-unreal-<id>')` builds it for one game from `<data>\games\known.json`;
`Get-VxTunerKnownConfigPaths` includes those files and Steam's `localconfig.vdf`, so Rückgängig accepts their journal entries.

## 2. Own names, logos, manual games – job `game-edit` (writes only `<data>\games`, not "mutating")

`{ op: rename|logo|logo-clear|family|forget|reset|add, id, … }`
* `rename { name }` (≤ 60 chars, `<>"\/|*?:` stripped; empty = back to the detected name)
* `logo { data: base64 | data-URL }` or `{ path }` (local drive path) – validated by magic bytes (PNG/JPG/GIF/WebP/BMP/ICO; **SVG refused**),
  ≤ 2 MB, 16…4096 px, no links; stored as `<data>\games\logos\<id>-<sha10>.<ext>`; served through the existing
  `GET /api/game-art/<id>?kind=icon` (own logo replaces the cover; variants inherit the base game's cover when it is on the PC)
* `family { family|'auto', familyGame? }` – choose the engine family / "this is Fortnite"
* `forget` (manual game: removed; detected game: hidden), `reset`, `add { path, name?, family? }` – manual game with automatic family detection
Result `{ ok, message, game }`.

## 3. Boost profile – jobs `game-profile` (read) and `game-profile-apply` (mutating)

Effects are DATA (`data/games/boost.json`: texts, risk, reversible, measurable, `when` conditions, family `auto` lists, per-game
`add`/`skip`/`online`); overlay/driver/cache data in `advice.json`.

| effect | what | revert |
|---|---|---|
| `priority` / `gpu` / `fso` | IFEO CPU priority, per-app GPU preference, fullscreen-optimisation flag (same code as `game-boost`, `Set-VxGameWindowsJ`) | back to the saved value |
| `config` | the game's settings file through the tuner schema (KB preset for the goal), byte-exact backup | tuner revert (needs the game closed) |
| `tweak:<id>` | the schema's safe catalog tweaks | only those VELOX turned on |
| `shadercache` | documented driver/Windows/Steam shader caches via the cleaning engine's allow-list; one-shot, never in Auto | not restorable, says so |
| `launch` | schema launch options; Steam: written to `localconfig.vdf` only with Steam closed | removes only its own options |
| `dscp` | `New-VxNetQosJ` DSCP 46 for the exe (online games) | `Remove-VxNetQosJ` |
| `session-power/x3d/purge/quiet/timer/apps` | ONE Gaming-Lab rule; the existing watcher reverts it when the game ends | rule removed/restored; never overwrites the user's own rule |
| `overlays`, `driver` | advice only: running overlay/recorder programs with "where to switch off", vendor hints | – |

Levels: `auto` (family + game data ∩ applicable on this PC: X3D dual chiplet, laptop, RAM, online, schema), `custom` (toggles; unticked = auto
pick by default), `ki` (set by the pipeline), `off` (job only: revert everything VELOX applied). Effects that need the game closed
(`config`, `cache`) or Steam closed (`launch`) come back as `waiting` – never as failure.
`game-profile { id, level?, effects?, goal? }` → `{ profile }`; `game-profile-apply { id, level: auto|custom|off, effects?:{id:bool}, goal? }` →
`{ ok, applied[], reverted[], failed[], waiting[{id,why}], notes[], backupId, profile }`. Profile DTO: `{ game, level, goal, goals[], levels[],
groups[], effects[{id,kind,group,label,why,effect,tradeoff,risk,reversible,measurable,sources[],state,selected,auto,applied,byVelox,na,items[],preview?,waiting}],
summary{selected,applied,advice,na,needsGameClosed,running,measurable}, bench, history[], ki, family, hardware, honesty }`.
Effect `state`: `off | will-apply | will-revert | on | waiting | na | advice`.

Measuring: job `game-bench { id, phase: before|after, seconds?, delay? }` (Gaming Lab; tag `boost:<id>:<phase>`) → `{ run, compare }` with the lab's honest
"innerhalb der Messschwankung" text.

## 4. KI pipeline – job `game-auto` (mutating)

`{ id, phase: plan|run|auto|resume|undo|cancel, runId?, goal?, provider?, measure?: auto|skip, seconds?, delay?, confirmed? }` → `{ run }`.
`plan`: tuner analysis → research through the provider layer (web search; `plan.fallback` keeps the reason when it falls back to the
knowledge base) → whitelist filter (schema keys/values, `boost` ids from `boostAllowed`, never cache/config) → run record, nothing changed on the PC.
Only hardware, game name, goal, allowed values and the *build* (engine/game version, season – never a path or folder name) are sent.
`run` (with `confirmed:true`; the one confirmation) / `auto` (plan + run in one call, UI already confirmed): backup → before-measurement (now if
the game runs, else the newest earlier lab run of that exe ≤ 21 days, marked `historic`) → apply (profile extras, then tuner changes; waits while the game runs) →
after-measurement at the next game start → decision by the tuner's rule: keep / take back (waits for the game to close) → `report`.
A historic "before" never reverts on its own (`kept-unverified`). `resume` is called by the UI when `GET /api/games/state` → `pending[].ready`.
Statuses: `planned, waiting-close, waiting-start, waiting-revert, done (outcome kept-better|kept-same|partly-reverted|reverted|kept-unverified|unmeasured), cancelled, undone, failed`.
Run DTO: `{ id, gameId, game, goal, provider, status, statusText, needsConfirm, open, plan{summary,changes[],extras[],extrasFrom,manual[],launch[],rejected[],sources[],sourcesVerified,searches,pagesRead,sent,fallback,offline}, willDo[], steps[{id,label,status,note}], before, after, compare, decision, outcome, report{headline,text,verdict,measured,kept[],reverted[],sources,honesty}, applied, canUndo, log[] }`.
Routes: `GET /api/games/state` (families, levels, goals, `pending[]`, last `runs[]`, `presentMon.ready`, logo limits), `GET /api/games/auto/<runId>`.

## 5. Plan-Motor

Reserved kinds `gameboost` / `gamecfg` are NOT in the engine yet: the profile and the pipeline are their own executors (journal op `game` / `gamecfg` / `netcfg` / `clean`,
everything undoable through the normal restore). Joining them is a follow-up (B/phase 2).

## 6. Phase 2 UI plan (page `games`)

One card per game (logo/name/family chip/variant label, status light): level switch Auto | Angepasst | KI; effect list grouped by `groups`, each row with why/effect/
tradeoff, risk chip, "messbar"/"nicht messbar", source links; "Erweitert" = per-effect toggles, goal picker, tuner/Spielmodus details (those two pages become its Erweitert part);
Vorher messen → Anwenden → Nachher messen; "KI optimiert" button = `game-auto phase plan` → one confirm sheet (`willDo`, changes with sources, rejected) → `run`; run timeline from `steps`;
pending banner from `/api/games/state`. Edit sheet: rename, logo upload (read file → base64 → `game-edit logo`), family picker, "Spiel hinzufügen" (file picker job `pick-file` → `game-edit add`).
