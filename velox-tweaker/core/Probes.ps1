# VELOX - core/Probes.ps1
# VELOX 4 "Tempo": the building blocks of the fast scan (core/Scan.ps1 Invoke-VxScanJob).
#
#   * Probes        every slow read of the hardware profile is ONE small function (Get-VxProbe*) that returns a
#                   fragment of the profile as a plain hashtable (or $null when the read failed). The code of the
#                   old sequential scan was lifted unchanged, only the order and the thread differ.
#   * Probe pool    a few worker runspaces (PowerShell 5.1: plain runspaces, no ForEach-Object -Parallel) that load
#                   Common + System + Scan + Probes only, pull work items from a queue and write the results into a
#                   shared table. Every wait has a timeout and falls back to running the item in-process, so a
#                   broken pool can only make the scan as slow as before, never wrong.
#   * Hardware cache  slow-changing facts (CPU, GPU, RAM, board, disks, chassis, firmware) are stored in
#                   scan-cache-<mode>.json next to a fingerprint that is read from the registry in a few ms
#                   (SMBIOS table, Windows build, GPU driver, disk list, memory map, VELOX version). Another
#                   fingerprint = everything is read again. A repeat scan therefore only re-reads what can change.
#   * Prefetch      appx table, BCD and power-plan dump (each a process or a multi-second API call) start at the
#                   beginning of the scan on a worker; the System.ps1 readers wait for them (Wait-VxPrefetch).
#   * PS detect     the ~30 "detect" scripts of the catalog (Get-NetAdapter, Get-ScheduledTask ...) run in chunks on
#                   the pool, with memoised read-only cmdlets (the same Get-NetAdapter is asked once, not 13 times).
#   * Latency model (Testmodus on Linux only) tests/fixtures/perf/latency-*.json injects Start-Sleep into the
#                   simulated probes so the scheduling can be tested and timed without a Windows PC.
# Only function definitions.

# ------------------------------------------------------------------ latency model (simulate only)

# Loads a latency model: { costsMs: { "probe.cpu": 120, ... } } scaled by $Scale. Simulate only.
function Set-VxSimLatency([string]$File, [double]$Scale = 1.0) {
    $ctx = $global:VxCtx
    $doc = Read-VxJsonFile $File
    $m = @{}
    foreach ($p in @($doc.costsMs.PSObject.Properties)) { $m[[string]$p.Name] = [double]$p.Value }
    $ctx.SimLatency = @{ model = $m; scale = $Scale; file = $File }
}

function Clear-VxSimLatency { $global:VxCtx.SimLatency = $null }

# VELOX_SIM_LATENCY=<file> [VELOX_SIM_LATENCY_SCALE=<x>] (tests, perf harness). Never honoured on Windows.
function Initialize-VxSimLatencyFromEnv {
    $ctx = $global:VxCtx
    if ($ctx.Windows) { return }
    if ($null -ne (Get-VxProp $ctx 'SimLatency')) { return }
    $f = [string][Environment]::GetEnvironmentVariable('VELOX_SIM_LATENCY')
    if (-not $f -or -not [IO.File]::Exists($f)) { return }
    $s = 1.0
    $sx = [string][Environment]::GetEnvironmentVariable('VELOX_SIM_LATENCY_SCALE')
    if ($sx) { $d = 0.0; if ([double]::TryParse($sx, [Globalization.NumberStyles]::Float, [Globalization.CultureInfo]::InvariantCulture, [ref]$d) -and $d -gt 0) { $s = $d } }
    try { Set-VxSimLatency $f $s } catch { $null = $_ }
}

# Sleeps the modelled cost of $Key (milliseconds x scale). No model = no delay.
function Invoke-VxSimDelay([string]$Key) {
    $l = Get-VxProp $global:VxCtx 'SimLatency'
    if ($null -eq $l) { return }
    $ms = 0.0
    if ($l.model.ContainsKey($Key)) { $ms = [double]$l.model[$Key] * [double]$l.scale }
    if ($ms -ge 1) { Start-Sleep -Milliseconds ([int]$ms) }
}

# The modelled cost of the cmdlets a catalog "detect" script calls. Within a worker that memoises
# ($global:VxMemoOn) every cmdlet name is paid once; without it (sequential scan) every call is paid.
function Invoke-VxSimPsCost([string]$Src) {
    $l = Get-VxProp $global:VxCtx 'SimLatency'
    if ($null -eq $l) { return }
    $seen = @{}
    foreach ($m in [regex]::Matches($Src, '\b(?:Get|Test)-[A-Za-z]+')) {
        $n = $m.Value
        if ($seen.ContainsKey($n)) { continue }
        $seen[$n] = $true
        $key = 'ps.' + $n
        if (-not $l.model.ContainsKey($key)) { continue }
        if ($global:VxMemoOn) {
            if ($global:VxMemoSeen.ContainsKey($n)) { continue }
            $global:VxMemoSeen[$n] = $true
        }
        Invoke-VxSimDelay $key
    }
    Invoke-VxSimDelay 'ps.other'
}

# ------------------------------------------------------------------ native helpers (display + firmware, ONE compile)

# One Add-Type for both Win32 calls: on Windows PowerShell 5.1 every Add-Type starts csc.exe (0.5-1.5 s).
function Initialize-VxScanNative {
    if ('VeloxNative.ScanNative' -as [type]) { return }
    $src = @'
using System;
using System.Runtime.InteropServices;
namespace VeloxNative {
  public static class ScanNative {
    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
    public struct DEVMODE {
      [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 32)] public string dmDeviceName;
      public short dmSpecVersion; public short dmDriverVersion; public short dmSize; public short dmDriverExtra;
      public int dmFields; public int dmPositionX; public int dmPositionY; public int dmDisplayOrientation; public int dmDisplayFixedOutput;
      public short dmColor; public short dmDuplex; public short dmYResolution; public short dmTTOption; public short dmCollate;
      [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 32)] public string dmFormName;
      public short dmLogPixels; public int dmBitsPerPel; public int dmPelsWidth; public int dmPelsHeight;
      public int dmDisplayFlags; public int dmDisplayFrequency;
      public int dmICMMethod; public int dmICMIntent; public int dmMediaType; public int dmDitherType;
      public int dmReserved1; public int dmReserved2; public int dmPanningWidth; public int dmPanningHeight;
    }
    [DllImport("user32.dll", CharSet = CharSet.Unicode)]
    public static extern bool EnumDisplaySettings(string deviceName, int modeNum, ref DEVMODE devMode);
    [DllImport("kernel32.dll", SetLastError = true)]
    static extern bool GetFirmwareType(out int firmwareType);
    public static int[] Display() {
      DEVMODE cur = new DEVMODE(); cur.dmSize = (short)Marshal.SizeOf(typeof(DEVMODE));
      if (!EnumDisplaySettings(null, -1, ref cur)) return null;
      int max = cur.dmDisplayFrequency;
      for (int i = 0; i < 2000; i++) {
        DEVMODE m = new DEVMODE(); m.dmSize = (short)Marshal.SizeOf(typeof(DEVMODE));
        if (!EnumDisplaySettings(null, i, ref m)) break;
        if (m.dmPelsWidth == cur.dmPelsWidth && m.dmPelsHeight == cur.dmPelsHeight && m.dmDisplayFrequency > max) max = m.dmDisplayFrequency;
      }
      return new int[] { cur.dmPelsWidth, cur.dmPelsHeight, cur.dmDisplayFrequency, max };
    }
    public static int Firmware() {
      int t;
      if (!GetFirmwareType(out t)) return 0;
      return t;
    }
  }
}
'@
    try { Add-Type -TypeDefinition $src -Language CSharp -ErrorAction Stop }
    catch { if (-not ('VeloxNative.ScanNative' -as [type])) { throw } }
}

# ------------------------------------------------------------------ real probes (lifted from the old Get-VxRealProfile)
# Each returns a hashtable of profile fields (keys starting with "_" are raw input for Merge-VxProbeFragment)
# or $null when the read failed. They write nothing and never throw.

function Get-VxProbeOs {
    $r = @{}
    $osObj = $null
    try {
        $osObj = @(Get-VxCim 'Win32_OperatingSystem')[0]
        $cv = 'HKLM\SOFTWARE\Microsoft\Windows NT\CurrentVersion'
        $build = [int]$osObj.BuildNumber
        $dv = (Get-VxRealRegValue $cv 'DisplayVersion').value
        if (-not $dv) { $dv = (Get-VxRealRegValue $cv 'ReleaseId').value }
        $edition = [string](Get-VxRealRegValue $cv 'EditionID').value
        $caption = ([string]$osObj.Caption) -replace '^Microsoft\s+', ''
        # Windows 11 still reports "Windows 10" in some places
        if ($build -ge 22000) { $caption = $caption -replace 'Windows 10', 'Windows 11' }
        $r.os = [ordered]@{ caption = $caption.Trim(); build = $build; displayVersion = [string]$dv; isWin11 = ($build -ge 22000); edition = $edition }
    } catch {
        Write-VxLog 'warn' ('Windows-Version nicht lesbar: ' + $_.Exception.Message)
        $b = [int]$global:VxCtx.Build
        $r.os = [ordered]@{ caption = 'Windows'; build = $b; displayVersion = ''; isWin11 = ($b -ge 22000); edition = '' }
    }
    try {
        if ($null -ne $osObj -and $osObj.LastBootUpTime) {
            $r.uptimeHours = [math]::Round(((Get-Date) - [datetime]$osObj.LastBootUpTime).TotalHours, 1)
        }
    } catch { $null = $_ }
    return $r
}

function Get-VxProbeCpu {
    try {
        $cpus = @(Get-VxCim 'Win32_Processor')
        $c0 = $cpus[0]
        $man = ([string]$c0.Manufacturer).ToLowerInvariant()
        $vendor = 'unknown'
        if ($man -match 'intel') { $vendor = 'intel' } elseif ($man -match 'amd') { $vendor = 'amd' }
        $cores = 0; $threads = 0
        foreach ($c in $cpus) { $cores += [int]$c.NumberOfCores; $threads += [int]$c.NumberOfLogicalProcessors }
        return @{ cpu = [ordered]@{ name = ([string]$c0.Name).Trim(); vendor = $vendor; cores = $cores; threads = $threads; maxMHz = [int]$c0.MaxClockSpeed } }
    } catch { Write-VxLog 'warn' ('Prozessor nicht lesbar: ' + $_.Exception.Message); return $null }
}

function Get-VxProbeGpu {
    try {
        # exact VRAM from the display class keys (Win32_VideoController.AdapterRAM caps at 4 GB)
        $vramByName = @{}
        $classKey = 'HKLM\SYSTEM\ControlSet001\Control\Class\{4d36e968-e325-11ce-bfc1-08002be10318}'
        foreach ($sk in @(Get-VxRealRegSubKeys $classKey)) {
            if ($sk -notmatch '^\d{4}$') { continue }
            try {
                $k = $classKey + '\' + $sk
                $desc = (Get-VxRealRegValue $k 'DriverDesc').value
                $q = Get-VxRealRegValue $k 'HardwareInformation.qwMemorySize'
                if ($desc -and $q.exists) {
                    $bytes = [double]$q.value
                    if ($q.kind -eq 'Binary') { $bytes = [double][BitConverter]::ToUInt64((ConvertFrom-VxHex $q.value), 0) }
                    $vramByName[[string]$desc] = $bytes
                }
            } catch { $null = $_ }
        }
        $list = @()
        foreach ($g in @(Get-VxCim 'Win32_VideoController')) {
            $name = ([string]$g.Name).Trim()
            if ($name -match 'Microsoft Basic|Remote Display|Parsec|Virtual Display|Meta Virtual|IddSampleDriver') { continue }
            $vram = 0
            if ($vramByName.ContainsKey($name)) { $vram = $vramByName[$name] } elseif ($g.AdapterRAM) { $vram = [double]$g.AdapterRAM }
            $list += [ordered]@{ name = $name; vendor = (Get-VxGpuVendor ($name + ' ' + [string]$g.PNPDeviceID)); vramGB = [math]::Round($vram / 1GB, 1); driver = [string]$g.DriverVersion }
        }
        return @{ gpus = $list }
    } catch { Write-VxLog 'warn' ('Grafikkarte nicht lesbar: ' + $_.Exception.Message); return $null }
}

function Get-VxProbeRam {
    try {
        $mods = @(Get-VxCim 'Win32_PhysicalMemory')
        $total = [double]0; $speed = 0; $conf = 0; $type = 'unknown'
        $rows = @()
        foreach ($m in $mods) {
            $total += [double]$m.Capacity
            if ([int]$m.Speed -gt $speed) { $speed = [int]$m.Speed }
            $cs = 0
            if ($m.PSObject.Properties['ConfiguredClockSpeed']) { $cs = [int]$m.ConfiguredClockSpeed }
            if ($cs -gt $conf) { $conf = $cs }
            $smt = 0
            if ($m.PSObject.Properties['SMBIOSMemoryType']) { $smt = [int]$m.SMBIOSMemoryType }
            switch ($smt) { 20 { $type = 'DDR' } 21 { $type = 'DDR2' } 24 { $type = 'DDR3' } 26 { $type = 'DDR4' } 34 { $type = 'DDR5' } 30 { $type = 'LPDDR4' } 35 { $type = 'LPDDR5' } }
            # raw input of the XMP / EXPO heuristic (core/Bios.ps1 ConvertTo-VxRamModules), evaluated by Merge
            $row = @{ Capacity = [double]$m.Capacity; Speed = [int]$m.Speed; ConfiguredClockSpeed = $cs; SMBIOSMemoryType = $smt }
            foreach ($n in @('DeviceLocator', 'BankLabel', 'PartNumber', 'Manufacturer')) { if ($m.PSObject.Properties[$n]) { $row[$n] = [string]$m.$n } }
            $rows += $row
        }
        if ($conf -eq 0) { $conf = $speed }
        return @{ ram = [ordered]@{ totalGB = [math]::Round($total / 1GB); type = $type; speedMHz = $speed; configuredMHz = $conf; modules = $mods.Count }; _ramRows = $rows }
    } catch { Write-VxLog 'warn' ('Arbeitsspeicher nicht lesbar: ' + $_.Exception.Message); return $null }
}

# mainboard + BIOS version (Übersicht, BIOS page): the raw strings, Merge derives vendor and model
function Get-VxProbeBoard {
    try {
        $bb = @(Get-VxCim 'Win32_BaseBoard')[0]
        $bi = @(Get-VxCim 'Win32_BIOS')[0]
        $csys = $null
        try { $csys = @(Get-VxCim 'Win32_ComputerSystem')[0] } catch { $null = $_ }
        $bdate = $null
        if ($bi.ReleaseDate) { $bdate = ([datetime]$bi.ReleaseDate).ToString('yyyy-MM-dd') }
        $raw = @{ bbManufacturer = [string]$bb.Manufacturer; bbProduct = [string]$bb.Product; biVersion = ([string]$bi.SMBIOSBIOSVersion).Trim(); biDate = $bdate; hasSystem = ($null -ne $csys); csManufacturer = ''; csModel = '' }
        if ($null -ne $csys) { $raw.csManufacturer = [string]$csys.Manufacturer; $raw.csModel = [string]$csys.Model }
        return @{ _board = $raw }
    } catch { Write-VxLog 'warn' ('Mainboard nicht lesbar: ' + $_.Exception.Message); return $null }
}

# UEFI or legacy BIOS (one Win32 call; the compile of ScanNative is the slow part)
function Get-VxProbeFirmware {
    $fw = $null
    try {
        Initialize-VxScanNative
        $t = [VeloxNative.ScanNative]::Firmware()
        if ($t -eq 2) { $fw = 'uefi' } elseif ($t -eq 1) { $fw = 'legacy' }
    } catch { $null = $_ }
    return @{ firmware = $fw }
}

function Get-VxProbeDisks {
    try {
        $ns = 'root/Microsoft/Windows/Storage'
        $disks = @()
        $byNumber = @{}
        foreach ($d in @(Get-VxCim 'MSFT_PhysicalDisk' $ns)) {
            $media = 'unknown'
            switch ([int]$d.MediaType) { 3 { $media = 'hdd' } 4 { $media = 'ssd' } }
            $bus = 'other'
            switch ([int]$d.BusType) { 17 { $bus = 'nvme' } 11 { $bus = 'sata' } 7 { $bus = 'usb' } 8 { $bus = 'raid' } 10 { $bus = 'sas' } 3 { $bus = 'ata' } 12 { $bus = 'sd' } 15 { $bus = 'virtual' } }
            if ($bus -eq 'nvme' -and $media -eq 'unknown') { $media = 'ssd' }
            $o = [ordered]@{ model = ([string]$d.FriendlyName).Trim(); media = $media; bus = $bus; sizeGB = [math]::Round([double]$d.Size / 1e9) }
            $disks += $o
            $byNumber[[string]$d.DeviceId] = $o
        }
        $systemDisk = 'unknown'
        try {
            $sysLetter = ([string]$env:SystemDrive).TrimEnd(':')
            if (-not $sysLetter) { $sysLetter = 'C' }
            $part = @(Get-VxCim 'MSFT_Partition' $ns | Where-Object { [string]$_.DriveLetter -eq $sysLetter })
            if ($part.Count -gt 0) {
                $num = [string]$part[0].DiskNumber
                if ($byNumber.ContainsKey($num)) { $systemDisk = $byNumber[$num].media }
            }
            if ($systemDisk -eq 'unknown' -and $disks.Count -eq 1) { $systemDisk = $disks[0].media }
        } catch { Write-VxLog 'warn' ('Laufwerke nicht lesbar: ' + $_.Exception.Message) }
        return @{ disks = $disks; systemDisk = $systemDisk }
    } catch { Write-VxLog 'warn' ('Laufwerke nicht lesbar: ' + $_.Exception.Message); return $null }
}

function Get-VxProbeChassis {
    try {
        $bat = @()
        try { $bat = @(Get-VxCim 'Win32_Battery') } catch { $null = $_ }
        $chassis = @()
        foreach ($e in @(Get-VxCim 'Win32_SystemEnclosure')) { $chassis += @($e.ChassisTypes) }
        $ff = Get-VxFormFactor $chassis @($bat | ForEach-Object { @{ name = [string]$_.Name; deviceId = [string]$_.DeviceID; chemistry = [int]$_.Chemistry } })
        return @{ formFactor = $ff.formFactor; battery = $ff.battery }
    } catch { Write-VxLog 'warn' ('Gehäusetyp nicht lesbar: ' + $_.Exception.Message); return $null }
}

function Get-VxProbeDisplay {
    $d = $null
    try { Initialize-VxScanNative; $r = [VeloxNative.ScanNative]::Display(); if ($null -ne $r -and [int]$r[2] -ge 24) { $d = [ordered]@{ width = $r[0]; height = $r[1]; currentHz = $r[2]; maxHz = $r[3] } } } catch { Write-VxLog 'warn' ('Bildschirm über user32 nicht lesbar: ' + $_.Exception.Message) }
    if ($null -eq $d) {
        try {
            $vc = @(Get-VxCim 'Win32_VideoController' | Where-Object { $_.CurrentRefreshRate })[0]
            if ($vc -and [int]$vc.CurrentRefreshRate -ge 24) { $d = [ordered]@{ width = [int]$vc.CurrentHorizontalResolution; height = [int]$vc.CurrentVerticalResolution; currentHz = [int]$vc.CurrentRefreshRate; maxHz = [int]$vc.MaxRefreshRate } }
        } catch { $null = $_ }
    }
    return @{ display = $d }
}

function Get-VxProbePower {
    try {
        $ap = Get-VxActivePlan
        return @{ power = [ordered]@{ activePlan = $ap.guid; name = $ap.name } }
    } catch { Write-VxLog 'warn' ('Energieplan nicht lesbar: ' + $_.Exception.Message); return $null }
}

# VBS / HVCI (Win32_DeviceGuard)
function Get-VxProbeDeviceGuard {
    $r = @{ vbs = $null; hvci = $null }
    try {
        $dg = @(Get-VxCim 'Win32_DeviceGuard' 'root/Microsoft/Windows/DeviceGuard')[0]
        if ($dg) {
            $r.vbs = ([int]$dg.VirtualizationBasedSecurityStatus -eq 2)
            $r.hvci = (@($dg.SecurityServicesRunning) -contains 2) -or (@($dg.SecurityServicesRunning) -contains [uint32]2)
        }
    } catch { $null = $_ }
    return @{ _security = $r }
}

# Defender real-time protection. The CIM class is what Get-MpComputerStatus reads, minus the 1-2 s module load.
function Get-VxProbeDefender {
    $v = $null
    try {
        $mp = @(Get-VxCim 'MSFT_MpComputerStatus' 'root/Microsoft/Windows/Defender')[0]
        if ($null -ne $mp -and $null -ne $mp.RealTimeProtectionEnabled) { $v = [bool]$mp.RealTimeProtectionEnabled }
    } catch { $null = $_ }
    if ($null -eq $v) {
        try {
            if (Get-Command -Name 'Get-MpComputerStatus' -ErrorAction SilentlyContinue) {
                $mp = Get-MpComputerStatus -ErrorAction Stop
                $v = [bool]$mp.RealTimeProtectionEnabled
            }
        } catch { $null = $_ }
    }
    return @{ _security = @{ defenderRealtime = $v } }
}

function Get-VxProbeNetwork {
    try {
        $nets = @()
        foreach ($a in @(Get-VxCim 'MSFT_NetAdapter' 'root/StandardCimv2')) {
            if (-not $a.ConnectorPresent) { continue }
            if ([int]$a.MediaConnectState -ne 1) { continue }
            $type = $null
            switch ([int]$a.NdisPhysicalMedium) { 14 { $type = 'ethernet' } 9 { $type = 'wifi' } 0 { $type = 'ethernet' } }
            if (-not $type) { continue }
            $speed = 0
            if ($a.Speed) { $speed = [math]::Round([double]$a.Speed / 1e6) }
            $nets += [ordered]@{ name = [string]$a.Name; type = $type; linkMbps = $speed }
        }
        return @{ network = $nets }
    } catch { Write-VxLog 'warn' ('Netzwerk nicht lesbar: ' + $_.Exception.Message); return $null }
}

function Get-VxProbeTemp {
    try {
        $tmp = @((Get-VxUserFolder 'temp'), [IO.Path]::Combine([string]$env:SystemRoot, 'Temp'))
        return @{ tempMB = (Get-VxQuickFolderMB $tmp) }
    } catch { return $null }
}

# ------------------------------------------------------------------ simulated probes (Linux tests, no real PC)

function Get-VxSimProbe([string]$Id) {
    Invoke-VxSimDelay ('probe.' + $Id)
    $ctx = $global:VxCtx
    $s = Get-VxSimProfile $ctx.SimProfile
    switch ($Id) {
        'os' { return @{ os = $s.os; uptimeHours = $s.uptimeHours } }
        'cpu' { return @{ cpu = $s.cpu } }
        'gpu' { return @{ gpus = $s.gpus } }
        'ram' { return @{ ram = $s.ram } }
        'board' { return @{ _simBoard = $true } }
        'firmware' { return @{ firmware = $null } }
        'disks' { return @{ disks = $s.disks; systemDisk = $s.systemDisk } }
        'chassis' { return @{ formFactor = $s.formFactor; battery = $s.battery } }
        'deviceguard' { return @{ _security = @{ vbs = $s.security.vbs; hvci = $s.security.hvci } } }
        'defender' { return @{ _security = @{ defenderRealtime = $s.security.defenderRealtime } } }
        'display' { return @{ display = $s.display } }
        'power' { try { $ap = Get-VxActivePlan; return @{ power = [ordered]@{ activePlan = $ap.guid; name = $ap.name } } } catch { return $null } }
        'network' { return @{ network = $s.network } }
        'temp' { return @{ tempMB = $s.tempMB } }
    }
    return $null
}

# ------------------------------------------------------------------ probe table

# id, group (hw = cached with the fingerprint, live = read on every scan), order (smaller = needed earlier)
function Get-VxProbeDefs {
    return @(
        @{ id = 'os'; group = 'live'; stage = 'hardware' }
        @{ id = 'cpu'; group = 'hw'; stage = 'hardware' }
        @{ id = 'gpu'; group = 'hw'; stage = 'hardware' }
        @{ id = 'ram'; group = 'hw'; stage = 'hardware' }
        @{ id = 'board'; group = 'hw'; stage = 'hardware' }
        @{ id = 'disks'; group = 'hw'; stage = 'hardware' }
        @{ id = 'chassis'; group = 'hw'; stage = 'hardware' }
        @{ id = 'firmware'; group = 'hw'; stage = 'details' }
        @{ id = 'deviceguard'; group = 'live'; stage = 'details' }
        @{ id = 'network'; group = 'live'; stage = 'details' }
        @{ id = 'display'; group = 'live'; stage = 'details' }
        @{ id = 'defender'; group = 'live'; stage = 'details' }
        @{ id = 'temp'; group = 'live'; stage = 'details' }
    )
}

# The fragment of one probe: real on Windows, modelled elsewhere.
function Get-VxProbeData([string]$Id) {
    if (-not $global:VxCtx.Windows) { return (Get-VxSimProbe $Id) }
    switch ($Id) {
        'os' { return (Get-VxProbeOs) }
        'cpu' { return (Get-VxProbeCpu) }
        'gpu' { return (Get-VxProbeGpu) }
        'ram' { return (Get-VxProbeRam) }
        'board' { return (Get-VxProbeBoard) }
        'firmware' { return (Get-VxProbeFirmware) }
        'disks' { return (Get-VxProbeDisks) }
        'chassis' { return (Get-VxProbeChassis) }
        'deviceguard' { return (Get-VxProbeDeviceGuard) }
        'defender' { return (Get-VxProbeDefender) }
        'display' { return (Get-VxProbeDisplay) }
        'power' { return (Get-VxProbePower) }
        'network' { return (Get-VxProbeNetwork) }
        'temp' { return (Get-VxProbeTemp) }
    }
    return $null
}

# ------------------------------------------------------------------ merging fragments into the profile

# A deep copy of hashtables / ordered dictionaries / arrays / scalars (so a partial result never changes under the reader).
function Copy-VxDeep($Value) {
    if ($null -eq $Value) { return $null }
    if ($Value -is [string] -or $Value -is [ValueType]) { return $Value }
    if ($Value -is [System.Collections.IDictionary]) {
        $c = $null
        if ($Value -is [System.Collections.Specialized.OrderedDictionary]) { $c = [ordered]@{} } else { $c = @{} }
        foreach ($k in @($Value.Keys)) { $c[$k] = Copy-VxDeep $Value[$k] }
        return $c
    }
    if ($Value -is [System.Collections.IEnumerable]) {
        $list = New-Object System.Collections.ArrayList
        foreach ($x in $Value) { [void]$list.Add((Copy-VxDeep $x)) }
        return , ($list.ToArray())
    }
    return $Value
}

function New-VxProfileBase {
    return [ordered]@{
        os = $null; cpu = $null; gpus = @(); ram = $null; disks = @(); systemDisk = 'unknown'; systemDriveFreeGB = $null
        formFactor = 'desktop'; battery = $false; display = $null; power = $null; security = $null; gaming = $null; board = $null
        network = @(); startupCount = $null; uptimeHours = $null; tempMB = $null; foreignCount = $null
    }
}

# Sets the fields of one probe's fragment (Data) into the profile P. Order-dependent pieces (RAM profile needs ram,
# the firmware needs board) are handled here, so the caller only has to merge in the order of Get-VxProbeDefs.
function Merge-VxProbeFragment($P, [string]$Id, $Data) {
    if ($null -eq $Data) { return }
    switch ($Id) {
        'ram' {
            $P['ram'] = Copy-VxDeep $Data.ram
            if ($Data.ContainsKey('_ramRows')) {
                try {
                    $rp = Get-VxRamProfileInfo @(ConvertTo-VxRamModules $Data._ramRows)
                    $P['ram']['profile'] = $rp.profile
                    $P['ram']['profileConfidence'] = $rp.confidence
                } catch { $null = $_ }
            }
        }
        'board' {
            if ($Data.ContainsKey('_simBoard')) {
                # board, BIOS and RAM profile of the fixture PC the BIOS page shows (tests/fixtures/bios)
                try { Set-VxProfileBoard $P (Get-VxBiosFacts -NoGames) } catch { $null = $_ }
            } elseif ($Data.ContainsKey('_board')) {
                $b = $Data._board
                $vendor = Get-VxBoardVendor ([string]$b.bbManufacturer)
                $vraw = [string]$b.bbManufacturer
                if ($vendor -eq 'generic' -and $b.hasSystem) {
                    $vendor = Get-VxBoardVendor ([string]$b.csManufacturer)
                    if (-not $vraw -or $vraw -match '(?i)default string|to be filled') { $vraw = [string]$b.csManufacturer }
                }
                $model = ([string]$b.bbProduct).Trim()
                if ((-not $model -or $model -match '(?i)^(base board|default string|to be filled.*|not applicable)$') -and $b.hasSystem) { $model = ([string]$b.csModel).Trim() }
                $P['board'] = [ordered]@{ vendor = $vendor; vendorName = (Get-VxBoardVendorName $vendor $vraw); model = $model; biosVersion = [string]$b.biVersion; biosDate = $b.biDate; firmware = $null }
            }
        }
        'firmware' {
            # only a value that was read: the simulated board (Set-VxProfileBoard) already carries its own
            if ($P['board'] -is [System.Collections.IDictionary] -and $null -ne $Data.firmware) { $P['board']['firmware'] = $Data.firmware }
        }
        { $_ -eq 'deviceguard' -or $_ -eq 'defender' } {
            $sec = $P['security']
            if ($null -eq $sec) { $sec = [ordered]@{ vbs = $null; hvci = $null; defenderRealtime = $null } }
            foreach ($k in @($Data._security.Keys)) { $sec[$k] = $Data._security[$k] }
            $P['security'] = $sec
        }
        default {
            foreach ($k in @($Data.Keys)) { if (-not ([string]$k).StartsWith('_')) { $P[[string]$k] = Copy-VxDeep $Data[$k] } }
        }
    }
}

# ------------------------------------------------------------------ hardware cache

# bump when the shape of a cached fragment changes
function Get-VxScanCacheVersion { return 3 }

function Get-VxScanCacheFile { return (Get-VxDataPath ('scan-cache-' + (Get-VxModeTag) + '.json')) }

# Short fingerprint of the things the cached hardware facts depend on. Registry only (a few ms), $null = unknown (no cache).
function Get-VxHwFingerprint {
    $ctx = $global:VxCtx
    $parts = New-Object System.Collections.Generic.List[string]
    $parts.Add('v' + [string](Get-VxScanCacheVersion))
    $parts.Add([string]$ctx.Version)
    if (-not $ctx.Windows) {
        $parts.Add('sim'); $parts.Add([string]$ctx.SimProfile); $parts.Add([string](Get-VxProp $ctx 'SimHwEpoch' 0))
        return (Get-VxShortHash ($parts -join '|'))
    }
    try {
        $cv = 'HKLM\SOFTWARE\Microsoft\Windows NT\CurrentVersion'
        foreach ($n in @('CurrentBuildNumber', 'UBR', 'DisplayVersion', 'EditionID')) { $parts.Add([string](Get-VxRealRegValue $cv $n).value) }
        # the SMBIOS table: BIOS version, board, memory modules with their CONFIGURED speed (XMP / EXPO), chassis, CPU
        $sm = Get-VxRealRegValue 'HKLM\SYSTEM\CurrentControlSet\Services\mssmbios\Data' 'SMBiosData'
        $parts.Add($(if ($sm.exists) { Get-VxShortHash ([string]$sm.value) } else { 'nosmbios' }))
        $bios = 'HKLM\HARDWARE\DESCRIPTION\System\BIOS'
        foreach ($n in @('BIOSVersion', 'BIOSReleaseDate', 'SystemManufacturer', 'SystemProductName', 'BaseBoardProduct')) { $parts.Add([string](Get-VxRealRegValue $bios $n).value) }
        $parts.Add([string](Get-VxRealRegValue 'HKLM\HARDWARE\DESCRIPTION\System\CentralProcessor\0' 'ProcessorNameString').value)
        # graphics: adapter name + driver version (a new driver changes the GPU text)
        $classKey = 'HKLM\SYSTEM\ControlSet001\Control\Class\{4d36e968-e325-11ce-bfc1-08002be10318}'
        foreach ($sk in @(Get-VxRealRegSubKeys $classKey)) {
            if ($sk -notmatch '^\d{4}$') { continue }
            $k = $classKey + '\' + $sk
            $parts.Add(([string](Get-VxRealRegValue $k 'DriverDesc').value) + '/' + ([string](Get-VxRealRegValue $k 'DriverVersion').value))
        }
        # disks: the device list of the disk class driver
        $de = 'HKLM\SYSTEM\CurrentControlSet\Services\disk\Enum'
        foreach ($n in @(Get-VxRealRegValueNames $de | Sort-Object)) { $parts.Add($n + '=' + [string](Get-VxRealRegValue $de $n).value) }
        # installed memory map
        $pm = Get-VxRealRegValue 'HKLM\HARDWARE\RESOURCEMAP\System Resources\Physical Memory' '.Translated'
        $parts.Add($(if ($pm.exists) { Get-VxShortHash ([string]$pm.value) } else { 'nomem' }))
    } catch { return $null }
    return (Get-VxShortHash ($parts -join '|'))
}

# The cached fragments { id -> fragment } when the file is valid for $Fingerprint, else $null.
function Read-VxScanCache([string]$Fingerprint, [int]$MaxAgeDays = 30) {
    if (-not $Fingerprint) { return $null }
    $f = Get-VxScanCacheFile
    if (-not [IO.File]::Exists($f)) { return $null }
    try {
        $doc = ConvertTo-VxHashtable (Read-VxJsonFile $f)
        if (-not ($doc -is [hashtable])) { return $null }
        if ([int](Get-VxProp $doc 'version' 0) -ne (Get-VxScanCacheVersion)) { return $null }
        if ([string](Get-VxProp $doc 'fingerprint') -ne $Fingerprint) { return $null }
        $at = [datetime]::MinValue
        if (-not [datetime]::TryParse([string](Get-VxProp $doc 'savedAt'), [Globalization.CultureInfo]::InvariantCulture, [Globalization.DateTimeStyles]::None, [ref]$at)) { return $null }
        if (((Get-Date) - $at).TotalDays -gt $MaxAgeDays) { return $null }
        $p = Get-VxProp $doc 'probes'
        if (-not ($p -is [hashtable])) { return $null }
        return $p
    } catch { return $null }
}

function Write-VxScanCache([string]$Fingerprint, $Probes) {
    if (-not $Fingerprint) { return }
    try {
        Write-VxJsonFile -Path (Get-VxScanCacheFile) -InputObject ([ordered]@{ version = (Get-VxScanCacheVersion); fingerprint = $Fingerprint; savedAt = (Get-VxNowIso); probes = $Probes })
    } catch { Write-VxFileLog 'warn' ('Scan-Zwischenspeicher nicht geschrieben: ' + $_.Exception.Message) }
}

function Clear-VxScanCache {
    $f = Get-VxScanCacheFile
    try { if ([IO.File]::Exists($f)) { [IO.File]::Delete($f) } } catch { $null = $_ }
}

# ------------------------------------------------------------------ prefetch (slow shared readers)

# The work of one prefetch key (runs on a worker, or inline in the sequential scan).
function Invoke-VxPrefetchItem([string]$Key) {
    $ctx = $global:VxCtx
    if (-not $ctx.Windows) { Invoke-VxSimDelay ('prefetch.' + $Key); return $true }
    switch ($Key) {
        'appx' { $null = Get-VxRealAppxTable }
        'bcd' { try { $null = Get-VxRealBcdValues } catch { $null = $_ } }
        'power' {
            try {
                $g = [string](Get-VxActivePlan).guid
                if ($g) { $null = Get-VxPowerDump $g }
                $null = Get-VxRealPlanTable
            } catch { $null = $_ }
        }
    }
    return $true
}

# ------------------------------------------------------------------ memoised read-only cmdlets (inside the workers)

# name -> module. The module-qualified call bypasses the memo function itself; when the guess is wrong the memo
# removes itself and the plain name runs, so a wrong entry can never make a detection fail.
function Get-VxMemoCmdlets {
    return @{
        'Get-NetAdapter' = 'NetAdapter'; 'Get-NetAdapterAdvancedProperty' = 'NetAdapter'; 'Get-NetAdapterBinding' = 'NetAdapter'
        'Get-ScheduledTask' = 'ScheduledTasks'; 'Get-DnsClientServerAddress' = 'DnsClient'; 'Get-MMAgent' = 'MMAgent'
    }
}

# Defines global memo functions for $Map (name -> module) in THIS runspace. $global:VxMemo is the cache; it lives as long
# as the worker. A call with pipeline input, or one that throws, is never cached.
function Initialize-VxDetectMemo($Map = $null) {
    if ($null -eq $Map) { $Map = Get-VxMemoCmdlets }
    $global:VxMemo = @{}
    $global:VxMemoOn = $true
    $global:VxMemoSeen = @{}
    $global:VxMemoHits = 0
    $body = @'
if ($MyInvocation.ExpectingInput) { return ($input | & '__MOD__\__NAME__' @args) }
$k = '__NAME__|' + (($args | ForEach-Object { [string]$_ }) -join ' ')
if ($global:VxMemo.ContainsKey($k)) { $global:VxMemoHits = $global:VxMemoHits + 1; return $global:VxMemo[$k] }
$r = $null
try { $r = @(& '__MOD__\__NAME__' @args) }
catch [System.Management.Automation.CommandNotFoundException] {
    Remove-Item -Path 'function:__NAME__' -ErrorAction SilentlyContinue
    return (& '__NAME__' @args)
}
$global:VxMemo[$k] = $r
return $r
'@
    foreach ($n in @($Map.Keys)) {
        $src = $body.Replace('__MOD__', [string]$Map[$n]).Replace('__NAME__', [string]$n)
        Set-Item -Path ('function:global:' + $n) -Value ([scriptblock]::Create($src))
    }
}

function Clear-VxDetectMemo($Map = $null) {
    if ($null -eq $Map) { $Map = Get-VxMemoCmdlets }
    foreach ($n in @($Map.Keys)) { Remove-Item -Path ('function:' + $n) -ErrorAction SilentlyContinue }
    $global:VxMemoOn = $false
}

# ------------------------------------------------------------------ PS detect chunks

# The detect scripts of the catalog: @( @{ key = "<tweak id>#<action index>"; src = <script>; tweakId } ) for every tweak
# whose "when" holds on this PC (non-live part) and whose script may run for this user (same guards as Get-VxPsState).
function Get-VxPsDetectItems($VxProfile) {
    $ctx = $global:VxCtx
    $items = New-Object System.Collections.ArrayList
    foreach ($t in @($ctx.Catalog.tweaks)) {
        if ((Get-VxTweakKind $t) -eq 'action') { continue }
        $idx = -1
        $hasPs = $false
        foreach ($a in @($t.actions)) { if ([string](Get-VxProp $a 'type') -eq 'ps') { $hasPs = $true; break } }
        if (-not $hasPs) { continue }
        if (-not (Test-VxWhen $t $VxProfile $false).ok) { continue }
        foreach ($a in @($t.actions)) {
            $idx++
            if ([string](Get-VxProp $a 'type') -ne 'ps') { continue }
            $src = [string](Get-VxProp $a 'detect')
            if ([string]::IsNullOrWhiteSpace($src)) { continue }
            if ($null -ne $ctx.DesktopUser -and (Test-VxPerUserScript $src)) { continue }
            [void]$items.Add(@{ key = (Get-VxPsKey $t $idx); src = $src; tweakId = [string]$t.id })
        }
    }
    return $items.ToArray()
}

# Splits detect items into work units: scripts that call the same expensive cmdlet family stay together (so the memo
# answers them), big families are cut into chunks of at most $Max scripts so two workers can share them.
function Split-VxPsDetectChunks($Items, [int]$Max = 6) {
    $groups = [ordered]@{}
    foreach ($it in @($Items)) {
        $g = 'misc'
        $s = [string]$it.src
        if ($s -match 'Get-NetAdapter|Get-DnsClientServerAddress|Get-NetOffloadGlobalSetting|Get-NetTCPSetting|Get-NetTeredoConfiguration') { $g = 'net' }
        elseif ($s -match 'Get-ScheduledTask') { $g = 'tasks' }
        if (-not $groups.Contains($g)) { $groups[$g] = New-Object System.Collections.ArrayList }
        [void]$groups[$g].Add($it)
    }
    $chunks = New-Object System.Collections.ArrayList
    foreach ($g in @($groups.Keys)) {
        $list = @($groups[$g])
        for ($i = 0; $i -lt $list.Count; $i += $Max) {
            $end = [math]::Min($i + $Max, $list.Count) - 1
            [void]$chunks.Add(@{ group = [string]$g; items = @($list[$i..$end]) })
        }
    }
    return $chunks.ToArray()
}

# Runs detect scripts: the result per key is a state string ('applied' | 'default' | 'unknown') or @{ error = <message> }.
# Same mapping as Get-VxPsState (the last pipeline value decides).
function Invoke-VxDetectChunk($Items) {
    $ctx = $global:VxCtx
    $out = @{}
    foreach ($it in @($Items)) {
        $key = [string]$it.key
        if ($global:VxProbeCtl -and $global:VxProbeCtl.cancel) { break }
        try {
            if (-not $ctx.Windows) {
                # Testmodus: the state of the simulated PC, with the modelled cost of the script
                Invoke-VxSimPsCost ([string]$it.src)
                $sim = $ctx.Sim.ps
                if ($sim -is [hashtable] -and $sim.ContainsKey($key)) { $out[$key] = [string]$sim[$key] } else { $out[$key] = 'default' }
                continue
            }
            $sb = [scriptblock]::Create([string]$it.src)
            $r = @(& $sb)
            if ($r.Count -eq 0) { $out[$key] = 'unknown'; continue }
            $last = $r[$r.Count - 1]
            if ($last -is [bool]) { if ($last) { $out[$key] = 'applied' } else { $out[$key] = 'default' } }
            else { $out[$key] = 'unknown' }
        } catch { $out[$key] = @{ error = [string]$_.Exception.Message } }
    }
    return $out
}

# ------------------------------------------------------------------ work items + executors

# One unit of work. item = @{ id; kind = 'probe' | 'prefetch' | 'detect'; arg }. Never throws.
function Invoke-VxPoolItem($Item) {
    $sw = [Diagnostics.Stopwatch]::StartNew()
    $r = @{ id = [string]$Item.id; ok = $true; data = $null; error = $null; ms = 0; worker = [string]$global:VxProbeWorkerName }
    try {
        switch ([string]$Item.kind) {
            'probe' { $r.data = Get-VxProbeData ([string]$Item.arg) }
            'prefetch' {
                $null = Invoke-VxPrefetchItem ([string]$Item.arg)
                # the readers wait for this flag (Wait-VxPrefetch)
                $pf = Get-VxProp $global:VxCtx 'Prefetch'
                if ($null -ne $pf -and $null -ne $pf[[string]$Item.arg]) { $pf[[string]$Item.arg].done = $true }
            }
            'detect' { $r.data = Invoke-VxDetectChunk $Item.arg }
            default { throw ('unbekannter Arbeitsschritt: ' + [string]$Item.kind) }
        }
    } catch {
        $r.ok = $false
        $r.error = [string]$_.Exception.Message
        # a failed prefetch must not leave its readers waiting
        if ([string]$Item.kind -eq 'prefetch') { try { $pf = Get-VxProp $global:VxCtx 'Prefetch'; if ($null -ne $pf -and $null -ne $pf[[string]$Item.arg]) { $pf[[string]$Item.arg].done = $true } } catch { $null = $_ } }
    }
    $r.ms = [int]$sw.ElapsedMilliseconds
    return $r
}

# The source text of the files a worker loads (never the files again: the same text the main process loaded).
function Get-VxProbeLibSources {
    $names = @(Get-VxCoreNames)
    $src = @(Get-VxCoreSources)
    $out = New-Object System.Collections.ArrayList
    foreach ($n in @('Common', 'System', 'Scan', 'Probes')) {
        $i = [array]::IndexOf($names, $n)
        if ($i -ge 0 -and $i -lt $src.Count) { [void]$out.Add([string]$src[$i]) }
    }
    return $out.ToArray()
}

function Get-VxProbeWorkerScript {
    return @'
param($ctx, $sources, $queue, $results, $ctl, $name)
$global:VxProbeWorker = $true
$global:VxProbeWorkerName = $name
$global:VxProbeCtl = $ctl
$global:VxCtx = $ctx
foreach ($src in $sources) { . ([scriptblock]::Create($src)) }
Initialize-VxRuntime
Initialize-VxDetectMemo
$ctl.ready = [int]$ctl.ready + 1
while ($true) {
    $item = $null
    if (-not $queue.TryDequeue([ref]$item)) {
        if ($ctl.closing) { break }
        Start-Sleep -Milliseconds 3
        continue
    }
    if ($ctl.cancel) { continue }
    $results[[string]$item.id] = Invoke-VxPoolItem $item
}
'@
}

# $Mode 'parallel' = worker runspaces, 'sequential' = every item runs in-process when it is asked for (the old behaviour).
# Returns an executor (hashtable); see Submit-VxItem / Get-VxItemResult / Stop-VxExecutor.
function New-VxExecutor([string]$Mode = 'parallel', [int]$Workers = 3) {
    $ex = @{
        mode = $Mode; workers = @(); results = [hashtable]::Synchronized(@{}); pending = @{}
        queue = $null; ctl = [hashtable]::Synchronized(@{ closing = $false; cancel = $false; ready = 0 })
        size = 0; startedAt = [DateTime]::UtcNow; failed = $false; note = ''
    }
    if ($Mode -ne 'parallel') { return $ex }
    try {
        $ctx = $global:VxCtx
        $sources = Get-VxProbeLibSources
        if ($sources.Count -lt 4) { throw 'Kernprogramm-Texte fehlen' }
        $ex.queue = New-Object 'System.Collections.Concurrent.ConcurrentQueue[object]'
        $script = Get-VxProbeWorkerScript
        $list = New-Object System.Collections.ArrayList
        for ($i = 0; $i -lt $Workers; $i++) {
            $iss = [System.Management.Automation.Runspaces.InitialSessionState]::CreateDefault()
            if ($ctx.Windows) { try { $iss.ExecutionPolicy = [Microsoft.PowerShell.ExecutionPolicy]::Bypass } catch { $null = $_ } }
            $rs = [runspacefactory]::CreateRunspace($iss)
            $rs.Open()
            $ps = [PowerShell]::Create()
            $ps.Runspace = $rs
            $null = $ps.AddScript($script).AddArgument($ctx).AddArgument($sources).AddArgument($ex.queue).AddArgument($ex.results).AddArgument($ex.ctl).AddArgument(('w' + ($i + 1)))
            $h = $ps.BeginInvoke()
            [void]$list.Add(@{ rs = $rs; ps = $ps; handle = $h })
        }
        $ex.workers = $list.ToArray()
        $ex.size = $list.Count
    } catch {
        $ex.failed = $true
        $ex.note = [string]$_.Exception.Message
        $ex.mode = 'sequential'
        Write-VxFileLog 'warn' ('Scan: Arbeiter konnten nicht gestartet werden, lese nacheinander: ' + $ex.note)
        Stop-VxExecutor $ex
    }
    return $ex
}

function Submit-VxItem($Ex, $Item) {
    # always remembered: a result that never arrives is computed in-process from this
    $Ex.pending[[string]$Item.id] = $Item
    if ($Ex.mode -eq 'parallel') { $Ex.queue.Enqueue($Item) }
}

# The result of an item: waits for a worker (up to $TimeoutSec, then runs it in-process), or runs it now (sequential).
function Get-VxItemResult($Ex, [string]$Id, [int]$TimeoutSec = 60) {
    if ($Ex.results.ContainsKey($Id)) { return $Ex.results[$Id] }
    if ($Ex.mode -eq 'parallel') {
        $sw = [Diagnostics.Stopwatch]::StartNew()
        while ($sw.Elapsed.TotalSeconds -lt $TimeoutSec) {
            if ($Ex.results.ContainsKey($Id)) { return $Ex.results[$Id] }
            # every worker gone (crashed)? then nothing will ever answer
            $alive = $false
            foreach ($w in @($Ex.workers)) { if (-not $w.handle.IsCompleted) { $alive = $true; break } }
            if (-not $alive) { break }
            Start-Sleep -Milliseconds 3
            Test-VxCancel
        }
        if ($Ex.results.ContainsKey($Id)) { return $Ex.results[$Id] }
        $Ex.timeouts = 1 + [int](Get-VxProp $Ex 'timeouts' 0)
        Write-VxFileLog 'warn' ("Scan: '{0}' kam nicht rechtzeitig von einem Arbeiter, wird selbst gelesen." -f $Id)
        $item = $Ex.pending[$Id]
        if ($null -eq $item) { return @{ id = $Id; ok = $false; data = $null; error = 'nicht eingeplant'; ms = 0; worker = '' } }
        $r = Invoke-VxPoolItem $item
        $Ex.results[$Id] = $r
        return $r
    }
    $item = $Ex.pending[$Id]
    if ($null -eq $item) { return @{ id = $Id; ok = $false; data = $null; error = 'nicht eingeplant'; ms = 0; worker = '' } }
    $r = Invoke-VxPoolItem $item
    $Ex.results[$Id] = $r
    return $r
}

function Stop-VxExecutor($Ex) {
    if ($null -eq $Ex) { return }
    try { $Ex.ctl.closing = $true; $Ex.ctl.cancel = $true } catch { $null = $_ }
    foreach ($w in @($Ex.workers)) {
        try { $null = $w.ps.BeginStop($null, $null) } catch { $null = $_ }
    }
    $sw = [Diagnostics.Stopwatch]::StartNew()
    foreach ($w in @($Ex.workers)) {
        while (-not $w.handle.IsCompleted -and $sw.ElapsedMilliseconds -lt 1500) { Start-Sleep -Milliseconds 5 }
        # a worker stuck in a native call is left to die with its runspace; it never blocks the scan
        try { if ($w.handle.IsCompleted) { $w.ps.Dispose() } } catch { $null = $_ }
        try { $null = $w.rs.CloseAsync() } catch { try { $w.rs.Dispose() } catch { $null = $_ } }
    }
    $Ex.workers = @()
}
