# VELOX - core/Plan.ps1
# Plan-Motor (VELOX 4, docs/V4-ARCHITECTURE.md section 4): ONE plan object and ONE pipeline for everything that switches
# catalog tweaks on or off - whoever built the plan (a package, single switches, a KI suggestion, a wish in words,
# a profile, the Einrichtungs-Assistent, the Start button, scheduled maintenance).
#
#   plan    = { v:1, source, label, ref?, items:[ { kind:'tweak', id, op:'on'|'off', reason? } | { kind:'action', id } | an extra kind
#               of core/PlanKinds.ps1: startup, netcfg, gameboost, gamecfg, maintask ],
#               options:{ allowRisky?, restorePoint?:'policy'|'skip', confirmOptIn?, measure?, autopilot? } }
#   preview = ConvertTo-VxPlanPreview: what the plan does on THIS PC right now (will / extras / done / na / rejected / actions / conflicts)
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
        # VELOX 4.1: the Maximum package. Its automatic part is as safe as any package; only its optional row "Noch mehr, mit Risiko"
        # (data/presets.json "optional", off by default) may carry risky tweaks - and only with the ticked option allowRisky.
        maximum     = @{ name = 'Maximum-Paket'; format = 'Preset: {0}'; purpose = 'preset'; risky = $true }
        setup       = @{ name = 'Einrichtungs-Assistent'; format = 'Einrichtung: {0}'; purpose = 'preset'; risky = $false }
        manual      = @{ name = 'Einzel-Anpassungen'; format = '{0}'; purpose = 'toggles'; risky = $true }
        ai          = @{ name = 'KI-Vorschlag'; format = 'KI-Plan ({0})'; purpose = 'plan'; risky = $true }
        assistant   = @{ name = 'Frag VELOX'; format = 'KI-Plan ({0})'; purpose = 'plan'; risky = $false }
        profile     = @{ name = 'Profil'; format = 'Profil: {0}'; purpose = 'preset'; risky = $false }
        apps        = @{ name = 'Apps entfernen'; format = '{0}'; purpose = 'toggles'; risky = $false }
        network     = @{ name = 'Netzwerk'; format = '{0}'; purpose = 'plan'; risky = $false }
        game        = @{ name = 'Spiel'; format = '{0}'; purpose = 'toggles'; risky = $false }
        maintenance = @{ name = 'Wartung'; format = 'Wartung: {0}'; purpose = 'toggles'; risky = $false }
        # VELOX 4.2: the PC-Doktor's "Alles beheben" (core/Doctor.ps1 Get-VxDoctorFixPlan): safe repairs only, never risky tweaks. Items may carry
        # `reason` (why - the finding) and `fix`; the preview hands both on so every row says why it is there.
        doctor      = @{ name = 'PC-Doktor'; format = 'Doktor: {0}'; purpose = 'plan'; risky = $false }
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

# Conflict rules, in ONE place so no source can forget them (V4-ARCHITECTURE section 4, item 8):
#   exclusive  tweaks of one catalog "exclusive" group (DNS provider, power plan) exclude each other - the one that is
#              already active wins, else the first in the plan; the others are dropped with the reason
#   x3d        Ryzen X3D with two chiplets: power plans, core parking and everything the catalog warns about for X3D are
#              left out (every source but the single switch, where the user decides and the switch itself warns)
#   replaces   information: this switch replaces the active member of its group (e.g. another DNS provider)
function Get-VxPlanExclusiveOf($Tweak) { return [string](Get-VxProp $Tweak 'exclusive' '') }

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
    $autopilot = [bool](Get-VxProp $opt 'autopilot' $false)
    $measure = ([bool](Get-VxProp $opt 'measure' $false) -or $autopilot)
    $label = ([string](Get-VxProp $Raw 'label' '')).Trim()
    if ($label.Length -gt 120) { $label = $label.Substring(0, 120) }
    $ref = [string](Get-VxProp $Raw 'ref' '')
    if ($ref.Length -gt 120) { $ref = $ref.Substring(0, 120) }
    $ctx = $global:VxCtx
    $dual = $false
    try { $dual = (Test-VxDualCcdX3d $ctx.State.profile) -and ($source -ne 'manual') } catch { $dual = $false }

    $will = New-Object System.Collections.ArrayList
    $done = New-Object System.Collections.ArrayList
    $na = New-Object System.Collections.ArrayList
    $rejected = New-Object System.Collections.ArrayList
    $actions = New-Object System.Collections.ArrayList
    $extras = New-Object System.Collections.ArrayList
    $conflicts = New-Object System.Collections.ArrayList
    $items = New-Object System.Collections.ArrayList
    $seen = @{}
    $cache = @{}
    $extraKinds = @(Get-VxPlanExtraKinds)
    $raw = @(Get-VxProp $Raw 'items' @())
    if ($raw.Count -gt 2000) { throw 'Der Plan hat zu viele Einträge.' }
    foreach ($it in $raw) {
        $id = [string](Get-VxProp $it 'id' '')
        $kind = [string](Get-VxProp $it 'kind' 'tweak')
        if ($extraKinds -contains $kind) {
            $xk = $kind + ':' + $id
            $xo = [string](Get-VxProp $it 'op' '')
            $xl = [string](Get-VxProp $it 'level' '')
            if ($seen.ContainsKey($xk)) {
                if ($seen[$xk].op -ne $xo) { [void]$rejected.Add([ordered]@{ kind = $kind; id = $id; reason = 'Steht im Plan gleichzeitig auf An und Aus.' }) }
                elseif ($seen[$xk].level -ne $xl) { [void]$rejected.Add([ordered]@{ kind = $kind; id = $id; reason = 'Steht im Plan doppelt - mit verschiedenen Stufen.' }) }
                continue
            }
            $seen[$xk] = @{ op = $xo; level = $xl }
            $x = ConvertTo-VxPlanExtra $kind $it $cache
            switch ($x.state) {
                'will' {
                    $xr = [string](Get-VxProp $it 'reason' '')
                    if ($xr) { $x.row['reason'] = (Get-VxPlanCleanText $xr 400) }
                    [void]$extras.Add($x.row); [void]$items.Add($x.item)
                }
                'done' { [void]$done.Add([ordered]@{ kind = $kind; id = $id; op = [string](Get-VxProp $it 'op' 'on') }) }
                'na' { [void]$na.Add([ordered]@{ kind = $kind; id = $id; reason = [string]$x.reason }) }
                default { [void]$rejected.Add([ordered]@{ kind = $kind; id = $id; reason = [string]$x.reason }) }
            }
            continue
        }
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
            $ar = [ordered]@{ kind = 'action'; id = $id; name = [string]$t.name; category = [string]$t.category; warning = (Get-VxProp $t 'warning'); risk = [string]$t.risk; needs = [string](Get-VxProp $t 'needs' 'none'); duration = [string](Get-VxProp $t 'duration' '') }
            $arr = [string](Get-VxProp $it 'reason' '')
            if ($arr) { $ar['reason'] = (Get-VxPlanCleanText $arr 400) }
            [void]$actions.Add($ar)
            [void]$items.Add([ordered]@{ kind = 'action'; id = $id })
            continue
        }
        if ($kind -ne 'tweak') { [void]$rejected.Add([ordered]@{ id = $id; reason = ("Die Art '{0}' kennt der Plan-Motor nicht." -f $kind) }); continue }
        $op = [string](Get-VxProp $it 'op' 'on')
        if (@('on', 'off') -notcontains $op) { [void]$rejected.Add([ordered]@{ id = $id; reason = 'Unbekannte Richtung.' }); continue }
        if ($seen.ContainsKey($id)) {
            if ($seen[$id] -ne $op) { [void]$rejected.Add([ordered]@{ id = $id; reason = 'Steht im Plan gleichzeitig auf An und Aus.' }) }
            continue
        }
        $seen[$id] = $op
        if ($op -eq 'on' -and $dual -and (Test-VxX3dHostile $t)) {
            $why = 'Würde bei deinem Ryzen X3D mit zwei Chiplets Leistung kosten - VELOX lässt es weg.'
            [void]$na.Add([ordered]@{ id = $id; reason = $why })
            [void]$conflicts.Add([ordered]@{ rule = 'x3d'; id = $id; name = [string]$t.name; reason = $why })
            continue
        }
        $s = Get-VxPlanItemState $t $op $src $allowRisky
        $row = [ordered]@{ kind = 'tweak'; id = $id; op = $op; name = [string]$t.name; risk = [string]$t.risk; needs = [string](Get-VxProp $t 'needs' 'none'); category = [string]$t.category; removes = ($tk -eq 'remove'); exclusive = (Get-VxPlanExclusiveOf $t) }
        $tr = [string](Get-VxProp $it 'reason' '')
        if ($tr) { $row['reason'] = (Get-VxPlanCleanText $tr 400) }
        switch ($s.state) {
            'will' { [void]$will.Add($row); [void]$items.Add([ordered]@{ kind = 'tweak'; id = $id; op = $op }) }
            'done' { [void]$done.Add([ordered]@{ id = $id; op = $op; exclusive = $row.exclusive }) }
            'na' { [void]$na.Add([ordered]@{ id = $id; reason = [string]$s.reason }) }
            default { [void]$rejected.Add([ordered]@{ id = $id; reason = [string]$s.reason }) }
        }
    }
    # ---- exclusive groups: one winner per group
    $claim = @{}
    foreach ($d in $done) { if ([string]$d.op -eq 'on' -and [string](Get-VxProp $d 'exclusive' '')) { $g = [string]$d.exclusive; if (-not $claim.ContainsKey($g)) { $claim[$g] = [string]$d.id } } }
    foreach ($w in @($will.ToArray())) {
        $g = [string]$w.exclusive
        if ($w.op -ne 'on' -or -not $g) { continue }
        if (-not $claim.ContainsKey($g)) { $claim[$g] = [string]$w.id; continue }
        $keepId = [string]$claim[$g]
        $kt = Get-VxTweak $keepId
        $keepName = $keepId
        if ($null -ne $kt) { $keepName = [string]$kt.name }
        $why = ('Schließt sich mit „{0}“ aus - beides geht nicht zugleich.' -f $keepName)
        [void]$conflicts.Add([ordered]@{ rule = 'exclusive'; group = $g; id = [string]$w.id; name = [string]$w.name; keptId = $keepId; keptName = $keepName; reason = $why })
        [void]$rejected.Add([ordered]@{ id = [string]$w.id; reason = $why })
        $will.Remove($w)
        foreach ($i in @($items.ToArray())) { if ([string](Get-VxProp $i 'id' '') -eq [string]$w.id -and [string](Get-VxProp $i 'kind' '') -eq 'tweak') { $items.Remove($i); break } }
    }
    # a DNS server set by hand (netcfg) cannot be combined with a DNS provider tweak of the plan
    if ($claim.ContainsKey('dns-server')) {
        foreach ($x in @($extras.ToArray())) {
            if ([string]$x.kind -eq 'netcfg' -and [string]$x.id -eq 'dns') {
                $why = 'Ein DNS-Anbieter des Plans setzt die DNS-Server schon - die eigene DNS-Einstellung wird nicht zusätzlich gesetzt.'
                [void]$conflicts.Add([ordered]@{ rule = 'exclusive'; group = 'dns-server'; id = 'dns'; name = [string]$x.name; keptId = [string]$claim['dns-server']; reason = $why })
                [void]$rejected.Add([ordered]@{ kind = 'netcfg'; id = 'dns'; reason = $why })
                $extras.Remove($x)
                foreach ($i in @($items.ToArray())) { if ([string](Get-VxProp $i 'kind' '') -eq 'netcfg' -and [string](Get-VxProp $i 'id' '') -eq 'dns') { $items.Remove($i); break } }
            }
        }
    }
    # information: what a switch of a group replaces
    foreach ($w in $will) {
        $g = [string]$w.exclusive
        if ($w.op -ne 'on' -or -not $g) { continue }
        $rep = New-Object System.Collections.ArrayList
        foreach ($t2 in @($ctx.Catalog.tweaks)) {
            if ([string](Get-VxProp $t2 'exclusive' '') -ne $g -or [string]$t2.id -eq [string]$w.id) { continue }
            if ([string]$ctx.State.statuses[[string]$t2.id] -eq 'applied') { [void]$rep.Add([string]$t2.name) }
        }
        if ($rep.Count -gt 0) { [void]$conflicts.Add([ordered]@{ rule = 'replaces'; group = $g; id = [string]$w.id; name = [string]$w.name; replaces = $rep.ToArray(); reason = ('Ersetzt: ' + ($rep -join ', ')) }) }
    }
    $on = @($will | Where-Object { $_.op -eq 'on' }).Count
    $off = $will.Count - $on
    $order = @{ safe = 0; moderate = 1; risky = 2 }
    $maxRisk = 'safe'
    $needs = [ordered]@{ explorer = $false; reboot = $false; logoff = $false }
    foreach ($w in @($will.ToArray()) + @($extras.ToArray())) {
        if ($w.op -eq 'on' -and $order.ContainsKey([string]$w.risk) -and $order[[string]$w.risk] -gt $order[$maxRisk]) { $maxRisk = [string]$w.risk }
        if ($needs.Contains([string]$w.needs)) { $needs[[string]$w.needs] = $true }
    }
    # one-shot actions that need a restart (e.g. Windows Update zurücksetzen) say so too
    foreach ($ax in @($actions | Where-Object { $source -eq 'doctor' })) {
        if ($needs.Contains([string]$ax.needs)) { $needs[[string]$ax.needs] = $true }
        if ($order.ContainsKey([string]$ax.risk) -and $order[[string]$ax.risk] -gt $order[$maxRisk]) { $maxRisk = [string]$ax.risk }
    }
    if (-not $label) {
        if ($on -gt 0 -and $off -gt 0) { $label = ('Tweaks: {0} aktiviert, {1} zurückgesetzt' -f $on, $off) }
        elseif ($off -gt 0) { $label = ('Tweaks: {0} zurückgesetzt' -f $off) }
        elseif ($on -gt 0) { $label = ('Tweaks: {0} aktiviert' -f $on) }
        else { $label = [string]$src.name }
    }
    $purpose = [string]$src.purpose
    if ($rp -eq 'skip') { $purpose = 'toggles' }
    if ($on -eq 0 -and $off -gt 0 -and $extras.Count -eq 0) { $purpose = 'revert' }
    $plan = [ordered]@{
        v = 1; source = $source; label = $label; ref = $ref; items = $items.ToArray()
        options = [ordered]@{ allowRisky = $allowRisky; restorePoint = $rp; confirmOptIn = $optIn; measure = $measure; autopilot = $autopilot }
    }
    $journalKinds = @($extras | Where-Object { [string]$_.kind -ne 'maintask' -and -not ([string]$_.kind -eq 'netcfg' -and [string]$_.id -eq 'flushdns') })
    return [ordered]@{
        plan = $plan; journalLabel = ([string]$src.format -f $label); purpose = $purpose
        will = $will.ToArray(); extras = $extras.ToArray(); done = $done.ToArray(); na = $na.ToArray(); rejected = $rejected.ToArray(); actions = $actions.ToArray(); conflicts = $conflicts.ToArray()
        counts = [ordered]@{ will = $will.Count; on = $on; off = $off; actions = $actions.Count; extras = $extras.Count; done = $done.Count; na = $na.Count; rejected = $rejected.Count; conflicts = @($conflicts | Where-Object { [string]$_.rule -ne 'replaces' }).Count }
        maxRisk = $maxRisk; needs = $needs
        undoable = ((@($will | Where-Object { -not $_.removes }).Count -gt 0) -or $journalKinds.Count -gt 0)
        measure = $measure; autopilot = $autopilot
        restorePoint = (Get-VxPlanRestorePointForecast $purpose ($will.Count + $extras.Count))
    }
}

# Job 'plan-preview': { plan } -> preview. Read-only.
function Invoke-VxPlanPreviewJob($Params) {
    Set-VxProgress 0.3 'Prüfe den Plan für deinen PC ...'
    $pv = ConvertTo-VxPlanPreview (Get-VxProp $Params 'plan')
    Set-VxProgress 1 'Fertig'
    return $pv
}

# A run that other executors added journals to afterwards (the profile page's theme / game values): the journals join the
# run record, so ONE undo of the run takes them back too.
function Add-VxPlanRunJournals([string]$RunId, $Ids) {
    $ids = @(@($Ids) | ForEach-Object { [string]$_ } | Where-Object { $_ })
    if (-not $RunId -or $ids.Count -eq 0) { return }
    $runs = @(Get-VxPlanRuns)
    $x = @($runs | Where-Object { [string]$_.runId -eq $RunId })[0]
    if ($null -eq $x) { return }
    $rest = @(Get-VxPlanRestorableJournals $ids)
    $all = @(@(Get-VxProp $x 'journalIds' @(Get-VxProp $x 'backupIds' @())) | ForEach-Object { [string]$_ }) + $ids | Select-Object -Unique
    $back = @(@(Get-VxProp $x 'backupIds' @()) | ForEach-Object { [string]$_ }) + $rest | Select-Object -Unique
    $x | Add-Member -NotePropertyName 'journalIds' -NotePropertyValue @($all | Sort-Object) -Force
    $x | Add-Member -NotePropertyName 'backupIds' -NotePropertyValue @($back | Sort-Object) -Force
    $x | Add-Member -NotePropertyName 'undoable' -NotePropertyValue ($back.Count -gt 0) -Force
    Save-VxPlanRuns $runs
}

# Job 'plan-apply': { plan } -> run report. preview -> restore point -> apply -> verify -> report.
# Order: catalog tweaks (ONE journal) -> one-shot actions (Aufräumen) -> the extra kinds (core/PlanKinds.ps1, each with its own
# journal) -> measuring step (autopilot) -> verify -> report. Every journal of the run is in the run record.
function Invoke-VxPlanApplyJob($Params) {
    $ctx = $global:VxCtx
    $sw = [Diagnostics.Stopwatch]::StartNew()
    # ---- 1 preview: the same check the UI showed; what is done, n/a or rejected never runs
    Set-VxProgress 0.01 'Prüfe den Plan für deinen PC ...'
    $pv = ConvertTo-VxPlanPreview (Get-VxProp $Params 'plan')
    $plan = $pv.plan
    $runId = (Get-Date).ToString('yyyyMMdd-HHmmss') + '-' + (New-VxRandomHex 2)
    foreach ($x in @($pv.rejected)) { Write-VxLog 'warn' ("Nicht im Plan: {0} - {1}" -f $x.id, $x.reason) }
    $measureBefore = $null
    if ([bool]$pv.measure) { $measureBefore = Get-VxPlanMeasureSnapshot }
    $onIds = @(Get-VxPowerOrderedIds @(@($pv.will | Where-Object { $_.op -eq 'on' }) | ForEach-Object { [string]$_.id }) 'apply')
    $offIds = @(Get-VxPowerOrderedIds @(@($pv.will | Where-Object { $_.op -eq 'off' }) | ForEach-Object { [string]$_.id }) 'revert')
    $steps = New-Object System.Collections.ArrayList
    foreach ($id in $onIds) { [void]$steps.Add(@{ id = $id; mode = 'apply' }) }
    foreach ($id in $offIds) { [void]$steps.Add(@{ id = $id; mode = 'revert' }) }
    $actionIds = @(@($pv.actions) | ForEach-Object { [string]$_.id })
    $extraItems = @(@($plan.items) | Where-Object { (Get-VxPlanExtraKinds) -contains [string](Get-VxProp $_ 'kind' '') })
    $results = @()
    $journalIds = New-Object System.Collections.ArrayList
    $needs = [ordered]@{ explorer = $false; reboot = $false; logoff = $false }
    $timing = $null
    $rpMade = $false
    $more = ($actionIds.Count -gt 0 -or $extraItems.Count -gt 0)
    # ---- 2 + 3 restore point (policy of settings.restorePoints) and the changes, ONE journal
    if ($steps.Count -gt 0) {
        $kind = 'apply'
        if ($onIds.Count -eq 0) { $kind = 'revert' }
        $to = 0.9
        if ($more) { $to = 0.55 }
        Set-VxProgressRange 0.02 $to
        try { $run = Invoke-VxTweakRun $steps.ToArray() ([string]$pv.journalLabel) $kind ([string]$pv.purpose) }
        finally { Clear-VxProgressRange }
        $results = @($run.results)
        if ($run.backupId) { [void]$journalIds.Add([string]$run.backupId) }
        $needs = $run.needs
        $timing = $run.timing
        $rpMade = [bool]$run.restorePoint
    }
    $tweakJournal = $null
    if ($journalIds.Count -gt 0) { $tweakJournal = [string]$journalIds[0] }
    # ---- one-shot actions (Aufräumen): the Reinigung's own executor, its own journal (deleted files do not come back)
    $act = $null
    if ($actionIds.Count -gt 0) {
        Test-VxCancel
        Set-VxProgressRange 0.55 0.72
        $before = @(Get-VxBackupIds)
        try { $act = Invoke-VxRunActionJob @{ ids = $actionIds; confirmOptIn = [bool]$plan.options.confirmOptIn } }
        finally { Clear-VxProgressRange; foreach ($j in @(Get-VxPlanNewJournals $before)) { [void]$journalIds.Add([string]$j) } }
    }
    # VELOX 4.2: a repair of the PC-Doktor that asks for a restart (Windows Update zurücksetzen) says so in the report
    if ($null -ne $act -and [string]$plan.source -eq 'doctor') {
        foreach ($ar in @($act.results)) {
            $at = Get-VxTweak ([string]$ar.id)
            if ($ar.ok -and $null -ne $at -and [string](Get-VxProp $at 'needs' 'none') -eq 'reboot') { $needs['reboot'] = $true }
        }
    }
    # ---- the extra kinds: Autostart, Netzwerk, Spiele, Wartung - each executor keeps its own journal
    $ex = $null
    if ($extraItems.Count -gt 0) {
        Test-VxCancel
        Set-VxProgressRange 0.72 0.9
        try { $ex = Invoke-VxPlanExtras $extraItems ([string]$pv.journalLabel) }
        finally { Clear-VxProgressRange }
        foreach ($j in @($ex.journals)) { [void]$journalIds.Add([string]$j) }
    }
    # ---- 4 verify: read every changed tweak back
    Set-VxProgress 0.92 'Prüfe das Ergebnis ...'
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
    # ---- measuring step (autopilot): the same score signals before and after - what was measured, not what was promised
    $measure = $null
    if ([bool]$pv.measure) {
        Set-VxProgress 0.95 'Messe das Ergebnis ...'
        $after = Get-VxPlanMeasureSnapshot
        $measure = [ordered]@{ kind = 'score'; before = $measureBefore; after = $after; delta = $null; note = 'Der PC-Score zählt, wie vollständig dein Setup ist. Er misst keine FPS - dafür gibt es unter „Spiele › Messen“ die Messung im Spiel.' }
        if ($null -ne $measureBefore -and $null -ne $after -and $null -ne $measureBefore.score -and $null -ne $after.score) { $measure.delta = [int]$after.score - [int]$measureBefore.score }
    }
    # ---- 5 report + the run record (ONE undo for everything this run changed)
    $backupIds = @(Get-VxPlanRestorableJournals @($journalIds))
    if ($null -ne $tweakJournal -and $backupIds -notcontains $tweakJournal) { $backupIds = @($tweakJournal) + $backupIds }
    $backupIds = @($backupIds | Sort-Object)
    $ok = @($results | Where-Object { $_.ok }).Count
    $failed = @($results).Count - $ok
    $exOk = 0
    $exResults = @()
    if ($null -ne $ex) { $exResults = @($ex.results); $exOk = @($exResults | Where-Object { $_.ok }).Count; $failed += ($exResults.Count - $exOk) }
    $actOk = 0
    if ($null -ne $act) { $actOk = @(@($act.results) | Where-Object { $_.ok }).Count }
    $counts = [ordered]@{
        ok = $ok; failed = $failed
        on = @($results | Where-Object { $_.ok -and $_.op -eq 'on' }).Count; off = @($results | Where-Object { $_.ok -and $_.op -eq 'off' }).Count
        actions = $actOk; extras = $exOk; done = @($pv.done).Count; na = @($pv.na).Count; rejected = @($pv.rejected).Count; conflicts = [int]$pv.counts.conflicts
    }
    $undoable = ($backupIds.Count -gt 0 -and [bool]$pv.undoable)
    if ($journalIds.Count -gt 0 -or $actOk -gt 0 -or $exOk -gt 0) {
        try {
            Add-VxPlanRun ([ordered]@{ runId = $runId; at = (Get-VxNowIso); source = [string]$plan.source; label = [string]$plan.label; journalLabel = [string]$pv.journalLabel
                    ref = [string]$plan.ref; counts = $counts; backupIds = $backupIds; journalIds = @($journalIds | Sort-Object); undoable = $undoable; undone = $false
                    autopilot = [bool]$pv.autopilot; measure = $measure })
        } catch { Write-VxFileLog 'warn' ('Plan-Lauf nicht gespeichert: ' + $_.Exception.Message) }
    }
    # VELOX 4.2 (Testmodus only): what ran "repairs" the fixture PC of the PC-Doktor, so its next scan shows the difference
    if ($ctx.Simulate) {
        try {
            $simIds = New-Object System.Collections.ArrayList
            foreach ($r in $results) { if ($r.ok) { [void]$simIds.Add('tweak:' + [string]$r.id) } }
            if ($null -ne $act) { foreach ($r in @($act.results)) { if ($r.ok) { [void]$simIds.Add('action:' + [string]$r.id) } } }
            foreach ($r in $exResults) { if ($r.ok) { [void]$simIds.Add(([string]$r.kind) + ':' + [string]$r.id) } }
            Add-VxDoctorSimDone $simIds.ToArray()
        } catch { $null = $_ }
    }
    Write-VxFileLog 'info' ("Plan '{0}' ({1}): {2} ok, {3} fehlgeschlagen, {4} Aktionen, {5} weitere, {6} ms" -f $pv.journalLabel, $plan.source, $ok, $failed, $actOk, $exOk, $sw.ElapsedMilliseconds)
    Set-VxProgress 1 'Fertig'
    $first = $null
    if ($backupIds.Count -gt 0) { $first = [string]$backupIds[0] }
    if ($null -ne $tweakJournal) { $first = $tweakJournal }
    return [ordered]@{
        runId = $runId; source = [string]$plan.source; label = [string]$plan.label; journalLabel = [string]$pv.journalLabel; plan = $plan
        results = $results; actions = $act; extras = [ordered]@{ results = $exResults }; counts = $counts
        verify = [ordered]@{ checked = $checked; ok = ($checked - $mismatch.Count); mismatches = $mismatch.ToArray() }
        skipped = [ordered]@{ done = @($pv.done); na = @($pv.na); rejected = @($pv.rejected) }
        conflicts = @($pv.conflicts)
        backupId = $first; backupIds = $backupIds; journalIds = @($journalIds | Sort-Object); undoable = $undoable; needs = $needs
        autopilot = [bool]$pv.autopilot; measure = $measure
        restorePoint = [ordered]@{ created = $rpMade; forecast = $pv.restorePoint }
        timing = $timing; durationMs = [int]$sw.ElapsedMilliseconds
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
        Send-VxJson $Context 200 ([ordered]@{ sources = $out.ToArray(); kinds = (@('tweak', 'action') + @(Get-VxPlanExtraKinds)); reserved = @() })
        return $true
    }
    return $false
}
