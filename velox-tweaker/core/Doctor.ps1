# VELOX - core/Doctor.ps1
# PC-Doktor: a READ-ONLY health centre. It reads disks (SMART/reliability), crashes (bluescreens, WHEA,
# app crashes), drivers and devices, start-up times, Windows and security settings and the battery,
# grades every area and explains it in simple German with a way to the fix (a VELOX page/tweak, a
# Windows settings page or a step list). It never changes anything on the PC; the only things it
# writes are its own cache files in the data root and - when the user asks - the HTML report in the
# user's Downloads folder.
#
# Public functions (other features may call them):
#   Get-VxDoctorSummary        read-only and fast (no probe ever runs; the last result from memory or
#                              <data root>\doctor-last[-sim].json): $null before the first scan, else
#                              { scanned, ageHours, simulated, grades:{ <area>: good|warn|bad|unknown|na },
#                                summaries:{ <area>: "German line" }, top:[ { area, severity, title, detail } ],
#                                counts:{ bad, warn, good, unknown, na } }  - for "Frag VELOX" and the dashboard.
#   Get-VxDoctorLast           the full last report (same object the doctor-scan job returned) or $null.
#   Invoke-VxDoctorScanJob     job 'doctor-scan'   { }               -> doctorReport (core/DoctorReport.ps1)
#   Invoke-VxDoctorSpaceJob    job 'doctor-space'  { budgetSec? }    -> space result (Speicher-Analyse)
#   Invoke-VxDoctorExportJob   job 'doctor-export' { }               -> { ok, path, fileName, folder, bytes, asUser }
#   Invoke-VxDoctorApi         routes GET /api/doctor/last, GET /api/doctor/summary, GET /api/doctor/fixplan, POST /api/doctor/open
#   Get-VxDoctorFixPlan        VELOX 4.2: the repairs of the last report as ONE Plan-Motor plan (source 'doctor'); Compare-VxDoctorReports = before / after
#                              (job doctor-scan { verify: { fixIds } } adds report.verify); Invoke-VxDoctorAutoFix = the scheduled "Doktor behebt Sicheres"
#
# Pipeline (like the BIOS-Optimierer): Get-VxDoctorRaw (real probes, or a fixture PC in
# tests/fixtures/doctor) -> ConvertTo-VxDoctorReport (pure, core/DoctorReport.ps1). Every real probe
# runs in its own runspace of a small pool with a hard timeout (Start-/Wait-VxProbeSet), so one slow
# WMI class or event log can never hang the job; a probe that needs admin rights says so.
# Only function definitions.

# ------------------------------------------------------------------ data + fixtures

function Get-VxDoctorDataFile([string]$Name) {
    $f = [IO.Path]::Combine([IO.Path]::Combine([string]$global:VxCtx.DataDir, 'doctor'), $Name)
    if (-not [IO.File]::Exists($f)) {
        # tests run on the fixture catalog: the doctor texts always come from the app's own data folder
        $f = [IO.Path]::Combine([IO.Path]::Combine([IO.Path]::Combine([string]$global:VxCtx.AppRoot, 'data'), 'doctor'), $Name)
    }
    if (-not [IO.File]::Exists($f)) { throw ('Die Daten des PC-Doktors fehlen (data\doctor\' + $Name + ').') }
    return $f
}

function Import-VxDoctorData {
    return @{
        stopcodes = (Read-VxJsonFile (Get-VxDoctorDataFile 'stopcodes.json'))
        drivers = (Read-VxJsonFile (Get-VxDoctorDataFile 'drivers.json'))
        windows = (Read-VxJsonFile (Get-VxDoctorDataFile 'windows.json'))
        fixes = (Get-VxDoctorFixDefs)
    }
}

# Fixture PC: $VxCtx.DoctorFixture (tests), $env:VELOX_DOCTOR_FIXTURE (Testmodus / off Windows only),
# off Windows the one matching -SimProfile (desktop -> sick, laptop -> laptop). $null = this PC.
function Get-VxDoctorFixtureFile {
    $ctx = $global:VxCtx
    $name = ''
    if ($ctx.ContainsKey('DoctorFixture') -and $ctx.DoctorFixture) { $name = [string]$ctx.DoctorFixture }
    elseif ($ctx.Simulate -and $env:VELOX_DOCTOR_FIXTURE) { $name = [string]$env:VELOX_DOCTOR_FIXTURE }
    if (-not $name) {
        if ($ctx.Windows) { return $null }
        $name = 'sick'
        if ([string]$ctx.SimProfile -eq 'laptop') { $name = 'laptop' }
    }
    if ($name -match '[\\/]' -or $name.EndsWith('.json')) { return $name }
    return ([IO.Path]::Combine([IO.Path]::Combine([IO.Path]::Combine([string]$ctx.AppRoot, 'tests'), 'fixtures'), 'doctor') + [IO.Path]::DirectorySeparatorChar + $name + '.json')
}

function Get-VxDoctorFixture {
    $file = Get-VxDoctorFixtureFile
    if (-not $file) { return $null }
    if (-not [IO.File]::Exists($file)) { throw ('Testdaten des PC-Doktors nicht gefunden: ' + $file) }
    $raw = ConvertTo-VxHashtable (Read-VxJsonFile $file)
    $raw['fixture'] = [IO.Path]::GetFileNameWithoutExtension($file)
    $bat = $raw['battery']
    if ($bat -is [hashtable] -and $bat.ContainsKey('xmlFile') -and $bat.xmlFile) {
        $x = [IO.Path]::Combine([IO.Path]::GetDirectoryName($file), [string]$bat.xmlFile)
        if ([IO.File]::Exists($x)) { $bat['xml'] = [IO.File]::ReadAllText($x, [Text.Encoding]::UTF8) }
    }
    return $raw
}

# BIOS facts (Secure Boot, TPM, BitLocker, CPU/GPU names) from the BIOS-Optimierer: the fixture
# names its BIOS fixture PC; on a real PC Get-VxBiosFacts reads it (read-only).
function Get-VxDoctorBiosFacts($Raw) {
    $data = Import-VxBiosData
    $bf = [string](Get-VxProp $Raw 'bios' '')
    if ($bf) {
        $file = $bf
        if (-not ($bf -match '[\\/]' -or $bf.EndsWith('.json'))) { $file = [IO.Path]::Combine([IO.Path]::Combine([IO.Path]::Combine([IO.Path]::Combine([string]$global:VxCtx.AppRoot, 'tests'), 'fixtures'), 'bios'), $bf + '.json') }
        return (ConvertTo-VxBiosFacts (Read-VxJsonFile $file) @() $data)
    }
    # Get-VxBiosFacts reports its own progress steps: keep the doctor's progress bar steady meanwhile
    $job = $global:VxJob
    $global:VxJob = $null
    try { return (Get-VxBiosFacts -NoGames) }
    catch { Write-VxFileLog 'warn' ('PC-Doktor: BIOS-Daten nicht lesbar: ' + $_.Exception.Message); return $null }
    finally { $global:VxJob = $job }
}

# ------------------------------------------------------------------ probe runner (hard timeouts)

# Starts every probe in a small runspace pool. A probe = @{ id; script; timeoutSec; args }; the script
# gets $A (args) and returns ONE hashtable of plain values. The first thing it does is note its own
# start, so a queued probe's timeout only counts from when it really runs.
function Start-VxProbeSet($Probes, [int]$MaxParallel = 5) {
    $iss = [System.Management.Automation.Runspaces.InitialSessionState]::CreateDefault()
    if (Test-VxWindows) { try { $iss.ExecutionPolicy = [Microsoft.PowerShell.ExecutionPolicy]::Bypass } catch { $null = $_ } }
    $pool = [runspacefactory]::CreateRunspacePool(1, [math]::Max(1, $MaxParallel), $iss, $Host)
    $pool.Open()
    $started = [hashtable]::Synchronized(@{})
    $items = New-Object System.Collections.ArrayList
    foreach ($p in @($Probes)) {
        $ps = [PowerShell]::Create()
        $ps.RunspacePool = $pool
        $src = "param(`$__s, `$__id, `$A)`r`n`$__s[`$__id] = [DateTime]::UtcNow`r`n`$ProgressPreference = 'SilentlyContinue'`r`n" + [string]$p.script
        $null = $ps.AddScript($src).AddArgument($started).AddArgument([string]$p.id).AddArgument($p.args)
        $h = $ps.BeginInvoke()
        [void]$items.Add(@{ id = [string]$p.id; label = [string]$p.label; ps = $ps; handle = $h; timeoutSec = [int]$p.timeoutSec; submitted = [DateTime]::UtcNow; done = $false; result = $null })
    }
    return @{ pool = $pool; items = $items; started = $started; sw = [Diagnostics.Stopwatch]::StartNew() }
}

# Waits for the probes. Returns id -> @{ status = ok|timeout|error|admin; ms; data; message; timeoutSec }.
# A probe over its time is stopped and reported as 'timeout'; the pool of a stopped probe is closed
# in the background (a stuck WMI call must not block the job). "Abbrechen" stops everything.
function Wait-VxProbeSet($Set, [int]$TotalSec = 120, [double]$ProgFrom = -1, [double]$ProgTo = -1, [scriptblock]$OnDone = $null) {
    $out = @{}
    $stuck = $false
    $total = @($Set.items).Count
    $job = $global:VxJob
    try {
        while ($true) {
            $open = 0
            foreach ($it in @($Set.items)) {
                if ($it.done) { continue }
                $st = $Set.started[$it.id]
                if ($it.handle.IsCompleted) {
                    $it.done = $true
                    $ms = [int]$Set.sw.ElapsedMilliseconds
                    if ($null -ne $st) { $ms = [int]([DateTime]::UtcNow - [DateTime]$st).TotalMilliseconds }
                    $r = @{ status = 'ok'; ms = $ms; data = $null; message = ''; timeoutSec = $it.timeoutSec }
                    try {
                        $res = $it.ps.EndInvoke($it.handle)
                        $last = $null
                        foreach ($o in @($res)) { if ($null -ne $o) { $last = $o } }
                        if ($null -ne $last) { $last = $last.psobject.BaseObject }
                        $r.data = $last
                        if ($null -eq $last) {
                            $r.status = 'error'
                            $errs = @($it.ps.Streams.Error)
                            if ($errs.Count -gt 0) { $r.message = [string]$errs[0].Exception.Message }
                        } elseif ($last -is [hashtable] -and $last.ContainsKey('__denied') -and [bool]$last.__denied -and -not [bool]$global:VxCtx.Admin) { $r.status = 'admin' }
                    } catch {
                        $r.status = 'error'
                        $r.message = [string]$_.Exception.Message
                        if (Test-VxAccessDenied $_) { $r.status = 'admin' }
                    }
                    try { $it.ps.Dispose() } catch { $null = $_ }
                    $out[$it.id] = $r
                    if ($null -ne $OnDone) { try { & $OnDone $it.id $r } catch { Write-VxFileLog 'warn' ('PC-Doktor: Zwischenstand nicht gebildet: ' + $_.Exception.Message) } }
                    continue
                }
                $runSec = 0
                if ($null -ne $st) { $runSec = ([DateTime]::UtcNow - [DateTime]$st).TotalSeconds }
                if (($null -ne $st -and $runSec -gt $it.timeoutSec) -or $Set.sw.Elapsed.TotalSeconds -gt $TotalSec) {
                    $it.done = $true
                    $stuck = $true
                    try { $null = $it.ps.BeginStop($null, $null) } catch { $null = $_ }
                    $out[$it.id] = @{ status = 'timeout'; ms = [int]($runSec * 1000); data = $null; message = ''; timeoutSec = $it.timeoutSec }
                    Write-VxLog 'warn' ('PC-Doktor: „{0}“ hat länger als {1} s gebraucht und wurde abgebrochen.' -f $it.label, $it.timeoutSec)
                    if ($null -ne $OnDone) { try { & $OnDone $it.id $out[$it.id] } catch { $null = $_ } }
                    continue
                }
                $open++
            }
            if ($ProgFrom -ge 0 -and $total -gt 0) {
                $doneN = $total - $open
                $runningLabels = @($Set.items | Where-Object { -not $_.done -and $null -ne $Set.started[$_.id] } | ForEach-Object { $_.label })
                $step = 'Untersuche deinen PC ...'
                if ($runningLabels.Count -gt 0) { $step = ('Prüfe {0} ...' -f ($runningLabels -join ', ')) }
                Set-VxProgress ($ProgFrom + ($ProgTo - $ProgFrom) * ($doneN / $total)) $step
            }
            if ($open -eq 0) { break }
            if ($null -ne $job -and $job.cancel) { throw 'VX_CANCELLED' }
            Start-Sleep -Milliseconds 60
        }
    } catch {
        foreach ($it in @($Set.items)) { if (-not $it.done) { try { $null = $it.ps.BeginStop($null, $null) } catch { $null = $_ } } }
        $stuck = $true
        throw
    } finally {
        if ($stuck) { try { $null = $Set.pool.BeginClose($null, $null) } catch { $null = $_ } }
        else { try { $Set.pool.Close(); $Set.pool.Dispose() } catch { $null = $_ } }
    }
    return $out
}

# ------------------------------------------------------------------ the real probes (read-only)

# Helpers every probe script starts with: ISO dates, event data by name, event queries that treat
# "no events" as empty and note "access denied".
function Get-VxProbePrelude {
    return @'
$__denied = $false
function D($v) { if ($null -eq $v) { return $null }; try { return ([datetime]$v).ToString('yyyy-MM-ddTHH:mm:ss', [Globalization.CultureInfo]::InvariantCulture) } catch { return $null } }
function N($v) { if ($null -eq $v -or [string]$v -eq '') { return $null }; try { return [long]$v } catch { return $null } }
function ED($e) { $h = @{}; try { $x = [xml]$e.ToXml(); foreach ($n in @($x.Event.EventData.Data)) { if ($n -is [System.Xml.XmlElement] -and $n.GetAttribute('Name')) { $h[$n.GetAttribute('Name')] = [string]$n.InnerText } } } catch { $null = $_ }; return $h }
function Q($f, [int]$max) {
    try { return @(Get-WinEvent -FilterHashtable $f -MaxEvents $max -ErrorAction Stop) }
    catch {
        $m = [string]$_.FullyQualifiedErrorId + ' ' + [string]$_.Exception.Message
        if ($m -match 'NoMatchingEventsFound|No events were found|keine Ereignisse') { return @() }
        if ($m -match '(?i)unauthori|denied|verweigert') { $script:__denied = $true }
        return @()
    }
}
function Denied($err) { $m = [string]$err.Exception.Message; return ($err.Exception -is [UnauthorizedAccessException] -or $m -match '(?i)denied|verweigert|unauthori|0x80041003') }
'@
}

function Get-VxDoctorProbes([int]$Days = 30) {
    $pre = Get-VxProbePrelude
    $tmp = Get-VxIsolatedDir
    $list = New-Object System.Collections.ArrayList
    $add = { param($id, $label, $timeout, $body) [void]$list.Add(@{ id = $id; label = $label; timeoutSec = $timeout; script = ($pre + "`r`n" + $body); args = @{ days = $Days; tmp = $tmp } }) }
    & $add 'os' 'Windows-Version' 15 @'
$o = @(Get-CimInstance -ClassName Win32_OperatingSystem -OperationTimeoutSec 10 -ErrorAction Stop)[0]
$cv = Get-ItemProperty -LiteralPath 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion' -ErrorAction SilentlyContinue
$dv = [string]$cv.DisplayVersion
if (-not $dv) { $dv = [string]$cv.ReleaseId }
return @{ caption = [string]$o.Caption; build = [int]$o.BuildNumber; ubr = [int]$cv.UBR; displayVersion = $dv; edition = [string]$cv.EditionID; lastBoot = (D $o.LastBootUpTime); installDate = (D $o.InstallDate) }
'@
    & $add 'disks' 'Datenträger' 30 @'
$ns = 'root/Microsoft/Windows/Storage'
$out = @{ disks = @(); volumes = @(); __denied = $false }
$sysNum = ''
try {
    $sd = ([string]$env:SystemDrive).TrimEnd(':')
    $pt = @(Get-CimInstance -Namespace $ns -ClassName MSFT_Partition -OperationTimeoutSec 10 -ErrorAction Stop | Where-Object { [string]$_.DriveLetter -eq $sd })
    if ($pt.Count -gt 0) { $sysNum = [string]$pt[0].DiskNumber }
} catch { $null = $_ }
foreach ($d in @(Get-CimInstance -Namespace $ns -ClassName MSFT_PhysicalDisk -OperationTimeoutSec 15 -ErrorAction Stop)) {
    $media = 'unknown'
    switch ([int]$d.MediaType) { 3 { $media = 'hdd' } 4 { $media = 'ssd' } 5 { $media = 'ssd' } }
    $bus = 'other'
    switch ([int]$d.BusType) { 17 { $bus = 'nvme' } 11 { $bus = 'sata' } 7 { $bus = 'usb' } 8 { $bus = 'raid' } 10 { $bus = 'sas' } 3 { $bus = 'ata' } 12 { $bus = 'sd' } 15 { $bus = 'virtual' } }
    if ($bus -eq 'nvme' -and $media -eq 'unknown') { $media = 'ssd' }
    $health = 'Unknown'
    switch ([int]$d.HealthStatus) { 0 { $health = 'Healthy' } 1 { $health = 'Warning' } 2 { $health = 'Unhealthy' } }
    $rel = $null
    $rc = $null
    try { $rc = @(Get-StorageReliabilityCounter -PhysicalDisk $d -ErrorAction Stop)[0] } catch {
        if (Denied $_) { $out.__denied = $true }
        try { $rc = @(Get-CimAssociatedInstance -InputObject $d -ResultClassName MSFT_StorageReliabilityCounter -OperationTimeoutSec 10 -ErrorAction Stop)[0] } catch { if (Denied $_) { $out.__denied = $true } }
    }
    if ($null -ne $rc) {
        $rel = @{ wear = (N $rc.Wear); temperature = (N $rc.Temperature); temperatureMax = (N $rc.TemperatureMax); readErrorsTotal = (N $rc.ReadErrorsTotal); readErrorsUncorrected = (N $rc.ReadErrorsUncorrected)
            writeErrorsTotal = (N $rc.WriteErrorsTotal); writeErrorsUncorrected = (N $rc.WriteErrorsUncorrected); powerOnHours = (N $rc.PowerOnHours); startStopCycles = (N $rc.StartStopCycleCount) }
    }
    $out.disks += @{ number = [int]$d.DeviceId; model = ([string]$d.FriendlyName).Trim(); bus = $bus; media = $media; sizeGB = [math]::Round([double]$d.Size / 1e9); health = $health
        opStatus = @(@($d.OperationalStatus) | ForEach-Object { [int]$_ }); system = ([string]$d.DeviceId -eq $sysNum); rel = $rel }
}
$sysLetter = ([string]$env:SystemDrive).TrimEnd(':').ToUpperInvariant()
foreach ($v in @([IO.DriveInfo]::GetDrives())) {
    try {
        if ($v.DriveType -ne [IO.DriveType]::Fixed -or -not $v.IsReady) { continue }
        $l = $v.Name.Substring(0, 1).ToUpperInvariant()
        $out.volumes += @{ letter = $l; sizeGB = [math]::Round($v.TotalSize / 1GB, 1); freeGB = [math]::Round($v.AvailableFreeSpace / 1GB, 1); fs = [string]$v.DriveFormat; system = ($l -eq $sysLetter) }
    } catch { $null = $_ }
}
return $out
'@
    & $add 'trim' 'TRIM' 15 @'
$out = @{ ntfs = $null; refs = $null; source = '' }
try {
    $psi = New-Object System.Diagnostics.ProcessStartInfo
    $psi.FileName = [IO.Path]::Combine([IO.Path]::Combine([string]$env:SystemRoot, 'System32'), 'fsutil.exe')
    $psi.Arguments = 'behavior query DisableDeleteNotify'
    $psi.UseShellExecute = $false; $psi.CreateNoWindow = $true; $psi.RedirectStandardOutput = $true; $psi.RedirectStandardError = $true
    $p = [System.Diagnostics.Process]::Start($psi)
    $t = $p.StandardOutput.ReadToEndAsync()
    if ($p.WaitForExit(10000) -and $t.Wait(3000)) {
        foreach ($m in [regex]::Matches([string]$t.Result, '(?im)^\s*(NTFS|ReFS)?\s*DisableDeleteNotify\s*=\s*(\d)')) {
            if ($m.Groups[1].Value -eq 'ReFS') { $out.refs = [int]$m.Groups[2].Value } else { $out.ntfs = [int]$m.Groups[2].Value }
        }
        $out.source = 'fsutil'
    } else { try { $p.Kill() } catch { $null = $_ } }
} catch { $null = $_ }
if ($null -eq $out.ntfs) {
    $r = Get-ItemProperty -LiteralPath 'HKLM:\SYSTEM\CurrentControlSet\Control\FileSystem' -Name 'DisableDeleteNotification' -ErrorAction SilentlyContinue
    if ($null -ne $r) { $out.ntfs = [int]$r.DisableDeleteNotification; $out.source = 'registry' }
}
return $out
'@
    & $add 'events' 'Bluescreens und WHEA' 40 @'
$since = (Get-Date).AddDays(-[int]$A.days)
$out = @{ days = [int]$A.days; bugchecks = @(); kernelPower = @(); unexpected = @(); whea = @(); minidumps = $null; memoryDump = @{ exists = $false; sizeMB = 0 }; __denied = $false }
foreach ($e in (Q @{ LogName = 'System'; ProviderName = 'Microsoft-Windows-WER-SystemErrorReporting'; Id = 1001; StartTime = $since } 60)) {
    $d = ED $e
    $p1 = [string]$d['param1']
    if (-not $p1) { try { $p1 = [string]$e.Properties[0].Value } catch { $null = $_ } }
    if (-not $p1) { $p1 = [string]$e.Message }
    $m = [regex]::Match($p1, '0x[0-9a-fA-F]{8}')
    if ($m.Success) { $out.bugchecks += @{ time = (D $e.TimeCreated); code = $m.Value.ToLowerInvariant(); params = ([regex]::Match($p1, '\(([^)]*)\)').Groups[1].Value) } }
}
foreach ($e in (Q @{ LogName = 'System'; ProviderName = 'Microsoft-Windows-Kernel-Power'; Id = 41; StartTime = $since } 60)) {
    $d = ED $e
    $c = 0L
    [void][long]::TryParse([string]$d['BugcheckCode'], [ref]$c)
    $out.kernelPower += @{ time = (D $e.TimeCreated); code = ('0x{0:x8}' -f $c) }
}
foreach ($e in (Q @{ LogName = 'System'; ProviderName = 'EventLog'; Id = 6008; StartTime = $since } 60)) { $out.unexpected += (D $e.TimeCreated) }
foreach ($e in (Q @{ LogName = 'System'; ProviderName = 'Microsoft-Windows-WHEA-Logger'; Id = @(17, 18, 19, 47); StartTime = $since } 200)) {
    $line = ''
    try { $line = (([string]$e.Message) -split "`r?`n" | Where-Object { $_.Trim() } | Select-Object -First 1) } catch { $null = $_ }
    if ($line.Length -gt 160) { $line = $line.Substring(0, 160) }
    $out.whea += @{ time = (D $e.TimeCreated); id = [int]$e.Id; detail = $line }
}
$dir = [IO.Path]::Combine([string]$env:SystemRoot, 'Minidump')
if ([IO.Directory]::Exists($dir)) {
    try {
        $files = @(Get-ChildItem -LiteralPath $dir -Filter '*.dmp' -File -ErrorAction Stop | Sort-Object LastWriteTime -Descending | Select-Object -First 30)
        $out.minidumps = @{ readable = $true; files = @($files | ForEach-Object { @{ time = (D $_.LastWriteTime); sizeKB = [int]($_.Length / 1KB) } }) }
    } catch { $out.minidumps = @{ readable = $false; files = @() }; if (Denied $_) { $out.__denied = $true } }
} else { $out.minidumps = @{ readable = $true; files = @() } }
try { $md = Get-Item -LiteralPath ([IO.Path]::Combine([string]$env:SystemRoot, 'MEMORY.DMP')) -ErrorAction Stop; $out.memoryDump = @{ exists = $true; sizeMB = [int]($md.Length / 1MB) } } catch { $null = $_ }
if ($__denied) { $out.__denied = $true }
return $out
'@
    & $add 'apps' 'App-Abstürze' 40 @'
$since = (Get-Date).AddDays(-[int]$A.days)
$out = @{ source = ''; crashes = @() }
$modRx = '(?i)(Faulting module name|Name des fehlerhaften Moduls):\s*([^,\r\n]+)'
try {
    $dmtf = [Management.ManagementDateTimeConverter]::ToDmtfDateTime($since)
    $rows = @(Get-CimInstance -ClassName Win32_ReliabilityRecords -Filter ("(SourceName='Application Error' OR SourceName='Application Hang') AND TimeGenerated >= '" + $dmtf + "'") -OperationTimeoutSec 30 -ErrorAction Stop | Select-Object -First 300)
    foreach ($r in $rows) {
        $mm = [regex]::Match([string]$r.Message, $modRx)
        $kind = 'crash'
        if ([int]$r.EventIdentifier -eq 1002 -or [string]$r.SourceName -eq 'Application Hang') { $kind = 'hang' }
        $app = [string]$r.ProductName
        if (-not $app) { continue }
        $out.crashes += @{ time = (D $r.TimeGenerated); app = $app; module = $(if ($mm.Success) { $mm.Groups[2].Value.Trim() } else { '' }); kind = $kind }
    }
    $out.source = 'reliability'
} catch {
    foreach ($e in (Q @{ LogName = 'Application'; Id = @(1000, 1002); StartTime = $since } 300)) {
        $app = ''; $mod = ''
        try { $app = [string]$e.Properties[0].Value } catch { $null = $_ }
        try { if ($e.Id -eq 1000) { $mod = [string]$e.Properties[3].Value } } catch { $null = $_ }
        if (-not $app) { continue }
        $kind = 'crash'
        if ($e.Id -eq 1002) { $kind = 'hang' }
        $out.crashes += @{ time = (D $e.TimeCreated); app = $app; module = $mod; kind = $kind }
    }
    $out.source = 'eventlog'
}
return $out
'@
    & $add 'devices' 'Geräte' 25 @'
$out = @{ devices = @() }
foreach ($d in @(Get-CimInstance -ClassName Win32_PnPEntity -Filter 'ConfigManagerErrorCode <> 0' -OperationTimeoutSec 20 -ErrorAction Stop)) {
    $name = [string]$d.Name
    if (-not $name) { $name = [string]$d.Description }
    $present = $true
    if ($d.PSObject.Properties['Present'] -and $null -ne $d.Present) { $present = [bool]$d.Present }
    $out.devices += @{ name = $name; cls = [string]$d.PNPClass; code = [int]$d.ConfigManagerErrorCode; present = $present }
}
return $out
'@
    & $add 'drivers' 'Treiber' 40 @'
$out = @{ drivers = @() }
foreach ($d in @(Get-CimInstance -ClassName Win32_PnPSignedDriver -Filter "DeviceClass='DISPLAY' OR DeviceClass='NET' OR DeviceClass='SYSTEM' OR DeviceClass='MEDIA'" -OperationTimeoutSec 35 -ErrorAction Stop)) {
    if (-not $d.DeviceName) { continue }
    $out.drivers += @{ name = [string]$d.DeviceName; cls = [string]$d.DeviceClass; provider = [string]$d.DriverProviderName; version = [string]$d.DriverVersion; date = (D $d.DriverDate); manufacturer = [string]$d.Manufacturer }
}
return $out
'@
    & $add 'boot' 'Startzeiten' 30 @'
$log = 'Microsoft-Windows-Diagnostics-Performance/Operational'
$out = @{ boots = @(); slow = @(); __denied = $false }
foreach ($e in (Q @{ LogName = $log; Id = 100 } 15)) {
    $d = ED $e
    $out.boots += @{ time = (D $e.TimeCreated); bootMs = (N $d['BootTime']); mainMs = (N $d['MainPathBootTime']); postMs = (N $d['BootPostBootTime']) }
}
foreach ($e in (Q @{ LogName = $log; Id = @(101, 102, 103, 109); StartTime = (Get-Date).AddDays(-90) } 200)) {
    $d = ED $e
    $out.slow += @{ time = (D $e.TimeCreated); id = [int]$e.Id; name = [string]$d['Name']; friendly = [string]$d['FriendlyName']; totalMs = (N $d['TotalTime']); degradationMs = (N $d['DegradationTime']) }
}
if ($__denied) { $out.__denied = $true }
return $out
'@
    & $add 'pending' 'Neustart-Status' 10 @'
$sm = 'HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager'
$pf = (Get-ItemProperty -LiteralPath $sm -Name 'PendingFileRenameOperations' -ErrorAction SilentlyContinue).PendingFileRenameOperations
$hb = (Get-ItemProperty -LiteralPath ($sm + '\Power') -Name 'HiberbootEnabled' -ErrorAction SilentlyContinue)
$he = (Get-ItemProperty -LiteralPath 'HKLM:\SYSTEM\CurrentControlSet\Control\Power' -Name 'HibernateEnabled' -ErrorAction SilentlyContinue)
$fast = $null
if ($null -ne $hb) { $fast = ([int]$hb.HiberbootEnabled -eq 1) }
$hib = $null
if ($null -ne $he) { $hib = ([int]$he.HibernateEnabled -eq 1) }
if ($hib -eq $false -and $fast) { $fast = $false }
return @{
    cbs = (Test-Path -LiteralPath 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Component Based Servicing\RebootPending')
    wu = (Test-Path -LiteralPath 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\WindowsUpdate\Auto Update\RebootRequired')
    fileRename = (@(@($pf) | Where-Object { $_ }).Count -gt 0); fastStartup = $fast; hibernate = $hib
}
'@
    & $add 'power' 'Energieplan' 10 @'
$out = ''
try { $out = (& (Join-Path $env:SystemRoot 'System32\powercfg.exe') /getactivescheme 2>$null | Out-String) } catch { $out = '' }
$g = [regex]::Match($out, '[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}')
$n = [regex]::Match($out, '\(([^)]+)\)')
if (-not $g.Success) { throw 'powercfg lieferte keinen Energieplan.' }
return @{ guid = $g.Value.ToLowerInvariant(); name = $(if ($n.Success) { [string]$n.Groups[1].Value } else { '' }) }
'@
    & $add 'time' 'Uhrzeit-Abgleich' 15 @'
$svc = Get-Service -Name 'W32Time' -ErrorAction SilentlyContinue
$st = ''; $start = ''
if ($null -ne $svc) { $st = [string]$svc.Status; $start = [string]$svc.StartType }
$last = $null
try {
    $txt = (& (Join-Path $env:SystemRoot 'System32\w32tm.exe') /query /status 2>$null | Out-String)
    $m = [regex]::Match($txt, '(\d{1,4}[-./]\d{1,2}[-./]\d{1,4})[ T,]+(\d{1,2}:\d{2}(:\d{2})?( ?[AaPp][Mm])?)')
    if ($m.Success) {
        $dt = [datetime]::MinValue
        if ([datetime]::TryParse($m.Value, [Globalization.CultureInfo]::CurrentCulture, [Globalization.DateTimeStyles]::None, [ref]$dt)) { $last = $dt }
    }
} catch { $last = $null }
return @{ service = $st; startType = $start; lastSync = (D $last) }
'@
    & $add 'security' 'Firewall und UAC' 20 @'
$pol = Get-ItemProperty -LiteralPath 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\System' -ErrorAction SilentlyContinue
$uac = @{ lua = $(if ($null -ne $pol -and $null -ne $pol.EnableLUA) { [int]$pol.EnableLUA } else { 1 }); consentAdmin = $(if ($null -ne $pol -and $null -ne $pol.ConsentPromptBehaviorAdmin) { [int]$pol.ConsentPromptBehaviorAdmin } else { 5 }); secureDesktop = $(if ($null -ne $pol -and $null -ne $pol.PromptOnSecureDesktop) { [int]$pol.PromptOnSecureDesktop } else { 1 }) }
$ex = (Get-ItemProperty -LiteralPath 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Explorer' -Name 'SmartScreenEnabled' -ErrorAction SilentlyContinue)
$sp = (Get-ItemProperty -LiteralPath 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\System' -Name 'EnableSmartScreen' -ErrorAction SilentlyContinue)
$ss = @{ explorer = $(if ($null -ne $ex) { [string]$ex.SmartScreenEnabled } else { $null }); policy = $(if ($null -ne $sp) { [int]$sp.EnableSmartScreen } else { $null }) }
$fw = $null
try {
    $fw = @{ source = 'netsecurity' }
    foreach ($p in @(Get-NetFirewallProfile -ErrorAction Stop)) { $fw[([string]$p.Name).ToLowerInvariant()] = ([string]$p.Enabled -eq 'True' -or [string]$p.Enabled -eq '1') }
} catch {
    $fw = @{ source = 'registry' }
    $base = 'HKLM:\SYSTEM\CurrentControlSet\Services\SharedAccess\Parameters\FirewallPolicy\'
    foreach ($pair in @(@('domain', 'DomainProfile'), @('private', 'StandardProfile'), @('public', 'PublicProfile'))) {
        $v = Get-ItemProperty -LiteralPath ($base + $pair[1]) -Name 'EnableFirewall' -ErrorAction SilentlyContinue
        if ($null -ne $v) { $fw[$pair[0]] = ([int]$v.EnableFirewall -eq 1) }
    }
}
$fwp = @()
try {
    foreach ($a in @(Get-CimInstance -Namespace 'root/SecurityCenter2' -ClassName FirewallProduct -OperationTimeoutSec 10 -ErrorAction Stop)) {
        $hex = '{0:X6}' -f [int]$a.productState
        $fwp += @{ name = [string]$a.displayName; enabled = (@('10', '11') -contains $hex.Substring(2, 2)); defender = ([string]$a.displayName -match '(?i)Windows Defender|Windows Firewall|Microsoft Defender') }
    }
} catch { $null = $_ }
return @{ uac = $uac; smartScreen = $ss; firewall = $fw; firewallProducts = $fwp }
'@
    & $add 'defender' 'Virenschutz' 25 @'
$out = @{ present = $false; antivirusEnabled = $null; realTime = $null; signatureAgeDays = $null; tamper = $null; mode = ''; avProducts = @() }
if (Get-Command -Name 'Get-MpComputerStatus' -ErrorAction SilentlyContinue) {
    try {
        $mp = Get-MpComputerStatus -ErrorAction Stop
        $out.present = $true
        $out.antivirusEnabled = [bool]$mp.AntivirusEnabled
        $out.realTime = [bool]$mp.RealTimeProtectionEnabled
        $out.signatureAgeDays = [int]$mp.AntivirusSignatureAge
        if ($mp.PSObject.Properties['IsTamperProtected']) { $out.tamper = [bool]$mp.IsTamperProtected }
        if ($mp.PSObject.Properties['AMRunningMode']) { $out.mode = [string]$mp.AMRunningMode }
    } catch { $null = $_ }
}
try {
    foreach ($a in @(Get-CimInstance -Namespace 'root/SecurityCenter2' -ClassName AntiVirusProduct -OperationTimeoutSec 10 -ErrorAction Stop)) {
        $hex = '{0:X6}' -f [int]$a.productState
        $out.avProducts += @{ name = [string]$a.displayName; enabled = (@('10', '11') -contains $hex.Substring(2, 2)); upToDate = ($hex.Substring(4, 2) -eq '00'); defender = ([string]$a.displayName -match '(?i)Windows Defender|Microsoft Defender') }
    }
} catch { $null = $_ }
return $out
'@
    & $add 'updates' 'Windows Update' 25 @'
$out = @{ lastInstall = $null; lastSearch = $null; source = '' }
try {
    $au = New-Object -ComObject Microsoft.Update.AutoUpdate
    $r = $au.Results
    $li = $r.LastInstallationSuccessDate; $ls = $r.LastSearchSuccessDate
    if ($li -is [datetime] -and $li.Year -gt 2000) { $out.lastInstall = D ([DateTime]::SpecifyKind($li, [DateTimeKind]::Utc).ToLocalTime()) }
    if ($ls -is [datetime] -and $ls.Year -gt 2000) { $out.lastSearch = D ([DateTime]::SpecifyKind($ls, [DateTimeKind]::Utc).ToLocalTime()) }
    $out.source = 'wua'
} catch { $null = $_ }
if (-not $out.lastInstall) {
    try {
        $hf = @(Get-HotFix -ErrorAction Stop | Where-Object { $_.InstalledOn } | Sort-Object InstalledOn -Descending)
        if ($hf.Count -gt 0) { $out.lastInstall = D $hf[0].InstalledOn; $out.source = 'hotfix' }
    } catch { $null = $_ }
}
return $out
'@
    & $add 'battery' 'Akku' 45 @'
$b = @(Get-CimInstance -ClassName Win32_Battery -OperationTimeoutSec 10 -ErrorAction SilentlyContinue)
if ($b.Count -eq 0) { return @{ present = $false } }
$file = [IO.Path]::Combine([string]$A.tmp, ('battery-' + [guid]::NewGuid().ToString('N').Substring(0, 10) + '.xml'))
try {
    $psi = New-Object System.Diagnostics.ProcessStartInfo
    $psi.FileName = [IO.Path]::Combine([IO.Path]::Combine([string]$env:SystemRoot, 'System32'), 'powercfg.exe')
    $psi.Arguments = '/batteryreport /xml /output "' + $file + '"'
    $psi.UseShellExecute = $false; $psi.CreateNoWindow = $true; $psi.RedirectStandardOutput = $true; $psi.RedirectStandardError = $true
    $p = [System.Diagnostics.Process]::Start($psi)
    $null = $p.StandardOutput.ReadToEndAsync(); $null = $p.StandardError.ReadToEndAsync()
    if (-not $p.WaitForExit(35000)) { try { $p.Kill() } catch { $null = $_ }; return @{ present = $true; xml = '' } }
    if (-not [IO.File]::Exists($file)) { return @{ present = $true; xml = '' } }
    return @{ present = $true; xml = [IO.File]::ReadAllText($file) }
} finally { try { if ([IO.File]::Exists($file)) { [IO.File]::Delete($file) } } catch { $null = $_ } }
'@
    # VELOX 4 Tempo: expected cost in seconds (slowest first = shortest scan) and how long a result may be reused (minutes, 0 = never)
    $meta = Get-VxDoctorProbeMeta
    foreach ($p in $list) { $m = $meta[[string]$p.id]; if ($null -ne $m) { $p.cost = [int]$m[0]; $p.ttlMin = [int]$m[1] } else { $p.cost = 5; $p.ttlMin = 0 } }
    return $list.ToArray()
}

# id -> @( cost seconds, cache minutes ). A restart always ends the cache (Get-VxDoctorBootKey); a "full" scan ignores it.
function Get-VxDoctorProbeMeta {
    return @{
        battery = @(20, 360); events = @(15, 10); apps = @(15, 10); drivers = @(15, 180); disks = @(10, 60); updates = @(8, 60)
        boot = @(8, 1440); devices = @(6, 180); defender = @(6, 30); security = @(5, 30); trim = @(3, 720); os = @(2, 720); pending = @(1, 0); power = @(1, 0); time = @(2, 60)
    }
}

# probe id -> the report areas it feeds (for the partial results: an area is "pending" until all of them are in)
function Get-VxDoctorAreaProbes {
    return [ordered]@{ disks = @('disks', 'trim'); crashes = @('events', 'apps'); drivers = @('devices', 'drivers'); startup = @('boot', 'pending', 'power'); security = @('security', 'defender', 'updates', 'os', 'time'); battery = @('battery') }
}

# ------------------------------------------------------------------ cached slow facts + streamed partial results (VELOX 4 Tempo)

# Marker of this boot: everything cached before a restart is dropped. '' = unknown (then nothing is reused).
function Get-VxDoctorBootKey {
    $ctx = $global:VxCtx
    if (-not $ctx.Windows -or $ctx.Simulate) { return '' }
    try { return [string](Get-VxBiosBootTimeIso) } catch { return '' }
}

# doctor-probes[-sim].json: { version; boot; entries: { id: { at; data } } }
function Read-VxDoctorProbeCache {
    $c = Read-VxDoctorCache 'probes'
    if ($null -eq $c -or [int](Get-VxProp $c 'version' 0) -ne 1) { return @{ version = 1; boot = ''; entries = @{} } }
    if (-not $c.ContainsKey('entries') -or $null -eq $c['entries']) { $c['entries'] = @{} }
    return $c
}

# Which probes run, which are answered from the cache. Pure (the caller reads/writes the file).
# $Mode 'full' = everything runs. 'quick' = a probe with a result younger than its ttl, from this same boot, is reused.
# -> @{ run = probes (slowest first); cached = id -> @{ data; ageMin }; stale = id -> @{ data; ageMin } (older than ttl, only for the budget fallback) }
function Select-VxDoctorProbes($Probes, $Cache, [string]$BootKey, [string]$Mode, [datetime]$Now) {
    $run = New-Object System.Collections.ArrayList
    $cached = @{}
    $stale = @{}
    $sameBoot = ($BootKey -and [string](Get-VxProp $Cache 'boot' '') -eq $BootKey)
    foreach ($p in @($Probes)) {
        $id = [string]$p.id
        $e = $null
        if ($sameBoot -and $Cache.entries.ContainsKey($id)) { $e = $Cache.entries[$id] }
        $age = $null
        if ($null -ne $e) {
            $at = ConvertTo-VxDrDate ([string](Get-VxProp $e 'at' ''))
            if ($null -ne $at) { $age = [int][math]::Max(0, ($Now - $at).TotalMinutes) }
        }
        $ttl = [int](Get-VxProp $p 'ttlMin' 0)
        if ($Mode -eq 'quick' -and $null -ne $age -and $ttl -gt 0 -and $age -le $ttl) { $cached[$id] = @{ data = $e.data; ageMin = $age }; continue }
        if ($null -ne $age -and $ttl -gt 0) { $stale[$id] = @{ data = $e.data; ageMin = $age } }
        [void]$run.Add($p)
    }
    $sorted = @($run.ToArray() | Sort-Object -Property @{ Expression = { -[int](Get-VxProp $_ 'cost' 5) } })
    return @{ run = $sorted; cached = $cached; stale = $stale }
}

function Save-VxDoctorProbeCache($Cache, [string]$BootKey, $Fresh, [datetime]$Now) {
    if (-not $BootKey) { return }
    $c = $Cache
    if ([string](Get-VxProp $c 'boot' '') -ne $BootKey) { $c = @{ version = 1; boot = $BootKey; entries = @{} } }
    foreach ($id in @($Fresh.Keys)) { $c.entries[[string]$id] = @{ at = $Now.ToString('yyyy-MM-ddTHH:mm:ss'); data = $Fresh[$id] } }
    $c['boot'] = $BootKey
    Save-VxDoctorCache 'probes' $c
}

# A value that is slow to produce and rarely changes (BIOS facts, update check): from the probe cache in mode 'quick' while it is
# younger than $TtlMin and from the same boot, else $Produce runs and the result is stored.
function Get-VxDoctorCachedValue([string]$Key, [string]$BootKey, [int]$TtlMin, [string]$Mode, [scriptblock]$Produce) {
    $now = Get-Date
    if ($BootKey) {
        $c = Read-VxDoctorProbeCache
        if ($Mode -eq 'quick' -and [string](Get-VxProp $c 'boot' '') -eq $BootKey -and $c.entries.ContainsKey($Key)) {
            $at = ConvertTo-VxDrDate ([string](Get-VxProp $c.entries[$Key] 'at' ''))
            if ($null -ne $at -and ($now - $at).TotalMinutes -le $TtlMin) { return (ConvertTo-VxHashtable $c.entries[$Key].data) }
        }
    }
    $v = & $Produce
    if ($BootKey -and $null -ne $v) { Save-VxDoctorProbeCache (Read-VxDoctorProbeCache) $BootKey @{ $Key = $v } (Get-Date) }
    return $v
}

# The partial result for the UI while the scan runs: which areas are already graded. $Raw: what is in so far.
# -> @{ kind; seq; done; total; running[]; areas = [ { id; title; grade; summary; pending } ]; top[]; elapsedMs }
function New-VxDoctorPartial($Raw, $Data, $DoneIds, $Total, $Running, [int]$Seq, [int]$ElapsedMs) {
    $ctx = $global:VxCtx
    $rep = $null
    try { $rep = ConvertTo-VxDoctorReport $Raw $Data (Get-VxProp $Raw 'biosFacts') (Get-VxProp $Raw 'update') (Get-VxDoctorLastSpace) } catch { return $null }
    $map = Get-VxDoctorAreaProbes
    $areas = @()
    foreach ($a in @($rep.areas)) {
        $pend = $false
        $need = $map[[string]$a.id]
        if ($null -ne $need) { foreach ($n in @($need)) { if (@($DoneIds) -notcontains [string]$n) { $pend = $true } } }
        if ([string]$a.id -eq 'velox' -and $null -eq (Get-VxProp $Raw 'update')) { $pend = $true }
        $areas += [ordered]@{ id = [string]$a.id; title = [string]$a.title; grade = $(if ($pend) { 'pending' } else { [string]$a.grade }); summary = $(if ($pend) { '' } else { [string]$a.summary }) }
    }
    $top = @()
    foreach ($t in @($rep.top)) {
        $need = $map[[string]$t.area]
        $ok = $true
        if ($null -ne $need) { foreach ($n in @($need)) { if (@($DoneIds) -notcontains [string]$n) { $ok = $false } } }
        if ($ok) { $top += [ordered]@{ area = [string]$t.area; severity = [string]$t.severity; title = [string]$t.title; detail = [string]$t.detail } }
    }
    return [ordered]@{ kind = 'doctor'; seq = $Seq; done = @($DoneIds).Count; total = [int]$Total; running = @($Running); areas = $areas; top = $top; elapsedMs = $ElapsedMs }
}

# Runs the probes: cache first (mode quick), the rest in the pool, slowest first, with a hard overall budget; every finished
# probe is put into $Raw and - at most every 0.7 s - a partial report goes to job.partial. After the budget a probe that was
# cached earlier (older than its ttl, same boot) is shown with its old data instead of "timeout" (quick mode only).
# -> id -> @{ status; ms; message; timeoutSec; cached; stale; ageMin; data }
function Invoke-VxDoctorProbeRun($Probes, $Raw, $Data, [string]$Mode, [int]$BudgetSec, [int]$MaxParallel, [string]$BootKey, [scriptblock]$Meanwhile = $null) {
    $now = Get-Date
    $cache = Read-VxDoctorProbeCache
    $sel = Select-VxDoctorProbes $Probes $cache $BootKey $Mode $now
    $results = @{}
    $done = New-Object System.Collections.ArrayList
    $labels = @{}
    foreach ($p in @($Probes)) { $labels[[string]$p.id] = [string]$p.label }
    $total = @($Probes).Count
    $sw = [Diagnostics.Stopwatch]::StartNew()
    $state = @{ seq = 0; last = -1000 }
    $emit = {
        param([bool]$Force)
        if (-not $Force -and ($sw.ElapsedMilliseconds - $state.last) -lt 700) { return }
        $state.last = $sw.ElapsedMilliseconds
        $job = $global:VxJob
        if ($null -eq $job) { return }
        $running = @($Probes | Where-Object { $done -notcontains [string]$_.id } | ForEach-Object { [string]$_.label })
        $state.seq++
        $pt = New-VxDoctorPartial $Raw $Data @($done.ToArray()) $total $running $state.seq ([int]$sw.ElapsedMilliseconds)
        if ($null -ne $pt) { $job['partial'] = $pt }
    }
    foreach ($id in @($sel.cached.Keys)) {
        $c = $sel.cached[$id]
        $results[$id] = @{ status = 'ok'; ms = 0; message = ''; timeoutSec = 0; cached = $true; stale = $false; ageMin = [int]$c.ageMin; data = (ConvertTo-VxHashtable $c.data) }
        $Raw[$id] = $results[$id].data
        [void]$done.Add($id)
    }
    if ($sel.cached.Count -gt 0) { & $emit $true }
    $fresh = @{}
    if (@($sel.run).Count -gt 0) {
        $set = Start-VxProbeSet @($sel.run) $MaxParallel
        $onDone = {
            param($id, $r)
            if ($null -ne $r.data) { $Raw[[string]$id] = $r.data }
            [void]$done.Add([string]$id)
            & $emit $false
        }
        # the work of the job runspace itself (BIOS facts, update check ...) overlaps with the pool
        if ($null -ne $Meanwhile) { try { & $Meanwhile } catch { $null = $_ } }
        $res = $null
        $res = Wait-VxProbeSet $set $BudgetSec 0.15 0.92 $onDone
        foreach ($id in @($res.Keys)) {
            $r = $res[$id]
            $r['cached'] = $false; $r['stale'] = $false; $r['ageMin'] = 0
            if ($r.status -eq 'timeout' -and $sel.stale.ContainsKey($id) -and $Mode -eq 'quick') {
                $st = $sel.stale[$id]
                $r.status = 'ok'; $r.data = (ConvertTo-VxHashtable $st.data); $r.cached = $true; $r.stale = $true; $r.ageMin = [int]$st.ageMin
                $Raw[[string]$id] = $r.data
            }
            if ($r.status -eq 'ok' -and -not $r.cached -and $null -ne $r.data) { $fresh[[string]$id] = $r.data }
            $results[[string]$id] = $r
        }
    }
    # nothing to run (everything cached): the work of the job runspace still has to happen
    if (@($sel.run).Count -eq 0 -and $null -ne $Meanwhile) { try { & $Meanwhile } catch { $null = $_ } }
    & $emit $true
    # read again: the main-thread work may have stored its own entries meanwhile
    if ($fresh.Count -gt 0) { Save-VxDoctorProbeCache (Read-VxDoctorProbeCache) $BootKey $fresh (Get-Date) }
    return $results
}

# This PC, read in parallel: the probes in their pool (slowest first, cached where allowed, partial results streamed),
# meanwhile the BIOS facts, the autostart count and the update check in the job runspace. -Mode 'quick' reuses what is still
# fresh (see Get-VxDoctorProbeMeta); 'full' reads everything again.
function Get-VxDoctorRealRaw([string]$Mode = 'full', [int]$BudgetSec = 120) {
    $ctx = $global:VxCtx
    Set-VxProgress 0.04 'Starte die Prüfungen ...'
    $data = $null
    try { $data = Import-VxDoctorData } catch { $data = $null }
    $boot = Get-VxDoctorBootKey
    $raw = @{ now = (Get-VxNowIso); admin = [bool]$ctx.Admin; fixture = $null }
    $par = [int][math]::Min(8, [math]::Max(4, [Environment]::ProcessorCount))
    $main = {
        $raw['biosFacts'] = Get-VxDoctorCachedValue 'biosFacts' $boot 720 $Mode { Get-VxDoctorBiosFacts $raw }
        $ff = [string](Get-VxProp $raw.biosFacts 'formFactor' '')
        if (-not $ff -and $null -ne $ctx.State.profile) { $ff = [string](Get-VxProp $ctx.State.profile 'formFactor' 'desktop') }
        if (-not $ff) { $ff = 'desktop' }
        $raw['formFactor'] = $ff
        try { $raw['startupCount'] = @(Get-VxStartupItems | Where-Object { $_.enabled }).Count } catch { $raw['startupCount'] = $null }
        $raw['update'] = Get-VxDoctorCachedValue 'update' $boot 360 $Mode { Invoke-VxDoctorUpdateCheck $raw }
    }
    $res = Invoke-VxDoctorProbeRun @(Get-VxDoctorProbes 30) $raw $data $Mode $BudgetSec $par $boot $main
    $probes = @{}
    foreach ($k in @($res.Keys)) {
        $r = $res[$k]
        $probes[$k] = @{ status = $r.status; ms = $r.ms; message = $r.message; timeoutSec = $r.timeoutSec; cached = [bool]$r.cached; stale = [bool]$r.stale; ageMin = [int]$r.ageMin }
        if ($null -ne $r.data) { $raw[$k] = $r.data }
    }
    $raw['probes'] = $probes
    $raw['mode'] = $Mode
    return $raw
}

function Get-VxDoctorRaw([string]$Mode = 'full', [int]$BudgetSec = 120) {
    $fx = Get-VxDoctorFixture
    if ($null -eq $fx) { return (Get-VxDoctorRealRaw $Mode $BudgetSec) }
    Set-VxProgress 0.3 'Lese die Testdaten des PC-Doktors ...'
    if (-not $fx.ContainsKey('probes')) { $fx['probes'] = @{} }
    $fx['biosFacts'] = Get-VxDoctorBiosFacts $fx
    $fx['update'] = Invoke-VxDoctorUpdateCheck $fx
    Update-VxDoctorSimHeal $fx   # VELOX 4.2: what the repairs of this session changed on the fixture PC
    return $fx
}

# ------------------------------------------------------------------ VELOX update check

# The one constant: VERSION of the newest VELOX (the branch the website's download button uses).
function Get-VxDoctorUpdateUrl { return 'https://raw.githubusercontent.com/georghatzmann-bit/vanity-/claude/new-session-apxmkj/velox-tweaker/VERSION' }

# The installer next to that VERSION file.
function Get-VxDoctorDownloadUrl { return ((Get-VxDoctorUpdateUrl) -replace '/VERSION$', '/dist/VeloxSetup.exe') }

function ConvertTo-VxVersionParts([string]$V) {
    $m = [regex]::Match(([string]$V).Trim(), '^(\d{1,4})\.(\d{1,4})\.(\d{1,4})$')
    if (-not $m.Success) { return $null }
    return @([int]$m.Groups[1].Value, [int]$m.Groups[2].Value, [int]$m.Groups[3].Value)
}

# 1 when A is newer than B, -1 when older, 0 when equal; $null when either is no x.y.z version.
function Compare-VxVersion([string]$A, [string]$B) {
    $x = ConvertTo-VxVersionParts $A; $y = ConvertTo-VxVersionParts $B
    if ($null -eq $x -or $null -eq $y) { return $null }
    for ($i = 0; $i -lt 3; $i++) { if ($x[$i] -gt $y[$i]) { return 1 }; if ($x[$i] -lt $y[$i]) { return -1 } }
    return 0
}

# Text of a small file over HTTPS (or file:// in tests), at most 4 KB, hard timeout.
function Get-VxUrlText([string]$Url, [int]$TimeoutSec = 8) {
    $req = [System.Net.WebRequest]::Create($Url)
    $req.Timeout = $TimeoutSec * 1000
    if ($req -is [System.Net.HttpWebRequest]) {
        $req.ReadWriteTimeout = $TimeoutSec * 1000
        $req.UserAgent = 'VELOX-Updatecheck'
        $req.AllowAutoRedirect = $true
        $req.Headers['Cache-Control'] = 'no-cache'
    }
    $resp = $req.GetResponse()
    try {
        $sr = New-Object System.IO.StreamReader($resp.GetResponseStream(), [Text.Encoding]::UTF8)
        $buf = New-Object char[] 4096
        $n = $sr.Read($buf, 0, $buf.Length)
        return (New-Object string($buf, 0, [math]::Max(0, $n)))
    } finally { $resp.Close() }
}

# { local, latest, newer, checked, error, downloadUrl, source }. Testmodus / tests: VELOX_UPDATE_URL or
# $VxCtx.UpdateUrl replace the URL (never in real mode); a fixture PC without one answers from its data.
function Invoke-VxDoctorUpdateCheck($Raw) {
    $ctx = $global:VxCtx
    $local = [string]$ctx.Version
    $res = [ordered]@{ local = $local; latest = $null; newer = $false; checked = (Get-VxNowIso); error = $null; downloadUrl = (Get-VxDoctorDownloadUrl); source = 'github' }
    $url = Get-VxDoctorUpdateUrl
    $override = ''
    if ($ctx.ContainsKey('UpdateUrl') -and $ctx.UpdateUrl) { $override = [string]$ctx.UpdateUrl }
    elseif (($ctx.Simulate -or -not $ctx.Windows) -and $env:VELOX_UPDATE_URL) { $override = [string]$env:VELOX_UPDATE_URL }
    $fxv = Get-VxProp (Get-VxProp $Raw 'velox') 'latest'
    if (-not $override -and $null -ne (Get-VxProp $Raw 'fixture') -and $null -ne $fxv) {
        $res.source = 'fixture'
        switch ([string]$fxv) {
            'newer' { $p = ConvertTo-VxVersionParts $local; if ($null -ne $p) { $res.latest = ('{0}.{1}.0' -f $p[0], ($p[1] + 1)) } }
            'error' { $res.error = 'Keine Verbindung zu GitHub.' }
            default { $res.latest = $local }
        }
        if ($res.latest) { $res.newer = ((Compare-VxVersion $res.latest $local) -eq 1) }
        return $res
    }
    if ($override) { $url = $override; $res.source = 'override' }
    try {
        $txt = (Get-VxUrlText $url 8).Trim()
        if (-not (ConvertTo-VxVersionParts $txt)) { $res.error = 'Die Antwort von GitHub war keine Versionsnummer.'; return $res }
        $res.latest = $txt
        $res.newer = ((Compare-VxVersion $txt $local) -eq 1)
    } catch {
        $res.error = 'Keine Verbindung zu GitHub – prüf deine Internetverbindung.'
        Write-VxFileLog 'warn' ('PC-Doktor: Update-Check fehlgeschlagen: ' + $_.Exception.Message)
    }
    return $res
}

# ------------------------------------------------------------------ Speicher-Analyse (junction-safe walk)

# Sizes of the folders on a drive within a hard time budget. Like the Reinigung's walk it never
# follows a junction / symbolic link (every reparse point is skipped) and only reads. Files that are
# only in the cloud (OneDrive "online only") take no space and are not counted. Keeps folder sizes up
# to $KeepDepth levels, big files as their own boxes and the largest files overall.
function Measure-VxSpaceTree([string]$Root, [int]$BudgetMs = 25000, [int]$KeepDepth = 4, [int]$MaxChildren = 14) {
    $sw = [Diagnostics.Stopwatch]::StartNew()
    $job = $global:VxJob
    $win = Test-VxWindows
    $start = $Root
    if ($win) { $start = Get-VxLongPath $Root }
    $paths = New-Object System.Collections.Generic.List[string]
    $parent = New-Object System.Collections.Generic.List[int]
    $depth = New-Object System.Collections.Generic.List[int]
    $bytes = New-Object System.Collections.Generic.List[long]
    $files = New-Object System.Collections.Generic.List[int]
    $paths.Add($start); $parent.Add(-1); $depth.Add(0); $bytes.Add(0); $files.Add(0)
    $stack = New-Object System.Collections.Generic.Stack[int]
    $stack.Push(0)
    $bigFiles = New-Object System.Collections.ArrayList     # @{ parent; path; bytes } >= 1 GB, at a kept depth
    $top = New-Object System.Collections.ArrayList           # the 20 largest files
    $topMin = [long]0
    $skipped = 0; $links = 0; $partial = $false; $n = 0; $fileCount = 0
    $skipAttr = [IO.FileAttributes]::ReparsePoint -bor [IO.FileAttributes]::Offline
    $recall = 0x400000
    $budget = [math]::Max(1000, $BudgetMs)
    while ($stack.Count -gt 0) {
        $idx = $stack.Pop()
        $di = New-Object IO.DirectoryInfo($paths[$idx])
        $items = $null
        try { $items = $di.GetFileSystemInfos() } catch { $skipped++; continue }
        $d = $depth[$idx]
        foreach ($it in $items) {
            $n++
            if (($n % 512) -eq 0) {
                if ($null -ne $job -and $job.cancel) { throw 'VX_CANCELLED' }
                if ($sw.ElapsedMilliseconds -gt $budget) { $partial = $true; break }
                if ($null -ne $job -and ($n % 8192) -eq 0) {
                    Set-VxProgress ([math]::Min(0.95, 0.05 + 0.9 * $sw.ElapsedMilliseconds / $budget)) ('Messe ' + $Root + ' … ' + (Format-VxNumber $fileCount 0) + ' Dateien')
                }
            }
            $attr = $it.Attributes
            if (($attr -band [IO.FileAttributes]::ReparsePoint) -ne 0) { $links++; continue }
            if (($attr -band [IO.FileAttributes]::Directory) -ne 0) {
                $paths.Add($it.FullName); $parent.Add($idx); $depth.Add($d + 1); $bytes.Add(0); $files.Add(0)
                $stack.Push($paths.Count - 1)
                continue
            }
            if (($attr -band $skipAttr) -ne 0 -or (([int]$attr) -band $recall) -ne 0) { continue }
            $len = [long]0
            try { $len = [long]$it.Length } catch { continue }
            $bytes[$idx] = $bytes[$idx] + $len
            $files[$idx] = $files[$idx] + 1
            $fileCount++
            if ($len -ge 1GB -and $d -lt $KeepDepth) { [void]$bigFiles.Add(@{ parent = $idx; path = $it.FullName; bytes = $len }) }
            if ($top.Count -lt 20 -or $len -gt $topMin) {
                [void]$top.Add(@{ path = $it.FullName; bytes = $len })
                if ($top.Count -gt 20) {
                    $sorted = @($top | Sort-Object { -[long]$_.bytes } | Select-Object -First 20)
                    $top.Clear(); foreach ($s in $sorted) { [void]$top.Add($s) }
                    $topMin = [long]$top[$top.Count - 1].bytes
                }
            }
        }
        if ($partial) { break }
    }
    # every folder's size = its files + its sub-folders (children come after their parent)
    for ($i = $paths.Count - 1; $i -gt 0; $i--) {
        $p = $parent[$i]
        $bytes[$p] = $bytes[$p] + $bytes[$i]
        $files[$p] = $files[$p] + $files[$i]
    }
    $clean = {
        param([string]$p)
        if ($p.StartsWith('\\?\UNC\')) { return ('\\' + $p.Substring(8)) }
        if ($p.StartsWith('\\?\')) { return $p.Substring(4) }
        return $p
    }
    $kids = @{}
    for ($i = 1; $i -lt $paths.Count; $i++) {
        if ($depth[$i] -gt $KeepDepth) { continue }
        $p = $parent[$i]
        if (-not $kids.ContainsKey($p)) { $kids[$p] = New-Object System.Collections.ArrayList }
        [void]$kids[$p].Add($i)
    }
    $fileKids = @{}
    foreach ($bf in $bigFiles) {
        if (-not $fileKids.ContainsKey($bf.parent)) { $fileKids[$bf.parent] = New-Object System.Collections.ArrayList }
        [void]$fileKids[$bf.parent].Add($bf)
    }
    $build = $null
    $build = {
        param([int]$i)
        $full = & $clean $paths[$i]
        $name = [IO.Path]::GetFileName($full.TrimEnd('\', '/'))
        if (-not $name) { $name = $full }
        $node = [ordered]@{ name = $name; path = $full; bytes = [long]$bytes[$i]; files = [int]$files[$i]; kind = 'dir'; children = @() }
        $list = @()
        if ($kids.ContainsKey($i)) { foreach ($c in $kids[$i]) { $list += [ordered]@{ i = [int]$c; bytes = [long]$bytes[$c]; file = $null } } }
        if ($fileKids.ContainsKey($i)) { foreach ($f in $fileKids[$i]) { $list += [ordered]@{ i = -1; bytes = [long]$f.bytes; file = $f } } }
        $ch = @()
        foreach ($c in @($list | Sort-Object { -[long]$_.bytes } | Select-Object -First $MaxChildren)) {
            if ([long]$c.bytes -le 0) { continue }
            if ($null -ne $c.file) {
                $fp = & $clean ([string]$c.file.path)
                $ch += [ordered]@{ name = [IO.Path]::GetFileName($fp); path = $fp; bytes = [long]$c.bytes; files = 1; kind = 'file'; children = @() }
            } else { $ch += (& $build ([int]$c.i)) }
        }
        $node.children = $ch
        return $node
    }
    $tree = & $build 0
    $tree.name = $Root
    $tree.path = $Root
    $tf = @($top | Sort-Object { -[long]$_.bytes } | ForEach-Object { [ordered]@{ path = (& $clean ([string]$_.path)); bytes = [long]$_.bytes } })
    return [ordered]@{ root = $Root; tree = $tree; topFiles = $tf; partial = $partial; ms = [int]$sw.ElapsedMilliseconds; files = $fileCount; dirs = ($paths.Count - 1); skipped = $skipped; links = $links }
}

# The space result for the UI: a fixture's precomputed tree, a test folder ($VxCtx.DoctorSpaceRoot) or
# the real system drive, then explanations + cleanup matches (Complete-VxSpaceResult).
function Get-VxDoctorSpace([int]$BudgetSec = 25) {
    $ctx = $global:VxCtx
    $fx = $null
    if (-not ($ctx.ContainsKey('DoctorSpaceRoot') -and $ctx.DoctorSpaceRoot)) { $fx = Get-VxDoctorFixture }
    $vars = $null
    $sp = $null
    if ($null -ne $fx -and $fx.ContainsKey('space')) {
        Set-VxProgress 0.5 'Lese die Testdaten der Speicher-Analyse ...'
        $sp = ConvertTo-VxHashtable $fx.space
        $vars = Get-VxSpaceVars ([string](Get-VxProp $fx 'user' 'Spieler')) (([string](Get-VxProp $sp 'drive' 'C')).TrimEnd(':') + ':')
    } else {
        $root = ''
        if ($ctx.ContainsKey('DoctorSpaceRoot') -and $ctx.DoctorSpaceRoot) { $root = [string]$ctx.DoctorSpaceRoot }
        elseif ($ctx.Windows) { $root = ([string]$env:SystemDrive).TrimEnd('\') + '\'; if ($root -eq '\') { $root = 'C:\' } }
        else { throw 'Die Speicher-Analyse braucht Windows (oder Testdaten).' }
        $sp = Measure-VxSpaceTree $root ($BudgetSec * 1000)
        try {
            $di = New-Object IO.DriveInfo($root)
            $sp['totalBytes'] = [long]$di.TotalSize; $sp['freeBytes'] = [long]$di.AvailableFreeSpace; $sp['drive'] = $di.Name.TrimEnd('\', '/')
        } catch { $sp['totalBytes'] = [long]$sp.tree.bytes; $sp['freeBytes'] = [long]0; $sp['drive'] = '' }
        if ($ctx.Windows) {
            $vars = @{}
            $cv = Get-VxCleanVars
            foreach ($k in @($cv.Keys)) { $vars[$k] = [string]$cv[$k] }
            if (-not $vars.ContainsKey('RECYCLEBIN')) { $vars['RECYCLEBIN'] = ([string]$env:SystemDrive) + '\$Recycle.Bin' }
        } else { $vars = @{} }
    }
    $rules = @()
    try { $rules = @(Get-VxSpaceCleanRules $vars) } catch { Write-VxFileLog 'warn' ('PC-Doktor: Reinigungsziele nicht auflösbar: ' + $_.Exception.Message) }
    $sp = Complete-VxSpaceResult $sp $rules
    $sp['scanned'] = Get-VxNowIso
    return $sp
}

# ------------------------------------------------------------------ cache (memory + file)

function Get-VxDoctorCacheFile([string]$Kind) {
    $suffix = ''
    if ($global:VxCtx.Simulate) { $suffix = '-sim' }
    return (Get-VxDataPath ('doctor-' + $Kind + $suffix + '.json'))
}

function Save-VxDoctorCache([string]$Kind, $Obj) {
    try { Write-VxJsonFile -Path (Get-VxDoctorCacheFile $Kind) -InputObject $Obj } catch { Write-VxFileLog 'warn' ('PC-Doktor: Zwischenspeicher nicht geschrieben: ' + $_.Exception.Message) }
}

function Read-VxDoctorCache([string]$Kind) {
    $f = Get-VxDoctorCacheFile $Kind
    if (-not [IO.File]::Exists($f)) { return $null }
    try { return (ConvertTo-VxHashtable (Read-VxJsonFile $f)) } catch { return $null }
}

# The last full report (memory, else the file of this mode). $null before the first scan.
function Get-VxDoctorLast {
    $ctx = $global:VxCtx
    if ($ctx.ContainsKey('DoctorLast') -and $null -ne $ctx.DoctorLast) { return $ctx.DoctorLast }
    $r = Read-VxDoctorCache 'last'
    if ($null -ne $r) { $ctx.DoctorLast = $r }
    return $r
}

function Get-VxDoctorLastSpace {
    $ctx = $global:VxCtx
    if ($ctx.ContainsKey('DoctorSpace') -and $null -ne $ctx.DoctorSpace) { return $ctx.DoctorSpace }
    $r = Read-VxDoctorCache 'space'
    if ($null -ne $r) { $ctx.DoctorSpace = $r }
    return $r
}

# Read-only, fast, never runs a probe (see the top of this file).
function Get-VxDoctorSummary {
    $rep = Get-VxDoctorLast
    if ($null -eq $rep) { return $null }
    $grades = [ordered]@{}; $sums = [ordered]@{}
    foreach ($a in @(Get-VxProp $rep 'areas' @())) { $grades[[string]$a.id] = [string]$a.grade; $sums[[string]$a.id] = [string]$a.summary }
    $age = $null
    $d = ConvertTo-VxDrDate (Get-VxProp $rep 'scanned')
    if ($null -ne $d) { $age = [math]::Round(((Get-Date) - $d).TotalHours, 1) }
    $top = @()
    foreach ($t in @(Get-VxProp $rep 'top' @())) { $top += [ordered]@{ area = [string]$t.area; severity = [string]$t.severity; title = [string]$t.title; detail = [string]$t.detail } }
    return [ordered]@{
        scanned = (Get-VxProp $rep 'scanned'); ageHours = $age; simulated = [bool](Get-VxProp $rep 'simulated' $false)
        grades = $grades; summaries = $sums; top = $top; counts = (Get-VxProp $rep 'counts')
    }
}

# ------------------------------------------------------------------ Reparaturen: "Alles beheben" (VELOX 4.2)
# The Doktor never repairs anything by itself: it turns the 'repair' fixes of its findings (core/DoctorReport.ps1,
# data/doctor/fixes.json) into ONE plan of the Plan-Motor (source 'doctor'). Every change then runs through the executors the
# Plan-Motor already has (catalog actions and tweaks, Autostart) - with preview, restore point, journal, verify and undo.
#   Get-VxDoctorFixDefs        data/doctor/fixes.json
#   Get-VxDoctorFixPlan        report -> { plan, entries, manual, counts }   (GET /api/doctor/fixplan)
#   Compare-VxDoctorReports    before + after (+ the fix ids that ran) -> what is fixed, what is not measurable, what needs the user
#   Invoke-VxDoctorAutoFix     the scheduled "Doktor behebt Sicheres" (Maintenance, item doctor with autofix)
#   Add-VxDoctorSimDone        Testmodus only: remembers what a plan "repaired", so the fixture PC heals in the next scan

function Get-VxDoctorFixDefs {
    $ctx = $global:VxCtx
    if ($ctx.ContainsKey('DoctorFixDefs') -and $null -ne $ctx.DoctorFixDefs) { return $ctx.DoctorFixDefs }
    $d = ConvertTo-VxHashtable (Read-VxJsonFile (Get-VxDoctorDataFile 'fixes.json'))
    $ctx.DoctorFixDefs = $d
    return $d
}

# Autostart entries a startup fix may switch off (the fix's own name pattern, entries that are on right now).
function Get-VxDoctorStartupItems($Def, [bool]$Elevated) {
    $out = New-Object System.Collections.ArrayList
    $re = [string](Get-VxProp (Get-VxProp $Def 'startup') 'pattern' '')
    if (-not $re) { return @() }
    $items = @()
    try { $items = @(Get-VxStartupItems) } catch { $items = @() }
    foreach ($e in $items) {
        if (-not [bool]$e.enabled) { continue }
        if ([string]$e.name -notmatch $re) { continue }
        # a scheduled run is not elevated: entries of "all users" (HKLM, common folder) wait for VELOX being opened
        $sys = ([string]$e.id -like 'hklm-*' -or [string]$e.id -like 'common-*')
        if ($sys -and -not $Elevated) { continue }
        [void]$out.Add([ordered]@{ kind = 'startup'; id = [string]$e.id; op = 'off'; name = [string]$e.name })
    }
    return $out.ToArray()
}

function Get-VxDoctorFixItems([string]$FixId, $Def, [bool]$Elevated) {
    if ($null -ne (Get-VxProp $Def 'startup')) { return @(Get-VxDoctorStartupItems $Def $Elevated) }
    $out = @()
    foreach ($it in @(Get-VxProp $Def 'items' @())) { $out += [ordered]@{ kind = [string]$it.kind; id = [string]$it.id; op = [string](Get-VxProp $it 'op' '') } }
    return $out
}

# The "what is left for you" text of a finding: fixes.json 'manual' (exact id, else the pattern), else the first thing the finding links to.
function Get-VxDoctorManualText($Defs, [string]$FindingId) {
    $m = Get-VxProp $Defs 'manual'
    if ($null -eq $m) { return '' }
    if ($m.ContainsKey($FindingId)) { return [string]$m[$FindingId] }
    foreach ($k in @($m.Keys | Sort-Object)) { if (([string]$k).EndsWith('*') -and (Test-VxDrIdMatch ([string]$k) $FindingId)) { return [string]$m[$k] } }
    return ''
}

function Get-VxDoctorNextAction($Defs, $Finding) {
    $text = Get-VxDoctorManualText $Defs ([string]$Finding.id)
    $link = @(@($Finding.fixes) | Where-Object { [string]$_.kind -ne 'repair' -and [string]$_.kind -ne 'area' })[0]
    if (-not $text) {
        if ($null -ne $link) { $text = [string]$link.label } else { $text = 'Schau dir den Befund an und folge den Hinweisen.' }
    }
    $out = [ordered]@{ text = $text; fix = $null }
    if ($null -ne $link) { $out['fix'] = $link }
    return $out
}

function Get-VxDoctorProblemFindings($Report) {
    $out = New-Object System.Collections.ArrayList
    foreach ($a in @(Get-VxProp $Report 'areas' @())) {
        foreach ($f in @(Get-VxProp $a 'findings' @())) {
            $sev = [string](Get-VxProp $f 'severity' '')
            $fid = [string](Get-VxProp $f 'id' '')
            if ($fid -like 'probe-*') { continue }
            $hasRepair = (@(@(Get-VxProp $f 'fixes' @()) | Where-Object { [string](Get-VxProp $_ 'kind' '') -eq 'repair' }).Count -gt 0)
            if ($sev -ne 'warn' -and $sev -ne 'bad' -and -not $hasRepair) { continue }
            [void]$out.Add([ordered]@{ area = [string]$a.id; areaTitle = [string]$a.title; id = $fid; severity = $sev; title = [string](Get-VxProp $f 'title' ''); detail = [string](Get-VxProp $f 'detail' ''); prio = [int](Get-VxProp $f 'prio' 0); fixes = @(Get-VxProp $f 'fixes' @()) })
        }
    }
    return $out.ToArray()
}

# The plan of every finding the Doktor can repair. Opt: auto (only what a scheduled run may do alone), elevated, only (fix ids).
# -> { source; plan; entries:[ { fix, label, why, risk, reversible, deletes, reboot, duration, long, preselect, auto, admin, verify,
#      findings:[ { id, title, severity, area } ], items:[ plan items with reason + fix ] } ]; manual:[ { id, title, severity, area, next } ]; counts }
function Get-VxDoctorFixPlan($Report, $Opt = $null) {
    $ctx = $global:VxCtx
    $defs = Get-VxDoctorFixDefs
    $auto = [bool](Get-VxProp $Opt 'auto' $false)
    $elev = [bool](Get-VxProp $Opt 'elevated' ([bool]$ctx.Admin -or [bool]$ctx.Simulate))
    $only = @(@(Get-VxProp $Opt 'only' @()) | ForEach-Object { [string]$_ })
    $problems = @(Get-VxDoctorProblemFindings $Report)
    $byFix = [ordered]@{}
    foreach ($p in $problems) {
        foreach ($fx in @($p.fixes)) {
            if ([string](Get-VxProp $fx 'kind' '') -ne 'repair') { continue }
            $fid = [string]$fx.fix
            if (-not $byFix.Contains($fid)) { $byFix[$fid] = New-Object System.Collections.ArrayList }
            [void]$byFix[$fid].Add($p)
        }
    }
    $entries = New-Object System.Collections.ArrayList
    $items = New-Object System.Collections.ArrayList
    $seenKey = @{}
    $covered = @{}
    foreach ($fid in @($byFix.Keys)) {
        $def = Get-VxProp $defs.fixes $fid
        if ($null -eq $def) { continue }
        if ($only.Count -gt 0 -and $only -notcontains $fid) { continue }
        if ($auto -and (-not [bool]$def.auto -or ([bool]$def.admin -and -not $elev))) { continue }
        $its = @(Get-VxDoctorFixItems $fid $def $elev)
        if ($its.Count -eq 0) { continue }
        $fl = @($byFix[$fid].ToArray() | Sort-Object { -([int](Get-VxDrSeverityRank ([string]$_.severity)) * 1000 + [int]$_.prio) })
        $first = $fl[0]
        $why = [string]$def.why
        $planItems = @()
        foreach ($it in $its) {
            $row = [ordered]@{ kind = [string]$it.kind; id = [string]$it.id }
            if ([string]$it.op) { $row['op'] = [string]$it.op }
            $row['reason'] = ('Wegen „' + [string]$first.title + '“: ' + $why)
            $row['fix'] = $fid
            $planItems += $row
            $k = [string]$it.kind + ':' + [string]$it.id
            if (-not $seenKey.ContainsKey($k)) { $seenKey[$k] = $true; [void]$items.Add($row) }
        }
        $sevMax = 0
        foreach ($p in $fl) { $r = [int](Get-VxDrSeverityRank ([string]$p.severity)); if ($r -gt $sevMax) { $sevMax = $r } }
        [void]$entries.Add([ordered]@{
                fix = $fid; label = [string]$def.label; why = $why; risk = [string]$def.risk; reversible = [bool]$def.reversible; deletes = [bool]$def.deletes
                reboot = [bool]$def.reboot; duration = [string]$def.duration; long = [bool]$def.long; preselect = [bool]$def.preselect; auto = [bool]$def.auto
                admin = [bool]$def.admin; verify = [string]$def.verify; severity = $sevMax
                findings = @($fl | ForEach-Object { [ordered]@{ id = [string]$_.id; title = [string]$_.title; severity = [string]$_.severity; area = [string]$_.area } })
                items = $planItems
            })
        foreach ($p in $fl) { $covered[[string]$p.id] = $true }
    }
    # what is ticked first (the safe, small things), then by how serious the finding is
    $sorted = @($entries.ToArray() | Sort-Object { [int](-not $_.preselect) }, { -[int]$_.severity }, { [string]$_.fix })
    # the rest: what only the user can do - with the exact next step
    $manual = New-Object System.Collections.ArrayList
    if (-not $auto -and $only.Count -eq 0) {
        foreach ($p in $problems) {
            if ($p.severity -ne 'warn' -and $p.severity -ne 'bad') { continue }
            if ($covered.ContainsKey([string]$p.id)) { continue }
            [void]$manual.Add([ordered]@{ id = [string]$p.id; title = [string]$p.title; severity = [string]$p.severity; area = [string]$p.area; areaTitle = [string]$p.areaTitle; next = (Get-VxDoctorNextAction $defs $p) })
        }
    }
    $label = 'Alles beheben'
    if ($sorted.Count -eq 1) { $label = [string]$sorted[0].label }
    if ($auto) { $label = 'Sicheres automatisch beheben' }
    $plan = [ordered]@{ v = 1; source = 'doctor'; label = $label; ref = 'doctor'; items = $items.ToArray(); options = [ordered]@{ allowRisky = $false; restorePoint = 'policy'; confirmOptIn = $false; measure = $false; autopilot = $false } }
    return [ordered]@{
        source = 'doctor'; plan = $plan; entries = $sorted
        manual = @($manual.ToArray() | Sort-Object { -[int](Get-VxDrSeverityRank ([string]$_.severity)) })
        counts = [ordered]@{ entries = $sorted.Count; items = $items.Count; findings = $covered.Count; preselected = @($sorted | Where-Object { $_.preselect }).Count; manual = $manual.Count }
        scanned = [string](Get-VxProp $Report 'scanned' '')
    }
}

# How many findings are "Kritisch" / "Prüfen" (what the before / after of a repair run counts - areas keep their grade until the last finding is gone).
function Get-VxDoctorFindingCounts($Problems) {
    $bad = @(@($Problems) | Where-Object { [string]$_.severity -eq 'bad' }).Count
    $warn = @(@($Problems) | Where-Object { [string]$_.severity -eq 'warn' }).Count
    return [ordered]@{ bad = $bad; warn = $warn; total = @(@($Problems)).Count }
}

# Before / after of a repair run. $FixIds = the fixes the plan ran. Problems = findings of "Prüfen"/"Kritisch" (or with a repair).
#   fixed   the repair ran and the finding is gone         done    the repair ran, its effect cannot be measured by this scan
#   open    still there: VELOX tried (notFixed) or never could (needsYou)    new  findings that were not there before
function Compare-VxDoctorReports($Before, $After, [string[]]$FixIds) {
    $defs = Get-VxDoctorFixDefs
    $ran = @{}
    foreach ($f in @($FixIds)) { if ($f) { $ran[[string]$f] = $true } }
    $afterById = @{}
    foreach ($p in @(Get-VxDoctorProblemFindings $After)) { $afterById[[string]$p.id] = $p }
    $afterAll = @{}
    foreach ($a in @(Get-VxProp $After 'areas' @())) { foreach ($f in @(Get-VxProp $a 'findings' @())) { $afterAll[[string](Get-VxProp $f 'id' '')] = $f } }
    $fixed = New-Object System.Collections.ArrayList
    $done = New-Object System.Collections.ArrayList
    $open = New-Object System.Collections.ArrayList
    $probBefore = @(Get-VxDoctorProblemFindings $Before)
    foreach ($p in $probBefore) {
        $mine = @(@($p.fixes) | Where-Object { [string](Get-VxProp $_ 'kind' '') -eq 'repair' -and $ran.ContainsKey([string]$_.fix) })
        $row = [ordered]@{ id = [string]$p.id; title = [string]$p.title; severity = [string]$p.severity; area = [string]$p.area; fixes = @($mine | ForEach-Object { [string]$_.fix }) }
        $still = $afterById.ContainsKey([string]$p.id)
        if ($mine.Count -gt 0 -and -not $still) { [void]$fixed.Add($row); continue }
        if ($mine.Count -gt 0 -and @($mine | Where-Object { [string]$_.verify -eq 'none' }).Count -eq $mine.Count) {
            $row['note'] = 'Erledigt – ob es geholfen hat, zeigt sich erst im Alltag (dieser Befund ist ein Rückblick und verschwindet nicht sofort).'
            [void]$done.Add($row); continue
        }
        if (-not $still) { continue }   # gone without a repair of ours (e.g. restarted meanwhile): not counted as ours
        $cur = $afterById[[string]$p.id]
        $row['state'] = $(if ($mine.Count -gt 0) { 'notFixed' } else { 'needsYou' })
        $row['title'] = [string]$cur.title
        $row['next'] = (Get-VxDoctorNextAction $defs $cur)
        if ($mine.Count -gt 0) { $row['reason'] = 'VELOX hat es versucht, Windows meldet es aber weiter.' }
        else {
            $avail = @(@($p.fixes) | Where-Object { [string](Get-VxProp $_ 'kind' '') -eq 'repair' })
            if ($avail.Count -gt 0) {
                $row['reason'] = 'Dafür gibt es eine Reparatur – du hast sie nicht angehakt. Mit „Alles beheben“ kannst du sie noch einmal starten.'
                $row['available'] = @($avail | ForEach-Object { [string]$_.fix })
            }
        }
        [void]$open.Add($row)
    }
    $new = New-Object System.Collections.ArrayList
    $beforeIds = @{}
    foreach ($p in $probBefore) { $beforeIds[[string]$p.id] = $true }
    foreach ($p in @($afterById.Values)) {
        if ($beforeIds.ContainsKey([string]$p.id)) { continue }
        if ([string]$p.severity -ne 'warn' -and [string]$p.severity -ne 'bad') { continue }
        [void]$new.Add([ordered]@{ id = [string]$p.id; title = [string]$p.title; severity = [string]$p.severity; area = [string]$p.area; next = (Get-VxDoctorNextAction $defs $p) })
    }
    $total = $fixed.Count + $done.Count + $open.Count
    $parts = @()
    if ($total -eq 0) { $headline = 'Es gab nichts zu beheben.' }
    else {
        $parts += ('{0} von {1} Problemen behoben' -f $fixed.Count, $total)
        if ($done.Count -gt 0) { $parts += ('{0} erledigt (die Wirkung zeigt sich erst im Alltag)' -f $done.Count) }
        $headline = ($parts -join ', ')
        if ($open.Count -gt 0) {
            $names = @($open.ToArray() | Select-Object -First 3 | ForEach-Object { [string]$_.title })
            $headline += (', {0} {1} dich: {2}' -f $open.Count, $(if ($open.Count -eq 1) { 'braucht' } else { 'brauchen' }), ($names -join ' · '))
        } elseif ($fixed.Count -eq $total) { $headline = ('Alles behoben – {0} von {1} Problemen.' -f $fixed.Count, $total) }
    }
    return [ordered]@{
        headline = $headline
        counts = [ordered]@{ total = $total; fixed = $fixed.Count; done = $done.Count; open = $open.Count; notFixed = @($open | Where-Object { $_.state -eq 'notFixed' }).Count; needsYou = @($open | Where-Object { $_.state -eq 'needsYou' }).Count; new = $new.Count }
        fixed = $fixed.ToArray(); done = $done.ToArray(); open = $open.ToArray(); new = $new.ToArray()
        before = [ordered]@{ scanned = [string](Get-VxProp $Before 'scanned' ''); counts = (Get-VxProp $Before 'counts'); findings = (Get-VxDoctorFindingCounts $probBefore) }
        after = [ordered]@{ scanned = [string](Get-VxProp $After 'scanned' ''); counts = (Get-VxProp $After 'counts'); findings = (Get-VxDoctorFindingCounts @($afterById.Values)) }
        fixIds = @($ran.Keys | Sort-Object)
    }
}

# ---- Testmodus: the fixture PC heals
function Add-VxDoctorSimDone($Ids) {
    $ctx = $global:VxCtx
    if (-not $ctx.Simulate) { return }
    if (-not $ctx.ContainsKey('DoctorSimDone') -or $null -eq $ctx.DoctorSimDone) { $ctx.DoctorSimDone = @{} }
    foreach ($i in @($Ids)) { if ($i) { $ctx.DoctorSimDone[[string]$i] = $true } }
}

# What a real repair would have changed on the fixture PC, so the next scan shows the difference (never on a real PC).
function Update-VxDoctorSimHeal($Fx) {
    $ctx = $global:VxCtx
    if (-not $ctx.ContainsKey('DoctorSimDone') -or $null -eq $ctx.DoctorSimDone -or $ctx.DoctorSimDone.Count -eq 0) { return }
    $d = $ctx.DoctorSimDone
    $has = { param([string]$Prefix) foreach ($k in @($d.Keys)) { if (([string]$k).StartsWith($Prefix, [StringComparison]::Ordinal)) { return $true } }; return $false }
    if (& $has 'action:cleanup.') {
        foreach ($v in @($Fx.disks.volumes)) {
            if ($v -is [hashtable] -and [bool]$v['system']) { $v['freeGB'] = [math]::Max([double]$v['freeGB'], [math]::Round([double]$v['sizeGB'] * 0.3, 1)) }
        }
    }
    if ($d.ContainsKey('action:memory.trim-now') -and $Fx.trim -is [hashtable]) { $Fx.trim['ntfs'] = 0 }
    if ($d.ContainsKey('action:repair.defender-signatures') -and $Fx.defender -is [hashtable]) { $Fx.defender['signatureAgeDays'] = 0 }
    if ($d.ContainsKey('action:repair.defender-realtime-on') -and $Fx.defender -is [hashtable]) { $Fx.defender['realTime'] = $true; $Fx.defender['antivirusEnabled'] = $true }
    if ($d.ContainsKey('action:repair.firewall-on') -and $Fx.security -is [hashtable] -and $Fx.security['firewall'] -is [hashtable]) { foreach ($k in @('domain', 'private', 'public')) { $Fx.security.firewall[$k] = $true } }
    if ($d.ContainsKey('tweak:power.fast-startup-off') -and $Fx.pending -is [hashtable]) { $Fx.pending['fastStartup'] = $false }
    if ($d.ContainsKey('action:repair.power-balanced') -and $Fx.power -is [hashtable]) { $Fx.power['guid'] = '381b4222-f694-41f0-9685-ff5bb260df2e'; $Fx.power['name'] = 'Ausbalanciert' }
    if ($d.ContainsKey('action:repair.time-sync') -and $Fx.time -is [hashtable]) { $Fx.time['lastSync'] = [string]$Fx['now'] }
    $n = 0
    foreach ($k in @($d.Keys)) { if (([string]$k).StartsWith('startup:', [StringComparison]::Ordinal)) { $n++ } }
    if ($n -gt 0 -and $null -ne $Fx['startupCount']) { $Fx['startupCount'] = [int][math]::Max(0, [int]$Fx['startupCount'] - $n) }
}

# ---- the scheduled "Doktor behebt Sicheres" (Maintenance item doctor, switch autofix)
# Scan -> only what is safe, harmless and reversible or deletes nothing (fixes.json auto) -> Plan-Motor -> scan again -> a summary.
# $Elevated: false for a scheduled run (it never elevates) - fixes that need administrator rights wait for VELOX being opened.
function Invoke-VxDoctorAutoFix([bool]$Elevated, [string]$Mode = 'quick') {
    $before = Invoke-VxDoctorScanJob @{ mode = $Mode }
    $fp = Get-VxDoctorFixPlan $before @{ auto = $true; elevated = $Elevated }
    # what a run with administrator rights would also do: it waits for VELOX being opened
    $all = Get-VxDoctorFixPlan $before @{ auto = $true; elevated = $true }
    $mine = @($fp.entries | ForEach-Object { [string]$_.fix })
    $waiting = @($all.entries | Where-Object { $mine -notcontains [string]$_.fix })
    $out = [ordered]@{ ran = $false; fixIds = @(); run = $null; verify = $null; waiting = @($waiting | ForEach-Object { [string]$_.label }); before = $before; after = $before }
    if ($fp.entries.Count -eq 0) { return $out }
    $run = Invoke-VxPlanApplyJob @{ plan = $fp.plan }
    $ids = @($fp.entries | ForEach-Object { [string]$_.fix })
    $after = Invoke-VxDoctorScanJob @{ mode = 'full'; verify = @{ fixIds = $ids; before = $before } }
    $out['ran'] = $true; $out['fixIds'] = $ids; $out['run'] = $run; $out['after'] = $after; $out['verify'] = $after['verify']
    return $out
}

# ------------------------------------------------------------------ jobs

function Invoke-VxDoctorScanJob($Params) {
    $ctx = $global:VxCtx
    $sw = [Diagnostics.Stopwatch]::StartNew()
    # "Erneut prüfen" on the VELOX-Update tab: only the update check, the rest of the last report stays
    $last = Get-VxDoctorLast
    if ([string](Get-VxProp $Params 'only' '') -eq 'velox' -and $null -ne $last) {
        Set-VxProgress 0.3 'Prüfe, ob es ein VELOX-Update gibt ...'
        $fx = Get-VxDoctorFixture
        if ($null -eq $fx) { $fx = @{} }
        $areas = @($last.areas)
        for ($i = 0; $i -lt $areas.Count; $i++) { if ([string]$areas[$i].id -eq 'velox') { $areas[$i] = Get-VxDrVeloxArea (Invoke-VxDoctorUpdateCheck $fx) } }
        $last['areas'] = $areas
        $last['top'] = @(Get-VxDoctorTop $areas)
        $counts = [ordered]@{ bad = 0; warn = 0; good = 0; unknown = 0; na = 0 }
        foreach ($a in $areas) { $counts[[string]$a.grade] = 1 + [int]$counts[[string]$a.grade] }
        $last['counts'] = $counts
        $ctx.DoctorLast = $last
        Save-VxDoctorCache 'last' $last
        Set-VxProgress 1 'Fertig'
        return $last
    }
    Set-VxProgress 0.02 'Der PC-Doktor untersucht deinen PC ...'
    $data = Import-VxDoctorData
    # VELOX 4 Tempo: { mode: 'quick' | 'full' (default), budgetSec? }. quick = reuse slow facts that are still fresh (and stream
    # partial results); full = read everything again. A scan that has not finished after budgetSec reports what it has.
    $mode = [string](Get-VxProp $Params 'mode' 'full')
    if (@('quick', 'full') -notcontains $mode) { $mode = 'full' }
    $budget = 120
    if ($mode -eq 'quick') { $budget = 45 }
    $bp = Get-VxProp $Params 'budgetSec'
    if ($null -ne $bp) { $budget = [int][math]::Max(10, [math]::Min(300, [int]$bp)) }
    $raw = Get-VxDoctorRaw $mode $budget
    Set-VxProgress 0.94 'Werte die Befunde aus ...'
    $space = Get-VxDoctorLastSpace
    $rep = ConvertTo-VxDoctorReport $raw $data (Get-VxProp $raw 'biosFacts') (Get-VxProp $raw 'update') $space
    # VELOX 4.2: after a repair run the caller asks for the before / after: { verify: { fixIds, before? } } - the report that was
    # current before this scan is the "before" unless the caller hands in its own
    $vp = Get-VxProp $Params 'verify'
    if ($null -ne $vp) {
        $vb = Get-VxProp $vp 'before'
        if ($null -eq $vb) { $vb = $last }
        if ($null -ne $vb) { $rep['verify'] = Compare-VxDoctorReports $vb $rep @(@(Get-VxProp $vp 'fixIds' @()) | ForEach-Object { [string]$_ }) }
    }
    $rep['scanned'] = Get-VxNowIso
    $rep['simulated'] = [bool]$ctx.Simulate
    $rep['scanMs'] = [int]$sw.ElapsedMilliseconds
    $ctx.DoctorLast = $rep
    Save-VxDoctorCache 'last' $rep
    $c = $rep.counts
    $timeouts = @($rep.probes | Where-Object { $_.status -eq 'timeout' }).Count
    Write-VxLog 'ok' ('PC-Doktor: {0} Bereiche kritisch, {1} zum Prüfen, {2} gut.' -f [int]$c.bad, [int]$c.warn, [int]$c.good)
    if ($timeouts -gt 0) { Write-VxLog 'warn' ('{0} Prüfung(en) haben zu lange gebraucht und wurden übersprungen.' -f $timeouts) }
    Set-VxProgress 1 'Fertig'
    return $rep
}

function Invoke-VxDoctorSpaceJob($Params) {
    $ctx = $global:VxCtx
    $budget = 25
    $b = Get-VxProp $Params 'budgetSec'
    if ($null -ne $b) { $budget = [int][math]::Max(5, [math]::Min(90, [int]$b)) }
    Set-VxProgress 0.03 'Speicher-Analyse startet ...'
    $sp = Get-VxDoctorSpace $budget
    $ctx.DoctorSpace = $sp
    Save-VxDoctorCache 'space' $sp
    # the overview's "Speicher-Analyse" grade follows the new result
    $rep = Get-VxDoctorLast
    if ($null -ne $rep) {
        try {
            $areas = @($rep.areas)
            for ($i = 0; $i -lt $areas.Count; $i++) { if ([string]$areas[$i].id -eq 'space') { $areas[$i] = Get-VxDrSpaceArea $sp } }
            $rep['fixable'] = Add-VxDoctorRepairs @($areas | Where-Object { [string]$_.id -eq 'space' }) (Get-VxDoctorFixDefs)
            $rep['areas'] = $areas
            $rep['top'] = @(Get-VxDoctorTop $areas)
            $counts = [ordered]@{ bad = 0; warn = 0; good = 0; unknown = 0; na = 0 }
            foreach ($a in $areas) { $counts[[string]$a.grade] = 1 + [int]$counts[[string]$a.grade] }
            $rep['counts'] = $counts
            $ctx.DoctorLast = $rep
            Save-VxDoctorCache 'last' $rep
        } catch { Write-VxFileLog 'warn' ('PC-Doktor: Befund nicht aktualisiert: ' + $_.Exception.Message) }
    }
    $msg = ('Speicher-Analyse: {0} in {1} Dateien gemessen' -f (Format-VxBytes ([long]$sp.measuredBytes)), (Format-VxNumber ([double]$sp.files) 0))
    if ($sp.partial) { $msg += ' (Zeitlimit erreicht – Werte sind Mindestgrößen)' }
    Write-VxLog 'ok' $msg
    Set-VxProgress 1 'Fertig'
    return [ordered]@{ space = $sp; report = $rep }
}

# ------------------------------------------------------------------ "Bericht teilen"

# Names that must never appear in a shared report: account, computer, desktop user and profile folder.
function Get-VxDoctorSecrets($Raw = $null) {
    $ctx = $global:VxCtx
    $s = New-Object System.Collections.Generic.List[string]
    foreach ($v in @((Get-VxProp $Raw 'user'), (Get-VxProp $Raw 'computer'))) { if ($v) { $s.Add([string]$v) } }
    if ($ctx.Windows -and -not (Get-VxProp $Raw 'fixture')) {
        foreach ($v in @($env:COMPUTERNAME, $env:USERNAME, $env:USERDOMAIN)) { if ($v) { $s.Add([string]$v) } }
        try { $s.Add([IO.Path]::GetFileName(([string](Get-VxUserFolder 'profile')).TrimEnd('\'))) } catch { $null = $_ }
        $du = $ctx.DesktopUser
        if ($null -ne $du -and $du.name) { foreach ($p in ([string]$du.name).Split('\')) { if ($p) { $s.Add($p) } } }
    }
    # common words would wreck the text (a PC called "PC", a user called "Admin" stays)
    return @($s | Where-Object { $_.Length -ge 3 -and $_ -notmatch '^(?i)(admin|user|benutzer|windows|desktop|laptop|gaming)$' } | Select-Object -Unique)
}

# The desktop user's Downloads folder (Known Folder {374DE290-…}); tests: $VxCtx.DoctorDownloads.
function Get-VxDoctorDownloadsDir {
    $ctx = $global:VxCtx
    if ($ctx.ContainsKey('DoctorDownloads') -and $ctx.DoctorDownloads) { return [string]$ctx.DoctorDownloads }
    if (-not $ctx.Windows) { return [IO.Path]::Combine([string]$ctx.DataRoot, 'Downloads') }
    $prof = [string](Get-VxUserFolder 'profile')
    try {
        $v = Get-VxRealRegValue 'HKCU\Software\Microsoft\Windows\CurrentVersion\Explorer\User Shell Folders' '{374DE290-123F-4565-9164-39C4925E467B}'
        if ($v.exists -and $v.value) {
            $p = [regex]::Replace([string]$v.value, '%USERPROFILE%', $prof.Replace('$', '$$'), [Text.RegularExpressions.RegexOptions]::IgnoreCase)
            $p = Expand-VxUserPath $p
            if ($p -and [IO.Directory]::Exists($p)) { return $p }
        }
    } catch { $null = $_ }
    return [IO.Path]::Combine($prof, 'Downloads')
}

# Writes the report as the person at the desktop: VELOX runs elevated, so the file is staged in that
# user's own temp folder and copied by a process with the desktop Explorer's token (VxAi.ShellChild,
# core/Claude.ps1) - the file then belongs to the user. Falls back to a direct write (the file still
# inherits the Downloads folder's permissions). Returns @{ path; asUser }.
function Save-VxDoctorFileAsUser([string]$Text, [string]$Dir, [string]$Name) {
    $ctx = $global:VxCtx
    if (-not [IO.Directory]::Exists($Dir)) { [void][IO.Directory]::CreateDirectory($Dir) }
    $stem = [IO.Path]::GetFileNameWithoutExtension($Name); $ext = [IO.Path]::GetExtension($Name)
    $target = [IO.Path]::Combine($Dir, $Name)
    for ($i = 2; [IO.File]::Exists($target) -and $i -lt 100; $i++) { $target = [IO.Path]::Combine($Dir, ('{0} ({1}){2}' -f $stem, $i, $ext)) }
    $utf8 = New-Object System.Text.UTF8Encoding($false)
    $asUser = $false
    if ($ctx.Windows -and $ctx.Admin -and -not $ctx.Simulate) {
        $stage = $null
        try {
            if (Initialize-VxShellLauncher) {
                $tmp = [string](Get-VxUserFolder 'temp')
                if ($tmp -and [IO.Directory]::Exists($tmp)) {
                    $stage = [IO.Path]::Combine($tmp, ('velox-bericht-' + (New-VxRandomHex 4) + '.html'))
                    [IO.File]::WriteAllText($stage, $Text, $utf8)
                    $cmd = Get-VxSystemTool 'cmd.exe'
                    $line = (ConvertTo-VxArgument $cmd) + ' /d /c copy /y "' + $stage + '" "' + $target + '"'
                    $c = [VxAi.ShellChild]::Start($cmd, $line, $Dir, [string[]]@())
                    try {
                        if (-not $c.Wait(15000)) { $c.Kill() }
                    } finally { $c.Dispose() }
                    $asUser = [IO.File]::Exists($target)
                }
            }
        } catch {
            Write-VxFileLog 'warn' ('PC-Doktor: Bericht konnte nicht als angemeldeter Benutzer gespeichert werden: ' + $_.Exception.Message)
        } finally {
            if ($stage) { try { if ([IO.File]::Exists($stage)) { [IO.File]::Delete($stage) } } catch { $null = $_ } }
        }
    }
    if (-not [IO.File]::Exists($target)) { [IO.File]::WriteAllText($target, $Text, $utf8) }
    return @{ path = $target; asUser = $asUser }
}

function Invoke-VxDoctorExportJob($Params) {
    $ctx = $global:VxCtx
    $rep = Get-VxDoctorLast
    if ($null -eq $rep) {
        Write-VxLog 'info' 'Noch kein Befund – der PC-Doktor untersucht zuerst deinen PC.'
        $rep = Invoke-VxDoctorScanJob @{}
    }
    Set-VxProgress 0.6 'Erstelle den Bericht ...'
    $secrets = @(Get-VxDoctorSecrets (Get-VxDoctorFixture))
    $html = New-VxDoctorHtml $rep (Get-VxDoctorLastSpace) ([string]$ctx.Version) $secrets
    foreach ($s in $secrets) { if ($html.IndexOf($s, [StringComparison]::OrdinalIgnoreCase) -ge 0) { throw 'Der Bericht enthielt noch persönliche Daten und wurde nicht gespeichert.' } }
    Set-VxProgress 0.8 'Speichere im Download-Ordner ...'
    $dir = Get-VxDoctorDownloadsDir
    $name = 'VELOX-PC-Bericht-' + (Get-Date).ToString('yyyy-MM-dd') + '.html'
    $saved = Save-VxDoctorFileAsUser $html $dir $name
    $ctx.DoctorExport = [string]$saved.path
    Write-VxLog 'ok' ('Bericht gespeichert: ' + [IO.Path]::GetFileName($saved.path) + ' im Download-Ordner.')
    Set-VxProgress 1 'Fertig'
    return [ordered]@{ ok = $true; path = [string]$saved.path; fileName = [IO.Path]::GetFileName([string]$saved.path); folder = $dir; bytes = [Text.Encoding]::UTF8.GetByteCount($html); asUser = [bool]$saved.asUser }
}

# ------------------------------------------------------------------ open + API

function Get-VxDoctorOpenTargets {
    return @('ms-settings:windowsupdate', 'ms-settings:windowsdefender', 'ms-settings:appsfeatures', 'ms-settings:batterysaver', 'ms-settings:storagesense',
        'ms-settings:startupapps', 'ms-settings:recovery', 'ms-settings:about', 'devmgmt', 'uac', 'reliability', 'report', 'downloads')
}

# Opens a whitelisted target. Off Windows only logged.
function Invoke-VxDoctorOpen([string]$Target) {
    $ctx = $global:VxCtx
    if ((Get-VxDoctorOpenTargets) -notcontains $Target) { throw 'Dieses Ziel darf nicht geöffnet werden.' }
    $file = ''
    if ($Target -eq 'report') {
        $file = [string]$ctx.DoctorExport
        if (-not $file) { throw 'Es wurde noch kein Bericht gespeichert.' }
    }
    if (-not $ctx.Windows) { Write-VxLog 'info' ('[Testmodus] Würde öffnen: ' + $Target); return @{ ok = $true; simulated = $true } }
    $explorer = [IO.Path]::Combine([string]$env:SystemRoot, 'explorer.exe')
    switch ($Target) {
        'devmgmt' { Start-Process -FilePath (Get-VxSystemTool 'mmc.exe') -ArgumentList 'devmgmt.msc' }
        'uac' { Start-Process -FilePath (Get-VxSystemTool 'UserAccountControlSettings.exe') }
        'reliability' { Start-Process -FilePath (Get-VxSystemTool 'perfmon.exe') -ArgumentList '/rel' }
        'report' { if (-not [IO.File]::Exists($file)) { throw 'Der Bericht ist nicht mehr da.' }; Start-Process -FilePath $explorer -ArgumentList ('/select,"' + $file + '"') }
        'downloads' { Start-Process -FilePath $explorer -ArgumentList ('"' + (Get-VxDoctorDownloadsDir) + '"') }
        default { Start-Process -FilePath $Target }
    }
    return @{ ok = $true; simulated = $false }
}

# Routes of the PC-Doktor (called from core/Server.ps1). Returns $true when the path was handled.
function Invoke-VxDoctorApi($Context, [string]$Method, [string]$Path) {
    if ($Path -eq '/api/doctor/last') {
        if ($Method -ne 'GET') { Send-VxError $Context 405 'Methode nicht erlaubt.'; return $true }
        Send-VxJson $Context 200 ([ordered]@{ report = (Get-VxDoctorLast); space = (Get-VxDoctorLastSpace); export = [string]$global:VxCtx.DoctorExport })
        return $true
    }
    if ($Path -eq '/api/doctor/summary') {
        if ($Method -ne 'GET') { Send-VxError $Context 405 'Methode nicht erlaubt.'; return $true }
        Send-VxJson $Context 200 ([ordered]@{ summary = (Get-VxDoctorSummary) })
        return $true
    }
    if ($Path -eq '/api/doctor/fixplan') {
        if ($Method -ne 'GET') { Send-VxError $Context 405 'Methode nicht erlaubt.'; return $true }
        $rep = Get-VxDoctorLast
        if ($null -eq $rep) { Send-VxJson $Context 200 ([ordered]@{ fixplan = $null }); return $true }
        Send-VxJson $Context 200 ([ordered]@{ fixplan = (Get-VxDoctorFixPlan $rep) })
        return $true
    }
    if ($Path -eq '/api/doctor/open') {
        if ($Method -ne 'POST') { Send-VxError $Context 405 'Methode nicht erlaubt.'; return $true }
        $body = Read-VxBody $Context.Request
        $t = [string](Get-VxProp $body 'target')
        try { $r = Invoke-VxDoctorOpen $t } catch { Send-VxError $Context 400 ([string]$_.Exception.Message); return $true }
        Send-VxJson $Context 200 ([ordered]@{ ok = $true; simulated = [bool]$r.simulated })
        return $true
    }
    return $false
}
