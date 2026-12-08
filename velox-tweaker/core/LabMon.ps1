# VELOX - core/LabMon.ps1
# Gaming Lab, part 2: the lab service runspace (one background runspace next to the job worker, so
# the live monitor and the game-mode watcher never block a job), the live monitor (CPU per core, RAM,
# GPU, disk, network, top processes - sampled once a second only while a page asks for it), the CPU
# cache topology for Ryzen X3D, the game-mode rules and sessions (apply when the game starts, revert
# when it ends or VELOX closes; a session file covers a crash). Only function definitions.

# ================================================================== native helpers (Windows only)

function Get-VxLabNativeSource {
    return @'
using System;
using System.Collections.Generic;
using System.Runtime.InteropServices;

namespace VxLab {
    [StructLayout(LayoutKind.Sequential)]
    public struct ProcPerf {
        public long IdleTime;
        public long KernelTime;
        public long UserTime;
        public long DpcTime;
        public long InterruptTime;
        public uint InterruptCount;
    }

    [StructLayout(LayoutKind.Sequential)]
    public class MemStatus {
        public uint Length;
        public uint MemoryLoad;
        public ulong TotalPhys;
        public ulong AvailPhys;
        public ulong TotalPageFile;
        public ulong AvailPageFile;
        public ulong TotalVirtual;
        public ulong AvailVirtual;
        public ulong AvailExtendedVirtual;
        public MemStatus() { Length = (uint)Marshal.SizeOf(typeof(MemStatus)); }
    }

    public static class Native {
        [DllImport("ntdll.dll")] private static extern int NtQuerySystemInformation(int infoClass, IntPtr info, int length, out int returnLength);
        [DllImport("ntdll.dll")] private static extern int NtSetSystemInformation(int infoClass, ref int info, int length);
        [DllImport("ntdll.dll")] private static extern int RtlAdjustPrivilege(int privilege, [MarshalAs(UnmanagedType.U1)] bool enable, [MarshalAs(UnmanagedType.U1)] bool currentThread, [MarshalAs(UnmanagedType.U1)] out bool wasEnabled);
        [DllImport("ntdll.dll")] private static extern int NtQueryTimerResolution(out uint coarsest, out uint finest, out uint current);
        [DllImport("ntdll.dll")] private static extern int NtSetTimerResolution(uint desired, [MarshalAs(UnmanagedType.U1)] bool set, out uint current);
        [DllImport("ntdll.dll")] private static extern int NtSuspendProcess(IntPtr process);
        [DllImport("ntdll.dll")] private static extern int NtResumeProcess(IntPtr process);
        [DllImport("kernel32.dll", SetLastError = true)] private static extern IntPtr OpenProcess(uint access, [MarshalAs(UnmanagedType.Bool)] bool inherit, int pid);
        [DllImport("kernel32.dll", SetLastError = true)] [return: MarshalAs(UnmanagedType.Bool)] private static extern bool CloseHandle(IntPtr handle);
        [DllImport("kernel32.dll", SetLastError = true)] [return: MarshalAs(UnmanagedType.Bool)] private static extern bool GlobalMemoryStatusEx([In, Out] MemStatus status);
        [DllImport("kernel32.dll", SetLastError = true)] [return: MarshalAs(UnmanagedType.Bool)] private static extern bool GetLogicalProcessorInformationEx(int relationship, IntPtr buffer, ref int length);

        // Per logical processor 5 values (100 ns units): idle, kernel (includes idle), user, DPC, interrupt.
        public static long[] ProcessorTimes() {
            int count = Environment.ProcessorCount;
            int size = Marshal.SizeOf(typeof(ProcPerf));
            IntPtr buf = Marshal.AllocHGlobal(size * count);
            try {
                int ret;
                if (NtQuerySystemInformation(8, buf, size * count, out ret) != 0) return null;
                int n = ret / size;
                long[] r = new long[n * 5];
                for (int i = 0; i < n; i++) {
                    ProcPerf p = (ProcPerf)Marshal.PtrToStructure(new IntPtr(buf.ToInt64() + (long)i * size), typeof(ProcPerf));
                    r[i * 5] = p.IdleTime;
                    r[i * 5 + 1] = p.KernelTime;
                    r[i * 5 + 2] = p.UserTime;
                    r[i * 5 + 3] = p.DpcTime;
                    r[i * 5 + 4] = p.InterruptTime;
                }
                return r;
            } finally { Marshal.FreeHGlobal(buf); }
        }

        // total, available (bytes)
        public static ulong[] Memory() {
            MemStatus m = new MemStatus();
            if (!GlobalMemoryStatusEx(m)) return null;
            return new ulong[] { m.TotalPhys, m.AvailPhys };
        }

        // coarsest, finest, current (ms)
        public static double[] TimerResolution() {
            uint a, b, c;
            if (NtQueryTimerResolution(out a, out b, out c) != 0) return null;
            return new double[] { a / 10000.0, b / 10000.0, c / 10000.0 };
        }

        // requests (set=true) or releases (set=false) a timer resolution for this process; returns the current one in ms, -1 on error
        public static double SetTimerResolution(double ms, bool set) {
            uint cur;
            if (NtSetTimerResolution((uint)(ms * 10000.0), set, out cur) != 0) return -1;
            return cur / 10000.0;
        }

        public static int Suspend(int pid) { return SuspendResume(pid, true); }
        public static int Resume(int pid) { return SuspendResume(pid, false); }

        private static int SuspendResume(int pid, bool suspend) {
            IntPtr h = OpenProcess(0x0800, false, pid);
            if (h == IntPtr.Zero) return -1;
            try { return suspend ? NtSuspendProcess(h) : NtResumeProcess(h); }
            finally { CloseHandle(h); }
        }

        // Unified level-3 caches: 3 values each - size (bytes), processor group, affinity mask.
        public static long[] L3Caches() {
            int len = 0;
            GetLogicalProcessorInformationEx(2, IntPtr.Zero, ref len);
            if (len <= 0) return null;
            IntPtr buf = Marshal.AllocHGlobal(len);
            try {
                if (!GetLogicalProcessorInformationEx(2, buf, ref len)) return null;
                List<long> r = new List<long>();
                int off = 0;
                while (off + 48 <= len) {
                    IntPtr p = new IntPtr(buf.ToInt64() + off);
                    int rel = Marshal.ReadInt32(p, 0);
                    int size = Marshal.ReadInt32(p, 4);
                    if (size <= 0) break;
                    if (rel == 2 && Marshal.ReadByte(p, 8) == 3 && Marshal.ReadInt32(p, 16) == 0) {
                        long mask = IntPtr.Size == 8 ? Marshal.ReadInt64(p, 40) : (long)(uint)Marshal.ReadInt32(p, 40);
                        r.Add(Marshal.ReadInt32(p, 12));
                        r.Add(Marshal.ReadInt16(p, 40 + IntPtr.Size));
                        r.Add(mask);
                    }
                    off += size;
                }
                return r.ToArray();
            } finally { Marshal.FreeHGlobal(buf); }
        }

        // Empties the standby list (needs SeProfileSingleProcessPrivilege, which administrators have).
        public static int PurgeStandby() {
            bool was;
            int st = RtlAdjustPrivilege(13, true, false, out was);
            if (st != 0) return st;
            int cmd = 4;
            return NtSetSystemInformation(80, ref cmd, 4);
        }

        // zero, free, modified, standby (bytes); null when Windows refuses
        public static long[] MemoryLists() {
            bool was;
            RtlAdjustPrivilege(13, true, false, out was);
            int n = IntPtr.Size;
            int size = n * 22;
            IntPtr buf = Marshal.AllocHGlobal(size);
            try {
                int ret;
                if (NtQuerySystemInformation(80, buf, size, out ret) != 0) return null;
                long standby = 0;
                for (int i = 0; i < 8; i++) standby += ReadPtr(buf, (5 + i) * n);
                return new long[] { ReadPtr(buf, 0) * 4096, ReadPtr(buf, n) * 4096, ReadPtr(buf, 2 * n) * 4096, standby * 4096 };
            } finally { Marshal.FreeHGlobal(buf); }
        }

        private static long ReadPtr(IntPtr b, int off) { return IntPtr.Size == 8 ? Marshal.ReadInt64(b, off) : (long)(uint)Marshal.ReadInt32(b, off); }
    }
}
'@
}

function Initialize-VxLabNative {
    if (-not (Test-VxWindows)) { return $false }
    if ($null -ne ('VxLab.Native' -as [type])) { return $true }
    try { Add-Type -TypeDefinition (Get-VxLabNativeSource) -Language CSharp -ErrorAction Stop; return $true } catch {
        Write-VxFileLog 'warn' ('Gaming Lab: Systemfunktionen nicht verfügbar: ' + $_.Exception.Message)
        return $false
    }
}

# { coarsestMs, finestMs, currentMs, simulated }
function Get-VxLabTimerResolution {
    $ctx = $global:VxCtx
    if (-not $ctx.Windows) { return [ordered]@{ coarsestMs = 15.625; finestMs = 0.5; currentMs = 1.0; simulated = $true } }
    if (-not (Initialize-VxLabNative)) { return $null }
    $t = [VxLab.Native]::TimerResolution()
    if ($null -eq $t) { return $null }
    return [ordered]@{ coarsestMs = [math]::Round($t[0], 4); finestMs = [math]::Round($t[1], 4); currentMs = [math]::Round($t[2], 4); simulated = $false }
}

# DPC / interrupt share per core over $Ms (from the processor time counters, no kernel tracing).
function Measure-VxLabDpc([int]$Ms = 3000) {
    $ctx = $global:VxCtx
    if (-not $ctx.Windows) {
        $steps = 6
        for ($i = 0; $i -lt $steps; $i++) { Test-VxCancel; Start-Sleep -Milliseconds ([int]([math]::Min($Ms, 600) / $steps)) }
        $cores = New-Object System.Collections.ArrayList
        $rnd = New-Object System.Random(7)
        for ($c = 0; $c -lt 16; $c++) {
            $dpc = 0.05 + 0.12 * $rnd.NextDouble()
            $isr = 0.02 + 0.06 * $rnd.NextDouble()
            if ($c -eq 0) { $dpc = 0.62; $isr = 0.31 }
            [void]$cores.Add([ordered]@{ i = $c; dpc = [math]::Round($dpc, 2); isr = [math]::Round($isr, 2) })
        }
        return [ordered]@{ cores = $cores.ToArray(); avgDpc = 0.12; avgIsr = 0.05; maxCore = 0.93; maxCoreIndex = 0; seconds = [math]::Round($Ms / 1000.0, 1); simulated = $true }
    }
    if (-not (Initialize-VxLabNative)) { return $null }
    $a = [VxLab.Native]::ProcessorTimes()
    $sw = [Diagnostics.Stopwatch]::StartNew()
    while ($sw.ElapsedMilliseconds -lt $Ms) { Test-VxCancel; Start-Sleep -Milliseconds 200 }
    $b = [VxLab.Native]::ProcessorTimes()
    if ($null -eq $a -or $null -eq $b -or $a.Count -ne $b.Count) { return $null }
    $n = [int]($a.Count / 5)
    $cores = New-Object System.Collections.ArrayList
    $sd = 0.0; $si = 0.0; $max = 0.0; $maxI = 0
    for ($c = 0; $c -lt $n; $c++) {
        $tot = [double](($b[$c * 5 + 1] - $a[$c * 5 + 1]) + ($b[$c * 5 + 2] - $a[$c * 5 + 2]))
        if ($tot -le 0) { continue }
        $dpc = 100.0 * ($b[$c * 5 + 3] - $a[$c * 5 + 3]) / $tot
        $isr = 100.0 * ($b[$c * 5 + 4] - $a[$c * 5 + 4]) / $tot
        $sd += $dpc; $si += $isr
        if ($dpc + $isr -gt $max) { $max = $dpc + $isr; $maxI = $c }
        [void]$cores.Add([ordered]@{ i = $c; dpc = [math]::Round($dpc, 2); isr = [math]::Round($isr, 2) })
    }
    $cnt = [math]::Max(1, $cores.Count)
    return [ordered]@{ cores = $cores.ToArray(); avgDpc = [math]::Round($sd / $cnt, 2); avgIsr = [math]::Round($si / $cnt, 2); maxCore = [math]::Round($max, 2); maxCoreIndex = $maxI; seconds = [math]::Round($sw.ElapsedMilliseconds / 1000.0, 1); simulated = $false }
}

# ================================================================== CPU cache topology (Ryzen X3D)

function Get-VxLabCpuName {
    $ctx = $global:VxCtx
    $p = $null
    if ($null -ne $ctx.State) { $p = $ctx.State.profile }
    $n = [string](Get-VxProp (Get-VxProp $p 'cpu') 'name' '')
    if (-not $n -and $ctx.Windows) {
        try { $n = [string](@(Get-CimInstance -ClassName Win32_Processor -ErrorAction Stop)[0].Name) } catch { $n = '' }
    }
    if (-not $n -and -not $ctx.Windows) { $n = [string](Get-VxSimProfile ([string]$ctx.SimProfile)).cpu.name }
    return $n.Trim()
}

# The CPU's L3 caches as @( @{ size; group; mask } ), from Windows (GetLogicalProcessorInformationEx),
# a test fixture ($ctx.LabCpuFixture, VELOX_LAB_CPU in the Testmodus) or derived from the simulated profile.
function Get-VxLabL3Caches([string]$CpuName) {
    $ctx = $global:VxCtx
    $fx = $null
    if ($ctx.ContainsKey('LabCpuFixture') -and $null -ne $ctx.LabCpuFixture) { $fx = $ctx.LabCpuFixture }
    elseif ($ctx.Simulate -and $env:VELOX_LAB_CPU -and [IO.File]::Exists($env:VELOX_LAB_CPU)) { try { $fx = Read-VxJsonFile $env:VELOX_LAB_CPU } catch { $fx = $null } }
    if ($null -ne $fx) {
        $list = @()
        foreach ($c in @(Get-VxProp $fx 'caches' @())) { $list += @{ size = [long](Get-VxProp $c 'size' 0); group = [int](Get-VxProp $c 'group' 0); mask = [Convert]::ToUInt64(([string](Get-VxProp $c 'mask' '0')).Replace('0x', ''), 16) } }
        return @{ name = [string](Get-VxProp $fx 'name' $CpuName); caches = $list; source = 'fixture' }
    }
    if ($ctx.Windows -and (Initialize-VxLabNative)) {
        $raw = [VxLab.Native]::L3Caches()
        $list = @()
        if ($null -ne $raw) {
            for ($i = 0; $i + 2 -lt $raw.Count; $i += 3) { $list += @{ size = [long]$raw[$i]; group = [int]$raw[$i + 1]; mask = [BitConverter]::ToUInt64([BitConverter]::GetBytes([long]$raw[$i + 2]), 0) } }
        }
        return @{ name = $CpuName; caches = $list; source = 'windows' }
    }
    # simulated: one L3 per 8 cores; the X3D chiplet has 96 MB, the other 32 MB
    $threads = 16
    $p = $null
    if ($null -ne $ctx.State) { $p = $ctx.State.profile }
    $t = [int](Get-VxProp (Get-VxProp $p 'cpu') 'threads' 0)
    if ($t -gt 0) { $threads = $t }
    $list = @()
    $x3d = ($CpuName -match '(?i)X3D')
    $per = 16
    if ($threads -le 16) { $per = $threads }
    $idx = 0
    for ($start = 0; $start -lt [math]::Min($threads, 64); $start += $per) {
        $bits = [math]::Min($per, $threads - $start)
        $mask = [uint64]0
        for ($b = 0; $b -lt $bits; $b++) { $mask = $mask -bor ([uint64]1 -shl ($start + $b)) }
        $size = 32MB
        if ($x3d -and $idx -eq 0) { $size = 96MB }
        $list += @{ size = [long]$size; group = 0; mask = $mask }
        $idx++
    }
    return @{ name = $CpuName; caches = $list; source = 'sim' }
}

function Get-VxBitCount([uint64]$Mask) {
    $n = 0
    $m = $Mask
    while ($m -ne 0) { if (($m -band 1) -eq 1) { $n++ }; $m = $m -shr 1 }
    return $n
}

# { name, x3d: dual|single|none, dual, ccds:[ { index, l3MB, firstThread, lastThread, threads, mask, vcache } ],
#   vcacheMask, note, source } - computed once per process.
function Get-VxLabCpuInfo([switch]$Refresh) {
    $lab = Get-VxLabShared
    if ($null -ne $lab.cpu -and -not $Refresh) { return $lab.cpu }
    $name = Get-VxLabCpuName
    $topo = $null
    try { $topo = Get-VxLabL3Caches $name } catch { $topo = @{ name = $name; caches = @(); source = 'error' } }
    $name = [string]$topo.name
    $ccds = New-Object System.Collections.ArrayList
    $i = 0
    $maxSize = 0L; $minSize = [long]::MaxValue
    foreach ($c in @($topo.caches)) {
        $m = [uint64]$c.mask
        $first = -1; $last = -1
        for ($b = 0; $b -lt 64; $b++) { if ((($m -shr $b) -band 1) -eq 1) { if ($first -lt 0) { $first = $b }; $last = $b } }
        if ([long]$c.size -gt $maxSize) { $maxSize = [long]$c.size }
        if ([long]$c.size -lt $minSize) { $minSize = [long]$c.size }
        [void]$ccds.Add([ordered]@{ index = $i; l3MB = [int]([long]$c.size / 1MB); group = [int]$c.group; firstThread = $first; lastThread = $last; threads = (Get-VxBitCount $m); mask = ('0x{0:X16}' -f $m); vcache = $false })
        $i++
    }
    $isX3d = ($name -match '(?i)\b\d{4}X3D\b')
    $dualName = ($name -match '(?i)\b(7900|7950|9900|9950)X3D\b')
    $vmask = $null
    if ($ccds.Count -ge 2 -and $maxSize -gt $minSize) {
        foreach ($c in $ccds) { if ([int]$c.l3MB -eq [int]($maxSize / 1MB)) { $c.vcache = $true; $vmask = $c.mask; break } }
    } elseif ($ccds.Count -eq 1 -and $isX3d) { $ccds[0].vcache = $true }
    $kind = 'none'
    if ($isX3d) { $kind = 'single' }
    if ($isX3d -and ($dualName -or ($ccds.Count -ge 2 -and $null -ne $vmask))) { $kind = 'dual' }
    $note = 'Dein Prozessor hat einen gemeinsamen Cache für alle Kerne – eine feste Kern-Zuweisung bringt hier nichts. Windows verteilt die Arbeit selbst am besten.'
    if ($kind -eq 'single') { $note = 'Dein Ryzen X3D hat nur einen Chiplet – alle Kerne sitzen schon am großen 3D-V-Cache. Eine Zuweisung ist nicht nötig.' }
    elseif ($kind -eq 'dual' -and $null -ne $vmask) { $note = 'Dein Ryzen X3D hat zwei Chiplets, nur eines mit dem großen 3D-V-Cache. Normalerweise schiebt AMDs Chipsatz-Treiber (mit der Xbox Game Bar) Spiele dorthin. Erkennt er ein Spiel nicht, legt VELOX es im Spielmodus fest auf die Cache-Kerne.' }
    elseif ($kind -eq 'dual') { $note = 'Dein Ryzen X3D hat zwei Chiplets, aber Windows hat die Cache-Größen nicht gemeldet – VELOX legt deshalb nichts fest.' }
    $lab.cpu = [ordered]@{ name = $name; x3d = $kind; dual = ($kind -eq 'dual' -and $null -ne $vmask); ccds = $ccds.ToArray(); vcacheMask = $vmask; note = $note; source = [string]$topo.source }
    return $lab.cpu
}

# ================================================================== rules (per game)

function Get-VxLabRulesFile { return [IO.Path]::Combine((Get-VxLabDir), 'rules.json') }

# Apps that must never be paused or closed by a rule: Windows itself, security software, anti-cheat
# (pausing it makes the game kick you), game launchers the game needs, and VELOX's own window.
function Get-VxLabBlockedApps {
    return @('system', 'idle', 'registry', 'smss', 'csrss', 'wininit', 'winlogon', 'services', 'lsass', 'lsaiso', 'svchost', 'dwm', 'explorer', 'sihost', 'fontdrvhost',
        'ctfmon', 'conhost', 'dllhost', 'runtimebroker', 'searchhost', 'searchindexer', 'startmenuexperiencehost', 'shellexperiencehost', 'textinputhost', 'audiodg',
        'taskmgr', 'msmpeng', 'mpdefendercoreservice', 'nissrv', 'securityhealthservice', 'securityhealthsystray', 'smartscreen', 'wudfhost', 'spoolsv', 'memcompression',
        'powershell', 'pwsh', 'velox', 'velox-setup', 'msedge', 'msedgewebview2', 'easyanticheat', 'easyanticheat_eos', 'beservice', 'battleye', 'vgc', 'vgtray', 'faceit',
        'faceitservice', 'faceitclient', 'steam', 'steamservice', 'steamwebhelper', 'epicgameslauncher', 'epicwebhelper', 'riotclientservices', 'riotclientux',
        'eadesktop', 'eabackgroundservice', 'origin', 'upc', 'ubisoftconnect', 'uplaywebcore', 'battle.net', 'agent', 'galaxyclient', 'rockstarservice', 'launcher',
        'socialclubhelper', 'fivem', 'gameoverlayui', 'nvcontainer', 'nvdisplay.container', 'amdrsserv', 'radeonsoftware', 'igfxem', 'nvidia share', 'nvidia overlay',
        'gamebar', 'gamebarftserver', 'gameinputsvc', 'xboxpcapp', 'xboxpcappft', 'gamingservices', 'gamingservicesnet')
}

function Test-VxLabBlockedApp([string]$Exe) {
    $n = [IO.Path]::GetFileNameWithoutExtension(([string]$Exe).ToLowerInvariant())
    if ((Get-VxLabBlockedApps) -contains $n) { return $true }
    if ($n -match '^(fivem_|redm_|easyanticheat|eac_|be(service|daisy)|vanguard|faceit)') { return $true }
    return $false
}

function Get-VxLabRules {
    $lab = Get-VxLabShared
    if ($null -ne $lab.rules) { return @($lab.rules) }
    $f = Get-VxLabRulesFile
    $list = @()
    if ([IO.File]::Exists($f)) {
        try {
            $doc = ConvertTo-VxHashtable (Read-VxJsonFile $f)
            $list = @(ConvertTo-VxLabRules (Get-VxProp $doc 'rules' @()) -Lenient)
        } catch { Write-VxFileLog 'warn' ('Gaming Lab: rules.json unlesbar: ' + $_.Exception.Message) }
    }
    $lab.rules = $list
    return @($list)
}

# Validates rules from the UI (throws a German message) or the file (-Lenient: drops bad ones).
function ConvertTo-VxLabRules($Rules, [switch]$Lenient) {
    $out = New-Object System.Collections.ArrayList
    $seen = @{}
    foreach ($r0 in @($Rules)) {
        if ($null -eq $r0) { continue }
        $r = ConvertTo-VxHashtable $r0
        try {
            if (-not ($r -is [hashtable])) { throw 'Ungültige Regel.' }
            $exe = [IO.Path]::GetFileName([string](Get-VxProp $r 'exe' ''))
            if (-not (Test-VxLabExeName $exe)) { throw ('Ungültiger Programmname: ' + $exe) }
            $key = $exe.ToLowerInvariant()
            if ($seen.ContainsKey($key)) { throw ('Für ' + $exe + ' gibt es schon eine Regel.') }
            $seen[$key] = $true
            $id = [string](Get-VxProp $r 'id' '')
            if ($id -notmatch '^[a-f0-9]{6,16}$') { $id = New-VxRandomHex 4 }
            $name = ([string](Get-VxProp $r 'name' '')).Trim()
            if (-not $name) { $name = [IO.Path]::GetFileNameWithoutExtension($exe) }
            if ($name.Length -gt 80) { $name = $name.Substring(0, 80) }
            $prio = [string](Get-VxProp $r 'priority' 'high')
            if (@('high', 'abovenormal', 'none') -notcontains $prio) { $prio = 'none' }
            $mb = [int](Get-VxProp $r 'purgeMB' 1024)
            if ($mb -lt 256) { $mb = 256 }
            if ($mb -gt 16384) { $mb = 16384 }
            $apps = New-Object System.Collections.ArrayList
            foreach ($a0 in @(Get-VxProp $r 'apps' @())) {
                if ($null -eq $a0) { continue }
                $ae = [IO.Path]::GetFileName([string](Get-VxProp $a0 'exe' ''))
                if (-not (Test-VxLabExeName $ae)) { if ($Lenient) { continue }; throw ('Ungültige App: ' + $ae) }
                if (Test-VxLabBlockedApp $ae) { if ($Lenient) { continue }; throw ($ae + ' darf nicht pausiert oder geschlossen werden (Windows, Sicherheit, Anti-Cheat oder ein Launcher, den das Spiel braucht).') }
                if ($ae.ToLowerInvariant() -eq $key) { continue }
                $mode = [string](Get-VxProp $a0 'mode' 'suspend')
                if (@('suspend', 'close') -notcontains $mode) { $mode = 'suspend' }
                $an = ([string](Get-VxProp $a0 'name' '')).Trim()
                if (-not $an) { $an = [IO.Path]::GetFileNameWithoutExtension($ae) }
                if ($an.Length -gt 60) { $an = $an.Substring(0, 60) }
                if (@($apps | Where-Object { $_.exe.ToLowerInvariant() -eq $ae.ToLowerInvariant() }).Count -gt 0) { continue }
                [void]$apps.Add([ordered]@{ exe = $ae; name = $an; mode = $mode })
                if ($apps.Count -ge 12) { break }
            }
            [void]$out.Add([ordered]@{
                    id = $id; exe = $exe; name = $name; enabled = ([bool](Get-VxProp $r 'enabled' $true))
                    power = [bool](Get-VxProp $r 'power' $true); priority = $prio; quiet = [bool](Get-VxProp $r 'quiet' $false)
                    apps = $apps.ToArray(); timer = [bool](Get-VxProp $r 'timer' $false)
                    purge = [bool](Get-VxProp $r 'purge' $false); purgeMB = $mb; x3d = [bool](Get-VxProp $r 'x3d' $false)
                })
        } catch {
            if (-not $Lenient) { throw }
        }
        if ($out.Count -ge 30) { break }
    }
    return $out.ToArray()
}

function Set-VxLabRules($Rules) {
    $list = @(ConvertTo-VxLabRules $Rules)
    $lab = Get-VxLabShared
    Write-VxJsonFile -Path (Get-VxLabRulesFile) -InputObject ([ordered]@{ version = 1; rules = $list })
    $lab.rules = $list
    return $list
}

# ================================================================== user apps (for "Apps pausieren")

function Get-VxLabSimApps {
    return @(
        [ordered]@{ exe = 'Discord.exe'; name = 'Discord'; count = 4; ramMB = 412 },
        [ordered]@{ exe = 'chrome.exe'; name = 'Google Chrome'; count = 17; ramMB = 1840 },
        [ordered]@{ exe = 'Spotify.exe'; name = 'Spotify'; count = 5; ramMB = 386 },
        [ordered]@{ exe = 'OneDrive.exe'; name = 'Microsoft OneDrive'; count = 1; ramMB = 96 },
        [ordered]@{ exe = 'ms-teams.exe'; name = 'Microsoft Teams'; count = 3; ramMB = 520 },
        [ordered]@{ exe = 'WhatsApp.exe'; name = 'WhatsApp'; count = 2; ramMB = 290 },
        [ordered]@{ exe = 'iCUE.exe'; name = 'Corsair iCUE'; count = 1; ramMB = 210 },
        [ordered]@{ exe = 'wallpaper64.exe'; name = 'Wallpaper Engine'; count = 1; ramMB = 180 }
    )
}

# Running apps of the desktop session that a rule may pause or close (not blocked, not in Windows).
function Get-VxLabUserApps {
    $ctx = $global:VxCtx
    if (-not $ctx.Windows) { return @(Get-VxLabSimApps) }
    $win = ([string]$env:SystemRoot).TrimEnd('\') + '\'
    $session = -1
    try { foreach ($e in @([Diagnostics.Process]::GetProcessesByName('explorer'))) { if ($session -lt 0) { $session = $e.SessionId }; $e.Dispose() } } catch { $session = -1 }
    $by = @{}
    foreach ($p in @([Diagnostics.Process]::GetProcesses())) {
        try {
            if ($session -ge 0 -and $p.SessionId -ne $session) { continue }
            $exe = $p.ProcessName + '.exe'
            if (-not (Test-VxLabExeName $exe) -or (Test-VxLabBlockedApp $exe)) { continue }
            $k = $exe.ToLowerInvariant()
            if (-not $by.ContainsKey($k)) {
                $path = ''
                try { $path = [string]$p.MainModule.FileName } catch { $path = '' }
                if (-not $path -or $path.StartsWith($win, [StringComparison]::OrdinalIgnoreCase)) { continue }
                $desc = ''
                try { $desc = [string]$p.MainModule.FileVersionInfo.FileDescription } catch { $desc = '' }
                if (-not $desc) { $desc = $p.ProcessName }
                $by[$k] = [ordered]@{ exe = $exe; name = $desc.Trim(); count = 0; ramMB = 0 }
            }
            $by[$k].count++
            try { $by[$k].ramMB += [int]($p.WorkingSet64 / 1MB) } catch { $null = $_ }
        } catch { $null = $_ } finally { $p.Dispose() }
    }
    return @($by.Values | Sort-Object -Property @{ Expression = { $_.ramMB } } -Descending | Select-Object -First 60)
}

# ================================================================== lab service runspace

function Test-VxLabServiceRunning {
    $s = $global:VxCtx.LabSvc
    return ($null -ne $s -and $null -ne $s.handle -and -not $s.handle.IsCompleted)
}

function Get-VxLabServiceBootstrap {
    return @'
param($ctx, $sources)
foreach ($src in $sources) { . ([scriptblock]::Create($src)) }
Initialize-VxRuntime
$global:VxCtx = $ctx
$global:VxJob = $null
Invoke-VxLabServiceLoop
'@
}

# Starts the lab service (Velox.ps1 after the server is up; restarted on demand when it died).
function Start-VxLabService {
    $ctx = $global:VxCtx
    if (Test-VxLabServiceRunning) { return $true }
    $lab = Get-VxLabShared
    $old = $ctx.LabSvc
    if ($null -ne $old) {
        try { $null = $old.ps.EndInvoke($old.handle) } catch { $lab.error = 'Gaming-Lab-Dienst: ' + $_.Exception.Message; Write-VxFileLog 'error' $lab.error }
        try { $old.ps.Dispose(); $old.rs.Close(); $old.rs.Dispose() } catch { $null = $_ }
        $ctx.LabSvc = $null
        $lab.restarts = [int]$lab.restarts + 1
        if ([int]$lab.restarts -gt 3) { return $false }
    }
    try {
        $iss = [System.Management.Automation.Runspaces.InitialSessionState]::CreateDefault()
        if ($ctx.Windows) { try { $iss.ExecutionPolicy = [Microsoft.PowerShell.ExecutionPolicy]::Bypass } catch { $null = $_ } }
        $rs = [runspacefactory]::CreateRunspace($iss)
        $rs.Open()
        $ps = [PowerShell]::Create()
        $ps.Runspace = $rs
        $null = $ps.AddScript((Get-VxLabServiceBootstrap)).AddArgument($ctx).AddArgument((Get-VxCoreSources))
        $lab.stop = $false
        $lab.stopped = $false
        $handle = $ps.BeginInvoke()
        $ctx.LabSvc = @{ ps = $ps; rs = $rs; handle = $handle; started = [DateTime]::UtcNow }
        return $true
    } catch {
        $lab.error = 'Gaming-Lab-Dienst konnte nicht starten: ' + $_.Exception.Message
        Write-VxFileLog 'error' $lab.error
        return $false
    }
}

# VELOX ends: the service reverts a running game session in its own finally; if it does not answer
# within 8 s the session is reverted from here.
function Stop-VxLabService {
    $ctx = $global:VxCtx
    $lab = Get-VxLabShared
    $lab.stop = $true
    $s = $ctx.LabSvc
    if ($null -ne $s) {
        $sw = [Diagnostics.Stopwatch]::StartNew()
        while (-not $s.handle.IsCompleted -and $sw.Elapsed.TotalSeconds -lt 8) { Start-Sleep -Milliseconds 100 }
        try { if (-not $s.handle.IsCompleted) { $s.ps.Stop() } } catch { $null = $_ }
        try { $s.ps.Dispose(); $s.rs.Close(); $s.rs.Dispose() } catch { $null = $_ }
        $ctx.LabSvc = $null
    }
    if ($null -ne $lab.session) { try { Stop-VxGameSession 'VELOX wurde beendet' } catch { Write-VxFileLog 'error' ('Spielmodus: Zurücksetzen beim Beenden fehlgeschlagen: ' + $_.Exception.Message) } }
}

function Get-VxLabWatchMs {
    $ctx = $global:VxCtx
    if ($ctx.ContainsKey('TestLabWatchMs') -and $null -ne $ctx.TestLabWatchMs) { return [int]$ctx.TestLabWatchMs }
    if ($ctx.Simulate -and $env:VELOX_LAB_WATCH_MS -match '^\d{3,5}$') { return [int]$env:VELOX_LAB_WATCH_MS }
    return 3000
}

# The service loop: commands from the server thread, monitor samples while a page asks (1/s), the
# game watcher (every 3 s). Never throws; the finally reverts a running session.
function Invoke-VxLabServiceLoop {
    $ctx = $global:VxCtx
    $lab = Get-VxLabShared
    $sw = [Diagnostics.Stopwatch]::StartNew()
    $nextMon = 0L
    $nextWatch = 0L
    try { Restore-VxLeftoverGameSession } catch { Write-VxFileLog 'warn' ('Spielmodus: alte Sitzung nicht zurückgesetzt: ' + $_.Exception.Message) }
    try {
        while (-not $lab.stop) {
            $now = $sw.ElapsedMilliseconds
            try {
                while ($lab.cmds.Count -gt 0) {
                    $c = [string]$lab.cmds.Dequeue()
                    if ($c -eq 'stop-session' -and $null -ne $lab.session) {
                        $lab.session.suppressed = $true
                        $lab.suppressExe = [string]$lab.session.exe
                        Stop-VxGameSession 'Von dir beendet'
                    }
                }
            } catch { $lab.error = $_.Exception.Message; Write-VxFileLog 'warn' ('Gaming Lab: ' + $lab.error) }
            $asked = (([DateTime]::UtcNow - [DateTime]$lab.monAsked).TotalSeconds -lt 6)
            if ($asked -and $now -ge $nextMon) {
                $nextMon = $now + 1000
                try { Update-VxLabMonitor } catch { $lab.error = 'Live-Monitor: ' + $_.Exception.Message; Write-VxFileLog 'warn' $lab.error }
            } elseif (-not $asked -and ([DateTime]::UtcNow - [DateTime]$lab.monAsked).TotalSeconds -gt 20) {
                try { Stop-VxLabNvStream } catch { $null = $_ }
            }
            if ($now -ge $nextWatch) {
                $nextWatch = $now + (Get-VxLabWatchMs)
                try { Invoke-VxGameWatch } catch { $lab.error = 'Spielmodus: ' + $_.Exception.Message; Write-VxFileLog 'warn' $lab.error }
            }
            Start-Sleep -Milliseconds 150
        }
    } finally {
        try { if ($null -ne $lab.session) { Stop-VxGameSession 'VELOX wurde beendet' } } catch { Write-VxFileLog 'error' ('Spielmodus: ' + $_.Exception.Message) }
        try { Stop-VxLabNvStream } catch { $null = $_ }
        $lab.stopped = $true
    }
}

# ================================================================== live monitor

function Get-VxLabMonitorDto([int]$Since = 0) {
    $ctx = $global:VxCtx
    $lab = Get-VxLabShared
    $lab.monAsked = [DateTime]::UtcNow
    if ($null -ne $ctx.Life -and -not (Test-VxLabServiceRunning)) { $null = Start-VxLabService }
    $all = @()
    try { $all = @($lab.samples.ToArray()) } catch { $all = @() }
    $out = @($all | Where-Object { [int]$_.seq -gt $Since })
    $gpu = $lab.gpuInfo
    return [ordered]@{
        seq = [int]$lab.seq; samples = $out; simulated = [bool]$ctx.Simulate
        cpu = [ordered]@{ name = (Get-VxLabCpuInfo).name; threads = [Environment]::ProcessorCount }
        gpu = $gpu; running = (Test-VxLabServiceRunning)
    }
}

function Add-VxLabSample($Sample) {
    $lab = Get-VxLabShared
    $lab.seq = [int]$lab.seq + 1
    $Sample['seq'] = [int]$lab.seq
    [void]$lab.samples.Add($Sample)
    while ($lab.samples.Count -gt 90) { $lab.samples.RemoveAt(0) }
}

function Update-VxLabMonitor {
    $ctx = $global:VxCtx
    if ($ctx.Simulate -and -not $ctx.Windows) { Add-VxLabSample (Get-VxLabSimSample); return }
    if ($ctx.Simulate -and $ctx.ContainsKey('TestLabSimMonitor') -and $ctx.TestLabSimMonitor) { Add-VxLabSample (Get-VxLabSimSample); return }
    Add-VxLabSample (Get-VxLabRealSample)
}

# Testmodus: plausible values that move (a game is running on the simulated RTX 4070).
function Get-VxLabSimSample {
    $lab = Get-VxLabShared
    $k = [int]$lab.seq + 1
    $rnd = New-Object System.Random($k)
    $threads = 16
    $cores = New-Object System.Collections.Generic.List[double]
    $sum = 0.0
    for ($c = 0; $c -lt $threads; $c++) {
        $base = 28.0 + 22.0 * [math]::Sin(($k + $c * 3) / 7.0)
        if ($c -lt 2) { $base += 30 }
        $v = [math]::Max(1.0, [math]::Min(100.0, $base + 12.0 * $rnd.NextDouble()))
        $cores.Add([math]::Round($v, 1)); $sum += $v
    }
    $lab.gpuInfo = [ordered]@{ name = 'NVIDIA GeForce RTX 4070'; source = 'nvidia-smi'; note = '' }
    $game = @($lab.simProcs.Keys)
    $procs = New-Object System.Collections.ArrayList
    if ($game.Count -gt 0) { [void]$procs.Add([ordered]@{ name = ($game[0] + '.exe'); cpu = [math]::Round(31 + 6 * $rnd.NextDouble(), 1); ramMB = 5120 + $rnd.Next(0, 300) }) }
    foreach ($x in @(@('Discord.exe', 2.1, 412), @('chrome.exe', 1.4, 1840), @('dwm.exe', 1.1, 160), @('Spotify.exe', 0.6, 386), @('powershell.exe', 0.4, 120))) {
        [void]$procs.Add([ordered]@{ name = $x[0]; cpu = [math]::Round([double]$x[1] * (0.7 + 0.6 * $rnd.NextDouble()), 1); ramMB = [int]$x[2] })
    }
    return [ordered]@{
        t = [long](([DateTime]::UtcNow - [DateTime]'1970-01-01').TotalMilliseconds)
        cpu = [ordered]@{ total = [math]::Round($sum / $threads, 1); cores = $cores.ToArray(); dpc = [math]::Round(0.1 + 0.05 * $rnd.NextDouble(), 2); isr = [math]::Round(0.04 + 0.03 * $rnd.NextDouble(), 2) }
        ram = [ordered]@{ totalGB = 32.0; usedGB = [math]::Round(14.2 + 0.6 * [math]::Sin($k / 9.0) + 0.1 * $rnd.NextDouble(), 2) }
        gpu = [ordered]@{ load = [math]::Round(92 + 6 * $rnd.NextDouble(), 0); vramUsedMB = [int](8100 + 300 * [math]::Sin($k / 11.0)); vramTotalMB = 12282; tempC = [int](64 + 2 * [math]::Sin($k / 13.0)); clockMHz = [int](2775 + 25 * $rnd.NextDouble()); powerW = [math]::Round(171 + 9 * $rnd.NextDouble(), 1) }
        disk = [ordered]@{ readMBs = [math]::Round(2 + 30 * [math]::Max(0, [math]::Sin($k / 5.0)), 1); writeMBs = [math]::Round(0.4 + 3 * $rnd.NextDouble(), 1) }
        net = [ordered]@{ downMbit = [math]::Round(1.1 + 1.5 * $rnd.NextDouble(), 2); upMbit = [math]::Round(0.35 + 0.4 * $rnd.NextDouble(), 2) }
        procs = $procs.ToArray()
    }
}

# Real values. Every reader runs on its own; what cannot be read stays null (the page says
# "nicht lesbar" with the reason in gpuInfo.note).
function Get-VxLabRealSample {
    $lab = Get-VxLabShared
    $st = $global:VxLabMonState
    if ($null -eq $st) { $st = @{ tick = 0 }; $global:VxLabMonState = $st }
    $st.tick = [int]$st.tick + 1
    $now = [Diagnostics.Stopwatch]::GetTimestamp()
    $sample = [ordered]@{ t = [long](([DateTime]::UtcNow - [DateTime]'1970-01-01').TotalMilliseconds); cpu = $null; ram = $null; gpu = $null; disk = $null; net = $null; procs = $null }
    $native = Initialize-VxLabNative
    # CPU per core + DPC/ISR
    if ($native) {
        $pt = [VxLab.Native]::ProcessorTimes()
        if ($null -ne $pt -and $null -ne $st.pt -and $st.pt.Count -eq $pt.Count) {
            $n = [int]($pt.Count / 5)
            $cores = New-Object System.Collections.Generic.List[double]
            $tsum = 0.0; $dsum = 0.0; $isum = 0.0; $all = 0.0
            for ($c = 0; $c -lt $n; $c++) {
                $tot = [double](($pt[$c * 5 + 1] - $st.pt[$c * 5 + 1]) + ($pt[$c * 5 + 2] - $st.pt[$c * 5 + 2]))
                if ($tot -le 0) { $cores.Add(0.0); continue }
                $idle = [double]($pt[$c * 5] - $st.pt[$c * 5])
                $load = [math]::Max(0.0, [math]::Min(100.0, 100.0 * (1.0 - $idle / $tot)))
                $cores.Add([math]::Round($load, 1)); $tsum += $load
                $dsum += ($pt[$c * 5 + 3] - $st.pt[$c * 5 + 3]); $isum += ($pt[$c * 5 + 4] - $st.pt[$c * 5 + 4]); $all += $tot
            }
            $sample.cpu = [ordered]@{ total = [math]::Round($tsum / [math]::Max(1, $n), 1); cores = $cores.ToArray(); dpc = $null; isr = $null }
            if ($all -gt 0) { $sample.cpu.dpc = [math]::Round(100.0 * $dsum / $all, 2); $sample.cpu.isr = [math]::Round(100.0 * $isum / $all, 2) }
        }
        $st.pt = $pt
        $mem = [VxLab.Native]::Memory()
        if ($null -ne $mem) { $sample.ram = [ordered]@{ totalGB = [math]::Round([double]$mem[0] / 1GB, 2); usedGB = [math]::Round(([double]$mem[0] - [double]$mem[1]) / 1GB, 2) } }
    }
    # GPU: NVIDIA through nvidia-smi (a single process streaming once a second), else Windows' GPU counters
    try { $sample.gpu = Get-VxLabGpuSample $st } catch { $sample.gpu = $null }
    # disk + network every second, processes every 2 s
    try { $sample.disk = Get-VxLabDiskSample $st $now } catch { $sample.disk = $null }
    try { $sample.net = Get-VxLabNetSample $st $now } catch { $sample.net = $null }
    if ($st.tick % 2 -eq 0 -or $null -eq $st.procs) { try { $st.procs = @(Get-VxLabTopProcesses $st $now) } catch { $st.procs = @() } }
    $sample.procs = $st.procs
    return $sample
}

function Get-VxNvidiaSmiPath {
    $cands = @([IO.Path]::Combine([IO.Path]::Combine([string]$env:SystemRoot, 'System32'), 'nvidia-smi.exe'))
    if ($env:ProgramFiles) { $cands += [IO.Path]::Combine([IO.Path]::Combine([IO.Path]::Combine([string]$env:ProgramFiles, 'NVIDIA Corporation'), 'NVSMI'), 'nvidia-smi.exe') }
    foreach ($c in $cands) { if ([IO.File]::Exists($c)) { return $c } }
    return $null
}

function Start-VxLabNvStream {
    $nv = $global:VxLabNv
    if ($null -ne $nv) { return $nv }
    $exe = Get-VxNvidiaSmiPath
    if (-not $exe) { $global:VxLabNv = @{ none = $true }; return $global:VxLabNv }
    $psi = New-Object System.Diagnostics.ProcessStartInfo
    $psi.FileName = $exe
    $psi.Arguments = '--query-gpu=name,utilization.gpu,memory.used,memory.total,temperature.gpu,clocks.gr,power.draw --format=csv,noheader,nounits -i 0 -lms 1000'
    $psi.UseShellExecute = $false
    $psi.CreateNoWindow = $true
    $psi.RedirectStandardOutput = $true
    $psi.RedirectStandardError = $true
    try {
        $p = [System.Diagnostics.Process]::Start($psi)
        $global:VxLabNv = @{ none = $false; p = $p; task = $p.StandardOutput.ReadLineAsync(); err = $p.StandardError.ReadToEndAsync(); last = $null }
    } catch { $global:VxLabNv = @{ none = $true } }
    return $global:VxLabNv
}

function Stop-VxLabNvStream {
    $nv = $global:VxLabNv
    if ($null -eq $nv) { return }
    if ($nv.p) { try { if (-not $nv.p.HasExited) { $nv.p.Kill() } } catch { $null = $_ }; try { $nv.p.Dispose() } catch { $null = $_ } }
    $global:VxLabNv = $null
}

function ConvertFrom-VxNvidiaLine([string]$Line) {
    $f = @($Line.Split(',') | ForEach-Object { $_.Trim() })
    if ($f.Count -lt 7) { return $null }
    $num = { param($s) $v = 0.0; if ([double]::TryParse([string]$s, [Globalization.NumberStyles]::Float, [Globalization.CultureInfo]::InvariantCulture, [ref]$v)) { return $v }; return $null }
    return [ordered]@{ name = $f[0]; load = (& $num $f[1]); vramUsedMB = (& $num $f[2]); vramTotalMB = (& $num $f[3]); tempC = (& $num $f[4]); clockMHz = (& $num $f[5]); powerW = (& $num $f[6]) }
}

function Get-VxLabGpuSample($St) {
    $lab = Get-VxLabShared
    $nv = Start-VxLabNvStream
    if (-not $nv.none) {
        # only completed reads are looked at (never .Result of a pending task)
        while ($null -ne $nv.task -and $nv.task.IsCompleted) {
            $line = $null
            if ($nv.task.Status -eq [System.Threading.Tasks.TaskStatus]::RanToCompletion) { $line = $nv.task.Result }
            if ($null -eq $line) { $nv.task = $null; break }
            $g = ConvertFrom-VxNvidiaLine $line
            if ($null -ne $g) { $nv.last = $g }
            $nv.task = $nv.p.StandardOutput.ReadLineAsync()
        }
        if ($null -ne $nv.last) {
            $lab.gpuInfo = [ordered]@{ name = [string]$nv.last.name; source = 'nvidia-smi'; note = '' }
            return [ordered]@{ load = $nv.last.load; vramUsedMB = $nv.last.vramUsedMB; vramTotalMB = $nv.last.vramTotalMB; tempC = $nv.last.tempC; clockMHz = $nv.last.clockMHz; powerW = $nv.last.powerW }
        }
        if ($null -eq $nv.task) { $nv.none = $true }
        else { return $null }
    }
    # every vendor: Windows' GPU engine counters (what Task Manager shows), every 2 s
    if ($St.tick % 2 -ne 0 -and $null -ne $St.gpuLast) { return $St.gpuLast }
    $eng = @(Get-CimInstance -ClassName Win32_PerfRawData_GPUPerformanceCounters_GPUEngine -ErrorAction Stop)
    $mem = @(Get-CimInstance -ClassName Win32_PerfRawData_GPUPerformanceCounters_GPUAdapterMemory -ErrorAction SilentlyContinue)
    $t = [Diagnostics.Stopwatch]::GetTimestamp()
    $cur = @{}
    foreach ($e in $eng) { $cur[[string]$e.Name] = [double]$e.RunningTime }
    $load = $null
    $luid = $null
    $best = 0.0
    foreach ($m in $mem) { if ([double]$m.DedicatedUsage -gt $best) { $best = [double]$m.DedicatedUsage; $luid = ([regex]::Match([string]$m.Name, 'luid_0x[0-9a-fA-F]+_0x[0-9a-fA-F]+')).Value } }
    if ($null -ne $St.gpuPrev) {
        $dt = ($t - [long]$St.gpuT) / [double][Diagnostics.Stopwatch]::Frequency * 1e7
        $types = @{}
        foreach ($k in $cur.Keys) {
            if (-not $St.gpuPrev.ContainsKey($k)) { continue }
            if ($luid -and $k -notmatch [regex]::Escape($luid)) { continue }
            $ty = ([regex]::Match($k, 'engtype_(.+)$')).Groups[1].Value
            $d = ($cur[$k] - [double]$St.gpuPrev[$k]) / $dt
            if ($types.ContainsKey($ty)) { $types[$ty] += $d } else { $types[$ty] = $d }
        }
        $mx = 0.0
        foreach ($v in $types.Values) { if ($v -gt $mx) { $mx = $v } }
        $load = [math]::Round([math]::Min(100.0, 100.0 * $mx), 0)
    }
    $St.gpuPrev = $cur
    $St.gpuT = $t
    $total = $null
    $p = $global:VxCtx.State.profile
    $g0 = @(Get-VxProp $p 'gpus' @())
    if ($g0.Count -gt 0 -and [double](Get-VxProp $g0[0] 'vramGB' 0) -gt 0) { $total = [int]([double](Get-VxProp $g0[0] 'vramGB' 0) * 1024) }
    $name = ''
    if ($g0.Count -gt 0) { $name = [string](Get-VxProp $g0[0] 'name' '') }
    $lab.gpuInfo = [ordered]@{ name = $name; source = 'windows'; note = 'Temperatur, Takt und Leistung liest VELOX nur bei NVIDIA-Karten (nvidia-smi). AMD und Intel geben das ohne Hersteller-Software nicht zuverlässig heraus.' }
    $St.gpuLast = [ordered]@{ load = $load; vramUsedMB = [int]($best / 1MB); vramTotalMB = $total; tempC = $null; clockMHz = $null; powerW = $null }
    return $St.gpuLast
}

function Get-VxLabDiskSample($St, [long]$Now) {
    $d = @(Get-CimInstance -ClassName Win32_PerfRawData_PerfDisk_PhysicalDisk -Filter "Name='_Total'" -ErrorAction Stop)
    if ($d.Count -eq 0) { return $null }
    $r = [double]$d[0].DiskReadBytesPersec; $w = [double]$d[0].DiskWriteBytesPersec
    $out = $null
    if ($null -ne $St.diskT) {
        $s = ($Now - [long]$St.diskT) / [double][Diagnostics.Stopwatch]::Frequency
        if ($s -gt 0) { $out = [ordered]@{ readMBs = [math]::Round(($r - [double]$St.diskR) / $s / 1MB, 1); writeMBs = [math]::Round(($w - [double]$St.diskW) / $s / 1MB, 1) } }
    }
    $St.diskR = $r; $St.diskW = $w; $St.diskT = $Now
    return $out
}

function Get-VxLabNetSample($St, [long]$Now) {
    $rx = 0.0; $tx = 0.0
    foreach ($ni in @([System.Net.NetworkInformation.NetworkInterface]::GetAllNetworkInterfaces())) {
        if ($ni.OperationalStatus -ne [System.Net.NetworkInformation.OperationalStatus]::Up) { continue }
        if ($ni.NetworkInterfaceType -eq [System.Net.NetworkInformation.NetworkInterfaceType]::Loopback -or $ni.NetworkInterfaceType -eq [System.Net.NetworkInformation.NetworkInterfaceType]::Tunnel) { continue }
        try { $s = $ni.GetIPStatistics(); $rx += [double]$s.BytesReceived; $tx += [double]$s.BytesSent } catch { $null = $_ }
    }
    $out = $null
    if ($null -ne $St.netT) {
        $sec = ($Now - [long]$St.netT) / [double][Diagnostics.Stopwatch]::Frequency
        if ($sec -gt 0) { $out = [ordered]@{ downMbit = [math]::Round([math]::Max(0, $rx - [double]$St.netR) * 8 / $sec / 1e6, 2); upMbit = [math]::Round([math]::Max(0, $tx - [double]$St.netX) * 8 / $sec / 1e6, 2) } }
    }
    $St.netR = $rx; $St.netX = $tx; $St.netT = $Now
    return $out
}

function Get-VxLabTopProcesses($St, [long]$Now) {
    $cpus = [Environment]::ProcessorCount
    $prev = $St.procPrev
    $cur = @{}
    $rows = New-Object System.Collections.ArrayList
    $sec = 0.0
    if ($null -ne $St.procT) { $sec = ($Now - [long]$St.procT) / [double][Diagnostics.Stopwatch]::Frequency }
    foreach ($p in @([Diagnostics.Process]::GetProcesses())) {
        try {
            if ($p.Id -eq 0) { continue }
            $ms = 0.0
            try { $ms = $p.TotalProcessorTime.TotalMilliseconds } catch { continue }
            $cur[$p.Id] = $ms
            $cpu = 0.0
            if ($null -ne $prev -and $prev.ContainsKey($p.Id) -and $sec -gt 0) { $cpu = 100.0 * ($ms - [double]$prev[$p.Id]) / ($sec * 1000.0 * $cpus) }
            [void]$rows.Add(@{ name = ($p.ProcessName + '.exe'); cpu = $cpu; ramMB = [int]($p.WorkingSet64 / 1MB) })
        } catch { $null = $_ } finally { $p.Dispose() }
    }
    $St.procPrev = $cur
    $St.procT = $Now
    # one row per program (Chrome has twenty processes)
    $by = @{}
    foreach ($r in $rows) {
        $k = $r.name.ToLowerInvariant()
        if ($by.ContainsKey($k)) { $by[$k].cpu += $r.cpu; $by[$k].ramMB += $r.ramMB } else { $by[$k] = @{ name = $r.name; cpu = $r.cpu; ramMB = $r.ramMB } }
    }
    return @($by.Values | Sort-Object -Property @{ Expression = { $_.cpu } }, @{ Expression = { $_.ramMB } } -Descending | Select-Object -First 6 | ForEach-Object { [ordered]@{ name = $_.name; cpu = [math]::Round([math]::Max(0, $_.cpu), 1); ramMB = [int]$_.ramMB } })
}

# ================================================================== game mode

function Get-VxGameSessionFile { return [IO.Path]::Combine((Get-VxLabDir), 'gamemode-session.json') }

function Add-VxGameLog([string]$Level, [string]$Msg) {
    $lab = Get-VxLabShared
    [void]$lab.log.Add([ordered]@{ t = (Get-Date).ToString('HH:mm:ss'); level = $Level; msg = $Msg })
    while ($lab.log.Count -gt 80) { $lab.log.RemoveAt(0) }
    Write-VxFileLog $Level ('Spielmodus: ' + $Msg)
}

function Get-VxGameModeDto([switch]$Lite) {
    $lab = Get-VxLabShared
    $s = $lab.session
    $rules = @(Get-VxLabRules)
    $enabled = @($rules | Where-Object { $_.enabled }).Count
    $act = $null
    if ($null -ne $s) {
        $act = [ordered]@{ game = [string]$s.game; exe = [string]$s.exe; since = [string]$s.started; simulated = [bool]$s.simulated; purges = [int]$s.purges; actions = @($s.actions.ToArray()) }
    }
    if ($Lite) { return [ordered]@{ active = ($null -ne $s); game = $(if ($null -ne $s) { [string]$s.game } else { $null }); since = $(if ($null -ne $s) { [string]$s.started } else { $null }); watching = ($enabled -gt 0) } }
    return [ordered]@{
        active = ($null -ne $s); session = $act; watching = ($enabled -gt 0); rulesEnabled = $enabled
        lastEnded = $lab.lastEnded; log = @($lab.log.ToArray()); running = (Test-VxLabServiceRunning)
        simGames = @($lab.simProcs.Keys | ForEach-Object { $_ + '.exe' })
    }
}

# Process names that run right now: @{ <lowercase name.exe> = @(pids) }.
function Get-VxLabProcessMap {
    $ctx = $global:VxCtx
    $map = @{}
    if ($ctx.Simulate) {
        $lab = Get-VxLabShared
        foreach ($k in @($lab.simProcs.Keys)) { $map[($k + '.exe').ToLowerInvariant()] = @([int]$lab.simProcs[$k]) }
        if (-not $ctx.Windows) { return $map }
    }
    foreach ($p in @([Diagnostics.Process]::GetProcesses())) {
        try {
            $k = ($p.ProcessName + '.exe').ToLowerInvariant()
            if ($map.ContainsKey($k)) { $map[$k] = @($map[$k]) + @($p.Id) } else { $map[$k] = @($p.Id) }
        } catch { $null = $_ } finally { $p.Dispose() }
    }
    return $map
}

function Find-VxLabRulePids($Rule, $Map) {
    $rx = '^' + (Get-VxLabExeRegex ([string]$Rule.exe)) + '$'
    $pids = @()
    $name = $null
    foreach ($k in $Map.Keys) { if ($k -match $rx) { $pids += @($Map[$k]); if (-not $name) { $name = $k } } }
    return @{ pids = $pids; name = $name }
}

# The watcher: one game session at a time; ends it when its game is gone or VELOX is closing.
function Invoke-VxGameWatch {
    $ctx = $global:VxCtx
    $lab = Get-VxLabShared
    $closing = ($null -ne $ctx.Life -and $null -ne $ctx.Life.shutdownAt)
    $s = $lab.session
    $rules = @(Get-VxLabRules | Where-Object { $_.enabled })
    if ($null -eq $s -and ($rules.Count -eq 0 -or $closing)) { return }
    $map = Get-VxLabProcessMap
    if ($null -ne $s) {
        if ($closing) { Stop-VxGameSession 'VELOX wird geschlossen'; return }
        $hit = Find-VxLabRulePids $s.rule $map
        if ($hit.pids.Count -eq 0) { Stop-VxGameSession 'Spiel beendet'; return }
        Invoke-VxGamePurgeCheck $s
        return
    }
    if ($lab.suppressExe) {
        $sup = @{ exe = [string]$lab.suppressExe }
        if ((Find-VxLabRulePids $sup $map).pids.Count -gt 0) { return }
        $lab.suppressExe = $null
    }
    foreach ($r in $rules) {
        $hit = Find-VxLabRulePids $r $map
        if ($hit.pids.Count -gt 0) { Start-VxGameSession $r $hit; return }
    }
}

function Save-VxGameSessionFile($S) {
    try {
        Write-VxJsonFile -Path (Get-VxGameSessionFile) -InputObject ([ordered]@{
                game = $S.game; exe = $S.exe; started = $S.started; simulated = $S.simulated; journalId = $S.journalId
                planBefore = $S.planBefore; planSet = $S.planSet; toast = $S.toast; suspended = @($S.suspended.ToArray()); timer = $S.timer
            })
    } catch { Write-VxFileLog 'warn' ('Spielmodus: Sitzungsdatei nicht geschrieben: ' + $_.Exception.Message) }
}

function Add-VxGameAction($S, [string]$Id, [string]$Label, [string]$Status, [string]$Note = '') {
    [void]$S.actions.Add([ordered]@{ id = $Id; label = $Label; status = $Status; note = $Note })
    $lvl = 'ok'
    if ($Status -eq 'fail') { $lvl = 'warn' } elseif ($Status -eq 'skip') { $lvl = 'info' }
    $msg = $Label
    if ($Note) { $msg += ' – ' + $Note }
    Add-VxGameLog $lvl $msg
}

function Get-VxProcessStartTicks([int]$ProcId) {
    try { $p = [Diagnostics.Process]::GetProcessById($ProcId); try { return $p.StartTime.ToUniversalTime().Ticks } finally { $p.Dispose() } } catch { return 0L }
}

function Start-VxGameSession($Rule, $Hit) {
    $ctx = $global:VxCtx
    $lab = Get-VxLabShared
    $sim = [bool]$ctx.Simulate
    $s = @{
        id = (New-VxRandomHex 4); rule = $Rule; game = [string]$Rule.name; exe = [string]$Rule.exe; pids = @($Hit.pids); started = (Get-VxNowIso)
        simulated = $sim; actions = [System.Collections.ArrayList]::Synchronized((New-Object System.Collections.ArrayList))
        journal = $null; journalId = $null; planBefore = $null; planSet = $null; toast = $null
        suspended = [System.Collections.ArrayList]::Synchronized((New-Object System.Collections.ArrayList)); timer = $false
        prio = @{}; aff = @{}; purges = 0; lastPurge = [DateTime]::MinValue; suppressed = $false
    }
    $lab.session = $s
    $pre = ''
    if ($sim) { $pre = 'Testmodus: ' }
    Add-VxGameLog 'info' ($pre + $s.game + ' gestartet – Spielmodus an.')
    $J = New-VxJournal 'gamemode' ('Spielmodus: ' + $s.game)
    $s.journal = $J
    $s.journalId = $J.id
    $cpu = $null
    try { $cpu = Get-VxLabCpuInfo } catch { $cpu = $null }
    # 1. power plan "Höchstleistung" (never on dual-CCD X3D: AMD needs "Ausbalanciert" there)
    if ($Rule.power) {
        try {
            if ($null -ne $cpu -and [string]$cpu.x3d -eq 'dual') {
                Add-VxGameAction $s 'power' 'Energieplan bleibt „Ausbalanciert“' 'skip' 'Dein Ryzen X3D mit zwei Chiplets braucht diesen Plan, damit Spiele auf den Cache-Kernen landen.'
            } else {
                $ctx.Cache.Remove('activePlan'); $ctx.Cache.Remove('planTable')
                $before = (Get-VxActivePlan).guid
                $high = Resolve-VxPlanGuid 'high'
                $ult = @(Get-VxPlanCandidates 'ultimate')
                if ($before -eq $high -or $ult -contains $before) { Add-VxGameAction $s 'power' 'Energieplan ist schon auf Leistung' 'skip' '' }
                else {
                    $null = Set-VxPlanJ $J $high 'gamemode'
                    $s.planBefore = $before; $s.planSet = $high
                    Add-VxGameAction $s 'power' 'Energieplan „Höchstleistung“' ($(if ($sim) { 'sim' } else { 'on' })) 'für diese Spielsitzung'
                }
            }
        } catch { Add-VxGameAction $s 'power' 'Energieplan' 'fail' (Get-VxErrorText $_) }
    }
    Save-VxGameSessionFile $s
    # 2. notifications quiet (Windows toast banners of the desktop user)
    if ($Rule.quiet) {
        try {
            $path = 'HKCU\Software\Microsoft\Windows\CurrentVersion\PushNotifications'
            $snap = Get-VxRegSnapshot $path 'ToastEnabled'
            $null = Set-VxRegJ $J $path 'ToastEnabled' 'DWord' 0 'gamemode'
            $s.toast = $snap
            Add-VxGameAction $s 'quiet' 'Benachrichtigungen stumm' ($(if ($sim) { 'sim' } else { 'on' })) 'Windows zeigt keine Banner, bis das Spiel endet'
        } catch { Add-VxGameAction $s 'quiet' 'Benachrichtigungen' 'fail' (Get-VxErrorText $_) }
    }
    Save-VxGameSessionFile $s
    # 3. priority + 4. X3D cache chiplet for every process of the game
    $prioClass = $null
    if ($Rule.priority -eq 'high') { $prioClass = [System.Diagnostics.ProcessPriorityClass]::High }
    elseif ($Rule.priority -eq 'abovenormal') { $prioClass = [System.Diagnostics.ProcessPriorityClass]::AboveNormal }
    $mask = $null
    if ($Rule.x3d -and $null -ne $cpu -and $cpu.dual -and $cpu.vcacheMask) { $mask = [Convert]::ToInt64(([string]$cpu.vcacheMask).Replace('0x', ''), 16) }
    if ($null -ne $prioClass -or $null -ne $mask) {
        $okP = 0; $okA = 0; $failMsg = ''
        foreach ($procId in @($s.pids)) {
            if ($sim) { $okP++; $okA++; continue }
            try {
                $p = [Diagnostics.Process]::GetProcessById([int]$procId)
                try {
                    if ($null -ne $prioClass) { $s.prio[[string]$procId] = [string]$p.PriorityClass; $p.PriorityClass = $prioClass; $okP++ }
                    if ($null -ne $mask) { $s.aff[[string]$procId] = [long]$p.ProcessorAffinity; $p.ProcessorAffinity = [IntPtr]$mask; $okA++ }
                } finally { $p.Dispose() }
            } catch { $failMsg = Get-VxErrorText $_ }
        }
        $label = 'Priorität „Hoch“'
        if ($Rule.priority -eq 'abovenormal') { $label = 'Priorität „Höher als normal“' }
        if ($null -ne $prioClass) {
            if ($okP -gt 0) { Add-VxGameAction $s 'priority' $label ($(if ($sim) { 'sim' } else { 'on' })) '' }
            else { Add-VxGameAction $s 'priority' $label 'fail' ('nicht erlaubt – oft schützt ein Anti-Cheat den Spielprozess. ' + $failMsg).Trim() }
        }
        if ($null -ne $mask) {
            if ($okA -gt 0) { Add-VxGameAction $s 'x3d' 'Spiel auf den Cache-Kernen (3D-V-Cache)' ($(if ($sim) { 'sim' } else { 'on' })) ('Threads ' + (@($cpu.ccds | Where-Object { $_.vcache })[0].firstThread) + '–' + (@($cpu.ccds | Where-Object { $_.vcache })[0].lastThread)) }
            else { Add-VxGameAction $s 'x3d' 'Cache-Kerne' 'fail' ('nicht erlaubt – oft schützt ein Anti-Cheat den Spielprozess. ' + $failMsg).Trim() }
        }
    } elseif ($Rule.x3d) { Add-VxGameAction $s 'x3d' 'Cache-Kerne' 'skip' 'nur bei Ryzen X3D mit zwei Chiplets nötig' }
    # 5. pause or close the apps the user picked
    if (@($Rule.apps).Count -gt 0) {
        $map = Get-VxLabProcessMap
        foreach ($a in @($Rule.apps)) {
            $k = ([string]$a.exe).ToLowerInvariant()
            if (Test-VxLabBlockedApp $k) { continue }
            $pids = @()
            if ($map.ContainsKey($k)) { $pids = @($map[$k]) }
            if ($sim -and $pids.Count -eq 0) { $pids = @(30000 + ((Get-VxShortHash $k).GetHashCode() -band 0xFFF)) }
            if ($pids.Count -eq 0) { Add-VxGameAction $s ('app:' + $k) ([string]$a.name + ' läuft nicht') 'skip' ''; continue }
            if ($a.mode -eq 'close') {
                $closed = 0
                foreach ($procId in $pids) {
                    if ($sim) { $closed++; continue }
                    try { $p = [Diagnostics.Process]::GetProcessById([int]$procId); try { if ($p.CloseMainWindow()) { $closed++ } } finally { $p.Dispose() } } catch { $null = $_ }
                }
                if (-not $sim) { Start-Sleep -Milliseconds 1500 }
                Add-VxGameAction $s ('app:' + $k) ([string]$a.name + ' geschlossen') ($(if ($sim) { 'sim' } elseif ($closed -gt 0) { 'on' } else { 'skip' })) 'VELOX startet es danach nicht von selbst neu; manche Apps laufen im Infobereich weiter'
            } else {
                $n = 0; $err = ''
                foreach ($procId in $pids) {
                    if ($sim) { [void]$s.suspended.Add([ordered]@{ pid = [int]$procId; name = [string]$a.name; start = 0 }); $n++; continue }
                    $ticks = Get-VxProcessStartTicks ([int]$procId)
                    if ($ticks -eq 0) { continue }
                    if (-not (Initialize-VxLabNative)) { $err = 'Systemfunktion fehlt'; break }
                    $rc = [VxLab.Native]::Suspend([int]$procId)
                    if ($rc -eq 0) { [void]$s.suspended.Add([ordered]@{ pid = [int]$procId; name = [string]$a.name; start = $ticks }); $n++ } else { $err = 'Windows hat es nicht erlaubt (Code ' + $rc + ')' }
                    Save-VxGameSessionFile $s
                }
                if ($n -gt 0) { Add-VxGameAction $s ('app:' + $k) ([string]$a.name + ' pausiert') ($(if ($sim) { 'sim' } else { 'on' })) 'läuft weiter, sobald das Spiel endet' }
                else { Add-VxGameAction $s ('app:' + $k) ([string]$a.name) 'fail' $err }
            }
        }
    }
    Save-VxGameSessionFile $s
    # 6. timer resolution 0.5 ms (only for VELOX itself on Windows 10 2004+ - the page says so)
    if ($Rule.timer) {
        if ($sim) { $s.timer = $true; Add-VxGameAction $s 'timer' 'Timer-Auflösung 0,5 ms angefordert' 'sim' '' }
        elseif (Initialize-VxLabNative) {
            $cur = [VxLab.Native]::SetTimerResolution(0.5, $true)
            if ($cur -gt 0) { $s.timer = $true; Add-VxGameAction $s 'timer' 'Timer-Auflösung angefordert' 'on' ('jetzt ' + (Format-VxNumber $cur 2) + ' ms') }
            else { Add-VxGameAction $s 'timer' 'Timer-Auflösung' 'fail' 'Windows hat abgelehnt' }
        }
    }
    if ($Rule.purge) { Add-VxGameAction $s 'purge' ('Standby-RAM leeren, wenn weniger als ' + (Format-VxNumber $Rule.purgeMB 0) + ' MB frei sind') ($(if ($sim) { 'sim' } else { 'on' })) 'wird alle 3 Sekunden geprüft' }
    Save-VxGameSessionFile $s
}

# Free (zero + free list) memory in MB, or $null.
function Get-VxLabFreeMemMB {
    $ctx = $global:VxCtx
    if (-not $ctx.Windows) { return $null }
    if (Initialize-VxLabNative) {
        $l = [VxLab.Native]::MemoryLists()
        if ($null -ne $l) { return [int](([double]$l[0] + [double]$l[1]) / 1MB) }
    }
    try {
        $m = @(Get-CimInstance -ClassName Win32_PerfRawData_PerfOS_Memory -ErrorAction Stop)[0]
        return [int]([double]$m.FreeAndZeroPageListBytes / 1MB)
    } catch { return $null }
}

function Invoke-VxGamePurgeCheck($S) {
    $r = $S.rule
    if (-not $r.purge -or $S.simulated) { return }
    if (([DateTime]::UtcNow - [DateTime]$S.lastPurge).TotalSeconds -lt 30) { return }
    $free = Get-VxLabFreeMemMB
    if ($null -eq $free -or $free -ge [int]$r.purgeMB) { return }
    if (-not (Initialize-VxLabNative)) { return }
    $S.lastPurge = [DateTime]::UtcNow
    $rc = [VxLab.Native]::PurgeStandby()
    if ($rc -eq 0) {
        $S.purges = [int]$S.purges + 1
        $after = Get-VxLabFreeMemMB
        $txt = ('Standby-Liste geleert: {0} MB frei' -f (Format-VxNumber $free 0))
        if ($null -ne $after) { $txt += (' → {0} MB' -f (Format-VxNumber $after 0)) }
        Add-VxGameLog 'ok' $txt
    } else { Add-VxGameLog 'warn' ('Standby-Liste konnte nicht geleert werden (Code ' + $rc + ').') }
}

# Reverts everything of the running session (reverse order), closes its journal.
function Stop-VxGameSession([string]$Reason) {
    $ctx = $global:VxCtx
    $lab = Get-VxLabShared
    $s = $lab.session
    if ($null -eq $s) { return }
    $sim = [bool]$s.simulated
    $notes = New-Object System.Collections.Generic.List[string]
    # apps
    foreach ($x in @($s.suspended.ToArray())) {
        if ($sim) { continue }
        $ticks = Get-VxProcessStartTicks ([int]$x.pid)
        if ($ticks -eq 0 -or ($x.start -and [long]$x.start -ne $ticks)) { continue }
        if (Initialize-VxLabNative) {
            $rc = [VxLab.Native]::Resume([int]$x.pid)
            if ($rc -ne 0) { $notes.Add([string]$x.name + ' konnte nicht fortgesetzt werden (Code ' + $rc + ')') }
        }
    }
    if ($s.suspended.Count -gt 0) { Add-VxGameLog 'ok' ('Pausierte Apps laufen wieder (' + (@($s.suspended.ToArray() | ForEach-Object { $_.name } | Select-Object -Unique) -join ', ') + ').') }
    # timer
    if ($s.timer -and -not $sim) { try { $null = [VxLab.Native]::SetTimerResolution(0.5, $false) } catch { $null = $_ } }
    # priority / affinity: only when the game still runs (VELOX closes before the game)
    if (-not $sim) {
        foreach ($k in @($s.prio.Keys)) { try { $p = [Diagnostics.Process]::GetProcessById([int]$k); try { $p.PriorityClass = [System.Diagnostics.ProcessPriorityClass]$s.prio[$k] } finally { $p.Dispose() } } catch { $null = $_ } }
        foreach ($k in @($s.aff.Keys)) { try { $p = [Diagnostics.Process]::GetProcessById([int]$k); try { $p.ProcessorAffinity = [IntPtr][long]$s.aff[$k] } finally { $p.Dispose() } } catch { $null = $_ } }
    }
    # notifications
    if ($null -ne $s.toast) {
        try {
            $path = 'HKCU\Software\Microsoft\Windows\CurrentVersion\PushNotifications'
            if ($s.toast.exists) { Set-VxRegValue $path 'ToastEnabled' ([string]$s.toast.kind) $s.toast.value } else { Remove-VxRegValue $path 'ToastEnabled' }
            Add-VxGameLog 'ok' 'Benachrichtigungen wieder wie vorher.'
        } catch { $notes.Add('Benachrichtigungen: ' + (Get-VxErrorText $_)) }
    }
    # power plan: back, unless someone changed it in the meantime
    if ($s.planSet) {
        try {
            $ctx.Cache.Remove('activePlan')
            $cur = (Get-VxActivePlan).guid
            if ($cur -eq $s.planSet) { Set-VxActivePlanGuid ([string]$s.planBefore); Add-VxGameLog 'ok' ('Energieplan wieder „' + (Get-VxPlanDisplayName ([string]$s.planBefore)) + '“.') }
            else { Add-VxGameLog 'info' 'Energieplan wurde inzwischen geändert – VELOX lässt ihn so.' }
        } catch { $notes.Add('Energieplan: ' + (Get-VxErrorText $_)) }
    }
    try { $null = Complete-VxJournal $s.journal } catch { $null = $_ }
    try { if ($sim) { Save-VxSim } } catch { $null = $_ }
    foreach ($n in $notes) { Add-VxGameLog 'warn' $n }
    $dur = 0
    try { $dur = [int]((Get-Date) - [DateTime]::ParseExact([string]$s.started, 'yyyy-MM-ddTHH:mm:ss', [Globalization.CultureInfo]::InvariantCulture)).TotalSeconds } catch { $dur = 0 }
    $lab.lastEnded = [ordered]@{ game = [string]$s.game; started = [string]$s.started; ended = (Get-VxNowIso); durationSec = $dur; reason = $Reason; purges = [int]$s.purges; simulated = $sim; actions = @($s.actions.ToArray()); problems = $notes.ToArray(); journalId = $s.journalId }
    Add-VxGameLog 'info' ($s.game + ': Spielmodus aus (' + $Reason + '), alles zurückgesetzt.')
    $lab.session = $null
    try { $f = Get-VxGameSessionFile; if ([IO.File]::Exists($f)) { [IO.File]::Delete($f) } } catch { $null = $_ }
}

# A session file left behind (VELOX was killed or Windows shut down mid-game): undo what is still
# active - resume paused apps, put the power plan and the notifications back.
function Restore-VxLeftoverGameSession {
    $ctx = $global:VxCtx
    $lab = Get-VxLabShared
    $f = Get-VxGameSessionFile
    if (-not [IO.File]::Exists($f)) { return }
    $d = Read-VxJsonFile $f
    $sim = [bool](Get-VxProp $d 'simulated' $false)
    if (-not $sim) {
        foreach ($x in @(Get-VxProp $d 'suspended' @())) {
            $ticks = Get-VxProcessStartTicks ([int]$x.pid)
            if ($ticks -ne 0 -and [long]$x.start -eq $ticks -and (Initialize-VxLabNative)) { $null = [VxLab.Native]::Resume([int]$x.pid) }
        }
    }
    $planSet = [string](Get-VxProp $d 'planSet' '')
    $planBefore = [string](Get-VxProp $d 'planBefore' '')
    if ($planSet -match '^[0-9a-f-]{36}$' -and $planBefore -match '^[0-9a-f-]{36}$') {
        try { $ctx.Cache.Remove('activePlan'); if ((Get-VxActivePlan).guid -eq $planSet) { Set-VxActivePlanGuid $planBefore } } catch { $null = $_ }
    }
    $t = Get-VxProp $d 'toast'
    if ($null -ne $t) {
        try {
            $path = 'HKCU\Software\Microsoft\Windows\CurrentVersion\PushNotifications'
            $cur = Get-VxRegValue $path 'ToastEnabled'
            if ($cur.exists -and [int]$cur.value -eq 0) {
                if ([bool](Get-VxProp $t 'exists' $false)) { Set-VxRegValue $path 'ToastEnabled' 'DWord' ([int](Get-VxProp $t 'value' 1)) } else { Remove-VxRegValue $path 'ToastEnabled' }
            }
        } catch { $null = $_ }
    }
    [IO.File]::Delete($f)
    $lab.lastEnded = [ordered]@{ game = [string](Get-VxProp $d 'game' ''); started = [string](Get-VxProp $d 'started' ''); ended = (Get-VxNowIso); durationSec = 0; reason = 'nach dem letzten Beenden von VELOX zurückgesetzt'; purges = 0; simulated = $sim; actions = @(); problems = @(); journalId = (Get-VxProp $d 'journalId') }
    Add-VxGameLog 'warn' ('Spielmodus von ' + [string](Get-VxProp $d 'game' '') + ' war beim letzten Beenden noch an – Apps, Energieplan und Benachrichtigungen sind zurückgesetzt.')
}
