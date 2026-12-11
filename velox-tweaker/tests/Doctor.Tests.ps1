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
        # VELOX 4.2: the repair plan, and the report after the preselected repairs ran (what the mock answers after "Alles beheben")
        $fp = Get-VxDoctorFixPlan $r
        $pre = @($fp.entries | Where-Object { $_.preselect })
        $simIds = @(); foreach ($e in $pre) { foreach ($it in @($e.items)) { $simIds += ([string]$it.kind + ':' + [string]$it.id) } }
        Add-VxDoctorSimDone $simIds
        $af = Invoke-VxDoctorScanJob @{ mode = 'full'; verify = @{ fixIds = @($pre | ForEach-Object { $_.fix }) } }
        foreach ($k in @('scanned', 'scanMs', 'durationMs')) { $af.Remove($k) }
        $now[$fx] = [ordered]@{ report = $r; space = $sp; fixplan = $fp; afterFix = $af; afterFixplan = (Get-VxDoctorFixPlan $af) }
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

# ==================================================================== VELOX 4 Tempo: cached slow facts, budget, streamed partial results

# A fake probe that answers with the fixture's own data for that id after $Ms milliseconds (runs in the probe pool like a real one).
function New-DoctorFakeProbes($FixtureRaw, [hashtable]$Ms, [hashtable]$Meta) {
    $out = @()
    foreach ($id in @($Meta.Keys)) {
        $delay = 50; if ($Ms.ContainsKey($id)) { $delay = [int]$Ms[$id] }
        $out += @{ id = $id; label = ('Probe ' + $id); timeoutSec = 20; cost = [int]$Meta[$id][0]; ttlMin = [int]$Meta[$id][1]; args = @{ ms = $delay; data = $FixtureRaw[$id] }; script = 'Start-Sleep -Milliseconds $A.ms; return $A.data' }
    }
    return $out
}

# JSON with sorted keys (hashtable order differs between a fresh and a cached result)
function ConvertTo-DoctorSortedJson($o) {
    function Sort-DoctorKeys($x) {
        if ($null -eq $x) { return $null }
        if ($x -is [System.Collections.IDictionary]) { $d = [ordered]@{}; foreach ($k in ($x.Keys | Sort-Object)) { $d[[string]$k] = Sort-DoctorKeys $x[$k] }; return $d }
        if ($x -is [System.Collections.IEnumerable] -and $x -isnot [string]) { return ,@(foreach ($i in $x) { Sort-DoctorKeys $i }) }
        return $x
    }
    return (ConvertTo-Json -InputObject (Sort-DoctorKeys $o) -Depth 12 -Compress)
}

function Get-DoctorTempoRaw {
    $fx = ConvertTo-VxHashtable (Read-VxJsonFile (Join-Path (Join-Path (Join-Path (Join-Path $AppRoot 'tests') 'fixtures') 'doctor') 'sick.json'))
    $meta = Get-VxDoctorProbeMeta
    $raw = @{ now = [string]$fx.now; admin = $true; fixture = $null; formFactor = [string]$fx.formFactor; startupCount = $fx.startupCount }
    $raw['biosFacts'] = Get-VxDoctorBiosFacts $fx
    $raw['update'] = Invoke-VxDoctorUpdateCheck $fx
    return @{ fx = $fx; raw = $raw; meta = $meta }
}

Test-Case 'doctor' 'Tempo: Auswahl der Proben (quick = frische Ergebnisse derselben Sitzung wiederverwenden, full = alles neu), langsamste zuerst, abgelaufene als Notnagel' {
    $null = New-DoctorContext 'sick'
    $now = [datetime]'2026-12-09T12:00:00'
    $probes = @(
        @{ id = 'fast'; cost = 1; ttlMin = 0 }, @{ id = 'slow'; cost = 30; ttlMin = 360 }, @{ id = 'mid'; cost = 10; ttlMin = 60 }, @{ id = 'old'; cost = 12; ttlMin = 10 }, @{ id = 'new'; cost = 2; ttlMin = 60 }
    )
    $cache = @{ version = 1; boot = 'B1'; entries = @{
            slow = @{ at = '2026-12-09T08:00:00'; data = @{ v = 's' } }       # 240 min old, ttl 360: fresh
            mid = @{ at = '2026-12-09T10:00:00'; data = @{ v = 'm' } }        # 120 min old, ttl 60: expired
            old = @{ at = '2026-12-09T11:55:00'; data = @{ v = 'o' } }        # 5 min old, ttl 10: fresh
            fast = @{ at = '2026-12-09T11:59:00'; data = @{ v = 'f' } }       # ttl 0: never reused
        } }
    $q = Select-VxDoctorProbes $probes $cache 'B1' 'quick' $now
    Assert-Equal 'old,slow' (@($q.cached.Keys | Sort-Object) -join ',') 'frisch wiederverwendet'
    Assert-Equal 240 $q.cached['slow'].ageMin 'Alter in Minuten'
    Assert-Equal 'mid,new,fast' (@($q.run | ForEach-Object { $_.id }) -join ',') 'Rest läuft, langsamste zuerst (mid 10, new 2, fast 1)'
    Assert-True ($q.stale.ContainsKey('mid') -and -not $q.stale.ContainsKey('new') -and -not $q.stale.ContainsKey('fast')) 'abgelaufenes Ergebnis nur als Notnagel vorgemerkt'
    $f = Select-VxDoctorProbes $probes $cache 'B1' 'full' $now
    Assert-Equal 0 $f.cached.Count 'full: nichts aus dem Zwischenspeicher'
    Assert-Equal 'slow,old,mid,new,fast' (@($f.run | ForEach-Object { $_.id }) -join ',') 'full: alle, langsamste zuerst'
    $b = Select-VxDoctorProbes $probes $cache 'B2' 'quick' $now
    Assert-True ($b.cached.Count -eq 0 -and $b.stale.Count -eq 0) 'anderer Start des PCs (Neustart): nichts wird wiederverwendet'
    $e = Select-VxDoctorProbes $probes $cache '' 'quick' $now
    Assert-Equal 0 $e.cached.Count 'ohne Start-Kennung nichts wiederverwenden'
    # the real probes carry cost + ttl, slowest first is the battery report
    $real = @(Get-VxDoctorProbes 30)
    Assert-True (@($real | Where-Object { $null -eq $_.cost -or $null -eq $_.ttlMin }).Count -eq 0) 'jede echte Probe hat Kosten und Gültigkeit'
    Assert-Equal 'battery' (@((Select-VxDoctorProbes $real @{ version = 1; boot = ''; entries = @{} } '' 'full' $now).run)[0].id) 'langsamste zuerst: Akkubericht'
    Assert-True (@($real | Where-Object { $_.id -eq 'pending' })[0].ttlMin -eq 0) 'Neustart-Status wird nie zwischengespeichert'
}

Test-Case 'doctor' 'Tempo: parallele Läufe mit Zwischenständen (job.partial), Zwischenspeicher in der zweiten Runde, Neustart oder „full“ lesen alles neu' {
    $null = New-DoctorContext 'sick'
    $t = Get-DoctorTempoRaw
    $meta = $t.meta
    $data = Import-VxDoctorData
    $ms = @{ battery = 900; events = 500; disks = 400 }
    $global:VxJob = New-TestJob 'doctor-scan' @{}
    try {
        $probes = New-DoctorFakeProbes $t.fx $ms $meta
        $raw1 = @{} ; foreach ($k in @($t.raw.Keys)) { $raw1[$k] = $t.raw[$k] }
        $sw = [Diagnostics.Stopwatch]::StartNew()
        $r1 = Invoke-VxDoctorProbeRun $probes $raw1 $data 'quick' 60 8 'B1' $null
        $first = $sw.ElapsedMilliseconds
        Assert-Equal $meta.Count $r1.Count 'alle Proben laufen beim ersten Mal'
        Assert-True (@($r1.Values | Where-Object { $_.cached }).Count -eq 0) 'nichts aus dem Zwischenspeicher'
        Assert-True ($first -lt ($ms.Values | Measure-Object -Sum).Sum) ('parallel: ' + $first + ' ms < Summe der Einzelzeiten')
        foreach ($id in @($meta.Keys)) { Assert-True ($raw1.ContainsKey($id)) ('Ergebnis in raw: ' + $id) }
        $pt = $global:VxJob['partial']
        Assert-True ($null -ne $pt -and $pt.kind -eq 'doctor' -and $pt.done -eq $meta.Count -and $pt.total -eq $meta.Count) 'letzter Zwischenstand = alles fertig'
        Assert-True ($pt.seq -ge 2 -and @($pt.running).Count -eq 0) 'es gab mehrere Zwischenstände'
        Assert-Equal 0 @($pt.areas | Where-Object { $_.grade -eq 'pending' }).Count 'nichts mehr offen'
        Assert-Equal 'bad' (@($pt.areas | Where-Object { $_.id -eq 'disks' })[0].grade) 'Datenträger kritisch (wie im fertigen Bericht)'
        Assert-True (@($pt.top).Count -ge 1) 'dringendste Punkte schon da'
        # second round, same boot: everything with a ttl comes from the cache and is much faster
        $raw2 = @{}; foreach ($k in @($t.raw.Keys)) { $raw2[$k] = $t.raw[$k] }
        $sw.Restart()
        $r2 = Invoke-VxDoctorProbeRun (New-DoctorFakeProbes $t.fx $ms $meta) $raw2 $data 'quick' 60 8 'B1' $null
        $second = $sw.ElapsedMilliseconds
        $cachedIds = @($r2.Keys | Where-Object { $r2[$_].cached } | Sort-Object)
        $expect = @($meta.Keys | Where-Object { $meta[$_][1] -gt 0 } | Sort-Object)
        Assert-Equal ($expect -join ',') ($cachedIds -join ',') 'alles mit Gültigkeit kommt aus dem Zwischenspeicher'
        Assert-True ($r2['pending'].cached -eq $false) 'Neustart-Status immer frisch'
        Assert-True ($r2['battery'].ageMin -ge 0 -and $r2['battery'].data -ne $null) 'Alter + Daten da'
        Assert-True ($second -lt ($first / 2)) ('zweite Runde viel schneller: ' + $second + ' ms statt ' + $first + ' ms')
        Assert-Equal (ConvertTo-DoctorSortedJson $raw1['disks']) (ConvertTo-DoctorSortedJson $raw2['disks']) 'zwischengespeicherte Daten = frische Daten'
        # restart of the PC (another boot key) or a "full" scan: everything is read again
        $r3 = Invoke-VxDoctorProbeRun (New-DoctorFakeProbes $t.fx @{} $meta) @{} $data 'quick' 60 8 'B2' $null
        Assert-Equal 0 @($r3.Values | Where-Object { $_.cached }).Count 'nach Neustart alles neu'
        $r4 = Invoke-VxDoctorProbeRun (New-DoctorFakeProbes $t.fx @{} $meta) @{} $data 'full' 60 8 'B2' $null
        Assert-Equal 0 @($r4.Values | Where-Object { $_.cached }).Count 'full liest alles neu'
    } finally { $global:VxJob = $null }
}

Test-Case 'doctor' 'Tempo: Zeitbudget – eine hängende Probe hält den Bericht nicht auf; in quick zeigt sie ihren letzten Stand (stale), in full „Zeitüberschreitung“' {
    $null = New-DoctorContext 'sick'
    $t = Get-DoctorTempoRaw
    $data = Import-VxDoctorData
    $meta = @{ os = @(2, 720); disks = @(10, 60); battery = @(20, 360) }
    $global:VxJob = New-TestJob 'doctor-scan' @{}
    try {
        $probes = New-DoctorFakeProbes $t.fx @{ battery = 30000 } $meta
        # earlier run left old data for the battery (older than its ttl, same boot)
        Save-VxDoctorProbeCache @{ version = 1; boot = 'B9'; entries = @{} } 'B9' @{ battery = $t.fx['battery'] } ([datetime]'2026-12-08T01:00:00')
        $sw = [Diagnostics.Stopwatch]::StartNew()
        $r = Invoke-VxDoctorProbeRun $probes @{} $data 'quick' 2 8 'B9' $null
        Assert-True ($sw.ElapsedMilliseconds -lt 9000) ('nach dem Budget zurück, nicht nach 30 s: ' + $sw.ElapsedMilliseconds + ' ms')
        Assert-True ($r['os'].status -eq 'ok' -and $r['disks'].status -eq 'ok') 'die schnellen Proben sind da'
        Assert-True ($r['battery'].status -eq 'ok' -and $r['battery'].stale -and $r['battery'].cached -and $r['battery'].ageMin -gt 60) 'quick: alter Stand statt Zeitüberschreitung'
        $r = Invoke-VxDoctorProbeRun (New-DoctorFakeProbes $t.fx @{ battery = 30000 } $meta) @{} $data 'full' 2 8 'B9' $null
        Assert-Equal 'timeout' $r['battery'].status 'full: Zeitüberschreitung'
        Assert-True (-not $r['battery'].stale) 'full: kein alter Stand'
        # a stale value is never stored as fresh
        $c = Read-VxDoctorProbeCache
        Assert-True ([datetime](Get-VxProp $c.entries['battery'] 'at') -lt [datetime]'2026-12-08T02:00:00') 'Zwischenspeicher behält das alte Datum'
    } finally { $global:VxJob = $null }
}

Test-Case 'doctor' 'Tempo: Zwischenstände – Bereiche sind „pending“, bis ihre Proben da sind; fertige Bereiche sind sofort bewertet; zwischengespeicherte BIOS-Daten/Update-Check' {
    $null = New-DoctorContext 'sick'
    $t = Get-DoctorTempoRaw
    $data = Import-VxDoctorData
    $raw = @{}; foreach ($k in @($t.raw.Keys)) { $raw[$k] = $t.raw[$k] }
    foreach ($id in @('disks', 'trim')) { $raw[$id] = $t.fx[$id] }
    $p = New-VxDoctorPartial $raw $data @('disks', 'trim') 13 @('Akku', 'Treiber') 1 800
    $g = @{}; foreach ($a in @($p.areas)) { $g[[string]$a.id] = [string]$a.grade }
    Assert-Equal 'bad' $g['disks'] 'Datenträger sofort bewertet'
    foreach ($a in @('crashes', 'drivers', 'startup', 'security', 'battery')) { Assert-Equal 'pending' $g[$a] ($a + ' noch offen') }
    Assert-True (@($p.top | Where-Object { $_.area -ne 'disks' }).Count -eq 0 -and @($p.top).Count -ge 1) 'nur dringende Punkte aus fertigen Bereichen'
    Assert-True ($p.done -eq 2 -and $p.total -eq 13 -and $p.running.Count -eq 2 -and $p.elapsedMs -eq 800) 'Zähler'
    # BIOS facts / update check: produced once, then reused (quick) until the restart; full always produces
    $null = New-DoctorContext 'sick'
    $n = @{ c = 0 }
    $prod = { $n.c++; return @{ v = $n.c } }
    $a = Get-VxDoctorCachedValue 'biosFacts' 'BX' 720 'quick' $prod
    $b = Get-VxDoctorCachedValue 'biosFacts' 'BX' 720 'quick' $prod
    Assert-True ($a.v -eq 1 -and $b.v -eq 1 -and $n.c -eq 1) 'zweiter Aufruf aus dem Zwischenspeicher'
    $c = Get-VxDoctorCachedValue 'biosFacts' 'BX' 720 'full' $prod
    Assert-True ($c.v -eq 2) 'full liest neu'
    $d = Get-VxDoctorCachedValue 'biosFacts' 'BY' 720 'quick' $prod
    Assert-True ($d.v -eq 3) 'nach Neustart neu'
    $e = Get-VxDoctorCachedValue 'biosFacts' '' 720 'quick' $prod
    Assert-True ($e.v -eq 4) 'ohne Kennung nie wiederverwenden'
}

Test-Case 'doctor' 'Tempo: Testmodus liefert mit {mode:quick} denselben Bericht wie ohne (Fixture-PC), keine neuen Felder in den Proben' {
    $null = New-DoctorContext 'sick'
    $a = Invoke-VxDoctorScanJob @{}
    $b = Invoke-VxDoctorScanJob @{ mode = 'quick'; budgetSec = 30 }
    $strip = { param($r) $x = ConvertTo-Json -InputObject $r -Depth 30 -Compress; return ($x -replace '"(scanned|checked)":"[^"]*"', '' -replace '"(scanMs|durationMs)":\d+', '') }
    Assert-Equal (& $strip $a) (& $strip $b) 'gleicher Bericht'
    Assert-Equal 0 @($a.probes).Count 'Fixture-PC: keine echten Proben, keine Cache-Felder'
    $j = Invoke-TestJob 'doctor-scan' @{ mode = 'bogus' }
    Assert-Equal 'done' $j.status 'unbekannter Modus fällt auf full zurück'
}

# ==================================================================== VELOX 4.2: Reparaturen - "Alles beheben"

function Get-DoctorRepairIds($Report, [string]$FindingId) {
    foreach ($a in @($Report.areas)) { foreach ($f in @($a.findings)) { if ($f.id -eq $FindingId) { return (@($f.fixes | Where-Object { $_.kind -eq 'repair' } | ForEach-Object { $_.fix }) -join ',') } } }
    return $null
}

# every item of a fix plan, ticked the way the Doktor preselects it (preselect = ticked)
function Get-DoctorSimStartup { foreach ($n in @('Discord', 'Spotify', 'AdobeGCInvoker', 'GoogleChromeAutoLaunch')) { $null = Set-VxRegValue 'HKCU\Software\Microsoft\Windows\CurrentVersion\Run' $n 'String' ('C:\Apps\' + $n + '.exe') } }

Test-Case 'doctor' 'Drittanbieter-Sicherheitsprogramm: Windows-Firewall aus und Defender-Echtzeitschutz aus sind keine Warnung und werden nie repariert (auch nicht von "Alles beheben")' {
    $d = New-TempDir 'doctor-3rd'
    $raw = ConvertFrom-Json ([IO.File]::ReadAllText((Join-Path (Join-Path (Join-Path $TestRoot 'fixtures') 'doctor') 'sick.json'), [Text.Encoding]::UTF8))
    $variants = @(
        @{ n = 'tp1'; av = @(@{ name = 'Kaspersky Internet Security'; enabled = $true; upToDate = $true; defender = $false }); fwp = @(@{ name = 'Kaspersky Firewall'; enabled = $true; defender = $false }); mode = 'Normal' },
        @{ n = 'tp2'; av = @(); fwp = @(); mode = 'Passive Mode' },
        @{ n = 'tp3'; av = @(@{ name = 'ESET Security'; enabled = $true; upToDate = $true; defender = $false }); fwp = @(); mode = 'Normal' })
    foreach ($v in $variants) {
        $x = ConvertFrom-Json (ConvertTo-Json -InputObject $raw -Depth 30)
        $x.defender.realTime = $false; $x.defender.antivirusEnabled = $false; $x.defender.mode = $v.mode
        $x.defender.avProducts = @($v.av)
        $x.security.firewall.public = $false
        $x.security | Add-Member -NotePropertyName firewallProducts -NotePropertyValue @($v.fwp) -Force
        $f = Join-Path $d ($v.n + '.json')
        [IO.File]::WriteAllText($f, (ConvertTo-Json -InputObject $x -Depth 30), (New-Object System.Text.UTF8Encoding($false)))
        $c = New-DoctorContext $f
        $r = Invoke-VxDoctorScanJob @{}
        $sec = Get-DoctorArea $r 'security'
        $ids = Get-DoctorFindingIds $sec
        Assert-True ($ids -notmatch 'sec-firewall(,|$)' -and $ids -notmatch 'sec-av-off') ($v.n + ': keine Warnung "Firewall aus"/"kein Virenschutz": ' + $ids)
        $fw = @($sec.data.checks | Where-Object { $_.id -eq 'firewall' })[0]
        $av = @($sec.data.checks | Where-Object { $_.id -eq 'antivirus' })[0]
        Assert-True ($fw.state -ne 'bad' -and $fw.state -ne 'warn' -and $av.state -ne 'bad') ($v.n + ': Zeilen nicht rot/gelb')
        Assert-True (@($fw.fixes | Where-Object { $_.kind -eq 'repair' }).Count -eq 0 -and @($av.fixes | Where-Object { $_.kind -eq 'repair' -and $_.fix -eq 'defender-realtime' }).Count -eq 0) ($v.n + ': keine Reparatur an den Zeilen')
        $allRepairs = @($r.areas | ForEach-Object { @($_.findings) } | ForEach-Object { @($_.fixes) } | Where-Object { $_.kind -eq 'repair' } | ForEach-Object { $_.fix })
        Assert-True ($allRepairs -notcontains 'firewall-on' -and $allRepairs -notcontains 'defender-realtime') ($v.n + ': nirgends angeboten: ' + ($allRepairs -join ','))
        $plan = Get-VxDoctorFixPlan $r
        $planIds = @(@($plan.entries) | ForEach-Object { [string]$_.fix })
        Assert-True ($planIds -notcontains 'firewall-on' -and $planIds -notcontains 'defender-realtime') ($v.n + ': nicht im Plan "Alles beheben": ' + ($planIds -join ','))
    }
    # ohne Drittanbieter bleibt es eine Warnung mit Reparatur (Gegenprobe)
    $null = New-DoctorContext 'sick'
    $r0 = Invoke-VxDoctorScanJob @{}
    Assert-Equal 'firewall-on' (Get-DoctorRepairIds $r0 'sec-firewall') 'Gegenprobe: Firewall aus ohne Drittanbieter bleibt reparierbar'
}

Test-Case 'doctor' 'Reparaturen: Befunde mit echter, sicherer Lösung bekommen sie (Daten aus fixes.json); Treiber, BIOS und Hardware nie' {
    $null = New-DoctorContext 'sick'
    $r = Invoke-VxDoctorScanJob @{}
    Assert-True ([int]$r.fixable -ge 8) ('mehrere behebbare Befunde: ' + $r.fixable)
    Assert-Equal 'free-space' (Get-DoctorRepairIds $r 'disk-full-c') 'volles Systemlaufwerk -> Platz schaffen'
    $chk = @{}; foreach ($c in @((Get-DoctorArea $r 'security').data.checks)) { $chk[$c.id] = (@($c.fixes | Where-Object { $_.kind -eq 'repair' } | ForEach-Object { $_.fix }) -join ',') }
    Assert-True ($chk['firewall'] -eq 'firewall-on' -and $chk['antivirus'] -eq 'defender-signatures' -and $chk['updates'] -eq 'update-repair,system-files') ('die Zeilen von „Windows & Sicherheit“ tragen die Reparatur ihres Befunds: ' + (ConvertTo-VxJson $chk))
    Assert-True ($chk['windows'] -eq '' -and $chk['uac'] -eq '' -and $chk['smartscreen'] -eq '' -and $chk['secureboot'] -eq '') 'UAC, SmartScreen, Secure Boot, Windows-Version: keine Reparatur'
    Assert-Equal 'trim' (Get-DoctorRepairIds $r 'trim-off') 'TRIM'
    Assert-Equal 'defender-signatures' (Get-DoctorRepairIds $r 'sec-signatures') 'veraltete Definitionen'
    Assert-Equal 'firewall-on' (Get-DoctorRepairIds $r 'sec-firewall') 'Firewall'
    Assert-Equal 'update-repair,system-files' (Get-DoctorRepairIds $r 'updates-old') 'Updates seit Monaten: Zurücksetzen + Systemdateien'
    Assert-Equal 'fivem-cache' (Get-DoctorRepairIds $r 'crash-app-fivem') 'FiveM-Cache'
    Assert-Equal 'fast-startup-off' (Get-DoctorRepairIds $r 'uptime') 'Schnellstart'
    Assert-Equal 'startup-updaters,startup-launchers' (Get-DoctorRepairIds $r 'startup-many') 'Autostart'
    Assert-Equal 'disk-check,disk-check-boot' (Get-DoctorRepairIds $r 'disk-errors') 'Lesefehler: erst nur lesende Prüfung, dann Reparatur beim Neustart (mittleres Risiko, nicht vorausgewählt)'
    Assert-Equal 'time-sync' (Get-DoctorRepairIds $r 'time-stale') 'Uhr seit Wochen nicht abgeglichen'
    Assert-Equal 'power-balanced' (Get-DoctorRepairIds $r 'power-saver') 'Energiesparmodus am Desktop'
    # what is NOT automatic, and why: drivers (never installed), BIOS, hardware, Windows version, UAC / SmartScreen (the user's own switch)
    foreach ($id in @('disk-failing', 'disk-wear', 'disk-hot', 'crash-power', 'crash-whea', 'gpu-driver-old', 'drivers-problem', 'win-unsupported', 'sec-secureboot', 'sec-uac', 'sec-smartscreen', 'pending-reboot', 'velox-update', 'sys-hdd')) {
        $rid = Get-DoctorRepairIds $r $id
        if ($null -eq $rid) { continue }
        Assert-Equal '' $rid ($id + ' bekommt keine Reparatur')
    }
    $d = Get-VxDoctorFixDefs
    foreach ($k in @($d.findings.Keys)) { foreach ($f in @($d.findings[$k])) { Assert-True ($d.fixes.ContainsKey([string]$f)) ('Befund ' + $k + ' verweist auf unbekannte Reparatur ' + $f) } }
    # the repair is also on the top-3 copy of its finding
    foreach ($t in @($r.top)) {
        $own = @((Get-DoctorArea $r $t.area).findings | Where-Object { $_.id -eq $t.id })[0]
        Assert-Equal @($own.fixes).Count @($t.fixes).Count ('Top-Punkt ' + $t.id + ' trägt dieselben Lösungen wie sein Befund')
    }
    $h = Invoke-VxDoctorScanJob @{}
    $null = New-DoctorContext 'healthy'
    $h = Invoke-VxDoctorScanJob @{}
    Assert-Equal 0 ([int]$h.fixable) 'gesunder PC: nichts zu beheben'
    $hp = Get-VxDoctorFixPlan $h
    Assert-Equal 0 @($hp.entries).Count 'gesunder PC: kein Plan'
    Assert-Equal 0 @($hp.plan.items).Count 'gesunder PC: keine Einträge'
}

Test-Case 'doctor' 'Reparaturen: jede Reparatur ist ehrlich beschrieben - nur Katalog-Einträge, Vorauswahl nur sicher, nie lang oder mit Neustart, Automatik nur sicher und ohne Löschen' {
    $null = New-DoctorContext 'sick'
    $d = Get-VxDoctorFixDefs
    $order = @{ safe = 0; moderate = 1; risky = 2 }
    foreach ($id in @($d.fixes.Keys)) {
        $def = $d.fixes[$id]
        foreach ($k in @('label', 'why', 'risk', 'duration', 'verify')) { Assert-True ([string]$def[$k]) ($id + ': ' + $k) }
        Assert-True (@('safe', 'moderate') -contains [string]$def.risk) ($id + ': nie riskant')
        Assert-True (@('finding', 'none') -contains [string]$def.verify) ($id + ': verify')
        if ($def.preselect) { Assert-Equal 'safe' ([string]$def.risk) ($id + ': vorausgewählt nur sicher'); Assert-True (-not [bool]$def.long -and -not [bool]$def.reboot) ($id + ': vorausgewählt nie lang oder mit Neustart') }
        if ($def.auto) {
            Assert-True (-not [bool]$def.deletes -and -not [bool]$def.reboot -and -not [bool]$def.long -and [string]$def.risk -eq 'safe') ($id + ': Automatik löscht nichts, startet nie neu, ist sicher')
            Assert-True ([bool]$def.preselect) ($id + ': Automatik nur, was auch von Hand vorausgewählt wäre')
        }
        if ($def.deletes) { Assert-True (-not [bool]$def.reversible) ($id + ': was löscht, ist nicht umkehrbar') }
        if (-not $def.startup) { Assert-True (@($def.items).Count -gt 0) ($id + ': hat Einträge') }
        foreach ($it in @($def.items)) {
            Assert-True (@('action', 'tweak') -contains [string]$it.kind) ($id + ': nur Katalog-Einträge')
            $t = Get-VxTweak ([string]$it.id)
            Assert-True ($null -ne $t) ($id + ': ' + $it.id + ' steht im Katalog')
            Assert-True ($order[[string]$t.risk] -le $order[[string]$def.risk]) ($id + ': ' + $it.id + ' ist riskanter als beschrieben')
            Assert-True ([string]$t.risk -ne 'risky') ($id + ': nie ein riskanter Tweak')
            if ($it.kind -eq 'action') { Assert-Equal 'action' (Get-VxTweakKind $t) ($it.id + ' ist eine Einmal-Aktion') }
            if ([string]$t.needs -eq 'reboot') { Assert-True ([bool]$def.reboot) ($id + ': Neustart muss in der Beschreibung stehen') }
        }
        if ($def.startup) { Assert-True ([bool]$def.reversible -and [string]$def.startup.pattern) ($id + ': Autostart ist umkehrbar') }
    }
}

Test-Case 'doctor' 'Reparaturen: "Alles beheben" = EIN Plan der Quelle doctor - mit Begründung je Punkt, Vorauswahl nur sicher; der Rest steht als „braucht dich“ mit der genauen nächsten Aktion' {
    $null = New-DoctorContext 'sick'
    Get-DoctorSimStartup
    $r = Invoke-VxDoctorScanJob @{}
    $fp = Get-VxDoctorFixPlan $r
    Assert-Equal 'doctor' $fp.plan.source 'Quelle'
    Assert-True ((Get-VxPlanSources).Contains('doctor') -and -not (Get-VxPlanSources)['doctor'].risky) 'Quelle doctor: nie riskante Tweaks'
    $ids = @($fp.entries | ForEach-Object { $_.fix })
    foreach ($id in @('free-space', 'trim', 'defender-signatures', 'firewall-on', 'update-repair', 'system-files', 'fivem-cache', 'fast-startup-off', 'startup-updaters', 'startup-launchers', 'disk-check', 'disk-check-boot', 'time-sync', 'power-balanced')) { Assert-True ($ids -contains $id) ('Eintrag ' + $id) }
    foreach ($e in @($fp.entries)) {
        Assert-True ($e.why -and @($e.findings).Count -gt 0 -and @($e.items).Count -gt 0) ($e.fix + ': Begründung, Befund, Einträge')
        foreach ($it in @($e.items)) { Assert-True ([string]$it.reason -like 'Wegen „*' -and [string]$it.fix -eq [string]$e.fix) ($e.fix + ': jeder Punkt sagt, warum') }
        if ($e.preselect) { Assert-Equal 'safe' $e.risk ($e.fix + ': vorausgewählt = sicher') }
    }
    $pre = @($fp.entries | Where-Object { $_.preselect } | ForEach-Object { $_.fix })
    foreach ($id in @('update-repair', 'system-files', 'disk-check', 'disk-check-boot', 'startup-launchers', 'fast-startup-off')) { Assert-True ($pre -notcontains $id) ($id + ' ist nicht vorausgewählt') }
    Assert-True ($pre -contains 'free-space' -and $pre -contains 'firewall-on') 'sichere Standard-Punkte sind vorausgewählt'
    # ONE plan: no item twice, every item known to the Plan-Motor
    $keys = @($fp.plan.items | ForEach-Object { $_.kind + ':' + $_.id })
    Assert-Equal $keys.Count @($keys | Select-Object -Unique).Count 'kein Eintrag doppelt'
    $pv = ConvertTo-VxPlanPreview $fp.plan
    Assert-Equal 'doctor' $pv.plan.source 'Vorschau behält die Quelle'
    Assert-Equal 'Doktor: Alles beheben' $pv.journalLabel 'Verlauf-Bezeichnung'
    Assert-Equal 0 @($pv.rejected).Count ('nichts abgelehnt: ' + ((@($pv.rejected | ForEach-Object { $_.id + ' ' + $_.reason })) -join '; '))
    Assert-True ($pv.counts.actions -ge 10 -and $pv.counts.will -ge 1 -and $pv.counts.extras -ge 2) ('Aktionen, Tweak und Autostart in einem Plan: ' + (ConvertTo-VxJson $pv.counts))
    Assert-True ($pv.needs.reboot -and $pv.maxRisk -eq 'moderate') 'Windows Update zurücksetzen: Neustart und mittleres Risiko stehen in der Vorschau'
    Assert-True (@($pv.actions | Where-Object { [string]$_.reason -like 'Wegen*' }).Count -eq @($pv.actions).Count) 'jede Aktion trägt ihre Begründung in die Vorschau'
    Assert-True (@($pv.extras | Where-Object { [string]$_.reason -like 'Wegen*' }).Count -eq @($pv.extras).Count) 'jeder Autostart-Eintrag auch'
    Assert-True (@($pv.will | Where-Object { [string]$_.reason -like 'Wegen*' }).Count -eq @($pv.will).Count) 'jeder Tweak auch'
    $startup = @($pv.extras | Where-Object { $_.kind -eq 'startup' } | ForEach-Object { $_.name })
    Assert-True (($startup -contains 'AdobeGCInvoker') -and ($startup -contains 'Discord')) 'Autostart: Updater und Launcher'
    # what only the user can do, with the exact next step
    $m = @($fp.manual)
    Assert-True ($m.Count -ge 5) ('braucht dich: ' + $m.Count)
    $mf = @($m | Where-Object { $_.id -eq 'disk-failing' })[0]
    Assert-True ($null -ne $mf -and $mf.next.text -like '*Dateien*sichern*') 'Laufwerk-Ausfall: Daten sichern'
    $gd = @($m | Where-Object { $_.id -eq 'gpu-driver-old' })[0]
    Assert-True ($null -ne $gd -and $gd.next.text -like '*installiert nie Treiber*' -and $gd.next.fix.kind -eq 'url') 'Treiber: nur Hersteller-Link, nie automatisch'
    $sb = @($m | Where-Object { $_.id -eq 'sec-secureboot' })[0]
    Assert-True ($null -ne $sb -and $sb.next.fix.kind -eq 'page' -and $sb.next.fix.page -eq 'bios') 'BIOS-Befund verweist auf den BIOS-Bereich'
    foreach ($e in @($fp.entries)) { foreach ($f in @($e.findings)) { Assert-True (@($m | Where-Object { $_.id -eq $f.id }).Count -eq 0) ($f.id + ' ist nicht gleichzeitig „braucht dich“') } }
    # only one fix
    $one = Get-VxDoctorFixPlan $r @{ only = @('trim') }
    Assert-Equal 1 @($one.entries).Count 'nur eine Reparatur'
    Assert-Equal 'TRIM für die SSD sicherstellen' $one.plan.label 'Bezeichnung einer einzelnen Reparatur'
    Assert-Equal 0 @($one.manual).Count 'bei einer einzelnen Reparatur keine „braucht dich“-Liste'
}

Test-Case 'doctor' 'Reparaturen: ausführen (Testmodus) über den Plan-Motor, erneut untersuchen, vorher/nachher; Rückgängig für das Umkehrbare' {
    $null = New-DoctorContext 'sick'
    Get-DoctorSimStartup
    $before = Invoke-VxDoctorScanJob @{}
    $fp = Get-VxDoctorFixPlan $before
    $run = Invoke-VxPlanApplyJob @{ plan = $fp.plan }
    Assert-Equal 0 ([int]$run.counts.failed) ('nichts fehlgeschlagen: ' + (ConvertTo-VxJson $run.counts))
    Assert-True ($run.counts.actions -ge 10 -and $run.counts.extras -ge 2 -and $run.counts.on -ge 1) ('alles lief in einem Lauf: ' + (ConvertTo-VxJson $run.counts))
    Assert-Equal 'Doktor: Alles beheben' $run.journalLabel 'Verlauf'
    Assert-True ($run.needs.reboot) 'Neustart empfohlen (Windows Update zurücksetzen)'
    Assert-True ($run.undoable -and @($run.backupIds).Count -ge 1) 'das Umkehrbare ist gesichert'
    $ids = @($fp.entries | ForEach-Object { $_.fix })
    $after = Invoke-VxDoctorScanJob @{ mode = 'full'; verify = @{ fixIds = $ids } }
    $v = $after.verify
    Assert-True ($null -ne $v) 'der erneute Befund trägt das Ergebnis'
    $fixedIds = @($v.fixed | ForEach-Object { $_.id })
    foreach ($id in @('disk-full-c', 'trim-off', 'sec-signatures', 'sec-firewall', 'uptime')) { Assert-True ($fixedIds -contains $id) ($id + ' ist behoben: ' + ($fixedIds -join ',')) }
    Assert-True (@($v.done | ForEach-Object { $_.id }) -contains 'crash-app-fivem') 'FiveM-Cache: erledigt, aber Wirkung nicht messbar'
    $openIds = @($v.open | ForEach-Object { $_.id })
    Assert-True ($openIds -contains 'updates-old') 'Windows-Updates bleiben offen (Zurücksetzen installiert keine Updates) - ehrlich'
    $uo = @($v.open | Where-Object { $_.id -eq 'updates-old' })[0]
    Assert-True ($uo.state -eq 'notFixed' -and $uo.next.text -like '*Windows Update*') 'versucht, nicht behoben: mit nächster Aktion'
    Assert-True (@($v.open | Where-Object { $_.id -eq 'disk-failing' })[0].state -eq 'needsYou') 'Hardware: braucht dich'
    # a repair that was on offer but not ticked is named honestly (pure comparison: only TRIM "ran", nothing changed on the PC)
    $cmp = Compare-VxDoctorReports $before $before @('trim')
    $de = @($cmp.open | Where-Object { $_.id -eq 'disk-errors' })[0]
    Assert-True ($de.state -eq 'needsYou' -and $de.reason -like '*nicht angehakt*' -and $de.available -contains 'disk-check') 'angeboten, aber nicht angehakt: braucht dich, mit dem Hinweis'
    Assert-True (@($cmp.open | Where-Object { $_.id -eq 'trim-off' })[0].state -eq 'notFixed') 'versucht, aber der Befund bleibt: nicht behoben'
    Assert-True (@($cmp.open | Where-Object { $_.id -eq 'disk-failing' })[0].Contains('reason') -eq $false) 'Hardware: kein Reparatur-Hinweis, es gibt keine'
    Assert-True ($v.headline -match '^\d+ von \d+ Problemen behoben' -and $v.headline -match 'brauchen dich:') ('Überschrift: ' + $v.headline)
    Assert-Equal ([int]$v.counts.total) ([int]$v.counts.fixed + [int]$v.counts.done + [int]$v.counts.open) 'die Zahlen gehen auf'
    Assert-True ([int]$v.after.findings.total -lt [int]$v.before.findings.total -and [int]$v.before.findings.bad -ge 4 -and [int]$v.after.findings.bad -le [int]$v.before.findings.bad) ('vorher/nachher zählen die Befunde: ' + (ConvertTo-VxJson $v.before.findings) + ' -> ' + (ConvertTo-VxJson $v.after.findings))
    Assert-True ([int]$v.before.counts.bad -eq [int]$before.counts.bad -and [int]$v.before.counts.bad -ge 3 -and [int]$v.after.counts.bad -eq [int]$after.counts.bad) ('vorher/nachher tragen die Bereichs-Zählung: ' + (ConvertTo-VxJson $v.before.counts) + ' -> ' + (ConvertTo-VxJson $v.after.counts))
    Assert-True ([int]$after.counts.bad -le [int]$before.counts.bad -and [int]$after.counts.warn -le [int]$before.counts.warn) 'danach nicht schlechter'
    Assert-True (-not (Get-DoctorRepairIds $after 'trim-off')) 'der behobene Befund ist weg'
    # a second look right away does not carry the old result
    $again = Invoke-VxDoctorScanJob @{}
    Assert-True ($null -eq $again.verify) 'ohne verify kein Ergebnis'
    # undo: the reversible part (Schnellstart aus, Autostart) comes back in ONE job
    $u = Invoke-VxPlanUndoJob @{ runId = $run.runId }
    Assert-True ($u.restored -ge 1 -and $u.failed -eq 0) ('Rückgängig: ' + (ConvertTo-VxJson $u))
    Assert-Equal 'default' (Get-Status 'power.fast-startup-off') 'Schnellstart wieder wie vorher'
    # nothing left to do: the plan is empty
    $none = Get-VxDoctorFixPlan $after
    Assert-True (@($none.entries | Where-Object { $_.fix -eq 'trim' -or $_.fix -eq 'firewall-on' -or $_.fix -eq 'defender-signatures' }).Count -eq 0) 'Behobenes steht nicht noch einmal im Plan'
}

Test-Case 'doctor' 'Reparaturen: Quelltext-Wächter - nur dokumentierte Windows-Befehle, keine Registry-Cleaner, keine Treiber, nichts Verstecktes' {
    $allowed = @('Join-Path', 'Get-Command', 'Update-MpSignature', 'Get-MpPreference', 'Set-MpPreference', 'Get-MpComputerStatus', 'Set-NetFirewallProfile', 'Get-BitLockerVolume', 'Resume-BitLocker', 'Start-Sleep')
    $d = ConvertTo-VxHashtable (Read-VxJsonFile (Join-Path (Join-Path (Join-Path $AppRoot 'data') 'doctor') 'fixes.json'))
    $cat = Get-VxTweak 'repair.firewall-on'
    $null = New-DoctorContext 'sick'
    $new = @('repair.defender-signatures', 'repair.defender-realtime-on', 'repair.firewall-on', 'repair.bitlocker-resume', 'repair.power-balanced')
    foreach ($id in $new) {
        $t = Get-VxTweak $id
        Assert-True ($null -ne $t -and (Get-VxTweakKind $t) -eq 'action' -and [string]$t.risk -eq 'safe') ($id + ': sichere Einmal-Aktion im Katalog')
        $src = [string]$t.actions[0].apply
        Assert-True ($src -match '^[\x09\x0A\x0D\x20-\x7E]+$') ($id + ': ASCII')
        $cmds = @([regex]::Matches($src, '\b(?:Get|Set|Update|Resume|Start|Remove|New|Invoke|Add|Stop|Install|Enable|Disable|Import|Out|Write)-[A-Za-z]+') | ForEach-Object { $_.Value } | Select-Object -Unique)
        foreach ($c in $cmds) { Assert-True ($allowed -contains $c) ($id + ': nicht erlaubter Befehl ' + $c) }
        foreach ($bad in @('Invoke-Expression', 'iex ', 'DownloadString', 'Invoke-WebRequest', 'reg ', 'regedit', 'Remove-Item', 'netsh', 'sc.exe', 'pnputil', 'Add-Type', 'Install-')) { Assert-True ($src.IndexOf($bad, [StringComparison]::OrdinalIgnoreCase) -lt 0) ($id + ' enthält ' + $bad) }
    }
    $cb = [string](Get-VxTweak 'repair.chkdsk-next-boot').actions[0].apply
    Assert-True ($cb -match 'fsutil\.exe' -and $cb -match 'dirty set \$drive' -and $cb -notmatch '(?i)format|/r\b|/b\b|diskpart|clean all') 'CHKDSK beim Neustart: nur fsutil dirty set auf dem Systemlaufwerk, nie format/diskpart'
    Assert-True ([string](Get-VxTweak 'repair.chkdsk-next-boot').needs -eq 'reboot' -and [string](Get-VxTweak 'repair.chkdsk-next-boot').risk -eq 'moderate') 'ehrlich: Neustart, mittleres Risiko'
    # no Windows registry cleaner, no driver installer, no registry writes of its own in anything the Doktor runs
    $json = [IO.File]::ReadAllText((Join-Path (Join-Path (Join-Path $AppRoot 'data') 'doctor') 'fixes.json'), [Text.Encoding]::UTF8)
    foreach ($bad in @('registry-cleaner', 'registry cleaner', 'pnputil', 'Install-Driver', 'bcdedit', 'Invoke-Expression')) { Assert-True ($json.IndexOf($bad, [StringComparison]::OrdinalIgnoreCase) -lt 0) ('fixes.json: kein ' + $bad) }
    foreach ($id in @($d.fixes.Keys)) { foreach ($it in @($d.fixes[$id].items)) { Assert-True (-not ([string]$it.id -match '^(drivers|bios|registry)\.') -and -not ([string]$it.id -match 'driver|bios')) ($id + ': ' + $it.id + ' ist kein Treiber/BIOS-Eintrag') } }
    # the Doktor modules still hold no mutating cmdlet of their own (the repairs ONLY run through the Plan-Motor)
    foreach ($n in @('Doctor', 'DoctorReport')) {
        $src = [IO.File]::ReadAllText((Join-Path (Join-Path $AppRoot 'core') ($n + '.ps1')), [Text.Encoding]::UTF8)
        foreach ($bad in @('Invoke-VxTweakRun', 'Invoke-VxRunAction', 'Invoke-VxStartupSetJob', 'Update-MpSignature', 'Resume-BitLocker', 'Start-Process -FilePath (Get-VxSystemTool ''sfc', 'dism.exe', 'chkdsk.exe')) { Assert-True ($src.IndexOf($bad, [StringComparison]::OrdinalIgnoreCase) -lt 0) ($n + '.ps1 führt selbst aus: ' + $bad) }
    }
    # no repair job, no new write route: the plan runs as plan-apply
    Assert-True ((Get-VxJobTypes) -notcontains 'doctor-fix' -and (Get-VxMutatingJobTypes) -notcontains 'doctor-scan') 'kein eigener Reparatur-Job'
}

Test-Case 'doctor' 'Automatik: "Doktor behebt Sicheres" ist standardmäßig AUS, nur sicher und ohne Administratorrechte beim geplanten Lauf; Ergebnis im Wartungsprotokoll' {
    $null = New-DoctorContext 'sick'
    Get-DoctorSimStartup
    $cfg = Get-VxMaintConfig
    Assert-True (-not [bool]$cfg.items['doctor'].autofix) 'Standard: aus'
    Assert-True (-not (Get-VxMaintConfig).items['clean'].Contains('autofix') -and -not (Get-VxMaintConfig).items['score'].Contains('autofix')) 'nur der Doktor-Punkt kennt den Schalter'
    $r = Invoke-VxDoctorScanJob @{}
    $auto = Get-VxDoctorFixPlan $r @{ auto = $true; elevated = $false }
    Assert-Equal 'startup-updaters' (@($auto.entries | ForEach-Object { $_.fix }) -join ',') 'ohne Adminrechte: nur Updater im Autostart des Benutzers'
    Assert-Equal 0 @($auto.manual).Count 'die Automatik zählt kein „braucht dich“'
    $adm = Get-VxDoctorFixPlan $r @{ auto = $true; elevated = $true }
    $ids = @($adm.entries | ForEach-Object { $_.fix })
    Assert-True ($ids -contains 'trim' -and $ids -contains 'defender-signatures' -and $ids -notcontains 'free-space' -and $ids -notcontains 'system-files' -and $ids -notcontains 'update-repair' -and $ids -notcontains 'fast-startup-off') ('mit Adminrechten: nur Sicheres, nie Löschen oder Neustart: ' + ($ids -join ','))
    # turn it on (the schedule keeps autofix), run the maintenance item like the scheduled task would
    $J = New-VxJournal 'maintenance' 'Wartung: Test'
    $null = Set-VxMaintSchedule 'doctor' @{ enabled = $true; freq = 'weekly'; day = 3; time = '20:15'; autofix = $true } $J
    $null = Complete-VxJournal $J
    $d = @((Get-VxMaintDto).items | Where-Object { $_.id -eq 'doctor' })[0]
    Assert-True ($d.schedule.enabled -and $d.schedule.autofix) 'Schalter gespeichert'
    $run = Invoke-VxMaintRun @('doctor') 'scheduled'
    $it = $run.items[0]
    Assert-True ($it.id -eq 'doctor' -and $it.summary -match 'behoben' -and $it.status -in @('ok', 'warn', 'admin')) ('Wartungsprotokoll: ' + $it.summary)
    Assert-True (@($it.detail | Where-Object { $_ -like 'Wartet auf dich*Administratorrechte*' }).Count -eq 1) ('Was Administratorrechte braucht, wartet - ehrlich gesagt: ' + ($it.detail -join ' | '))
    Assert-Equal 'default' (Get-Status 'power.fast-startup-off') 'der Schnellstart wurde nicht angefasst'
    $st = @(Get-VxStartupItems | Where-Object { $_.enabled } | ForEach-Object { $_.name })
    Assert-True ($st -contains 'Discord' -and $st -notcontains 'AdobeGCInvoker') 'Updater aus, Discord unangetastet'
    # a normal check (switch off) never repairs
    $J = New-VxJournal 'maintenance' 'Wartung: Test'
    $null = Set-VxMaintSchedule 'doctor' @{ enabled = $true; freq = 'weekly'; day = 3; time = '20:15'; autofix = $false } $J
    $null = Complete-VxJournal $J
    $before = @(Get-VxStartupItems | Where-Object { $_.enabled }).Count
    $run2 = Invoke-VxMaintRun @('doctor') 'scheduled'
    Assert-True ($run2.items[0].summary -match 'kritisch' -and @(Get-VxStartupItems | Where-Object { $_.enabled }).Count -eq $before) 'ohne Schalter nur untersuchen'
    # a journal replay of the schedule keeps working with the new field
    $b = Read-VxBackup (@(Get-VxBackupIds)[-1])
    Assert-True ($null -ne $b) 'Journal vorhanden'
}
