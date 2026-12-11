# VELOX - core/Maintenance.ps1
# Geplante Wartung (VELOX 2.2): safe, opt-in maintenance that runs on a schedule - without VELOX being open.
#   * four items (data below): Reinigung (schnell), PC-Doktor-Untersuchung, PC-Score prüfen, VELOX-Update prüfen
#   * every item has its own schedule (wöchentlich / monatlich / bei jeder Anmeldung) and is OFF until the user
#     turns it on; turning it on creates ONE Windows scheduled task "\VELOX\Wartung-<item>" that runs as the
#     desktop user with the LIMITED token (RunLevel LeastPrivilege): VELOX.exe --maintenance <item>
#     (without VELOX.exe next to Velox.ps1: powershell.exe ... Velox.ps1 -Maintenance <item>, no notification)
#   * a scheduled run never elevates: what needs administrator rights is skipped and reported as
#     "nur beim Öffnen von VELOX" (a run started inside VELOX, "Jetzt ausführen", may do the Windows folders too)
#   * never risky: only read-only checks and the quick tier's clean-only targets (no tools, no scripts, no services)
#   * every schedule change is journaled (op 'maintask', restorable) and the task can be removed from the UI
#   * results: maintenance-<mode>.json (schedules), maintenance-log-<mode>.json (the last runs) -> Verlauf + notification
#
#   Get-VxMaintItems / Get-VxMaintConfig / Set-VxMaintSchedule / Remove-VxMaintTasks
#   New-VxMaintTaskXml                  Task Scheduler XML of one schedule (tests read it)
#   Invoke-VxMaintRun / Invoke-VxMaintJob / Invoke-VxMaintHeadless
#   Get-VxMaintDto / Get-VxMaintEvents  Invoke-VxMaintApi (GET /api/maintenance, /api/maintenance/last, POST .../schedule, .../notify, .../remove-all)
# Only function definitions.

function Get-VxMaintItems {
    return @(
        [ordered]@{ id = 'clean'; name = 'Reinigung (schnell)'; icon = 'broom'; admin = $true
            desc = 'Räumt Zwischenspeicher und temporäre Dateien auf – Browser, Discord, Launcher, Absturzberichte. Nur Dateien, die Programme von selbst neu anlegen.'
            adminNote = 'Die Windows-Ordner (Windows\Temp, Absturzdumps, Fehlerberichte) räumt VELOX nur auf, wenn du es selbst öffnest und „Jetzt ausführen“ klickst.'
            defaults = [ordered]@{ freq = 'weekly'; day = 7; dom = 1; time = '19:00' } }
        [ordered]@{ id = 'doctor'; name = 'PC-Doktor-Untersuchung'; icon = 'hz'; admin = $false
            desc = 'Untersucht deinen PC wie der PC-Doktor und merkt sich den Befund. Standardmäßig wird nur gelesen, nichts verändert – „Sicheres automatisch beheben“ schaltest du auf der Seite PC-Doktor ein.'
            adminNote = 'Ohne Administratorrechte kann der PC-Doktor ein paar Bereiche nicht lesen – die zeigt er dann als „nicht gemessen“ statt zu raten.'
            defaults = [ordered]@{ freq = 'monthly'; day = 7; dom = 1; time = '19:15'; autofix = $false } }
        [ordered]@{ id = 'score'; name = 'PC-Score prüfen'; icon = 'gauge'; admin = $false
            desc = 'Berechnet deinen PC-Score neu und legt einen Punkt in deinem Verlauf an – so siehst du, ob dein PC mit der Zeit besser oder schlechter wird.'
            adminNote = ''
            defaults = [ordered]@{ freq = 'weekly'; day = 7; dom = 1; time = '19:30' } }
        [ordered]@{ id = 'update'; name = 'VELOX-Update prüfen'; icon = 'download'; admin = $false
            desc = 'Fragt bei GitHub nach der neuesten VELOX-Version und sagt dir Bescheid. Installiert wird nie etwas von selbst.'
            adminNote = ''
            defaults = [ordered]@{ freq = 'startup'; day = 7; dom = 1; time = '19:00' } }
    )
}

function Get-VxMaintItemIds { return @('clean', 'doctor', 'score', 'update') }
function Get-VxMaintFreqs { return @('weekly', 'monthly', 'startup') }

# Quick-tier targets that are skipped everywhere: they stop services or belong to Windows Update / drivers.
function Get-VxMaintCleanSkipIds { return @('cleanup.wu-download-cache', 'cleanup.driver-installer-leftovers') }

function Get-VxMaintTaskPath([string]$Item) { return ('\VELOX\Wartung-' + $Item) }

function Get-VxMaintFile([string]$Kind) {
    return (Get-VxDataPath ('maintenance' + $(if ($Kind -eq 'log') { '-log' } else { '' }) + '-' + (Get-VxModeTag) + '.json'))
}

# ------------------------------------------------------------------ schedules

function ConvertTo-VxMaintSchedule($In, $Defaults) {
    $freq = [string](Get-VxProp $In 'freq' ([string]$Defaults.freq))
    if ((Get-VxMaintFreqs) -cnotcontains $freq) { $freq = [string]$Defaults.freq }
    $day = 0; $dom = 0
    if (-not [int]::TryParse([string](Get-VxProp $In 'day' $Defaults.day), [ref]$day) -or $day -lt 1 -or $day -gt 7) { $day = [int]$Defaults.day }
    if (-not [int]::TryParse([string](Get-VxProp $In 'dom' $Defaults.dom), [ref]$dom) -or $dom -lt 1 -or $dom -gt 28) { $dom = [int]$Defaults.dom }
    $time = [string](Get-VxProp $In 'time' ([string]$Defaults.time))
    if ($time -notmatch '^([01]\d|2[0-3]):[0-5]\d$') { $time = [string]$Defaults.time }
    $out = [ordered]@{ enabled = ((Get-VxProp $In 'enabled' $false) -eq $true); freq = $freq; day = $day; dom = $dom; time = $time }
    # VELOX 4.2: only the PC-Doktor item has it - "Doktor behebt Sicheres automatisch" (OFF until the user turns it on)
    if ($Defaults -is [System.Collections.IDictionary] -and $Defaults.Contains('autofix')) { $out['autofix'] = ((Get-VxProp $In 'autofix' $false) -eq $true) }
    return $out
}

function Get-VxMaintConfig {
    $items = [ordered]@{}
    $doc = $null
    $f = Get-VxMaintFile 'config'
    if ([IO.File]::Exists($f)) { try { $doc = Read-VxJsonFile $f } catch { $doc = $null; Write-VxFileLog 'warn' ('Wartung: Plan unlesbar: ' + $_.Exception.Message) } }
    $saved = Get-VxProp $doc 'items'
    foreach ($it in @(Get-VxMaintItems)) {
        $items[[string]$it.id] = ConvertTo-VxMaintSchedule (Get-VxProp $saved ([string]$it.id)) $it.defaults
    }
    $notify = $true
    if ($null -ne $doc -and (Get-VxProp $doc 'notify') -is [bool]) { $notify = [bool](Get-VxProp $doc 'notify') }
    return [ordered]@{ notify = $notify; items = $items }
}

function Save-VxMaintConfig($Cfg) {
    Write-VxJsonFile -Path (Get-VxMaintFile 'config') -InputObject ([ordered]@{ version = 1; notify = [bool]$Cfg.notify; items = $Cfg.items })
}

function Get-VxMaintWeekdayName([int]$Day) {
    return @('Montag', 'Dienstag', 'Mittwoch', 'Donnerstag', 'Freitag', 'Samstag', 'Sonntag')[[math]::Max(1, [math]::Min(7, $Day)) - 1]
}

function Get-VxMaintWhenText($S) {
    switch ([string]$S.freq) {
        'weekly' { return ('jeden {0} um {1} Uhr' -f (Get-VxMaintWeekdayName ([int]$S.day)), $S.time) }
        'monthly' { return ('am {0}. jedes Monats um {1} Uhr' -f [int]$S.dom, $S.time) }
        default { return 'bei jeder Anmeldung (ca. 3 Minuten danach)' }
    }
}

# The next time a schedule fires, from now ($null for "bei jeder Anmeldung" and for a schedule that is off).
function Get-VxMaintNextRun($S, [datetime]$Now = (Get-Date)) {
    if (-not [bool]$S.enabled -or [string]$S.freq -eq 'startup') { return $null }
    $p = ([string]$S.time).Split(':')
    $h = [int]$p[0]; $m = [int]$p[1]
    if ([string]$S.freq -eq 'weekly') {
        for ($i = 0; $i -le 7; $i++) {
            $d = $Now.Date.AddDays($i)
            $iso = [int]$d.DayOfWeek; if ($iso -eq 0) { $iso = 7 }
            $at = $d.AddHours($h).AddMinutes($m)
            if ($iso -eq [int]$S.day -and $at -gt $Now) { return $at }
        }
        return $null
    }
    for ($k = 0; $k -le 2; $k++) {
        $first = (New-Object DateTime($Now.Year, $Now.Month, 1)).AddMonths($k)
        $at = $first.AddDays([int]$S.dom - 1).AddHours($h).AddMinutes($m)
        if ($at -gt $Now) { return $at }
    }
    return $null
}

# ------------------------------------------------------------------ the Windows scheduled task

function Test-VxMaintCanSchedule {
    $ctx = $global:VxCtx
    if ($null -ne $ctx.DesktopUser) {
        return @{ ok = $false; reason = ('VELOX läuft unter einem anderen Konto („{0}“) als du angemeldet bist. Geplante Wartung läuft in deinem eigenen Konto – starte VELOX aus deinem eigenen Konto, dann geht es.' -f [string]$ctx.DesktopUser.name) }
    }
    return @{ ok = $true; reason = '' }
}

# VELOX.exe next to Velox.ps1 (installed copy) or $null (portable ZIP / Start.bat).
function Get-VxMaintHostExe {
    $ctx = $global:VxCtx
    if ($ctx.ContainsKey('MaintHostExe')) { return [string]$ctx.MaintHostExe }   # tests
    $p = [IO.Path]::Combine([string]$ctx.AppRoot, 'VELOX.exe')
    if ($ctx.Windows -and [IO.File]::Exists($p)) { return $p }
    return $null
}

function Get-VxMaintTaskUserSid {
    $ctx = $global:VxCtx
    if ($null -ne $ctx.DesktopUser -and $ctx.DesktopUser.sid) { return [string]$ctx.DesktopUser.sid }
    try { return [string][Security.Principal.WindowsIdentity]::GetCurrent().User.Value } catch { return 'S-1-5-21-0-0-0-1000' }
}

function ConvertTo-VxXmlText([string]$Text) { return [Security.SecurityElement]::Escape($Text) }

# Task Scheduler XML (schema 1.2). LogonType InteractiveToken + RunLevel LeastPrivilege = the desktop user's normal,
# non-elevated token; never "highest available".
function New-VxMaintTaskXml([string]$Item, $S, [string]$Sid, [string]$HostExe, [string]$ScriptPath) {
    $cmd = ''; $args2 = ''
    if ($HostExe) { $cmd = $HostExe; $args2 = '--maintenance ' + $Item }
    else {
        $cmd = [IO.Path]::Combine([IO.Path]::Combine([IO.Path]::Combine([string]$env:SystemRoot, 'System32'), 'WindowsPowerShell\v1.0'), 'powershell.exe')
        if (-not $env:SystemRoot) { $cmd = 'powershell.exe' }
        $args2 = '-NoProfile -NonInteractive -WindowStyle Hidden -ExecutionPolicy Bypass -File "' + $ScriptPath + '" -Maintenance ' + $Item
    }
    $start = (Get-Date).Date.ToString('yyyy-MM-dd', [Globalization.CultureInfo]::InvariantCulture) + 'T' + [string]$S.time + ':00'
    $trig = ''
    switch ([string]$S.freq) {
        'weekly' {
            $dn = (@('Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday')[[int]$S.day - 1])
            $trig = ('<CalendarTrigger><StartBoundary>{0}</StartBoundary><Enabled>true</Enabled><ScheduleByWeek><DaysOfWeek><{1} /></DaysOfWeek><WeeksInterval>1</WeeksInterval></ScheduleByWeek></CalendarTrigger>' -f $start, $dn)
        }
        'monthly' {
            $months = (@('January', 'February', 'March', 'April', 'May', 'June', 'July', 'August', 'September', 'October', 'November', 'December') | ForEach-Object { '<' + $_ + ' />' }) -join ''
            $trig = ('<CalendarTrigger><StartBoundary>{0}</StartBoundary><Enabled>true</Enabled><ScheduleByMonth><DaysOfMonth><Day>{1}</Day></DaysOfMonth><Months>{2}</Months></ScheduleByMonth></CalendarTrigger>' -f $start, [int]$S.dom, $months)
        }
        default {
            $trig = ('<LogonTrigger><Enabled>true</Enabled><UserId>{0}</UserId><Delay>PT3M</Delay></LogonTrigger>' -f (ConvertTo-VxXmlText $Sid))
        }
    }
    $net = 'false'
    if ($Item -eq 'update') { $net = 'true' }
    $desc = ConvertTo-VxXmlText ('VELOX-Wartung: ' + (@(Get-VxMaintItems | Where-Object { $_.id -eq $Item })[0]).name + '. Läuft in deinem Konto ohne Administratorrechte. Entfernen: VELOX öffnen, Seite „Wartung“.')
    $sb = New-Object System.Text.StringBuilder
    [void]$sb.Append('<?xml version="1.0" encoding="UTF-16"?>')
    [void]$sb.Append('<Task version="1.2" xmlns="http://schemas.microsoft.com/windows/2004/02/mit/task">')
    [void]$sb.Append('<RegistrationInfo><Author>VELOX</Author><Description>' + $desc + '</Description></RegistrationInfo>')
    [void]$sb.Append('<Triggers>' + $trig + '</Triggers>')
    [void]$sb.Append('<Principals><Principal id="Author"><UserId>' + (ConvertTo-VxXmlText $Sid) + '</UserId><LogonType>InteractiveToken</LogonType><RunLevel>LeastPrivilege</RunLevel></Principal></Principals>')
    [void]$sb.Append('<Settings><MultipleInstancesPolicy>IgnoreNew</MultipleInstancesPolicy><DisallowStartIfOnBatteries>true</DisallowStartIfOnBatteries><StopIfGoingOnBatteries>true</StopIfGoingOnBatteries>')
    [void]$sb.Append('<AllowHardTerminate>true</AllowHardTerminate><StartWhenAvailable>true</StartWhenAvailable><RunOnlyIfNetworkAvailable>' + $net + '</RunOnlyIfNetworkAvailable>')
    [void]$sb.Append('<AllowStartOnDemand>true</AllowStartOnDemand><Enabled>true</Enabled><Hidden>false</Hidden><WakeToRun>false</WakeToRun><ExecutionTimeLimit>PT30M</ExecutionTimeLimit><Priority>7</Priority></Settings>')
    [void]$sb.Append('<Actions Context="Author"><Exec><Command>' + (ConvertTo-VxXmlText $cmd) + '</Command><Arguments>' + (ConvertTo-VxXmlText $args2) + '</Arguments></Exec></Actions>')
    [void]$sb.Append('</Task>')
    return $sb.ToString()
}

# 'active' | 'none' | 'unknown'
function Get-VxMaintTaskState([string]$Item) {
    $ctx = $global:VxCtx
    if ($ctx.Simulate -and -not $ctx.Windows) {
        if (($ctx.Sim.maint -is [hashtable]) -and $ctx.Sim.maint.ContainsKey($Item)) { return 'active' }
        return 'none'
    }
    if ($ctx.Simulate) {
        if (($ctx.Sim.maint -is [hashtable]) -and $ctx.Sim.maint.ContainsKey($Item)) { return 'active' }
        return 'none'
    }
    try {
        $st = Get-VxRealTaskState (Get-VxMaintTaskPath $Item)
        if ($null -eq $st) { return 'none' }
        if ($st) { return 'active' }
        return 'disabled'
    } catch { return 'unknown' }
}

function Register-VxMaintTask([string]$Item, $S) {
    $ctx = $global:VxCtx
    $can = Test-VxMaintCanSchedule
    if (-not $can.ok) { throw $can.reason }
    $hostExe = Get-VxMaintHostExe
    $script = [IO.Path]::Combine([string]$ctx.AppRoot, 'Velox.ps1')
    $xml = New-VxMaintTaskXml $Item $S (Get-VxMaintTaskUserSid) $hostExe $script
    if ($ctx.Simulate) {
        if (-not ($ctx.Sim.maint -is [hashtable])) { $ctx.Sim.maint = @{} }
        $ctx.Sim.maint[$Item] = @{ created = (Get-VxNowIso); via = $(if ($hostExe) { 'host' } else { 'powershell' }); xml = $xml }
        Save-VxSim
        return
    }
    $tmp = [IO.Path]::Combine([IO.Path]::GetTempPath(), ('velox-maint-' + [guid]::NewGuid().ToString('N') + '.xml'))
    try {
        [IO.File]::WriteAllText($tmp, $xml, [Text.Encoding]::Unicode)
        $r = Invoke-VxNative -FilePath (Get-VxSystemTool 'schtasks.exe') -Arguments @('/Create', '/TN', (Get-VxMaintTaskPath $Item), '/XML', $tmp, '/F') -TimeoutSec 30
        if ($r.ExitCode -ne 0) {
            $why = ([string]$r.Error + ' ' + [string]$r.Output).Trim()
            Write-VxFileLog 'warn' ('Wartung: schtasks /Create fehlgeschlagen (' + $r.ExitCode + '): ' + $why)
            throw ('Windows hat die geplante Aufgabe nicht angelegt. ' + $(if ($why) { $why } else { 'Code ' + $r.ExitCode }))
        }
    } finally { try { if ([IO.File]::Exists($tmp)) { [IO.File]::Delete($tmp) } } catch { $null = $_ } }
}

function Unregister-VxMaintTask([string]$Item) {
    $ctx = $global:VxCtx
    if ($ctx.Simulate) {
        if (($ctx.Sim.maint -is [hashtable]) -and $ctx.Sim.maint.ContainsKey($Item)) { $ctx.Sim.maint.Remove($Item); Save-VxSim }
        return
    }
    $st = Get-VxMaintTaskState $Item
    if ($st -eq 'none') { return }
    $r = Invoke-VxNative -FilePath (Get-VxSystemTool 'schtasks.exe') -Arguments @('/Delete', '/TN', (Get-VxMaintTaskPath $Item), '/F') -TimeoutSec 30
    if ($r.ExitCode -ne 0 -and (Get-VxMaintTaskState $Item) -ne 'none') {
        Write-VxFileLog 'warn' ('Wartung: schtasks /Delete fehlgeschlagen (' + $r.ExitCode + '): ' + [string]$r.Error + ' ' + [string]$r.Output)
        throw 'Windows hat die geplante Aufgabe nicht entfernt. Du kannst sie in der Windows-Aufgabenplanung unter „VELOX“ löschen.'
    }
}

# Sets one schedule: validates, creates / removes the Windows task FIRST (a refusal leaves everything as it was), then
# saves the plan and journals it (op 'maintask' = the previous plan, restorable).
function Set-VxMaintSchedule([string]$Item, $In, $J = $null) {
    if ((Get-VxMaintItemIds) -cnotcontains $Item) { throw 'Diese Wartungsaufgabe gibt es nicht.' }
    $it = @(Get-VxMaintItems | Where-Object { [string]$_.id -eq $Item })[0]
    $cfg = Get-VxMaintConfig
    $before = $cfg.items[$Item]
    $after = ConvertTo-VxMaintSchedule $In $it.defaults
    if ($after.enabled) { Register-VxMaintTask $Item $after } else { Unregister-VxMaintTask $Item }
    $cfg.items[$Item] = $after
    Save-VxMaintConfig $cfg
    if ($null -ne $J) {
        Add-VxJournalEntry $J ([ordered]@{ op = 'maintask'; item = $Item; label = [string]$it.name; before = $before; after = $after; restorable = $true })
    }
    Write-VxLog 'ok' ('Wartung „{0}“: {1}' -f $it.name, $(if ($after.enabled) { Get-VxMaintWhenText $after } else { 'aus' }))
    return $after
}

function Set-VxMaintNotify([bool]$On) {
    $cfg = Get-VxMaintConfig
    $cfg.notify = $On
    Save-VxMaintConfig $cfg
}

# Takes every VELOX maintenance task out of Windows (the page's "Alles entfernen"), journaled.
function Remove-VxMaintTasks {
    $cfg = Get-VxMaintConfig
    $J = New-VxJournal 'maintenance' 'Wartung: alle geplanten Aufgaben entfernt'
    $n = 0
    try {
        foreach ($it in @(Get-VxMaintItems)) {
            $id = [string]$it.id
            $s = $cfg.items[$id]
            if (-not [bool]$s.enabled -and (Get-VxMaintTaskState $id) -eq 'none') { continue }
            $off = [ordered]@{ enabled = $false; freq = $s.freq; day = $s.day; dom = $s.dom; time = $s.time }
            $null = Set-VxMaintSchedule $id $off $J
            $n++
        }
    } finally { $null = Complete-VxJournal $J }
    return $n
}

# Journal replay: the plan as it was before.
function Restore-VxMaintEntry($J, $E) {
    $item = [string](Get-VxProp $E 'item')
    $b = Get-VxProp $E 'before'
    if ((Get-VxMaintItemIds) -cnotcontains $item) { throw 'Diese Wartungsaufgabe gibt es nicht.' }
    if ($null -eq $b) { $b = [ordered]@{ enabled = $false } }
    $null = Set-VxMaintSchedule $item $b $J
}

# ------------------------------------------------------------------ run log

function Get-VxMaintLog {
    $f = Get-VxMaintFile 'log'
    $runs = New-Object System.Collections.ArrayList
    if ([IO.File]::Exists($f)) {
        try { foreach ($r in @(Get-VxProp (Read-VxJsonFile $f) 'runs' @())) { if ($null -ne $r) { [void]$runs.Add($r) } } } catch { Write-VxFileLog 'warn' ('Wartung: Protokoll unlesbar: ' + $_.Exception.Message) }
    }
    return $runs.ToArray()
}

function Add-VxMaintLog($Run) {
    $runs = New-Object System.Collections.ArrayList
    foreach ($r in @(Get-VxMaintLog)) { [void]$runs.Add($r) }
    [void]$runs.Add($Run)
    while ($runs.Count -gt 40) { $runs.RemoveAt(0) }
    Write-VxJsonFile -Path (Get-VxMaintFile 'log') -InputObject ([ordered]@{ version = 1; runs = $runs.ToArray() })
}

# ------------------------------------------------------------------ what a run does

function Get-VxMaintUserPathRoots { return @('%TEMP%', '%LOCALAPPDATA%', '%APPDATA%', '%STEAM%') }

function Test-VxMaintCleanUserOnly($Tweak) {
    foreach ($a in @($Tweak.actions)) {
        foreach ($p in @(@(Get-VxProp $a 'paths' @()) | ForEach-Object { [string]$_ })) {
            $ok = $false
            foreach ($r in @(Get-VxMaintUserPathRoots)) { if ($p.StartsWith($r + '\', [StringComparison]::OrdinalIgnoreCase)) { $ok = $true; break } }
            if (-not $ok) { return $false }
        }
    }
    return $true
}

# @{ run = tweaks this run may clean; needAdmin = quick targets left for "Öffnen von VELOX" }
function Get-VxMaintCleanPlan([bool]$Elevated) {
    $run = New-Object System.Collections.ArrayList
    $need = New-Object System.Collections.ArrayList
    $skip = @(Get-VxMaintCleanSkipIds)
    foreach ($t in @(Get-VxCleanTweaks)) {
        if ((Get-VxCleanTier $t) -ne 'quick') { continue }
        if ($skip -contains [string]$t.id) { continue }
        $cleanOnly = $true
        foreach ($a in @($t.actions)) { if ([string](Get-VxProp $a 'type') -ne 'clean') { $cleanOnly = $false } }
        if (-not $cleanOnly) { continue }
        if ($Elevated -or (Test-VxMaintCleanUserOnly $t)) { [void]$run.Add($t) } else { [void]$need.Add($t) }
    }
    return @{ run = $run.ToArray(); needAdmin = $need.ToArray() }
}

function New-VxMaintResult([string]$Id, [string]$Status, [string]$Summary, $Detail = @()) {
    $it = @(Get-VxMaintItems | Where-Object { [string]$_.id -eq $Id })[0]
    return [ordered]@{ id = $Id; name = [string]$it.name; icon = [string]$it.icon; status = $Status; summary = $Summary; detail = @($Detail) }
}

function Invoke-VxMaintItemClean([bool]$Elevated) {
    $plan = Get-VxMaintCleanPlan $Elevated
    $detail = New-Object System.Collections.ArrayList
    $J = New-VxJournal 'clean' 'Wartung: Reinigung (schnell)'
    $seen = New-Object 'System.Collections.Generic.HashSet[string]'
    $freed = [long]0; $n = 0; $running = New-Object System.Collections.ArrayList; $failed = 0; $partial = 0
    try {
        Initialize-VxCleanLocked
        foreach ($t in @($plan.run)) {
            Test-VxCancel
            $n++
            Set-VxProgress ($n / [math]::Max(1, @($plan.run).Count) * 0.9) ('Räume auf: ' + $t.name)
            $r = Invoke-VxRunAction $t $J @{ optIn = $false; seen = $seen; slot = @{ base = 0.0; span = 0.0; step = [string]$t.name } }
            $freed += [long]$r.freedBytes
            if (@($r.running).Count -gt 0) { foreach ($a in @($r.running)) { if (-not $running.Contains([string]$a)) { [void]$running.Add([string]$a) } } }
            elseif (-not $r.ok) { $failed++; Write-VxFileLog 'warn' ('Wartung Reinigung ' + $t.id + ': ' + $r.message) }
            elseif ([string]$r.status -eq 'partial') { $partial++ }
        }
    } finally { $null = Complete-VxJournal $J; $global:VxCleanLocked = $null }
    $sim = [bool]$global:VxCtx.Simulate -and [string](Get-VxCleanFixture) -eq ''
    $sum = ''
    if ($freed -gt 0) { $sum = $(if ($sim) { 'Testmodus: wären ' } else { '' }) + (Format-VxBytes $freed) + $(if ($sim) { ' frei geworden' } else { ' aufgeräumt' }) }
    else { $sum = 'Es gab nichts aufzuräumen.' }
    $status = 'ok'
    if ($running.Count -gt 0) { [void]$detail.Add(('{0} lief gerade und wurde nicht angefasst.' -f ($running -join ', '))); $status = 'warn' }
    if ($partial -gt 0) { [void]$detail.Add('Ein paar Dateien waren gerade in Benutzung und bleiben liegen.') }
    if ($failed -gt 0) { [void]$detail.Add(('{0} Bereich(e) ließen sich nicht aufräumen – Details im Protokoll.' -f $failed)); $status = 'warn' }
    if (@($plan.needAdmin).Count -gt 0) {
        [void]$detail.Add(('{0} Bereiche (Windows-Ordner) gibt es nur beim Öffnen von VELOX – dafür braucht es Administratorrechte.' -f @($plan.needAdmin).Count))
        $status = $(if ($freed -gt 0 -or $status -eq 'warn') { 'warn' } else { 'admin' })
        if ($freed -eq 0 -and @($plan.run).Count -gt 0) { $sum = 'Nichts zu tun – die Windows-Ordner nur beim Öffnen von VELOX.' }
    }
    return (New-VxMaintResult 'clean' $status $sum $detail.ToArray())
}

function Invoke-VxMaintItemDoctor([bool]$Elevated = $false) {
    # VELOX 4.2: "Doktor behebt Sicheres automatisch" (switch autofix of this item): only the safe, small repairs of
    # core/Doctor.ps1 (fixes.json auto) - never files that are deleted, never a restart, never a driver
    $cfg = Get-VxMaintConfig
    if ([bool](Get-VxProp $cfg.items['doctor'] 'autofix' $false)) { return (Invoke-VxMaintItemDoctorFix $Elevated) }
    Set-VxProgress 0.3 'Der PC-Doktor untersucht deinen PC ...'
    $rep = Invoke-VxDoctorScanJob @{}
    $c = $rep.counts
    $sum = ('{0} kritisch · {1} zum Prüfen · {2} gut' -f [int]$c.bad, [int]$c.warn, [int]$c.good)
    $status = 'ok'
    if ([int]$c.bad -gt 0) { $status = 'warn' }
    $detail = @()
    $top = @(Get-VxProp $rep 'top' @() | Select-Object -First 2)
    foreach ($t in $top) { $nm = [string](Get-VxProp $t 'title' (Get-VxProp $t 'name' '')); if ($nm) { $detail += $nm } }
    return (New-VxMaintResult 'doctor' $status $sum $detail)
}

function Invoke-VxMaintItemDoctorFix([bool]$Elevated) {
    Set-VxProgress 0.2 'Der PC-Doktor untersucht deinen PC ...'
    $r = Invoke-VxDoctorAutoFix $Elevated 'quick'
    $c = $r.after.counts
    $detail = New-Object System.Collections.ArrayList
    $status = 'ok'
    $sum = ('{0} kritisch · {1} zum Prüfen · {2} gut' -f [int]$c.bad, [int]$c.warn, [int]$c.good)
    if ($r.ran -and $null -ne $r.verify) {
        $v = $r.verify
        $sum = [string]$v.headline
        foreach ($x in @($v.fixed | Select-Object -First 4)) { [void]$detail.Add(('Behoben: ' + [string]$x.title)) }
        foreach ($x in @($v.open | Select-Object -First 3)) { [void]$detail.Add(('Braucht dich: ' + [string]$x.title + ' – ' + [string]$x.next.text)) }
        $failed = @($r.run.results | Where-Object { -not $_.ok }).Count + @($r.run.extras.results | Where-Object { -not $_.ok }).Count
        if ($failed -gt 0 -or [int]$v.counts.open -gt 0) { $status = 'warn' }
    } elseif (-not $r.ran) {
        $sum = 'Nichts Sicheres zu beheben. ' + $sum
        if (@($r.waiting).Count -gt 0) {
            [void]$detail.Add(('Wartet auf dich (braucht Administratorrechte): ' + (@($r.waiting) -join ', ') + ' – öffne VELOX und klicke im PC-Doktor auf „Alles beheben“.'))
            $status = 'admin'
        }
    }
    if ([int]$c.bad -gt 0 -and $status -eq 'ok') { $status = 'warn' }
    if (@($r.waiting).Count -gt 0 -and $r.ran) { [void]$detail.Add(('Wartet auf dich (braucht Administratorrechte): ' + (@($r.waiting) -join ', '))) }
    return (New-VxMaintResult 'doctor' $status $sum $detail.ToArray())
}

function Invoke-VxMaintItemScore {
    Set-VxProgress 0.5 'Berechne den PC-Score ...'
    $r = Add-VxScorePoint 'maintenance' -Force
    $p = $r.point
    if ($null -eq $p.score) { return (New-VxMaintResult 'score' 'warn' 'Noch zu wenig gemessen für einen Score.' @('Starte den PC-Doktor, dann kann VELOX den Score berechnen.')) }
    $sum = ('PC-Score: {0} von 100' -f [int]$p.score)
    if ($null -ne $p.delta -and [int]$p.delta -ne 0) { $sum += (' ({0}{1})' -f $(if ([int]$p.delta -gt 0) { '+' } else { '−' }), [math]::Abs([int]$p.delta)) }
    return (New-VxMaintResult 'score' 'ok' $sum @())
}

function Invoke-VxMaintItemUpdate {
    Set-VxProgress 0.5 'Frage nach der neuesten Version ...'
    $u = Invoke-VxDoctorUpdateCheck @{}
    if ($u.error) { return (New-VxMaintResult 'update' 'warn' ([string]$u.error) @()) }
    if ($u.newer) { return (New-VxMaintResult 'update' 'warn' ('Neue Version {0} ist da (du hast {1}).' -f $u.latest, $u.local) @('Öffne VELOX, Seite „PC-Doktor“, dort steht der Download.')) }
    return (New-VxMaintResult 'update' 'ok' ('VELOX ist aktuell ({0}).' -f $u.local) @())
}

# Runs the given items one after the other and writes one log entry. Source: manual | tray | scheduled.
# A scheduled run never counts as elevated, whatever token it has: it only does what a normal user may.
function Invoke-VxMaintRun([string[]]$Items, [string]$Source = 'manual') {
    $ctx = $global:VxCtx
    $elevated = ($Source -ne 'scheduled') -and ([bool]$ctx.Admin -or [bool]$ctx.Simulate)
    $ids = @($Items | Where-Object { (Get-VxMaintItemIds) -ccontains [string]$_ } | Select-Object -Unique)
    if ($ids.Count -eq 0) { throw 'Keine Wartungsaufgabe ausgewählt.' }
    $results = New-Object System.Collections.ArrayList
    $i = 0
    foreach ($id in $ids) {
        $i++
        Test-VxCancel
        $res = $null
        try {
            switch ($id) {
                'clean' { $res = Invoke-VxMaintItemClean $elevated }
                'doctor' { $res = Invoke-VxMaintItemDoctor $elevated }
                'score' { $res = Invoke-VxMaintItemScore }
                'update' { $res = Invoke-VxMaintItemUpdate }
            }
        } catch {
            if ([string]$_.Exception.Message -eq 'VX_CANCELLED') { throw }
            Write-VxFileLog 'warn' ('Wartung ' + $id + ' fehlgeschlagen: ' + $_.Exception.Message)
            $res = New-VxMaintResult $id 'failed' ('Hat nicht geklappt: ' + (Remove-VxStackText ([string]$_.Exception.Message))) @()
        }
        [void]$results.Add($res)
    }
    $bad = @($results | Where-Object { $_.status -eq 'failed' }).Count
    $warn = @($results | Where-Object { $_.status -eq 'warn' -or $_.status -eq 'admin' }).Count
    $lines = @($results | ForEach-Object { $_.name + ': ' + $_.summary })
    $title = 'VELOX-Wartung erledigt'
    if ($bad -gt 0) { $title = 'VELOX-Wartung: etwas hat nicht geklappt' } elseif ($warn -gt 0) { $title = 'VELOX-Wartung: bitte mal ansehen' }
    if ($Source -eq 'scheduled') { $title = $title }
    $cfg = Get-VxMaintConfig
    $run = [ordered]@{
        id = ((Get-Date).ToString('yyyyMMddHHmmss') + '-' + $ids[0]); at = (Get-VxNowIso); source = $Source; elevated = $elevated; simulate = [bool]$ctx.Simulate
        ok = ($bad -eq 0); title = $title; text = ($lines -join "`n"); items = $results.ToArray(); notify = ([bool]$cfg.notify -and $Source -ne 'manual')
    }
    Add-VxMaintLog $run
    Write-VxLog 'ok' ('Wartung ({0}): {1}' -f $Source, ($lines -join ' | '))
    return $run
}

# Job body of 'maintenance-run' (Jetzt ausführen / Taskleisten-Symbol).
function Invoke-VxMaintJob($Params) {
    $items = @(@(Get-VxProp $Params 'items' @()) | ForEach-Object { [string]$_ })
    $src = [string](Get-VxProp $Params 'source' 'manual')
    if (@('manual', 'tray') -cnotcontains $src) { $src = 'manual' }
    $run = Invoke-VxMaintRun $items $src
    Set-VxProgress 1 'Fertig'
    return $run
}

# Velox.ps1 -Maintenance <item[,item]>: one scheduled run without a server, as the user who started it.
function Invoke-VxMaintHeadless([string]$ItemList) {
    $items = @($ItemList.Split(',') | ForEach-Object { $_.Trim() } | Where-Object { $_ })
    $run = Invoke-VxMaintRun $items 'scheduled'
    return $run
}

# ------------------------------------------------------------------ DTO, timeline, API

function ConvertTo-VxMaintRunDto($R) {
    return [ordered]@{
        id = [string]$R.id; at = [string]$R.at; source = [string]$R.source; elevated = [bool](Get-VxProp $R 'elevated' $false); simulate = [bool](Get-VxProp $R 'simulate' $false)
        ok = [bool](Get-VxProp $R 'ok' $true); title = [string]$R.title; text = [string]$R.text; notify = [bool](Get-VxProp $R 'notify' $false)
        items = @(@(Get-VxProp $R 'items' @()) | ForEach-Object { [ordered]@{ id = [string]$_.id; name = [string]$_.name; icon = [string](Get-VxProp $_ 'icon' ''); status = [string]$_.status; summary = [string]$_.summary; detail = @(@(Get-VxProp $_ 'detail' @()) | ForEach-Object { [string]$_ }) } })
    }
}

function Get-VxMaintDto {
    $ctx = $global:VxCtx
    $cfg = Get-VxMaintConfig
    $can = Test-VxMaintCanSchedule
    $runs = @(Get-VxMaintLog)
    $hostExe = Get-VxMaintHostExe
    $items = New-Object System.Collections.ArrayList
    foreach ($it in @(Get-VxMaintItems)) {
        $id = [string]$it.id
        $s = $cfg.items[$id]
        $state = Get-VxMaintTaskState $id
        $next = Get-VxMaintNextRun $s
        $last = $null
        for ($i = $runs.Count - 1; $i -ge 0; $i--) {
            foreach ($x in @(Get-VxProp $runs[$i] 'items' @())) {
                if ([string]$x.id -eq $id) { $last = [ordered]@{ at = [string]$runs[$i].at; source = [string]$runs[$i].source; status = [string]$x.status; summary = [string]$x.summary; detail = @(@(Get-VxProp $x 'detail' @()) | ForEach-Object { [string]$_ }) }; break }
            }
            if ($null -ne $last) { break }
        }
        [void]$items.Add([ordered]@{
                id = $id; name = [string]$it.name; icon = [string]$it.icon; desc = [string]$it.desc; adminNote = [string]$it.adminNote; needsAdmin = [bool]$it.admin
                schedule = $s; whenText = $(if ($s.enabled) { Get-VxMaintWhenText $s } else { '' })
                task = [ordered]@{ state = $state; path = (Get-VxMaintTaskPath $id); nextRun = $(if ($null -ne $next) { $next.ToString('yyyy-MM-ddTHH:mm:ss') } else { $null }); onLogon = ([bool]$s.enabled -and [string]$s.freq -eq 'startup'); missing = ([bool]$s.enabled -and $state -ne 'active') }
                last = $last
            })
    }
    $recent = @($runs | Select-Object -Last 12 | ForEach-Object { ConvertTo-VxMaintRunDto $_ })
    [array]::Reverse($recent)
    return [ordered]@{
        items = $items.ToArray(); notify = [bool]$cfg.notify; canSchedule = [bool]$can.ok; reason = [string]$can.reason
        via = $(if ($hostExe) { 'host' } else { 'powershell' }); runs = $recent; simulate = [bool]$ctx.Simulate; admin = [bool]$ctx.Admin
        minimizeToTray = ($ctx.Settings.minimizeToTray -eq $true)
    }
}

# Events for the Verlauf (core/Timeline.ps1).
function Get-VxMaintEvents {
    $ev = New-Object System.Collections.ArrayList
    foreach ($r in @(Get-VxMaintLog)) {
        $lines = @(@(Get-VxProp $r 'items' @()) | ForEach-Object { [string]$_.name + ': ' + [string]$_.summary })
        $srcWord = @{ scheduled = 'Geplant'; manual = 'Von Hand'; tray = 'Taskleiste' }
        $w = [string]$srcWord[[string]$r.source]
        [void]$ev.Add([ordered]@{ id = ('maint:' + [string]$r.id); at = [string]$r.at; type = 'maintenance'; group = 'maintenance'; title = ('Wartung · ' + $w); detail = ($lines -join ' · '); source = 'Wartung'
                count = 0; tweakCount = 0; tweakIds = @(); backupId = $null; restorable = $false; simulate = [bool](Get-VxProp $r 'simulate' $false); icon = 'calendar' })
    }
    return @($ev.ToArray())
}

function Invoke-VxMaintApi($Context, [string]$Method, [string]$Path) {
    $ctx = $global:VxCtx
    if ($Path -eq '/api/maintenance') {
        if ($Method -ne 'GET') { Send-VxError $Context 405 'Methode nicht erlaubt.'; return $true }
        Send-VxJson $Context 200 (Get-VxMaintDto)
        return $true
    }
    if ($Path -eq '/api/maintenance/last') {
        if ($Method -ne 'GET') { Send-VxError $Context 405 'Methode nicht erlaubt.'; return $true }
        $runs = @(Get-VxMaintLog)
        $last = $null
        if ($runs.Count -gt 0) { $last = ConvertTo-VxMaintRunDto $runs[$runs.Count - 1] }
        Send-VxJson $Context 200 ([ordered]@{ last = $last })
        return $true
    }
    if ($Path -eq '/api/maintenance/schedule') {
        if ($Method -ne 'POST') { Send-VxError $Context 405 'Methode nicht erlaubt.'; return $true }
        $body = Read-VxBody $Context.Request
        $item = [string](Get-VxProp $body 'item')
        if ((Get-VxMaintItemIds) -cnotcontains $item) { Send-VxError $Context 400 'Diese Wartungsaufgabe gibt es nicht.'; return $true }
        if (Test-VxBusy) { Send-VxError $Context 409 'VELOX arbeitet gerade – versuch es gleich noch einmal.'; return $true }
        $it = @(Get-VxMaintItems | Where-Object { [string]$_.id -eq $item })[0]
        $new = ConvertTo-VxMaintSchedule $body $it.defaults
        $label = ('Wartung: ' + $it.name + ' – ' + $(if ($new.enabled) { Get-VxMaintWhenText $new } else { 'aus' }))
        $J = New-VxJournal 'maintenance' $label
        try {
            $null = Set-VxMaintSchedule $item $body $J
        } catch {
            $null = Complete-VxJournal $J
            Send-VxError $Context 500 (Remove-VxStackText ([string]$_.Exception.Message))
            return $true
        }
        $null = Complete-VxJournal $J
        $ctx.ChangeGen = [int]$ctx.ChangeGen + 1
        Send-VxJson $Context 200 (Get-VxMaintDto)
        return $true
    }
    if ($Path -eq '/api/maintenance/notify') {
        if ($Method -ne 'POST') { Send-VxError $Context 405 'Methode nicht erlaubt.'; return $true }
        $body = Read-VxBody $Context.Request
        if ((Get-VxProp $body 'notify') -isnot [bool]) { Send-VxError $Context 400 'notify muss true oder false sein.'; return $true }
        Set-VxMaintNotify ([bool](Get-VxProp $body 'notify'))
        Send-VxJson $Context 200 (Get-VxMaintDto)
        return $true
    }
    if ($Path -eq '/api/maintenance/remove-all') {
        if ($Method -ne 'POST') { Send-VxError $Context 405 'Methode nicht erlaubt.'; return $true }
        if (Test-VxBusy) { Send-VxError $Context 409 'VELOX arbeitet gerade – versuch es gleich noch einmal.'; return $true }
        try { $null = Remove-VxMaintTasks } catch { Send-VxError $Context 500 (Remove-VxStackText ([string]$_.Exception.Message)); return $true }
        Send-VxJson $Context 200 (Get-VxMaintDto)
        return $true
    }
    return $false
}
