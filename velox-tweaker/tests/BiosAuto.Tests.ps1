# VELOX - BIOS-Automatik backend tests (core/BiosVendor.ps1, BiosVendorLedger.ps1, BiosUpdate*.ps1).
# Dot-sourced by tests/Run-Tests.ps1 (group "biosauto"); uses its Test-Case / Assert-* / New-TestContext helpers.
# Everything runs on fixture PCs (tests/fixtures/bios, biosauto, biosupdate) - nothing is read from or written to this machine.
# The vendor files in tests/fixtures/biosupdate are REAL files of the vendors (HP feed, Lenovo catalog + package, Dell catalog extract).

function New-BiosAutoContext([string]$Auto, [string]$SimProfile = 'desktop') {
    $c = New-TestContext -DataDir (Join-Path $AppRoot 'data') -SimProfile $SimProfile
    $c.BiosAutoFixture = $Auto
    return $c
}

# Runs a job, returns the job (status/result/error).
function Invoke-BaJob([string]$Type, $Params = @{}) { return (Invoke-TestJob $Type $Params) }
function Get-BaResult([string]$Type, $Params = @{}) {
    $j = Invoke-TestJob $Type $Params
    if ($j.status -ne 'done') { throw ($Type + ': ' + $j.error) }
    return $j.result
}
function Get-BaGoal($Plan, [string]$Id) { return @($Plan.goals | Where-Object { $_.id -eq $Id })[0] }
function Get-BaSim { return (Get-VxBiosSimAuto) }
function Get-BaLogText($Job) { return (ConvertTo-Json -InputObject @($Job.log) -Depth 6 -Compress) }

# ==================================================================== data

Test-Case 'biosauto' 'Daten: vendor-settings.json und update-sources.json sind in sich stimmig, Nie-anfassen-Liste fängt Passwörter, Boot-Modus, Werkseinstellung, Spannungen' {
    $null = New-BiosAutoContext 'dell-alienware'
    $d = Import-VxBiosVendorData
    Assert-Equal 0 @(Get-VxBiosVendorDataProblems $d).Count ('Probleme: ' + ((Get-VxBiosVendorDataProblems $d) -join ' | '))
    foreach ($n in @('AdminPwd', 'Setup Password', 'BootMode', 'LegacyOrom', 'RestoreDefaults', 'Boot Order', 'SecureBootKeyMode', 'Vcore Voltage', 'CPU Fan Curve', 'PL2 Power Limit', 'Clear TPM', 'Reset to defaults')) {
        Assert-True (Test-VxBiosNeverTouch $n $d) ('nie anfassen: ' + $n)
    }
    foreach ($n in @('SecureBoot', 'TpmSecurity', 'Virtualization', 'Above4GDecoding', 'MemoryProfile', 'XMP Profile', 'Secure Boot', 'TPM State')) {
        Assert-True (-not (Test-VxBiosNeverTouch $n $d)) ('darf gesetzt werden: ' + $n)
    }
    $u = Get-VxBiosUpdateData
    foreach ($v in @('dell', 'hp', 'lenovo', 'asus', 'msi', 'gigabyte', 'asrock', 'generic')) {
        $x = Get-VxProp $u.vendors $v
        Assert-True ($null -ne $x -and $null -ne $x.rescue -and [string]$x.rescue.text) ('Rettungshinweis für ' + $v)
        # ASUS / MSI / Gigabyte / ASRock (VELOX 4.1): source board-feed (core/BiosBoard.ps1), the guided path stays as the fallback; generic stays manual
        if (@('asus', 'msi', 'gigabyte', 'asrock') -contains $v) { Assert-True (@($x.guided).Count -ge 3 -and [string]$x.source -eq 'board-feed') ('Quelle + geführter Weg für ' + $v) }
        elseif ($v -eq 'generic') { Assert-True (@($x.guided).Count -ge 3 -and [string]$x.source -eq 'manual') ('geführter Weg für ' + $v) }
        else { Assert-True (@($x.hosts).Count -ge 1 -and [string]$x.tool) ('Hosts + Werkzeug für ' + $v) }
    }
    # every URL in the data is https and names an official vendor host
    $all = ([IO.File]::ReadAllText((Join-Path (Join-Path (Join-Path $AppRoot 'data') 'bios') 'update-sources.json')) + [IO.File]::ReadAllText((Join-Path (Join-Path (Join-Path $AppRoot 'data') 'bios') 'vendor-settings.json')))
    foreach ($m in [regex]::Matches($all, '"(http[s]?://[^"]+)"')) { Assert-True ($m.Groups[1].Value.StartsWith('https://')) ('nur https: ' + $m.Groups[1].Value) }
}

Test-Case 'biosauto' 'Hersteller-Erkennung: Dell/Alienware/HP/Lenovo schreibbar, ASUS/MSI/Gigabyte/ASRock nur lesen' {
    $null = New-BiosAutoContext 'dell-alienware'
    $dir = Join-Path (Join-Path (Join-Path $AppRoot 'tests') 'fixtures') 'bios'
    $want = @{ 'dell-alienware' = 'dell'; 'dell-legacy' = 'dell'; 'hp-omen' = 'hp'; 'lenovo-legion' = 'lenovo'; 'lenovo-thinkpad-x1' = 'lenovo'; 'asus-5800x3d' = 'asus'; 'laptop-intel' = 'asus'; 'msi-7800x3d' = 'msi'; 'gigabyte-14900k' = 'gigabyte'; 'asrock-9800x3d-bitlocker' = 'asrock'; 'dell-precision-3680' = 'dell' }
    foreach ($k in $want.Keys) { Assert-Equal $want[$k] (Get-VxBiosOemVendor (Read-VxJsonFile (Join-Path $dir ($k + '.json')))) ('Hersteller von ' + $k) }
}

# ==================================================================== settings: read + write

Test-Case 'biosauto' 'Dell: alle fünf Ziele offen (Secure Boot, TPM, Virtualisierung, Resizable BAR, RAM-Profil), nur über die Liste des PCs; BitLocker-Pause vorgesehen' {
    $null = New-BiosAutoContext 'dell-alienware'
    $r = Get-BaResult 'bios-settings'
    $p = $r.plan
    Assert-Equal 'dell' $p.vendor 'Hersteller'
    Assert-True ($p.writable -and $p.interface.id -eq 'dcim-wmi' -and $p.passwordSet -eq $false) 'schreibbar, kein Passwort'
    Assert-Equal 'secure-boot,tpm,virtualization,rebar,ram-profile' (@($p.goals | ForEach-Object { $_.id }) -join ',') 'Ziele in Reihenfolge'
    foreach ($g in @($p.goals)) { Assert-True ($g.canApply -and $g.attribute.target) ('anwendbar: ' + $g.id + ' ' + $g.reason) }
    Assert-Equal 'SecureBoot' (Get-BaGoal $p 'secure-boot').attribute.name 'Secure-Boot-Name vom PC'
    Assert-Equal 'Enabled' (Get-BaGoal $p 'secure-boot').attribute.target 'Zielwert aus der Liste des PCs'
    Assert-Equal 'Profile 1' (Get-BaGoal $p 'ram-profile').attribute.target 'RAM-Profil 1'
    Assert-True ((Get-BaGoal $p 'secure-boot').documented -and -not (Get-BaGoal $p 'rebar').documented) 'dokumentierte vs. modellabhängige Namen'
    Assert-Equal 'suspend' (Get-BaGoal $p 'secure-boot').bitlocker 'BitLocker-Pause bei Secure Boot'
    # nothing the PC reports outside the goals is ever listed or touched
    $names = @($p.goals | ForEach-Object { $_.attribute.name })
    foreach ($bad in @('AdminPwd', 'BootMode', 'LegacyOrom', 'RestoreDefaults', 'Fastboot', 'SecureBootMode')) { Assert-True ($names -notcontains $bad) ('nicht angeboten: ' + $bad) }
}

Test-Case 'biosauto' 'Dell: setzen -> Journal mit altem Wert, Merkbuch, wirkt erst nach Neustart; BitLocker einmal pausiert; Nachprüfung meldet „XMP aktiv: 5600 MT/s“' {
    $null = New-BiosAutoContext 'dell-alienware'
    # without the explicit confirmation nothing happens
    $j = Invoke-BaJob 'bios-settings-apply' @{ goals = @('secure-boot') }
    Assert-Equal 'error' $j.status 'ohne Bestätigung abgelehnt'
    Assert-Equal 'Disabled' ((Get-BaSim).attrs['SecureBoot'].current) 'unverändert'
    $j = Invoke-BaJob 'bios-settings-apply' @{ goals = @('secure-boot', 'ram-profile', 'tpm', 'rebar', 'virtualization'); confirm = $true }
    Assert-Equal 'done' $j.status ('Job: ' + $j.error)
    $r = $j.result
    Assert-True ($r.ok -and $r.rebootNeeded -and $r.bitlockerPaused) 'ok, Neustart nötig, BitLocker pausiert'
    Assert-Equal 5 @($r.results | Where-Object { $_.ok }).Count 'fünf Änderungen'
    $sim = Get-BaSim
    Assert-Equal 'Disabled' $sim.attrs['SecureBoot'].current 'aktuell noch alt (wirkt erst nach Neustart)'
    Assert-Equal 'Enabled' $sim.attrs['SecureBoot'].pending 'vorgemerkt'
    Assert-True (@($sim.calls | Where-Object { $_ -match 'set SecureBoot=Enabled' }).Count -eq 1) 'genau ein Schreibaufruf pro Wert'
    # journal: previous value kept, op biosset
    $b = Read-VxBackup $r.backupId
    $e = @($b.entries | Where-Object { $_.name -eq 'MemoryProfile' })[0]
    Assert-True ($e.op -eq 'biosset' -and $e.before -eq 'Off' -and $e.after -eq 'Profile 1' -and $e.vendor -eq 'dell' -and $e.applied -eq $true) 'Journal: op, vorheriger Wert'
    Assert-Equal 5 @($b.entries).Count 'fünf Journal-Einträge'
    Assert-Equal 'BIOS-Einstellung MemoryProfile' (Get-VxBiosSetLabel $e) 'Bezeichnung für den Verlauf'
    Assert-True ($null -eq (Test-VxBiosSetEntryAllowed $e)) 'erlaubter Eintrag'
    # pending summary: five waiting, not restarted yet
    $s = Get-VxBiosPendingSummary
    Assert-Equal 5 $s.count 'fünf warten'
    Assert-True (-not $s.needsRecheck) 'noch kein Neustart'
    $rc = Get-BaResult 'bios-recheck' @{}
    Assert-Equal 5 $rc.summary.waiting 'Nachprüfung: wartet'
    Assert-True ($rc.items[0].text -match 'Neustart') 'sagt: Neustart nötig'
    # restart (simulated): the facts follow, the recheck reports what is now done
    $rc = Get-BaResult 'bios-recheck' @{ simulateReboot = $true }
    Assert-Equal 5 $rc.summary.done 'alle fünf erledigt'
    $txt = @($rc.items | ForEach-Object { $_.text })
    Assert-True ($txt -contains 'XMP aktiv: 5600 MT/s') ('RAM-Text: ' + ($txt -join ' | '))
    Assert-True ($txt -contains 'Secure Boot ist an.') 'Secure-Boot-Text'
    Assert-True (@($txt | Where-Object { $_ -match 'Resizable BAR ist an \(16384 MiB BAR1\)' }).Count -eq 1) 'ReBAR-Text mit Messwert'
    Assert-Equal 0 (Get-VxBiosPendingSummary).count 'Merkbuch leer'
    $scan = Get-BaResult 'bios-scan' @{}
    $st = @{}; foreach ($i in @($scan.items)) { $st[[string]$i.id] = [string]$i.status }
    Assert-True ($st['secure-boot'] -eq 'ok' -and $st['tpm'] -eq 'ok' -and $st['rebar'] -eq 'ok' -and $st['ram-profile'] -eq 'ok') 'der normale BIOS-Check sieht es jetzt auch'
    $h = @((Read-VxBiosLedger).history)
    Assert-True ($h.Count -eq 5 -and $h[0].state -eq 'done') 'Verlauf der Nachprüfungen'
}

Test-Case 'biosauto' 'Dell: zurücksetzen (Job bios-settings-revert) setzt den gemerkten alten Wert; nur Einträge des Journals' {
    $null = New-BiosAutoContext 'dell-alienware'
    $r = Get-BaResult 'bios-settings-apply' @{ goals = @('ram-profile', 'secure-boot'); confirm = $true }
    $null = Get-BaResult 'bios-recheck' @{ simulateReboot = $true }
    Assert-Equal 'Profile 1' (Get-BaSim).attrs['MemoryProfile'].current 'RAM-Profil jetzt an'
    $rv = Get-BaResult 'bios-settings-revert' @{ backupId = $r.backupId }
    Assert-True ($rv.ok -and $rv.rebootNeeded) 'zurückgesetzt, Neustart nötig'
    Assert-Equal 'Off' (Get-BaSim).attrs['MemoryProfile'].pending 'alter Wert vorgemerkt'
    $j = Invoke-BaJob 'bios-settings-revert' @{ backupId = '20200101-000000-nothing' }
    Assert-Equal 'error' $j.status 'unbekannte Sicherung'
    # the journal hook of Engine.ps1 (Restore-VxBiosSetEntry) does the same for one entry
    $b = Read-VxBackup $r.backupId
    $e = @($b.entries | Where-Object { $_.name -eq 'SecureBoot' })[0]
    Restore-VxBiosSetEntry $null $e
    Assert-Equal 'Disabled' (Get-BaSim).attrs['SecureBoot'].pending 'Verlaufs-Eintrag setzt zurück'
    $bad = @{ op = 'biosset'; vendor = 'dell'; name = 'AdminPwd'; before = 'x'; applied = $true }
    Assert-True ($null -ne (Test-VxBiosSetEntryAllowed $bad)) 'Passwort-Einstellung nie zurücksetzbar/erlaubt'
    Assert-True ($null -ne (Test-VxBiosSetEntryAllowed @{ op = 'biosset'; vendor = 'asus'; name = 'SecureBoot' })) 'ASUS nie'
    $thrown = $false; try { Restore-VxBiosSetEntry $null $bad } catch { $thrown = $true }
    Assert-True $thrown 'Restore lehnt verbotene Einträge ab'
}

Test-Case 'biosauto' 'HP mit BIOS-Passwort: erst fragen, falsches Passwort ändert nichts, richtiges wird nie gespeichert (nicht im Journal, Merkbuch, Log, Ergebnis, Job-Parametern)' {
    $null = New-BiosAutoContext 'hp-omen'
    $plan = (Get-BaResult 'bios-settings').plan
    Assert-Equal 'hp' $plan.vendor 'HP'
    Assert-True ($plan.passwordSet -eq $true) 'Passwort erkannt'
    Assert-Equal 'ram-profile' (@($plan.goals | ForEach-Object { $_.id }) -join ',') 'nur das RAM-Profil ist offen'
    Assert-Equal 'XMP Profile' (Get-BaGoal $plan 'ram-profile').attribute.name 'HP-Name'
    Assert-Equal 'Profile 1' (Get-BaGoal $plan 'ram-profile').attribute.target 'Zielwert'
    # 1. no password -> ask, nothing written
    $r = Get-BaResult 'bios-settings-apply' @{ goals = @('ram-profile'); confirm = $true }
    Assert-True ($r.needsPassword -and -not $r.ok) 'fragt nach dem Passwort'
    Assert-Equal 0 @((Get-BaSim).calls).Count 'nichts geschrieben'
    # 2. wrong password -> BIOS refuses, nothing pending, no ledger entry
    $r = Get-BaResult 'bios-settings-apply' @{ goals = @('ram-profile'); confirm = $true; password = 'falsch' }
    Assert-True (-not $r.ok -and $r.results[0].message -match 'Passwort') 'BIOS lehnt ab'
    Assert-Equal 0 (Get-VxBiosPendingSummary).count 'kein Merkbuch-Eintrag'
    Assert-Equal 'Disable' (Get-BaSim).attrs['XMP Profile'].current 'unverändert'
    # 3. right password
    $params = @{ goals = @('ram-profile'); confirm = $true; password = 'omen-test-pw' }
    $j = Invoke-BaJob 'bios-settings-apply' $params
    Assert-Equal 'done' $j.status ('Job: ' + $j.error)
    Assert-True $j.result.ok 'gesetzt'
    Assert-True ($null -eq $params.password) 'Passwort steht nicht mehr in den Job-Parametern'
    $secret = 'omen-test-pw'
    $json = ConvertTo-Json -InputObject $j.result -Depth 8 -Compress
    Assert-True (-not $json.Contains($secret)) 'nicht im Ergebnis'
    Assert-True (-not (Get-BaLogText $j).Contains($secret)) 'nicht im Job-Log'
    Assert-True (-not ([IO.File]::ReadAllText((Get-VxBiosLedgerFile))).Contains($secret)) 'nicht im Merkbuch'
    foreach ($f in @(Get-ChildItem -LiteralPath $global:VxCtx.BackupDir -File)) { Assert-True (-not [IO.File]::ReadAllText($f.FullName).Contains($secret)) ('nicht im Journal ' + $f.Name) }
    foreach ($f in @(Get-ChildItem -LiteralPath $global:VxCtx.DataRoot -Recurse -File -ErrorAction SilentlyContinue)) { Assert-True (-not [IO.File]::ReadAllText($f.FullName).Contains($secret)) ('nirgends gespeichert: ' + $f.Name) }
    # the journal replay of Verlauf cannot know the password and says so
    $b = Read-VxBackup $j.result.backupId
    $thrown = ''; try { Restore-VxBiosSetEntry $null @($b.entries)[0] } catch { $thrown = $_.Exception.Message }
    Assert-True ($thrown -match 'Passwort') 'Verlauf fragt nach dem Passwort statt es zu raten'
    $rv = Get-BaResult 'bios-settings-revert' @{ backupId = $j.result.backupId; password = 'omen-test-pw' }
    Assert-True $rv.ok 'Zurücksetzen mit Passwort klappt'
}

Test-Case 'biosauto' 'Lenovo: Secure Boot setzbar (ohne BitLocker keine Pause); abgelehnte Einstellung bricht die anderen nicht ab, Journal vermerkt applied = false' {
    $null = New-BiosAutoContext 'lenovo-legion' 'laptop'
    $plan = (Get-BaResult 'bios-settings').plan
    Assert-Equal 'lenovo' $plan.vendor 'Lenovo'
    Assert-Equal 'secure-boot' (@($plan.goals | ForEach-Object { $_.id }) -join ',') 'Laptop: RAM-Profil und ReBAR entfallen wie im BIOS-Check, nur Secure Boot ist offen'
    $sb = Get-BaGoal $plan 'secure-boot'
    Assert-True ($sb.canApply -and $sb.attribute.name -eq 'SecureBoot' -and $sb.attribute.target -eq 'Enable') 'Secure Boot -> Enable'
    # a goal the PC does not report through its interface is NOT offered as writable
    (Get-BaSim).attrs.Remove('SecureBoot')
    $p2 = (Get-BaResult 'bios-settings').plan
    Assert-True (-not (Get-BaGoal $p2 'secure-boot').canApply -and (Get-BaGoal $p2 'secure-boot').reason -match 'selbst im BIOS') 'nicht gemeldet -> ehrlich selbst im BIOS'
    $null = New-BiosAutoContext 'lenovo-legion' 'laptop'
    $r = Get-BaResult 'bios-settings-apply' @{ goals = @('secure-boot'); confirm = $true }
    Assert-True ($r.ok -and -not $r.bitlockerPaused) 'ohne BitLocker keine Pause'
    # a rejecting attribute
    $null = New-BiosAutoContext 'dell-alienware'
    $null = Get-BaSim
    (Get-BaSim).attrs['TpmSecurity'].reject = $true
    $r = Get-BaResult 'bios-settings-apply' @{ goals = @('tpm', 'virtualization'); confirm = $true }
    Assert-True ($r.ok -and @($r.results | Where-Object { -not $r.ok }).Count -ge 0) 'Gesamtergebnis ok (eine ging)'
    Assert-Equal 'false' (@($r.results | Where-Object { $_.goal -eq 'tpm' })[0].ok.ToString().ToLowerInvariant()) 'TPM abgelehnt'
    Assert-True (@($r.results | Where-Object { $_.goal -eq 'virtualization' })[0].ok) 'Virtualisierung trotzdem gesetzt'
    $b = Read-VxBackup $r.backupId
    Assert-Equal 'False' ([string]@($b.entries | Where-Object { $_.goal -eq 'tpm' })[0].applied) 'Journal: TPM nicht angewendet'
    Assert-Equal 1 (Get-VxBiosPendingSummary).count 'nur die gesetzte Änderung wartet'
}

Test-Case 'biosauto' 'Ehrliche Grenzen: Dell ohne Command Configure, ASUS/MSI/Gigabyte/ASRock = nur lesen (mit Begründung), nie schreiben' {
    $null = New-BiosAutoContext 'dell-no-tool'
    $p = (Get-BaResult 'bios-settings').plan
    Assert-True (-not $p.writable -and $p.unavailableReason -match 'Dell Command') 'sagt, was zu installieren ist'
    Assert-True (@($p.goals | Where-Object { $_.canApply }).Count -eq 0 -and (Get-BaGoal $p 'secure-boot').reason -match 'Dell Command') 'kein Ziel anwendbar'
    $j = Invoke-BaJob 'bios-settings-apply' @{ goals = @('secure-boot'); confirm = $true }
    Assert-Equal 'error' $j.status 'schreiben abgelehnt'
    foreach ($fx in @('asus-5800x3d', 'msi-7800x3d', 'gigabyte-14900k', 'asrock-9800x3d-bitlocker')) {
        $c = New-TestContext -DataDir (Join-Path $AppRoot 'data')
        $c.BiosFixture = $fx
        $p = (Get-BaResult 'bios-settings').plan
        Assert-True (-not $p.writable -and $p.readOnlyText -match 'keine offizielle Schnittstelle') ('nur lesen: ' + $fx)
        $j = Invoke-BaJob 'bios-settings-apply' @{ goals = @('secure-boot'); confirm = $true }
        Assert-Equal 'error' $j.status ('Schreiben abgelehnt: ' + $fx)
        Assert-True ($j.error -match 'keine BIOS-Einstellungen') ('Begründung: ' + $j.error)
    }
    # a goal that does not fit the PC (HP has Secure Boot on) is refused too
    $null = New-BiosAutoContext 'hp-omen'
    $j = Invoke-BaJob 'bios-settings-apply' @{ goals = @('secure-boot'); confirm = $true; password = 'omen-test-pw' }
    Assert-Equal 'error' $j.status 'Ziel passt nicht zu diesem PC'
}

Test-Case 'biosauto' 'Quelltext: Schreiben nur in BiosVendor.ps1, nur über die vier offiziellen Schnittstellen; nichts Verbotenes (bcdedit, TPM löschen, Passwort setzen, Invoke-Expression)' {
    $src = [IO.File]::ReadAllText((Join-Path (Join-Path $AppRoot 'core') 'BiosVendor.ps1'), [Text.Encoding]::UTF8)
    foreach ($bad in @('bcdedit', 'Clear-Tpm', 'Set-Tpm', 'Initialize-Tpm', 'Invoke-Expression', 'iex ', 'Set-VxRegValue', 'Set-VxRealRegValue', 'Disable-BitLocker', 'SetBIOSPassword', 'Lenovo_SetBiosPassword', 'LoadDefaultSettings', 'Lenovo_LoadDefaultSettings', 'SetSystemDefaults', 'Reset-', 'Restore-Defaults')) {
        Assert-True ($src.IndexOf($bad, [StringComparison]::OrdinalIgnoreCase) -lt 0) ('BiosVendor.ps1 enthält ' + $bad)
    }
    $known = @('SetBIOSAttributes', 'SetBIOSSetting', 'SetBiosSetting', 'SaveBiosSettings', 'WmiOpcodeInterface', 'GetBiosSelections')
    foreach ($m in $known) { Assert-True ($src.Contains('.' + $m + '(') -or $src.Contains("-MethodName '" + $m + "'")) ('benutzt ' + $m) }
    # every WMI / CIM method call in the file belongs to that list
    $calls = @([regex]::Matches($src, "-MethodName '([A-Za-z]+)'|Get-WmiObject[^\r\n]*\)\.([A-Za-z]+)\(|\$svc\.([A-Za-z]+)\(") | ForEach-Object { $_.Groups[1].Value + $_.Groups[2].Value + $_.Groups[3].Value } | Sort-Object -Unique)
    foreach ($c in $calls) { Assert-True ($known -contains $c) ('unerwartete Herstellermethode: ' + $c) }
    # no Write-VxLog / Write-VxFileLog line may carry a password variable
    foreach ($n in @('BiosVendor', 'BiosVendorLedger', 'BiosUpdate', 'BiosUpdateChecks', 'BiosUpdateVendors')) {
        $t = [IO.File]::ReadAllText((Join-Path (Join-Path $AppRoot 'core') ($n + '.ps1')), [Text.Encoding]::UTF8)
        foreach ($line in ($t -split "`n")) {
            if ($line -match 'Write-Vx(File)?Log') { Assert-True ($line -notmatch '\$password|\$Password|\$pw\b') ($n + ' loggt ein Passwort: ' + $line.Trim()) }
        }
    }
    # the existing BIOS-Check stays read-only
    $b = [IO.File]::ReadAllText((Join-Path (Join-Path $AppRoot 'core') 'Bios.ps1'), [Text.Encoding]::UTF8)
    Assert-True (-not $b.Contains('SetBIOSAttributes') -and -not $b.Contains('SetBiosSetting')) 'Bios.ps1 schreibt nichts'
}

# ==================================================================== update: parsers (real vendor files)

Test-Case 'biosauto' 'Versionen: Lenovo „N32ET90W (1.64 )“, HP „V70 Ver. 01.10.00“, Dell „1.26.1“, ASUS „2803“, Dell „A12“ werden richtig verglichen' {
    $null = New-BiosAutoContext 'hp-update'
    Assert-Equal (-1) (Compare-VxBiosVersion 'N32ET90W (1.64 )' '1.79') 'Lenovo älter'
    Assert-Equal 0 (Compare-VxBiosVersion 'N32ETA3W (1.79 )' '1.79') 'Lenovo gleich'
    Assert-Equal 1 (Compare-VxBiosVersion '01.13.01' 'V70 Ver. 01.10.00') 'HP neuer'
    Assert-Equal 0 (Compare-VxBiosVersion '1.10.0' '01.10.00') 'führende Nullen'
    Assert-Equal 1 (Compare-VxBiosVersion '1.26.1' '1.25.0') 'Dell'
    Assert-Equal 1 (Compare-VxBiosVersion '2901' '2803') 'ASUS'
    Assert-Equal 1 (Compare-VxBiosVersion 'A12' 'A09') 'Dell alt'
    Assert-Equal 1 (Compare-VxBiosVersion '1.10' '1.9') 'Zahlen statt Text'
    Assert-Equal $null (Compare-VxBiosVersion 'unbekannt' '1.2') 'keine Zahl'
}

Test-Case 'biosauto' 'Echte Herstellerdateien: HP-Feed (neueste zuerst, SHA-384), Lenovo-Katalog + Paket (Prüfsumme des Pakets = Katalog, SHA-256 des Installers, Befehl, Abhängigkeit), Lenovo-Readme, Dell-Katalog (SystemID / Modellname)' {
    $null = New-BiosAutoContext 'hp-update'
    $fx = Join-Path (Join-Path (Join-Path $AppRoot 'tests') 'fixtures') 'biosupdate'
    $hp = ConvertFrom-VxHpBiosFeed ([IO.File]::ReadAllText((Join-Path $fx 'hp-8B41.xml')))
    Assert-Equal '8B41' $hp.sysId 'Plattform'
    Assert-Equal '1.13.01' $hp.releases[0].version 'neueste zuerst'
    Assert-Equal '2026-07-08' $hp.releases[0].date 'Datum'
    Assert-Equal 'V70_01130100.bin' $hp.releases[0].bin 'Datei'
    Assert-True ($hp.releases[0].sha384.Length -eq 96 -and $hp.releases[0].md5.Length -eq 32) 'beide Prüfsummen'
    Assert-True ((Compare-VxBiosVersion $hp.releases[1].versionRaw $hp.releases[0].versionRaw) -lt 0) 'zweite ist älter'
    # Lenovo
    $catBytes = [IO.File]::ReadAllBytes((Join-Path $fx 'lenovo-catalog.xml'))
    $cat = @(ConvertFrom-VxLenovoCatalog (ConvertFrom-VxBiosBytes $catBytes))
    Assert-Equal 1 $cat.Count 'nur das BIOS-Paket (Firmware-Paket ausgeblendet)'
    $pkgBytes = [IO.File]::ReadAllBytes((Join-Path $fx 'lenovo-n32uj37w.xml'))
    Assert-Equal $cat[0].sha256 (Get-VxBiosBytesSha256 $pkgBytes) 'SHA-256 des echten Paket-XML = Katalogwert'
    $pkg = ConvertFrom-VxLenovoPackage (ConvertFrom-VxBiosBytes $pkgBytes)
    Assert-Equal '1.79' $pkg.version 'Version'
    Assert-Equal 'n32uj37w.exe' $pkg.installerName 'Installer'
    Assert-Equal '0a08340d47224cdac0726d3240198aed1f38604853fcf8fe40df20c91eaf1719' $pkg.installerSha256 'SHA-256 des Installers'
    Assert-True ($pkg.installCmd -match '^%PACKAGEPATH%\\winuptp\.exe') ('Installationsbefehl: ' + $pkg.installCmd)
    Assert-True ($pkg.signed -and $pkg.date -eq '2026-11-17') 'XML ist signiert, Datum'
    Assert-True (Test-VxLenovoLevel @($pkg.requiresLevels) 'N32ET90W (1.64 )') 'Version 1.64 darf auf 1.79'
    Assert-True (-not (Test-VxLenovoLevel @($pkg.requiresLevels) 'N32ET20W (1.10 )')) 'zu alte Version braucht erst ein Zwischen-Update'
    $lines = @(ConvertFrom-VxLenovoReadme ([IO.File]::ReadAllText((Join-Path $fx 'lenovo-n32uj37w.html'))))
    Assert-True (@($lines | Where-Object { $_ -match 'Fixed an issue where access to Lenovo Cloud' }).Count -eq 1) 'Änderungsliste des Herstellers'
    $plain = @(Get-VxBiosPlainHints $lines)
    Assert-True ($plain -contains 'Behebt Fehler.' -and $plain -contains 'Bringt Verbesserungen oder neue Funktionen.') ('Klartext: ' + ($plain -join ' | '))
    # Dell: the real catalog extract
    $dc = Join-Path $fx 'dell-catalog-sample.xml'
    $hits = @(Read-VxDellCatalogBios $dc '0C8C' 'Precision 3680 Tower')
    Assert-Equal '1.26.1,1.25.0,1.21.0' (@($hits | ForEach-Object { $_.version }) -join ',') 'neueste zuerst'
    Assert-Equal '2026-06-11' $hits[0].date 'Datum'
    Assert-Equal 'FOLDER14588397M/1/Precision3680_1.26.1.exe' $hits[0].path 'Pfad'
    Assert-Equal 32 $hits[0].md5.Length 'MD5'
    Assert-True ($hits[0].critical -eq $true -or $hits[0].critical -eq $false) 'Dringlichkeit gelesen'
    Assert-Equal 3 @(Read-VxDellCatalogBios $dc '' 'Precision-3680-Tower').Count 'ohne SystemID über den Modellnamen'
    Assert-Equal 0 @(Read-VxDellCatalogBios $dc 'FFFF' 'x').Count 'andere SystemID: nichts'
    Assert-Equal 1 @(Read-VxDellCatalogBios $dc '06C7' 'T3420').Count 'anderes Modell: eigener Eintrag'
}

Test-Case 'biosauto' 'Offizielle Quellen: nur HTTPS, nur Hersteller-Hosts (auch Weiterleitungen); Download-Funktion lehnt fremde Adressen ab, bevor etwas geladen wird' {
    $null = New-BiosAutoContext 'hp-update'
    $hosts = @('ftp.hp.com')
    foreach ($u in @('http://ftp.hp.com/pub/pcbios/8B41/8B41.xml', 'https://evil.example.com/pub/pcbios/8B41/8B41.xml', 'https://ftp.hp.com.evil.example/x.xml', 'ftp://ftp.hp.com/x')) {
        $thrown = $false; try { $null = Get-VxBiosOfficialBytes $u $hosts } catch { $thrown = $true }
        Assert-True $thrown ('abgelehnt: ' + $u)
    }
    $dest = Join-Path (New-TempDir 'dl') 'x.bin'
    foreach ($u in @('http://downloads.dell.com/a.exe', 'https://evil.example.com/a.exe', 'https://downloads.dell.com.evil.example/a.exe')) {
        $thrown = ''; try { $null = Save-VxOfficialDownload $u $dest @('downloads.dell.com') 'md5' ('0' * 32) 1000 'Test' } catch { $thrown = $_.Exception.Message }
        Assert-True ($thrown -match 'HTTPS|offiziellen') ('Download abgelehnt: ' + $u + ' – ' + $thrown)
        Assert-True (-not [IO.File]::Exists($dest) -and -not [IO.File]::Exists($dest + '.part')) 'nichts liegt auf der Platte'
    }
    # the checksum functions agree with the standard tools
    $f = Join-Path (New-TempDir 'hash') 'a.bin'
    [IO.File]::WriteAllBytes($f, [byte[]](1..200))
    foreach ($a in @('md5', 'sha1', 'sha256', 'sha384')) { Assert-True ((Get-VxBiosHashHex $f $a).Length -gt 30) ('Hash ' + $a) }
    Assert-Equal (Get-VxFileSha256 $f) (Get-VxBiosHashHex $f 'sha256') 'SHA-256 = Lab-Funktion'
}

# ==================================================================== update: check

Test-Case 'biosauto' 'HP: neue Version 01.13.01 im echten Feed, Hash SHA-384, Weg HP Image Assistant, alle Prüfungen bestanden -> Knopf frei' {
    $null = New-BiosAutoContext 'hp-update'
    $r = Get-BaResult 'bios-update-check'
    Assert-Equal 'update-available' $r.status 'Status'
    Assert-Equal 'V70 Ver. 01.10.00' $r.current.version 'aktuelle Version'
    Assert-Equal '1.13.01' $r.latest.version 'neueste Version'
    Assert-Equal 'https://ftp.hp.com/pub/pcbios/8B41/8B41.xml' $r.source.url 'offizielle Quelle'
    Assert-True ($r.source.official -and $r.source.name -match 'HP') 'Quelle benannt'
    Assert-Equal 'sha384' $r.verify.algo 'Prüfsumme'
    Assert-Equal 96 $r.verify.expected.Length 'SHA-384 des Herstellers'
    Assert-Equal 'hp-hpia' $r.method.kind 'Weg'
    Assert-True ($r.method.automated -and $r.canStart -and $r.token) 'automatisch, startbar, Token'
    Assert-True ($r.warning.title -match 'riskanteste' -and @($r.warning.lines).Count -ge 3) 'klare Warnung'
    Assert-True ($r.rescue.text -match 'Wiederherstellung') 'Rettungshinweis'
    Assert-True (@($r.changelog.plain | Where-Object { $_ -match 'HP stuft' }).Count -eq 1) 'Klartext'
    $ids = @($r.checks | ForEach-Object { $_.id }) -join ','
    Assert-Equal 'admin,power,games,windows,bitlocker,rescue' $ids 'Prüfungen (Desktop)'
    Assert-Equal 0 @($r.blockers).Count 'keine Blocker'
    Assert-True ($r.bitlocker.needed -eq $false -and $r.bitlocker.rebootCount -eq 2) 'HP-PC ohne BitLocker: keine Pause nötig'
}

Test-Case 'biosauto' 'Lenovo: 1.64 -> 1.79 aus dem echten Katalog, Paket-Prüfsumme geprüft, Änderungsliste + Klartext, Laptop-Prüfungen (Netzteil, Akku > 50 %)' {
    $null = New-BiosAutoContext 'lenovo-thinkpad' 'laptop'
    $r = Get-BaResult 'bios-update-check'
    Assert-Equal 'update-available' $r.status 'Status'
    Assert-Equal '1.79' $r.latest.version 'Version'
    Assert-Equal '2026-11-17' $r.latest.date 'Datum'
    Assert-Equal 'https://download.lenovo.com/pccbbs/mobiles/n32uj37w.exe' $r.latest.url 'Download-Adresse'
    Assert-Equal 'sha256' $r.verify.algo 'Prüfsumme'
    Assert-Equal '0a08340d47224cdac0726d3240198aed1f38604853fcf8fe40df20c91eaf1719' $r.verify.expected 'SHA-256'
    Assert-Equal 'lenovo-package' $r.method.kind 'Weg'
    Assert-True $r.method.automated 'automatisch (winuptp.exe ist erlaubt)'
    Assert-True (@($r.changelog.lines | Where-Object { $_ -match 'SecureWipe' }).Count -ge 1) 'Änderungsliste'
    Assert-True (@($r.changelog.plain) -contains 'Behebt Fehler.') 'Klartext'
    Assert-Equal 'en' $r.changelog.language 'Sprache der Herstellertexte'
    Assert-Equal 'admin,power,battery,games,windows,bitlocker,rescue' (@($r.checks | ForEach-Object { $_.id }) -join ',') 'Laptop-Prüfungen'
    Assert-True ($r.canStart) 'startbar'
    # a package that needs an intermediate version is never started
    $c2 = New-BiosAutoContext 'lenovo-thinkpad' 'laptop'
    $raw = Read-VxJsonFile (Join-Path (Join-Path (Join-Path (Join-Path $AppRoot 'tests') 'fixtures') 'bios') 'lenovo-thinkpad-x1.json')
    $raw.bios.SMBIOSBIOSVersion = 'N32ET20W (1.10 )'
    $tmp = Join-Path (New-TempDir 'oldlen') 'old.json'
    [IO.File]::WriteAllText($tmp, (ConvertTo-Json -InputObject $raw -Depth 10), (New-Object Text.UTF8Encoding($false)))
    $c2.BiosFixture = $tmp
    $r = Get-BaResult 'bios-update-check'
    Assert-True ($r.status -eq 'update-available' -and -not $r.method.automated -and -not $r.canStart -and $r.guided.reason -match 'Zwischenversion') 'Zwischen-Update nötig: nur Anleitung'
}

Test-Case 'biosauto' 'Dell: 1.21.0 -> 1.26.1 aus dem (echten) Katalogauszug, MD5, BitLocker an: Pause für zwei Neustarts angekündigt' {
    $null = New-BiosAutoContext 'dell-precision'
    $r = Get-BaResult 'bios-update-check'
    Assert-Equal 'update-available' $r.status 'Status'
    Assert-Equal '1.26.1' $r.latest.version 'Version'
    Assert-Equal 'md5' $r.verify.algo 'Prüfsumme'
    Assert-Equal 'https://downloads.dell.com/FOLDER14588397M/1/Precision3680_1.26.1.exe' $r.latest.url 'Adresse'
    Assert-Equal 'dell-dup' $r.method.kind 'Weg'
    Assert-True ($r.method.text -match '/s' -and $r.verify.text -match 'Signatur von Dell') 'erklärt den Schalter und die Prüfung'
    Assert-True ($r.bitlocker.needed -and $r.bitlocker.rebootCount -eq 2) 'BitLocker'
    $bl = @($r.checks | Where-Object { $_.id -eq 'bitlocker' })[0]
    Assert-True ($bl.state -eq 'info' -and $bl.detail -match 'Suspend-BitLocker' -and $bl.detail -match '2 Neustarts') 'erklärt die Pause'
    Assert-True ($r.canStart) 'startbar'
}

Test-Case 'biosauto' 'Windows Update (UEFI-Kapsel) ist der bevorzugte Weg, wenn er das Firmware-Update anbietet' {
    $null = New-BiosAutoContext 'dell-capsule'
    $r = Get-BaResult 'bios-update-check'
    Assert-Equal 'windows-update' $r.method.kind 'Weg'
    Assert-Equal 'update-available' $r.status 'Status'
    Assert-Equal '1.26.1' $r.latest.version 'Version aus dem Titel'
    Assert-True ($r.source.name -match 'Windows Update' -and $r.verify.text -match 'Windows Update und das BIOS selbst') 'Quelle + Prüfung'
    Assert-Equal 'System Firmware' $r.capsule.device.name 'Firmware-Gerät erkannt'
}

Test-Case 'biosauto' 'ASUS/MSI/…: Hersteller-Seite nicht erreichbar -> ehrlich „kann ich gerade nicht prüfen“, kürzester sicherer Weg (USB-Stick im BIOS) als Anleitung, Rettungshinweis, nie von VELOX startbar' {
    $null = New-BiosAutoContext 'asus-update'
    (Get-BaSim).update.docs.Remove('asusList')
    $r = Get-BaResult 'bios-update-check'
    Assert-Equal 'unknown' $r.status 'Status'
    Assert-True ($r.reason -match 'Bot-Schutz|nicht geklappt|lässt VELOX') ('Grund: ' + $r.reason)
    Assert-True (-not $r.canStart -and -not $r.canOffer -and -not $r.method.automated -and -not $r.token) 'nie startbar'
    Assert-True ($r.guided.steps.Count -ge 3 -and $r.guided.text -match 'EZ Flash' -and $r.guided.supportUrl -like 'https://www.asus.com/*') 'Anleitung'
    Assert-True ($r.rescue.text -match 'FlashBack') 'Rettungshinweis'
    $j = Invoke-BaJob 'bios-update-apply' @{ confirm = $true; acknowledged = $true; token = 'x' }
    Assert-Equal 'error' $j.status 'Apply lehnt ab'
    # and with the answer of the official source: found, but still never started by VELOX itself (only the stick is prepared)
    $null = New-BiosAutoContext 'asus-update'
    $r = Get-BaResult 'bios-update-check'
    Assert-Equal 'update-available' $r.status 'mit Antwort: Update da'
    Assert-True (-not $r.canStart -and -not $r.canOffer -and -not $r.method.automated) 'VELOX startet auch dann nichts'
    $j = Invoke-BaJob 'bios-update-apply' @{ confirm = $true; acknowledged = $true; token = $r.token }
    Assert-Equal 'error' $j.status 'bios-update-apply flasht nie ein Mainboard (nur bios-usb-prepare bereitet einen Stick vor)'
}
Test-Case 'biosauto' 'Prüfungen: Akku, Netzteil, laufendes Spiel, offener Windows-Neustart, Update-Dienst, Adminrechte – jede einzelne sperrt (fail), nie still' {
    $null = New-BiosAutoContext 'lenovo-thinkpad' 'laptop'
    $sim = Get-BaSim
    $cases = @(
        @{ k = 'acPower'; v = $false; id = 'power'; txt = 'Akku' },
        @{ k = 'batteryPercent'; v = 50; id = 'battery'; txt = 'mehr als 50' },
        @{ k = 'batteryPercent'; v = 49; id = 'battery'; txt = '49' },
        @{ k = 'games'; v = @('FiveM'); id = 'games'; txt = 'FiveM' },
        @{ k = 'pendingReboot'; v = $true; id = 'windows'; txt = 'Neustart' },
        @{ k = 'updateBusy'; v = $true; id = 'windows'; txt = 'installiert gerade' },
        @{ k = 'admin'; v = $false; id = 'admin'; txt = 'Administrator' }
    )
    foreach ($c in $cases) {
        $null = New-BiosAutoContext 'lenovo-thinkpad' 'laptop'
        (Get-BaSim).update.env[$c.k] = $c.v
        $r = Get-BaResult 'bios-update-check'
        $ck = @($r.checks | Where-Object { $_.id -eq $c.id })[0]
        Assert-Equal 'fail' $ck.state ('fail bei ' + $c.k + '=' + $c.v)
        Assert-True ($ck.detail -match $c.txt -and $ck.fix) ('Text + Abhilfe: ' + $ck.detail)
        Assert-True (-not $r.canStart -and @($r.blockers).Count -ge 1) 'Knopf gesperrt'
        Assert-True ($r.canOffer -and $r.token) 'das Angebot bleibt sichtbar (damit man sieht, was fehlt)'
    }
    # exactly above the limit is fine
    $null = New-BiosAutoContext 'lenovo-thinkpad' 'laptop'
    (Get-BaSim).update.env['batteryPercent'] = 51
    Assert-True (Get-BaResult 'bios-update-check').canStart '51 % reicht'
    # unreadable power state on a laptop is a fail, not a guess
    $null = New-BiosAutoContext 'lenovo-thinkpad' 'laptop'
    (Get-BaSim).update.env['acPower'] = $null
    $r = Get-BaResult 'bios-update-check'
    Assert-True (@($r.checks | Where-Object { $_.id -eq 'power' })[0].state -eq 'fail') 'unbekannt = nicht starten'
}

# ==================================================================== update: apply

Test-Case 'biosauto' 'Dell-Update komplett: Bestätigung + Warnung + Token nötig; BitLocker für 2 Neustarts pausiert; Merkbuch; vor dem Neustart „wartet“, danach „BIOS-Update erfolgreich: jetzt Version 1.26.1“' {
    $null = New-BiosAutoContext 'dell-precision'
    $c = Get-BaResult 'bios-update-check'
    foreach ($bad in @(@{ }, @{ confirm = $true; token = $c.token }, @{ acknowledged = $true; token = $c.token }, @{ confirm = $true; acknowledged = $true }, @{ confirm = $true; acknowledged = $true; token = 'falsch' })) {
        $j = Invoke-BaJob 'bios-update-apply' $bad
        Assert-Equal 'error' $j.status ('abgelehnt: ' + (ConvertTo-Json $bad -Compress))
    }
    Assert-Equal 0 @((Get-BaSim).calls).Count 'bis hier nichts gestartet'
    $j = Invoke-BaJob 'bios-update-apply' @{ confirm = $true; acknowledged = $true; token = $c.token }
    Assert-Equal 'done' $j.status ('Job: ' + $j.error)
    $r = $j.result
    Assert-True ($r.ok -and $r.started -and $r.rebootRequired -and $r.bitlockerPaused) 'gestartet, Neustart nötig, BitLocker pausiert'
    Assert-True ($r.message -match 'nichts ausschalten' -and $r.expectedVersion -eq '1.26.1') 'klare Ansage'
    $calls = @((Get-BaSim).calls)
    Assert-Equal 'suspend-bitlocker 2,update dell-dup -> 1.26.1' ($calls -join ',') 'erst BitLocker, dann das offizielle Paket'
    $s = Get-VxBiosPendingSummary
    Assert-Equal 1 $s.count 'ein Update wartet'
    Assert-Equal '1.21.0' $s.update.fromVersion 'merkt sich die alte Version'
    $rc = Get-BaResult 'bios-recheck' @{}
    Assert-Equal 'waiting' $rc.update.state 'vor dem Neustart: wartet'
    Assert-True ($rc.update.text -match 'Neustart') 'sagt, was zu tun ist'
    $rc = Get-BaResult 'bios-recheck' @{ simulateReboot = $true }
    Assert-Equal 'verified' $rc.update.state 'nach dem Neustart: bestätigt'
    Assert-Equal 'BIOS-Update erfolgreich: jetzt Version 1.26.1 (vorher 1.21.0).' $rc.update.text 'Text'
    Assert-Equal 0 (Get-VxBiosPendingSummary).count 'Merkbuch leer'
    $scan = Get-BaResult 'bios-scan' @{}
    Assert-Equal '1.26.1' $scan.facts.bios.version 'der BIOS-Check sieht die neue Version'
    $again = Get-BaResult 'bios-update-check'
    Assert-Equal 'up-to-date' $again.status 'danach „aktuell“'
    Assert-True (-not $again.canStart -and -not $again.token) 'nichts mehr anzubieten'
}

Test-Case 'biosauto' 'Fehlgeschlagene Prüfung beim Klick: nichts wird gestartet, keine BitLocker-Pause, klare Gründe' {
    $null = New-BiosAutoContext 'lenovo-thinkpad' 'laptop'
    $c = Get-BaResult 'bios-update-check'
    Assert-True $c.canStart 'beim Prüfen noch frei'
    (Get-BaSim).update.env['batteryPercent'] = 30        # between the check and the click
    $j = Invoke-BaJob 'bios-update-apply' @{ confirm = $true; acknowledged = $true; token = $c.token }
    Assert-Equal 'done' $j.status 'Job läuft durch'
    Assert-True ($j.result.blocked -and -not $j.result.ok -and -not $j.result.started) 'blockiert'
    Assert-True (@($j.result.blockers | Where-Object { $_ -match '30 %' }).Count -eq 1) 'Grund genannt'
    Assert-Equal 0 @((Get-BaSim).calls).Count 'nichts aufgerufen (auch kein BitLocker, kein Paket)'
    Assert-True ($null -eq (Read-VxBiosLedger).update) 'kein Merkbuch-Eintrag'
    # changed BIOS version since the check -> refuse
    $null = New-BiosAutoContext 'dell-precision'
    $c = Get-BaResult 'bios-update-check'
    $offer = Get-VxBiosUpdateOfferFile
    $o = Read-VxJsonFile $offer
    $o.checkedAt = (Get-Date).AddHours(-30).ToString('yyyy-MM-ddTHH:mm:ss')
    [IO.File]::WriteAllText($offer, (ConvertTo-Json -InputObject $o -Depth 12), (New-Object Text.UTF8Encoding($false)))
    $j = Invoke-BaJob 'bios-update-apply' @{ confirm = $true; acknowledged = $true; token = $c.token }
    Assert-True ($j.status -eq 'error' -and $j.error -match 'älter als ein Tag') 'altes Angebot verfällt'
    Assert-Equal 0 @((Get-BaSim).calls).Count 'nichts gestartet'
}

Test-Case 'biosauto' 'Ausführung scheitert (Paket meldet Fehler): ehrliche Meldung, kein Merkbuch-Eintrag; Nachprüfung: Version unverändert nach Neustart = fehlgeschlagen' {
    $null = New-BiosAutoContext 'dell-precision'
    (Get-BaSim).update.apply['exit'] = 8
    (Get-BaSim).update.apply['message'] = 'Dell meldet: das ist keine neuere Version (Downgrade wird blockiert).'
    $c = Get-BaResult 'bios-update-check'
    $r = Get-BaResult 'bios-update-apply' @{ confirm = $true; acknowledged = $true; token = $c.token }
    Assert-True (-not $r.ok -and $r.started -and $r.message -match 'Downgrade') 'Fehlertext'
    Assert-True ($null -eq (Read-VxBiosLedger).update) 'nichts wartet'
    # verification logic on its own
    $facts = @{ bios = @{ version = '1.21.0' } }
    $u = @{ fromVersion = '1.21.0'; expectedVersion = '1.26.1'; bootAtStart = '2026-10-30T08:00:00' }
    Assert-Equal 'waiting' (Get-VxBiosUpdateVerification $u $facts '2026-10-30T08:00:00').state 'kein Neustart'
    $v = Get-VxBiosUpdateVerification $u $facts '2026-10-31T09:00:00'
    Assert-Equal 'failed' $v.state 'Neustart, Version gleich'
    Assert-True ($v.text -match 'noch Version 1.21.0') 'Text'
    $facts2 = @{ bios = @{ version = '1.24.0' } }
    Assert-Equal 'failed' (Get-VxBiosUpdateVerification $u $facts2 '2026-10-31T09:00:00').state 'Version geändert, aber nicht die erwartete'
    $facts3 = @{ bios = @{ version = '1.27.0' } }
    Assert-Equal 'verified' (Get-VxBiosUpdateVerification $u $facts3 '2026-10-31T09:00:00').state 'neuer als erwartet ist auch gut'
}

Test-Case 'biosauto' 'Windows-Update-Weg und HP Image Assistant werden im Testmodus nur protokolliert; ohne installiertes HPIA bleibt es bei der Anleitung' {
    $null = New-BiosAutoContext 'dell-capsule'
    $c = Get-BaResult 'bios-update-check'
    $r = Get-BaResult 'bios-update-apply' @{ confirm = $true; acknowledged = $true; token = $c.token }
    Assert-True ($r.ok -and $r.method -eq 'windows-update') 'Windows Update'
    Assert-True (@((Get-BaSim).calls) -contains 'update windows-update -> 1.26.1') 'protokolliert'
    $null = New-BiosAutoContext 'hp-update'
    (Get-BaSim).update.tool['installed'] = $false
    $c = Get-BaResult 'bios-update-check'
    Assert-True (-not $c.method.automated -and $c.method.kind -eq 'guided' -and $c.guided.installUrl -like 'https://www.hp.com/*' -and $c.guided.reason -match 'nicht installiert') 'HPIA fehlt: geführt, offizieller Link'
    Assert-True (-not $c.canStart) 'nicht startbar'
    $null = New-BiosAutoContext 'hp-update'
    $c = Get-BaResult 'bios-update-check'
    $r = Get-BaResult 'bios-update-apply' @{ confirm = $true; acknowledged = $true; token = $c.token }
    Assert-True ($r.ok -and $r.method -eq 'hp-hpia') 'HPIA'
}

Test-Case 'biosauto' 'Quelltext der Updates: nur offizielle Programme, keine eigenen Flasher, keine fremden Befehle' {
    $all = ''
    foreach ($n in @('BiosUpdate', 'BiosUpdateChecks', 'BiosUpdateVendors')) { $all += [IO.File]::ReadAllText((Join-Path (Join-Path $AppRoot 'core') ($n + '.ps1')), [Text.Encoding]::UTF8) }
    foreach ($bad in @('Invoke-Expression', 'iex ', 'bcdedit', 'Flash-HPBIOS', 'Update-HPFirmware', 'AFUWIN', 'fpt.exe', 'afuefix', 'amifldrv', 'cmd /c', 'cmd.exe', 'Set-ExecutionPolicy', 'Start-BitsTransfer', 'Invoke-WebRequest', 'Invoke-RestMethod', 'curl ', 'DownloadString')) {
        Assert-True ($all.IndexOf($bad, [StringComparison]::OrdinalIgnoreCase) -lt 0) ('Update-Quelltext enthält ' + $bad)
    }
    # every URL baked into code is https
    foreach ($m in [regex]::Matches($all, "['""](http://[^'""]+)['""]")) { throw ('http-Adresse im Code: ' + $m.Groups[1].Value) }
    # the only things that get started
    $started = @([regex]::Matches($all, "Invoke-VxNative -FilePath ([^ ]+)") | ForEach-Object { $_.Groups[1].Value } | Sort-Object -Unique)
    Assert-Equal '([string]$Method.toolPath),(Get-VxSystemTool,$dest,$exe' ($started -join ',') ('gestartet wird nur: ' + ($started -join ','))
}

Test-Case 'biosauto' 'Merkbuch + Nachprüfung: Ledger steht im Datenordner (sim-Datei), nur Namen/Werte/Zeiten; ohne Einträge sagt die Nachprüfung „nichts wartet“; API-Funktionen liefern Zusammenfassung und Fähigkeiten' {
    $null = New-BiosAutoContext 'dell-alienware'
    $rc = Get-BaResult 'bios-recheck' @{}
    Assert-True (-not $rc.checked -and $rc.message -match 'nichts') 'leer'
    Assert-True ((Get-VxBiosLedgerFile) -match 'bios-auto-sim\.json$') 'Testmodus hat eine eigene Datei'
    $null = Get-BaResult 'bios-settings-apply' @{ goals = @('rebar'); confirm = $true }
    $led = [IO.File]::ReadAllText((Get-VxBiosLedgerFile))
    Assert-True ($led -match 'Above4GDecoding' -and $led -notmatch '(?i)password|passwort') 'nur Namen und Werte'
    $cap = Get-VxBiosCapabilities
    Assert-True ($cap.settingsWritable -and $cap.vendor -eq 'dell') 'Fähigkeiten: Dell schreibbar'
    $c = New-TestContext -DataDir (Join-Path $AppRoot 'data'); $c.BiosFixture = 'msi-7800x3d'
    $cap = Get-VxBiosCapabilities
    Assert-True (-not $cap.settingsWritable -and $cap.readOnlyText -match 'MSI|keine offizielle') 'MSI: nur lesen'
    # job types + register
    foreach ($t in @('bios-settings', 'bios-settings-apply', 'bios-settings-revert', 'bios-recheck', 'bios-update-check', 'bios-update-apply')) { Assert-True ((Get-VxJobTypes) -contains $t) ('Job-Typ ' + $t) }
    foreach ($t in @('bios-settings-apply', 'bios-settings-revert', 'bios-update-apply')) { Assert-True ((Get-VxMutatingJobTypes) -contains $t) ('verändert das System: ' + $t) }
    foreach ($t in @('bios-settings', 'bios-recheck', 'bios-update-check')) { Assert-True ((Get-VxMutatingJobTypes) -notcontains $t) ('nur lesend: ' + $t) }
    foreach ($n in @('BiosVendor', 'BiosVendorLedger', 'BiosUpdate', 'BiosUpdateChecks', 'BiosUpdateVendors')) { Assert-True ((Get-VxCoreNames) -contains $n) ('Kerndatei ' + $n) }
}

# ==================================================================== UI mock data = backend (tests/ui/biosauto-sample.json)

# What the UI mock (tests/ui/mock-bios.mjs) serves for the BIOS-Automatik: the backend's own output for the fake PCs.
# VELOX_UPDATE_SNAPSHOTS=1 pwsh tests/Run-Tests.ps1 -Only biosauto  rewrites the file.
Test-Case 'biosauto' 'Mock-Daten = Backend (tests/ui/biosauto-sample.json): Scan, Fähigkeiten, Einstellungen, Setzen, Nachprüfung, Rückgängig, BIOS-Update-Prüfung je Fake-PC' {
    $volatile = @('scanned', 'checkedAt', 'durationMs', 'appliedAt', 'startedAt', 'at', 'backupId', 'bootTime')
    function ConvertTo-BaCanon($o) {
        if ($null -eq $o) { return $null }
        if ($o -is [string]) { return ($o -replace '\d{14}', '00000000000000') }   # ledger ids carry a timestamp (setting-<goal>-yyyyMMddHHmmss)
        if ($o -is [System.Collections.IDictionary] -or $o -is [System.Management.Automation.PSCustomObject]) {
            $d = [ordered]@{}
            $keys = if ($o -is [System.Collections.IDictionary]) { @($o.Keys) } else { @($o.PSObject.Properties.Name) }
            foreach ($k in ($keys | Sort-Object)) {
                if ($volatile -contains [string]$k) { continue }
                $v = if ($o -is [System.Collections.IDictionary]) { $o[$k] } else { $o.$k }
                $d[[string]$k] = ConvertTo-BaCanon $v
            }
            return $d
        }
        if ($o -is [System.Collections.IEnumerable] -and $o -isnot [string]) { return ,@(foreach ($i in $o) { ConvertTo-BaCanon $i }) }
        return $o
    }
    $out = [ordered]@{}
    $sc = { param($auto, $bios, $profile) $c = New-BiosAutoContext $auto $profile; if ($bios) { $c.BiosFixture = $bios }; return $c }
    # --- settings scenarios
    foreach ($s in @(@{ n = 'dell'; auto = 'dell-alienware'; bios = $null; prof = 'desktop' }, @{ n = 'hp'; auto = 'hp-omen'; bios = $null; prof = 'desktop' }, @{ n = 'dell-notool'; auto = 'dell-no-tool'; bios = $null; prof = 'desktop' })) {
        $null = & $sc $s.auto $s.bios $s.prof
        $e = [ordered]@{}
        $e.scan = Get-BaResult 'bios-scan'
        $e.caps = Get-VxBiosCapabilities
        $e.settings = Get-BaResult 'bios-settings'
        $e.pendingEmpty = Get-VxBiosPendingSummary
        $goals = @($e.settings.plan.goals | Where-Object { $_.canApply } | ForEach-Object { $_.id })
        if ($goals.Count -gt 0) {
            if ($e.settings.plan.passwordSet -eq $true) {
                $e.applyNeedsPassword = Get-BaResult 'bios-settings-apply' @{ goals = $goals; confirm = $true }
                $e.apply = Get-BaResult 'bios-settings-apply' @{ goals = $goals; confirm = $true; password = 'omen-test-pw' }
            } else { $e.apply = Get-BaResult 'bios-settings-apply' @{ goals = $goals; confirm = $true } }
            $e.pendingAfterApply = Get-VxBiosPendingSummary
            $e.recheckWaiting = Get-BaResult 'bios-recheck' @{}
            $e.recheckDone = Get-BaResult 'bios-recheck' @{ simulateReboot = $true }
            $e.scanAfter = Get-BaResult 'bios-scan'
            $e.settingsAfter = Get-BaResult 'bios-settings'
        }
        $out[$s.n] = $e
    }
    # revert result (Dell)
    $null = New-BiosAutoContext 'dell-alienware'
    $ap = Get-BaResult 'bios-settings-apply' @{ goals = @('ram-profile'); confirm = $true }
    $out['dell'].revert = Get-BaResult 'bios-settings-revert' @{ backupId = $ap.backupId }
    # --- a read-only vendor (no interface fixture)
    $c = New-TestContext -DataDir (Join-Path $AppRoot 'data'); $c.BiosFixture = 'asus-5800x3d'
    $out['asus'] = [ordered]@{ caps = Get-VxBiosCapabilities; settings = Get-BaResult 'bios-settings'; pendingEmpty = Get-VxBiosPendingSummary }
    # --- BIOS update scenarios
    $upd = [ordered]@{}
    foreach ($u in @(@{ n = 'hp'; a = 'hp-update'; p = 'desktop' }, @{ n = 'lenovo'; a = 'lenovo-thinkpad'; p = 'laptop' }, @{ n = 'dell'; a = 'dell-precision'; p = 'desktop' }, @{ n = 'capsule'; a = 'dell-capsule'; p = 'desktop' }, @{ n = 'asus'; a = 'asus-update'; p = 'desktop' })) {
        $null = New-BiosAutoContext $u.a $u.p
        $upd[$u.n] = [ordered]@{ check = Get-BaResult 'bios-update-check' }
    }
    $null = New-BiosAutoContext 'lenovo-thinkpad' 'laptop'
    (Get-BaSim).update.env['batteryPercent'] = 30; (Get-BaSim).update.env['acPower'] = $false
    $upd['lenovo-blocked'] = [ordered]@{ check = Get-BaResult 'bios-update-check' }
    $null = New-BiosAutoContext 'dell-precision'
    $c0 = Get-BaResult 'bios-update-check'
    $upd['dell'].apply = Get-BaResult 'bios-update-apply' @{ confirm = $true; acknowledged = $true; token = $c0.token }
    $upd['dell'].pending = Get-VxBiosPendingSummary
    $upd['dell'].recheckWaiting = Get-BaResult 'bios-recheck' @{}
    $upd['dell'].recheckDone = Get-BaResult 'bios-recheck' @{ simulateReboot = $true }
    $upd['dell'].checkAfter = Get-BaResult 'bios-update-check'
    $out['update'] = $upd
    $snap = Join-Path (Join-Path (Join-Path $AppRoot 'tests') 'ui') 'biosauto-sample.json'
    $nowJson = ConvertTo-Json -InputObject (ConvertTo-BaCanon $out) -Depth 40 -Compress
    if ([Environment]::GetEnvironmentVariable('VELOX_UPDATE_SNAPSHOTS') -eq '1') {
        [IO.File]::WriteAllText($snap, (ConvertTo-Json -InputObject (ConvertFrom-Json $nowJson) -Depth 40) + "`n", (New-Object Text.UTF8Encoding($false)))
        Add-Note 'tests/ui/biosauto-sample.json neu geschrieben.'
    }
    Assert-True ([IO.File]::Exists($snap)) 'tests/ui/biosauto-sample.json fehlt (VELOX_UPDATE_SNAPSHOTS=1 pwsh tests/Run-Tests.ps1 -Only biosauto)'
    $old = ConvertTo-Json -InputObject (ConvertTo-BaCanon (ConvertFrom-Json ([IO.File]::ReadAllText($snap, [Text.Encoding]::UTF8)))) -Depth 40 -Compress
    Assert-True ($old -eq $nowJson) 'tests/ui/biosauto-sample.json ist veraltet: VELOX_UPDATE_SNAPSHOTS=1 pwsh tests/Run-Tests.ps1 -Only biosauto'
}
