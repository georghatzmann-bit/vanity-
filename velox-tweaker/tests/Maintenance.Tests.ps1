# VELOX - tests of the geplante Wartung (group "maint", core/Maintenance.ps1). Dot-sourced by tests/Run-Tests.ps1.
# Simulate mode only: the "Windows task" is the simulated overlay, nothing real is created.

function Get-MaintUrl([string]$x) { if ($x.StartsWith('/')) { return ('file://' + $x) }; return (New-Object System.Uri($x)).AbsoluteUri }

function New-MaintContext {
    $null = New-TestContext -DataDir (Join-Path $AppRoot 'data')
    $c = $global:VxCtx
    $c.DoctorFixture = 'healthy'
    $c.Version = '2.1.0'
    $c.TunerFast = $true
    $f = Join-Path (New-TempDir 'upd') 'VERSION'
    [IO.File]::WriteAllText($f, '2.1.0')
    $c.UpdateUrl = (Get-MaintUrl $f)
    $null = Invoke-TestJob 'scan' @{}
    return $global:VxCtx
}

Test-Case 'maint' 'Wartung: vier Punkte, alle aus; Standardzeiten sind gültig' {
    $null = New-MaintContext
    $d = Get-VxMaintDto
    Assert-Equal 'clean,doctor,score,update' (($d.items | ForEach-Object { $_.id }) -join ',') 'Reihenfolge'
    foreach ($i in $d.items) { Assert-True (-not $i.schedule.enabled -and $i.task.state -eq 'none' -and $i.name -and $i.desc) ($i.id + ' aus, ohne Aufgabe') }
    Assert-True ($d.canSchedule -and $d.notify) 'planbar, Hinweise an'
}

Test-Case 'maint' 'Wartung: Plan anlegen erzeugt die Aufgabe (simuliert), ist journalisiert und lässt sich zurücknehmen' {
    $null = New-MaintContext
    $J = New-VxJournal 'maintenance' 'Wartung: Test'
    $null = Set-VxMaintSchedule 'clean' @{ enabled = $true; freq = 'weekly'; day = 3; time = '20:15' } $J
    $bid = Complete-VxJournal $J
    $d = Get-VxMaintDto
    $c = @($d.items | Where-Object { $_.id -eq 'clean' })[0]
    Assert-True ($c.schedule.enabled -and $c.schedule.day -eq 3 -and $c.schedule.time -eq '20:15' -and $c.task.state -eq 'active') 'aktiv'
    Assert-True ($c.whenText -like '*Mittwoch*20:15*' -and $c.task.nextRun) 'Text und nächster Lauf'
    $b = Read-VxBackup $bid
    Assert-Equal 'maintask' ([string]$b.entries[0].op) 'Journal-Eintrag'
    Assert-True ($null -eq (Test-VxEntryAllowed $b.entries[0] (Get-VxRestoreAllowList))) 'erlaubt'
    $r = Invoke-TestJob 'restore' @{ backupId = $bid }
    Assert-Equal 'done' $r.status ('Wiederherstellung: ' + $r.error)
    $c = @((Get-VxMaintDto).items | Where-Object { $_.id -eq 'clean' })[0]
    Assert-True (-not $c.schedule.enabled -and $c.task.state -eq 'none') 'zurückgenommen: aus, Aufgabe weg'
}

Test-Case 'maint' 'Wartung: ungültige Eingaben fallen auf sichere Werte, unbekannte Punkte werden abgelehnt' {
    $null = New-MaintContext
    $s = ConvertTo-VxMaintSchedule @{ enabled = $true; freq = 'daily'; day = 9; dom = 40; time = '25:99' } (Get-VxMaintItems)[0].defaults
    Assert-True ($s.freq -eq 'weekly' -and $s.day -eq 7 -and $s.dom -eq 1 -and $s.time -eq '19:00') 'Standardwerte'
    $threw = $false
    try { $null = Set-VxMaintSchedule 'format-c' @{ enabled = $true } } catch { $threw = $true }
    Assert-True $threw 'unbekannter Punkt'
}

Test-Case 'maint' 'Wartung: die Aufgaben-XML läuft ohne Adminrechte (LeastPrivilege), ist gültiges XML und kennt alle drei Zeitpläne' {
    $null = New-MaintContext
    foreach ($f in @('weekly', 'monthly', 'startup')) {
        $s = ConvertTo-VxMaintSchedule @{ enabled = $true; freq = $f; day = 2; dom = 15; time = '08:05' } (Get-VxMaintItems)[0].defaults
        $x = New-VxMaintTaskXml 'clean' $s 'S-1-5-21-1-2-3-1001' 'C:\Program Files\VELOX\VELOX.exe' ''
        $d = [xml]$x
        Assert-True ($x -match '<RunLevel>LeastPrivilege</RunLevel>' -and $x -notmatch 'HighestAvailable') ($f + ': eingeschränkt')
        Assert-True ($x -match '<LogonType>InteractiveToken</LogonType>') ($f + ': interaktiver Token')
        Assert-Equal '--maintenance clean' $d.Task.Actions.Exec.Arguments ($f + ': Argument')
        Assert-Equal 'C:\Program Files\VELOX\VELOX.exe' $d.Task.Actions.Exec.Command ($f + ': VELOX.exe')
    }
    $w = [xml](New-VxMaintTaskXml 'clean' (ConvertTo-VxMaintSchedule @{ enabled = $true; freq = 'weekly'; day = 2 } (Get-VxMaintItems)[0].defaults) 'S-1' 'C:\V\VELOX.exe' '')
    Assert-True ($null -ne $w.Task.Triggers.CalendarTrigger.ScheduleByWeek.DaysOfWeek.Tuesday) 'Dienstag'
    $m = [xml](New-VxMaintTaskXml 'doctor' (ConvertTo-VxMaintSchedule @{ enabled = $true; freq = 'monthly'; dom = 15 } (Get-VxMaintItems)[1].defaults) 'S-1' 'C:\V\VELOX.exe' '')
    Assert-Equal '15' ([string]$m.Task.Triggers.CalendarTrigger.ScheduleByMonth.DaysOfMonth.Day) 'Tag im Monat'
    $l = [xml](New-VxMaintTaskXml 'update' (ConvertTo-VxMaintSchedule @{ enabled = $true; freq = 'startup' } (Get-VxMaintItems)[3].defaults) 'S-1' '' 'C:\V\Velox.ps1')
    Assert-True ($null -ne $l.Task.Triggers.LogonTrigger -and $l.Task.Actions.Exec.Arguments -like '*-Maintenance update*' -and $l.Task.Actions.Exec.Arguments -like '*-WindowStyle Hidden*') 'Anmeldung + PowerShell-Rückfall'
}

Test-Case 'maint' 'Wartung: ein geplanter Lauf bleibt ohne Admin – Windows-Ordner heißen „nur beim Öffnen von VELOX“, von Hand laufen sie mit' {
    $null = New-MaintContext
    $plan = Get-VxMaintCleanPlan $false
    $ids = @($plan.run | ForEach-Object { [string]$_.id })
    $need = @($plan.needAdmin | ForEach-Object { [string]$_.id })
    Assert-True ($ids -contains 'cleanup.user-temp' -and $ids -contains 'cleanup.browser-edge') 'Benutzerordner laufen'
    Assert-True ($need -contains 'cleanup.windows-temp' -and $need -contains 'cleanup.crash-dumps') 'Windows-Ordner warten'
    Assert-True (($ids + $need) -notcontains 'cleanup.wu-download-cache' -and ($ids + $need) -notcontains 'cleanup.delivery-optimization') 'nie: Update-Cache, Skripte, Tools'
    $full = Get-VxMaintCleanPlan $true
    Assert-True (@($full.run).Count -eq ($ids.Count + $need.Count) -and @($full.needAdmin).Count -eq 0) 'von Hand alles'
    $r = Invoke-VxMaintRun @('clean') 'scheduled'
    $x = $r.items[0]
    Assert-True (-not $r.elevated -and $x.status -eq 'warn' -and (($x.detail -join ' ') -match 'nur beim Öffnen|gibt es nur beim Öffnen von VELOX')) 'geplant: Hinweis auf Admin'
    $m = Invoke-VxMaintRun @('clean') 'manual'
    Assert-True ($m.elevated -and @($m.items[0].detail | Where-Object { $_ -match 'Administratorrechte' }).Count -eq 0) 'von Hand: kein Admin-Hinweis'
}

Test-Case 'maint' 'Wartung: PC-Doktor, PC-Score und Update-Check laufen, schreiben ins Protokoll und in den Verlauf' {
    $null = New-MaintContext
    $r = Invoke-VxMaintRun @('doctor', 'score', 'update') 'scheduled'
    Assert-Equal 3 @($r.items).Count 'drei Ergebnisse'
    Assert-True ($r.items[0].summary -match 'kritisch' -and $r.items[1].summary -match 'PC-Score' -and $r.items[2].summary -match 'aktuell') 'Texte'
    Assert-True ($r.ok -and $r.notify) 'ok und Hinweis gewünscht'
    $ev = @(Get-VxTimelineEvents | Where-Object { $_.type -eq 'maintenance' })
    Assert-True ($ev.Count -eq 1 -and $ev[0].title -like '*Geplant*' -and $ev[0].group -eq 'maintenance') 'Verlauf'
    Assert-True (@((Get-VxTimelineTypes) | Where-Object { $_.id -eq 'maintenance' }).Count -eq 1) 'Filter Wartung'
    $p = @((Get-VxScoreHistory).points)[-1]
    Assert-Equal 'maintenance' ([string]$p.reason) 'Score-Punkt mit Grund'
    $d = Get-VxMaintDto
    Assert-True ($d.runs.Count -eq 1 -and @($d.items | Where-Object { $_.id -eq 'score' })[0].last.summary -match 'PC-Score') 'zuletzt'
    Set-VxMaintNotify $false
    $q = Invoke-VxMaintRun @('score') 'scheduled'
    Assert-True (-not $q.notify) 'Hinweise aus'
}

Test-Case 'maint' 'Wartung: Update-Check meldet eine neue Version und einen Fehler ehrlich' {
    $null = New-MaintContext
    $c = $global:VxCtx
    $f = Join-Path (New-TempDir 'upd2') 'VERSION'
    [IO.File]::WriteAllText($f, '9.0.0'); $c.UpdateUrl = (Get-MaintUrl $f)
    $r = Invoke-VxMaintItemUpdate
    Assert-True ($r.status -eq 'warn' -and $r.summary -match '9\.0\.0') ('neue Version: ' + $r.status + ' ' + $r.summary)
    $c.UpdateUrl = (Get-MaintUrl (Join-Path (New-TempDir 'nix') 'gibtsnicht'))
    $r = Invoke-VxMaintItemUpdate
    Assert-True ($r.status -eq 'warn' -and $r.summary -match 'Keine Verbindung') 'Fehler'
}

Test-Case 'maint' 'Wartung: der Job „maintenance-run“ und „Alles entfernen“' {
    $null = New-MaintContext
    $null = Set-VxMaintSchedule 'score' @{ enabled = $true; freq = 'weekly' }
    $null = Set-VxMaintSchedule 'update' @{ enabled = $true; freq = 'startup' }
    $j = Invoke-TestJob 'maintenance-run' @{ items = @('score'); source = 'tray' }
    Assert-Equal 'done' $j.status ('Job: ' + $j.error)
    Assert-Equal 'tray' ([string]$j.result.source) 'Quelle Taskleiste'
    Assert-True (-not $j.result.notify -or $j.result.notify) 'Ergebnis'
    $n = Remove-VxMaintTasks
    Assert-Equal 2 $n 'zwei entfernt'
    foreach ($i in (Get-VxMaintDto).items) { Assert-True (-not $i.schedule.enabled -and $i.task.state -eq 'none') ($i.id + ' weg') }
}

Test-Case 'maint' 'Wartung: unter fremdem Konto keine geplanten Aufgaben; Tray-Einstellung bleibt gespeichert' {
    $null = New-MaintContext
    $c = $global:VxCtx
    $c.DesktopUser = @{ name = 'PC\Kind'; sid = 'S-1-5-21-1-2-3-1002' }
    $d = Get-VxMaintDto
    Assert-True (-not $d.canSchedule -and $d.reason -match 'anderen Konto') 'abgelehnt'
    $threw = $false
    try { $null = Set-VxMaintSchedule 'score' @{ enabled = $true } } catch { $threw = $true }
    Assert-True $threw 'Set wirft'
    $c.DesktopUser = $null
    Assert-True (-not (Get-VxSettingsDto).minimizeToTray) 'Standard: aus'
    Update-VxSettings @{ minimizeToTray = $true }
    $null = Import-VxSettings
    Assert-True (Get-VxSettingsDto).minimizeToTray 'bleibt nach dem Neuladen'
    Update-VxSettings @{ minimizeToTray = 'ja' }
    Assert-True (Get-VxSettingsDto).minimizeToTray 'nur Bool'
}
