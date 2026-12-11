# VELOX - core/DoctorReport.ps1
# PC-Doktor, the pure half: turns the raw readings of core/Doctor.ps1 (real probes or a fixture PC in
# tests/fixtures/doctor) into the health report - one grade per area, findings in simple German with
# a way to fix them, "Das solltest du zuerst machen", the battery-report parser, the Speicher-Analyse
# post-processing (cleanup matches, explanations) and the self-contained HTML report for "Bericht
# teilen". Nothing here reads the system; everything is unit-tested with fixtures.
# Only function definitions.

# ------------------------------------------------------------------ small helpers

function ConvertTo-VxDrDate($Value) {
    if ($null -eq $Value) { return $null }
    if ($Value -is [datetime]) { return [datetime]$Value }
    $s = [string]$Value
    if (-not $s) { return $null }
    $d = [datetime]::MinValue
    if ([datetime]::TryParse($s, [Globalization.CultureInfo]::InvariantCulture, [Globalization.DateTimeStyles]::AssumeLocal, [ref]$d)) { return $d }
    return $null
}

function ConvertTo-VxDrIso($Value) {
    $d = ConvertTo-VxDrDate $Value
    if ($null -eq $d) { return $null }
    return $d.ToString('yyyy-MM-ddTHH:mm:ss', [Globalization.CultureInfo]::InvariantCulture)
}

# "06.12.2026"
function Format-VxDrDate($Value) {
    $d = ConvertTo-VxDrDate $Value
    if ($null -eq $d) { return '' }
    return $d.ToString('dd.MM.yyyy', [Globalization.CultureInfo]::InvariantCulture)
}

function Get-VxDrDays($From, $To) {
    $a = ConvertTo-VxDrDate $From
    $b = ConvertTo-VxDrDate $To
    if ($null -eq $a -or $null -eq $b) { return $null }
    return [int][math]::Floor(($b - $a).TotalDays)
}

# "1 Monat", "5 Monaten" ... for "seit"/"vor": the dative after "vor"
function Format-VxDrAge([int]$Days) {
    if ($Days -lt 1) { return 'heute' }
    if ($Days -lt 45) { if ($Days -eq 1) { return 'einem Tag' } else { return ('{0} Tagen' -f $Days) } }
    $m = [int][math]::Round($Days / 30.44)
    if ($m -lt 24) { return ('{0} Monaten' -f $m) }
    $y = [math]::Round($Days / 365.25, 1)
    if ($y -eq [math]::Floor($y)) { return ('{0} Jahren' -f [int]$y) }
    return ((Format-VxNumber $y 1) + ' Jahren')
}

# "8 Monate", "5,8 Jahre" (nominative: "ist 5,8 Jahre alt")
function Format-VxDrAgeNom([int]$Days) {
    if ($Days -lt 45) { if ($Days -eq 1) { return 'einen Tag' } else { return ('{0} Tage' -f $Days) } }
    $m = [int][math]::Round($Days / 30.44)
    if ($m -lt 24) { return ('{0} Monate' -f $m) }
    $y = [math]::Round($Days / 365.25, 1)
    if ($y -eq [math]::Floor($y)) { return ('{0} Jahre' -f [int]$y) }
    return ((Format-VxNumber $y 1) + ' Jahre')
}

function Format-VxDrSec([double]$Ms) {
    $s = $Ms / 1000
    if ($s -lt 10) { return ((Format-VxNumber $s 1) + ' s') }
    if ($s -lt 120) { return ([string][int][math]::Round($s) + ' s') }
    return ('{0}:{1:00} min' -f [int][math]::Floor($s / 60), [int]($s % 60))
}

function Format-VxDrGB([double]$GB) {
    if ($GB -ge 100) { return ((Format-VxNumber $GB 0) + ' GB') }
    return ((Format-VxNumber $GB 1) + ' GB')
}

# "3×" / "einmal"
function Format-VxDrTimes([int]$N) {
    if ($N -eq 1) { return 'einmal' }
    return ([string]$N + '×')
}

function New-VxDrFix([string]$Kind, [string]$Label, $More = $null) {
    $f = [ordered]@{ kind = $Kind; label = $Label }
    if ($null -ne $More) { foreach ($k in @($More.Keys)) { $f[$k] = $More[$k] } }
    return $f
}

function New-VxDrFinding([string]$Id, [string]$Severity, [string]$Title, [string]$Detail, $Fixes = @(), [int]$Prio = 10) {
    return [ordered]@{ id = $Id; severity = $Severity; title = $Title; detail = $Detail; fixes = @(@($Fixes) | Where-Object { $null -ne $_ }); prio = $Prio }
}

function Get-VxDrSeverityRank([string]$Severity) {
    switch ($Severity) { 'bad' { return 3 } 'warn' { return 2 } 'info' { return 1 } }
    return 0
}

# Area grade = the worst finding: bad -> "Kritisch", warn -> "Prüfen", otherwise "Gut".
function Get-VxDrGrade($Findings, [bool]$Unknown = $false) {
    $worst = 0
    foreach ($f in @($Findings)) { $r = Get-VxDrSeverityRank ([string]$f.severity); if ($r -gt $worst) { $worst = $r } }
    if ($worst -ge 3) { return 'bad' }
    if ($worst -eq 2) { return 'warn' }
    if ($Unknown) { return 'unknown' }
    return 'good'
}

function New-VxDrArea([string]$Id, [string]$Title, $Findings, $Data, [string]$Summary, [string]$Grade = '') {
    $list = @(@($Findings) | Where-Object { $null -ne $_ } | Sort-Object -Property @{ Expression = { Get-VxDrSeverityRank ([string]$_.severity) }; Descending = $true }, @{ Expression = { [int]$_.prio }; Descending = $true })
    if (-not $Grade) { $Grade = Get-VxDrGrade $list }
    return [ordered]@{ id = $Id; title = $Title; grade = $Grade; summary = $Summary; findings = $list; data = $Data }
}

function Get-VxDrProbe($Raw, [string]$Id) {
    $p = Get-VxProp (Get-VxProp $Raw 'probes') $Id
    if ($null -eq $p) { return [ordered]@{ status = 'ok'; ms = 0; message = '' } }
    return $p
}

# Finding for a probe that did not deliver (timeout, error, no admin rights).
function Get-VxDrProbeFinding($Raw, [string]$Id, [string]$What) {
    $p = Get-VxDrProbe $Raw $Id
    $st = [string](Get-VxProp $p 'status' 'ok')
    if ($st -eq 'ok') { return $null }
    if ($st -eq 'timeout') { return (New-VxDrFinding ('probe-' + $Id) 'info' ($What + ' – Zeit abgelaufen') ('Windows hat zu lange gebraucht ({0} s). Der PC-Doktor hat diese Prüfung abgebrochen, damit nichts hängt. Versuch es später noch einmal.' -f [int](Get-VxProp $p 'timeoutSec' 30)) @() 5) }
    if ($st -eq 'admin') { return (New-VxDrFinding ('probe-' + $Id) 'info' ($What + ' – braucht Adminrechte') 'Diese Werte kann Windows nur mit Administratorrechten lesen. Starte VELOX normal (nicht im Testmodus), dann klappt es.' @() 5) }
    $msg = [string](Get-VxProp $p 'message' '')
    return (New-VxDrFinding ('probe-' + $Id) 'info' ($What + ' – nicht lesbar') ('Windows hat die Werte nicht geliefert.' + $(if ($msg) { ' (' + $msg + ')' } else { '' })) @() 5)
}

# ------------------------------------------------------------------ Datenträger

function Get-VxDrDiskKind($Disk) {
    $bus = [string](Get-VxProp $Disk 'bus' '')
    $media = [string](Get-VxProp $Disk 'media' '')
    if ($bus -eq 'usb') { return 'USB-Laufwerk' }
    if ($media -eq 'ssd' -and $bus -eq 'nvme') { return 'NVMe-SSD' }
    if ($media -eq 'ssd' -and $bus -eq 'sata') { return 'SATA-SSD' }
    if ($media -eq 'ssd') { return 'SSD' }
    if ($media -eq 'hdd') { return 'Festplatte (HDD)' }
    if ($bus -eq 'nvme') { return 'NVMe-SSD' }
    return 'Laufwerk'
}

function Get-VxDrDisksArea($Raw, $Data) {
    $f = New-Object System.Collections.ArrayList
    $d = Get-VxProp $Raw 'disks'
    $admin = [bool](Get-VxProp $Raw 'admin' $true)
    $disks = @(); $vols = @()
    $pf = Get-VxDrProbeFinding $Raw 'disks' 'Datenträger'
    if ($null -ne $pf) { [void]$f.Add($pf) }
    $anySsd = $false
    $relMissing = $false
    foreach ($k in @(Get-VxProp $d 'disks' @())) {
        if ($null -eq $k) { continue }
        $model = ([string](Get-VxProp $k 'model' 'Laufwerk')).Trim()
        $media = [string](Get-VxProp $k 'media' '')
        $bus = [string](Get-VxProp $k 'bus' '')
        if ($media -eq 'ssd' -or $bus -eq 'nvme') { $anySsd = $true }
        $health = [string](Get-VxProp $k 'health' 'Unknown')
        $ops = @(@(Get-VxProp $k 'opStatus' @()) | ForEach-Object { [int]$_ })
        $rel = Get-VxProp $k 'rel'
        $state = 'good'
        $wear = $null; $temp = $null; $tmax = $null; $poh = $null; $rerr = 0; $werr = 0; $rtot = 0
        if ($null -ne $rel) {
            $wear = Get-VxProp $rel 'wear'; $temp = Get-VxProp $rel 'temperature'; $tmax = Get-VxProp $rel 'temperatureMax'; $poh = Get-VxProp $rel 'powerOnHours'
            $rerr = [long](Get-VxProp $rel 'readErrorsUncorrected' 0); $werr = [long](Get-VxProp $rel 'writeErrorsUncorrected' 0); $rtot = [long](Get-VxProp $rel 'readErrorsTotal' 0)
        } elseif ($bus -ne 'usb') { $relMissing = $true }
        $healthText = 'Gesund'
        if ($health -eq 'Warning') { $healthText = 'Warnung' } elseif ($health -eq 'Unhealthy') { $healthText = 'Defekt' } elseif ($health -ne 'Healthy') { $healthText = 'Unbekannt' }
        if ($ops -contains 5) { $healthText = 'Ausfall erwartet' }
        if ($health -eq 'Unhealthy' -or $health -eq 'Warning' -or $ops -contains 5) {
            $state = 'bad'
            [void]$f.Add((New-VxDrFinding 'disk-failing' 'bad' ('„' + $model + '“ meldet: ' + $healthText) 'Das Laufwerk sagt selbst, dass es ausfallen könnte. Sichere jetzt deine wichtigen Daten (Fotos, Spielstände, Dokumente) auf ein anderes Laufwerk oder in die Cloud und plane einen Austausch.' @(
                (New-VxDrFix 'steps' 'So gehst du vor' @{ title = 'Laufwerk meldet einen Fehler'; steps = @('Wichtige Dateien sofort auf ein anderes Laufwerk, einen USB-Stick oder in die Cloud kopieren.', 'Nichts Großes mehr auf dieses Laufwerk installieren.', 'Ein neues Laufwerk besorgen und Windows darauf umziehen (Klonen) oder neu installieren.', 'Bis dahin den PC-Doktor ab und zu laufen lassen – wird es schlimmer, nicht mehr warten.') })
            ) 100))
        }
        if ($rerr + $werr -gt 0) {
            $state = 'bad'
            [void]$f.Add((New-VxDrFinding 'disk-errors' 'bad' ('Nicht behebbare Lesefehler auf „' + $model + '“') ('{0} Fehler ließen sich nicht korrigieren. Das ist ein typisches Zeichen für einen beginnenden Defekt – Daten sichern und das Laufwerk prüfen.' -f ($rerr + $werr)) @(
                (New-VxDrFix 'page' 'Laufwerk prüfen (CHKDSK)' @{ page = 'cleanup' })
            ) 95))
        }
        if ($null -ne $wear -and [int]$wear -gt 0 -and $media -ne 'hdd') {
            $w = [int]$wear
            if ($w -ge 90) { $state = 'bad'; [void]$f.Add((New-VxDrFinding 'disk-wear' 'bad' ('„' + $model + '“ ist fast verbraucht (' + $w + ' %)') 'Die SSD hat fast alle Schreibvorgänge verbraucht, für die sie gebaut ist. Sie kann bald nur noch lesen oder ganz ausfallen – Daten sichern und Ersatz planen.' @() 92)) }
            elseif ($w -ge 70) { if ($state -eq 'good') { $state = 'warn' }; [void]$f.Add((New-VxDrFinding 'disk-wear' 'warn' ('„' + $model + '“ ist zu ' + $w + ' % verbraucht') 'Die SSD funktioniert noch, hat aber den größten Teil ihrer Lebensdauer hinter sich. Behalte sie im Auge und sichere wichtige Daten.' @() 75)) }
        }
        if ($null -ne $temp -and [int]$temp -gt 0) {
            $t = [int]$temp
            $warnAt = 70; $badAt = 80
            if ($media -eq 'hdd') { $warnAt = 50; $badAt = 55 }
            if ($t -ge $badAt) { $state = 'bad'; [void]$f.Add((New-VxDrFinding 'disk-hot' 'bad' ('„' + $model + '“ ist zu heiß (' + $t + ' °C)') ('Ab {0} °C drosselt das Laufwerk oder nimmt Schaden. Ein Kühlkörper (oft beim Mainboard dabei) oder mehr Luft im Gehäuse hilft.' -f $badAt) @() 70)) }
            elseif ($t -ge $warnAt) { if ($state -eq 'good') { $state = 'warn' }; [void]$f.Add((New-VxDrFinding 'disk-hot' 'warn' ('„' + $model + '“ wird heiß (' + $t + ' °C)') ('Ab etwa {0} °C werden viele Laufwerke langsamer. Ein Kühlkörper oder mehr Luftstrom im Gehäuse hilft.' -f $warnAt) @() 65)) }
        }
        if ($media -eq 'ssd' -and $bus -eq 'ata') {
            if ($state -eq 'good') { $state = 'warn' }
            [void]$f.Add((New-VxDrFinding 'ssd-ide-mode' 'warn' ('„' + $model + '“ läuft im alten IDE-Modus') 'Der SATA-Anschluss ist im BIOS auf „IDE“ gestellt. Im Modus „AHCI“ ist die SSD schneller und TRIM funktioniert sicher. Wichtig: Erst Windows vorbereiten, sonst startet es danach nicht.' @(
                (New-VxDrFix 'steps' 'Auf AHCI umstellen' @{ title = 'Von IDE auf AHCI umstellen'; steps = @('Eingabeaufforderung als Administrator öffnen und eingeben: bcdedit /set {current} safeboot minimal', 'PC neu starten und ins BIOS gehen (Entf oder F2).', 'Den SATA-Modus von „IDE“ auf „AHCI“ stellen, speichern, neu starten – Windows startet im abgesicherten Modus und richtet den AHCI-Treiber ein.', 'Wieder eine Eingabeaufforderung als Administrator öffnen: bcdedit /deletevalue {current} safeboot', 'Neu starten – fertig.') })
            ) 60))
        }
        if ($media -eq 'ssd' -and $bus -eq 'raid') {
            [void]$f.Add((New-VxDrFinding 'ssd-raid' 'info' ('„' + $model + '“ hängt an einem RAID-Treiber') 'Viele Laptops nutzen Intel RST („RAID“). Das ist normal, aber Zustand und Temperatur sind darüber oft nicht lesbar.' @() 8))
        }
        $disks += [ordered]@{
            model = $model; kind = (Get-VxDrDiskKind $k); bus = $bus; media = $media; sizeGB = [double](Get-VxProp $k 'sizeGB' 0); system = [bool](Get-VxProp $k 'system' $false)
            health = $health; healthText = $healthText; state = $state
            wear = $wear; temperature = $temp; temperatureMax = $tmax; powerOnHours = $poh; readErrors = $rerr; writeErrors = $werr; readErrorsCorrected = $rtot
            hasRel = ($null -ne $rel)
        }
    }
    if ($relMissing -and -not $admin) {
        [void]$f.Add((New-VxDrFinding 'disk-admin' 'info' 'Zustand und Temperatur brauchen Adminrechte' 'Verschleiß, Temperatur und Lesefehler liefert Windows nur mit Administratorrechten. Starte VELOX normal, dann siehst du sie.' @() 5))
    }
    $sysDisk = @($disks | Where-Object { $_.system })
    if ($sysDisk.Count -gt 0 -and $sysDisk[0].media -eq 'hdd') {
        [void]$f.Add((New-VxDrFinding 'sys-hdd' 'warn' 'Windows liegt auf einer Festplatte (HDD)' 'Eine SSD ist das größte Upgrade überhaupt: Windows und Spiele starten mehrfach schneller, Ruckler beim Nachladen verschwinden. Schon eine günstige SATA-SSD hilft.' @() 48))
    }
    foreach ($v in @(Get-VxProp $d 'volumes' @())) {
        if ($null -eq $v) { continue }
        $size = [double](Get-VxProp $v 'sizeGB' 0); $free = [double](Get-VxProp $v 'freeGB' 0)
        if ($size -le 0) { continue }
        $pct = [math]::Round($free / $size * 100, 1)
        $letter = ([string](Get-VxProp $v 'letter' '?')).TrimEnd(':')
        $sys = [bool](Get-VxProp $v 'system' $false)
        $vs = 'good'
        if ($sys) {
            if ($free -lt 10 -or $pct -lt 5) { $vs = 'bad' } elseif ($free -lt 25 -or $pct -lt 15) { $vs = 'warn' }
        } elseif ($pct -lt 5) { $vs = 'warn' }
        if ($vs -ne 'good') {
            $sev = $vs
            $prio = 84
            if (-not $sys) { $sev = 'info'; $prio = 20 }
            $why = 'Windows braucht freien Platz für Updates, die Auslagerungsdatei und Spiele-Patches – wird es zu eng, scheitern Updates und Spiele laden langsamer.'
            if (-not $sys) { $why = 'Neue Spiele oder Updates passen bald nicht mehr drauf.' }
            [void]$f.Add((New-VxDrFinding ('disk-full-' + $letter.ToLowerInvariant()) $sev ('Auf ' + $letter + ': ist kaum noch Platz') (('Nur noch {0} frei ({1} %). ' -f (Format-VxDrGB $free), (Format-VxNumber $pct 0)) + $why) @(
                (New-VxDrFix 'area' 'Speicher analysieren' @{ area = 'space' }),
                (New-VxDrFix 'page' 'Zur Reinigung' @{ page = 'cleanup' })
            ) $prio))
        }
        $vols += [ordered]@{ letter = $letter; sizeGB = $size; freeGB = $free; usedPct = [math]::Round(100 - $pct, 1); freePct = $pct; system = $sys; state = $vs; fs = [string](Get-VxProp $v 'fs' '') }
    }
    $trim = Get-VxProp $Raw 'trim'
    $trimState = 'unknown'
    if ($null -ne $trim -and $null -ne (Get-VxProp $trim 'ntfs')) { if ([int](Get-VxProp $trim 'ntfs') -eq 0) { $trimState = 'on' } else { $trimState = 'off' } }
    if ($trimState -eq 'off' -and $anySsd) {
        [void]$f.Add((New-VxDrFinding 'trim-off' 'warn' 'TRIM ist ausgeschaltet' 'Mit TRIM sagt Windows der SSD, welche Bereiche frei sind. Ohne TRIM wird sie mit der Zeit langsamer und nutzt sich schneller ab. Meist hat ein anderes Tuning-Tool das abgeschaltet.' @(
            (New-VxDrFix 'tweak' 'TRIM in VELOX einschalten' @{ id = 'memory.trim-now' })
        ) 58))
    }
    $summary = ''
    if ($disks.Count -eq 0) { $summary = 'Keine Laufwerke gelesen' }
    else {
        $bad = @($disks | Where-Object { $_.state -ne 'good' })
        if ($bad.Count -eq 0) {
            if ($disks.Count -eq 1) { $summary = 'Laufwerk gesund' } else { $summary = ('{0} Laufwerke, alle gesund' -f $disks.Count) }
        } else { $summary = ('„' + $bad[0].model + '“: ' + $bad[0].healthText) ; if ($bad[0].health -eq 'Healthy') { $summary = ('„' + $bad[0].model + '“ braucht Aufmerksamkeit') } }
        $sysVol = @($vols | Where-Object { $_.system })
        if ($sysVol.Count -gt 0) { $summary += (' · ' + $sysVol[0].letter + ': ' + (Format-VxDrGB $sysVol[0].freeGB) + ' frei') }
    }
    $area = New-VxDrArea 'disks' 'Datenträger' $f ([ordered]@{ disks = $disks; volumes = $vols; trim = $trimState }) $summary
    if ($disks.Count -eq 0 -and $vols.Count -eq 0 -and $area.grade -eq 'good') { $area.grade = 'unknown' }
    return $area
}

# ------------------------------------------------------------------ Abstürze

function Get-VxDrStopCode($Data, [string]$Code) {
    $c = ([string]$Code).ToLowerInvariant()
    foreach ($x in @(Get-VxProp $Data.stopcodes 'codes' @())) { if ([string]$x.code -eq $c) { return $x } }
    return $null
}

function Get-VxDrCauses($Data, $Keys) {
    $out = @()
    $map = Get-VxProp $Data.stopcodes 'causes'
    foreach ($k in @($Keys)) {
        $c = Get-VxProp $map ([string]$k)
        if ($null -eq $c) { continue }
        $out += [ordered]@{ id = [string]$k; title = [string]$c.title; text = [string]$c.text; action = [string]$c.action; fix = Get-VxProp $c 'fix' }
    }
    return $out
}

# Fix buttons for the causes of a crash (BIOS-Check, Treiber, Datenträger, Reparatur, Apps).
function Get-VxDrCauseFixes($Causes) {
    $fixes = @(); $seen = @{}
    foreach ($c in @($Causes)) {
        $fx = [string]$c.fix
        if (-not $fx -or $seen.ContainsKey($fx)) { continue }
        $seen[$fx] = $true
        switch ($fx) {
            'bios' { $fixes += (New-VxDrFix 'page' 'BIOS-Check öffnen' @{ page = 'bios' }) }
            'drivers' { $fixes += (New-VxDrFix 'area' 'Treiber ansehen' @{ area = 'drivers' }) }
            'disks' { $fixes += (New-VxDrFix 'area' 'Datenträger ansehen' @{ area = 'disks' }) }
            'repair' { $fixes += (New-VxDrFix 'page' 'Systemdateien reparieren' @{ page = 'cleanup' }) }
            'apps' { $fixes += (New-VxDrFix 'open' 'Installierte Apps öffnen' @{ target = 'ms-settings:appsfeatures' }) }
        }
        if ($fixes.Count -ge 3) { break }
    }
    return $fixes
}

function Get-VxDrAppName([string]$Exe) {
    $e = ([string]$Exe).Trim()
    if ($e -match '(?i)^FiveM') { return 'FiveM' }
    if ($e -match '(?i)^GTA5(_Enhanced)?\.exe$|^PlayGTAV\.exe$') { return 'GTA V' }
    if ($e -match '(?i)^RedM') { return 'RedM' }
    $known = @{ 'chrome.exe' = 'Google Chrome'; 'msedge.exe' = 'Microsoft Edge'; 'firefox.exe' = 'Firefox'; 'discord.exe' = 'Discord'; 'steam.exe' = 'Steam'; 'steamwebhelper.exe' = 'Steam'; 'explorer.exe' = 'Windows-Explorer'; 'teams.exe' = 'Microsoft Teams'; 'ms-teams.exe' = 'Microsoft Teams'; 'obs64.exe' = 'OBS Studio'; 'epicgameslauncher.exe' = 'Epic Games Launcher'; 'battle.net.exe' = 'Battle.net'; 'cs2.exe' = 'Counter-Strike 2'; 'valorant-win64-shipping.exe' = 'Valorant'; 'fortniteclient-win64-shipping.exe' = 'Fortnite' }
    $k = $e.ToLowerInvariant()
    if ($known.ContainsKey($k)) { return $known[$k] }
    return ($e -replace '(?i)\.exe$', '')
}

function Get-VxDrCrashesArea($Raw, $Data) {
    $f = New-Object System.Collections.ArrayList
    $ev = Get-VxProp $Raw 'events'
    $days = [int](Get-VxProp $ev 'days' 30)
    $pf = Get-VxDrProbeFinding $Raw 'events' 'Ereignisprotokoll'
    if ($null -ne $pf) { [void]$f.Add($pf) }
    # --- Bluescreens
    $bsods = @()
    foreach ($b in @(Get-VxProp $ev 'bugchecks' @())) {
        if ($null -eq $b) { continue }
        $code = ([string](Get-VxProp $b 'code' '')).ToLowerInvariant()
        if ($code -notmatch '^0x[0-9a-f]{8}$') { continue }
        $sc = Get-VxDrStopCode $Data $code
        $known = ($null -ne $sc)
        if (-not $known) { $sc = $Data.stopcodes.unknown }
        $bsods += [ordered]@{
            time = (ConvertTo-VxDrIso (Get-VxProp $b 'time')); code = $code; name = $(if ($known) { [string]$sc.name } else { '' })
            title = [string]$sc.title; text = [string]$sc.text; known = $known
            causes = @(Get-VxDrCauses $Data @($sc.causes))
        }
    }
    $bsods = @($bsods | Sort-Object { [string]$_.time } -Descending)
    $groups = @()
    foreach ($g in @($bsods | Group-Object { $_.code } | Sort-Object Count -Descending)) {
        $first = $g.Group[0]
        $groups += [ordered]@{ code = $first.code; name = $first.name; title = $first.title; count = $g.Count; last = [string]$first.time }
    }
    if ($bsods.Count -gt 0) {
        $top = $bsods | Where-Object { $_.code -eq $groups[0].code } | Select-Object -First 1
        $sev = 'warn'
        if ($bsods.Count -ge 2) { $sev = 'bad' }
        $title = ('{0} in {1} Tagen' -f $(if ($bsods.Count -eq 1) { 'Ein Bluescreen' } else { [string]$bsods.Count + ' Bluescreens' }), $days)
        $lead = 'Am häufigsten'
        if ($groups.Count -eq 1) { $lead = 'Stoppcode' }
        $detail = ('{0}: {1} – {2}. {3} {4}' -f $lead, $top.code, $top.title, $top.text, $(if (@($top.causes).Count) { 'Typische Ursache: ' + $top.causes[0].title + '.' } else { '' }))
        [void]$f.Add((New-VxDrFinding 'crash-bsod' $sev $title $detail @(Get-VxDrCauseFixes $top.causes) 90))
    }
    # --- PC einfach aus (Kernel-Power 41 ohne Stoppcode)
    $loss = @(@(Get-VxProp $ev 'kernelPower' @()) | Where-Object { $null -ne $_ -and ([string](Get-VxProp $_ 'code' '')) -match '^0x0+$' })
    $lossCount = $loss.Count
    if ($lossCount -eq 0 -and -not (Test-VxProp $ev 'kernelPower')) { $lossCount = @(Get-VxProp $ev 'unexpected' @()).Count }
    $lossLast = $null
    if ($loss.Count -gt 0) { $lossLast = ConvertTo-VxDrIso (@($loss | Sort-Object { [string](Get-VxProp $_ 'time' '') } -Descending)[0].time) }
    if ($lossCount -gt 0) {
        $pl = $Data.stopcodes.powerLoss
        $sev = 'info'
        if ($lossCount -ge 2) { $sev = 'warn' }
        $title = ('PC ist {0} plötzlich ausgegangen' -f (Format-VxDrTimes $lossCount))
        [void]$f.Add((New-VxDrFinding 'crash-power' $sev $title ([string]$pl.text + ' Warst du es nicht selbst (Reset-Knopf, Strom), lohnt ein Blick auf Netzteil und Temperaturen.') @() 85))
    }
    # --- WHEA
    $whea = @(@(Get-VxProp $ev 'whea' @()) | Where-Object { $null -ne $_ })
    $wg = @()
    foreach ($g in @($whea | Group-Object { [string][int](Get-VxProp $_ 'id' 0) } | Sort-Object Count -Descending)) {
        $t = Get-VxProp $Data.stopcodes.whea ([string]$g.Name)
        if ($null -eq $t) { continue }
        $last = @($g.Group | Sort-Object { [string](Get-VxProp $_ 'time' '') } -Descending)[0]
        $wg += [ordered]@{ id = [int]$g.Name; title = [string]$t.title; text = [string]$t.text; count = $g.Count; last = (ConvertTo-VxDrIso (Get-VxProp $last 'time')); detail = [string](Get-VxProp $last 'detail' '') }
    }
    $wTotal = $whea.Count
    if ($wTotal -gt 0) {
        $has18 = @($wg | Where-Object { $_.id -eq 18 }).Count -gt 0
        $cpuMem = 0
        foreach ($x in $wg) { if ($x.id -eq 19 -or $x.id -eq 47 -or $x.id -eq 18) { $cpuMem += [int]$x.count } }
        $sev = 'info'
        if ($has18) { $sev = 'bad' } elseif ($cpuMem -ge 3) { $sev = 'warn' }
        $title = ('{0} Hardware-Fehler (WHEA) in {1} Tagen' -f $wTotal, $days)
        if ($wTotal -eq 1) { $title = ('Ein Hardware-Fehler (WHEA) in {0} Tagen' -f $days) }
        $detail = 'Windows hat Fehler von Prozessor, Speicher oder PCIe gemeldet. Das ist oft instabiler RAM oder eine Übertaktung – vor allem ein XMP-/EXPO-Profil, PBO oder ein Curve-Optimizer-Wert, der nicht ganz stabil ist.'
        if ($cpuMem -eq 0) { $detail = 'Nur korrigierte PCIe-Fehler: meist harmlos. Häufen sie sich, hilft oft ein BIOS-Update oder eine feste PCIe-Geschwindigkeit im BIOS.' }
        $fixes = @(
            (New-VxDrFix 'page' 'RAM-Profil im BIOS-Check' @{ page = 'bios' }),
            (New-VxDrFix 'steps' 'So testest du die Stabilität' @{ title = 'Stabilität prüfen'; steps = @('Im BIOS testweise XMP/EXPO ausschalten (oder eine Stufe langsamer) und eine Woche so spielen.', 'Übertaktung, PBO und Curve Optimizer testweise auf „Auto“/Standard stellen.', 'Windows-Speicherdiagnose starten: Windows-Taste, „mdsched“ eingeben, „Jetzt neu starten und nach Problemen suchen“.', 'Kommen danach keine WHEA-Fehler mehr, war die Einstellung zu scharf – eine Stufe milder einstellen.') })
        )
        [void]$f.Add((New-VxDrFinding 'crash-whea' $sev $title $detail $fixes 88))
    }
    # --- App-Abstürze
    $apps = @()
    $crashes = @(@(Get-VxProp (Get-VxProp $Raw 'apps') 'crashes' @()) | Where-Object { $null -ne $_ })
    foreach ($g in @($crashes | Group-Object { (Get-VxDrAppName ([string](Get-VxProp $_ 'app' ''))).ToLowerInvariant() } | Sort-Object Count -Descending)) {
        $items = @($g.Group | Sort-Object { [string](Get-VxProp $_ 'time' '') } -Descending)
        $name = Get-VxDrAppName ([string](Get-VxProp $items[0] 'app' ''))
        $hangs = @($items | Where-Object { [string](Get-VxProp $_ 'kind' '') -eq 'hang' }).Count
        $mods = @($items | ForEach-Object { [string](Get-VxProp $_ 'module' '') } | Where-Object { $_ -and $_ -ne 'unknown' } | Group-Object | Sort-Object Count -Descending | Select-Object -First 1 | ForEach-Object { $_.Name })
        $hint = ''
        if ($name -eq 'FiveM' -or $name -eq 'GTA V' -or $name -eq 'RedM') { $hint = 'fivem' }
        elseif (@($mods) -match '(?i)^(nvwgf2umx|nvoglv64|atiumd|amdxx64|igd10iumd64|igxelpicd64)') { $hint = 'gpu' }
        $apps += [ordered]@{ app = $name; exe = [string](Get-VxProp $items[0] 'app' ''); count = $items.Count; hangs = $hangs; last = (ConvertTo-VxDrIso (Get-VxProp $items[0] 'time')); module = $(if (@($mods).Count) { [string]$mods[0] } else { '' }); hint = $hint }
    }
    foreach ($a in @($apps | Where-Object { $_.count -ge 3 } | Select-Object -First 2)) {
        $fx = @()
        $detail = ('Zuletzt {0}.' -f (Format-VxDrDate $a.last))
        if ($a.module) { $detail += (' Meist in „' + $a.module + '“.') }
        if ($a.hint -eq 'fivem') {
            $detail += ' Bei FiveM hilft oft: Cache leeren (Server-Daten werden neu geladen), Mods prüfen und den Grafiktreiber aktuell halten.'
            $fx += (New-VxDrFix 'page' 'FiveM-Cache leeren' @{ page = 'cleanup' })
            $fx += (New-VxDrFix 'area' 'Grafiktreiber prüfen' @{ area = 'drivers' })
        } elseif ($a.hint -eq 'gpu' -or $a.module -match '(?i)^(nvwgf2umx|atiumd|amdxx64)') {
            $detail += ' Das Modul gehört zum Grafiktreiber – ein sauberer Treiber-Neuinstall hilft oft.'
            $fx += (New-VxDrFix 'area' 'Grafiktreiber prüfen' @{ area = 'drivers' })
        }
        [void]$f.Add((New-VxDrFinding ('crash-app-' + ($a.app -replace '[^A-Za-z0-9]', '').ToLowerInvariant()) 'warn' ('{0} ist {1} abgestürzt' -f $a.app, (Format-VxDrTimes $a.count)) $detail $fx 54))
    }
    if ($apps.Count -ge 4 -and ($bsods.Count -gt 0 -or $wTotal -gt 0)) {
        [void]$f.Add((New-VxDrFinding 'crash-many-apps' 'info' 'Viele verschiedene Programme stürzen ab' 'Wenn ganz unterschiedliche Programme abstürzen und es dazu Bluescreens oder WHEA-Fehler gibt, steckt meist dieselbe Ursache dahinter: instabiler RAM oder beschädigte Systemdateien.' @(
            (New-VxDrFix 'page' 'Systemdateien reparieren' @{ page = 'cleanup' })
        ) 30))
    }
    # --- Abbilder (minidumps)
    $md = Get-VxProp $ev 'minidumps'
    $dumps = [ordered]@{ readable = [bool](Get-VxProp $md 'readable' $false); count = @(Get-VxProp $md 'files' @()).Count; latest = $null; memoryDumpMB = [int](Get-VxProp (Get-VxProp $ev 'memoryDump') 'sizeMB' 0) }
    $lf = @(@(Get-VxProp $md 'files' @()) | Sort-Object { [string](Get-VxProp $_ 'time' '') } -Descending)
    if ($lf.Count -gt 0) { $dumps.latest = ConvertTo-VxDrIso (Get-VxProp $lf[0] 'time') }
    if ($null -ne $md -and -not $dumps.readable -and -not [bool](Get-VxProp $Raw 'admin' $true)) {
        [void]$f.Add((New-VxDrFinding 'crash-admin' 'info' 'Absturz-Abbilder braucht Adminrechte' 'Den Ordner mit den Bluescreen-Abbildern darf nur ein Administrator lesen. Die Liste der Bluescreens kommt trotzdem aus dem Ereignisprotokoll.' @() 5))
    }
    $summary = 'Keine Abstürze in den letzten ' + $days + ' Tagen'
    $parts = @()
    if ($bsods.Count -gt 0) { if ($bsods.Count -eq 1) { $parts += '1 Bluescreen' } else { $parts += ([string]$bsods.Count + ' Bluescreens') } }
    if ($wTotal -gt 0) { $parts += ([string]$wTotal + ' WHEA') }
    $appTotal = 0; foreach ($a in $apps) { $appTotal += [int]$a.count }
    if ($appTotal -eq 1) { $parts += '1 App-Absturz' } elseif ($appTotal -gt 1) { $parts += ([string]$appTotal + ' App-Abstürze') }
    if ($parts.Count -gt 0) { $summary = ($parts -join ' · ') + ' in ' + $days + ' Tagen' }
    $data = [ordered]@{
        days = $days; bsods = $bsods; bsodGroups = $groups
        power = [ordered]@{ count = $lossCount; last = $lossLast }
        whea = [ordered]@{ total = $wTotal; groups = $wg }
        apps = $apps; dumps = $dumps
    }
    return (New-VxDrArea 'crashes' 'Abstürze' $f $data $summary)
}

# ------------------------------------------------------------------ Treiber & Geräte

# NVIDIA's own number from the Windows driver version: 31.0.15.3742 -> 537.42 (last 5 digits).
function Get-VxNvidiaDriverVersion([string]$Version) {
    $digits = ([string]$Version) -replace '[^0-9]', ''
    $parts = ([string]$Version).Split('.')
    if ($parts.Count -lt 4 -or $digits.Length -lt 5) { return '' }
    $tail = ($parts[2] + $parts[3].PadLeft(4, '0'))
    if ($tail.Length -lt 5) { return '' }
    $l5 = $tail.Substring($tail.Length - 5)
    return ([string][int]$l5.Substring(0, 3) + '.' + $l5.Substring(3, 2))
}

function Get-VxDrGpuVendor([string]$Text) {
    $t = ([string]$Text).ToLowerInvariant()
    if ($t -match 'nvidia|geforce|quadro|rtx|gtx') { return 'nvidia' }
    if ($t -match 'amd|radeon|advanced micro') { return 'amd' }
    if ($t -match 'intel|iris|uhd|arc') { return 'intel' }
    return 'other'
}

function Test-VxDrIntegratedGpu([string]$Name) {
    return ([string]$Name -match '(?i)^AMD Radeon\(TM\)( \d+M?)? Graphics$|Radeon\(TM\) Vega|Iris|UHD Graphics|^Intel\(R\) (HD )?Graphics|Microsoft Basic')
}

function Get-VxDrDriverKind($Drv) {
    $cls = ([string](Get-VxProp $Drv 'cls' '')).ToUpperInvariant()
    $name = [string](Get-VxProp $Drv 'name' '')
    if ($cls -eq 'DISPLAY') { return 'gpu' }
    if ($cls -eq 'NET') {
        if ($name -match '(?i)WAN Miniport|Microsoft|Bluetooth|Hyper-V|Virtual|VPN|TAP-|Kernel Debug|Wi-Fi Direct|Loopback') { return '' }
        return 'net'
    }
    if ($cls -eq 'MEDIA') { if ($name -match '(?i)audio|sound') { return 'audio' }; return '' }
    if ($cls -eq 'SYSTEM') { if ($name -match '(?i)chipset|smbus|psp|management engine|serial io|gpio|pci express root|host bridge|lpc controller|i2c|platform security|dynamic tuning|gna|innovation platform') { return 'chipset' } }
    return ''
}

function Get-VxDrDriversArea($Raw, $Data, $Now) {
    $f = New-Object System.Collections.ArrayList
    $dd = $Data.drivers
    $pf = Get-VxDrProbeFinding $Raw 'devices' 'Geräte'
    if ($null -ne $pf) { [void]$f.Add($pf) }
    $pf2 = Get-VxDrProbeFinding $Raw 'drivers' 'Treiber'
    if ($null -ne $pf2) { [void]$f.Add($pf2) }
    # --- devices with a problem code
    $problems = @()
    foreach ($dv in @(Get-VxProp (Get-VxProp $Raw 'devices') 'devices' @())) {
        if ($null -eq $dv) { continue }
        $code = [int](Get-VxProp $dv 'code' 0)
        if ($code -eq 0) { continue }
        if ((Get-VxProp $dv 'present' $true) -eq $false) { continue }
        $t = Get-VxProp $dd.codes ([string]$code)
        if ($null -eq $t) { $t = $dd.unknownCode }
        if ([string]$t.severity -eq 'ignore') { continue }
        $problems += [ordered]@{ name = ([string](Get-VxProp $dv 'name' 'Gerät')).Trim(); cls = [string](Get-VxProp $dv 'cls' ''); code = $code; title = [string]$t.title; text = [string]$t.text; severity = [string]$t.severity }
    }
    $problems = @($problems | Sort-Object @{ Expression = { if ($_.severity -eq 'warn') { 0 } else { 1 } } }, @{ Expression = { $_.name } })
    $pw = @($problems | Where-Object { $_.severity -eq 'warn' })
    $devFix = New-VxDrFix 'open' 'Geräte-Manager öffnen' @{ target = 'devmgmt' }
    if ($pw.Count -gt 0) {
        $title = ('{0} Geräte haben ein Problem' -f $pw.Count)
        if ($pw.Count -eq 1) { $title = 'Ein Gerät hat ein Problem' }
        [void]$f.Add((New-VxDrFinding 'drivers-problem' 'warn' $title ('„{0}“: {1} (Code {2}). {3}' -f $pw[0].name, $pw[0].title, $pw[0].code, $pw[0].text) @($devFix) 70))
    } elseif ($problems.Count -gt 0) {
        [void]$f.Add((New-VxDrFinding 'drivers-info' 'info' ('„{0}“: {1}' -f $problems[0].name, $problems[0].title) $problems[0].text @($devFix) 10))
    }
    # --- drivers: GPU, network, chipset, audio
    $gpus = @(); $drivers = @()
    $age = $dd.ageDays
    foreach ($dr in @(Get-VxProp (Get-VxProp $Raw 'drivers') 'drivers' @())) {
        if ($null -eq $dr) { continue }
        $kind = Get-VxDrDriverKind $dr
        if (-not $kind) { continue }
        $prov = [string](Get-VxProp $dr 'provider' '')
        if ($prov -match '^(?i)Microsoft') { continue }
        $date = Get-VxProp $dr 'date'
        $ageDays = Get-VxDrDays $date $Now
        $name = ([string](Get-VxProp $dr 'name' '')).Trim()
        $ver = [string](Get-VxProp $dr 'version' '')
        if ($kind -eq 'gpu') {
            $vendor = Get-VxDrGpuVendor ($name + ' ' + $prov)
            $nv = ''
            if ($vendor -eq 'nvidia') { $nv = Get-VxNvidiaDriverVersion $ver }
            $link = $null
            $vi = Get-VxProp $dd.vendors $vendor
            if ($null -ne $vi) { $link = [ordered]@{ label = [string]$vi.label; url = [string]$vi.url } }
            $gpus += [ordered]@{ name = $name; vendor = $vendor; version = $ver; vendorVersion = $nv; date = (ConvertTo-VxDrIso $date); ageDays = $ageDays; integrated = (Test-VxDrIntegratedGpu $name); link = $link }
            continue
        }
        $limit = [int](Get-VxProp $age $kind 730)
        $old = ($null -ne $ageDays -and $ageDays -ge $limit)
        $drivers += [ordered]@{ name = $name; kind = $kind; provider = $prov; version = $ver; date = (ConvertTo-VxDrIso $date); ageDays = $ageDays; old = $old }
    }
    $gpus = @($gpus | Sort-Object @{ Expression = { [int][bool]$_.integrated } }, @{ Expression = { $_.name } })
    foreach ($g in @($gpus | Where-Object { -not $_.integrated } | Select-Object -First 1)) {
        if ($null -eq $g.ageDays) { continue }
        $ver = $g.version
        if ($g.vendorVersion) { $ver = $g.vendorVersion }
        $fixes = @()
        if ($null -ne $g.link) { $fixes += (New-VxDrFix 'url' $g.link.label @{ url = $g.link.url }) }
        $fixes += (New-VxDrFix 'steps' 'Sauber neu installieren (DDU)' @{ title = [string]$dd.ddu.name; steps = @($dd.ddu.steps); url = [string]$dd.ddu.url; note = [string]$dd.ddu.note })
        if ($g.ageDays -ge [int]$age.gpuWarn) {
            [void]$f.Add((New-VxDrFinding 'gpu-driver-old' 'warn' ('Grafiktreiber ist {0} alt' -f $(if ($g.ageDays -ge 730) { 'über zwei Jahre' } else { 'über ein Jahr' })) ('{0}: Version {1} vom {2}. Neue Treiber bringen oft mehr FPS in neuen Spielen und beheben Abstürze.' -f $g.name, $ver, (Format-VxDrDate $g.date)) $fixes 55))
        } elseif ($g.ageDays -ge [int]$age.gpuHint) {
            [void]$f.Add((New-VxDrFinding 'gpu-driver-old' 'info' 'Neuer Grafiktreiber verfügbar?' ('{0}: Version {1} vom {2} – schau ab und zu nach einem Update.' -f $g.name, $ver, (Format-VxDrDate $g.date)) $fixes 25))
        }
    }
    $kindName = @{ net = 'Netzwerktreiber'; chipset = 'Chipsatztreiber'; audio = 'Soundtreiber' }
    foreach ($kd in @('chipset', 'net', 'audio')) {
        $old = @($drivers | Where-Object { $_.kind -eq $kd -and $_.old } | Sort-Object { -[int]$_.ageDays })
        if ($old.Count -eq 0) { continue }
        $o = $old[0]
        $vendor = Get-VxDrGpuVendor ($o.provider + ' ' + $o.name)
        $fx = @()
        $vi = Get-VxProp $dd.vendors $vendor
        if ($null -ne $vi -and $kd -eq 'chipset') { $fx += (New-VxDrFix 'url' ([string]$vi.label) @{ url = [string]$vi.url }) }
        $fx += (New-VxDrFix 'steps' 'Wo bekomme ich den Treiber?' @{ title = 'Aktuelle Treiber holen'; steps = @('Auf der Seite deines Mainboard- oder Laptop-Herstellers unter „Support“ dein Modell suchen (das Modell steht im BIOS-Check).', 'Unter „Treiber“ bzw. „Downloads“ den neuesten ' + $kindName[$kd] + ' für Windows 11/10 herunterladen.', 'Installieren und neu starten.') })
        [void]$f.Add((New-VxDrFinding ('driver-old-' + $kd) 'info' ('{0} ist {1} alt' -f $kindName[$kd], (Format-VxDrAgeNom ([int]$o.ageDays))) ('{0}, Version {1} vom {2}. Ein aktueller Treiber vom Hersteller kann Stabilität und Leistung verbessern.' -f $o.name, $o.version, (Format-VxDrDate $o.date)) $fx 20))
    }
    $summary = 'Alle Geräte laufen'
    if ($pw.Count -eq 1) { $summary = 'Ein Gerät mit Problem' } elseif ($pw.Count -gt 1) { $summary = ('{0} Geräte mit Problem' -f $pw.Count) }
    $mainGpu = @($gpus | Where-Object { -not $_.integrated })
    if ($mainGpu.Count -eq 0) { $mainGpu = @($gpus) }
    if ($mainGpu.Count -gt 0) {
        $v = $mainGpu[0].version
        if ($mainGpu[0].vendorVersion) { $v = $mainGpu[0].vendorVersion }
        $summary += (' · Grafiktreiber ' + $v)
    }
    $data = [ordered]@{ problems = $problems; gpus = $gpus; drivers = $drivers; ddu = $dd.ddu }
    return (New-VxDrArea 'drivers' 'Treiber & Geräte' $f $data $summary)
}

# ------------------------------------------------------------------ Start & Laufzeit

function Get-VxDrStartupArea($Raw, $Data, $Now) {
    $f = New-Object System.Collections.ArrayList
    $bt = Get-VxProp $Raw 'boot'
    $pf = Get-VxDrProbeFinding $Raw 'boot' 'Startzeiten'
    if ($null -ne $pf) { [void]$f.Add($pf) }
    $boots = @()
    foreach ($b in @(Get-VxProp $bt 'boots' @())) {
        if ($null -eq $b) { continue }
        $main = [double](Get-VxProp $b 'mainMs' 0)
        if ($main -le 0) { continue }
        $boots += [ordered]@{ time = (ConvertTo-VxDrIso (Get-VxProp $b 'time')); mainSec = [math]::Round($main / 1000, 1); bootSec = [math]::Round([double](Get-VxProp $b 'bootMs' 0) / 1000, 1); postSec = [math]::Round([double](Get-VxProp $b 'postMs' 0) / 1000, 1) }
    }
    $boots = @($boots | Sort-Object { [string]$_.time } -Descending | Select-Object -First 10)
    $avg = $null; $older = $null; $trend = $null
    if ($boots.Count -gt 0) {
        $avg = [math]::Round((@($boots | Select-Object -First 3 | ForEach-Object { $_.mainSec }) | Measure-Object -Average).Average, 1)
        if ($boots.Count -ge 6) {
            $older = [math]::Round((@($boots | Select-Object -Last 3 | ForEach-Object { $_.mainSec }) | Measure-Object -Average).Average, 1)
            if ($older -gt 0) {
                $ratio = $avg / $older
                if ($ratio -ge 1.25) { $trend = 'slower' } elseif ($ratio -le 0.8) { $trend = 'faster' } else { $trend = 'same' }
            }
        }
    }
    # slowest start-up items (events 101-110)
    $kindOf = @{ '101' = 'app'; '102' = 'driver'; '103' = 'service'; '109' = 'device' }
    $slow = @()
    foreach ($g in @(@(Get-VxProp $bt 'slow' @()) | Where-Object { $null -ne $_ } | Group-Object { ([string](Get-VxProp $_ 'friendly' (Get-VxProp $_ 'name' ''))).ToLowerInvariant() })) {
        $items = @($g.Group)
        $max = 0
        foreach ($i in $items) { $dm = [double](Get-VxProp $i 'degradationMs' 0); if ($dm -gt $max) { $max = $dm } }
        $nm = [string](Get-VxProp $items[0] 'friendly' '')
        if (-not $nm) { $nm = [string](Get-VxProp $items[0] 'name' '') }
        $k = $kindOf[[string][int](Get-VxProp $items[0] 'id' 0)]
        if (-not $k) { $k = 'other' }
        $slow += [ordered]@{ name = $nm; file = [string](Get-VxProp $items[0] 'name' ''); kind = $k; count = $items.Count; maxSec = [math]::Round($max / 1000, 1) }
    }
    $slow = @($slow | Sort-Object { -[double]$_.maxSec } | Select-Object -First 6)
    $appsFix = New-VxDrFix 'page' 'Autostart aufräumen' @{ page = 'apps'; opts = @{ tab = 'startup' } }
    if ($null -ne $avg) {
        $culprit = ''
        if ($slow.Count -gt 0 -and $slow[0].maxSec -ge 5) { $culprit = (' Am meisten bremst „{0}“ (bis zu {1}).' -f $slow[0].name, (Format-VxDrSec ($slow[0].maxSec * 1000))) }
        if ($avg -gt 60) {
            [void]$f.Add((New-VxDrFinding 'boot-slow' 'warn' ('Start dauert über eine Minute ({0})' -f (Format-VxDrSec ($avg * 1000))) ('So lange braucht Windows im Schnitt bis zum Desktop. Mit einer SSD sind 15–30 s normal.' + $culprit) @($appsFix) 50))
        } elseif ($avg -gt 40) {
            [void]$f.Add((New-VxDrFinding 'boot-slow' 'info' ('Start dauert {0}' -f (Format-VxDrSec ($avg * 1000))) ('Mit einer SSD sind 15–30 s bis zum Desktop normal.' + $culprit) @($appsFix) 20))
        }
        if ($trend -eq 'slower') {
            $sev = 'info'
            if ($avg -gt 40) { $sev = 'warn' }
            [void]$f.Add((New-VxDrFinding 'boot-trend' $sev 'Dein PC startet immer langsamer' ('Vor einigen Wochen {0}, jetzt {1} bis zum Desktop. Meist kommen neue Autostart-Programme oder Dienste dazu.' -f (Format-VxDrSec ($older * 1000)), (Format-VxDrSec ($avg * 1000))) @($appsFix) 49))
        }
    }
    # pending reboot
    $pd = Get-VxProp $Raw 'pending'
    $cbs = [bool](Get-VxProp $pd 'cbs' $false); $wu = [bool](Get-VxProp $pd 'wu' $false); $fr = [bool](Get-VxProp $pd 'fileRename' $false)
    $fast = Get-VxProp $pd 'fastStartup'
    if ($cbs -or $wu) {
        [void]$f.Add((New-VxDrFinding 'pending-reboot' 'warn' 'Windows wartet auf einen Neustart' 'Ein Update wird erst nach dem Neustart fertig installiert. Bis dahin installiert Windows keine weiteren Updates und manches läuft langsamer.' @(
            (New-VxDrFix 'reboot' 'Jetzt neu starten')
        ) 52))
    } elseif ($fr) {
        [void]$f.Add((New-VxDrFinding 'pending-files' 'info' 'Ein Programm wartet auf einen Neustart' 'Ein Installer möchte beim nächsten Start Dateien ersetzen. Starte bei Gelegenheit neu.' @() 15))
    }
    # Energieplan (VELOX 4.2): the Windows power saver limits the processor - pointless on a desktop PC
    $pw = Get-VxProp $Raw 'power'
    $pwGuid = ([string](Get-VxProp $pw 'guid' '')).ToLowerInvariant()
    if ($pwGuid -eq 'a1841308-3541-4fab-bc81-f71556f20b4a' -and [string](Get-VxProp $Raw 'formFactor' 'desktop') -ne 'laptop') {
        [void]$f.Add((New-VxDrFinding 'power-saver' 'warn' 'Der Energiesparmodus drosselt deinen PC' 'Der Energieplan „Energiesparmodus“ hält den Prozessor klein – Spiele ruckeln und alles fühlt sich zäh an. Bei einem Desktop-PC bringt er nichts. Der Plan „Ausbalanciert“ spart im Leerlauf trotzdem Strom.' @() 47))
    }
    # uptime
    $os = Get-VxProp $Raw 'os'
    $lastBoot = ConvertTo-VxDrIso (Get-VxProp $os 'lastBoot')
    $upH = $null
    if ($lastBoot) { $lb = ConvertTo-VxDrDate $lastBoot; $nw = ConvertTo-VxDrDate $Now; if ($null -ne $lb -and $null -ne $nw) { $upH = [math]::Round(($nw - $lb).TotalHours, 1) } }
    if ($null -ne $upH -and $upH -ge 168) {
        $d = [int][math]::Floor($upH / 24)
        $txt = ('Seit {0} Tagen kein echter Neustart. Ein Neustart räumt den Arbeitsspeicher auf und beendet hängende Hintergrundprozesse.' -f $d)
        $fx = @()
        if ($fast -eq $true) { $txt += ' Wichtig: Mit „Schnellstart“ ist Herunterfahren kein echter Neustart – nimm „Neu starten“ oder schalte den Schnellstart aus.'; $fx += (New-VxDrFix 'tweak' 'Schnellstart ausschalten' @{ id = 'power.fast-startup-off' }) }
        [void]$f.Add((New-VxDrFinding 'uptime' 'info' ('{0} Tage ohne Neustart' -f $d) $txt $fx 25))
    }
    $sc = Get-VxProp $Raw 'startupCount'
    if ($null -ne $sc) {
        if ([int]$sc -ge 15) { [void]$f.Add((New-VxDrFinding 'startup-many' 'warn' ('{0} Programme starten mit Windows' -f [int]$sc) 'Jedes davon kostet Startzeit und läuft im Hintergrund mit. Schalte ab, was du nicht sofort nach dem Start brauchst.' @($appsFix) 35)) }
        elseif ([int]$sc -ge 10) { [void]$f.Add((New-VxDrFinding 'startup-many' 'info' ('{0} Programme starten mit Windows' -f [int]$sc) 'Prüf ab und zu, ob du alle davon direkt nach dem Start brauchst.' @($appsFix) 12)) }
    }
    $summary = 'Keine Startzeiten gelesen'
    if ($null -ne $avg) { $summary = ('Start im Schnitt ' + (Format-VxDrSec ($avg * 1000))) }
    if ($cbs -or $wu) { $summary += ' · Neustart ausstehend' }
    elseif ($null -ne $upH) { $summary += (' · läuft seit ' + $(if ($upH -ge 48) { [string][int][math]::Floor($upH / 24) + ' Tagen' } else { [string][int][math]::Round($upH) + ' h' })) }
    $data = [ordered]@{
        boots = $boots; avgSec = $avg; olderSec = $older; trend = $trend; slow = $slow
        uptimeHours = $upH; lastBoot = $lastBoot; fastStartup = $fast
        pending = [ordered]@{ cbs = $cbs; wu = $wu; files = $fr; any = ($cbs -or $wu) }
        startupCount = $sc
        power = $(if ($null -ne $pw) { [ordered]@{ guid = $pwGuid; name = [string](Get-VxProp $pw 'name' '') } } else { $null })
    }
    $area = New-VxDrArea 'startup' 'Start & Laufzeit' $f $data $summary
    if ($boots.Count -eq 0 -and $null -eq $upH -and $area.grade -eq 'good') { $area.grade = 'unknown' }
    return $area
}

# ------------------------------------------------------------------ Windows & Sicherheit

# Support end of this Windows from data/doctor/windows.json.
function Get-VxWindowsSupport($Os, $Data, $Now) {
    $build = [int](Get-VxProp $Os 'build' 0)
    $edition = [string](Get-VxProp $Os 'edition' '')
    $kind = 'home'
    if ($edition -match '(?i)EnterpriseS|IoTEnterpriseS|LTSC') { $kind = 'ltsc' }
    elseif ($edition -match '(?i)^(Enterprise|Education|IoTEnterprise|ServerRdsh)') { $kind = 'business' }
    $wd = $Data.windows
    $v = $null
    foreach ($x in @($wd.versions)) { if ([int]$x.build -eq $build) { $v = $x; break } }
    $caption = ([string](Get-VxProp $Os 'caption' 'Windows')) -replace '^Microsoft\s+', ''
    if ($build -ge 22000) { $caption = $caption -replace 'Windows 10', 'Windows 11' }
    $res = [ordered]@{ name = $caption; version = [string](Get-VxProp $Os 'displayVersion' ''); build = $build; ubr = [int](Get-VxProp $Os 'ubr' 0); edition = $edition; end = $null; kind = $kind; supported = $null; daysLeft = $null; esu = $null; known = ($null -ne $v); newer = $false }
    if ($null -eq $v) {
        $max = 0
        foreach ($x in @($wd.versions)) { if ([int]$x.build -gt $max) { $max = [int]$x.build } }
        if ($build -gt $max) { $res.newer = $true; $res.supported = $true }
        elseif ($build -gt 0) { $res.supported = $false }
        return $res
    }
    $end = [string]$v.home
    if ($kind -eq 'business') { $end = [string]$v.business }
    if ($kind -eq 'ltsc' -and (Test-VxProp $v 'ltsc')) { $end = [string]$v.ltsc }
    $res.name = [string]$v.name
    $res.end = $end
    $res.daysLeft = Get-VxDrDays $Now ($end + 'T23:59:59')
    $res.supported = ($res.daysLeft -ge 0)
    if (Test-VxProp $v 'esu') { $res.esu = [string]$v.esu }
    return $res
}

function New-VxDrCheck([string]$Id, [string]$Label, [string]$State, [string]$Value, [string]$Detail, $Fixes = @()) {
    return [ordered]@{ id = $Id; label = $Label; state = $State; value = $Value; detail = $Detail; fixes = @(@($Fixes) | Where-Object { $null -ne $_ }) }
}

function Get-VxDrSecurityArea($Raw, $Data, $Bios, $Now) {
    $f = New-Object System.Collections.ArrayList
    $checks = @()
    $isLaptop = ([string](Get-VxProp $Raw 'formFactor' 'desktop') -eq 'laptop')
    # --- Windows version
    $ws = Get-VxWindowsSupport (Get-VxProp $Raw 'os') $Data $Now
    $wuFix = New-VxDrFix 'open' 'Windows Update öffnen' @{ target = 'ms-settings:windowsupdate' }
    $verText = ('{0} (Build {1}.{2})' -f $ws.name, $ws.build, $ws.ubr)
    if ($ws.newer) {
        $checks += (New-VxDrCheck 'windows' 'Windows-Version' 'ok' $verText 'Neuer als alle Versionen, die VELOX kennt – das passt.')
    } elseif ($null -eq $ws.supported) {
        $checks += (New-VxDrCheck 'windows' 'Windows-Version' 'unknown' 'Unbekannt' 'Die Windows-Version ließ sich nicht lesen.')
    } elseif (-not $ws.supported) {
        $since = ''
        if ($ws.end) { $since = (' seit dem ' + (Format-VxDrDate $ws.end)) }
        $txt = ('{0} bekommt{1} keine Sicherheitsupdates mehr. Lücken bleiben offen – auch Anti-Cheat und manche Spiele verlangen eine aktuelle Version.' -f $ws.name, $since)
        if ($ws.build -ge 22000) { $txt += ' Das Update auf die neue Version ist kostenlos: Windows Update → „Auf die neueste Version aktualisieren“.' }
        else { $txt += ' Prüf unter Windows Update, ob dein PC Windows 11 bekommen kann (kostenlos).' }
        if ($ws.esu) { $txt += (' Auch die bezahlten Extra-Updates (ESU) für Privatleute endeten am ' + (Format-VxDrDate $ws.esu) + '.') }
        $fx = @($wuFix)
        if ($ws.build -lt 22000) { $fx += (New-VxDrFix 'url' 'Infos zu Windows 11' @{ url = [string]$Data.windows.upgradeUrl }) }
        $checks += (New-VxDrCheck 'windows' 'Windows-Version' 'bad' $verText $txt $fx)
        [void]$f.Add((New-VxDrFinding 'win-unsupported' 'bad' ('{0} bekommt keine Updates mehr' -f $ws.name) $txt $fx 82))
    } else {
        $left = [int]$ws.daysLeft
        if ($left -le 90) {
            $txt = ('Noch {0} Tage Sicherheitsupdates (bis {1}). Installier rechtzeitig die neue Windows-Version – kostenlos über Windows Update.' -f $left, (Format-VxDrDate $ws.end))
            $checks += (New-VxDrCheck 'windows' 'Windows-Version' 'warn' $verText $txt @($wuFix))
            [void]$f.Add((New-VxDrFinding 'win-ending' 'warn' ('{0}: Support endet bald' -f $ws.name) $txt @($wuFix) 60))
        } else {
            $checks += (New-VxDrCheck 'windows' 'Windows-Version' 'ok' $verText ('Bekommt Sicherheitsupdates bis ' + (Format-VxDrDate $ws.end) + '.'))
        }
    }
    # --- Updates
    $up = Get-VxProp $Raw 'updates'
    $last = Get-VxProp $up 'lastInstall'
    $age = Get-VxDrDays $last $Now
    if ($null -eq $age) {
        $checks += (New-VxDrCheck 'updates' 'Windows-Updates' 'unknown' 'Unbekannt' 'Wann zuletzt Updates installiert wurden, ließ sich nicht lesen.' @($wuFix))
    } elseif ($age -gt 90) {
        $txt = ('Das letzte Update wurde vor {0} installiert ({1}). Windows bringt jeden Monat Sicherheits-Updates – irgendetwas blockiert sie.' -f (Format-VxDrAge $age), (Format-VxDrDate $last))
        $checks += (New-VxDrCheck 'updates' 'Windows-Updates' 'bad' ('zuletzt ' + (Format-VxDrDate $last)) $txt @($wuFix))
        [void]$f.Add((New-VxDrFinding 'updates-old' 'bad' 'Seit Monaten keine Windows-Updates' $txt @($wuFix, (New-VxDrFix 'page' 'Update-Reparatur (DISM)' @{ page = 'cleanup' })) 80))
    } elseif ($age -gt 45) {
        $txt = ('Das letzte Update ist {0} her ({1}). Schau unter Windows Update nach.' -f (Format-VxDrAge $age), (Format-VxDrDate $last))
        $checks += (New-VxDrCheck 'updates' 'Windows-Updates' 'warn' ('zuletzt ' + (Format-VxDrDate $last)) $txt @($wuFix))
        [void]$f.Add((New-VxDrFinding 'updates-old' 'warn' 'Länger keine Windows-Updates' $txt @($wuFix) 70))
    } else {
        $checks += (New-VxDrCheck 'updates' 'Windows-Updates' 'ok' ('zuletzt ' + (Format-VxDrDate $last)) 'Updates kommen regelmäßig an.')
    }
    # --- Antivirus
    $df = Get-VxProp $Raw 'defender'
    $secFix = New-VxDrFix 'open' 'Windows-Sicherheit öffnen' @{ target = 'ms-settings:windowsdefender' }
    $avs = @(@(Get-VxProp $df 'avProducts' @()) | Where-Object { $null -ne $_ })
    $third = @($avs | Where-Object { -not [bool](Get-VxProp $_ 'defender' $false) -and [bool](Get-VxProp $_ 'enabled' $false) })
    $rt = Get-VxProp $df 'realTime'
    # Defender in passive mode = another virus scanner has taken over (even when SecurityCenter2 could not name it): never "no protection"
    $passiveDef = ($third.Count -eq 0 -and ([string](Get-VxProp $df 'mode' '') -match '(?i)passive|EDR'))
    if ($passiveDef) {
        $checks += (New-VxDrCheck 'antivirus' 'Virenschutz' 'ok' 'anderer Virenscanner' 'Der Windows Defender ruht (passiver Modus), ein anderer Virenscanner schützt den PC.')
    } elseif ($third.Count -gt 0) {
        $p = $third[0]
        if ([bool](Get-VxProp $p 'upToDate' $true)) { $checks += (New-VxDrCheck 'antivirus' 'Virenschutz' 'ok' ([string]$p.name) ('„' + [string]$p.name + '“ schützt den PC (der Windows Defender ruht dann).')) }
        else {
            $txt = ('„' + [string]$p.name + '“ ist aktiv, aber nicht aktuell. Ein veralteter Virenscanner erkennt neue Schädlinge nicht.')
            $checks += (New-VxDrCheck 'antivirus' 'Virenschutz' 'warn' ([string]$p.name) $txt)
            [void]$f.Add((New-VxDrFinding 'sec-av-outdated' 'warn' 'Virenscanner ist nicht aktuell' $txt @() 72))
        }
    } elseif ($null -eq $df -or $null -eq $rt) {
        $checks += (New-VxDrCheck 'antivirus' 'Virenschutz' 'unknown' 'Unbekannt' 'Der Status des Virenschutzes ließ sich nicht lesen.' @($secFix))
    } elseif (-not [bool]$rt -or -not [bool](Get-VxProp $df 'antivirusEnabled' $true)) {
        $txt = 'Der Echtzeitschutz von Windows Defender ist aus und kein anderer Virenscanner ist aktiv. Schalte ihn in der Windows-Sicherheit wieder ein – fürs Spielen musst du ihn nicht abschalten.'
        $checks += (New-VxDrCheck 'antivirus' 'Virenschutz' 'bad' 'Echtzeitschutz aus' $txt @($secFix))
        [void]$f.Add((New-VxDrFinding 'sec-av-off' 'bad' 'Kein Virenschutz aktiv' $txt @($secFix) 86))
    } else {
        $sig = Get-VxProp $df 'signatureAgeDays'
        if ($null -ne $sig -and [int]$sig -gt 7) {
            $txt = ('Die Virendefinitionen sind {0} Tage alt. Normal ist täglich ein Update – oft hängt dann auch Windows Update.' -f [int]$sig)
            $checks += (New-VxDrCheck 'antivirus' 'Virenschutz' 'warn' ('Defender, Definitionen ' + [int]$sig + ' Tage alt') $txt @($secFix, $wuFix))
            [void]$f.Add((New-VxDrFinding 'sec-signatures' 'warn' 'Virendefinitionen sind veraltet' $txt @($secFix, $wuFix) 64))
        } else {
            $checks += (New-VxDrCheck 'antivirus' 'Virenschutz' 'ok' 'Windows Defender aktiv' 'Echtzeitschutz an, Definitionen aktuell.')
        }
        if ((Get-VxProp $df 'tamper') -eq $false) {
            [void]$f.Add((New-VxDrFinding 'sec-tamper' 'info' 'Manipulationsschutz ist aus' 'Der Manipulationsschutz verhindert, dass Schadsoftware (oder ein Tuning-Tool) den Defender heimlich abschaltet. Du findest ihn in der Windows-Sicherheit unter „Viren- & Bedrohungsschutz“.' @($secFix) 18))
        }
    }
    # --- Firewall
    $sec = Get-VxProp $Raw 'security'
    $fw = Get-VxProp $sec 'firewall'
    if ($null -eq $fw) {
        $checks += (New-VxDrCheck 'firewall' 'Firewall' 'unknown' 'Unbekannt' 'Der Firewall-Status ließ sich nicht lesen.')
    } else {
        $off = @(); $offText = @()
        if ((Get-VxProp $fw 'public') -eq $false) { $off += 'öffentlich'; $offText += 'öffentliche Netzwerke' }
        if ((Get-VxProp $fw 'private') -eq $false) { $off += 'privat'; $offText += 'private Netzwerke' }
        if ((Get-VxProp $fw 'domain') -eq $false) { $off += 'Domäne'; $offText += 'Firmennetzwerke (Domäne)' }
        $fwThird = @(@(Get-VxProp $sec 'firewallProducts' @()) | Where-Object { $null -ne $_ -and -not [bool](Get-VxProp $_ 'defender' $false) -and [bool](Get-VxProp $_ 'enabled' $false) })
        if ($off.Count -eq 0) { $checks += (New-VxDrCheck 'firewall' 'Firewall' 'ok' 'an' 'Für alle Netzwerke eingeschaltet.') }
        elseif ($fwThird.Count -gt 0 -or $third.Count -gt 0 -or $passiveDef) {
            # a third-party security suite switches the Windows firewall off on purpose and brings its own: no warning, no repair (finding id without a fix entry)
            $who = 'Dein Sicherheitsprogramm'
            if ($fwThird.Count -gt 0) { $who = '„' + [string]$fwThird[0].name + '“' } elseif ($third.Count -gt 0) { $who = '„' + [string]$third[0].name + '“' }
            $txt = ('Die Windows-Firewall ist aus, weil {0} eine eigene Firewall mitbringt. Das ist normal – schalte die Windows-Firewall nicht zusätzlich ein.' -f $who)
            $checks += (New-VxDrCheck 'firewall' 'Firewall' 'ok' 'von deinem Sicherheitsprogramm' $txt)
            [void]$f.Add((New-VxDrFinding 'sec-firewall-third' 'info' 'Firewall kommt von deinem Sicherheitsprogramm' $txt @() 1))
        }
        else {
            $sev = 'warn'
            if ($off -contains 'öffentlich') { $sev = 'bad' }
            $txt = ('Die Windows-Firewall ist für {0} aus. Sie kostet keine FPS und schützt dich vor Angriffen aus dem Netz – schalte sie wieder ein.' -f ($offText -join ' und '))
            $checks += (New-VxDrCheck 'firewall' 'Firewall' $sev ('aus: ' + ($off -join ', ')) $txt @($secFix))
            [void]$f.Add((New-VxDrFinding 'sec-firewall' $sev 'Firewall ist teilweise aus' $txt @($secFix) 78))
        }
    }
    # --- UAC
    $uac = Get-VxProp $sec 'uac'
    $uacFix = New-VxDrFix 'open' 'Benutzerkontensteuerung öffnen' @{ target = 'uac' }
    if ($null -eq $uac -or $null -eq (Get-VxProp $uac 'lua')) {
        $checks += (New-VxDrCheck 'uac' 'Benutzerkontensteuerung (UAC)' 'unknown' 'Unbekannt' 'Ließ sich nicht lesen.')
    } elseif ([int](Get-VxProp $uac 'lua') -eq 0) {
        $txt = 'Die Benutzerkontensteuerung ist komplett aus. Dann läuft jedes Programm mit vollen Rechten – auch Schadsoftware. Viele Spiele und Apps aus dem Store brauchen sie außerdem.'
        $checks += (New-VxDrCheck 'uac' 'Benutzerkontensteuerung (UAC)' 'bad' 'aus' $txt @($uacFix))
        [void]$f.Add((New-VxDrFinding 'sec-uac' 'bad' 'Benutzerkontensteuerung ist aus' $txt @($uacFix) 74))
    } elseif ($null -ne (Get-VxProp $uac 'consentAdmin') -and [int](Get-VxProp $uac 'consentAdmin') -eq 0) {
        $txt = 'Die Benutzerkontensteuerung fragt nie nach. Programme bekommen Adminrechte, ohne dass du es merkst. Stell den Regler wieder auf die zweite Stufe von oben.'
        $checks += (New-VxDrCheck 'uac' 'Benutzerkontensteuerung (UAC)' 'warn' 'fragt nie nach' $txt @($uacFix))
        [void]$f.Add((New-VxDrFinding 'sec-uac' 'warn' 'Benutzerkontensteuerung fragt nie nach' $txt @($uacFix) 62))
    } else { $checks += (New-VxDrCheck 'uac' 'Benutzerkontensteuerung (UAC)' 'ok' 'an' 'Fragt nach, bevor ein Programm Adminrechte bekommt.') }
    # --- SmartScreen
    $ss = Get-VxProp $sec 'smartScreen'
    $ssOff = ([string](Get-VxProp $ss 'explorer' '') -eq 'Off') -or ((Get-VxProp $ss 'policy') -eq 0)
    if ($ssOff) {
        $txt = 'SmartScreen warnt vor bekannten Schadprogrammen und gefälschten Downloads (z. B. „Cheats“ oder „FPS-Booster“ mit Virus). Es kostet keine Leistung.'
        $checks += (New-VxDrCheck 'smartscreen' 'SmartScreen' 'warn' 'aus' $txt @($secFix))
        [void]$f.Add((New-VxDrFinding 'sec-smartscreen' 'warn' 'SmartScreen ist aus' $txt @($secFix) 45))
    } else { $checks += (New-VxDrCheck 'smartscreen' 'SmartScreen' 'ok' 'an' 'Warnt vor bekannten Schadprogrammen.') }
    # --- Uhrzeit-Abgleich (VELOX 4.2): a clock that has not been synchronised for weeks breaks certificates, log-ins and game servers
    $tm = Get-VxProp $Raw 'time'
    $tmLast = Get-VxProp $tm 'lastSync'
    $tmAge = $null
    if ($null -ne $tmLast) { $tmAge = Get-VxDrDays $tmLast $Now }
    if ($null -ne $tmAge -and $tmAge -gt 14) {
        $sev = 'info'
        if ($tmAge -gt 30) { $sev = 'warn' }
        [void]$f.Add((New-VxDrFinding 'time-stale' $sev 'Die Windows-Uhr wurde lange nicht abgeglichen' ('Der letzte Abgleich mit dem Zeitserver war vor {0} ({1}). Geht die Uhr falsch, scheitern Zertifikate, Anmeldungen und manche Spielserver.' -f (Format-VxDrAge $tmAge), (Format-VxDrDate $tmLast)) @() $(if ($sev -eq 'warn') { 52 } else { 22 })))
    }
    # --- Secure Boot / TPM / BitLocker from the BIOS-Optimierer (core/Bios.ps1)
    $biosFix = New-VxDrFix 'page' 'BIOS-Check öffnen' @{ page = 'bios' }
    $sb = [string](Get-VxProp (Get-VxProp $Bios 'firmware') 'secureBoot' 'unknown')
    $games = @(@(Get-VxProp $Bios 'games' @()) | Where-Object { @($_.needs) -contains 'secureBoot' } | ForEach-Object { [string]$_.name })
    if ($sb -eq 'on') { $checks += (New-VxDrCheck 'secureboot' 'Secure Boot' 'ok' 'an' 'Schützt den Start vor Schadsoftware – Valorant, Battlefield 6 und Co. verlangen es.') }
    elseif ($sb -eq 'off') {
        $txt = 'Secure Boot ist aus. Es schützt den Windows-Start vor Schadsoftware, und Spiele mit Anti-Cheat wie Valorant oder Battlefield 6 starten ohne nicht. Einschalten geht im BIOS – der BIOS-Check zeigt wie.'
        $sev = 'info'
        if ($games.Count -gt 0) { $sev = 'warn'; $txt += (' Bei dir installiert: ' + ($games -join ', ') + '.') }
        $checks += (New-VxDrCheck 'secureboot' 'Secure Boot' $sev 'aus' $txt @($biosFix))
        [void]$f.Add((New-VxDrFinding 'sec-secureboot' $sev 'Secure Boot ist aus' $txt @($biosFix) 40))
    } else { $checks += (New-VxDrCheck 'secureboot' 'Secure Boot' 'unknown' 'unbekannt' 'Ließ sich nicht lesen.' @($biosFix)) }
    $tpm = Get-VxProp $Bios 'tpm'
    $ts = [string](Get-VxProp $tpm 'state' 'unknown')
    if ($ts -eq 'on') { $checks += (New-VxDrCheck 'tpm' 'TPM' 'ok' ('TPM ' + [string](Get-VxProp $tpm 'version' '2.0')) 'Vorhanden und aktiv.') }
    elseif ($ts -eq 'off' -or $ts -eq 'old') { $checks += (New-VxDrCheck 'tpm' 'TPM' 'warn' $(if ($ts -eq 'old') { 'TPM ' + [string](Get-VxProp $tpm 'version' '') } else { 'aus' }) 'Windows 11 und manche Anti-Cheats brauchen TPM 2.0. Bei fast allen PCs ab 2017 lässt es sich im BIOS einschalten.' @($biosFix)) }
    else { $checks += (New-VxDrCheck 'tpm' 'TPM' 'unknown' 'unbekannt' 'Den TPM-Status liefert Windows nur mit Adminrechten.') }
    $bl = [string](Get-VxProp (Get-VxProp $Bios 'bitlocker') 'state' 'unknown')
    if ($bl -eq 'on') { $checks += (New-VxDrCheck 'bitlocker' 'BitLocker' 'ok' 'an' 'Laufwerk C: ist verschlüsselt. Bewahre den Wiederherstellungsschlüssel gut auf (aka.ms/myrecoverykey).') }
    elseif ($bl -eq 'suspended') {
        $txt = 'BitLocker ist pausiert: Das Laufwerk ist verschlüsselt, der Schlüssel liegt aber offen. Das passiert bei BIOS-Updates – danach sollte der Schutz von selbst weiterlaufen.'
        $fx = @((New-VxDrFix 'steps' 'Schutz fortsetzen' @{ title = 'BitLocker-Schutz fortsetzen'; steps = @('Windows-Taste drücken, „BitLocker verwalten“ eingeben und öffnen.', 'Bei Laufwerk C: auf „Schutz fortsetzen“ klicken.') }))
        $checks += (New-VxDrCheck 'bitlocker' 'BitLocker' 'warn' 'pausiert' $txt $fx)
        [void]$f.Add((New-VxDrFinding 'sec-bitlocker-paused' 'warn' 'BitLocker-Schutz ist pausiert' $txt $fx 66))
    } elseif ($bl -eq 'off') {
        $txt = 'Laufwerk C: ist nicht verschlüsselt. Für einen Gaming-PC zu Hause ist das okay.'
        if ($isLaptop) { $txt = 'Laufwerk C: ist nicht verschlüsselt. Bei einem Laptop, der verloren gehen kann, lohnt sich die Geräteverschlüsselung (Einstellungen → Datenschutz und Sicherheit).' }
        $checks += (New-VxDrCheck 'bitlocker' 'BitLocker' 'info' 'aus' $txt)
    } else { $checks += (New-VxDrCheck 'bitlocker' 'BitLocker' 'unknown' 'unbekannt' 'Den BitLocker-Status liefert Windows nur mit Adminrechten.') }
    $okN = @($checks | Where-Object { $_.state -eq 'ok' }).Count
    $summary = ('{0} von {1} Punkten in Ordnung' -f $okN, $checks.Count)
    $data = [ordered]@{ windows = $ws; checks = $checks }
    return (New-VxDrArea 'security' 'Windows & Sicherheit' $f $data $summary)
}

# ------------------------------------------------------------------ Akku

# ISO 8601 duration (PT3H48M12S) -> seconds, $null when unreadable.
function ConvertFrom-VxIsoDuration([string]$Text) {
    $m = [regex]::Match([string]$Text, '^P(?:(\d+)D)?T?(?:(\d+)H)?(?:(\d+)M)?(?:(\d+(?:\.\d+)?)S)?$')
    if (-not $m.Success -or $Text -eq 'P' -or $Text -eq 'PT') { return $null }
    $s = 0.0
    if ($m.Groups[1].Success) { $s += [double]$m.Groups[1].Value * 86400 }
    if ($m.Groups[2].Success) { $s += [double]$m.Groups[2].Value * 3600 }
    if ($m.Groups[3].Success) { $s += [double]$m.Groups[3].Value * 60 }
    if ($m.Groups[4].Success) { $s += [double]::Parse($m.Groups[4].Value, [Globalization.CultureInfo]::InvariantCulture) }
    return [int]$s
}

# powercfg /batteryreport /xml -> only what the Akku page needs. Computer name, serial numbers and
# the usage history of the report are never taken over.
function ConvertFrom-VxBatteryReport([string]$Xml) {
    $out = [ordered]@{ batteries = @(); runtimeSec = $null; runtimeDesignSec = $null; history = @() }
    if ([string]::IsNullOrWhiteSpace($Xml)) { return $out }
    $doc = New-Object System.Xml.XmlDocument
    $doc.XmlResolver = $null
    $doc.LoadXml($Xml)
    $int = {
        param($n, [string]$name)
        $c = $n.SelectSingleNode("*[local-name()='" + $name + "']")
        if ($null -eq $c) { return $null }
        $v = 0L
        if ([long]::TryParse(([string]$c.InnerText).Trim(), [ref]$v)) { return $v }
        return $null
    }
    foreach ($b in @($doc.SelectNodes("//*[local-name()='Batteries']/*[local-name()='Battery']"))) {
        $design = & $int $b 'DesignCapacity'
        $full = & $int $b 'FullChargeCapacity'
        $cycles = & $int $b 'CycleCount'
        $relative = ((& $int $b 'RelativeCapacity') -eq 1)
        $chem = ''
        $cn = $b.SelectSingleNode("*[local-name()='Chemistry']")
        if ($null -ne $cn) { $chem = ([string]$cn.InnerText).Trim() }
        $wear = $null
        if ($null -ne $design -and $design -gt 0 -and $null -ne $full) { $wear = [math]::Round([math]::Max(0, (1 - $full / $design) * 100), 1) }
        if ($null -ne $cycles -and $cycles -le 0) { $cycles = $null }
        $out.batteries += [ordered]@{ chemistry = $chem; designMWh = $design; fullMWh = $full; relative = $relative; wearPct = $wear; cycles = $cycles }
    }
    $rt = $doc.SelectSingleNode("//*[local-name()='RuntimeEstimates']/*[local-name()='FullChargeCapacity']/*[local-name()='ActiveRuntime']")
    if ($null -ne $rt) { $out.runtimeSec = ConvertFrom-VxIsoDuration ([string]$rt.InnerText).Trim() }
    $rd = $doc.SelectSingleNode("//*[local-name()='RuntimeEstimates']/*[local-name()='FullChargeCapacity']/*[local-name()='ActiveRuntimeAtDesignCapacity']")
    if ($null -ne $rd) { $out.runtimeDesignSec = ConvertFrom-VxIsoDuration ([string]$rd.InnerText).Trim() }
    foreach ($h in @($doc.SelectNodes("//*[local-name()='History']/*[local-name()='HistoryEntry']"))) {
        $fc = 0L; $dc = 0L
        if (-not [long]::TryParse([string]$h.GetAttribute('FullChargeCapacity'), [ref]$fc) -or -not [long]::TryParse([string]$h.GetAttribute('DesignCapacity'), [ref]$dc) -or $dc -le 0) { continue }
        $date = [string]$h.GetAttribute('LocalStartDate')
        if (-not $date) { $date = [string]$h.GetAttribute('StartDate') }
        $out.history += [ordered]@{ date = (ConvertTo-VxDrIso $date); fullMWh = $fc; designMWh = $dc }
    }
    if (@($out.history).Count -gt 24) { $out.history = @($out.history | Select-Object -Last 24) }
    return $out
}

function Get-VxDrBatteryArea($Raw) {
    $f = New-Object System.Collections.ArrayList
    $bat = Get-VxProp $Raw 'battery'
    $ff = [string](Get-VxProp $Raw 'formFactor' 'desktop')
    $present = [bool](Get-VxProp $bat 'present' $false)
    if (-not $present -or $ff -ne 'laptop') {
        $sum = 'Kein Akku – Desktop-PC'
        if ($ff -eq 'laptop') { $sum = 'Kein Akku gefunden' }
        return (New-VxDrArea 'battery' 'Akku' @() ([ordered]@{ present = $false; formFactor = $ff }) $sum 'na')
    }
    $pf = Get-VxDrProbeFinding $Raw 'battery' 'Akkubericht'
    if ($null -ne $pf) { [void]$f.Add($pf) }
    $rep = Get-VxProp $bat 'report'
    if ($null -eq $rep) {
        try { $rep = ConvertFrom-VxBatteryReport ([string](Get-VxProp $bat 'xml' '')) } catch { $rep = $null; [void]$f.Add((New-VxDrFinding 'battery-unreadable' 'info' 'Akkubericht nicht lesbar' 'Windows hat einen Akkubericht geliefert, den VELOX nicht lesen konnte.' @() 5)) }
    }
    $b0 = $null
    if ($null -ne $rep -and @($rep.batteries).Count -gt 0) { $b0 = $rep.batteries[0] }
    $summary = 'Akku-Werte nicht lesbar'
    $energyFix = New-VxDrFix 'open' 'Energie & Akku öffnen' @{ target = 'ms-settings:batterysaver' }
    $careFix = New-VxDrFix 'steps' 'Akku schonen' @{ title = 'So hält der Akku länger'; steps = @('Lade-Limit einschalten, wenn dein Laptop es kann (z. B. Lenovo Vantage „Akku-Schutz“, ASUS Armoury Crate „Akkupflege“, MSI Center „Akku-Gesundheit“): Laden bis 80 % statt 100 %.', 'Beim Zocken am Netzteil bleiben ist okay – Hitze schadet dem Akku mehr als Ladezyklen.', 'Den Laptop nicht dauerhaft auf weicher Unterlage betreiben, die Lüfter brauchen Luft.') }
    if ($null -ne $b0 -and $null -ne $b0.wearPct) {
        $w = [double]$b0.wearPct
        $unit = 'Wh'
        $design = [double]$b0.designMWh / 1000; $full = [double]$b0.fullMWh / 1000
        $cyc = ''
        if ($null -ne $b0.cycles) { $cyc = (' (' + [string]$b0.cycles + ' Ladezyklen)') }
        $detail = ('Statt {0} {2} fasst er noch {1} {2}{3}.' -f (Format-VxNumber $design 0), (Format-VxNumber $full 0), $unit, $cyc)
        if ($w -ge 40) {
            [void]$f.Add((New-VxDrFinding 'battery-worn' 'bad' ('Akku hat {0} % Kapazität verloren' -f (Format-VxNumber $w 0)) ($detail + ' Die Laufzeit ist deutlich kürzer – ein Tausch lohnt sich jetzt. Ersatz gibt es beim Hersteller oder Fachhändler.') @($careFix, $energyFix) 60))
        } elseif ($w -ge 20) {
            [void]$f.Add((New-VxDrFinding 'battery-worn' 'warn' ('Akku hat {0} % Kapazität verloren' -f (Format-VxNumber $w 0)) ($detail + ' Ab etwa 20 % merkst du kürzere Laufzeiten; ein Tausch lohnt sich meist ab 40 %.') @($careFix, $energyFix) 58))
        }
        $summary = ('{0} % verschlissen' -f (Format-VxNumber $w 0))
        if ($null -ne $b0.cycles) { $summary += (' · ' + [string]$b0.cycles + ' Zyklen') }
    }
    $data = [ordered]@{ present = $true; formFactor = $ff; report = $rep }
    $area = New-VxDrArea 'battery' 'Akku' $f $data $summary
    if ($null -eq $b0 -and $area.grade -eq 'good') { $area.grade = 'unknown' }
    return $area
}

# ------------------------------------------------------------------ VELOX-Update

function Get-VxDrVeloxArea($Update) {
    $f = New-Object System.Collections.ArrayList
    $u = $Update
    if ($null -eq $u) { return (New-VxDrArea 'velox' 'VELOX-Update' @() ([ordered]@{ local = ''; latest = $null; newer = $false; error = 'Nicht geprüft.' }) 'Nicht geprüft' 'unknown') }
    $grade = ''
    $summary = ''
    if ($u.error) {
        $summary = 'Update-Check nicht möglich'
        $grade = 'unknown'
    } elseif ($u.newer) {
        $summary = ('Neue Version {0} verfügbar' -f $u.latest)
        [void]$f.Add((New-VxDrFinding 'velox-update' 'warn' ('VELOX {0} ist da' -f $u.latest) ('Du hast {0}. Lade das neue Setup herunter und starte es – es aktualisiert VELOX, deine Einstellungen und Sicherungen bleiben.' -f $u.local) @(
            (New-VxDrFix 'url' 'Setup herunterladen' @{ url = [string]$u.downloadUrl })
        ) 30))
    } else { $summary = ('VELOX {0} ist aktuell' -f $u.local) }
    return (New-VxDrArea 'velox' 'VELOX-Update' $f $u $summary $grade)
}

# ------------------------------------------------------------------ Speicher-Analyse (post-processing)

# Explanation keys for well-known big folders / files (the UI and the report have the texts).
function Get-VxSpaceNote([string]$Path) {
    $p = ([string]$Path).Replace('/', '\').TrimEnd('\').ToLowerInvariant()
    $leaf = $p.Substring($p.LastIndexOf('\') + 1)
    if ($p -match '^[a-z]:\\windows\\winsxs$') { return 'winsxs' }
    if ($p -match '^[a-z]:\\windows\\installer$') { return 'installer' }
    if ($p -match '^[a-z]:\\windows\.old$') { return 'windows-old' }
    if ($p -match '^[a-z]:\\pagefile\.sys$') { return 'pagefile' }
    if ($p -match '^[a-z]:\\hiberfil\.sys$') { return 'hiberfil' }
    if ($p -match '^[a-z]:\\swapfile\.sys$') { return 'swapfile' }
    if ($p -match '^[a-z]:\\\$recycle\.bin$') { return 'recycle' }
    if ($p -match '\\softwaredistribution$') { return 'wu-cache' }
    if ($leaf -eq 'memory.dmp') { return 'memorydump' }
    if ($p -match '\\steamapps\\common$|\\epic games$|\\xboxgames$') { return 'games' }
    if ($p -match '\\appdata\\local\\fivem$') { return 'fivem' }
    if ($p -match '^[a-z]:\\users\\[^\\]+\\downloads$') { return 'downloads' }
    if ($p -match '\\appdata\\local\\temp$|^[a-z]:\\windows\\temp$') { return 'temp' }
    if ($p -match '^[a-z]:\\system volume information$') { return 'restore' }
    return ''
}

# Clean targets of the catalog (kind action with clean paths) as regexes on Windows paths, to tell
# which big folder the Reinigung can empty. $Vars: token -> folder (Windows form, see Get-VxSpaceVars).
function Get-VxSpaceCleanRules($Vars) {
    $rules = New-Object System.Collections.ArrayList
    foreach ($t in @(Get-VxCleanTweaks)) {
        $tier = [string](Get-VxProp $t 'tier' '')
        $pats = @()
        foreach ($a in @($t.actions)) {
            if ([string](Get-VxProp $a 'type') -ne 'clean') { continue }
            foreach ($raw in @(Get-VxProp $a 'paths' @())) {
                $s = [string]$raw
                $okTok = $true
                foreach ($m in [regex]::Matches($s, '%([^%]+)%')) {
                    $k = $m.Groups[1].Value.ToUpperInvariant()
                    if (-not $Vars.ContainsKey($k) -or -not [string]$Vars[$k]) { $okTok = $false; break }
                    $s = $s.Replace($m.Value, [string]$Vars[$k])
                }
                if (-not $okTok) { continue }
                $s = $s.Replace('/', '\').TrimEnd('\')
                # a trailing \* means "everything in the folder": the folder itself is the target
                if ($s.EndsWith('\*')) { $s = $s.Substring(0, $s.Length - 2) }
                $rx = '^' + ([regex]::Escape($s.ToLowerInvariant()) -replace '\\\*', '[^\\]*' -replace '\\\?', '[^\\]') + '$'
                $pats += $rx
            }
        }
        if ($pats.Count -eq 0) { continue }
        [void]$rules.Add([ordered]@{ id = [string]$t.id; name = [string]$t.name; tier = $tier; patterns = $pats })
    }
    return $rules.ToArray()
}

# Fixture / Linux token table in Windows form (the real one comes from Get-VxCleanVars).
function Get-VxSpaceVars([string]$User = 'Spieler', [string]$Drive = 'C:') {
    $prof = $Drive + '\Users\' + $User
    $v = @{
        'SYSTEMDRIVE' = $Drive; 'WINDIR' = $Drive + '\Windows'; 'SYSTEMROOT' = $Drive + '\Windows'; 'PROGRAMDATA' = $Drive + '\ProgramData'
        'PROGRAMFILES' = $Drive + '\Program Files'; 'PROGRAMFILES(X86)' = $Drive + '\Program Files (x86)'; 'USERPROFILE' = $prof
        'LOCALAPPDATA' = $prof + '\AppData\Local'; 'APPDATA' = $prof + '\AppData\Roaming'; 'TEMP' = $prof + '\AppData\Local\Temp'; 'TMP' = $prof + '\AppData\Local\Temp'
        'LOCALLOW' = $prof + '\AppData\LocalLow'; 'STEAM' = $Drive + '\Program Files (x86)\Steam'; 'RECYCLEBIN' = $Drive + '\$Recycle.Bin'
    }
    return $v
}

function Get-VxSpaceMatches([string]$Path, $Rules) {
    $p = ([string]$Path).Replace('/', '\').TrimEnd('\').ToLowerInvariant()
    $hits = @()
    foreach ($r in @($Rules)) {
        foreach ($rx in @($r.patterns)) {
            if ($p -match $rx) { $hits += [ordered]@{ id = $r.id; name = $r.name; tier = $r.tier }; break }
        }
    }
    return $hits
}

# Adds explanations, cleanup matches and a "Weitere" bucket to every node; sums what the Reinigung
# could free. Returns the same object (also used for fixture trees).
function Complete-VxSpaceResult($Space, $Rules) {
    if ($null -eq $Space) { return $null }
    $clean = New-Object System.Collections.ArrayList
    $seen = @{}
    $walk = $null
    $walk = {
        param($node, [int]$depth)
        $node['note'] = Get-VxSpaceNote ([string]$node.path)
        $m = @(Get-VxSpaceMatches ([string]$node.path) $Rules)
        $node['cleanup'] = $m
        if ($m.Count -gt 0 -and -not $seen.ContainsKey([string]$node.path)) {
            $seen[[string]$node.path] = $true
            [void]$clean.Add([ordered]@{ id = $m[0].id; name = $m[0].name; tier = $m[0].tier; path = [string]$node.path; bytes = [long]$node.bytes })
        }
        if (-not $node.Contains('kind')) { $node['kind'] = 'dir' }
        $kids = @()
        if ($node.Contains('children') -and $null -ne $node.children) { $kids = @($node.children) }
        $sum = [long]0
        $list = New-Object System.Collections.ArrayList
        foreach ($c in @($kids | Sort-Object { -[long]$_.bytes })) {
            $h = $c
            if (-not ($c -is [System.Collections.IDictionary])) { $h = ConvertTo-VxHashtable $c }
            $sum += [long]$h.bytes
            # matched nodes are not searched below (their children belong to the same target)
            if ($m.Count -eq 0) { & $walk $h ($depth + 1) } else { $h['note'] = Get-VxSpaceNote ([string]$h.path); $h['cleanup'] = @(); if (-not $h.Contains('kind')) { $h['kind'] = 'dir' } }
            [void]$list.Add($h)
        }
        $rest = [long]$node.bytes - $sum
        $minRest = [long]([long]$node.bytes / 100)
        if ($minRest -lt 1MB) { $minRest = [long]1MB }
        if ($list.Count -gt 0 -and $rest -gt $minRest) {
            [void]$list.Add([ordered]@{ name = 'Weitere Ordner und Dateien'; path = ''; bytes = $rest; files = 0; kind = 'other'; note = ''; cleanup = @() })
        }
        $node['children'] = $list.ToArray()
    }
    $tree = $Space.tree
    if (-not ($tree -is [System.Collections.IDictionary])) { $tree = ConvertTo-VxHashtable $tree; $Space.tree = $tree }
    & $walk $tree 0
    $used = [long]$Space.totalBytes - [long]$Space.freeBytes
    $Space['usedBytes'] = $used
    $Space['measuredBytes'] = [long]$tree.bytes
    $unread = [long]($used - [long]$tree.bytes)
    if ($unread -lt 0) { $unread = [long]0 }
    $Space['unreadBytes'] = $unread
    $total = [long]0
    foreach ($c in $clean) { $total += [long]$c.bytes }
    $Space['cleanable'] = [ordered]@{ bytes = $total; items = @($clean.ToArray() | Sort-Object { -[long]$_.bytes }) }
    return $Space
}

function Get-VxDrSpaceArea($Space) {
    if ($null -eq $Space) { return (New-VxDrArea 'space' 'Speicher-Analyse' @() $null 'Noch nicht analysiert' 'unknown') }
    $f = New-Object System.Collections.ArrayList
    $cb = [long](Get-VxProp (Get-VxProp $Space 'cleanable') 'bytes' 0)
    if ($cb -ge 5GB) {
        [void]$f.Add((New-VxDrFinding 'space-cleanable' 'warn' ('Etwa {0} lassen sich aufräumen' -f (Format-VxBytes $cb)) 'So viel liegt in Ordnern, die die Reinigung von VELOX sicher leeren kann (Caches, Update-Reste, Temp-Dateien).' @(
            (New-VxDrFix 'page' 'Zur Reinigung' @{ page = 'cleanup' })
        ) 46))
    }
    $top = $null
    foreach ($c in @($Space.tree.children)) { if ([string]$c.kind -ne 'other') { $top = $c; break } }
    $summary = 'Analysiert'
    if ($null -ne $top) { $summary = ('Größter Brocken: ' + [string]$top.name + ' (' + (Format-VxBytes ([long]$top.bytes)) + ')') }
    return (New-VxDrArea 'space' 'Speicher-Analyse' $f ([ordered]@{ analyzed = $true; scanned = (Get-VxProp $Space 'scanned') }) $summary)
}

# ------------------------------------------------------------------ the whole report

function Get-VxDoctorAreaOrder { return @('disks', 'space', 'crashes', 'drivers', 'startup', 'security', 'battery', 'velox') }

# The three most important open points over every area (only "Prüfen"/"Kritisch", best fix first).
function Get-VxDoctorTop($Areas, [int]$Count = 3) {
    $all = @()
    foreach ($a in @($Areas)) {
        foreach ($x in @($a.findings)) {
            $r = Get-VxDrSeverityRank ([string]$x.severity)
            if ($r -lt 2) { continue }
            $all += [ordered]@{ area = [string]$a.id; areaTitle = [string]$a.title; id = [string]$x.id; severity = [string]$x.severity; title = [string]$x.title; detail = [string]$x.detail; fixes = @($x.fixes); score = ($r * 1000 + [int]$x.prio) }
        }
    }
    # one point per area first (the three most important problems, not three faces of one), then the rest
    $sorted = @($all | Sort-Object { -[int]$_.score })
    $pick = New-Object System.Collections.ArrayList
    $areasSeen = @{}
    foreach ($x in $sorted) { if ($pick.Count -lt $Count -and -not $areasSeen.ContainsKey($x.area)) { $areasSeen[$x.area] = $true; [void]$pick.Add($x) } }
    foreach ($x in $sorted) { if ($pick.Count -lt $Count -and -not $pick.Contains($x)) { [void]$pick.Add($x) } }
    return @($pick.ToArray() | Sort-Object { -[int]$_.score })
}

# ------------------------------------------------------------------ Reparaturen (VELOX 4.2)
# The report only DESCRIBES what can be repaired: a fix of kind 'repair' on every finding that has a safe, real solution
# (data/doctor/fixes.json). Nothing here changes the PC - core/Doctor.ps1 turns the descriptions into ONE plan of the
# Plan-Motor (Get-VxDoctorFixPlan), and every change runs through the Plan-Motor's executors (catalog actions, tweaks, Autostart).

function Test-VxDrIdMatch([string]$Pattern, [string]$Id) {
    if ($Pattern.EndsWith('*')) { return $Id.StartsWith($Pattern.Substring(0, $Pattern.Length - 1), [StringComparison]::Ordinal) }
    return ($Id -ceq $Pattern)
}

# The fix ids data/doctor/fixes.json names for one finding (before the conditions of Get-VxDrRepairIds).
function Get-VxDrFixIdsFor($Fixes, [string]$FindingId) {
    $out = New-Object System.Collections.ArrayList
    $map = Get-VxProp $Fixes 'findings'
    if ($null -eq $map) { return @() }
    foreach ($k in @($map.Keys | Sort-Object)) {
        if (-not (Test-VxDrIdMatch ([string]$k) $FindingId)) { continue }
        foreach ($f in @($map[$k])) { if (-not $out.Contains([string]$f)) { [void]$out.Add([string]$f) } }
    }
    return $out.ToArray()
}

# The fix ids that really apply to THIS finding on THIS PC (a severity, the system drive, a fix the finding already offers).
function Get-VxDrRepairIds($Fixes, $Finding, [string]$SystemLetter) {
    $id = [string]$Finding.id
    $sev = [string]$Finding.severity
    $own = @(Get-VxDrFixIdsFor $Fixes $id)
    $out = New-Object System.Collections.ArrayList
    foreach ($fx in $own) {
        $ok = $true
        switch ($fx) {
            'free-space' { if ($id -like 'disk-full-*') { $ok = ($SystemLetter -and $id -ceq ('disk-full-' + $SystemLetter.ToLowerInvariant())) } }
            'fast-startup-off' { $ok = (@($Finding.fixes | Where-Object { [string]$_.kind -eq 'tweak' -and [string]$_.id -eq 'power.fast-startup-off' }).Count -gt 0) }
            'update-repair' { $ok = ($sev -eq 'bad') }
            'system-files' {
                if ($id -eq 'updates-old') { $ok = ($sev -eq 'bad') }
                elseif ($id -eq 'crash-bsod') { $ok = (@($Finding.fixes | Where-Object { [string]$_.kind -eq 'page' -and [string]$_.label -eq 'Systemdateien reparieren' }).Count -gt 0) }
            }
        }
        if ($ok) { [void]$out.Add($fx) }
    }
    return $out.ToArray()
}

function New-VxDrRepairFix([string]$Id, $Def) {
    return [ordered]@{
        kind = 'repair'; fix = $Id; label = [string]$Def.label; why = [string]$Def.why
        risk = [string]$Def.risk; reversible = [bool]$Def.reversible; deletes = [bool]$Def.deletes; reboot = [bool]$Def.reboot
        duration = [string]$Def.duration; long = [bool]$Def.long; preselect = [bool]$Def.preselect; auto = [bool]$Def.auto; admin = [bool]$Def.admin; verify = [string]$Def.verify
    }
}

# Adds the 'repair' fixes to every finding of the areas (in place) and returns how many findings can be repaired.
function Add-VxDoctorRepairs($Areas, $Fixes) {
    if ($null -eq $Fixes -or $null -eq (Get-VxProp $Fixes 'fixes')) { return 0 }
    $sys = ''
    $da = Get-VxDrArea $Areas 'disks'
    if ($null -ne $da) { foreach ($v in @(Get-VxProp $da.data 'volumes' @())) { if ([bool](Get-VxProp $v 'system' $false)) { $sys = [string](Get-VxProp $v 'letter' ''); break } } }
    $n = 0
    foreach ($a in @($Areas)) {
        foreach ($f in @($a.findings)) {
            if ([string]$f.severity -eq 'good') { continue }
            $have = @()
            foreach ($fx in @(Get-VxDrRepairIds $Fixes $f $sys)) {
                $def = Get-VxProp $Fixes.fixes $fx
                if ($null -eq $def) { continue }
                $have += (New-VxDrRepairFix $fx $def)
            }
            if ($have.Count -eq 0) { continue }
            $f['fixes'] = @(@($f.fixes) + $have)
            $n++
        }
    }
    # the check rows of "Windows & Sicherheit" carry the repair of their finding too (fixes.json "checks": check id -> finding ids)
    $cm = Get-VxProp $Fixes 'checks'
    $sa = Get-VxDrArea $Areas 'security'
    if ($null -ne $cm -and $null -ne $sa -and $null -ne $sa.data) {
        foreach ($c in @(Get-VxProp $sa.data 'checks' @())) {
            if ([string]$c.state -eq 'ok' -or -not $cm.ContainsKey([string]$c.id)) { continue }
            $add = @()
            foreach ($fid in @($cm[[string]$c.id])) {
                foreach ($f in @($sa.findings)) {
                    if ([string]$f.id -ne [string]$fid) { continue }
                    $add += @(@($f.fixes) | Where-Object { [string]$_.kind -eq 'repair' })
                }
            }
            if ($add.Count -gt 0) { $c['fixes'] = @(@($c.fixes) + $add) }
        }
    }
    return $n
}

function ConvertTo-VxDoctorReport($Raw, $Data, $Bios, $Update, $Space) {
    $now = ConvertTo-VxDrIso (Get-VxProp $Raw 'now')
    if (-not $now) { $now = Get-VxNowIso }
    $areas = @(
        (Get-VxDrDisksArea $Raw $Data),
        (Get-VxDrSpaceArea $Space),
        (Get-VxDrCrashesArea $Raw $Data),
        (Get-VxDrDriversArea $Raw $Data $now),
        (Get-VxDrStartupArea $Raw $Data $now),
        (Get-VxDrSecurityArea $Raw $Data $Bios $now),
        (Get-VxDrBatteryArea $Raw),
        (Get-VxDrVeloxArea $Update)
    )
    # VELOX 4.2: what can be repaired (descriptions only - see Add-VxDoctorRepairs)
    $fixable = Add-VxDoctorRepairs $areas (Get-VxProp $Data 'fixes')
    $counts = [ordered]@{ bad = 0; warn = 0; good = 0; unknown = 0; na = 0 }
    foreach ($a in $areas) { $counts[[string]$a.grade] = 1 + [int]$counts[[string]$a.grade] }
    $sys = [ordered]@{
        windows = (Get-VxDrArea $areas 'security').data.windows.name
        cpu = [string](Get-VxProp (Get-VxProp $Bios 'cpu') 'name' '')
        gpu = [string](Get-VxProp (Get-VxProp $Bios 'gpu') 'name' '')
        ramGB = Get-VxProp (Get-VxProp $Bios 'ram') 'totalGB'
        board = (([string](Get-VxProp (Get-VxProp $Bios 'board') 'vendorName' '')) + ' ' + ([string](Get-VxProp (Get-VxProp $Bios 'board') 'model' ''))).Trim()
        formFactor = [string](Get-VxProp $Raw 'formFactor' 'desktop')
    }
    $probes = @()
    $pr = Get-VxProp $Raw 'probes'
    if ($null -ne $pr) {
        foreach ($k in @($pr.Keys | Sort-Object)) {
            $row = [ordered]@{ id = [string]$k; status = [string](Get-VxProp $pr[$k] 'status' 'ok'); ms = [int](Get-VxProp $pr[$k] 'ms' 0) }
            # VELOX 4 Tempo: a result taken from the cache says so (and how old it is); a fresh one has no extra fields
            if ([bool](Get-VxProp $pr[$k] 'cached' $false)) { $row['cached'] = $true; $row['ageMin'] = [int](Get-VxProp $pr[$k] 'ageMin' 0); $row['stale'] = [bool](Get-VxProp $pr[$k] 'stale' $false) }
            $probes += $row
        }
    }
    return [ordered]@{
        version = 1; now = $now; admin = [bool](Get-VxProp $Raw 'admin' $true); fixture = (Get-VxProp $Raw 'fixture')
        system = $sys; counts = $counts; fixable = $fixable; areas = $areas; top = @(Get-VxDoctorTop $areas); probes = $probes
    }
}

function Get-VxDrArea($Areas, [string]$Id) {
    foreach ($a in @($Areas)) { if ([string]$a.id -eq $Id) { return $a } }
    return $null
}

# ------------------------------------------------------------------ "Bericht teilen" (self-contained HTML)

# Replaces personal data in a text: user folders (C:\Users\<name>), the account and computer names.
function Protect-VxReportText([string]$Text, [string[]]$Secrets) {
    if ([string]::IsNullOrEmpty($Text)) { return $Text }
    $t = [regex]::Replace($Text, '(?i)([A-Za-z]:\\Users\\)(?!Public\\|Public$|Default\\|Default$)[^\\/:*?"<>|\r\n]+', '$1…')
    foreach ($s in @($Secrets)) {
        if ([string]::IsNullOrEmpty($s) -or $s.Length -lt 3) { continue }
        $t = [regex]::Replace($t, [regex]::Escape($s), '…', [Text.RegularExpressions.RegexOptions]::IgnoreCase)
    }
    return $t
}

function ConvertTo-VxHtml([string]$Text) {
    if ($null -eq $Text) { return '' }
    return $Text.Replace('&', '&amp;').Replace('<', '&lt;').Replace('>', '&gt;').Replace('"', '&quot;').Replace("'", '&#39;')
}

function Get-VxDrGradeWord([string]$Grade) {
    switch ($Grade) { 'good' { return 'Gut' } 'warn' { return 'Prüfen' } 'bad' { return 'Kritisch' } 'na' { return 'Nicht nötig' } }
    return 'Unklar'
}

function New-VxDoctorHtml($Report, $Space, [string]$Version, [string[]]$Secrets) {
    $sb = New-Object System.Text.StringBuilder
    $E = { param($s) ConvertTo-VxHtml (Protect-VxReportText ([string]$s) $Secrets) }
    $now = ConvertTo-VxDrDate $Report.now
    $stamp = ''
    if ($null -ne $now) { $stamp = $now.ToString('dd.MM.yyyy, HH:mm', [Globalization.CultureInfo]::InvariantCulture) + ' Uhr' }
    $css = @'
:root{--ink:#09120f;--ink2:#0e1a16;--line:#223730;--bone:#eaf2ed;--ash:#a3b8ae;--good:#4ddb9a;--warn:#f4b03a;--bad:#ff7468;--signal:#d6f23e}
*{box-sizing:border-box}body{margin:0;background:var(--ink);color:var(--bone);font:14px/1.5 "Hanken Grotesk","Segoe UI",system-ui,sans-serif}
main{max-width:960px;margin:0 auto;padding:32px 24px 48px}h1{font-size:24px;margin:0 0 4px}h2{font-size:18px;margin:32px 0 8px;display:flex;gap:12px;align-items:center}
h3{font-size:14px;margin:16px 0 6px}p{margin:4px 0}.muted{color:var(--ash)}.mono,td.n{font-family:"Cascadia Mono",Consolas,monospace;font-variant-numeric:tabular-nums}
.mark{display:inline-block;width:10px;height:10px;background:var(--signal);margin-right:8px}.card{background:var(--ink2);border:1px solid var(--line);border-radius:12px;padding:16px;margin:8px 0}
.pill{display:inline-block;font-size:12px;font-weight:600;padding:2px 8px;border-radius:8px;border:1px solid var(--line)}.g-good{color:var(--good)}.g-warn{color:var(--warn)}.g-bad{color:var(--bad)}.g-unknown,.g-na{color:var(--ash)}
.f{border-left:3px solid var(--line);padding:6px 12px;margin:8px 0}.f.s-bad{border-color:var(--bad)}.f.s-warn{border-color:var(--warn)}.f.s-info{border-color:var(--ash)}.f.s-good{border-color:var(--good)}
.f strong{display:block}table{width:100%;border-collapse:collapse;margin:8px 0;font-size:13px}th,td{text-align:left;padding:6px 8px;border-bottom:1px solid var(--line);vertical-align:top}th{color:var(--ash);font-weight:600}
.grid{display:grid;grid-template-columns:repeat(auto-fill,minmax(200px,1fr));gap:8px}.foot{margin-top:40px;font-size:12px;color:var(--ash)}ol{margin:4px 0 4px 20px;padding:0}
@media print{body{background:#fff;color:#000}.card{background:#fff;border-color:#bbb}th,td{border-color:#ccc}.muted,.foot,th{color:#444}}
'@
    [void]$sb.Append('<!doctype html><html lang="de"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1">')
    [void]$sb.Append('<meta name="robots" content="noindex"><title>VELOX PC-Bericht</title><style>').Append($css).Append('</style></head><body><main>')
    [void]$sb.Append('<h1><span class="mark"></span>VELOX PC-Bericht</h1>')
    [void]$sb.Append('<p class="muted">Erstellt am ').Append((& $E $stamp)).Append(' mit VELOX ').Append((& $E $Version)).Append(' (PC-Doktor). Ohne Benutzer- und PC-Namen, ohne Seriennummern.</p>')
    $s = $Report.system
    [void]$sb.Append('<div class="card grid">')
    foreach ($kv in @(@('Windows', $s.windows), @('Prozessor', $s.cpu), @('Grafikkarte', $s.gpu), @('Arbeitsspeicher', $(if ($s.ramGB) { [string]$s.ramGB + ' GB' } else { '' })), @('Mainboard', $s.board), @('Bauform', $(if ($s.formFactor -eq 'laptop') { 'Laptop' } else { 'Desktop' })))) {
        if (-not $kv[1]) { continue }
        [void]$sb.Append('<div><div class="muted">').Append((& $E $kv[0])).Append('</div><div>').Append((& $E $kv[1])).Append('</div></div>')
    }
    [void]$sb.Append('</div>')
    # overview
    [void]$sb.Append('<h2>Gesamtbefund</h2><table><tr><th>Bereich</th><th>Befund</th><th>Kurz</th></tr>')
    foreach ($a in @($Report.areas)) {
        [void]$sb.Append('<tr><td>').Append((& $E $a.title)).Append('</td><td class="g-').Append([string]$a.grade).Append('"><strong>').Append((& $E (Get-VxDrGradeWord $a.grade))).Append('</strong></td><td>').Append((& $E $a.summary)).Append('</td></tr>')
    }
    [void]$sb.Append('</table>')
    if (@($Report.top).Count -gt 0) {
        [void]$sb.Append('<h3>Das solltest du zuerst machen</h3><ol>')
        foreach ($t in @($Report.top)) { [void]$sb.Append('<li><strong>').Append((& $E $t.title)).Append('</strong> – ').Append((& $E $t.detail)).Append('</li>') }
        [void]$sb.Append('</ol>')
    }
    foreach ($a in @($Report.areas)) {
        [void]$sb.Append('<h2>').Append((& $E $a.title)).Append(' <span class="pill g-').Append([string]$a.grade).Append('">').Append((& $E (Get-VxDrGradeWord $a.grade))).Append('</span></h2>')
        [void]$sb.Append('<p class="muted">').Append((& $E $a.summary)).Append('</p>')
        foreach ($x in @($a.findings)) {
            [void]$sb.Append('<div class="f s-').Append([string]$x.severity).Append('"><strong>').Append((& $E $x.title)).Append('</strong>').Append((& $E $x.detail)).Append('</div>')
        }
        $d = $a.data
        if ($null -eq $d) { continue }
        switch ([string]$a.id) {
            'disks' {
                if (@($d.disks).Count) {
                    [void]$sb.Append('<table><tr><th>Laufwerk</th><th>Typ</th><th>Größe</th><th>Zustand</th><th>Verschleiß</th><th>Temperatur</th><th>Betriebsstunden</th><th>Lesefehler</th></tr>')
                    foreach ($k in @($d.disks)) {
                        [void]$sb.Append('<tr><td>').Append((& $E $k.model)).Append('</td><td>').Append((& $E $k.kind)).Append('</td><td class="n">').Append((& $E ([string][int]$k.sizeGB + ' GB'))).Append('</td><td>').Append((& $E $k.healthText)).Append('</td><td class="n">').Append((& $E $(if ($null -ne $k.wear) { [string]$k.wear + ' %' } else { '–' }))).Append('</td><td class="n">').Append((& $E $(if ($null -ne $k.temperature) { [string]$k.temperature + ' °C' } else { '–' }))).Append('</td><td class="n">').Append((& $E $(if ($null -ne $k.powerOnHours) { Format-VxNumber ([double]$k.powerOnHours) 0 } else { '–' }))).Append('</td><td class="n">').Append((& $E ([string]$k.readErrors))).Append('</td></tr>')
                    }
                    [void]$sb.Append('</table>')
                }
                if (@($d.volumes).Count) {
                    [void]$sb.Append('<table><tr><th>Laufwerk</th><th>Größe</th><th>Frei</th></tr>')
                    foreach ($v in @($d.volumes)) { [void]$sb.Append('<tr><td>').Append((& $E ($v.letter + ':'))).Append('</td><td class="n">').Append((& $E (Format-VxDrGB $v.sizeGB))).Append('</td><td class="n">').Append((& $E ((Format-VxDrGB $v.freeGB) + ' (' + (Format-VxNumber $v.freePct 0) + ' %)'))).Append('</td></tr>') }
                    [void]$sb.Append('</table>')
                }
            }
            'crashes' {
                if (@($d.bsods).Count) {
                    [void]$sb.Append('<h3>Bluescreens</h3><table><tr><th>Datum</th><th>Stoppcode</th><th>Bedeutung</th></tr>')
                    foreach ($b in @($d.bsods)) { [void]$sb.Append('<tr><td class="n">').Append((& $E (Format-VxDrDate $b.time))).Append('</td><td class="n">').Append((& $E ($b.code + ' ' + $b.name))).Append('</td><td>').Append((& $E $b.title)).Append('</td></tr>') }
                    [void]$sb.Append('</table>')
                }
                if (@($d.whea.groups).Count) {
                    [void]$sb.Append('<h3>Hardware-Fehler (WHEA)</h3><table><tr><th>Art</th><th>Anzahl</th><th>Zuletzt</th></tr>')
                    foreach ($w in @($d.whea.groups)) { [void]$sb.Append('<tr><td>').Append((& $E ($w.title + ' (Ereignis ' + $w.id + ')'))).Append('</td><td class="n">').Append([string]$w.count).Append('</td><td class="n">').Append((& $E (Format-VxDrDate $w.last))).Append('</td></tr>') }
                    [void]$sb.Append('</table>')
                }
                if (@($d.apps).Count) {
                    [void]$sb.Append('<h3>Abgestürzte Programme</h3><table><tr><th>Programm</th><th>Anzahl</th><th>Zuletzt</th><th>Modul</th></tr>')
                    foreach ($p in @($d.apps)) { [void]$sb.Append('<tr><td>').Append((& $E $p.app)).Append('</td><td class="n">').Append([string]$p.count).Append('</td><td class="n">').Append((& $E (Format-VxDrDate $p.last))).Append('</td><td class="n">').Append((& $E $p.module)).Append('</td></tr>') }
                    [void]$sb.Append('</table>')
                }
            }
            'drivers' {
                if (@($d.problems).Count) {
                    [void]$sb.Append('<h3>Geräte mit Problem</h3><table><tr><th>Gerät</th><th>Code</th><th>Problem</th></tr>')
                    foreach ($p in @($d.problems)) {
                        $nm = $p.name
                        if ([string]$p.cls -match '(?i)bluetooth') { $nm = 'Bluetooth-Gerät' }
                        [void]$sb.Append('<tr><td>').Append((& $E $nm)).Append('</td><td class="n">').Append([string]$p.code).Append('</td><td>').Append((& $E $p.title)).Append('</td></tr>')
                    }
                    [void]$sb.Append('</table>')
                }
                $rows = @()
                foreach ($g in @($d.gpus)) { $rows += ,@($g.name, $(if ($g.vendorVersion) { $g.vendorVersion + ' (' + $g.version + ')' } else { $g.version }), (Format-VxDrDate $g.date)) }
                foreach ($x in @($d.drivers)) { $rows += ,@($x.name, $x.version, (Format-VxDrDate $x.date)) }
                if ($rows.Count) {
                    [void]$sb.Append('<h3>Treiber</h3><table><tr><th>Gerät</th><th>Version</th><th>Datum</th></tr>')
                    foreach ($r in $rows) { [void]$sb.Append('<tr><td>').Append((& $E $r[0])).Append('</td><td class="n">').Append((& $E $r[1])).Append('</td><td class="n">').Append((& $E $r[2])).Append('</td></tr>') }
                    [void]$sb.Append('</table>')
                }
            }
            'startup' {
                if (@($d.boots).Count) {
                    [void]$sb.Append('<h3>Letzte Starts</h3><table><tr><th>Datum</th><th>Bis zum Desktop</th><th>Bis alles geladen ist</th></tr>')
                    foreach ($b in @($d.boots)) { [void]$sb.Append('<tr><td class="n">').Append((& $E (Format-VxDrDate $b.time))).Append('</td><td class="n">').Append((& $E (Format-VxDrSec ($b.mainSec * 1000)))).Append('</td><td class="n">').Append((& $E (Format-VxDrSec ($b.bootSec * 1000)))).Append('</td></tr>') }
                    [void]$sb.Append('</table>')
                }
                if (@($d.slow).Count) {
                    [void]$sb.Append('<h3>Bremst den Start</h3><table><tr><th>Name</th><th>Verzögerung (max.)</th><th>Wie oft</th></tr>')
                    foreach ($x in @($d.slow)) { [void]$sb.Append('<tr><td>').Append((& $E $x.name)).Append('</td><td class="n">').Append((& $E (Format-VxDrSec ($x.maxSec * 1000)))).Append('</td><td class="n">').Append([string]$x.count).Append('</td></tr>') }
                    [void]$sb.Append('</table>')
                }
            }
            'security' {
                [void]$sb.Append('<table><tr><th>Punkt</th><th>Stand</th><th>Erklärung</th></tr>')
                foreach ($c in @($d.checks)) {
                    $cls = 'g-unknown'
                    if ($c.state -eq 'ok') { $cls = 'g-good' } elseif ($c.state -eq 'warn') { $cls = 'g-warn' } elseif ($c.state -eq 'bad') { $cls = 'g-bad' }
                    [void]$sb.Append('<tr><td>').Append((& $E $c.label)).Append('</td><td class="').Append($cls).Append('">').Append((& $E $c.value)).Append('</td><td>').Append((& $E $c.detail)).Append('</td></tr>')
                }
                [void]$sb.Append('</table>')
            }
            'battery' {
                if ($d.present -and $null -ne $d.report -and @($d.report.batteries).Count) {
                    $b = $d.report.batteries[0]
                    [void]$sb.Append('<table><tr><th>Neu</th><th>Heute</th><th>Verschleiß</th><th>Ladezyklen</th></tr><tr><td class="n">').Append((& $E ((Format-VxNumber ([double]$b.designMWh / 1000) 0) + ' Wh'))).Append('</td><td class="n">').Append((& $E ((Format-VxNumber ([double]$b.fullMWh / 1000) 0) + ' Wh'))).Append('</td><td class="n">').Append((& $E $(if ($null -ne $b.wearPct) { (Format-VxNumber $b.wearPct 0) + ' %' } else { '–' }))).Append('</td><td class="n">').Append((& $E $(if ($null -ne $b.cycles) { [string]$b.cycles } else { 'nicht gemeldet' }))).Append('</td></tr></table>')
                }
            }
            'velox' {
                [void]$sb.Append('<p class="mono">Installiert: ').Append((& $E $d.local)).Append($(if ($d.latest) { ' · Neueste: ' + (& $E $d.latest) } else { '' })).Append('</p>')
            }
        }
    }
    if ($null -ne $Space -and $null -ne $Space.tree) {
        [void]$sb.Append('<h2>Wo der Speicher von ').Append((& $E $Space.root)).Append(' hingeht</h2><table><tr><th>Ordner</th><th>Größe</th></tr>')
        foreach ($c in @($Space.tree.children | Select-Object -First 12)) { [void]$sb.Append('<tr><td>').Append((& $E $c.name)).Append('</td><td class="n">').Append((& $E (Format-VxBytes ([long]$c.bytes)))).Append('</td></tr>') }
        [void]$sb.Append('</table>')
    }
    [void]$sb.Append('<p class="foot">Der PC-Doktor von VELOX liest nur – er hat an diesem PC nichts verändert. Bericht ohne Benutzer- und PC-Namen, Pfade in Benutzerordnern sind gekürzt.</p>')
    [void]$sb.Append('</main></body></html>')
    return $sb.ToString()
}
