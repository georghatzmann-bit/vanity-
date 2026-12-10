# VELOX - core/Roadmap.ps1
# VELOX 4.1: "Dein Plan" - the ONE introduction of VELOX. It replaced the 4.0 tour (seven pictures of the sidebar): what a new user
# needs is not an explanation of the menu but an order of things to do on THIS PC.
#
# The plan is built from real findings and nothing else: the scan (which safe tweaks of the fitting package are still off), the
# game detection, the PC-Doktor report, the BIOS-Check (and the RAM profile of the scan), the network history. A step exists only
# while one of them says so, the order follows the weight in data/roadmap/roadmap.json, at most five steps. Nothing is invented
# and nothing is started by itself: the plan only names things the catalog / VELOX already do and leads the user there.
#
#   - One version, one plan: the first start of a NEWER version than the stored one (fresh install or update) opens a cycle. The
#     plan is built once the first scan has results and the user has the app (never modal, never blocking - it is a card on Start).
#   - A step is "done" when the finding is gone, wherever the user did it (a package applied elsewhere, a game boosted on Spiele, the
#     BIOS fixed, a network test run) - evaluated live on every read. Skipping a step, "Später" (a small bar) and "Nicht mehr zeigen"
#     are the user's states; all of it lives in hints-<real|sim>.json (key "roadmap"), not in settings.json.
#   - Texts come from rules. With a KI provider set up, the job roadmap-words may re-phrase the texts of the OPEN steps (never add,
#     remove or reorder one; every number must come from the facts) - the card then says who phrased it. Without a provider the
#     card never claims KI.
#   - Updaters get one extra block, "Neu in 4.1", inside the same card (data/roadmap/roadmap.json releases; an item only when the
#     feature it names exists: preset / job).
#   - Hints the open steps cover are marked covered, so "Hier zuerst" on Start does not say the same thing twice.
#
#   Get-VxRoadmapDto             the plan as the UI draws it (builds nothing, but keeps step states current)
#   Invoke-VxRoadmapBuild        builds the steps of this version's plan once the scan has results (POST action "build")
#   Set-VxRoadmapAction          build | open | later | hide | close | skip-step | unskip-step | dismiss-new | restart
#   Get-VxRoadmapCoveredHintIds  hint ids an open step already speaks about (used by Get-VxHintsDto)
#   Invoke-VxRoadmapWordsJob     job roadmap-words: KI wording of the open steps
#   Invoke-VxRoadmapApi          GET /api/roadmap, POST /api/roadmap { action, id? }
#
# Data shape: docs/V4-SPEED-HINTS.md (section "Dein Plan"). Only function definitions.

# ------------------------------------------------------------------ data, version, state

function Get-VxRoadmapData {
    $ctx = $global:VxCtx
    if ($ctx.ContainsKey('RoadmapData') -and $null -ne $ctx.RoadmapData) { return $ctx.RoadmapData }
    $f = [IO.Path]::Combine([string]$ctx.DataDir, 'roadmap', 'roadmap.json')
    if (-not [IO.File]::Exists($f)) { $f = [IO.Path]::Combine([IO.Path]::Combine([string]$ctx.AppRoot, 'data'), 'roadmap', 'roadmap.json') }
    $d = Read-VxJsonFile $f
    $ctx.RoadmapData = $d
    return $d
}

# The version tests may fake (only in simulate mode, never on a real Windows PC).
function Get-VxRoadmapVersion {
    $ctx = $global:VxCtx
    $v = [string]$ctx.Version
    if ($ctx.Simulate -or -not $ctx.Windows) {
        $o = [Environment]::GetEnvironmentVariable('VELOX_ROADMAP_VERSION')
        if ($o -match '^\d+\.\d+\.\d+$') { $v = $o }
    }
    return $v
}

function ConvertTo-VxRoadmapVersion([string]$Text) {
    $o = $null
    if ([version]::TryParse([string]$Text, [ref]$o)) { return $o }
    return $null
}

# $A is older than $B (an unreadable or empty version counts as older than everything).
function Test-VxRoadmapOlder([string]$A, [string]$B) {
    $b = ConvertTo-VxRoadmapVersion $B
    if ($null -eq $b) { return $false }
    $a = ConvertTo-VxRoadmapVersion $A
    if ($null -eq $a) { return $true }
    return ($a -lt $b)
}

function New-VxRoadmapState {
    return @{
        version = ''; kind = 'fresh'; fromVersion = ''; status = 'none'
        createdAt = ''; completedAt = ''; closedAt = ''
        neverShow = $false; whatsNewDismissed = $false
        steps = @(); already = @()
        words = $null; wordsTried = ''
    }
}

# The stored state (memory = the hints store of this mode), completed with defaults.
function Get-VxRoadmapState {
    $store = Get-VxHintsStore
    $d = New-VxRoadmapState
    if ($store.roadmap -is [hashtable]) { foreach ($k in @($store.roadmap.Keys)) { $d[$k] = $store.roadmap[$k] } }
    $store.roadmap = $d
    return $d
}

function Save-VxRoadmapState { Save-VxHintsStore }

# A new version opens a new cycle: nothing built yet ('pending'), steps and wording forgotten, "Nicht mehr zeigen" kept.
# fresh = nothing was set up before this start; update = the user already had VELOX (the first-start wizard was done).
function Update-VxRoadmapCycle {
    $ctx = $global:VxCtx
    $r = Get-VxRoadmapState
    $cur = Get-VxRoadmapVersion
    if ($r.version -and -not (Test-VxRoadmapOlder ([string]$r.version) $cur)) { return $r }
    $kind = 'fresh'; $from = ''
    if ($r.version) { $kind = 'update'; $from = [string]$r.version }
    else {
        $setup = $null
        try { $setup = $ctx.Settings.setup } catch { $setup = $null }
        if ($setup -is [hashtable] -and [bool]$setup.done) { $kind = 'update'; $from = [string]$setup.version }
    }
    $r.version = $cur; $r.kind = $kind; $r.fromVersion = $from
    $r.createdAt = ''; $r.completedAt = ''; $r.closedAt = ''
    $r.steps = @(); $r.already = @(); $r.words = $null; $r.wordsTried = ''; $r.whatsNewDismissed = $false
    $r.status = 'pending'
    if ([bool]$r.neverShow) { $r.status = 'hidden' }
    $ctx.RoadmapJustCompleted = $false
    Save-VxRoadmapState
    return $r
}

# ------------------------------------------------------------------ facts (what the plan is built from; reads only, starts nothing)

function Get-VxRoadmapGameNames($Store) {
    $g = $Store.games
    if (-not ($g -is [hashtable])) { return @() }
    $all = @(@(Get-VxProp $g 'known' @()) + @(Get-VxProp $g 'pending' @()) | ForEach-Object { [string]$_ } | Where-Object { $_ })
    $seen = @{}; $out = New-Object System.Collections.Generic.List[string]
    foreach ($n in $all) { $k = $n.ToLowerInvariant(); if (-not $seen.ContainsKey($k)) { $seen[$k] = $true; $out.Add($n) } }
    return $out.ToArray()
}

function Get-VxRoadmapBoostedNames {
    $out = @{}
    foreach ($g in @($global:VxCtx.Settings.games)) {
        $n = [string](Get-VxProp $g 'name' '')
        if ($n) { $out[$n.ToLowerInvariant()] = $true }
    }
    return $out
}

# Open BIOS points: the RAM profile of the scan (XMP / EXPO off) plus what the last BIOS-Check found (todo ids).
function Get-VxRoadmapBiosFacts($Store) {
    $ctx = $global:VxCtx
    $ids = New-Object System.Collections.Generic.List[string]
    $rp = ''; $conf = ''
    try {
        $ram = Get-VxProp $ctx.State.profile 'ram'
        $rp = [string](Get-VxProp $ram 'profile'); $conf = [string](Get-VxProp $ram 'profileConfidence')
    } catch { $null = $_ }
    if ($rp -eq 'off' -and (@('high', 'medium') -contains $conf)) { $ids.Add('ram-profile') }
    $b = $Store.bios
    $known = ($b -is [hashtable])
    $high = 0; $games = @()
    if ($known) {
        foreach ($i in @(Get-VxProp $b 'todoIds' @())) { if (-not $ids.Contains([string]$i)) { $ids.Add([string]$i) } }
        $high = [int](Get-VxProp $b 'high' 0)
        $games = @(@(Get-VxProp $b 'games' @()) | ForEach-Object { [string]$_ })
    }
    return @{ known = $known; ids = $ids.ToArray(); high = $high; games = $games; todo = $(if ($known) { [int](Get-VxProp $b 'todo' 0) } else { 0 }) }
}

# The first area of the last PC-Doktor report that is graded bad (not older than the limit of the hints).
function Get-VxRoadmapDoctorFacts {
    $rep = $null
    try { $rep = Get-VxDoctorLast } catch { $rep = $null }
    if ($null -eq $rep) { return @{ known = $false; bad = $null; grades = @{} } }
    $hd = Get-VxHintsData
    $max = [int](Get-VxProp (Get-VxProp $hd 'settings') 'doctorMaxAgeDays' 90)
    try { $d = ConvertTo-VxDrDate (Get-VxProp $rep 'scanned'); if ($null -ne $d -and ((Get-Date) - $d).TotalDays -gt $max) { return @{ known = $false; bad = $null; grades = @{} } } } catch { $null = $_ }
    $grades = @{}; $bad = $null
    foreach ($a in @(Get-VxProp $rep 'areas' @())) {
        if ([string]$a.id -eq 'velox') { continue }
        $grades[[string]$a.id] = [string]$a.grade
        if ($null -eq $bad -and [string]$a.grade -eq 'bad') { $bad = @{ id = [string]$a.id; title = [string]$a.title; summary = [string]$a.summary } }
    }
    return @{ known = $true; bad = $bad; grades = $grades }
}

function Get-VxRoadmapNetFacts {
    $items = @()
    try { $items = @(Get-VxNetHistory) } catch { $items = @() }
    if ($items.Count -eq 0) { return @{ known = $false; at = ''; days = $null; tone = '' } }
    # pwsh 7 reads ISO strings of a JSON file as DateTime, Windows PowerShell 5.1 as text: keep ISO text either way
    $raw = Get-VxProp $items[0] 'at'
    $at = ''
    if ($raw -is [datetime]) { $at = [string](ConvertTo-VxIsoText $raw) } else { $at = [string]$raw }
    $days = $null
    try { $days = [int][math]::Floor(((Get-Date) - [datetime]::Parse($at, [Globalization.CultureInfo]::InvariantCulture)).TotalDays) } catch { $days = $null }
    return @{ known = $true; at = $at; days = $days; tone = [string](Get-VxProp (Get-VxProp $items[0] 'verdict') 'tone') }
}

# The newest package run that is still on the PC (a package, "PC optimieren" or the first-start wizard).
function Get-VxRoadmapPackageRun {
    $runs = @()
    try { $runs = @(Get-VxPlanRuns) } catch { $runs = @() }
    foreach ($x in $runs) {
        if (@('auto', 'package', 'setup', 'maximum') -notcontains [string](Get-VxProp $x 'source')) { continue }
        if ([bool](Get-VxProp $x 'undone' $false)) { continue }
        return $x
    }
    return $null
}

function Get-VxRoadmapFacts {
    $store = Get-VxHintsStore
    $games = @(Get-VxRoadmapGameNames $store)
    $boosted = Get-VxRoadmapBoostedNames
    $ctx = $global:VxCtx
    $fc = $null
    try { $fc = Get-VxProp $ctx.State 'foreignCount' $null } catch { $fc = $null }
    $temp = $null
    try { $temp = Get-VxProp $ctx.State.profile 'tempMB' $null } catch { $temp = $null }
    return @{
        foreign = @{ known = ($null -ne $fc); count = $(if ($null -ne $fc) { [int]$fc } else { 0 }); resetAt = [string](Get-VxProp $store.detweak 'at' '') }
        cleanup = @{ tempMB = $(if ($null -ne $temp) { [int]$temp } else { $null }); at = [string](Get-VxProp $store.cleanup 'at' '') }
        recommend = (Get-VxRecommendOpen)
        games = @{ known = ($store.games -is [hashtable]); names = $games; boosted = $boosted }
        bios = (Get-VxRoadmapBiosFacts $store)
        doctor = (Get-VxRoadmapDoctorFacts)
        net = (Get-VxRoadmapNetFacts)
        packageRun = (Get-VxRoadmapPackageRun)
    }
}

# ------------------------------------------------------------------ steps

function Join-VxRoadmapNames([string[]]$Names, [int]$Max) {
    $a = @($Names)
    if ($a.Count -eq 0) { return '' }
    if ($a.Count -le $Max) { return (Join-VxGermanList $a) }
    $rest = $a.Count - ($Max - 1)
    $first = @($a | Select-Object -First ($Max - 1))
    return ((($first -join ', ') + ' und ' + [string]$rest + ' weitere'))
}

function Get-VxRoadmapBiosLabels([string[]]$Ids, $Kind) {
    $labels = Get-VxProp $Kind 'labels'
    $out = New-Object System.Collections.Generic.List[string]
    $other = 0
    foreach ($id in @($Ids)) {
        $l = [string](Get-VxProp $labels ([string]$id))
        if ($l) { $out.Add($l) } else { $other++ }
    }
    if ($other -gt 0) { $out.Add((Format-VxHintText ([string](Get-VxProp $labels 'other')) @{ n = $other })) }
    return $out.ToArray()
}

# The steps this PC's findings call for, most useful first (stored snapshot per step: id, kind, weight, data).
function Select-VxRoadmapSteps($Facts) {
    $data = Get-VxRoadmapData
    $set = Get-VxProp $data 'settings'
    $kinds = Get-VxProp $data 'kinds'
    $out = New-Object System.Collections.ArrayList
    $now = Get-VxNowIso
    $add = { param($Id, $Weight, $Info) [void]$out.Add(@{ id = $Id; kind = $Id; weight = [int]$Weight; skipped = $false; doneAt = ''; createdAt = $now; data = $Info }) }
    # the chain the owner wants: Fremd-Tweaks zurücksetzen -> aufräumen -> optimieren (Paket) -> Spiele -> BIOS -> Netzwerk
    if ([int]$Facts.foreign.count -gt 0) {
        & $add 'detweak' ([int](Get-VxProp (Get-VxProp $kinds 'detweak') 'weight' 110)) @{ n = [int]$Facts.foreign.count }
    }
    $minTemp = [int](Get-VxProp $set 'cleanupMinTempMB' 500)
    if ($null -ne $Facts.cleanup.tempMB -and [int]$Facts.cleanup.tempMB -ge $minTemp) {
        & $add 'cleanup' ([int](Get-VxProp (Get-VxProp $kinds 'cleanup') 'weight' 105)) @{ tempMB = [int]$Facts.cleanup.tempMB }
    }
    $min = [int](Get-VxProp $set 'recommendedMin' 3)
    $rec = $Facts.recommend
    if ($null -ne $rec -and @($rec.open).Count -ge $min) {
        & $add 'package' ([int](Get-VxProp (Get-VxProp $kinds 'package') 'weight' 100)) @{ preset = [string]$rec.name; key = [string]$rec.key; n = @($rec.open).Count }
    }
    $bad = $Facts.doctor.bad
    if ($null -ne $bad) {
        & $add 'doctor' ([int](Get-VxProp (Get-VxProp $kinds 'doctor') 'weight' 90)) @{ area = [string]$bad.id; title = [string]$bad.title; summary = [string]$bad.summary }
    }
    $open = @($Facts.games.names | Where-Object { -not $Facts.games.boosted.ContainsKey($_.ToLowerInvariant()) })
    if ($open.Count -gt 0) {
        & $add 'games' ([int](Get-VxProp (Get-VxProp $kinds 'games') 'weight' 80)) @{ names = $open }
    }
    $bf = $Facts.bios
    if (@($bf.ids).Count -gt 0) {
        $w = [int](Get-VxProp (Get-VxProp $kinds 'bios') 'weight' 70)
        & $add 'bios' $w @{ ids = @($bf.ids); games = @($bf.games) }
    }
    $nf = $Facts.net
    $oldDays = [int](Get-VxProp $set 'netOldDays' 30)
    if (-not $nf.known -or ($null -ne $nf.days -and [int]$nf.days -ge $oldDays)) {
        & $add 'network' ([int](Get-VxProp (Get-VxProp $kinds 'network') 'weight' 50)) @{ lastDays = $nf.days }
    }
    $max = [int](Get-VxProp $set 'maxSteps' 5)
    return @($out.ToArray() | Sort-Object @{ Expression = { [int]$_.weight }; Descending = $true } | Select-Object -First $max)
}

# What a stored step is right now: done (the finding is gone, wherever it was fixed) and the texts with live values.
function Get-VxRoadmapStepNow($Step, $Facts, $Kinds, $Set) {
    $kind = Get-VxProp $Kinds ([string]$Step.kind)
    $d = $Step.data
    $title = [string](Get-VxProp $kind 'title'); $text = [string](Get-VxProp $kind 'text')
    $done = $false; $sig = ''
    $maxNames = [int](Get-VxProp $Set 'maxGameNames' 3)
    switch ([string]$Step.kind) {
        'detweak' {
            $n = [int](Get-VxProp $d 'n' 0)
            if ($Facts.foreign.known) { if ([int]$Facts.foreign.count -gt 0) { $n = [int]$Facts.foreign.count } }
            # gone = nothing foreign left, or the user reset values after the plan was built (some may stay on purpose)
            if (($Facts.foreign.known -and [int]$Facts.foreign.count -eq 0) -or ([string]$Facts.foreign.resetAt -and [string]$Facts.foreign.resetAt -gt [string]$Step.createdAt)) { $done = $true }
            $text = Format-VxHintText $text @{ n = $n }
            $sig = [string]$n
        }
        'cleanup' {
            $mb = [int](Get-VxProp $d 'tempMB' 0)
            $minTemp = [int](Get-VxProp $Set 'cleanupMinTempMB' 500)
            if ($null -ne $Facts.cleanup.tempMB) { if ([int]$Facts.cleanup.tempMB -ge 1) { $mb = [int]$Facts.cleanup.tempMB } }
            if (([string]$Facts.cleanup.at -and [string]$Facts.cleanup.at -gt [string]$Step.createdAt) -or ($null -ne $Facts.cleanup.tempMB -and [int]$Facts.cleanup.tempMB -lt $minTemp)) { $done = $true }
            $size = ('{0} MB' -f $mb)
            if ($mb -ge 1024) { $size = ('{0} GB' -f ([math]::Round($mb / 1024, 1)).ToString([Globalization.CultureInfo]::GetCultureInfo('de-DE'))) }
            $text = Format-VxHintText $text @{ size = $size }
            $sig = [string]$mb
        }
        'package' {
            $rec = $Facts.recommend
            $min = [int](Get-VxProp $Set 'recommendedMin' 3)
            $n = [int](Get-VxProp $d 'n' 0); $preset = [string](Get-VxProp $d 'preset')
            if ($null -ne $rec) {
                $n = @($rec.open).Count
                if ($n -ge 1) { $preset = [string]$rec.name }
                if ($n -lt $min) { $done = $true }
            }
            $tpl = $text
            # on a desktop the bigger package "Maximum" exists as well (only when this version has it)
            $desk = $true
            try { $desk = -not (Test-VxIsLaptop $global:VxCtx.State.profile) } catch { $desk = $true }
            if ($desk -and [string](Get-VxProp $kind 'textDesktop') -and $null -ne (Get-VxPresetEntry 'maximum')) { $tpl = [string](Get-VxProp $kind 'textDesktop') }
            $text = Format-VxHintText $tpl @{ n = $n; preset = $preset }
            $sig = [string]$n + '|' + $preset
        }
        'doctor' {
            $title = Format-VxHintText $title @{ area = [string](Get-VxProp $d 'title') }
            $text = Format-VxHintText $text @{ summary = [string](Get-VxProp $d 'summary') }
            $dr = $Facts.doctor
            if ($dr.known) { $g = [string](Get-VxProp $dr.grades ([string](Get-VxProp $d 'area'))); if ($g -and $g -ne 'bad') { $done = $true } }
            $sig = [string](Get-VxProp $d 'area') + '|' + [string](Get-VxProp $d 'summary')
        }
        'games' {
            $names = @(@(Get-VxProp $d 'names' @()) | ForEach-Object { [string]$_ })
            $left = @($names | Where-Object { -not $Facts.games.boosted.ContainsKey($_.ToLowerInvariant()) })
            # done once the first few games are boosted (a library of twenty is not twenty clicks): all of them when there are three or fewer
            $need = [math]::Min($names.Count, [int](Get-VxProp $Set 'gamesDoneAt' 3))
            if (($names.Count - $left.Count) -ge $need) { $done = $true }
            if ($left.Count -eq 0) { $left = $names }
            $text = Format-VxHintText $text @{ names = (Join-VxRoadmapNames $left $maxNames) }
            $sig = ($left -join ',')
        }
        'bios' {
            $ids = @(@(Get-VxProp $d 'ids' @()) | ForEach-Object { [string]$_ })
            $nowIds = @($Facts.bios.ids)
            if ($nowIds.Count -eq 0) { $done = $true } else { $ids = $nowIds }
            $labels = @(Get-VxRoadmapBiosLabels $ids $kind)
            $items = Join-VxGermanList $labels
            $gm = @(@(Get-VxProp $d 'games' @()) | ForEach-Object { [string]$_ })
            if (-not $done -and @($Facts.bios.games).Count -gt 0) { $gm = @($Facts.bios.games) }
            $tpl = [string](Get-VxProp $kind 'text')
            if ($gm.Count -gt 0) { $tpl = [string](Get-VxProp $kind 'textGames') }
            elseif ((Get-VxJobTypes) -contains 'bios-plan') { $tpl = [string](Get-VxProp $kind 'textPlan') }
            $title = Format-VxHintText $title @{ items = $items }
            $text = Format-VxHintText $tpl @{ items = $items; games = (Join-VxRoadmapNames $gm 2) }
            $sig = ($ids -join ',')
        }
        'network' {
            $nf = $Facts.net
            if ($nf.known -and [string]$nf.at -and [string]$nf.at -gt [string]$Step.createdAt) { $done = $true }
            $sig = 'net'
        }
    }
    return @{ done = $done; title = $title; text = $text; sig = $sig }
}

# Lines for what is already done when the plan is built ("Schon erledigt: ...").
function Get-VxRoadmapAlready($Facts, $Steps) {
    $data = Get-VxRoadmapData
    $al = Get-VxProp $data 'already'
    $out = New-Object System.Collections.Generic.List[string]
    $kinds = @($Steps | ForEach-Object { [string]$_.kind })
    if ($kinds -notcontains 'detweak' -and $Facts.foreign.known -and [int]$Facts.foreign.count -eq 0) { $out.Add([string](Get-VxProp $al 'detweak')) }
    if ($kinds -notcontains 'package' -and $null -ne $Facts.packageRun) {
        $out.Add((Format-VxHintText ([string](Get-VxProp $al 'package')) @{ label = [string](Get-VxProp $Facts.packageRun 'label') }))
    }
    if ($kinds -notcontains 'games' -and $Facts.games.names.Count -gt 0) { $out.Add([string](Get-VxProp $al 'games')) }
    if ($kinds -notcontains 'bios' -and $Facts.bios.known -and $Facts.bios.todo -eq 0 -and @($Facts.bios.ids).Count -eq 0) { $out.Add([string](Get-VxProp $al 'bios')) }
    return $out.ToArray()
}

# ------------------------------------------------------------------ "Neu in 4.1"

function Test-VxRoadmapRequires($Item) {
    foreach ($req in @(Get-VxProp $Item 'requires' @())) {
        $r = [string]$req
        if ($r -like 'preset:*') {
            $e = $null
            try { $e = Get-VxPresetEntry ($r.Substring(7)) } catch { $e = $null }
            if ($null -eq $e) { return $false }
        } elseif ($r -like 'job:*') {
            if ((Get-VxJobTypes) -notcontains $r.Substring(4)) { return $false }
        }
    }
    return $true
}

# The block for an update: the newest release between the stored version and this one; items only when their feature exists.
function Get-VxRoadmapWhatsNew($State) {
    if ([string]$State.kind -ne 'update' -or [bool]$State.whatsNewDismissed) { return $null }
    $cur = [string]$State.version
    $best = $null
    foreach ($rel in @(Get-VxProp (Get-VxRoadmapData) 'releases' @())) {
        $since = [string](Get-VxProp $rel 'since')
        if (Test-VxRoadmapOlder $cur $since) { continue }                                  # not part of this version yet
        if ([string]$State.fromVersion -and -not (Test-VxRoadmapOlder ([string]$State.fromVersion) $since)) { continue }   # the user already had it
        if ($null -eq $best -or (Test-VxRoadmapOlder ([string](Get-VxProp $best 'since')) $since)) { $best = $rel }
    }
    if ($null -eq $best) { return $null }
    $items = New-Object System.Collections.ArrayList
    foreach ($it in @(Get-VxProp $best 'items' @())) {
        if (-not (Test-VxRoadmapRequires $it)) { continue }
        [void]$items.Add([ordered]@{ id = [string]$it.id; title = [string]$it.title; text = [string]$it.text; page = [string](Get-VxProp $it 'page' '') })
    }
    if ($items.Count -eq 0) { return $null }
    return [ordered]@{ title = [string](Get-VxProp $best 'title'); since = [string](Get-VxProp $best 'since'); items = $items.ToArray() }
}

# ------------------------------------------------------------------ build + live state

# Builds this version's plan once the first scan has results. Safe to call again and again (it does nothing unless 'pending').
function Invoke-VxRoadmapBuild([switch]$Force) {
    $ctx = $global:VxCtx
    $r = Update-VxRoadmapCycle
    if ($Force) { $r.neverShow = $false; $r.status = 'pending'; $r.steps = @(); $r.already = @(); $r.words = $null; $r.wordsTried = ''; $r.completedAt = ''; $r.closedAt = ''; $r.createdAt = ''; $ctx.RoadmapJustCompleted = $false }
    if ([string]$r.status -ne 'pending') { return $r }
    if ($null -eq $ctx.State -or $null -eq $ctx.State.profile -or -not $ctx.State.lastScan) { return $r }
    $facts = Get-VxRoadmapFacts
    $steps = @(Select-VxRoadmapSteps $facts)
    $r.steps = $steps
    $r.already = @(Get-VxRoadmapAlready $facts $steps)
    $r.createdAt = Get-VxNowIso
    # a step that was just built must not already look "done by a network test from before": its clock starts now
    foreach ($s in $r.steps) { $s.createdAt = $r.createdAt }
    if ($steps.Count -eq 0 -and $null -eq (Get-VxRoadmapWhatsNew $r)) { $r.status = 'done'; $r.closedAt = $r.createdAt }
    else { $r.status = 'open' }
    Save-VxRoadmapState
    Write-VxFileLog 'info' ("Dein Plan ({0}, {1}): {2} Schritte" -f [string]$r.version, [string]$r.kind, $steps.Count)
    return $r
}

# Every read re-evaluates the open steps against the PC as it is now: a step ticks itself, the plan closes itself when nothing is left.
function Update-VxRoadmapLive($State) {
    $ctx = $global:VxCtx
    $data = Get-VxRoadmapData
    $kinds = Get-VxProp $data 'kinds'; $set = Get-VxProp $data 'settings'
    $facts = Get-VxRoadmapFacts
    $rows = New-Object System.Collections.ArrayList
    $changed = $false
    foreach ($s in @($State.steps)) {
        $now = Get-VxRoadmapStepNow $s $facts $kinds $set
        $rowState = 'todo'
        if ([bool]$s.skipped) { $rowState = 'skipped' }
        elseif ($now.done) { $rowState = 'done' }
        if ($now.done -and -not [string]$s.doneAt) { $s.doneAt = Get-VxNowIso; $changed = $true }
        if (-not $now.done -and [string]$s.doneAt) { $s.doneAt = ''; $changed = $true }
        [void]$rows.Add(@{ step = $s; now = $now; state = $rowState })
    }
    # all steps done or skipped: the plan is complete (it stays on Start as a closing card until the user closes it or restarts the app)
    if (@('open', 'later') -contains [string]$State.status -and $rows.Count -gt 0 -and @($rows | Where-Object { $_.state -eq 'todo' }).Count -eq 0) {
        $State.status = 'done'; $State.completedAt = Get-VxNowIso; $ctx.RoadmapJustCompleted = $true; $changed = $true
    }
    if ($changed) { Save-VxRoadmapState }
    return $rows.ToArray()
}

function Get-VxRoadmapProviderLabel($Words) {
    if ($null -eq $Words) { return '' }
    return (Get-VxAiProviderName ([string](Get-VxProp $Words 'provider')))
}

# ------------------------------------------------------------------ the DTO

function Get-VxRoadmapDto {
    $ctx = $global:VxCtx
    $data = Get-VxRoadmapData
    $kinds = Get-VxProp $data 'kinds'
    $r = Update-VxRoadmapCycle
    $rows = @()
    if (@('open', 'later', 'done') -contains [string]$r.status -and @($r.steps).Count -gt 0) { $rows = @(Update-VxRoadmapLive $r) }
    $words = $r.words
    $steps = New-Object System.Collections.ArrayList
    $todoSig = New-Object System.Collections.Generic.List[string]
    $aiAll = $true; $aiAny = $false
    foreach ($x in $rows) {
        $s = $x.step; $now = $x.now; $kind = Get-VxProp $kinds ([string]$s.kind)
        $text = [string]$now.text
        $ai = $false
        if ($x.state -eq 'todo') {
            $todoSig.Add([string]$s.id + '=' + [string]$now.sig)
            $w = $null
            if ($null -ne $words) { $w = Get-VxProp (Get-VxProp $words 'steps') ([string]$s.id) }
            if ($w -and [string](Get-VxProp (Get-VxProp $words 'sigs') ([string]$s.id)) -eq [string]$now.sig) { $text = [string]$w; $ai = $true; $aiAny = $true } else { $aiAll = $false }
        }
        [void]$steps.Add([ordered]@{
                id = [string]$s.id; kind = [string]$s.kind; title = [string]$now.title; text = $text; cta = [string](Get-VxProp $kind 'cta' 'Jetzt machen')
                page = [string](Get-VxProp $kind 'page'); action = [string](Get-VxProp $kind 'action' 'page'); state = [string]$x.state
                weight = [int]$s.weight; ai = $ai; doneAt = [string]$s.doneAt; evidence = $s.data
            })
    }
    $isNew = ($r.kind -eq 'update')
    $intro = [string](Get-VxProp (Get-VxProp $data 'intro') $(if ($isNew) { 'update' } else { 'fresh' }))
    if ($rows.Count -eq 0) { $intro = [string](Get-VxProp (Get-VxProp $data 'intro') 'empty') }
    $introAi = $false
    if ($null -ne $words -and [string](Get-VxProp $words 'intro') -and [string](Get-VxProp $words 'introSig') -eq ($todoSig -join '|') -and $todoSig.Count -gt 0) { $intro = [string]$words.intro; $introAi = $true }
    $done = @($steps | Where-Object { $_.state -eq 'done' }).Count
    $skipped = @($steps | Where-Object { $_.state -eq 'skipped' }).Count
    $aiUsed = ($aiAny -or $introAi)
    $sigAll = ($todoSig -join '|')
    $fully = ($todoSig.Count -gt 0 -and $aiAll -and $introAi)
    $needsWords = ($todoSig.Count -gt 0 -and -not $fully -and [string]$r.wordsTried -ne $sigAll -and @('open', 'later') -contains [string]$r.status)
    $closing = $null
    if ([string]$r.status -eq 'done' -and [bool]$ctx.RoadmapJustCompleted -and $steps.Count -gt 0) {
        $c = Get-VxProp (Get-VxProp $data 'closing') $(if ($done -gt 0) { 'done' } else { 'skipped' })
        $closing = [ordered]@{ title = [string]$c.title; text = [string]$c.text; doneCount = $done }
    }
    $status = [string]$r.status
    return [ordered]@{
        version = [string]$r.version
        state = [ordered]@{
            status = $status; offered = (@('open', 'later') -contains $status -or $null -ne $closing)
            kind = [string]$r.kind; fromVersion = [string]$r.fromVersion; createdAt = [string]$r.createdAt
            neverShow = [bool]$r.neverShow; closing = ($null -ne $closing)
        }
        title = [string](Get-VxProp $data 'title')
        intro = $intro
        steps = $steps.ToArray()
        progress = [ordered]@{ done = $done; skipped = $skipped; total = $steps.Count; left = ($steps.Count - $done - $skipped) }
        already = @($r.already)
        whatsNew = (Get-VxRoadmapWhatsNew $r)
        outro = (Get-VxProp $data 'outro')
        closing = $closing
        ai = [ordered]@{ used = $aiUsed; provider = $(if ($aiUsed) { [string](Get-VxProp $words 'provider') } else { '' }); providerName = $(if ($aiUsed) { Get-VxRoadmapProviderLabel $words } else { '' }); model = $(if ($aiUsed) { [string](Get-VxProp $words 'model') } else { '' }); at = $(if ($aiUsed) { [string](Get-VxProp $words 'at') } else { '' }) }
        wording = [ordered]@{ needed = $needsWords; steps = @($todoSig.ToArray() | ForEach-Object { ([string]$_).Split('=')[0] }) }
    }
}

# Hint ids the open (or skipped) steps already speak about. Only while the plan is on Start (open or later).
function Get-VxRoadmapCoveredHintIds {
    $r = $null
    try { $r = Get-VxRoadmapState } catch { return @() }
    if (@('open', 'later') -notcontains [string]$r.status) { return @() }
    $kinds = Get-VxProp (Get-VxRoadmapData) 'kinds'
    $facts = $null
    $out = New-Object System.Collections.Generic.List[string]
    foreach ($s in @($r.steps)) {
        if ([string]$s.doneAt) { continue }
        foreach ($h in @(Get-VxProp (Get-VxProp $kinds ([string]$s.kind)) 'hints' @())) { $out.Add([string]$h) }
    }
    return $out.ToArray()
}

# ------------------------------------------------------------------ the user's actions

function Set-VxRoadmapAction([string]$Action, [string]$Id = '') {
    $ctx = $global:VxCtx
    switch ($Action) {
        'build' { $null = Invoke-VxRoadmapBuild }
        'restart' { $null = Invoke-VxRoadmapBuild -Force }
        default {
            $r = Update-VxRoadmapCycle
            $status = [string]$r.status
            switch ($Action) {
                'later' { if (@('open', 'later') -contains $status) { $r.status = 'later' } }
                'open' { if (@('open', 'later') -contains $status) { $r.status = 'open' } }
                'hide' { $r.status = 'hidden'; $r.neverShow = $true; $ctx.RoadmapJustCompleted = $false }
                'close' { if (@('open', 'later', 'done') -contains $status) { $r.status = 'done'; if (-not [string]$r.closedAt) { $r.closedAt = Get-VxNowIso } }; $ctx.RoadmapJustCompleted = $false }
                'dismiss-new' { $r.whatsNewDismissed = $true }
                'skip-step' { foreach ($s in @($r.steps)) { if ([string]$s.id -eq $Id) { $s.skipped = $true } } }
                'unskip-step' { foreach ($s in @($r.steps)) { if ([string]$s.id -eq $Id) { $s.skipped = $false } } if ([string]$r.status -eq 'done' -and -not [string]$r.closedAt) { $r.status = 'open'; $r.completedAt = '' } }
                default { throw 'Unbekannte Aktion.' }
            }
            Save-VxRoadmapState
        }
    }
    return (Get-VxRoadmapDto)
}

# ------------------------------------------------------------------ KI wording (job roadmap-words)

function Get-VxRoadmapWordsSchema {
    $str = [ordered]@{ type = 'string' }
    return [ordered]@{
        type = 'object'
        properties = [ordered]@{
            intro = $str
            steps = [ordered]@{ type = 'array'; items = [ordered]@{ type = 'object'; properties = [ordered]@{ id = $str; text = $str }; required = @('id', 'text'); additionalProperties = $false } }
        }
        required = @('intro', 'steps')
        additionalProperties = $false
    }
}

function Get-VxRoadmapWordsRules {
    return @'
VELOX_ROADMAP_WORDS. You write the wording of "Dein Plan", the short personal list of first steps inside VELOX, a Windows 10/11 tweaking tool for gamers. VELOX decides the steps, their order and every fact from the real findings of this PC. You ONLY rephrase; you never add, remove or reorder a step and never recommend anything else.

Rules:
- Answer only with the JSON object of the output schema: {"intro": "...", "steps": [{"id": "...", "text": "..."}]}.
- steps: exactly the ids you are given, in the given order.
- Each text is German, addresses the user as "du", has one or two short sentences (at most 200 characters), is friendly and calm, and says why this step is worth doing on THIS PC. Use only the facts given for that step. Numbers only when they appear in its facts.
- intro: one German sentence, at most 140 characters, that welcomes the user and says what the plan is for. When "kind" is "update" the user has just updated VELOX.
- Never promise FPS, percentages or speed-ups, never say something is guaranteed. No markdown, no emojis, no exclamation marks.
'@
}

# Only wording survives: known ids, sane length, no markdown, no promised numbers, every digit sequence from the step's own facts.
function ConvertTo-VxRoadmapWords($Parsed, $Rows, [string]$Provider, [string]$Model) {
    $facts = @{}
    foreach ($x in @($Rows)) { $facts[[string]$x.id] = ([string]$x.facts + ' ' + [string]$x.rule) }
    $clean = {
        param([string]$T, [int]$Max, [string]$FactText)
        $t = (([string]$T) -replace '\s+', ' ').Trim()
        if ($t.Length -lt 12 -or $t.Length -gt $Max) { return '' }
        if ($t -match '[*#`_\[\]<>{}|]') { return '' }
        if ($t -match '(?i)\d\s*(%|prozent|fps)|\bgarantiert|\bversprochen') { return '' }
        foreach ($m in [regex]::Matches($t, '\d+')) { if ($FactText -notmatch ('(?<!\d)' + [regex]::Escape($m.Value) + '(?!\d)')) { return '' } }
        return $t
    }
    $out = @{ steps = @{}; sigs = @{}; intro = ''; introSig = ''; provider = $Provider; model = $Model; at = (Get-VxNowIso) }
    $items = @(Get-VxProp $Parsed 'steps' @())
    foreach ($x in @($Rows)) {
        $id = [string]$x.id
        $hit = @($items | Where-Object { [string](Get-VxProp $_ 'id') -eq $id })
        if ($hit.Count -eq 0) { continue }
        $t = & $clean ([string](Get-VxProp $hit[0] 'text')) 260 ([string]$facts[$id])
        if ($t) { $out.steps[$id] = $t; $out.sigs[$id] = [string]$x.sig }
    }
    $i = & $clean ([string](Get-VxProp $Parsed 'intro')) 180 ''
    if ($i) { $out.intro = $i }
    return $out
}

# roadmap-words { provider } -> { ok, used, provider, model, steps, reason }. Never fails the app: an unusable answer leaves the rule texts.
function Invoke-VxRoadmapWordsJob($Params) {
    $ctx = $global:VxCtx
    $provider = [string](Get-VxProp $Params 'provider' '')
    if (@('claude-code', 'claude-api', 'groq') -notcontains $provider) { throw ("Unbekannte KI '{0}'." -f $provider) }
    if ($provider -eq 'claude-api' -and -not (Test-VxClaudeKey)) { throw 'Es ist noch kein Claude-API-Key hinterlegt. Trag ihn in den Einstellungen unter „KI“ ein.' }
    if ($provider -eq 'groq' -and -not (Test-VxGroqKey)) { throw 'Es ist noch kein Groq-API-Key hinterlegt. Trag ihn in den Einstellungen unter „KI“ ein – er ist kostenlos (console.groq.com/keys).' }
    $r = Update-VxRoadmapCycle
    if (@('open', 'later') -notcontains [string]$r.status) { return [ordered]@{ ok = $false; used = $false; reason = 'Es gibt gerade keinen offenen Plan.' } }
    $data = Get-VxRoadmapData
    $facts = Get-VxRoadmapFacts
    $kinds = Get-VxProp $data 'kinds'; $set = Get-VxProp $data 'settings'
    $rows = New-Object System.Collections.ArrayList
    foreach ($s in @($r.steps)) {
        if ([bool]$s.skipped) { continue }
        $now = Get-VxRoadmapStepNow $s $facts $kinds $set
        if ($now.done) { continue }
        [void]$rows.Add([ordered]@{ id = [string]$s.id; kind = [string]$s.kind; title = [string]$now.title; rule = [string]$now.text; facts = (ConvertTo-VxJson $s.data); sig = [string]$now.sig })
    }
    if ($rows.Count -eq 0) { return [ordered]@{ ok = $false; used = $false; reason = 'Alle Schritte sind erledigt oder übersprungen.' } }
    $sigAll = (@($rows | ForEach-Object { [string]$_.id + '=' + [string]$_.sig }) -join '|')
    Set-VxProgress 0.4 'Stelle deinen Plan zusammen …'
    $profile = $null
    try { $profile = Get-VxClaudeProfile (Confirm-VxProfile) } catch { $profile = $null }
    $pc = [ordered]@{}
    if ($null -ne $profile) { foreach ($k in @('cpu', 'gpu', 'ram', 'formFactor', 'systemDisk')) { if ($profile.ContainsKey($k)) { $pc[$k] = $profile[$k] } } }
    $payload = [ordered]@{ kind = [string]$r.kind; pc = $pc; steps = @($rows | ForEach-Object { [ordered]@{ id = $_.id; kind = $_.kind; title = $_.title; ruleText = $_.rule; facts = (ConvertFrom-VxJsonText $_.facts) } }) }
    $user = 'Here are the steps of the plan (decided by VELOX) and this PC. Rephrase them.' + "`n`n" + (ConvertTo-VxJson $payload)
    Write-VxLog 'info' 'Nur Hardware-Daten und die Fakten der Schritte gehen an die KI – keine Namen, keine Dateien.'
    $name = Get-VxAiProviderName $provider
    $res = $null
    try {
        $a = Invoke-VxAiStructured -Provider $provider -System (Get-VxRoadmapWordsRules) -Digest '' -Compact '' -User $user -Schema (Get-VxRoadmapWordsSchema) -SchemaName 'velox_roadmap' -MaxTokens 1200 -Effort 'low' -Step ($name + ' formuliert deinen Plan …')
        $w = ConvertTo-VxRoadmapWords $a.parsed @($rows.ToArray()) $provider ([string]$a.model)
        if ($w.steps.Count -eq 0 -and -not $w.intro) { throw 'Die Antwort war nicht brauchbar.' }
        $w.introSig = $sigAll
        $r2 = Get-VxRoadmapState
        $r2.words = $w
        $r2.wordsTried = $sigAll
        Save-VxRoadmapState
        $res = [ordered]@{ ok = $true; used = $true; provider = $provider; model = [string]$a.model; steps = @($w.steps.Keys | Sort-Object); reason = '' }
        Write-VxLog 'ok' ('{0} hat deinen Plan formuliert ({1} Schritte).' -f $name, $w.steps.Count)
    } catch {
        $msg = [string]$_.Exception.Message
        if ($msg -eq 'VX_CANCELLED') { throw }
        $msg = Remove-VxStackText $msg
        Write-VxLog 'warn' ('{0}: {1}' -f $name, $msg)
        $r2 = Get-VxRoadmapState
        $r2.wordsTried = $sigAll
        Save-VxRoadmapState
        $res = [ordered]@{ ok = $false; used = $false; provider = $provider; model = ''; steps = @(); reason = $msg }
    }
    Set-VxProgress 1 'Fertig'
    return $res
}

# ------------------------------------------------------------------ HTTP

function Invoke-VxRoadmapApi($Context, [string]$Method, [string]$Path) {
    if ($Path -ne '/api/roadmap') { return $false }
    if ($Method -eq 'GET') { Send-VxJson $Context 200 (Get-VxRoadmapDto); return $true }
    if ($Method -ne 'POST') { Send-VxError $Context 405 'Methode nicht erlaubt.'; return $true }
    $body = Read-VxBody $Context.Request
    $dto = $null
    try { $dto = Set-VxRoadmapAction ([string](Get-VxProp $body 'action')) ([string](Get-VxProp $body 'id' '')) } catch { Send-VxError $Context 400 ([string]$_.Exception.Message); return $true }
    Send-VxJson $Context 200 $dto
    return $true
}
