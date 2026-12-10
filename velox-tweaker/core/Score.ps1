# VELOX - core/Score.ps1
# PC-Score 2.0: an honest 0-100 score computed from REAL signals only - no benchmark, no made-up numbers.
# Five components, each explained in plain German and shown with its weight:
#   coverage  (30)  how much of the recommended package for this PC's goal is switched on (Presets + settings.setup.goal)
#   doctor    (30)  the PC-Doktor grades of crashes, drivers, security, battery and the VELOX update (the last scan)
#   disks     (15)  disk health and free space (the PC-Doktor areas "Datenträger" and "Speicher-Analyse")
#   startup   (15)  how many programs start with Windows (read live)
#   order     (10)  foreign tweaks of other tools (the last Detweak scan)
# A component that cannot be measured (no PC-Doktor scan yet, no Detweak scan yet) is left out and the rest
# is re-weighted - the UI says so ("3 von 5 Bereichen gemessen"). Every check is stored locally (score-history
# in the data root, newest 60) with the facts behind each component, so "Was hat den Score verändert" can name
# the real cause of a change. Read-only: nothing here changes the PC.
#
#   Get-VxScoreCompute           -> @{ score; measured; measuredWeight; confidence; components; fingerprint; goal }
#   Add-VxScorePoint             computes, compares with the last point and stores a new one
#   Add-VxScoreAuto              after a job that changes the picture (called from Invoke-VxJobBody, never throws)
#   Invoke-VxScoreCheckJob       job 'score-check' {} -> { point, history }
#   Invoke-VxScoreApi            GET /api/score -> { history, last, defs, goal }
# Only function definitions.

function Get-VxScoreDefs {
    return @(
        [ordered]@{ id = 'coverage'; label = 'Empfohlene Optimierungen'; weight = 30; icon = 'sliders'
            desc = 'Wie viel von dem Paket, das zu deinem Ziel passt, ist bei dir schon eingeschaltet. Das ist kein Benchmark – es zeigt nur, wie weit du mit dem Empfohlenen bist.' }
        [ordered]@{ id = 'doctor'; label = 'PC-Gesundheit'; weight = 30; icon = 'hz'
            desc = 'Die Noten des PC-Doktors für Abstürze, Treiber, Sicherheit, Akku und VELOX-Update. „Gut“ zählt voll, „Prüfen“ gut die Hälfte, „Kritisch“ kaum.' }
        [ordered]@{ id = 'disks'; label = 'Laufwerke'; weight = 15; icon = 'drive'
            desc = 'Zustand deiner Datenträger (SMART, Verschleiß) und wie viel Platz auf dem Systemlaufwerk frei ist – laut dem letzten PC-Doktor-Befund.' }
        [ordered]@{ id = 'startup'; label = 'Autostart'; weight = 15; icon = 'power'
            desc = 'Wie viele Programme mit Windows starten. Bis 5 ist ideal; jedes weitere kostet Startzeit und Arbeitsspeicher.' }
        [ordered]@{ id = 'order'; label = 'Ordnung'; weight = 10; icon = 'undo'
            desc = 'Wie viele Einstellungen von anderen Tweak-Tools auf deinem PC stecken (laut dem letzten Scan nach Fremd-Tweaks). Fremd-Tweaks machen Ergebnisse schwer nachvollziehbar.' }
    )
}

function Get-VxScoreMaxPoints { return 60 }

function Get-VxScoreFile {
    $suffix = ''
    if ($global:VxCtx.Simulate) { $suffix = '-sim' }
    return (Get-VxDataPath ('score-history' + $suffix + '.json'))
}

function Get-VxScoreHistory {
    $f = Get-VxScoreFile
    if ([IO.File]::Exists($f)) {
        try {
            $d = ConvertTo-VxHashtable (Read-VxJsonFile $f)
            if ($d -is [hashtable] -and $d.points -is [array]) { return $d }
        } catch { $null = $_ }
    }
    return @{ version = 1; points = @() }
}

function Save-VxScoreHistory($H) {
    try { Write-VxJsonFile -Path (Get-VxScoreFile) -InputObject $H } catch { Write-VxFileLog 'warn' ('PC-Score: Verlauf nicht gespeichert: ' + $_.Exception.Message) }
}

function Get-VxScoreState([double]$Score) {
    if ($Score -ge 80) { return 'good' }
    if ($Score -ge 50) { return 'warn' }
    return 'bad'
}

function Get-VxScoreGradeValue([string]$Grade) {
    switch ($Grade) { 'good' { return 100 } 'warn' { return 55 } 'bad' { return 15 } default { return $null } }
}

function Get-VxScoreGradeWord([string]$Grade) {
    switch ($Grade) { 'good' { return 'gut' } 'warn' { return 'prüfen' } 'bad' { return 'kritisch' } default { return 'offen' } }
}

# The preset key whose coverage counts: the goal of the setup wizard, else Laptop for a laptop, else the safest package.
function Get-VxScoreGoal {
    $ctx = $global:VxCtx
    $goal = ''
    try { $goal = [string]$ctx.Settings.setup.goal } catch { $goal = '' }
    $prof = $ctx.State.profile
    $fivem = $false
    if ($goal) {
        $key = Get-VxSetupGoalPresetKey $goal $fivem
        if ($key) { return @{ id = $goal; key = $key } }
    }
    $ff = [string](Get-VxProp $prof 'formFactor' '')
    if ($ff -eq 'laptop') { return @{ id = ''; key = 'laptop' } }
    return @{ id = ''; key = 'safe' }
}

function Measure-VxScoreCoverage {
    $ctx = $global:VxCtx
    $g = Get-VxScoreGoal
    $r = Resolve-VxPreset $g.key $ctx.State.profile
    $name = [string]$g.key
    if ($null -ne $r) { $name = [string]$r.name }
    $total = 0; $applied = 0
    if ($null -ne $r) {
        foreach ($id in @($r.toggles)) {
            $st = [string]$ctx.State.statuses[[string]$id]
            if ($st -eq 'na' -or $st -eq '') { continue }
            $total++
            if ($st -eq 'applied') { $applied++ }
        }
    }
    $c = [ordered]@{ id = 'coverage'; measured = $false; score = $null; summary = ''; facts = [ordered]@{ applied = $applied; total = $total; preset = [string]$g.key; presetName = $name } }
    if ($total -eq 0) { $c.summary = 'Noch kein Paket bestimmt.'; return $c }
    $c.measured = $true
    $c.score = [int][math]::Round(100.0 * $applied / $total)
    $c.summary = ('{0} von {1} Tweaks aus „{2}“ sind aktiv' -f $applied, $total, $name)
    return $c
}

function Measure-VxScoreDoctor {
    $rep = Get-VxDoctorLast
    $c = [ordered]@{ id = 'doctor'; measured = $false; score = $null; summary = 'Noch kein PC-Doktor-Befund – starte den PC-Doktor.'; facts = [ordered]@{ grades = [ordered]@{}; scanned = $null } }
    if ($null -eq $rep) { return $c }
    $vals = New-Object System.Collections.ArrayList
    $bad = 0; $warn = 0
    foreach ($a in @(Get-VxProp $rep 'areas' @())) {
        $id = [string]$a.id
        if (@('disks', 'space', 'startup') -contains $id) { continue }
        $v = Get-VxScoreGradeValue ([string]$a.grade)
        if ($null -eq $v) { continue }
        $c.facts.grades[$id] = [string]$a.grade
        [void]$vals.Add($v)
        if ([string]$a.grade -eq 'bad') { $bad++ } elseif ([string]$a.grade -eq 'warn') { $warn++ }
    }
    $c.facts.scanned = Get-VxProp $rep 'scanned'
    if ($vals.Count -eq 0) { return $c }
    $c.measured = $true
    $sum = 0.0; foreach ($v in $vals) { $sum += $v }
    $c.score = [int][math]::Round($sum / $vals.Count)
    $parts = @()
    if ($bad) { $parts += ('{0} kritisch' -f $bad) }
    if ($warn) { $parts += ('{0} zum Prüfen' -f $warn) }
    if ($parts.Count -eq 0) { $parts += 'alles in Ordnung' }
    $c.summary = ('{0} Bereiche geprüft: {1}' -f $vals.Count, ($parts -join ', '))
    return $c
}

function Measure-VxScoreDisks {
    $rep = Get-VxDoctorLast
    $c = [ordered]@{ id = 'disks'; measured = $false; score = $null; summary = 'Noch kein PC-Doktor-Befund – starte den PC-Doktor.'; facts = [ordered]@{ grades = [ordered]@{}; freePct = $null } }
    if ($null -eq $rep) { return $c }
    $vals = New-Object System.Collections.ArrayList
    foreach ($a in @(Get-VxProp $rep 'areas' @())) {
        $id = [string]$a.id
        if (@('disks', 'space') -notcontains $id) { continue }
        $v = Get-VxScoreGradeValue ([string]$a.grade)
        if ($null -eq $v) { continue }
        $c.facts.grades[$id] = [string]$a.grade
        [void]$vals.Add($v)
        if ($id -eq 'disks') {
            foreach ($vol in @(Get-VxProp (Get-VxProp $a 'data') 'volumes' @())) {
                if ([bool](Get-VxProp $vol 'system' $false)) { $c.facts.freePct = [double](Get-VxProp $vol 'freePct' 0) }
            }
        }
    }
    if ($vals.Count -eq 0) { return $c }
    $c.measured = $true
    $sum = 0.0; foreach ($v in $vals) { $sum += $v }
    $score = [int][math]::Round($sum / $vals.Count)
    $free = $c.facts.freePct
    $note = ''
    if ($null -ne $free) {
        if ($free -lt 10 -and $score -gt 35) { $score = 35; $note = ', Systemlaufwerk fast voll' }
        elseif ($free -lt 20 -and $score -gt 70) { $score = 70; $note = ', Systemlaufwerk wird knapp' }
    }
    $c.score = $score
    $worst = 'good'
    foreach ($k in @($c.facts.grades.Keys)) { if ([string]$c.facts.grades[$k] -eq 'bad') { $worst = 'bad' } elseif ([string]$c.facts.grades[$k] -eq 'warn' -and $worst -ne 'bad') { $worst = 'warn' } }
    $freeText = ''
    if ($null -ne $free) { $freeText = (' · {0} % frei auf dem Systemlaufwerk' -f (Format-VxNumber $free 0)) }
    $c.summary = ('Laufwerke: {0}{1}{2}' -f (Get-VxScoreGradeWord $worst), $freeText, $note)
    return $c
}

function Measure-VxScoreStartup {
    $c = [ordered]@{ id = 'startup'; measured = $false; score = $null; summary = 'Autostart konnte nicht gelesen werden.'; facts = [ordered]@{ enabled = $null; total = $null } }
    $items = $null
    try { $items = @(Get-VxStartupItems) } catch { return $c }
    $en = @($items | Where-Object { $_.enabled }).Count
    $c.facts.enabled = $en; $c.facts.total = @($items).Count
    $c.measured = $true
    if ($en -le 5) { $c.score = 100 } elseif ($en -le 10) { $c.score = 85 } elseif ($en -le 15) { $c.score = 65 } elseif ($en -le 25) { $c.score = 40 } else { $c.score = 20 }
    $c.summary = ('{0} von {1} Autostart-Einträgen sind aktiv' -f $en, @($items).Count)
    return $c
}

function Measure-VxScoreOrder {
    $st = $global:VxCtx.State
    $c = [ordered]@{ id = 'order'; measured = $false; score = $null; summary = 'Noch kein Scan nach Fremd-Tweaks – starte die Suche.'; facts = [ordered]@{ foreign = $null } }
    if (-not $st.ContainsKey('foreignCount') -or $null -eq $st.foreignCount) { return $c }
    $n = [int]$st.foreignCount
    $c.facts.foreign = $n
    $c.measured = $true
    if ($n -le 0) { $c.score = 100 } elseif ($n -le 3) { $c.score = 85 } elseif ($n -le 8) { $c.score = 65 } elseif ($n -le 15) { $c.score = 45 } else { $c.score = 25 }
    if ($n -eq 0) { $c.summary = 'Keine Fremd-Tweaks gefunden' } elseif ($n -eq 1) { $c.summary = '1 Fremd-Tweak gefunden' } else { $c.summary = ('{0} Fremd-Tweaks gefunden' -f $n) }
    return $c
}

# Facts as one stable text (sorted keys; the scan time is left out) - for the fingerprint and for "did anything change".
function Get-VxScoreFactsText($Facts) {
    if ($null -eq $Facts) { return '' }
    if ($Facts -is [System.Collections.IDictionary]) {
        $parts = New-Object System.Collections.ArrayList
        foreach ($k in @($Facts.Keys | Sort-Object)) {
            if ([string]$k -eq 'scanned') { continue }
            [void]$parts.Add(([string]$k + '=' + (Get-VxScoreFactsText $Facts[$k])))
        }
        return ('{' + ($parts -join ';') + '}')
    }
    return [string]$Facts
}

# All five components + the total. Pure reads.
function Get-VxScoreCompute {
    $defs = @{}
    foreach ($d in @(Get-VxScoreDefs)) { $defs[[string]$d.id] = $d }
    $raw = @((Measure-VxScoreCoverage), (Measure-VxScoreDoctor), (Measure-VxScoreDisks), (Measure-VxScoreStartup), (Measure-VxScoreOrder))
    $mw = 0.0
    foreach ($c in $raw) { if ($c.measured) { $mw += [double]$defs[[string]$c.id].weight } }
    $total = 0.0
    $out = New-Object System.Collections.ArrayList
    $fp = New-Object System.Collections.ArrayList
    foreach ($c in $raw) {
        $d = $defs[[string]$c.id]
        $contrib = 0.0
        if ($c.measured -and $mw -gt 0) { $contrib = [double]$c.score * [double]$d.weight / $mw; $total += $contrib }
        $state = 'na'
        if ($c.measured) { $state = Get-VxScoreState ([double]$c.score) }
        [void]$out.Add([ordered]@{
                id = [string]$c.id; label = [string]$d.label; weight = [int]$d.weight; measured = [bool]$c.measured; score = $c.score; state = $state
                points = [math]::Round($contrib, 1); summary = [string]$c.summary; facts = $c.facts })
        [void]$fp.Add(([string]$c.id + '=' + [string]$c.score + ':' + (Get-VxScoreFactsText $c.facts)))
    }
    $score = $null
    if ($mw -gt 0) { $score = [int][math]::Round($total) }
    $measured = @($raw | Where-Object { $_.measured }).Count
    $conf = 'high'
    if ($mw -lt 55) { $conf = 'low' } elseif ($mw -lt 100) { $conf = 'medium' }
    $g = Get-VxScoreGoal
    return @{ score = $score; measured = $measured; measuredWeight = [int]$mw; confidence = $conf; components = $out.ToArray(); fingerprint = ($fp -join '|'); goal = $g }
}

# ------------------------------------------------------------------ what changed

function Get-VxScoreComponentChange($Prev, $Cur) {
    $id = [string]$Cur.id
    $pf = $Prev.facts; $cf = $Cur.facts
    switch ($id) {
        'coverage' {
            $d = [int]$cf.applied - [int]$pf.applied
            if ($d -gt 0) { return ('{0} empfohlene{1} mehr aktiv ({2} von {3}).' -f $d, $(if ($d -eq 1) { 'r Tweak' } else { ' Tweaks' }), $cf.applied, $cf.total) }
            if ($d -lt 0) { return ('{0} empfohlene{1} weniger aktiv ({2} von {3}).' -f (-$d), $(if ($d -eq -1) { 'r Tweak' } else { ' Tweaks' }), $cf.applied, $cf.total) }
            if ([string]$pf.preset -ne [string]$cf.preset) { return ('Das Ziel hat sich geändert: jetzt zählt „{0}“.' -f $cf.presetName) }
            if ([int]$pf.total -ne [int]$cf.total) { return ('Die Zahl der empfohlenen Tweaks für diesen PC hat sich geändert ({0} statt {1}).' -f $cf.total, $pf.total) }
            return $null
        }
        'startup' {
            if ([int]$pf.enabled -eq [int]$cf.enabled) { return $null }
            return ('Autostart: {0} statt {1} aktive Einträge.' -f $cf.enabled, $pf.enabled)
        }
        'order' {
            if ([int]$pf.foreign -eq [int]$cf.foreign) { return $null }
            return ('Fremd-Tweaks: {0} statt {1}.' -f $cf.foreign, $pf.foreign)
        }
        default {
            $ch = New-Object System.Collections.ArrayList
            foreach ($k in @($cf.grades.Keys)) {
                $a = [string]$cf.grades[$k]
                $b = ''
                if ($null -ne $pf.grades -and $pf.grades.Contains($k)) { $b = [string]$pf.grades[$k] }
                if ($a -ne $b) {
                    $name = Get-VxScoreAreaName $k
                    if ($b) { [void]$ch.Add(('{0}: jetzt „{1}“ statt „{2}“' -f $name, (Get-VxScoreGradeWord $a), (Get-VxScoreGradeWord $b))) }
                    else { [void]$ch.Add(('{0}: jetzt „{1}“' -f $name, (Get-VxScoreGradeWord $a))) }
                }
            }
            if ($id -eq 'disks' -and $null -ne $cf.freePct -and $null -ne $pf.freePct -and [math]::Abs([double]$cf.freePct - [double]$pf.freePct) -ge 3) {
                [void]$ch.Add(('Freier Platz: {0} % statt {1} %' -f (Format-VxNumber ([double]$cf.freePct) 0), (Format-VxNumber ([double]$pf.freePct) 0)))
            }
            if ($ch.Count -gt 0) { return (($ch -join '; ') + '.') }
            return $null
        }
    }
}

function Get-VxScoreAreaName([string]$Id) {
    switch ($Id) {
        'disks' { return 'Datenträger' } 'space' { return 'Speicher' } 'crashes' { return 'Abstürze' } 'drivers' { return 'Treiber' }
        'startup' { return 'Startzeit' } 'security' { return 'Sicherheit' } 'battery' { return 'Akku' } 'velox' { return 'VELOX-Update' }
        default { return $Id }
    }
}

# The reasons why the score moved between two points: one row per component that changed.
function Get-VxScoreChanges($Prev, $Cur) {
    $out = New-Object System.Collections.ArrayList
    if ($null -eq $Prev) { return @() }
    $pm = @{}
    foreach ($c in @($Prev.components)) { $pm[[string]$c.id] = $c }
    foreach ($c in @($Cur.components)) {
        $p = $pm[[string]$c.id]
        if ($null -eq $p) { continue }
        $pm2 = [bool]$p.measured; $cm = [bool]$c.measured
        if (-not $pm2 -and -not $cm) { continue }
        if (-not $pm2 -and $cm) {
            [void]$out.Add([ordered]@{ id = [string]$c.id; label = [string]$c.label; delta = [double]$c.points; direction = 'new'; text = ('Neu gemessen: {0} ({1} von 100).' -f [string]$c.summary, $c.score) })
            continue
        }
        if ($pm2 -and -not $cm) {
            [void]$out.Add([ordered]@{ id = [string]$c.id; label = [string]$c.label; delta = (-[double]$p.points); direction = 'lost'; text = 'Wird gerade nicht mehr gemessen.' })
            continue
        }
        $ds = [int]$c.score - [int]$p.score
        $dp = [math]::Round([double]$c.points - [double]$p.points, 1)
        $text = Get-VxScoreComponentChange $p $c
        if ($null -eq $text) {
            if ($ds -eq 0) { continue }
            $text = 'Die Bewertung dieses Bereichs hat sich verschoben.'
        }
        $dir = 'same'
        if ($dp -gt 0.04) { $dir = 'up' } elseif ($dp -lt -0.04) { $dir = 'down' }
        [void]$out.Add([ordered]@{ id = [string]$c.id; label = [string]$c.label; delta = $dp; direction = $dir; text = $text })
    }
    return @($out.ToArray() | Sort-Object -Property @{ Expression = { [math]::Abs([double]$_.delta) } } -Descending)
}

# ------------------------------------------------------------------ history

function Get-VxScoreReasonLabel([string]$Reason) {
    switch ($Reason) {
        'manual' { return 'Manuell geprüft' } 'scan' { return 'Nach dem System-Scan' } 'apply' { return 'Nach angewendeten Tweaks' } 'revert' { return 'Nach zurückgesetzten Tweaks' }
        'restore' { return 'Nach einer Wiederherstellung' } 'detweak' { return 'Nach dem Zurücksetzen von Fremd-Tweaks' } 'run-action' { return 'Nach dem Aufräumen' } 'startup-set' { return 'Nach einer Autostart-Änderung' }
        'tuner-apply' { return 'Nach dem Spiel-Tuning' } 'tuner-revert' { return 'Nach dem Zurücknehmen des Tunings' } 'doctor-scan' { return 'Nach dem PC-Doktor' }
        'profile-apply' { return 'Nach dem Profil-Import' } 'plan-apply' { return 'Nach einer Optimierung' } 'plan-undo' { return 'Nach dem Rückgängigmachen' } 'setup' { return 'Nach der Einrichtung' } 'maintenance' { return 'Geplante Wartung' }
        default { return 'Geprüft' }
    }
}

# Computes the score now, stores it and returns @{ point; history; added }. Auto checks (not -Force) store nothing when no
# signal changed since the last point; a forced one younger than 60 s replaces the last point instead of piling up.
function Add-VxScorePoint([string]$Reason = 'manual', [switch]$Force) {
    $cur = Get-VxScoreCompute
    $h = Get-VxScoreHistory
    $pts = New-Object System.Collections.ArrayList
    foreach ($p in @($h.points)) { if ($null -ne $p) { [void]$pts.Add($p) } }
    $last = $null
    if ($pts.Count -gt 0) { $last = $pts[$pts.Count - 1] }
    if ($null -ne $last -and -not $Force -and [string]$last.fingerprint -eq [string]$cur.fingerprint) {
        return @{ point = $last; history = $pts.ToArray(); added = $false }
    }
    $prevForDiff = $last
    $now = Get-Date
    if ($null -ne $last -and $Force) {
        $age = 9999.0
        try { $age = ($now - [datetime]::Parse([string]$last.at, [Globalization.CultureInfo]::InvariantCulture)).TotalSeconds } catch { $age = 9999.0 }
        if ($age -lt 60) {
            # checked again within a minute: nothing new to say when nothing changed, else the point is replaced
            if ([string]$last.fingerprint -eq [string]$cur.fingerprint) { return @{ point = $last; history = $pts.ToArray(); added = $false } }
            $pts.RemoveAt($pts.Count - 1); $prevForDiff = $null
            if ($pts.Count -gt 0) { $prevForDiff = $pts[$pts.Count - 1] }
        }
    }
    $point = [ordered]@{
        at = $now.ToString('yyyy-MM-ddTHH:mm:ss'); score = $cur.score; measured = $cur.measured; measuredWeight = $cur.measuredWeight; confidence = $cur.confidence
        reason = $Reason; reasonLabel = (Get-VxScoreReasonLabel $Reason); components = $cur.components; fingerprint = $cur.fingerprint
        goal = [string]$cur.goal.id; presetKey = [string]$cur.goal.key; simulated = [bool]$global:VxCtx.Simulate
    }
    $point['changes'] = @(Get-VxScoreChanges $prevForDiff $point)
    $point['delta'] = $null
    if ($null -ne $prevForDiff -and $null -ne $prevForDiff.score -and $null -ne $cur.score) { $point['delta'] = [int]$cur.score - [int]$prevForDiff.score }
    [void]$pts.Add($point)
    while ($pts.Count -gt (Get-VxScoreMaxPoints)) { $pts.RemoveAt(0) }
    $h['points'] = $pts.ToArray()
    Save-VxScoreHistory $h
    return @{ point = $point; history = $pts.ToArray(); added = $true }
}

# After a job: never throws, never blocks a job result.
function Add-VxScoreAuto([string]$Reason) {
    try { $null = Add-VxScorePoint $Reason } catch { try { Write-VxFileLog 'warn' ('PC-Score: ' + $_.Exception.Message) } catch { $null = $_ } }
}

function Get-VxScoreAutoJobTypes {
    return @('scan', 'apply', 'revert', 'restore', 'detweak', 'run-action', 'startup-set', 'tuner-apply', 'tuner-revert', 'doctor-scan', 'profile-apply', 'plan-apply', 'plan-undo')
}

function Get-VxScoreDto {
    $h = Get-VxScoreHistory
    $pts = @($h.points)
    $last = $null
    if ($pts.Count -gt 0) { $last = $pts[$pts.Count - 1] }
    $g = Get-VxScoreGoal
    return [ordered]@{ history = $pts; last = $last; defs = @(Get-VxScoreDefs); goal = [ordered]@{ id = [string]$g.id; key = [string]$g.key; name = (Get-VxPresetName ([string]$g.key)) } }
}

function Invoke-VxScoreCheckJob($Params) {
    Set-VxProgress 0.2 'Lese deine Signale …'
    $r = Add-VxScorePoint 'manual' -Force
    Set-VxProgress 1 'Fertig'
    if ($null -ne $r.point.score) { Write-VxLog 'ok' ('PC-Score: {0} von 100 ({1} von 5 Bereichen gemessen).' -f $r.point.score, $r.point.measured) }
    return [ordered]@{ point = $r.point; history = @($r.history) }
}

function Invoke-VxScoreApi($Context, [string]$Method, [string]$Path) {
    if ($Path -eq '/api/score') {
        if ($Method -ne 'GET') { Send-VxError $Context 405 'Methode nicht erlaubt.'; return $true }
        Send-VxJson $Context 200 (Get-VxScoreDto)
        return $true
    }
    return $false
}
