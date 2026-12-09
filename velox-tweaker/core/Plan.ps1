# VELOX - core/Plan.ps1
# Plan-Motor (VELOX 4, docs/V4-ARCHITECTURE.md section 4): ONE plan object and ONE pipeline for everything that switches
# catalog tweaks on or off - whoever built the plan (a package, single switches, a KI suggestion, a wish in words,
# a profile, the Einrichtungs-Assistent, the Start button, scheduled maintenance).
#
#   plan    = { v:1, source, label, ref?, items:[ { kind:'tweak', id, op:'on'|'off', reason? } | { kind:'action', id } ],
#               options:{ allowRisky?, restorePoint?:'policy'|'skip', confirmOptIn? } }
#   preview = ConvertTo-VxPlanPreview: what the plan does on THIS PC right now (will / done / na / rejected / actions)
#   run     = preview -> restore point (policy) -> apply (ONE journal) -> verify -> report; stored as a run so that
#             ONE undo takes the whole run back
#
#   Get-VxPlanSources            the entry points that may build a plan
#   ConvertTo-VxPlanPreview      read-only
#   Invoke-VxPlanPreviewJob      job 'plan-preview' { plan } -> preview
#   Invoke-VxPlanApplyJob        job 'plan-apply'   { plan } -> run report
#   Invoke-VxPlanUndoJob         job 'plan-undo'    { runId } | { backupIds } -> { restored, failed, errors }
#   Invoke-VxPlanApi             GET /api/plan/runs, GET /api/plan/sources
# Only function definitions.

# source -> journal label format ({0} = the plan's label), restore point bucket, whether risky tweaks may ever be in it
function Get-VxPlanSources {
    return [ordered]@{
        auto        = @{ name = 'PC optimieren (automatisch passend)'; format = 'Preset: {0}'; purpose = 'preset'; risky = $false }
        package     = @{ name = 'Paket'; format = 'Preset: {0}'; purpose = 'preset'; risky = $false }
        setup       = @{ name = 'Einrichtungs-Assistent'; format = 'Einrichtung: {0}'; purpose = 'preset'; risky = $false }
        manual      = @{ name = 'Einzel-Anpassungen'; format = '{0}'; purpose = 'toggles'; risky = $true }
        ai          = @{ name = 'KI-Vorschlag'; format = 'KI-Plan ({0})'; purpose = 'plan'; risky = $true }
        assistant   = @{ name = 'Frag VELOX'; format = 'KI-Plan ({0})'; purpose = 'plan'; risky = $false }
        profile     = @{ name = 'Profil'; format = 'Profil: {0}'; purpose = 'preset'; risky = $false }
        apps        = @{ name = 'Apps entfernen'; format = '{0}'; purpose = 'toggles'; risky = $false }
        network     = @{ name = 'Netzwerk'; format = '{0}'; purpose = 'plan'; risky = $false }
        game        = @{ name = 'Spiel'; format = '{0}'; purpose = 'toggles'; risky = $false }
        maintenance = @{ name = 'Wartung'; format = 'Wartung: {0}'; purpose = 'toggles'; risky = $false }
    }
}

function Get-VxPlanRunsFile { return (Get-VxDataPath ('plan-runs-' + (Get-VxModeTag) + '.json')) }

function Get-VxPlanRuns {
    $f = Get-VxPlanRunsFile
    if (-not [IO.File]::Exists($f)) { return @() }
    try { return @(@(Get-VxProp (Read-VxJsonFile $f) 'runs' @())) } catch { return @() }
}

function Save-VxPlanRuns($Runs) {
    Write-VxJsonFile -Path (Get-VxPlanRunsFile) -InputObject ([ordered]@{ version = 1; runs = @($Runs | Select-Object -First 40) })
}

function Add-VxPlanRun($Run) {
    $list = New-Object System.Collections.ArrayList
    [void]$list.Add($Run)
    foreach ($x in @(Get-VxPlanRuns)) { [void]$list.Add($x) }
    Save-VxPlanRuns $list.ToArray()
}

# What a tweak item would do right now. Returns @{ state = will|done|na|rejected; reason }.
function Get-VxPlanItemState($Tweak, [string]$Op, $Src, [bool]$AllowRisky) {
    $ctx = $global:VxCtx
    $kind = Get-VxTweakKind $Tweak
    $id = [string]$Tweak.id
    if ($kind -eq 'action') { return @{ state = 'rejected'; reason = 'Einmal-Aktion - gehört als Aktion in den Plan.' } }
    if ($kind -eq 'remove' -and $Op -eq 'off') { return @{ state = 'rejected'; reason = 'Entfernte Apps kommen nur über den Microsoft Store zurück.' } }
    if ($Op -eq 'on' -and [string]$Tweak.risk -eq 'risky') {
        if (-not [bool]$Src.risky) { return @{ state = 'rejected'; reason = 'Riskant - nie Teil von „' + [string]$Src.name + '“.' } }
        if (-not $AllowRisky) { return @{ state = 'rejected'; reason = 'Riskant - nur mit ausdrücklicher Bestätigung.' } }
    }
    $w = Test-VxWhen $Tweak $ctx.State.profile $false
    if (-not $w.ok) { return @{ state = 'na'; reason = [string]$w.reason } }
    $st = [string]$ctx.State.statuses[$id]
    if ($st -eq 'na') {
        $why = 'Auf diesem PC nicht vorhanden.'
        if ($ctx.State.naReasons.ContainsKey($id)) { $why = [string]$ctx.State.naReasons[$id] }
        return @{ state = 'na'; reason = $why }
    }
    if ($Op -eq 'on' -and $st -eq 'applied') { return @{ state = 'done'; reason = '' } }
    if ($Op -eq 'off' -and $st -eq 'default') { return @{ state = 'done'; reason = '' } }
    return @{ state = 'will'; reason = '' }
}

# The restore point the policy of settings.restorePoints would make for this run (read-only forecast).
function Get-VxPlanRestorePointForecast([string]$Purpose, [int]$Count) {
    $ctx = $global:VxCtx
    $mode = Get-VxRestorePointMode
    $out = [ordered]@{ mode = $mode; willCreate = $false; why = '' }
    if ($mode -eq 'off') { $out.why = 'off'; return $out }
    if (-not (Test-VxBaselineSettled)) {
        if (-not [bool](Get-VxProp $ctx 'RestorePointTried' $false)) { $out.willCreate = $true; $out.why = 'baseline' }
        return $out
    }
    if ($mode -ne 'presets') { $out.why = 'baseline-exists'; return $out }
    if (@('preset', 'plan', 'detweak') -notcontains $Purpose -or $Count -lt 10) { $out.why = 'small'; return $out }
    $last = [string](Get-VxProp $ctx.State 'restorePointLast' '')
    $base = Get-VxProp $ctx.State 'restorePointBaseline'
    if (-not $last -and $null -ne $base) { $last = [string](Get-VxProp $base 'created' '') }
    $d = [datetime]::MinValue
    if ($last -and [datetime]::TryParse($last, [Globalization.CultureInfo]::InvariantCulture, [Globalization.DateTimeStyles]::None, [ref]$d) -and ((Get-Date) - $d).TotalHours -lt 24) { $out.why = 'recent'; return $out }
    $out.willCreate = $true
    $out.why = 'extra'
    return $out
}

# Normalises and checks a plan against the catalog and this PC. Never changes anything.
function ConvertTo-VxPlanPreview($Raw) {
    $sources = Get-VxPlanSources
    $source = [string](Get-VxProp $Raw 'source' 'manual')
    if (-not $sources.Contains($source)) { throw ("Unbekannte Plan-Quelle '{0}'." -f $source) }
    $src = $sources[$source]
    $opt = Get-VxProp $Raw 'options'
    $allowRisky = [bool](Get-VxProp $opt 'allowRisky' $false)
    $rp = [string](Get-VxProp $opt 'restorePoint' 'policy')
    if (@('policy', 'skip') -notcontains $rp) { $rp = 'policy' }
    $optIn = [bool](Get-VxProp $opt 'confirmOptIn' $false)
    $label = ([string](Get-VxProp $Raw 'label' '')).Trim()
    if ($label.Length -gt 120) { $label = $label.Substring(0, 120) }
    $ref = [string](Get-VxProp $Raw 'ref' '')
    if ($ref.Length -gt 120) { $ref = $ref.Substring(0, 120) }

    $will = New-Object System.Collections.ArrayList
    $done = New-Object System.Collections.ArrayList
    $na = New-Object System.Collections.ArrayList
    $rejected = New-Object System.Collections.ArrayList
    $actions = New-Object System.Collections.ArrayList
    $items = New-Object System.Collections.ArrayList
    $seen = @{}
    $raw = @(Get-VxProp $Raw 'items' @())
    if ($raw.Count -gt 2000) { throw 'Der Plan hat zu viele Einträge.' }
    foreach ($it in $raw) {
        $id = [string](Get-VxProp $it 'id' '')
        $kind = [string](Get-VxProp $it 'kind' 'tweak')
        if ($id -notmatch '^[a-z0-9]+(\.[a-z0-9-]+)+$') { [void]$rejected.Add([ordered]@{ id = $id; reason = 'Ungültige Kennung.' }); continue }
        $t = Get-VxTweak $id
        if ($null -eq $t) { [void]$rejected.Add([ordered]@{ id = $id; reason = 'Unbekannt - steht nicht im Katalog.' }); continue }
        $tk = Get-VxTweakKind $t
        if ($kind -eq 'action' -or $tk -eq 'action') {
            if ($tk -ne 'action') { [void]$rejected.Add([ordered]@{ id = $id; reason = 'Keine Einmal-Aktion.' }); continue }
            if ($seen.ContainsKey($id)) { continue }
            $seen[$id] = 'action'
            $w = Test-VxWhen $t $global:VxCtx.State.profile $false
            if (-not $w.ok) { [void]$na.Add([ordered]@{ id = $id; reason = [string]$w.reason }); continue }
            [void]$actions.Add([ordered]@{ kind = 'action'; id = $id; name = [string]$t.name; category = [string]$t.category; warning = (Get-VxProp $t 'warning') })
            [void]$items.Add([ordered]@{ kind = 'action'; id = $id })
            continue
        }
        if ($kind -ne 'tweak') { [void]$rejected.Add([ordered]@{ id = $id; reason = ("Die Art '{0}' führt der Plan-Motor noch nicht aus." -f $kind) }); continue }
        $op = [string](Get-VxProp $it 'op' 'on')
        if (@('on', 'off') -notcontains $op) { [void]$rejected.Add([ordered]@{ id = $id; reason = 'Unbekannte Richtung.' }); continue }
        if ($seen.ContainsKey($id)) {
            if ($seen[$id] -ne $op) { [void]$rejected.Add([ordered]@{ id = $id; reason = 'Steht im Plan gleichzeitig auf An und Aus.' }) }
            continue
        }
        $seen[$id] = $op
        $s = Get-VxPlanItemState $t $op $src $allowRisky
        $row = [ordered]@{ kind = 'tweak'; id = $id; op = $op; name = [string]$t.name; risk = [string]$t.risk; needs = [string](Get-VxProp $t 'needs' 'none'); category = [string]$t.category; removes = ($tk -eq 'remove') }
        switch ($s.state) {
            'will' { [void]$will.Add($row); [void]$items.Add([ordered]@{ kind = 'tweak'; id = $id; op = $op }) }
            'done' { [void]$done.Add([ordered]@{ id = $id; op = $op }) }
            'na' { [void]$na.Add([ordered]@{ id = $id; reason = [string]$s.reason }) }
            default { [void]$rejected.Add([ordered]@{ id = $id; reason = [string]$s.reason }) }
        }
    }
    $on = @($will | Where-Object { $_.op -eq 'on' }).Count
    $off = $will.Count - $on
    $order = @{ safe = 0; moderate = 1; risky = 2 }
    $maxRisk = 'safe'
    $needs = [ordered]@{ explorer = $false; reboot = $false; logoff = $false }
    foreach ($w in $will) {
        if ($w.op -eq 'on' -and $order.ContainsKey([string]$w.risk) -and $order[[string]$w.risk] -gt $order[$maxRisk]) { $maxRisk = [string]$w.risk }
        if ($needs.Contains([string]$w.needs)) { $needs[[string]$w.needs] = $true }
    }
    if (-not $label) {
        if ($on -gt 0 -and $off -gt 0) { $label = ('Tweaks: {0} aktiviert, {1} zurückgesetzt' -f $on, $off) }
        elseif ($off -gt 0) { $label = ('Tweaks: {0} zurückgesetzt' -f $off) }
        elseif ($on -gt 0) { $label = ('Tweaks: {0} aktiviert' -f $on) }
        else { $label = [string]$src.name }
    }
    $purpose = [string]$src.purpose
    if ($rp -eq 'skip') { $purpose = 'toggles' }
    if ($on -eq 0 -and $off -gt 0) { $purpose = 'revert' }
    $plan = [ordered]@{
        v = 1; source = $source; label = $label; ref = $ref; items = $items.ToArray()
        options = [ordered]@{ allowRisky = $allowRisky; restorePoint = $rp; confirmOptIn = $optIn }
    }
    return [ordered]@{
        plan = $plan; journalLabel = ([string]$src.format -f $label); purpose = $purpose
        will = $will.ToArray(); done = $done.ToArray(); na = $na.ToArray(); rejected = $rejected.ToArray(); actions = $actions.ToArray()
        counts = [ordered]@{ will = $will.Count; on = $on; off = $off; actions = $actions.Count; done = $done.Count; na = $na.Count; rejected = $rejected.Count }
        maxRisk = $maxRisk; needs = $needs
        undoable = (@($will | Where-Object { -not $_.removes }).Count -gt 0)
        restorePoint = (Get-VxPlanRestorePointForecast $purpose $will.Count)
    }
}

# Job 'plan-preview': { plan } -> preview. Read-only.
function Invoke-VxPlanPreviewJob($Params) {
    Set-VxProgress 0.3 'Prüfe den Plan für deinen PC ...'
    $pv = ConvertTo-VxPlanPreview (Get-VxProp $Params 'plan')
    Set-VxProgress 1 'Fertig'
    return $pv
}

# Job 'plan-apply': { plan } -> run report. preview -> restore point -> apply -> verify -> report.
function Invoke-VxPlanApplyJob($Params) {
    $ctx = $global:VxCtx
    $sw = [Diagnostics.Stopwatch]::StartNew()
    # ---- 1 preview: the same check the UI showed; what is done, n/a or rejected never runs
    Set-VxProgress 0.01 'Prüfe den Plan für deinen PC ...'
    $pv = ConvertTo-VxPlanPreview (Get-VxProp $Params 'plan')
    $plan = $pv.plan
    $runId = (Get-Date).ToString('yyyyMMdd-HHmmss') + '-' + (New-VxRandomHex 2)
    foreach ($x in @($pv.rejected)) { Write-VxLog 'warn' ("Nicht im Plan: {0} - {1}" -f $x.id, $x.reason) }
    $onIds = @(Get-VxPowerOrderedIds @(@($pv.will | Where-Object { $_.op -eq 'on' }) | ForEach-Object { [string]$_.id }) 'apply')
    $offIds = @(Get-VxPowerOrderedIds @(@($pv.will | Where-Object { $_.op -eq 'off' }) | ForEach-Object { [string]$_.id }) 'revert')
    $steps = New-Object System.Collections.ArrayList
    foreach ($id in $onIds) { [void]$steps.Add(@{ id = $id; mode = 'apply' }) }
    foreach ($id in $offIds) { [void]$steps.Add(@{ id = $id; mode = 'revert' }) }
    $actionIds = @(@($pv.actions) | ForEach-Object { [string]$_.id })
    $results = @()
    $backupIds = New-Object System.Collections.ArrayList
    $needs = [ordered]@{ explorer = $false; reboot = $false; logoff = $false }
    $timing = $null
    $rpMade = $false
    # ---- 2 + 3 restore point (policy of settings.restorePoints) and the changes, ONE journal
    if ($steps.Count -gt 0) {
        $kind = 'apply'
        if ($onIds.Count -eq 0) { $kind = 'revert' }
        $to = 0.94
        if ($actionIds.Count -gt 0) { $to = 0.78 }
        Set-VxProgressRange 0.02 $to
        try { $run = Invoke-VxTweakRun $steps.ToArray() ([string]$pv.journalLabel) $kind ([string]$pv.purpose) }
        finally { Clear-VxProgressRange }
        $results = @($run.results)
        if ($run.backupId) { [void]$backupIds.Add([string]$run.backupId) }
        $needs = $run.needs
        $timing = $run.timing
        $rpMade = [bool]$run.restorePoint
    }
    # ---- one-shot actions (Aufräumen): the Reinigung's own executor, its own journal (deleted files do not come back)
    $act = $null
    if ($actionIds.Count -gt 0) {
        Test-VxCancel
        Set-VxProgressRange 0.78 0.94
        try { $act = Invoke-VxRunActionJob @{ ids = $actionIds; confirmOptIn = [bool]$plan.options.confirmOptIn } }
        finally { Clear-VxProgressRange }
    }
    # ---- 4 verify: read every changed tweak back
    Set-VxProgress 0.96 'Prüfe das Ergebnis ...'
    $mismatch = New-Object System.Collections.ArrayList
    $checked = 0
    foreach ($r in $results) {
        if (-not $r.ok) { continue }
        $checked++
        $expect = 'applied'
        if ([string]$r.op -eq 'off') { $expect = 'default' }
        $now = [string]$ctx.State.statuses[[string]$r.id]
        if ($now -and $now -ne $expect) {
            [void]$mismatch.Add([ordered]@{ id = [string]$r.id; expected = $expect; status = $now })
            $t = Get-VxTweak ([string]$r.id)
            $name = [string]$r.id
            if ($null -ne $t) { $name = [string]$t.name }
            Write-VxLog 'warn' ('{0}: gesetzt, liest sich aber als „{1}“ (erwartet „{2}“).' -f $name, $now, $expect)
        }
    }
    # ---- 5 report + the run record (ONE undo for everything this run changed)
    $ok = @($results | Where-Object { $_.ok }).Count
    $failed = @($results).Count - $ok
    $actOk = 0
    if ($null -ne $act) { $actOk = @(@($act.results) | Where-Object { $_.ok }).Count }
    $counts = [ordered]@{
        ok = $ok; failed = $failed
        on = @($results | Where-Object { $_.ok -and $_.op -eq 'on' }).Count; off = @($results | Where-Object { $_.ok -and $_.op -eq 'off' }).Count
        actions = $actOk; done = [int]$pv.counts.done; na = [int]$pv.counts.na; rejected = [int]$pv.counts.rejected
    }
    $undoable = ($backupIds.Count -gt 0 -and [bool]$pv.undoable)
    if ($backupIds.Count -gt 0 -or $actOk -gt 0) {
        try {
            Add-VxPlanRun ([ordered]@{ runId = $runId; at = (Get-VxNowIso); source = [string]$plan.source; label = [string]$plan.label; journalLabel = [string]$pv.journalLabel
                    ref = [string]$plan.ref; counts = $counts; backupIds = $backupIds.ToArray(); undoable = $undoable; undone = $false })
        } catch { Write-VxFileLog 'warn' ('Plan-Lauf nicht gespeichert: ' + $_.Exception.Message) }
    }
    Write-VxFileLog 'info' ("Plan '{0}' ({1}): {2} ok, {3} fehlgeschlagen, {4} Aktionen, {5} ms" -f $pv.journalLabel, $plan.source, $ok, $failed, $actOk, $sw.ElapsedMilliseconds)
    Set-VxProgress 1 'Fertig'
    $first = $null
    if ($backupIds.Count -gt 0) { $first = [string]$backupIds[0] }
    return [ordered]@{
        runId = $runId; source = [string]$plan.source; label = [string]$plan.label; journalLabel = [string]$pv.journalLabel; plan = $plan
        results = $results; actions = $act; counts = $counts
        verify = [ordered]@{ checked = $checked; ok = ($checked - $mismatch.Count); mismatches = $mismatch.ToArray() }
        skipped = [ordered]@{ done = @($pv.done); na = @($pv.na); rejected = @($pv.rejected) }
        backupId = $first; backupIds = $backupIds.ToArray(); undoable = $undoable; needs = $needs
        restorePoint = [ordered]@{ created = $rpMade; forecast = $pv.restorePoint }
        timing = $timing
    }
}

# Job 'plan-undo': { runId } (a whole run) or { backupIds:[...] } (journals, newest first). ONE job, however many
# journals the run wrote; each is replayed by the normal restore (core/Engine.ps1 Invoke-VxRestoreJob).
function Invoke-VxPlanUndoJob($Params) {
    $runId = [string](Get-VxProp $Params 'runId' '')
    $ids = @(@(Get-VxProp $Params 'backupIds' @()) | ForEach-Object { [string]$_ } | Where-Object { $_ })
    $runs = @(Get-VxPlanRuns)
    if ($runId) {
        if ($runId -notmatch '^[0-9]{8}-[0-9]{6}-[0-9a-f]{4}$') { throw 'Ungültige Lauf-Kennung.' }
        $run = @($runs | Where-Object { [string]$_.runId -eq $runId })[0]
        if ($null -eq $run) { throw 'Diesen Lauf gibt es nicht mehr. Im Verlauf kannst du die Änderung einzeln zurücknehmen.' }
        $ids = @(@($run.backupIds) | ForEach-Object { [string]$_ })
        [Array]::Reverse($ids)
    }
    $ids = @($ids | Select-Object -Unique)
    if ($ids.Count -eq 0) { throw 'Es gibt nichts zurückzunehmen.' }
    if ($ids.Count -gt 50) { throw 'Zu viele Sicherungen auf einmal.' }
    foreach ($id in $ids) { if (-not (Test-VxBackupId $id)) { throw 'Ungültige Sicherungs-ID.' } }
    $restored = 0
    $failed = 0
    $errors = New-Object System.Collections.Generic.List[string]
    $n = 0
    foreach ($id in $ids) {
        Test-VxCancel
        Set-VxProgressRange ($n / $ids.Count) (($n + 1) / $ids.Count)
        $n++
        try {
            $r = Invoke-VxRestoreJob @{ backupId = $id }
            $restored += [int]$r.restored
            $failed += [int]$r.failed
            foreach ($e in @($r.errors)) { $errors.Add([string]$e) }
        } catch {
            if ([string]$_.Exception.Message -eq 'VX_CANCELLED') { Clear-VxProgressRange; throw }
            $failed++
            $errors.Add((Get-VxErrorText $_))
            Write-VxLog 'error' (Get-VxErrorText $_)
        } finally { Clear-VxProgressRange }
    }
    # a run whose journals were all replayed is marked as taken back
    try {
        $set = @{}
        foreach ($id in $ids) { $set[$id] = $true }
        $changed = $false
        foreach ($x in $runs) {
            $own = @(@($x.backupIds) | ForEach-Object { [string]$_ })
            if ($own.Count -gt 0 -and @($own | Where-Object { -not $set.ContainsKey($_) }).Count -eq 0 -and -not [bool](Get-VxProp $x 'undone' $false)) {
                $x | Add-Member -NotePropertyName 'undone' -NotePropertyValue $true -Force
                $changed = $true
            }
        }
        if ($changed) { Save-VxPlanRuns $runs }
    } catch { $null = $_ }
    Set-VxProgress 1 'Fertig'
    return [ordered]@{ restored = $restored; failed = $failed; errors = $errors.ToArray(); journals = $ids.Count; runId = $runId; needs = (Get-VxProp (Get-VxStateDto) 'needs') }
}

function Invoke-VxPlanApi($Context, [string]$Method, [string]$Path) {
    if ($Method -ne 'GET') { return $false }
    if ($Path -eq '/api/plan/runs') {
        Send-VxJson $Context 200 ([ordered]@{ runs = @(Get-VxPlanRuns) })
        return $true
    }
    if ($Path -eq '/api/plan/sources') {
        $out = New-Object System.Collections.ArrayList
        $s = Get-VxPlanSources
        foreach ($k in $s.Keys) { [void]$out.Add([ordered]@{ id = [string]$k; name = [string]$s[$k].name; purpose = [string]$s[$k].purpose; risky = [bool]$s[$k].risky }) }
        Send-VxJson $Context 200 ([ordered]@{ sources = $out.ToArray(); kinds = @('tweak', 'action'); reserved = @('netcfg', 'gamecfg', 'gameboost', 'startup', 'maintask') })
        return $true
    }
    return $false
}
