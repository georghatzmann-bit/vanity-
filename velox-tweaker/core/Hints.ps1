# VELOX - core/Hints.ps1
# VELOX 4 step E: "Hier zuerst reinschauen" - hints (the first-start introduction is core/Roadmap.ps1 since 4.1).
#
# A hint exists ONLY while a real finding says so: the last PC-Doktor report, the last BIOS-Check, the update check
# inside that report, the "restart needed" flags, a game the detection found since the user last looked, the last
# network test, or catalogue changes of the chosen package that are not active yet. Nothing is invented; with no
# finding there is no hint. Every hint carries its evidence.
#
#   Get-VxHints                  all hints (visible + dismissed), sorted by priority
#   Get-VxHintsDto               what the UI draws: first hint ("Hier zuerst"), per-area dots/badges, per-page dots
#   Set-VxHintDismissed / Set-VxHintSeen / Reset-VxHints      the user's state (hints-<mode>.json)
#   Update-VxHintsFromJob        called when a job finished: remembers the facts only a job result carries
#   Get-VxRecommendOpen          the safe tweaks of the fitting package that are still off (a hint AND the first step of "Dein Plan")
#   Invoke-VxHintsApi            GET /api/hints, POST /api/hints/dismiss|seen|reset
#
# Data shape: docs/V4-SPEED-HINTS.md. Only function definitions.

# ------------------------------------------------------------------ data + state

function Get-VxHintsData {
    $ctx = $global:VxCtx
    if ($ctx.ContainsKey('HintsData') -and $null -ne $ctx.HintsData) { return $ctx.HintsData }
    $f = [IO.Path]::Combine([string]$ctx.DataDir, 'hints', 'hints.json')
    if (-not [IO.File]::Exists($f)) { $f = [IO.Path]::Combine([IO.Path]::Combine([string]$ctx.AppRoot, 'data'), 'hints', 'hints.json') }
    $d = Read-VxJsonFile $f
    $ctx.HintsData = $d
    return $d
}

function Get-VxHintsFile { return (Get-VxDataPath ('hints-' + (Get-VxModeTag) + '.json')) }

function New-VxHintsStore {
    return @{
        version = 1; dismissed = @{}; seen = @{}
        bios = $null; games = $null; detweak = $null; cleanup = $null
        roadmap = @{}      # "Dein Plan" (core/Roadmap.ps1 keeps its own defaults)
    }
}

# The stored state (memory, else the file of this mode).
function Get-VxHintsStore {
    $ctx = $global:VxCtx
    if ($ctx.ContainsKey('HintsStore') -and $null -ne $ctx.HintsStore) { return $ctx.HintsStore }
    $st = New-VxHintsStore
    $f = Get-VxHintsFile
    if ([IO.File]::Exists($f)) {
        try {
            $l = ConvertTo-VxHashtable (Read-VxJsonFile $f)
            if ($l -is [hashtable]) {
                foreach ($k in @('dismissed', 'seen')) { if ($l[$k] -is [hashtable]) { $st[$k] = $l[$k] } }
                foreach ($k in @('bios', 'games', 'detweak', 'cleanup')) { if ($l[$k] -is [hashtable]) { $st[$k] = $l[$k] } }
                if ($l.roadmap -is [hashtable]) { $st.roadmap = $l.roadmap }
            }
        } catch { Write-VxFileLog 'warn' ('Hinweis-Zustand unlesbar: ' + $_.Exception.Message) }
    }
    $ctx.HintsStore = $st
    return $st
}

function Save-VxHintsStore {
    $st = Get-VxHintsStore
    try { Write-VxJsonFile -Path (Get-VxHintsFile) -InputObject $st } catch { Write-VxFileLog 'warn' ('Hinweis-Zustand nicht gespeichert: ' + $_.Exception.Message) }
}

function Format-VxHintText([string]$Template, $Values) {
    $t = [string]$Template
    foreach ($k in @($Values.Keys)) { $t = $t.Replace('{' + $k + '}', [string]$Values[$k]) }
    return $t
}

# One hint as the UI gets it. $Fp changes when the evidence changes - a dismissed hint then comes back.
function New-VxHint([string]$Id, [string]$Kind, $Values, [string]$Fp, $Evidence) {
    $k = Get-VxProp (Get-VxProp (Get-VxHintsData) 'kinds') $Kind
    if ($null -eq $k) { return $null }
    return [ordered]@{
        id = $Id; kind = $Kind; severity = [string]$k.severity; priority = [int]$k.priority
        area = [string]$k.area; page = [string]$k.page
        title = (Format-VxHintText ([string]$k.title) $Values); text = (Format-VxHintText ([string]$k.text) $Values); cta = [string]$k.cta
        fingerprint = $Fp; evidence = $Evidence
    }
}

# ------------------------------------------------------------------ sources (each reads only what is already known - no scan is started)

function Get-VxHintsFromDoctor($Data) {
    $out = New-Object System.Collections.ArrayList
    $ctx = $global:VxCtx
    $rep = $null
    try { $rep = Get-VxDoctorLast } catch { $rep = $null }
    if ($null -eq $rep) { return @() }
    $max = [int](Get-VxProp (Get-VxProp $Data 'settings') 'doctorMaxAgeDays' 90)
    $age = $null
    try { $d = ConvertTo-VxDrDate (Get-VxProp $rep 'scanned'); if ($null -ne $d) { $age = ((Get-Date) - $d).TotalDays } } catch { $null = $_ }
    if ($null -ne $age -and $age -gt $max) { return @() }
    $ageH = $null
    if ($null -ne $age) { $ageH = [math]::Round($age * 24, 1) }
    $rank = @{ bad = 0; warn = 1 }
    $areas = @(@(Get-VxProp $rep 'areas' @()) | Where-Object { $rank.ContainsKey([string]$_.grade) -and [string]$_.id -ne 'velox' } | Sort-Object { $rank[[string]$_.grade] })
    $n = 0
    $maxN = [int](Get-VxProp (Get-VxProp $Data 'settings') 'maxDoctor' 3)
    foreach ($a in $areas) {
        if ($n -ge $maxN) { break }
        $kind = 'doctor.warn'
        if ([string]$a.grade -eq 'bad') { $kind = 'doctor.bad' }
        $h = New-VxHint ('doctor.' + [string]$a.id) $kind @{ area = [string]$a.title; summary = [string]$a.summary } ([string]$a.grade + '|' + [string]$a.summary) ([ordered]@{ source = 'doctor'; area = [string]$a.id; grade = [string]$a.grade; scanned = (Get-VxProp $rep 'scanned'); ageHours = $ageH })
        if ($null -ne $h) { [void]$out.Add($h); $n++ }
    }
    # the update check is part of the same report
    foreach ($a in @(Get-VxProp $rep 'areas' @())) {
        if ([string]$a.id -ne 'velox') { continue }
        $u = Get-VxProp $a 'data'
        if ($null -ne $u -and [bool](Get-VxProp $u 'newer' $false) -and -not (Get-VxProp $u 'error')) {
            $h = New-VxHint 'update' 'update' @{ latest = [string]$u.latest; local = [string]$u.local } ([string]$u.latest) ([ordered]@{ source = 'update'; latest = [string]$u.latest; local = [string]$u.local; scanned = (Get-VxProp $rep 'scanned') })
            if ($null -ne $h) { [void]$out.Add($h) }
        }
    }
    return $out.ToArray()
}

function Get-VxHintsFromBios($Data, $Store) {
    $b = $Store.bios
    if (-not ($b -is [hashtable])) { return @() }
    $out = New-Object System.Collections.ArrayList
    $todo = [int](Get-VxProp $b 'todo' 0)
    $high = [int](Get-VxProp $b 'high' 0)
    $ev = [ordered]@{ source = 'bios'; todo = $todo; total = [int](Get-VxProp $b 'total' 0); high = $high; scanned = (Get-VxProp $b 'at') }
    if ($high -gt 0) { $h = New-VxHint 'bios.high' 'bios.high' @{ n = $high } ([string]$high) $ev; if ($null -ne $h) { [void]$out.Add($h) } }
    elseif ($todo -gt 0) { $h = New-VxHint 'bios.open' 'bios.open' @{ n = $todo } ([string]$todo) $ev; if ($null -ne $h) { [void]$out.Add($h) } }
    return $out.ToArray()
}

function Get-VxHintsFromNeeds($Data) {
    $st = $global:VxCtx.State
    if ($null -eq $st -or -not ($st.needs -is [hashtable])) { return @() }
    $what = New-Object System.Collections.Generic.List[string]
    if ([bool]$st.needs.reboot) { $what.Add('Windows muss neu starten („Neu starten“ wählen – „Herunterfahren“ zählt mit Schnellstart nicht)') }
    if ([bool]$st.needs.logoff) { $what.Add('Du musst dich einmal ab- und wieder anmelden') }
    if ([bool]$st.needs.explorer) { $what.Add('Der Explorer muss neu geladen werden') }
    if ($what.Count -eq 0) { return @() }
    $h = New-VxHint 'restart' 'restart' @{ what = ($what -join '; ') } ($what -join '|') ([ordered]@{ source = 'needs'; reboot = [bool]$st.needs.reboot; logoff = [bool]$st.needs.logoff; explorer = [bool]$st.needs.explorer })
    if ($null -eq $h) { return @() }
    return @($h)
}

function Get-VxHintsFromGames($Data, $Store) {
    $g = $Store.games
    if (-not ($g -is [hashtable])) { return @() }
    $pending = @(@(Get-VxProp $g 'pending' @()) | ForEach-Object { [string]$_ })
    if ($pending.Count -eq 0) { return @() }
    $names = ($pending | Select-Object -First 3) -join ', '
    if ($pending.Count -gt 3) { $names += (' und {0} weitere' -f ($pending.Count - 3)) }
    $h = New-VxHint 'games.new' 'games.new' @{ names = $names } ($pending -join '|') ([ordered]@{ source = 'games'; games = $pending })
    if ($null -eq $h) { return @() }
    return @($h)
}

function Get-VxHintsFromNetwork($Data) {
    $items = @()
    try { $items = @(Get-VxNetHistory) } catch { return @() }
    if ($items.Count -eq 0) { return @() }
    $last = $items[0]
    $v = Get-VxProp $last 'verdict'
    $tone = [string](Get-VxProp $v 'tone')
    $at = $null
    try { $at = [datetime]::Parse([string](Get-VxProp $last 'at'), [Globalization.CultureInfo]::InvariantCulture) } catch { $at = $null }
    $s = Get-VxProp $Data 'settings'
    $ev = [ordered]@{ source = 'network'; at = (Get-VxProp $last 'at'); verdict = [string](Get-VxProp $v 'key'); tone = $tone }
    if ($tone -eq 'bad' -or $tone -eq 'warn') {
        $h = New-VxHint 'net.bad' 'net.bad' @{ title = [string](Get-VxProp $v 'title') } ([string](Get-VxProp $last 'id')) $ev
        if ($null -ne $h) { return @($h) }
        return @()
    }
    if ($null -ne $at) {
        $days = [int][math]::Floor(((Get-Date) - $at).TotalDays)
        if ($days -ge [int](Get-VxProp $s 'netOldDays' 30)) {
            $ev.days = $days
            $h = New-VxHint 'net.old' 'net.old' @{ days = $days } ([string](Get-VxProp $last 'id')) $ev
            if ($null -ne $h) { return @($h) }
        }
    }
    return @()
}

# Tweaks of the chosen package (goal of the first-start wizard, else "Sicherer Boost") that are safe, applicable and not active yet:
# @{ key; name; open = ids } or $null while there is no scan. One definition for the hint AND the first step of "Dein Plan".
function Get-VxRecommendOpen {
    $ctx = $global:VxCtx
    if ($null -eq $ctx.State -or -not $ctx.State.lastScan -or $null -eq $ctx.Catalog) { return $null }
    $key = 'safe'
    try {
        $goal = [string](Get-VxProp (Get-VxProp $ctx.Settings 'setup') 'goal')
        if ($goal) { $k = Get-VxSetupGoalPresetKey $goal $false; if ($k) { $key = $k } }
    } catch { $null = $_ }
    $res = $null
    try { $res = Resolve-VxPreset $key $ctx.State.profile } catch { $res = $null }
    if ($null -eq $res) { return $null }
    $open = New-Object System.Collections.Generic.List[string]
    foreach ($id in @($res.toggles)) {
        $t = Get-VxTweak $id
        if ($null -eq $t -or [string](Get-VxProp $t 'risk') -ne 'safe') { continue }
        if ([string]$ctx.State.statuses[$id] -eq 'default') { $open.Add([string]$id) }
    }
    return @{ key = [string]$res.key; name = [string]$res.name; open = $open.ToArray() }
}

function Get-VxHintsFromRecommend($Data) {
    $min = [int](Get-VxProp (Get-VxProp $Data 'settings') 'recommendedMin' 3)
    $r = Get-VxRecommendOpen
    if ($null -eq $r -or @($r.open).Count -lt $min) { return @() }
    $ctx = $global:VxCtx
    $h = New-VxHint 'recommend' 'recommend' @{ n = @($r.open).Count; preset = [string]$r.name } ([string]$r.key + '|' + @($r.open).Count) ([ordered]@{ source = 'scan'; preset = [string]$r.key; count = @($r.open).Count; lastScan = [string]$ctx.State.lastScan })
    if ($null -eq $h) { return @() }
    return @($h)
}

# ------------------------------------------------------------------ the list

# Every hint the findings produce right now, with the user's state: seen (looked at this version of the finding) and
# dismissed (closed this version of the finding). Sorted: higher priority first, then id.
function Get-VxHints {
    $data = Get-VxHintsData
    $store = Get-VxHintsStore
    $all = New-Object System.Collections.ArrayList
    foreach ($src in @({ Get-VxHintsFromNeeds $data }, { Get-VxHintsFromDoctor $data }, { Get-VxHintsFromBios $data $store }, { Get-VxHintsFromGames $data $store }, { Get-VxHintsFromNetwork $data }, { Get-VxHintsFromRecommend $data })) {
        try { foreach ($h in @(& $src)) { if ($null -ne $h) { [void]$all.Add($h) } } } catch { Write-VxFileLog 'warn' ('Hinweis-Quelle fehlgeschlagen: ' + $_.Exception.Message) }
    }
    foreach ($h in $all) {
        $h['seen'] = ([string]$store.seen[[string]$h.id] -eq [string]$h.fingerprint)
        $h['dismissed'] = ([string]$store.dismissed[[string]$h.id] -eq [string]$h.fingerprint)
    }
    return @($all.ToArray() | Sort-Object @{ Expression = { [int]$_.priority }; Descending = $true }, @{ Expression = { [string]$_.id } })
}

# For the UI: first = the card "Hier zuerst" (the most important visible hint, or $null); areas / pages = the dots
# (dot = a visible hint nobody looked at yet; badge = how many of those; level = the worst severity of the visible ones).
function Get-VxHintsDto {
    $all = @(Get-VxHints)
    $visible = @($all | Where-Object { -not $_.dismissed })
    # what an open step of "Dein Plan" already says is not said twice on "Hier zuerst" (the dots stay: they point to a page, not to a card)
    $covered = @()
    try { $covered = @(Get-VxRoadmapCoveredHintIds) } catch { $covered = @() }
    foreach ($h in $visible) {
        $c = $false
        foreach ($pat in $covered) { if ([string]$h.id -like $pat) { $c = $true; break } }
        $h['covered'] = $c
    }
    $rank = @{ critical = 3; important = 2; info = 1 }
    $areas = [ordered]@{}
    $pages = [ordered]@{}
    $reg = $null
    try { $reg = Get-VxRegister } catch { $reg = $null }
    $ids = @('start', 'optimize', 'games', 'network', 'health', 'ki', 'undo', 'settings')
    if ($null -ne $reg) { $ids = @(@($reg.hubs) | ForEach-Object { [string]$_.id }) }
    foreach ($a in $ids) { $areas[$a] = [ordered]@{ count = 0; unseen = 0; badge = 0; dot = $false; level = $null; ids = @() } }
    foreach ($h in $visible) {
        foreach ($pair in @(@($areas, [string]$h.area), @($pages, [string]$h.page))) {
            $map = $pair[0]; $key = $pair[1]
            if (-not $map.Contains($key)) { $map[$key] = [ordered]@{ count = 0; unseen = 0; badge = 0; dot = $false; level = $null; ids = @() } }
            $e = $map[$key]
            $e.count = [int]$e.count + 1
            if (-not $h.seen) { $e.unseen = [int]$e.unseen + 1; $e.badge = [int]$e.unseen; $e.dot = $true }
            if ($null -eq $e.level -or $rank[[string]$h.severity] -gt $rank[[string]$e.level]) { $e.level = [string]$h.severity }
            $e.ids = @(@($e.ids) + @([string]$h.id))
        }
    }
    $first = $null
    $shown = @($visible | Where-Object { -not $_.covered })
    if ($shown.Count -gt 0) { $first = $shown[0] }
    return [ordered]@{
        generatedAt = (Get-VxNowIso)
        hints = $visible
        dismissed = @($all | Where-Object { $_.dismissed } | ForEach-Object { [string]$_.id })
        first = $first
        areas = $areas
        pages = $pages
    }
}

# ------------------------------------------------------------------ the user's state

# "Weg damit": hidden until the finding itself changes. For the games hint this also marks those games as known.
function Set-VxHintDismissed([string]$Id) {
    $store = Get-VxHintsStore
    $h = @(Get-VxHints | Where-Object { [string]$_.id -eq $Id })
    if ($h.Count -eq 0) { return $false }
    $store.dismissed[$Id] = [string]$h[0].fingerprint
    $store.seen[$Id] = [string]$h[0].fingerprint
    if ($Id -eq 'games.new') { Confirm-VxHintGames $store }
    Save-VxHintsStore
    return $true
}

# "Gesehen": the dot goes quiet, the hint stays on its card.
function Set-VxHintSeen([string]$Id) {
    $store = Get-VxHintsStore
    $h = @(Get-VxHints | Where-Object { [string]$_.id -eq $Id })
    if ($h.Count -eq 0) { return $false }
    $store.seen[$Id] = [string]$h[0].fingerprint
    Save-VxHintsStore
    return $true
}

# Everything the user looked at on one area/page counts as seen.
function Set-VxHintsSeenFor([string]$Key) {
    $store = Get-VxHintsStore
    $n = 0
    foreach ($h in @(Get-VxHints)) {
        if ([string]$h.area -ne $Key -and [string]$h.page -ne $Key) { continue }
        $store.seen[[string]$h.id] = [string]$h.fingerprint
        $n++
    }
    if ($n -gt 0) { Save-VxHintsStore }
    return $n
}

function Reset-VxHints {
    $store = Get-VxHintsStore
    $store.dismissed = @{}
    $store.seen = @{}
    Save-VxHintsStore
}

# The detected games the user has acknowledged: pending -> known.
function Confirm-VxHintGames($Store) {
    $g = $Store.games
    if (-not ($g -is [hashtable])) { return }
    $known = @(@(Get-VxProp $g 'known' @()) | ForEach-Object { [string]$_ })
    $g.known = @($known + @(@(Get-VxProp $g 'pending' @()) | ForEach-Object { [string]$_ }) | Select-Object -Unique)
    $g.pending = @()
}

# ------------------------------------------------------------------ facts only a job result carries

# Called by Invoke-VxJobBody when a job is done (never fails the job). bios-scan / bios-recheck: open checklist points;
# games-detect: games that are new since the user last acknowledged the list (the very first detection is the baseline).
function Update-VxHintsFromJob([string]$Type, $Result) {
    if ($null -eq $Result) { return }
    $store = $null
    if ($Type -eq 'bios-scan' -or $Type -eq 'bios-recheck') {
        $sum = Get-VxProp $Result 'summary'
        if ($null -eq $sum -or $null -eq (Get-VxProp $sum 'todo')) { return }
        $store = Get-VxHintsStore
        $todoItems = @(@(Get-VxProp $Result 'items' @()) | Where-Object { [string](Get-VxProp $_ 'status') -eq 'todo' })
        $high = @($todoItems | Where-Object { [string](Get-VxProp $_ 'priority') -eq 'high' }).Count
        # which points are open and which games need them: "Dein Plan" names them (core/Roadmap.ps1)
        $needed = New-Object System.Collections.Generic.List[string]
        foreach ($it in $todoItems) { foreach ($g in @(Get-VxProp $it 'neededBy' @())) { if ($g -and -not $needed.Contains([string]$g)) { $needed.Add([string]$g) } } }
        $store.bios = @{ at = (Get-VxNowIso); todo = [int]$sum.todo; total = [int](Get-VxProp $sum 'total' 0); high = $high; todoIds = @($todoItems | ForEach-Object { [string]$_.id }); games = $needed.ToArray() }
    } elseif ($Type -eq 'detweak') {
        # "Dein Plan" (core/Roadmap.ps1): the user reset foreign tweaks - when, so the step ticks even if some stay on purpose
        if ([int](Get-VxProp $Result 'reset' 0) -gt 0) { $store = Get-VxHintsStore; $store.detweak = @{ at = (Get-VxNowIso) } }
    } elseif ($Type -eq 'run-action' -or $Type -eq 'plan-apply') {
        # a clean-up ran (the Aufräumen page, or the clean-up part of a package): "Dein Plan" ticks its step
        $act = $Result
        if ($Type -eq 'plan-apply') { $act = Get-VxProp $Result 'actions' }
        if ($null -ne $act -and @(@(Get-VxProp $act 'results' @()) | Where-Object { [bool](Get-VxProp $_ 'ok' $false) }).Count -gt 0) { $store = Get-VxHintsStore; $store.cleanup = @{ at = (Get-VxNowIso) } }
    } elseif ($Type -eq 'games-detect') {
        $names = @(@(Get-VxProp $Result 'games' @()) | ForEach-Object { [string](Get-VxProp $_ 'name') } | Where-Object { $_ })
        $store = Get-VxHintsStore
        if (-not ($store.games -is [hashtable])) { $store.games = @{ known = @($names); pending = @() } }
        else {
            $known = @{}
            foreach ($k in @(Get-VxProp $store.games 'known' @())) { $known[([string]$k).ToLowerInvariant()] = $true }
            $pend = New-Object System.Collections.Generic.List[string]
            foreach ($n in $names) { if (-not $known.ContainsKey($n.ToLowerInvariant()) -and -not $pend.Contains($n)) { $pend.Add($n) } }
            $store.games.pending = $pend.ToArray()
        }
    }
    if ($null -ne $store) { Save-VxHintsStore }
}

# ------------------------------------------------------------------ HTTP

function Invoke-VxHintsApi($Context, [string]$Method, [string]$Path) {
    if ($Path -eq '/api/hints') {
        if ($Method -ne 'GET') { Send-VxError $Context 405 'Methode nicht erlaubt.'; return $true }
        Send-VxJson $Context 200 (Get-VxHintsDto)
        return $true
    }
    if ($Path -eq '/api/hints/dismiss' -or $Path -eq '/api/hints/seen') {
        if ($Method -ne 'POST') { Send-VxError $Context 405 'Methode nicht erlaubt.'; return $true }
        $body = Read-VxBody $Context.Request
        $id = [string](Get-VxProp $body 'id')
        $area = [string](Get-VxProp $body 'area')
        $ok = $false
        if ($Path -eq '/api/hints/dismiss' -and $id) { $ok = Set-VxHintDismissed $id }
        elseif ($Path -eq '/api/hints/seen' -and $id) { $ok = Set-VxHintSeen $id }
        elseif ($Path -eq '/api/hints/seen' -and $area) { $ok = ((Set-VxHintsSeenFor $area) -gt 0) }
        Send-VxJson $Context 200 ([ordered]@{ ok = $ok; hints = (Get-VxHintsDto) })
        return $true
    }
    if ($Path -eq '/api/hints/reset') {
        if ($Method -ne 'POST') { Send-VxError $Context 405 'Methode nicht erlaubt.'; return $true }
        Reset-VxHints
        Send-VxJson $Context 200 ([ordered]@{ ok = $true; hints = (Get-VxHintsDto) })
        return $true
    }
    return $false
}
