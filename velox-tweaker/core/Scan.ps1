# VELOX - core/Scan.ps1
# Hardware/system profile. No user names, computer names or serial numbers are collected.
# Every section has its own try/catch; CIM queries use -OperationTimeoutSec 10.
# Only function definitions.

function Get-VxCim([string]$Class, [string]$Namespace = 'root/cimv2', [string]$Filter = '') {
    $p = @{ ClassName = $Class; Namespace = $Namespace; OperationTimeoutSec = 10; ErrorAction = 'Stop' }
    if ($Filter) { $p.Filter = $Filter }
    return @(Get-CimInstance @p)
}

function Get-VxGpuVendor([string]$Text) {
    $t = ([string]$Text).ToLowerInvariant()
    if ($t -match 'ven_10de|nvidia|geforce|quadro|rtx|gtx') { return 'nvidia' }
    if ($t -match 'ven_1002|ven_1022|amd|radeon|ati ') { return 'amd' }
    if ($t -match 'ven_8086|intel|iris|uhd graphics|arc ') { return 'intel' }
    return 'other'
}

# ------------------------------------------------------------------ simulated profiles

function Get-VxSimProfile([string]$Kind = 'desktop') {
    if ($Kind -eq 'laptop') {
        return [ordered]@{
            os = [ordered]@{ caption = 'Windows 11 Home'; build = 22631; displayVersion = '23H2'; isWin11 = $true; edition = 'Core' }
            cpu = [ordered]@{ name = '12th Gen Intel(R) Core(TM) i7-12700H'; vendor = 'intel'; cores = 14; threads = 20; maxMHz = 2300 }
            gpus = @(
                [ordered]@{ name = 'NVIDIA GeForce RTX 3060 Laptop GPU'; vendor = 'nvidia'; vramGB = 6; driver = '31.0.15.5222' },
                [ordered]@{ name = 'Intel(R) Iris(R) Xe Graphics'; vendor = 'intel'; vramGB = 1; driver = '31.0.101.5186' }
            )
            ram = [ordered]@{ totalGB = 16; type = 'DDR4'; speedMHz = 3200; configuredMHz = 3200; modules = 2 }
            disks = @([ordered]@{ model = 'SAMSUNG MZVL2512HCJQ'; media = 'ssd'; bus = 'nvme'; sizeGB = 512 })
            systemDisk = 'ssd'
            systemDriveFreeGB = 38.5
            formFactor = 'laptop'
            battery = $true
            display = [ordered]@{ width = 1920; height = 1080; currentHz = 60; maxHz = 144 }
            power = [ordered]@{ activePlan = '381b4222-f694-41f0-9685-ff5bb260df2e'; name = 'Ausbalanciert' }
            security = [ordered]@{ vbs = $true; hvci = $true; defenderRealtime = $true }
            gaming = [ordered]@{ gameMode = $true; hags = $false; gameDvr = $true }
            network = @([ordered]@{ name = 'WLAN'; type = 'wifi'; linkMbps = 866 })
            startupCount = 0
            uptimeHours = 52.4
            tempMB = 1840
            foreignCount = $null
        }
    }
    return [ordered]@{
        os = [ordered]@{ caption = 'Windows 11 Pro'; build = 22631; displayVersion = '23H2'; isWin11 = $true; edition = 'Professional' }
        cpu = [ordered]@{ name = 'AMD Ryzen 7 5800X3D 8-Core Processor'; vendor = 'amd'; cores = 8; threads = 16; maxMHz = 3400 }
        gpus = @([ordered]@{ name = 'NVIDIA GeForce RTX 4070'; vendor = 'nvidia'; vramGB = 12; driver = '32.0.15.6094' })
        ram = [ordered]@{ totalGB = 32; type = 'DDR4'; speedMHz = 3600; configuredMHz = 2133; modules = 2 }
        disks = @(
            [ordered]@{ model = 'Samsung SSD 980 PRO 1TB'; media = 'ssd'; bus = 'nvme'; sizeGB = 1000 },
            [ordered]@{ model = 'ST2000DM008-2FR102'; media = 'hdd'; bus = 'sata'; sizeGB = 2000 }
        )
        systemDisk = 'ssd'
        systemDriveFreeGB = 182.3
        formFactor = 'desktop'
        battery = $false
        display = [ordered]@{ width = 2560; height = 1440; currentHz = 60; maxHz = 165 }
        power = [ordered]@{ activePlan = '381b4222-f694-41f0-9685-ff5bb260df2e'; name = 'Ausbalanciert' }
        security = [ordered]@{ vbs = $true; hvci = $true; defenderRealtime = $true }
        gaming = [ordered]@{ gameMode = $true; hags = $false; gameDvr = $true }
        network = @([ordered]@{ name = 'Ethernet'; type = 'ethernet'; linkMbps = 1000 })
        startupCount = 0
        uptimeHours = 196.5
        tempMB = 3420
        foreignCount = $null
    }
}

# Gaming flags read through the registry provider so simulate-mode changes show up.
function Get-VxGamingFlags {
    $g = [ordered]@{ gameMode = $null; hags = $null; gameDvr = $null }
    try {
        $gm = Get-VxRegValue 'HKCU\Software\Microsoft\GameBar' 'AutoGameModeEnabled'
        $g.gameMode = (-not $gm.exists) -or ([long]$gm.value -ne 0)
    } catch { $null = $_ }
    try {
        $h = Get-VxRegValue 'HKLM\SYSTEM\CurrentControlSet\Control\GraphicsDrivers' 'HwSchMode'
        $g.hags = ($h.exists -and [long]$h.value -eq 2)
    } catch { $null = $_ }
    try {
        $d = Get-VxRegValue 'HKCU\System\GameConfigStore' 'GameDVR_Enabled'
        $g.gameDvr = (-not $d.exists) -or ([long]$d.value -ne 0)
    } catch { $null = $_ }
    return $g
}

# ------------------------------------------------------------------ display (EnumDisplaySettings)

function Get-VxDisplayInfo {
    # VELOX 4: one Add-Type for display + firmware (core/Probes.ps1 Initialize-VxScanNative)
    Initialize-VxScanNative
    $r = [VeloxNative.ScanNative]::Display()
    if ($null -eq $r) { return $null }
    return [ordered]@{ width = $r[0]; height = $r[1]; currentHz = $r[2]; maxHz = $r[3] }
}

# ------------------------------------------------------------------ temp size (quick, capped)

function Get-VxQuickFolderMB([string[]]$Paths, [int]$MaxFiles = 20000, [int]$MaxMs = 3000) {
    $sw = [Diagnostics.Stopwatch]::StartNew()
    $total = [long]0
    $count = 0
    foreach ($root in $Paths) {
        if (-not $root -or -not [IO.Directory]::Exists($root)) { continue }
        $stack = New-Object System.Collections.Generic.Stack[string]
        $stack.Push($root)
        while ($stack.Count -gt 0) {
            if ($count -ge $MaxFiles -or $sw.ElapsedMilliseconds -gt $MaxMs) { break }
            $d = $stack.Pop()
            try {
                $di = New-Object IO.DirectoryInfo($d)
                foreach ($f in $di.GetFiles()) { $total += $f.Length; $count++ }
                foreach ($s in $di.GetDirectories()) {
                    if (($s.Attributes -band [IO.FileAttributes]::ReparsePoint) -eq 0) { $stack.Push($s.FullName) }
                }
            } catch { $null = $_ }
        }
    }
    return [math]::Round($total / 1MB)
}

# ------------------------------------------------------------------ form factor

# Decides desktop vs. laptop. The chassis type wins: a desktop with a USB UPS (which Windows lists
# as Win32_Battery) stays a desktop. Batteries only decide when the chassis is unknown, and
# batteries that look like a UPS are ignored. Returns @{ formFactor; battery }.
function Get-VxFormFactor([object[]]$ChassisTypes, [object[]]$Batteries) {
    $laptopTypes = @(8, 9, 10, 11, 12, 14, 18, 21, 30, 31, 32)
    $desktopTypes = @(3, 4, 5, 6, 7, 13, 15, 16, 17, 23, 24, 28, 29, 34, 35, 36)
    $realBat = @(@($Batteries) | Where-Object {
            $null -ne $_ -and -not (([string](Get-VxProp $_ 'name') + ' ' + [string](Get-VxProp $_ 'deviceId')) -match '(?i)\bups\b|apc|eaton|cyberpower|back-?ups|smart-?ups|powerwalker|riello|salicru|bluewalker')
        })
    $hasBattery = ($realBat.Count -gt 0)
    $isLaptop = $false; $isDesktop = $false
    foreach ($ct in @($ChassisTypes)) {
        $n = 0
        if (-not [int]::TryParse([string]$ct, [ref]$n)) { continue }
        if ($laptopTypes -contains $n) { $isLaptop = $true }
        elseif ($desktopTypes -contains $n) { $isDesktop = $true }
    }
    $ff = 'desktop'
    if ($isLaptop) { $ff = 'laptop' }
    elseif (-not $isDesktop -and $hasBattery) { $ff = 'laptop' }
    # a battery in a desktop chassis is a UPS or similar - it must not count as "on battery" either
    $bat = $hasBattery
    if ($ff -eq 'desktop') { $bat = $false }
    return @{ formFactor = $ff; battery = $bat }
}

# ------------------------------------------------------------------ real profile

# The whole profile of this PC, read probe by probe in THIS thread (the pre-VELOX-4 behaviour; Advisor and tests use it).
# The scan job (Invoke-VxScanJob) runs the very same probes (core/Probes.ps1) in parallel and from a cache.
function Get-VxRealProfile {
    $p = New-VxProfileBase
    $steps = [ordered]@{ os = 'Lese Windows-Version ...'; cpu = 'Lese Prozessor und Grafikkarte ...'; ram = 'Lese Arbeitsspeicher und Laufwerke ...'; chassis = 'Lese Gehäuse, Akku und Bildschirm ...'; deviceguard = 'Lese Sicherheit, Netzwerk und Autostart ...' }
    foreach ($id in @('os', 'cpu', 'gpu', 'ram', 'board', 'firmware', 'disks', 'chassis', 'display', 'deviceguard', 'defender', 'network')) {
        if ($steps.Contains($id)) { Set-VxProgress -Step ([string]$steps[$id]) }
        $d = $null
        try { $d = Get-VxProbeData $id } catch { Write-VxLog 'warn' ("Lesen von '{0}' fehlgeschlagen: {1}" -f $id, $_.Exception.Message) }
        Merge-VxProbeFragment $p $id $d
        if ($id -eq 'disks') {
            try {
                $drive = New-Object IO.DriveInfo(([string]$env:SystemDrive) + '\')
                $p.systemDriveFreeGB = [math]::Round($drive.AvailableFreeSpace / 1GB, 1)
            } catch { $null = $_ }
        }
        if ($id -eq 'display') {
            $pw = $null
            try { $pw = Get-VxProbeData 'power' } catch { $null = $_ }
            Merge-VxProbeFragment $p 'power' $pw
        }
    }
    $p.gaming = Get-VxGamingFlags
    return $p
}

# Full profile (real or simulated) + startupCount, uptime and temp size.
function Get-VxProfile {
    $ctx = $global:VxCtx
    if (-not $ctx.Windows) {
        $p = Get-VxSimProfile $ctx.SimProfile
        try {
            $ap = Get-VxActivePlan
            $p.power = [ordered]@{ activePlan = $ap.guid; name = $ap.name }
        } catch { $null = $_ }
        $g = Get-VxGamingFlags
        foreach ($k in @('gameMode', 'gameDvr')) { if ($null -ne $g[$k]) { $p.gaming[$k] = $g[$k] } }
        $h = Get-VxRegValue 'HKLM\SYSTEM\CurrentControlSet\Control\GraphicsDrivers' 'HwSchMode'
        if ($h.exists) { $p.gaming.hags = ([long]$h.value -eq 2) }
        # board, BIOS and RAM profile of the fixture PC the BIOS page shows (tests/fixtures/bios)
        try { Set-VxProfileBoard $p (Get-VxBiosFacts -NoGames) } catch { $null = $_ }
    } else {
        $p = Get-VxRealProfile
        try {
            $tmp = @((Get-VxUserFolder 'temp'), [IO.Path]::Combine([string]$env:SystemRoot, 'Temp'))
            $p.tempMB = Get-VxQuickFolderMB $tmp
        } catch { $null = $_ }
    }
    try { $p.startupCount = @(Get-VxStartupItems | Where-Object { $_.enabled }).Count } catch { $null = $_ }
    $prev = $ctx.State.profile
    if ($null -ne $prev) { $p.foreignCount = Get-VxProp $prev 'foreignCount' $null }
    return $p
}

# ------------------------------------------------------------------ the scan job (VELOX 4: parallel, cached, progressive)

# What the catalog needs from the scan, worked out in ONE pass and kept with the catalog (a re-imported catalog is a new
# object, so it is recomputed): which slow shared reads are used (nothing is prefetched that no tweak asks for), the
# tweaks that need the app list, the tweaks that need a detect script.
function Get-VxScanInfo {
    $cat = $global:VxCtx.Catalog
    if ($cat -is [System.Collections.IDictionary] -and $cat.Contains('scanInfo')) { return $cat['scanInfo'] }
    $n = @{ appx = $false; bcd = $false; power = $false; ps = $false }
    $withPs = @{}; $withAppx = @{}
    $tweaks = New-Object System.Collections.ArrayList
    foreach ($t in @($cat.tweaks)) {
        if ((Get-VxTweakKind $t) -eq 'action') { continue }
        [void]$tweaks.Add($t)
        $id = [string]$t.id
        if ($null -ne (Get-VxProp (Get-VxProp $t 'when') 'package')) { $n.appx = $true; $withAppx[$id] = $true }
        foreach ($a in @($t.actions)) {
            switch ([string](Get-VxProp $a 'type')) {
                'appx' { $n.appx = $true; $withAppx[$id] = $true }
                'bcd' { $n.bcd = $true }
                { $_ -eq 'powerplan' -or $_ -eq 'powersetting' } { $n.power = $true }
                'ps' { if (-not [string]::IsNullOrWhiteSpace([string](Get-VxProp $a 'detect'))) { $n.ps = $true; $withPs[$id] = $true } }
            }
        }
    }
    $info = @{ needs = $n; withPs = $withPs; withAppx = $withAppx; tweaks = $tweaks.ToArray() }
    if ($cat -is [System.Collections.IDictionary]) { $cat['scanInfo'] = $info }
    return $info
}

# 'parallel' (default) or 'sequential' (-mode sequential, VELOX_SCAN_SEQUENTIAL=1: every probe in this thread, no cache).
function Get-VxScanMode($Params) {
    $m = [string](Get-VxProp $Params 'mode' '')
    if ($m -eq 'sequential' -or $m -eq 'parallel') { return $m }
    if ([string][Environment]::GetEnvironmentVariable('VELOX_SCAN_SEQUENTIAL') -eq '1') { return 'sequential' }
    # the simulated PC on Linux has nothing to wait for (no CIM, no process): workers would only cost start-up time.
    # With a latency model (tests, tests/perf) or on Windows the scan runs in parallel.
    if (-not $global:VxCtx.Windows -and $null -eq (Get-VxProp $global:VxCtx 'SimLatency')) { return 'sequential' }
    return 'parallel'
}

function Get-VxScanWorkerCount($Params) {
    $n = [int](Get-VxProp $Params 'workers' 0)
    if ($n -le 0) { $e = 0; if ([int]::TryParse([string][Environment]::GetEnvironmentVariable('VELOX_SCAN_WORKERS'), [ref]$e)) { $n = $e } }
    if ($n -le 0) { $n = 2; if ([Environment]::ProcessorCount -ge 4) { $n = 3 } }
    return [math]::Max(1, [math]::Min(6, $n))
}

# Hands the UI what is known so far (job.partial -> GET /api/jobs/<id>). Everything in it is a copy: it never changes
# after it was published, so the server thread can serialize it while the scan keeps working.
function Publish-VxScanPartial($Scan, [string]$Stage) {
    $job = $global:VxJob
    $Scan.seq = [int]$Scan.seq + 1
    $ms = [int]$Scan.sw.ElapsedMilliseconds
    if ($null -eq $Scan.perf.firstResultMs) { $Scan.perf.firstResultMs = $ms }
    $snap = Copy-VxDeep $Scan.profile
    $ctx = $global:VxCtx
    # the live profile of the app follows (the old one stays until the first piece is in)
    $ctx.State.profile = $snap
    if ($null -eq $job) { return }
    $fresh = @{}
    foreach ($k in @($Scan.fresh.Keys)) { $fresh[$k] = $Scan.fresh[$k] }
    $job['partial'] = [ordered]@{
        seq = [int]$Scan.seq; stage = $Stage; atMs = $ms
        hardwareCached = [bool]$Scan.cached
        profile = $snap; statuses = $fresh
        done = $fresh.Count; total = [int]$Scan.total; pending = [int]$Scan.total - $fresh.Count
    }
}

function Add-VxScanStatus($Scan, $Tweak, $VxProfile, $PsStates) {
    $ctx = $global:VxCtx
    $r = Get-VxTweakStatus $Tweak $VxProfile $PsStates
    if ($null -eq $r) { return }
    $id = [string]$Tweak.id
    $ctx.State.statuses[$id] = $r.status
    if ($r.naReason) { $ctx.State.naReasons[$id] = $r.naReason } else { $ctx.State.naReasons.Remove($id) }
    $Scan.fresh[$id] = $r.status
}

# One tier of tweaks: Test-VxCancel + progress every 10.
function Invoke-VxScanTier($Scan, $Tweaks, $VxProfile, $PsStates, [double]$From, [double]$To) {
    $n = 0
    $total = [math]::Max(1, @($Tweaks).Count)
    foreach ($t in @($Tweaks)) {
        $n++
        if ($n % 10 -eq 0) { Test-VxCancel; Set-VxProgress ($From + ($To - $From) * $n / $total) }
        Add-VxScanStatus $Scan $t $VxProfile $PsStates
    }
}

function Add-VxScanProbePerf($Scan, [string]$Id, $Res, [bool]$Cached) {
    $ms = 0; $w = ''
    if ($null -ne $Res) { $ms = [int](Get-VxProp $Res 'ms' 0); $w = [string](Get-VxProp $Res 'worker' '') }
    [void]$Scan.perf.probes.Add([ordered]@{ id = $Id; ms = $ms; worker = $w; cached = $Cached })
}

function Invoke-VxScanJob($Params) {
    $ctx = $global:VxCtx
    $sw = [Diagnostics.Stopwatch]::StartNew()
    Set-VxProgress 0.03 'Analysiere deinen PC ...'
    $ctx.Cache.Clear()
    Initialize-VxSimLatencyFromEnv
    $mode = Get-VxScanMode $Params
    $workers = Get-VxScanWorkerCount $Params
    $fresh = [bool](Get-VxProp $Params 'fresh' $false)
    $prev = $ctx.State.profile
    $prevForeign = $null
    if ($null -ne $prev) { $prevForeign = Get-VxProp $prev 'foreignCount' $null }

    $perf = [ordered]@{
        mode = $mode; workers = 0; cache = 'off'; totalMs = 0; firstResultMs = $null
        stagesMs = [ordered]@{}; probes = (New-Object System.Collections.ArrayList); timeouts = 0; note = ''
    }
    $scan = @{ sw = $sw; perf = $perf; seq = 0; cached = $false; fresh = @{}; profile = $null; total = 0 }
    $ex = $null
    try {
        # ---- plan: what is cached, what has to be read
        $fp = $null
        $cache = $null
        if ($mode -eq 'parallel' -and -not $fresh) {
            $fp = Get-VxHwFingerprint
            if ($fp) { $cache = Read-VxScanCache $fp }
        } elseif ($mode -eq 'parallel') { $fp = Get-VxHwFingerprint }
        if ($mode -ne 'parallel') { $perf.cache = 'off' } elseif (-not $fp) { $perf.cache = 'off' } elseif ($null -ne $cache) { $perf.cache = 'hit' } else { $perf.cache = 'miss' }
        $scan.cached = ($null -ne $cache)
        $info = Get-VxScanInfo
        $needs = $info.needs
        $tweaks = @($info.tweaks)
        $scan.total = $tweaks.Count

        $ex = New-VxExecutor $mode $workers
        $perf.workers = [int]$ex.size
        if ($ex.mode -ne $mode) { $perf.mode = $ex.mode; $perf.note = [string]$ex.note }
        $ctx.Prefetch = $null
        if ($ex.mode -eq 'parallel') { $ctx.Prefetch = [hashtable]::Synchronized(@{}) }

        $hwIds = @('cpu', 'gpu', 'ram', 'board', 'disks', 'chassis', 'firmware')
        $hardware = @('os', 'cpu', 'gpu', 'ram', 'board', 'disks', 'chassis')
        $details = @('firmware', 'deviceguard', 'defender', 'network', 'display', 'temp')
        $cachedIds = @{}
        if ($null -ne $cache) { foreach ($id in $hwIds) { if ($cache.ContainsKey($id) -and $null -ne $cache[$id]) { $cachedIds[$id] = $true } } }

        # ---- submit, most urgent first (a worker takes them in this order)
        foreach ($id in $hardware) { if (-not $cachedIds.ContainsKey($id)) { Submit-VxItem $ex @{ id = ('probe:' + $id); kind = 'probe'; arg = $id } } }
        foreach ($k in @('appx', 'bcd', 'power')) {
            if ($k -ne 'power' -and -not $needs[$k]) { continue }
            if ($null -ne $ctx.Prefetch) { $ctx.Prefetch[$k] = [hashtable]::Synchronized(@{ done = $false }) }
            Submit-VxItem $ex @{ id = ('prefetch:' + $k); kind = 'prefetch'; arg = $k }
        }
        foreach ($id in $details) { if (-not $cachedIds.ContainsKey($id)) { Submit-VxItem $ex @{ id = ('probe:' + $id); kind = 'probe'; arg = $id } } }

        # ---- 1) hardware: what the "when" of the tweaks needs, and the first thing the UI can show
        $p = New-VxProfileBase
        $scan.profile = $p
        Set-VxProgress 0.06 'Lese Hardware ...'
        $fragments = @{}
        foreach ($id in $hardware) {
            Test-VxCancel
            if ($cachedIds.ContainsKey($id)) { $d = $cache[$id]; Add-VxScanProbePerf $scan $id $null $true }
            else {
                $res = Get-VxItemResult $ex ('probe:' + $id) 60
                Add-VxScanProbePerf $scan $id $res $false
                $d = $res.data
                if (-not $res.ok) { Write-VxLog 'warn' ("Lesen von '{0}' fehlgeschlagen: {1}" -f $id, $res.error) }
            }
            $fragments[$id] = $d
            Merge-VxProbeFragment $p $id $d
            if ($id -eq 'os') {
                $p['systemDriveFreeGB'] = $null
                if ($ctx.Windows) { try { $drive = New-Object IO.DriveInfo(([string]$env:SystemDrive) + '\'); $p['systemDriveFreeGB'] = [math]::Round($drive.AvailableFreeSpace / 1GB, 1) } catch { $null = $_ } }
                else { $p['systemDriveFreeGB'] = (Get-VxSimProfile $ctx.SimProfile).systemDriveFreeGB }
            }
            Publish-VxScanPartial $scan 'hardware'
        }
        if ($null -ne $p.os -and $p.os.build) {
            $ctx.Build = [int]$p.os.build
            $ctx.IsWin11 = ($ctx.Build -ge 22000)
        }
        $perf.stagesMs.hardware = [int]$sw.ElapsedMilliseconds
        # what is cheap and local, while the workers go on
        if ($ctx.Windows) { $p['gaming'] = Get-VxGamingFlags }
        else {
            $g = Get-VxGamingFlags
            $base = Copy-VxDeep (Get-VxSimProfile $ctx.SimProfile).gaming
            foreach ($k in @('gameMode', 'gameDvr')) { if ($null -ne $g[$k]) { $base[$k] = $g[$k] } }
            $h = Get-VxRegValue 'HKLM\SYSTEM\CurrentControlSet\Control\GraphicsDrivers' 'HwSchMode'
            if ($h.exists) { $base['hags'] = ([long]$h.value -eq 2) }
            $p['gaming'] = $base
        }
        try { $p['startupCount'] = @(Get-VxStartupItems | Where-Object { $_.enabled }).Count } catch { $null = $_ }
        $p['foreignCount'] = $prevForeign
        Publish-VxScanPartial $scan 'hardware'
        Set-VxProgress 0.2 'Prüfe, welche Tweaks schon aktiv sind ...'

        # ---- 2) the detect scripts start now that the profile is known (their "when" needs it)
        $psChunks = @()
        if ($needs.ps) {
            $psChunks = @(Split-VxPsDetectChunks (Get-VxPsDetectItems $p))
            $i = 0
            foreach ($c in $psChunks) { $i++; Submit-VxItem $ex @{ id = ('detect:' + $i); kind = 'detect'; arg = $c.items } }
        }

        # ---- 3) tweaks that need nothing slow
        $withPs = $info.withPs; $withAppx = $info.withAppx
        $tierA = @($tweaks | Where-Object { -not $withPs.ContainsKey([string]$_.id) -and -not $withAppx.ContainsKey([string]$_.id) })
        $tierB = @($tweaks | Where-Object { -not $withPs.ContainsKey([string]$_.id) -and $withAppx.ContainsKey([string]$_.id) })
        $tierC = @($tweaks | Where-Object { $withPs.ContainsKey([string]$_.id) })
        Invoke-VxScanTier $scan $tierA $p $null 0.2 0.55
        Publish-VxScanPartial $scan 'statuses'
        $perf.stagesMs.statusesFast = [int]$sw.ElapsedMilliseconds

        # ---- 4) the rest of the profile (display, security, network ... and the power plan)
        Set-VxProgress 0.56 'Lese Bildschirm, Sicherheit und Netzwerk ...'
        foreach ($id in $details) {
            Test-VxCancel
            if ($cachedIds.ContainsKey($id)) { $d = $cache[$id]; Add-VxScanProbePerf $scan $id $null $true }
            else {
                $res = Get-VxItemResult $ex ('probe:' + $id) 60
                Add-VxScanProbePerf $scan $id $res $false
                $d = $res.data
                if (-not $res.ok) { Write-VxLog 'warn' ("Lesen von '{0}' fehlgeschlagen: {1}" -f $id, $res.error) }
            }
            $fragments[$id] = $d
            Merge-VxProbeFragment $p $id $d
        }
        $rp = Get-VxItemResult $ex 'prefetch:power' 60
        Add-VxScanProbePerf $scan 'power' $rp $false
        try { Merge-VxProbeFragment $p 'power' (Get-VxProbeData 'power') } catch { $null = $_ }
        Publish-VxScanPartial $scan 'details'
        $perf.stagesMs.details = [int]$sw.ElapsedMilliseconds

        # ---- 5) tweaks that need the app list, then the ones that need a detect script
        foreach ($k in @('appx', 'bcd')) {
            if ($needs[$k]) { $r = Get-VxItemResult $ex ('prefetch:' + $k) 90; Add-VxScanProbePerf $scan ('prefetch.' + $k) $r $false }
        }
        Set-VxProgress 0.65 'Prüfe Apps ...'
        Invoke-VxScanTier $scan $tierB $p $null 0.65 0.72
        $psStates = @{}
        $i = 0
        foreach ($c in $psChunks) {
            $i++
            Test-VxCancel
            $r = Get-VxItemResult $ex ('detect:' + $i) 120
            Add-VxScanProbePerf $scan ('detect.' + $c.group + '.' + $i) $r $false
            if ($r.ok -and $r.data -is [hashtable]) { foreach ($k in @($r.data.Keys)) { $psStates[$k] = $r.data[$k] } }
            Set-VxProgress (0.72 + 0.25 * $i / [math]::Max(1, $psChunks.Count))
        }
        Invoke-VxScanTier $scan $tierC $p $psStates 0.97 0.97
        # statuses of tweaks that no longer exist
        foreach ($k in @($ctx.State.statuses.Keys)) { if (-not $ctx.Catalog.byId.ContainsKey($k)) { $ctx.State.statuses.Remove($k) } }
        $perf.stagesMs.statusesSlow = [int]$sw.ElapsedMilliseconds
        $perf.timeouts = [int](Get-VxProp $ex 'timeouts' 0)
        $ctx.State.profile = $p
        Publish-VxScanPartial $scan 'done'

        # ---- 6) done: remember the slow-changing facts for the next scan
        if ($mode -eq 'parallel' -and $fp -and $null -eq $cache) {
            $store = @{}
            $complete = $true
            foreach ($id in $hwIds) { if ($null -ne $fragments[$id]) { $store[$id] = $fragments[$id] } else { $complete = $false } }
            if ($complete) { Write-VxScanCache $fp $store }
        }
        $ctx.State.profile = $p
        $ctx.State.lastScan = Get-VxNowIso
        Save-VxState
    } finally {
        $ctx.Prefetch = $null
        Stop-VxExecutor $ex
    }
    $counts = @{}
    foreach ($v in @($ctx.State.statuses.Values)) { $counts[$v] = 1 + [int](Get-VxProp $counts $v 0) }
    Write-VxLog 'ok' ("Analyse fertig: {0} Tweaks aktiv, {1} auf Standard, {2} von anderen Tools geändert." -f [int](Get-VxProp $counts 'applied' 0), [int](Get-VxProp $counts 'default' 0), [int](Get-VxProp $counts 'custom' 0))
    Set-VxProgress 1 'Fertig'
    $perf.totalMs = [int]$sw.ElapsedMilliseconds
    $perf.probes = $perf.probes.ToArray()
    $st = Get-VxStateDto
    # naReasons: why a tweak is "na" on this PC - the UI patches the catalog with it instead of re-reading the whole bootstrap
    $na = [ordered]@{}
    foreach ($k in @($ctx.State.naReasons.Keys | Sort-Object)) { $na[[string]$k] = [string]$ctx.State.naReasons[$k] }
    return [ordered]@{ profile = $ctx.State.profile; statuses = $st.statuses; naReasons = $na; perf = $perf }
}

# ------------------------------------------------------------------ startup info (mode object)

# "Windows 11 Pro 23H2 (22631)" - from the registry on Windows, from the simulated profile elsewhere.
function Get-VxOsText {
    $ctx = $global:VxCtx
    if (-not $ctx.Windows) {
        $p = Get-VxSimProfile $ctx.SimProfile
        return ('{0} {1} ({2}) – simuliert' -f $p.os.caption, $p.os.displayVersion, $p.os.build)
    }
    try {
        $cv = 'HKLM\SOFTWARE\Microsoft\Windows NT\CurrentVersion'
        $name = [string](Get-VxRealRegValue $cv 'ProductName').value
        $dv = [string](Get-VxRealRegValue $cv 'DisplayVersion').value
        if (-not $dv) { $dv = [string](Get-VxRealRegValue $cv 'ReleaseId').value }
        $build = [int]$ctx.Build
        if ($build -ge 22000) { $name = $name -replace 'Windows 10', 'Windows 11' }
        return (('{0} {1} ({2})' -f $name, $dv, $build) -replace '\s+', ' ').Trim()
    } catch { return ('Windows (Build {0})' -f $ctx.Build) }
}

# The account that owns the desktop (explorer.exe in VELOX's own session) when VELOX runs elevated
# as a DIFFERENT account - e.g. a child's standard account where a parent typed the admin password
# into the UAC prompt. Returns $null when it is the same account or cannot be determined, otherwise
# @{ name; sid; profile; localAppData; appData; temp; startup }. HKCU access, user folders (cleanup,
# game detection, autostart folder) and the app window profile are then redirected to this user.
function Get-VxDesktopUser {
    $ctx = $global:VxCtx
    if (-not $ctx.Windows -or -not $ctx.Admin) { return $null }
    try {
        $session = [Diagnostics.Process]::GetCurrentProcess().SessionId
        $exp = @(Get-CimInstance -ClassName Win32_Process -Filter ("Name='explorer.exe' AND SessionId={0}" -f [int]$session) -OperationTimeoutSec 5 -ErrorAction Stop)
        if ($exp.Count -eq 0) { return $null }
        $o = Invoke-CimMethod -InputObject $exp[0] -MethodName GetOwnerSid -ErrorAction Stop
        $sid = [string]$o.Sid
        if ($sid -notmatch '^S-1-5-21-[0-9-]+$') { return $null }
        $me = [string][Security.Principal.WindowsIdentity]::GetCurrent().User.Value
        if ([string]::Equals($me, $sid, [StringComparison]::OrdinalIgnoreCase)) { return $null }
        return (New-VxDesktopUserInfo $sid)
    } catch {
        Write-VxLog 'warn' ('Angemeldeter Benutzer nicht ermittelbar: ' + $_.Exception.Message)
        return $null
    }
}

# Folders of the user with the given SID, from that user's own registry hive.
function New-VxDesktopUserInfo([string]$Sid) {
    $name = $Sid
    try { $name = [string](New-Object Security.Principal.SecurityIdentifier($Sid)).Translate([Security.Principal.NTAccount]).Value } catch { $null = $_ }
    $prof = $null
    try {
        $v = Get-VxRealRegValue ('HKLM\SOFTWARE\Microsoft\Windows NT\CurrentVersion\ProfileList\' + $Sid) 'ProfileImagePath'
        if ($v.exists -and $v.value) { $prof = [Environment]::ExpandEnvironmentVariables([string]$v.value) }
    } catch { $null = $_ }
    if (-not $prof) { return $null }
    $expand = {
        param([string]$raw, [string]$fallback)
        if (-not $raw) { return $fallback }
        $x = [regex]::Replace($raw, '%USERPROFILE%', $prof.Replace('$', '$$'), [Text.RegularExpressions.RegexOptions]::IgnoreCase)
        return [Environment]::ExpandEnvironmentVariables($x)
    }
    $usf = 'HKU\' + $Sid + '\Software\Microsoft\Windows\CurrentVersion\Explorer\User Shell Folders'
    $read = {
        param([string]$key, [string]$name)
        try { $r = Get-VxRealRegValue $key $name; if ($r.exists) { return [string]$r.value } } catch { $null = $_ }
        return ''
    }
    $local = & $expand (& $read $usf 'Local AppData') ([IO.Path]::Combine($prof, 'AppData\Local'))
    $roaming = & $expand (& $read $usf 'AppData') ([IO.Path]::Combine($prof, 'AppData\Roaming'))
    $startup = & $expand (& $read $usf 'Startup') ([IO.Path]::Combine($roaming, 'Microsoft\Windows\Start Menu\Programs\Startup'))
    $temp = & $expand (& $read ('HKU\' + $Sid + '\Environment') 'TEMP') ([IO.Path]::Combine($local, 'Temp'))
    return @{ name = $name; sid = $Sid; profile = $prof; localAppData = $local; appData = $roaming; temp = $temp; startup = $startup }
}

# Kept for callers that only need the yes/no answer.
function Test-VxUserMismatch {
    return ($null -ne $global:VxCtx.DesktopUser)
}

# A per-user folder of the person sitting at the desktop: the desktop user's when VELOX runs as
# another account, otherwise this process's own. Kind: profile, localAppData, appData, temp, startup.
function Get-VxUserFolder([string]$Kind) {
    $du = $global:VxCtx.DesktopUser
    if ($null -ne $du -and $du.ContainsKey($Kind) -and $du[$Kind]) { return [string]$du[$Kind] }
    switch ($Kind) {
        'profile' { return [string]$env:USERPROFILE }
        'localAppData' { return [string]$env:LOCALAPPDATA }
        'appData' { return [string]$env:APPDATA }
        'temp' { return [string]$env:TEMP }
        'startup' { try { return [Environment]::GetFolderPath([Environment+SpecialFolder]::Startup) } catch { return '' } }
    }
    return ''
}

# Expands %VARS% in a path; the per-user ones point at the desktop user (see Get-VxDesktopUser).
function Expand-VxUserPath([string]$Raw) {
    $x = [string]$Raw
    if ($null -ne $global:VxCtx.DesktopUser) {
        $map = @{ 'TEMP' = 'temp'; 'TMP' = 'temp'; 'LOCALAPPDATA' = 'localAppData'; 'APPDATA' = 'appData'; 'USERPROFILE' = 'profile' }
        foreach ($k in @($map.Keys)) {
            $val = [string](Get-VxUserFolder $map[$k])
            $x = [regex]::Replace($x, ('%' + $k + '%'), $val.Replace('$', '$$'), [Text.RegularExpressions.RegexOptions]::IgnoreCase)
        }
    }
    return [Environment]::ExpandEnvironmentVariables($x)
}

# $true when a ps script works on per-user data (HKCU, user folders) and would therefore hit the
# wrong account while VELOX runs as a different user than the one at the desktop.
function Test-VxPerUserScript([string]$Source) {
    return ([string]$Source -match '(?i)HKCU:|HKEY_CURRENT_USER|Registry::HKCU|\$env:(LOCALAPPDATA|APPDATA|TEMP|TMP|USERPROFILE)\b|SpecialFolder\]::(LocalApplicationData|ApplicationData|UserProfile|Startup)|GetTempPath')
}

# Identifies the current boot; "needs reboot" flags are cleared when it changes.
function Get-VxBootId {
    if (-not $global:VxCtx.Windows) { return 'sim' }
    try {
        $os = @(Get-CimInstance -ClassName Win32_OperatingSystem -OperationTimeoutSec 10 -ErrorAction Stop)[0]
        return ([datetime]$os.LastBootUpTime).ToString('yyyyMMddHHmm')
    } catch { return $null }
}
