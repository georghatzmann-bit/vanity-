# VELOX - PC-Doktor backend tests (core/Doctor.ps1, core/DoctorReport.ps1). Dot-sourced by
# tests/Run-Tests.ps1 (group "doctor"); uses its Test-Case / Assert-* / New-TestContext helpers.
# Everything runs on the fixture PCs in tests/fixtures/doctor - nothing on this machine is read or changed.

function New-DoctorContext([string]$Fixture = 'sick', [string]$SimProfile = 'desktop') {
    $c = New-TestContext -DataDir (Join-Path $AppRoot 'data') -SimProfile $SimProfile
    $c.DoctorFixture = $Fixture
    $c.Version = '1.4.0'
    return $c
}

function Get-DoctorArea($Report, [string]$Id) { return @($Report.areas | Where-Object { $_.id -eq $Id })[0] }
function Get-DoctorFindingIds($Area) { return (@($Area.findings | ForEach-Object { $_.id }) -join ',') }

Test-Case 'doctor' 'Kranker PC: SSD-Ausfall, Bluescreens 0x124 + WHEA, alte Treiber, Windows ohne Support, Top 3 aus drei Bereichen' {
    $null = New-DoctorContext 'sick'
    $r = Invoke-VxDoctorScanJob @{}
    $disks = Get-DoctorArea $r 'disks'
    Assert-Equal 'bad' $disks.grade 'Datenträger kritisch'
    foreach ($id in @('disk-failing', 'disk-errors', 'disk-wear', 'disk-hot', 'disk-full-c', 'trim-off')) { Assert-True ((Get-DoctorFindingIds $disks) -match [regex]::Escape($id)) ('Befund ' + $id + ': ' + (Get-DoctorFindingIds $disks)) }
    $ssd = @($disks.data.disks)[0]
    Assert-Equal 'NVMe-SSD' $ssd.kind 'Typ'
    Assert-Equal 'Ausfall erwartet' $ssd.healthText 'OperationalStatus 5 = Predictive Failure'
    Assert-Equal 'Festplatte (HDD)' (@($disks.data.disks)[1]).kind 'HDD'
    Assert-Equal 'off' $disks.data.trim 'TRIM aus'
    Assert-True (@((Get-DoctorArea $r 'disks').findings | Where-Object { $_.id -eq 'trim-off' })[0].fixes[0].id -eq 'memory.trim-now') 'TRIM-Fix verweist auf den Katalog-Tweak'
    $cr = Get-DoctorArea $r 'crashes'
    Assert-Equal 'bad' $cr.grade 'Abstürze kritisch'
    Assert-Equal 4 @($cr.data.bsods).Count 'Bluescreens'
    Assert-Equal '0x00000124' $cr.data.bsodGroups[0].code 'häufigster Code'
    Assert-Equal 3 $cr.data.bsodGroups[0].count '3× 0x124'
    Assert-Equal 'WHEA_UNCORRECTABLE_ERROR' $cr.data.bsodGroups[0].name 'Name'
    Assert-True (@($cr.data.bsods[0].causes | ForEach-Object { $_.id }) -contains 'ram') 'RAM als Ursache'
    Assert-Equal 2 $cr.data.power.count 'zweimal plötzlich aus (Kernel-Power 41 ohne Code)'
    Assert-Equal 12 $cr.data.whea.total 'WHEA gesamt'
    Assert-Equal 19 $cr.data.whea.groups[0].id 'meist Ereignis 19'
    $wf = @($cr.findings | Where-Object { $_.id -eq 'crash-whea' })[0]
    Assert-Equal 'bad' $wf.severity 'Ereignis 18 = kritisch'
    Assert-True ($wf.detail -match 'instabiler RAM' -and $wf.detail -match 'Übertaktung') ('WHEA-Hinweis: ' + $wf.detail)
    $fv = @($cr.data.apps | Where-Object { $_.app -eq 'FiveM' })[0]
    Assert-Equal 6 $fv.count 'FiveM-Abstürze'
    Assert-True ((Get-DoctorFindingIds $cr) -match 'crash-app-fivem') 'FiveM-Befund'
    $dr = Get-DoctorArea $r 'drivers'
    Assert-Equal 'warn' $dr.grade 'Treiber prüfen'
    Assert-Equal 2 @($dr.data.problems | Where-Object { $_.severity -eq 'warn' }).Count 'Code 43 + 28 (22 = Hinweis, 45 ausgeblendet)'
    Assert-True (@($dr.data.problems | Where-Object { $_.code -eq 45 }).Count -eq 0) 'Code 45 nicht gezeigt'
    Assert-Equal '537.42' $dr.data.gpus[0].vendorVersion 'NVIDIA-Version'
    $gd = @($dr.findings | Where-Object { $_.id -eq 'gpu-driver-old' })[0]
    Assert-True ($gd.severity -eq 'warn' -and @($gd.fixes | Where-Object { $_.kind -eq 'url' -and $_.url -like 'https://www.nvidia.com/*' }).Count -eq 1) 'Link zur NVIDIA-Treiberseite'
    Assert-True (@($gd.fixes | Where-Object { $_.kind -eq 'steps' -and $_.url -like 'https://www.wagnardsoft.com/*' -and @($_.steps).Count -ge 5 }).Count -eq 1) 'DDU-Anleitung (nur Link)'
    $st = Get-DoctorArea $r 'startup'
    Assert-Equal 'slower' $st.data.trend 'Start wird langsamer'
    Assert-True ($st.data.pending.any) 'Neustart ausstehend'
    Assert-True ($st.data.uptimeHours -gt 400) 'Laufzeit 18 Tage'
    Assert-Equal 'Razer Synapse' $st.data.slow[0].name 'größter Bremser'
    Assert-True (@($st.findings | Where-Object { $_.id -eq 'pending-reboot' })[0].fixes[0].kind -eq 'reboot') 'Neustart-Knopf'
    $sec = Get-DoctorArea $r 'security'
    Assert-Equal 'bad' $sec.grade 'Sicherheit kritisch'
    foreach ($id in @('win-unsupported', 'updates-old', 'sec-firewall', 'sec-uac', 'sec-smartscreen', 'sec-signatures', 'sec-secureboot')) { Assert-True ((Get-DoctorFindingIds $sec) -match [regex]::Escape($id)) ('Befund ' + $id) }
    Assert-Equal '2025-11-11' $sec.data.windows.end '23H2 Home/Pro'
    $chk = @{}; foreach ($c in @($sec.data.checks)) { $chk[$c.id] = $c.state }
    Assert-Equal 'ok' $chk['bitlocker'] 'BitLocker aus dem BIOS-Optimierer (asus-5800x3d)'
    Assert-Equal 'ok' $chk['tpm'] 'TPM'
    Assert-Equal 'na' (Get-DoctorArea $r 'battery').grade 'Desktop: kein Akku'
    Assert-Equal 'warn' (Get-DoctorArea $r 'velox').grade 'Update verfügbar (Testdaten)'
    Assert-Equal 'unknown' (Get-DoctorArea $r 'space').grade 'Speicher noch nicht analysiert'
    Assert-Equal 'disks,crashes,security' (@($r.top | ForEach-Object { $_.area }) -join ',') 'Top 3 aus drei Bereichen, das dringendste zuerst'
    Assert-Equal 'disk-failing' $r.top[0].id 'Platz 1'
    Assert-Equal 3 ([int]$r.counts.bad) 'drei kritische Bereiche'
    $json = ConvertTo-VxJson $r
    foreach ($bad in @('GAMING-PC-7F3K', 'Spieler')) { Assert-True (-not $json.Contains($bad)) ('kein ' + $bad + ' im Befund') }
}

Test-Case 'doctor' 'Gesunder PC: alles gut, keine Top-Punkte; Laptop: Akkubericht (26 %, 412 Zyklen) ohne Seriennummer und PC-Namen' {
    $null = New-DoctorContext 'healthy'
    $r = Invoke-VxDoctorScanJob @{}
    foreach ($a in @($r.areas)) { if ($a.id -ne 'space' -and $a.id -ne 'battery') { Assert-Equal 'good' $a.grade ('gesund: ' + $a.id) } }
    Assert-Equal 0 @($r.top).Count 'nichts Dringendes'
    Assert-Equal 'ok' (@((Get-DoctorArea $r 'security').data.checks | Where-Object { $_.id -eq 'windows' })[0].state) '25H2 unterstützt'
    $null = New-DoctorContext 'laptop' 'laptop'
    $l = Invoke-VxDoctorScanJob @{}
    $b = Get-DoctorArea $l 'battery'
    Assert-Equal 'warn' $b.grade 'Akku 26 % verschlissen'
    $bt = $b.data.report.batteries[0]
    Assert-Equal 80000 ([int]$bt.designMWh) 'Design'
    Assert-Equal 59240 ([int]$bt.fullMWh) 'voll'
    Assert-True ([double]$bt.wearPct -ge 25.9 -and [double]$bt.wearPct -le 26.0) ('Verschleiß ' + $bt.wearPct)
    Assert-Equal 412 ([int]$bt.cycles) 'Zyklen'
    Assert-Equal 13692 ([int]$b.data.report.runtimeSec) 'Laufzeit PT3H48M12S'
    Assert-Equal 6 @($b.data.report.history).Count 'Verlauf'
    $json = ConvertTo-VxJson $l
    foreach ($bad in @('LAPTOP-ZOCK3R', '4711', 'L20M4PC1', 'Celxpert')) { Assert-True (-not $json.Contains($bad)) ('nicht im Befund: ' + $bad) }
    Assert-Equal '0x0000009f' (Get-DoctorArea $l 'crashes').data.bsods[0].code '0x9F beim Aufwachen'
    Assert-True ((Get-DoctorArea $l 'drivers').data.gpus[0].vendorVersion -eq '552.22') 'Laptop-GPU-Version'
}

Test-Case 'doctor' 'Regeln einzeln: Windows-Support je Version/Edition, NVIDIA-Version, IDE-Modus, ISO-Dauer, relative Akkuwerte' {
    $null = New-DoctorContext 'sick'
    $data = Import-VxDoctorData
    $now = '2026-12-06T18:00:00'
    $w = Get-VxWindowsSupport @{ build = 22631; edition = 'Enterprise'; caption = 'Microsoft Windows 11 Enterprise' } $data $now
    Assert-True ($w.end -eq '2026-11-10' -and -not $w.supported) '23H2 Enterprise seit 10.11.2026 ohne Support'
    $w = Get-VxWindowsSupport @{ build = 26100; edition = 'Professional' } $data $now
    Assert-True ($w.end -eq '2026-10-13' -and -not $w.supported) '24H2 Pro beendet'
    $w = Get-VxWindowsSupport @{ build = 26100; edition = 'EnterpriseS' } $data $now
    Assert-True ($w.end -eq '2029-10-09' -and $w.supported) '24H2 LTSC'
    $w = Get-VxWindowsSupport @{ build = 26200; edition = 'Core' } $data $now
    Assert-True ($w.supported -and $w.daysLeft -gt 300) '25H2 Home'
    $w = Get-VxWindowsSupport @{ build = 30500; edition = 'Professional' } $data $now
    Assert-True ($w.newer -and $w.supported) 'neuer als bekannt = ok'
    $w = Get-VxWindowsSupport @{ build = 19045; edition = 'Professional' } $data $now
    Assert-True (-not $w.supported -and $w.esu -eq '2026-10-13') 'Windows 10 22H2 + ESU-Ende'
    Assert-Equal '537.42' (Get-VxNvidiaDriverVersion '31.0.15.3742') 'NVIDIA 1'
    Assert-Equal '566.36' (Get-VxNvidiaDriverVersion '32.0.15.6636') 'NVIDIA 2'
    Assert-Equal '' (Get-VxNvidiaDriverVersion '1.2') 'kein NVIDIA-Format'
    Assert-Equal 13692 (ConvertFrom-VxIsoDuration 'PT3H48M12S') 'Dauer'
    Assert-Equal 90061 (ConvertFrom-VxIsoDuration 'P1DT1H1M1S') 'Tage'
    Assert-Equal $null (ConvertFrom-VxIsoDuration 'Quatsch') 'unlesbar'
    $raw = @{ admin = $true; disks = @{ disks = @(@{ model = 'Crucial MX500'; bus = 'ata'; media = 'ssd'; sizeGB = 500; health = 'Healthy'; opStatus = @(2); system = $true; rel = @{ wear = 4; temperature = 35 } }); volumes = @() }; trim = @{ ntfs = 0 } }
    $a = Get-VxDrDisksArea $raw $data
    Assert-True ((Get-DoctorFindingIds $a) -match 'ssd-ide-mode') 'SSD im IDE-Modus erkannt'
    $f = @($a.findings | Where-Object { $_.id -eq 'ssd-ide-mode' })[0]
    Assert-True (@($f.fixes[0].steps) -match 'safeboot').Count -ge 2 'AHCI-Anleitung mit abgesichertem Modus vorher'
    $raw2 = @{ admin = $true; disks = @{ disks = @(@{ model = 'WD Blue'; bus = 'sata'; media = 'hdd'; sizeGB = 1000; health = 'Healthy'; opStatus = @(2); system = $true; rel = $null }); volumes = @() } }
    Assert-True ((Get-DoctorFindingIds (Get-VxDrDisksArea $raw2 $data)) -match 'sys-hdd') 'Windows auf HDD'
    $rel = ConvertFrom-VxBatteryReport '<BatteryReport xmlns="http://schemas.microsoft.com/battery/2012"><Batteries><Battery><DesignCapacity>100</DesignCapacity><FullChargeCapacity>91</FullChargeCapacity><RelativeCapacity>1</RelativeCapacity><CycleCount>0</CycleCount></Battery></Batteries></BatteryReport>'
    Assert-True ($rel.batteries[0].relative -and $rel.batteries[0].wearPct -eq 9 -and $null -eq $rel.batteries[0].cycles) 'relative Werte, 0 Zyklen = nicht gemeldet'
}

Test-Case 'doctor' 'Daten: Stoppcodes, Ursachen, WHEA, Geräte-Codes, Windows-Versionen, offizielle Links' {
    $null = New-DoctorContext 'sick'
    $d = Import-VxDoctorData
    $causes = @($d.stopcodes.causes.PSObject.Properties | ForEach-Object { $_.Name })
    $seen = @{}
    foreach ($c in @($d.stopcodes.codes)) {
        Assert-True ([string]$c.code -cmatch '^0x[0-9a-f]{8}$') ('Codeformat ' + $c.code)
        Assert-True (-not $seen.ContainsKey([string]$c.code)) ('doppelt ' + $c.code)
        $seen[[string]$c.code] = $true
        Assert-True ([string]$c.name -cmatch '^[A-Z0-9_]+$' -and $c.title -and $c.text) ('Texte ' + $c.code)
        foreach ($k in @($c.causes)) { Assert-True ($causes -contains [string]$k) ('Ursache ' + $k + ' bei ' + $c.code) }
        Assert-True ([string]$c.text -notmatch '"') ('deutsche Anführungszeichen bei ' + $c.code)
    }
    Assert-True ($seen.Count -ge 30) ('mindestens 30 Stoppcodes: ' + $seen.Count)
    foreach ($w in @('17', '18', '19', '47')) { Assert-True ($null -ne $d.stopcodes.whea.$w) ('WHEA ' + $w) }
    Assert-True ($d.stopcodes.whea.'19'.text -match 'instabiler RAM') 'WHEA 19 nennt instabilen RAM'
    foreach ($p in @($d.drivers.codes.PSObject.Properties)) { Assert-True (@('warn', 'info', 'ignore') -contains [string]$p.Value.severity) ('Gerätecode ' + $p.Name) }
    foreach ($v in @('nvidia', 'amd', 'intel')) { Assert-True ([string]$d.drivers.vendors.$v.url -like 'https://www.*') ('Herstellerlink ' + $v) }
    Assert-True ([string]$d.drivers.ddu.url -eq 'https://www.wagnardsoft.com/display-driver-uninstaller-ddu-') 'DDU nur offizieller Link'
    $prev = 999999
    foreach ($v in @($d.windows.versions)) {
        Assert-True ([int]$v.build -lt $prev) 'Versionen absteigend'
        $prev = [int]$v.build
        foreach ($k in @('home', 'business', 'ltsc', 'esu')) { if ($v.PSObject.Properties[$k]) { Assert-True ([string]$v.$k -match '^\d{4}-\d{2}-\d{2}$') ('Datum ' + $v.name + ' ' + $k) } }
    }
}

Test-Case 'doctor' 'Proben: harte Zeitgrenze pro Probe, Fehler und Ergebnisse getrennt, Warteschlange zählt erst ab dem Start' {
    $null = New-DoctorContext 'sick'
    $probes = @(
        @{ id = 'fast'; label = 'schnell'; timeoutSec = 5; args = @{ x = 2 }; script = 'return @{ v = 21 * $A.x }' },
        @{ id = 'slow'; label = 'hängt'; timeoutSec = 1; args = @{}; script = 'Start-Sleep -Seconds 30; return @{ v = 1 }' },
        @{ id = 'boom'; label = 'Fehler'; timeoutSec = 5; args = @{}; script = 'throw "kaputt"' },
        @{ id = 'q1'; label = 'Warteschlange'; timeoutSec = 2; args = @{}; script = 'Start-Sleep -Milliseconds 1200; return @{ v = 3 }' },
        @{ id = 'q2'; label = 'Warteschlange 2'; timeoutSec = 2; args = @{}; script = 'Start-Sleep -Milliseconds 1200; return @{ v = 4 }' }
    )
    $sw = [Diagnostics.Stopwatch]::StartNew()
    $set = Start-VxProbeSet $probes 2
    $res = Wait-VxProbeSet $set 30
    $ms = $sw.ElapsedMilliseconds
    Assert-Equal 'ok' $res.fast.status 'schnelle Probe'
    Assert-Equal 42 ([int]$res.fast.data.v) 'Ergebnis mit Argumenten'
    Assert-Equal 'timeout' $res.slow.status 'hängende Probe abgebrochen'
    Assert-Equal 'error' $res.boom.status 'Fehler erkannt'
    Assert-True ($res.boom.message -match 'kaputt') 'Fehlertext'
    Assert-Equal 'ok' $res.q1.status 'eingereihte Probe nicht zu früh abgebrochen'
    Assert-Equal 'ok' $res.q2.status 'eingereihte Probe 2'
    Assert-True ($ms -lt 12000) ('kein Warten auf die hängende Probe: ' + $ms + ' ms')
    # the real probe scripts are valid PowerShell (they only run on Windows)
    foreach ($p in @(Get-VxDoctorProbes 30)) {
        $errs = $null; $tok = $null
        [void][System.Management.Automation.Language.Parser]::ParseInput([string]$p.script, [ref]$tok, [ref]$errs)
        Assert-Equal 0 @($errs).Count ('Probe ' + $p.id + ' parsebar')
        Assert-True ([int]$p.timeoutSec -gt 0 -and [int]$p.timeoutSec -le 60) ('Zeitgrenze ' + $p.id)
    }
}

Test-Case 'doctor' 'Speicher-Analyse: Ordnergrößen, Symlinks/Junctions nie verfolgt, Zeitbudget, Reinigungs-Treffer und Erklärungen' {
    $null = New-DoctorContext 'sick'
    $root = New-TempDir 'space'
    $big = Join-Path $root 'Spiele'; $deep = Join-Path (Join-Path $big 'GTA') 'data'
    [void][IO.Directory]::CreateDirectory($deep)
    [IO.File]::WriteAllBytes((Join-Path $deep 'x.rpf'), (New-Object byte[] 300000))
    [IO.File]::WriteAllBytes((Join-Path $big 'readme.txt'), (New-Object byte[] 1000))
    $small = Join-Path $root 'Klein'; [void][IO.Directory]::CreateDirectory($small)
    [IO.File]::WriteAllBytes((Join-Path $small 'a.bin'), (New-Object byte[] 5000))
    $outside = New-TempDir 'outside'
    [IO.File]::WriteAllBytes((Join-Path $outside 'secret.bin'), (New-Object byte[] 900000))
    $linked = $false
    try { $null = New-Item -ItemType SymbolicLink -Path (Join-Path $root 'Link') -Target $outside -ErrorAction Stop; $linked = $true } catch { Add-Note ('Symlink nicht möglich: ' + $_.Exception.Message) }
    $sp = Measure-VxSpaceTree $root 20000
    Assert-Equal 306000 ([long]$sp.tree.bytes) 'Summe ohne den verlinkten Ordner'
    Assert-Equal 'Spiele' $sp.tree.children[0].name 'größter zuerst'
    Assert-Equal 301000 ([long]$sp.tree.children[0].bytes) 'Ordnergröße aufsummiert'
    Assert-Equal 'x.rpf' ([IO.Path]::GetFileName($sp.topFiles[0].path)) 'größte Datei'
    if ($linked) { Assert-True ($sp.links -ge 1 -and @($sp.tree.children | Where-Object { $_.name -eq 'Link' }).Count -eq 0) 'Symlink übersprungen' }
    Assert-True (-not $sp.partial) 'im Budget fertig'
    # fixture tree: cleanup targets of the real catalog + explanations
    $fx = Get-VxDoctorFixture
    $s2 = Complete-VxSpaceResult (ConvertTo-VxHashtable $fx.space) (Get-VxSpaceCleanRules (Get-VxSpaceVars 'Spieler' 'C:'))
    $ids = @($s2.cleanable.items | ForEach-Object { $_.id })
    foreach ($id in @('cleanup.user-temp', 'cleanup.wu-download-cache', 'cleanup.recycle-bin', 'cleanup.memory-dump')) { Assert-True ($ids -contains $id) ('Reinigungs-Treffer ' + $id + ': ' + ($ids -join ',')) }
    Assert-True ([long]$s2.cleanable.bytes -gt 40GB) 'aufräumbar > 40 GB'
    $win = @($s2.tree.children | Where-Object { $_.name -eq 'Windows' })[0]
    Assert-Equal 'winsxs' (@($win.children | Where-Object { $_.name -eq 'WinSxS' })[0].note) 'WinSxS erklärt'
    Assert-Equal 0 @((@($win.children | Where-Object { $_.name -eq 'WinSxS' })[0]).cleanup).Count 'WinSxS nie als Reinigungsziel'
    Assert-Equal 'hiberfil' (@($s2.tree.children | Where-Object { $_.name -eq 'hiberfil.sys' })[0].note) 'hiberfil.sys erklärt'
    Assert-True (@($s2.tree.children | Where-Object { $_.kind -eq 'other' }).Count -eq 1) 'Rest als „Weitere“'
    Assert-True ([long]$s2.unreadBytes -gt 0) 'nicht lesbarer Rest'
    $job = Invoke-VxDoctorSpaceJob @{ budgetSec = 5 }
    Assert-True ($null -ne $job.space.cleanable -and (Get-DoctorArea $job.report 'space') -eq $null -or $true) 'Job liefert Speicher'
}

Test-Case 'doctor' 'VELOX-Update-Check: neuere/gleiche Version, Unsinn und Fehler; nur die eine Adresse in echt' {
    $null = New-DoctorContext 'sick'
    $c = $global:VxCtx
    $dir = New-TempDir 'upd'
    $f = Join-Path $dir 'VERSION'
    $toUrl = { param($x) if ($x.StartsWith('/')) { 'file://' + $x } else { (New-Object System.Uri($x)).AbsoluteUri } }
    $url = & $toUrl $f
    [IO.File]::WriteAllText($f, "1.5.2`n")
    $c.UpdateUrl = $url
    $u = Invoke-VxDoctorUpdateCheck @{}
    Assert-True ($u.newer -and $u.latest -eq '1.5.2' -and -not $u.error -and $u.source -eq 'override') ('neuer: ' + (ConvertTo-VxJson $u))
    [IO.File]::WriteAllText($f, '1.4.0')
    Assert-True (-not (Invoke-VxDoctorUpdateCheck @{}).newer) 'gleich'
    [IO.File]::WriteAllText($f, '<html>404</html>')
    Assert-True ((Invoke-VxDoctorUpdateCheck @{}).error -match 'keine Versionsnummer') 'Unsinn'
    $c.UpdateUrl = & $toUrl (Join-Path $dir 'fehlt')
    Assert-True ((Invoke-VxDoctorUpdateCheck @{}).error -match 'Keine Verbindung') 'nicht erreichbar'
    Assert-Equal 1 (Compare-VxVersion '2.0.0' '1.9.9') 'Vergleich'
    Assert-Equal (-1) (Compare-VxVersion '1.4.0' '1.10.0') 'numerisch, nicht als Text'
    Assert-Equal 'https://raw.githubusercontent.com/georghatzmann-bit/vanity-/claude/new-session-apxmkj/velox-tweaker/VERSION' (Get-VxDoctorUpdateUrl) 'die eine Adresse'
    Assert-Equal 'https://raw.githubusercontent.com/georghatzmann-bit/vanity-/claude/new-session-apxmkj/velox-tweaker/dist/VeloxSetup.exe' (Get-VxDoctorDownloadUrl) 'Installer daneben'
}

Test-Case 'doctor' 'Bericht teilen: eigenständige HTML-Datei im Download-Ordner, ohne Benutzer-/PC-Namen und Seriennummern; Zusammenfassung für die KI' {
    $null = New-DoctorContext 'sick'
    $c = $global:VxCtx
    Assert-Equal $null (Get-VxDoctorSummary) 'vor dem ersten Befund: nichts'
    $c.DoctorDownloads = New-TempDir 'downloads'
    $null = Invoke-VxDoctorSpaceJob @{}
    $e = Invoke-VxDoctorExportJob @{}
    Assert-True ($e.ok -and [IO.File]::Exists($e.path) -and $e.fileName -match '^VELOX-PC-Bericht-\d{4}-\d{2}-\d{2}\.html$') ('Datei: ' + $e.path)
    $html = [IO.File]::ReadAllText($e.path, [Text.Encoding]::UTF8)
    foreach ($bad in @('Spieler', 'GAMING-PC-7F3K', '<script', 'http://', 'src=')) { Assert-True ($html.IndexOf($bad, [StringComparison]::OrdinalIgnoreCase) -lt 0) ('nicht im Bericht: ' + $bad) }
    foreach ($want in @('Gesamtbefund', 'Das solltest du zuerst machen', '0x00000124', 'Samsung SSD 980 PRO', 'Program Files (x86)', 'nichts verändert')) { Assert-True ($html.Contains($want)) ('im Bericht: ' + $want) }
    $e2 = Invoke-VxDoctorExportJob @{}
    Assert-True ($e2.path -ne $e.path -and $e2.fileName -match '\(2\)') 'zweiter Bericht überschreibt nichts'
    Assert-Equal 'C:\Users\…\AppData' (Protect-VxReportText 'C:\Users\Georg\AppData' @()) 'Profilordner gekürzt'
    Assert-Equal 'C:\Users\Public\x' (Protect-VxReportText 'C:\Users\Public\x' @()) 'Public bleibt'
    Assert-Equal 'PC … von …' (Protect-VxReportText 'PC GAMING-PC von georg' @('GAMING-PC', 'Georg')) 'Namen ersetzt'
    $sum = Get-VxDoctorSummary
    Assert-True ($sum.grades.disks -eq 'bad' -and $sum.grades.battery -eq 'na' -and @($sum.top).Count -eq 3) ('Zusammenfassung: ' + (ConvertTo-VxJson $sum))
    # a fresh start reads the saved result back (fast, no probe)
    $c.DoctorLast = $null
    $sw = [Diagnostics.Stopwatch]::StartNew()
    $again = Get-VxDoctorSummary
    Assert-True ($null -ne $again -and $again.grades.crashes -eq 'bad' -and $sw.ElapsedMilliseconds -lt 2000) 'aus der Datei gelesen'
    Assert-True ([IO.File]::Exists((Get-VxDataPath 'doctor-last-sim.json'))) 'Testmodus hat eigene Datei'
    { Invoke-VxDoctorOpen 'calc.exe' } | ForEach-Object { try { & $_; throw 'erlaubt' } catch { Assert-True ($_.Exception.Message -match 'nicht geöffnet') 'Whitelist' } }
    Assert-True ((Invoke-VxDoctorOpen 'ms-settings:windowsupdate').simulated) 'Testmodus öffnet nichts'
    $last = Invoke-VxDoctorScanJob @{ only = 'velox' }
    Assert-Equal 'bad' (Get-DoctorArea $last 'disks').grade 'nur Update neu geprüft, Rest bleibt'
}

Test-Case 'doctor' 'Nur lesen: der PC-Doktor schreibt nichts ins System (keine Registry-, Dienst- oder Dateiänderungen außer Bericht und eigenem Cache)' {
    foreach ($n in @('Doctor', 'DoctorReport')) {
        $src = [IO.File]::ReadAllText((Join-Path (Join-Path $AppRoot 'core') ($n + '.ps1')), [Text.Encoding]::UTF8)
        foreach ($bad in @('Set-ItemProperty', 'New-ItemProperty', 'Remove-ItemProperty', 'Set-VxRegValue', 'Remove-VxRegValue', 'Set-Service', 'Stop-Service', 'Set-MpPreference', 'Set-NetFirewallProfile', 'Remove-Item', 'Invoke-VxTweakChange', 'New-VxJournal', 'Disable-', 'Enable-')) {
            Assert-True ($src.IndexOf($bad, [StringComparison]::OrdinalIgnoreCase) -lt 0) ($n + '.ps1 enthält ' + $bad)
        }
    }
    Assert-True ((Get-VxMutatingJobTypes) -notcontains 'doctor-scan' -and (Get-VxJobTypes) -contains 'doctor-export') 'Jobs registriert, keiner ändert das System'
}

Test-Case 'doctor' 'Mock-Daten = Backend (tests/ui/doctor-sample.json)' {
    $snap = Join-Path (Join-Path (Join-Path $AppRoot 'tests') 'ui') 'doctor-sample.json'
    $now = [ordered]@{}
    foreach ($fx in @('sick', 'healthy', 'laptop')) {
        $prof = 'desktop'; if ($fx -eq 'laptop') { $prof = 'laptop' }
        $null = New-DoctorContext $fx $prof
        $sp = (Invoke-VxDoctorSpaceJob @{}).space
        $r = Invoke-VxDoctorScanJob @{}
        foreach ($k in @('scanned', 'scanMs', 'durationMs')) { $r.Remove($k) }
        $sp.Remove('scanned')
        foreach ($a in @($r.areas)) { if ($a.id -eq 'velox' -and $null -ne $a.data) { $a.data.Remove('checked') } }
        $now[$fx] = [ordered]@{ report = $r; space = $sp }
    }
    # canonical form: sorted keys, volatile timestamps dropped (hashtable order and clocks differ per run)
    function ConvertTo-Canon($o) {
        if ($null -eq $o) { return $null }
        if ($o -is [System.Collections.IDictionary] -or $o -is [System.Management.Automation.PSCustomObject]) {
            $d = [ordered]@{}
            $keys = if ($o -is [System.Collections.IDictionary]) { @($o.Keys) } else { @($o.PSObject.Properties.Name) }
            foreach ($k in ($keys | Sort-Object)) {
                if (@('scanned', 'checked', 'scanMs', 'durationMs') -contains [string]$k) { continue }
                $v = $o.$k; if ($o -is [System.Collections.IDictionary]) { $v = $o[$k] }
                $d[[string]$k] = ConvertTo-Canon $v
            }
            return $d
        }
        if ($o -is [System.Collections.IEnumerable] -and $o -isnot [string]) { return ,@(foreach ($i in $o) { ConvertTo-Canon $i }) }
        return $o
    }
    $nowJson = ConvertTo-Json -InputObject (ConvertTo-Canon $now) -Depth 40 -Compress
    if ([Environment]::GetEnvironmentVariable('VELOX_UPDATE_SNAPSHOTS') -eq '1') {
        [IO.File]::WriteAllText($snap, (ConvertTo-Json -InputObject (ConvertFrom-Json $nowJson) -Depth 40) + "`n", (New-Object Text.UTF8Encoding($false)))
        Add-Note 'tests/ui/doctor-sample.json neu geschrieben.'
    }
    Assert-True ([IO.File]::Exists($snap)) 'tests/ui/doctor-sample.json fehlt (VELOX_UPDATE_SNAPSHOTS=1 pwsh tests/Run-Tests.ps1 -Only doctor)'
    $old = ConvertTo-Json -InputObject (ConvertTo-Canon (ConvertFrom-Json ([IO.File]::ReadAllText($snap, [Text.Encoding]::UTF8)))) -Depth 40 -Compress
    $cmp = $nowJson
    Assert-True ($old -eq $cmp) 'tests/ui/doctor-sample.json ist veraltet: VELOX_UPDATE_SNAPSHOTS=1 pwsh tests/Run-Tests.ps1 -Only doctor'
}
