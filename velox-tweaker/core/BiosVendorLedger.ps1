# VELOX - core/BiosVendorLedger.ps1
# BIOS-Automatik, Teil 2: das Merkbuch ("was wartet auf den Neustart?") und die automatische Nachpruefung.
#
#   bios-auto.json im Datenordner (im Testmodus bios-auto-sim.json):
#     { version, pending: [ { id, kind: 'setting', goal, title, vendor, attr, from, to, backupId, appliedAt,
#                             bootAtApply, status: pending|done|failed|reverted, checkedAt, resultText } ],
#       update: $null | { method, vendor, fromVersion, expectedVersion, startedAt, bootAtStart, status, title, resultText },
#       history: [ letzte 20 erledigte Nachpruefungen ] }
#   Nie ein Passwort, nie ein Schluessel: nur Namen, Werte und Zeiten.
#
#   Get-VxBiosPendingSummary   lesen, schnell (kein Scan) - fuer Start / BIOS-Seite / Hinweispunkt
#   Invoke-VxBiosRecheckJob    job 'bios-recheck' { simulateReboot? }  liest das BIOS neu und meldet, was jetzt gilt
#   Invoke-VxBiosApi           GET /api/bios/pending, GET /api/bios/capabilities
# Nur Funktionsdefinitionen.

function Get-VxBiosLedgerFile {
    $suffix = ''
    if ($global:VxCtx.Simulate) { $suffix = '-sim' }
    return (Get-VxDataPath ('bios-auto' + $suffix + '.json'))
}

function Read-VxBiosLedger {
    $f = Get-VxBiosLedgerFile
    $l = $null
    if ([IO.File]::Exists($f)) { try { $l = ConvertTo-VxHashtable (Read-VxJsonFile $f) } catch { $l = $null } }
    if ($null -eq $l) { $l = @{} }
    if (-not $l.ContainsKey('pending') -or $null -eq $l['pending']) { $l['pending'] = @() }
    if (-not $l.ContainsKey('history') -or $null -eq $l['history']) { $l['history'] = @() }
    if (-not $l.ContainsKey('update')) { $l['update'] = $null }
    $l['version'] = 1
    $l['pending'] = @(@($l['pending']) | Where-Object { $null -ne $_ })
    return $l
}

function Save-VxBiosLedger($Ledger) {
    try { Write-VxJsonFile -Path (Get-VxBiosLedgerFile) -InputObject $Ledger }
    catch { Write-VxFileLog 'warn' ('BIOS-Automatik: Merkbuch nicht geschrieben: ' + $_.Exception.Message) }
}

# Last boot of this PC as ISO text (a fixture PC answers from its fixture).
function Get-VxBiosBootTimeIso {
    $sim = $null
    try { $sim = Get-VxBiosSimAuto } catch { $sim = $null }
    if ($null -ne $sim) { return [string]$sim.lastBoot }
    $ctx = $global:VxCtx
    if ($ctx.Windows -and -not $ctx.Simulate) {
        try { return (([datetime](Get-VxCim 'Win32_OperatingSystem')[0].LastBootUpTime).ToString('yyyy-MM-ddTHH:mm:ss')) } catch { return '' }
    }
    return ''
}

function Add-VxBiosPendingEntry($Entry) {
    $l = Read-VxBiosLedger
    $e = ConvertTo-VxHashtable $Entry
    $e['id'] = ([string]$e.kind + '-' + [string]$e.goal + '-' + (Get-Date).ToString('yyyyMMddHHmmss'))
    $e['status'] = 'pending'
    $e['checkedAt'] = $null
    $e['resultText'] = ''
    # a newer change of the same goal replaces an older one that still waits
    $keep = @(@($l.pending) | Where-Object { -not ([string]$_.kind -eq [string]$e.kind -and [string]$_.goal -eq [string]$e.goal -and [string]$_.status -eq 'pending') })
    $keep += $e
    $l['pending'] = $keep
    Save-VxBiosLedger $l
}

function Set-VxBiosPendingStatus([string]$BackupId, [string]$Goal, [string]$Status) {
    $l = Read-VxBiosLedger
    $ch = $false
    foreach ($p in @($l.pending)) {
        if ([string]$p.backupId -eq $BackupId -and [string]$p.goal -eq $Goal -and [string]$p.status -ne $Status) { $p['status'] = $Status; $ch = $true }
    }
    if ($ch) { Save-VxBiosLedger $l }
}

# Has the PC been restarted since $SinceIso? ($null = unknown)
function Test-VxBiosRebootedSince([string]$SinceIso, [string]$BootIso) {
    if (-not $SinceIso -or -not $BootIso) { return $null }
    return ([string]::CompareOrdinal($BootIso, $SinceIso) -gt 0)
}

# What is waiting. Read-only and cheap (the ledger plus one boot-time read).
function Get-VxBiosPendingSummary {
    $l = Read-VxBiosLedger
    $boot = Get-VxBiosBootTimeIso
    $items = @()
    foreach ($p in @($l.pending)) {
        if ([string]$p.status -ne 'pending') { continue }
        $reb = Test-VxBiosRebootedSince ([string]$p.bootAtApply) $boot
        if ($null -eq $reb) { $reb = (-not [string]::IsNullOrEmpty([string]$boot) -and [string]::CompareOrdinal($boot, [string]$p.appliedAt) -gt 0) }
        $items += [ordered]@{ id = [string]$p.id; kind = 'setting'; goal = [string]$p.goal; title = [string]$p.title; from = [string]$p.from; to = [string]$p.to; appliedAt = [string]$p.appliedAt; rebooted = [bool]$reb }
    }
    $upd = $null
    $u = $l['update']
    if ($null -ne $u -and [string]$u.status -eq 'pending') {
        $rb = Test-VxBiosRebootedSince ([string]$u.bootAtStart) $boot
        $upd = [ordered]@{ kind = 'update'; method = [string]$u.method; title = [string]$u.title; fromVersion = [string]$u.fromVersion; expectedVersion = [string]$u.expectedVersion; startedAt = [string]$u.startedAt; rebooted = [bool]$rb }
    }
    $hist = @(@($l.history) | Select-Object -Last 5)
    return [ordered]@{
        count = ($items.Count + $(if ($null -ne $upd) { 1 } else { 0 })); items = $items; update = $upd
        needsRecheck = (@($items | Where-Object { $_.rebooted }).Count -gt 0 -or ($null -ne $upd -and $upd.rebooted))
        lastResults = $hist
    }
}

# ------------------------------------------------------------------ simulated restart (tests + Testmodus)

# What a restart does to the simulated PC: pending BIOS values become current and the facts follow.
function Invoke-VxBiosSimReboot {
    $sim = Get-VxBiosSimAuto
    if ($null -eq $sim) { return $false }
    $data = Import-VxBiosVendorData
    foreach ($k in @($sim.attrs.Keys)) {
        $a = $sim.attrs[$k]
        if ($null -ne $a.pending) {
            $a.current = [string]$a.pending; $a.pending = $null
            # which goal does this attribute belong to? (the vendor's names of the goals)
            foreach ($g in @($data.goals)) {
                foreach ($rx in @(Get-VxProp $g.names ([string]$sim.vendor) @())) {
                    if ([regex]::IsMatch([string]$a.name, [string]$rx)) { $sim.overlay[[string]$g.id] = $true }
                }
            }
        }
    }
    # a staged BIOS update is flashed during this restart
    if ($null -ne $sim.updateStaged) { $sim.updateApplied = $sim.updateStaged; $sim.updateStaged = $null }
    $sim.bootNo = [int]$sim.bootNo + 1
    $sim.lastBoot = (Get-Date).AddSeconds(5).ToString('yyyy-MM-ddTHH:mm:ss')
    return $true
}

# The simulated PC's facts after the changes of Invoke-VxBiosSimReboot (called by Get-VxBiosRaw).
function Update-VxBiosRawForSim($Raw) {
    $sim = $null
    try { $sim = Get-VxBiosSimAuto } catch { return $Raw }
    if ($null -eq $sim -or ($sim.overlay.Count -eq 0 -and $null -eq $sim.updateApplied)) { return $Raw }
    $r = ConvertTo-VxHashtable $Raw
    if ($null -ne $sim.updateApplied) {
        $bi = ConvertTo-VxHashtable (Get-VxProp $r 'bios')
        $bi['SMBIOSBIOSVersion'] = [string]$sim.updateApplied.biosString
        if ([string]$sim.updateApplied.date) { $bi['ReleaseDate'] = [string]$sim.updateApplied.date }
        $r['bios'] = $bi
    }
    foreach ($g in @($sim.overlay.Keys)) {
        switch ([string]$g) {
            'secure-boot' { $r['secureBoot'] = 1 }
            'tpm' { $r['tpm'] = @{ present = $true; enabled = $true; activated = $true; specVersion = '2.0, 0, 1.38'; manufacturer = 'INTC' } }
            'virtualization' { if ($r.ContainsKey('processor') -and $r['processor'] -is [hashtable]) { $r['processor']['VirtualizationFirmwareEnabled'] = $true } }
            'rebar' { $r['nvidiaSmi'] = "BAR1 Memory Usage`n        Total                             : 16384 MiB`n        Used                              : 12 MiB`n        Free                              : 16372 MiB`n" }
            'ram-profile' {
                $mods = @()
                foreach ($m in @($r['memory'])) {
                    $mm = ConvertTo-VxHashtable $m
                    $rated = [int](Get-VxProp $mm 'Speed' 0)
                    $part = Get-VxRamPartSpeed ([string](Get-VxProp $mm 'PartNumber' ''))
                    if ($part -gt $rated) { $rated = $part }
                    $mm['ConfiguredClockSpeed'] = $rated
                    $mm['Speed'] = $rated
                    $mods += $mm
                }
                $r['memory'] = $mods
            }
        }
    }
    return $r
}

# ------------------------------------------------------------------ job: bios-recheck

# params { simulateReboot? (Testmodus only) }
function Invoke-VxBiosRecheckJob($Params) {
    $ctx = $global:VxCtx
    Set-VxProgress 0.05 'Lese das Merkbuch ...'
    if ([bool](Get-VxProp $Params 'simulateReboot' $false)) {
        if (-not ($ctx.Simulate -or -not $ctx.Windows)) { throw 'Ein simulierter Neustart gibt es nur im Testmodus.' }
        $null = Invoke-VxBiosSimReboot
        Write-VxLog 'info' '[Testmodus] Der PC gilt als neu gestartet.'
    }
    $l = Read-VxBiosLedger
    $boot = Get-VxBiosBootTimeIso
    $pend = @(@($l.pending) | Where-Object { [string]$_.status -eq 'pending' })
    $u = $l['update']
    $hasUpdate = ($null -ne $u -and [string]$u.status -eq 'pending')
    if ($pend.Count -eq 0 -and -not $hasUpdate) {
        Set-VxProgress 1 'Fertig'
        return [ordered]@{ checked = $false; message = 'Es wartet nichts auf einen Neustart.'; items = @(); update = $null; summary = [ordered]@{ done = 0; waiting = 0; failed = 0 } }
    }
    Set-VxProgress 0.2 'Lese das BIOS neu ...'
    $data = Import-VxBiosData
    $raw = Get-VxBiosRaw
    $facts = ConvertTo-VxBiosFacts $raw @() $data
    $vdata = Import-VxBiosVendorData
    $out = New-Object System.Collections.ArrayList
    $sum = [ordered]@{ done = 0; waiting = 0; failed = 0 }
    foreach ($p in $pend) {
        $g = @($vdata.goals | Where-Object { [string]$_.id -eq [string]$p.goal })
        $state = 'waiting'; $text = ''
        $reb = Test-VxBiosRebootedSince ([string]$p.bootAtApply) $boot
        $okNow = $false
        if ($g.Count -gt 0) { $okNow = ([string](Get-VxBiosFact $facts ([string]$g[0].verify.fact)) -eq [string]$g[0].verify.is) }
        else { $x = Get-VxBiosPlanVerify ([string]$p.goal); if ($null -ne $x) { $okNow = ([string](Get-VxBiosFact $facts ([string]$x.fact)) -eq [string]$x.is) } }
        if ($okNow) { $state = 'done'; $text = Get-VxBiosGoalDoneText ([string]$p.goal) $facts; if (-not $text) { $text = [string]$p.title + ' ist erledigt.' } }
        elseif ($reb -eq $true) {
            $state = 'failed'
            $text = ('Nach dem Neustart gilt „{0}“ noch nicht. Das BIOS hat die Änderung nicht übernommen – oft verhindert eine andere Einstellung oder ein Passwort das. Du kannst es im BIOS selbst einstellen (VELOX zeigt dir wo).' -f [string]$p.title)
            if ([string](Get-VxProp $p 'source' '') -eq 'plan') { $text = ('Nach dem Neustart gilt „{0}“ noch nicht. Hast du es im BIOS umgestellt und mit F10 gespeichert? Öffne die Liste noch einmal – VELOX zeigt dir den Weg.' -f [string]$p.title) }
        } else {
            $text = 'Noch nicht neu gestartet. Starte den PC neu (Neustart, nicht Herunterfahren – Windows-Schnellstart würde es sonst verschleppen).'
        }
        $sum[$(if ($state -eq 'done') { 'done' } elseif ($state -eq 'failed') { 'failed' } else { 'waiting' })]++
        if ($state -ne 'waiting') { $p['status'] = $state; $p['checkedAt'] = (Get-VxNowIso); $p['resultText'] = $text }
        [void]$out.Add([ordered]@{ id = [string]$p.id; goal = [string]$p.goal; title = [string]$p.title; state = $state; text = $text; from = [string]$p.from; to = [string]$p.to })
    }
    $updRes = $null
    if ($hasUpdate) {
        Set-VxProgress 0.6 'Prüfe die neue BIOS-Version ...'
        $updRes = Get-VxBiosUpdateVerification $u $facts $boot
        if ([string]$updRes.state -ne 'waiting') { $u['status'] = [string]$updRes.state; $u['resultText'] = [string]$updRes.text; $u['checkedAt'] = (Get-VxNowIso) }
        $sum[$(if ($updRes.state -eq 'verified') { 'done' } elseif ($updRes.state -eq 'waiting') { 'waiting' } else { 'failed' })]++
        $l['update'] = $u
    }
    # finished checks go to the history
    $hist = @($l.history)
    foreach ($o in $out) { if ($o.state -ne 'waiting') { $hist += [ordered]@{ at = (Get-VxNowIso); kind = 'setting'; goal = $o.goal; state = $o.state; text = $o.text } } }
    if ($null -ne $updRes -and $updRes.state -ne 'waiting') { $hist += [ordered]@{ at = (Get-VxNowIso); kind = 'update'; goal = 'bios-update'; state = [string]$updRes.state; text = [string]$updRes.text } }
    $l['history'] = @($hist | Select-Object -Last 20)
    Save-VxBiosLedger $l
    foreach ($o in $out) { if ($o.state -eq 'done') { Write-VxLog 'ok' ('BIOS-Nachprüfung: ' + $o.text) } elseif ($o.state -eq 'failed') { Write-VxLog 'warn' ('BIOS-Nachprüfung: ' + $o.text) } }
    if ($null -ne $updRes -and $updRes.state -ne 'waiting') { Write-VxLog $(if ($updRes.state -eq 'verified') { 'ok' } else { 'warn' }) ('BIOS-Update: ' + [string]$updRes.text) }
    Set-VxProgress 1 'Fertig'
    return [ordered]@{ checked = $true; items = $out.ToArray(); update = $updRes; summary = $sum; rebooted = ($null -ne $boot -and $boot -ne ''); bootTime = $boot; checkedAt = (Get-VxNowIso) }
}

# ------------------------------------------------------------------ HTTP: /api/bios/...

function Get-VxBiosCapabilities {
    $data = Import-VxBiosVendorData
    $raw = Get-VxBiosRaw
    $v = Get-VxBiosOemVendor $raw
    $w = (@('dell', 'hp', 'lenovo') -contains $v)
    $name = ''; $text = ''
    if ($w) { $name = [string](Get-VxProp $data.vendors $v).name }
    else { $ro = Get-VxProp $data.readOnly $v; if ($null -eq $ro) { $ro = $data.readOnly.generic }; $name = [string]$ro.name; $text = [string]$ro.text }
    return [ordered]@{ vendor = $v; vendorName = $name; settingsWritable = $w; readOnlyText = $text; boardFlash = (Test-VxBoardVendor $v) }
}

function Invoke-VxBiosApi($Context, [string]$Method, [string]$Path) {
    if ($Method -ne 'GET') { return $false }
    if ($Path -eq '/api/bios/pending') {
        Send-VxJson $Context 200 (Get-VxBiosPendingSummary)
        return $true
    }
    if ($Path -eq '/api/bios/capabilities') {
        Send-VxJson $Context 200 (Get-VxBiosCapabilities)
        return $true
    }
    return $false
}
