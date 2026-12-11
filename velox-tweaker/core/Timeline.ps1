# VELOX - core/Timeline.ps1
# Änderungs-Zeitleiste: one merged list of everything VELOX did to this PC, newest first - tweaks applied /
# reverted, presets, KI plans, profile imports, clean-ups, game tuning, game-mode sessions, Detweak, restores,
# autostart and game-boost changes (all from the journals in <data>\backups), plus the moments that matter
# around them: the baseline restore point, the setup wizard, PC-Doktor scans and PC-Score checks. Read-only.
# An event that comes from a journal says whether "Rückgängig" works (the same restore as the Sicherungen page).
#
#   Get-VxTimelineEvents [-Limit n]   -> events, newest first
#   Invoke-VxTimelineApi              GET /api/timeline[?limit=n] -> { events, types, simulate }
# Event = { id, at, type, group, title, detail, source, count, tweakIds, backupId, restorable, simulate, icon }.
# VELOX 4: ONE event per Plan-Motor run (id 'run:<runId>', fields runId, backupIds, journals, undone) - the run's journals
# (tweaks, clean-up, startup, network, games ...) are folded into it; journals without a run record stay single events.
# Only function definitions.

# group = the filter chips of the page
function Get-VxTimelineTypes {
    return @(
        [ordered]@{ id = 'tweaks'; label = 'Tweaks'; icon = 'sliders' }
        [ordered]@{ id = 'presets'; label = 'Presets & Profile'; icon = 'stack' }
        [ordered]@{ id = 'cleanup'; label = 'Reinigung'; icon = 'broom' }
        [ordered]@{ id = 'tuner'; label = 'Spiel-Tuning'; icon = 'gamepad' }
        [ordered]@{ id = 'gamemode'; label = 'Spielmodus'; icon = 'bolt' }
        [ordered]@{ id = 'checks'; label = 'Prüfungen'; icon = 'gauge' }
        [ordered]@{ id = 'maintenance'; label = 'Wartung'; icon = 'calendar' }
        [ordered]@{ id = 'other'; label = 'Sonstiges'; icon = 'archive' }
    )
}

# journal kind + label -> @{ type; group; source; icon }
function Get-VxTimelineClass([string]$Kind, [string]$Label) {
    switch ($Kind) {
        'apply' {
            if ($Label -match '^Preset') { return @{ type = 'preset'; group = 'presets'; source = 'Presets'; icon = 'stack' } }
            if ($Label -match '^Profil') { return @{ type = 'profile'; group = 'presets'; source = 'Profil teilen'; icon = 'share' } }
            if ($Label -match '^Einrichtung') { return @{ type = 'setup'; group = 'presets'; source = 'Einrichtungs-Assistent'; icon = 'rocket' } }
            if ($Label -match '^Doktor') { return @{ type = 'doctor-fix'; group = 'checks'; source = 'PC-Doktor'; icon = 'hz' } }   # VELOX 4.2: "Alles beheben" of the PC-Doktor
            if ($Label -match '^(KI|Smart)') { return @{ type = 'plan'; group = 'presets'; source = 'KI-Optimierer'; icon = 'brain' } }
            return @{ type = 'tweak-on'; group = 'tweaks'; source = 'Tweaks'; icon = 'bolt' }
        }
        'revert' {
            if ($Label -match '^Preset') { return @{ type = 'preset'; group = 'presets'; source = 'Presets'; icon = 'stack' } }
            return @{ type = 'tweak-off'; group = 'tweaks'; source = 'Tweaks'; icon = 'undo' }
        }
        'clean' { return @{ type = 'cleanup'; group = 'cleanup'; source = 'Reinigung'; icon = 'broom' } }
        'tuner' { return @{ type = 'tuner'; group = 'tuner'; source = 'KI-Spiel-Tuner'; icon = 'gamepad' } }
        'gamemode' { return @{ type = 'gamemode'; group = 'gamemode'; source = 'Spielmodus'; icon = 'bolt' } }
        'maintenance' { return @{ type = 'maintenance-plan'; group = 'maintenance'; source = 'Wartung'; icon = 'calendar' } }
        'detweak' { return @{ type = 'detweak'; group = 'other'; source = 'Detweak'; icon = 'undo' } }
        'restore' { return @{ type = 'restore'; group = 'other'; source = 'Rückgängig'; icon = 'history' } }
        'game' { return @{ type = 'game'; group = 'other'; source = 'Spiele'; icon = 'gamepad' } }
        'startup' { return @{ type = 'startup'; group = 'other'; source = 'Apps · Autostart'; icon = 'power' } }
        default { return @{ type = 'other'; group = 'other'; source = 'VELOX'; icon = 'archive' } }
    }
}

function Get-VxTimelineTitle([string]$Kind, [string]$Label, [int]$Tweaks, [int]$Values) {
    if ($Label) { return $Label }
    switch ($Kind) { 'apply' { return 'Tweaks angewendet' } 'revert' { return 'Tweaks zurückgesetzt' } default { return 'Änderung' } }
}

function Get-VxTimelineDetail([string]$Kind, $Entries, $TweakIds, [int]$Tweaks) {
    $n = @($Entries).Count
    if (@('apply', 'revert') -contains $Kind -and $TweakIds.Count -gt 0) {
        $names = New-Object System.Collections.ArrayList
        foreach ($id in @($TweakIds | Select-Object -First 3)) {
            $t = $null
            try { $t = Get-VxTweak ([string]$id) } catch { $t = $null }
            if ($null -ne $t) { [void]$names.Add([string]$t.name) } else { [void]$names.Add([string]$id) }
        }
        $more = $Tweaks - $names.Count
        $txt = ($names -join ', ')
        if ($more -gt 0) { $txt += (' und {0} weitere' -f $more) }
        return $txt
    }
    if ($n -eq 0) { return '' }
    if ($n -eq 1) { return '1 Wert geändert' }
    return ('{0} Werte geändert' -f $n)
}

function Get-VxTimelineEvents([int]$Limit = 250) {
    $ctx = $global:VxCtx
    $ev = New-Object System.Collections.ArrayList
    $ids = @(Get-VxBackupIds | Select-Object -First $Limit)
    # journal -> the Plan-Motor run it belongs to (ONE event per run)
    $runOf = @{}
    $runList = @{}
    try {
        foreach ($rr in @(Get-VxPlanRuns)) {
            $rj = @(@(Get-VxProp $rr 'journalIds' @(Get-VxProp $rr 'backupIds' @())) | ForEach-Object { [string]$_ })
            if ($rj.Count -eq 0) { continue }
            $runList[[string]$rr.runId] = $rr
            foreach ($x in $rj) { if (-not $runOf.ContainsKey($x)) { $runOf[$x] = [string]$rr.runId } }
        }
    } catch { $runOf = @{}; $runList = @{} }
    $folded = @{}
    foreach ($id in $ids) {
        try {
            $b = Read-VxBackup $id
            if ($null -eq $b) { continue }
            $entries = @(Get-VxProp $b 'entries' @())
            $kind = [string](Get-VxProp $b 'kind' '')
            $label = [string](Get-VxProp $b 'label' '')
            $tids = New-Object System.Collections.ArrayList
            $seen = @{}
            foreach ($e in $entries) {
                $tid = [string](Get-VxProp $e 'tweakId' '')
                if ($tid -match '^[a-z0-9]+(\.[a-z0-9-]+)+$' -and -not $seen.ContainsKey($tid)) { $seen[$tid] = $true; [void]$tids.Add($tid) }
            }
            $cls = Get-VxTimelineClass $kind $label
            $restorable = (@($entries | Where-Object { Test-VxEntryRestorable $_ }).Count -gt 0)
            $evt = [ordered]@{
                id = ('bk:' + $id); at = (ConvertTo-VxIsoText (Get-VxProp $b 'created')); type = [string]$cls.type; group = [string]$cls.group
                title = (Get-VxTimelineTitle $kind $label $tids.Count $entries.Count); detail = (Get-VxTimelineDetail $kind $entries $tids.ToArray() $tids.Count)
                source = [string]$cls.source; count = $entries.Count; tweakCount = $tids.Count; tweakIds = @($tids | Select-Object -First 8); backupId = $id
                restorable = $restorable; simulate = [bool](Get-VxProp $b 'simulate' $false); icon = [string]$cls.icon
            }
            if ($runOf.ContainsKey($id)) {
                $rid = [string]$runOf[$id]
                if (-not $folded.ContainsKey($rid)) { $folded[$rid] = New-Object System.Collections.ArrayList }
                [void]$folded[$rid].Add([ordered]@{ id = $id; kind = $kind; event = $evt })
                continue
            }
            [void]$ev.Add($evt)
        } catch { Write-VxFileLog 'warn' ("Zeitleiste: Sicherung $id unlesbar: " + $_.Exception.Message) }
    }
    # one event per run: the journal of the tweaks is the main one, the others are folded into its text
    foreach ($rid in @($folded.Keys)) {
        try {
            $rr = $runList[$rid]
            $parts = @($folded[$rid])
            $main = @($parts | Where-Object { @('apply', 'revert') -contains [string]$_.kind } | Sort-Object { [string]$_.id })[0]
            if ($null -eq $main) { $main = @($parts | Sort-Object { [string]$_.id })[0] }
            $m = $main.event
            $more = New-Object System.Collections.ArrayList
            $count = 0
            $anyRestorable = $false
            foreach ($p in $parts) {
                $count += [int]$p.event.count
                if ($p.event.restorable) { $anyRestorable = $true }
                if ($p.id -eq $main.id) { continue }
                $name = [string]$p.event.source
                if ([string]$p.kind -eq 'clean') { $name = 'Aufräum-Aktionen' }
                if ($more -notcontains $name) { [void]$more.Add($name) }
            }
            $detail = [string]$m.detail
            if ($more.Count -gt 0) {
                $extra = ('dazu ' + ($more -join ', '))
                if ($detail) { $detail = $detail + ' · ' + $extra } else { $detail = $extra }
            }
            $title = [string](Get-VxProp $rr 'journalLabel' '')
            if (-not $title) { $title = [string]$m.title }
            $m['id'] = ('run:' + $rid)
            $m['title'] = $title
            $m['detail'] = $detail
            $m['count'] = $count
            $m['restorable'] = $anyRestorable
            $m['runId'] = $rid
            $m['runSource'] = [string](Get-VxProp $rr 'source' '')
            $m['backupIds'] = @(@(Get-VxProp $rr 'backupIds' @()) | ForEach-Object { [string]$_ })
            $m['journals'] = $parts.Count
            $m['undone'] = [bool](Get-VxProp $rr 'undone' $false)
            $m['autopilot'] = [bool](Get-VxProp $rr 'autopilot' $false)
            [void]$ev.Add($m)
        } catch { Write-VxFileLog 'warn' ("Zeitleiste: Lauf $rid nicht lesbar: " + $_.Exception.Message) }
    }
    # ---- moments around the changes
    $base = $null
    try { $base = Get-VxBaselineDto } catch { $base = $null }
    if ($null -ne $base -and [string]$base.created -and (@('created', 'adopted') -contains [string]$base.status)) {
        [void]$ev.Add([ordered]@{ id = 'rp:baseline'; at = [string]$base.created; type = 'restorepoint'; group = 'checks'; title = 'Wiederherstellungspunkt als Ausgangspunkt'
                detail = [string]$base.description; source = 'Windows'; count = 0; tweakCount = 0; tweakIds = @(); backupId = $null; restorable = $false; simulate = [bool]$ctx.Simulate; icon = 'shieldCheck' })
    }
    $su = $null
    try { $su = $ctx.Settings.setup } catch { $su = $null }
    if ($null -ne $su -and [bool]$su.done -and [string]$su.at) {
        $t = 'Einrichtung abgeschlossen'
        if ([bool]$su.skipped) { $t = 'Einrichtung übersprungen' }
        [void]$ev.Add([ordered]@{ id = 'setup:done'; at = [string]$su.at; type = 'setup-done'; group = 'checks'; title = $t; detail = ''; source = 'Einrichtungs-Assistent'; count = 0; tweakCount = 0; tweakIds = @(); backupId = $null; restorable = $false; simulate = [bool]$ctx.Simulate; icon = 'rocket' })
    }
    $doc = $null
    try { $doc = Get-VxDoctorLast } catch { $doc = $null }
    if ($null -ne $doc -and [string](Get-VxProp $doc 'scanned' '')) {
        $c = Get-VxProp $doc 'counts'
        $d = ''
        if ($null -ne $c) { $d = ('{0} kritisch · {1} zum Prüfen · {2} gut' -f [int]$c.bad, [int]$c.warn, [int]$c.good) }
        [void]$ev.Add([ordered]@{ id = 'doctor:last'; at = [string](Get-VxProp $doc 'scanned'); type = 'doctor'; group = 'checks'; title = 'PC-Doktor-Untersuchung'; detail = $d; source = 'PC-Doktor'; count = 0; tweakCount = 0; tweakIds = @(); backupId = $null; restorable = $false; simulate = [bool](Get-VxProp $doc 'simulated' $false); icon = 'hz' })
    }
    $h = Get-VxScoreHistory
    $i = 0
    foreach ($p in @($h.points)) {
        if ($null -eq $p) { continue }
        $i++
        $t = 'PC-Score: –'
        if ($null -ne $p.score) {
            $t = ('PC-Score: {0} von 100' -f $p.score)
            if ($null -ne $p.delta -and [int]$p.delta -ne 0) { $t += (' ({0}{1})' -f $(if ([int]$p.delta -gt 0) { '+' } else { '−' }), [math]::Abs([int]$p.delta)) }
        }
        [void]$ev.Add([ordered]@{ id = ('score:' + [string]$p.at); at = [string]$p.at; type = 'score'; group = 'checks'; title = $t; detail = [string](Get-VxProp $p 'reasonLabel' ''); source = 'PC-Score'; count = 0; tweakCount = 0; tweakIds = @(); backupId = $null; restorable = $false; simulate = [bool](Get-VxProp $p 'simulated' $false); icon = 'gauge' })
    }
    foreach ($m in @(Get-VxMaintEvents)) { [void]$ev.Add($m) }
    return @($ev.ToArray() | Sort-Object -Property @{ Expression = { [string]$_.at } }, @{ Expression = { [string]$_.id } } -Descending)
}

function Invoke-VxTimelineApi($Context, [string]$Method, [string]$Path) {
    if ($Path -eq '/api/timeline') {
        if ($Method -ne 'GET') { Send-VxError $Context 405 'Methode nicht erlaubt.'; return $true }
        $limit = 250
        $q = [string]$Context.Request.QueryString['limit']
        if ($q -match '^\d{1,4}$') { $limit = [math]::Max(10, [math]::Min(1000, [int]$q)) }
        Send-VxJson $Context 200 ([ordered]@{ events = @(Get-VxTimelineEvents $limit); types = @(Get-VxTimelineTypes); simulate = [bool]$global:VxCtx.Simulate })
        return $true
    }
    return $false
}
