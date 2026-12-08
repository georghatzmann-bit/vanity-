# VELOX - core/Lab.ps1
# Gaming Lab (docs/ARCHITECTURE.md section 7b): FPS benchmark with Intel PresentMon (downloaded on
# demand from the official GitHub release, pinned version, SHA-256 verified, MIT licence credited in
# the UI), the PresentMon CSV parser and frame statistics, saved runs and the VORHER/NACHHER
# comparison, the latency check, and the /api/lab/* routes. The live monitor and the game mode live
# in core/LabMon.ps1, the network checks in core/LabNet.ps1. Only function definitions.
#
# ------------------------------------------------------------------ Public API for other areas
# Stable - other areas (core/Tuner.ps1, the KI-Spiel-Tuner) call these. Renames keep a wrapper.
#   Invoke-VxLabBenchJob $Params        (inside a job runspace: uses $global:VxJob for progress/cancel)
#     params: exe (file name, required), pid?, name?, gameId?, seconds 5..300 (60), delay 0..30 (10),
#             label? (<= 40 chars), tag? (^[A-Za-z0-9:_.\-]{1,80}$, e.g. "tuner:gta5:round1:before"),
#             source? (^[a-z0-9-]{1,24}$, e.g. "tuner"; default "lab")
#     returns @{ run = <run> }; throws a German message (game not running, PresentMon missing, ...)
#     run = { id, created, label, tag, source, simulated, game:{ name, exe, process, id }, seconds,
#             stats:{ frames, durationSec, avgFps, low1, low01, p50, p90, p95, p99, p999, minFt, maxFt,
#                     stutters, stutterLimit, stutterPct, segFps[], segLow1[] },
#             insights:{ presentMode, presentModeShare, api, syncInterval, tearing, gpuBusyShare,
#                        displayMs, inputToPhotonMs, droppedPct }, notes:[{ id, tone, text }],
#             tool:{ name, version } }
#   Compare-VxLabRuns $Before $After  -> { verdict: better|worse|same, text, metrics:[{ id, label,
#             before, after, diffPct, noisePct, significant, better }], notes[], stutters, before, after }
#   Get-VxLabRun $Id [-Frames] / Get-VxLabRunList [-Tag <prefix>] / Set-VxLabRunLabel $Id $Label
#   Get-VxPresentMonStatus -> { installed, verified, simulated, version, name, vendor, license, ... }
#   Invoke-VxLabToolInstallJob $Params  (job "lab-tool-install": downloads + verifies PresentMon)

# ================================================================== paths + data

# Testmodus and real mode never share state: runs, rules and the game-mode session file live in
# <dataRoot>\lab (real) or <dataRoot>\lab-sim (Testmodus).
function Get-VxLabDir {
    $name = 'lab'
    if ($global:VxCtx.Simulate) { $name = 'lab-sim' }
    $d = Get-VxDataPath $name
    if (-not [IO.Directory]::Exists($d)) { [void][IO.Directory]::CreateDirectory($d) }
    return $d
}

function Get-VxLabRunsDir {
    $d = [IO.Path]::Combine((Get-VxLabDir), 'runs')
    if (-not [IO.Directory]::Exists($d)) { [void][IO.Directory]::CreateDirectory($d) }
    return $d
}

# data/lab/tools.json + data/lab/net.json, read once per process.
function Get-VxLabData {
    $ctx = $global:VxCtx
    if ($ctx.ContainsKey('LabData') -and $null -ne $ctx.LabData) { return $ctx.LabData }
    $out = @{ tools = $null; net = $null }
    foreach ($n in @('tools', 'net')) {
        $f = [IO.Path]::Combine([IO.Path]::Combine($ctx.DataDir, 'lab'), $n + '.json')
        # a test catalog (tests/fixtures/data) without its own lab folder uses the app's data
        if (-not [IO.File]::Exists($f)) { $f = [IO.Path]::Combine([IO.Path]::Combine([IO.Path]::Combine($ctx.AppRoot, 'data'), 'lab'), $n + '.json') }
        try { if ([IO.File]::Exists($f)) { $out[$n] = Read-VxJsonFile $f } } catch { Write-VxFileLog 'warn' ('Gaming Lab: ' + $n + '.json unlesbar: ' + $_.Exception.Message) }
    }
    $ctx.LabData = $out
    return $out
}

# Shared state of the Gaming Lab between the server thread, the job worker and the lab service
# runspace (core/LabMon.ps1): a synchronized hashtable inside the synchronized context.
function Get-VxLabShared {
    $ctx = $global:VxCtx
    if (-not $ctx.ContainsKey('Lab') -or $null -eq $ctx.Lab) {
        $ctx.Lab = [hashtable]::Synchronized(@{
                stop = $false; stopped = $false; monAsked = [DateTime]::MinValue; seq = 0
                samples = [System.Collections.ArrayList]::Synchronized((New-Object System.Collections.ArrayList))
                session = $null; lastEnded = $null; log = [System.Collections.ArrayList]::Synchronized((New-Object System.Collections.ArrayList))
                cmds = [System.Collections.Queue]::Synchronized((New-Object System.Collections.Queue))
                simProcs = [hashtable]::Synchronized(@{}); rules = $null; cpu = $null; restarts = 0; error = $null
            })
    }
    return $ctx.Lab
}

function Test-VxLabExeName([string]$Name) {
    return ($Name -match '^[A-Za-z0-9 ._()+\-]{1,80}\.exe$')
}

# ================================================================== PresentMon (download on demand)

function Get-VxPresentMonSpec {
    $t = (Get-VxLabData).tools
    if ($null -eq $t -or $null -eq (Get-VxProp $t 'presentmon')) { throw 'data/lab/tools.json fehlt – PresentMon ist nicht beschrieben.' }
    return $t.presentmon
}

# <dataRoot>\tools\presentmon\<version>. On Windows the folder gets an Administrators + SYSTEM only ACL
# when it is created: VELOX runs elevated and starts this exe, so a normal user process must not be
# able to swap it (the hash is checked again before every start as well).
function Get-VxPresentMonDir {
    $spec = Get-VxPresentMonSpec
    return [IO.Path]::Combine([IO.Path]::Combine((Get-VxDataPath 'tools'), 'presentmon'), [string]$spec.version)
}

function Get-VxPresentMonPath {
    $spec = Get-VxPresentMonSpec
    return [IO.Path]::Combine((Get-VxPresentMonDir), [string]$spec.file)
}

function Protect-VxAdminOnlyDir([string]$Path) {
    if (-not (Test-VxWindows)) { return }
    try {
        $acl = New-Object System.Security.AccessControl.DirectorySecurity
        $acl.SetAccessRuleProtection($true, $false)
        $inherit = [System.Security.AccessControl.InheritanceFlags]'ContainerInherit, ObjectInherit'
        foreach ($sid in @('S-1-5-32-544', 'S-1-5-18')) {
            $id = New-Object System.Security.Principal.SecurityIdentifier($sid)
            $acl.AddAccessRule((New-Object System.Security.AccessControl.FileSystemAccessRule($id, [System.Security.AccessControl.FileSystemRights]::FullControl, $inherit, [System.Security.AccessControl.PropagationFlags]::None, [System.Security.AccessControl.AccessControlType]::Allow)))
        }
        Set-Acl -LiteralPath $Path -AclObject $acl -ErrorAction Stop
    } catch { Write-VxLog 'warn' ('Zugriffsrechte für den Werkzeug-Ordner konnten nicht gesetzt werden: ' + $_.Exception.Message) }
}

function Get-VxStreamSha256($Stream) {
    $sha = [System.Security.Cryptography.SHA256]::Create()
    try { return (([BitConverter]::ToString($sha.ComputeHash($Stream))).Replace('-', '').ToLowerInvariant()) } finally { $sha.Dispose() }
}

function Get-VxFileSha256([string]$Path) {
    $fs = [IO.File]::Open($Path, [IO.FileMode]::Open, [IO.FileAccess]::Read, [IO.FileShare]::Read)
    try { return (Get-VxStreamSha256 $fs) } finally { $fs.Dispose() }
}

# Opens the exe for reading WITHOUT write/delete sharing, checks its SHA-256 and returns the open
# stream: while it stays open nobody can replace or rename the file, so what runs is what was
# checked. The caller disposes it after the process has started. $null when missing or wrong.
function Open-VxVerifiedExe([string]$Path, [string]$Sha256) {
    if (-not [IO.File]::Exists($Path)) { return $null }
    $fs = [IO.File]::Open($Path, [IO.FileMode]::Open, [IO.FileAccess]::Read, [IO.FileShare]::Read)
    $ok = $false
    try {
        $h = Get-VxStreamSha256 $fs
        $ok = ($h -eq $Sha256.ToLowerInvariant())
    } finally { if (-not $ok) { $fs.Dispose() } }
    if (-not $ok) { return $null }
    return $fs
}

# { installed, verified, version, name, vendor, license, licenseUrl, home, url, size, simulated }
function Get-VxPresentMonStatus {
    $ctx = $global:VxCtx
    $spec = Get-VxPresentMonSpec
    $installed = $false
    $verified = $false
    $simulated = $false
    $path = Get-VxPresentMonPath
    if ($ctx.Simulate -and -not ($ctx.ContainsKey('LabDownloadTest') -and $ctx.LabDownloadTest)) {
        $simulated = $true
        $installed = [bool]$ctx.Sim['labPresentMon']
        $verified = $installed
    } elseif ([IO.File]::Exists($path)) {
        $installed = $true
        $c = $ctx.Cache
        $key = 'labPmHash|' + (New-Object IO.FileInfo($path)).LastWriteTimeUtc.Ticks
        if (-not $c.ContainsKey($key)) {
            try { $c[$key] = ((Get-VxFileSha256 $path) -eq ([string]$spec.sha256).ToLowerInvariant()) } catch { $c[$key] = $false }
        }
        $verified = [bool]$c[$key]
    }
    return [ordered]@{
        installed = $installed; verified = $verified; simulated = $simulated
        name = [string]$spec.name; vendor = [string]$spec.vendor; version = [string]$spec.version
        license = [string]$spec.license; licenseUrl = [string]$spec.licenseUrl; copyright = [string](Get-VxProp $spec 'copyright' '')
        home = [string]$spec.home; url = [string]$spec.url; size = [long]$spec.size; sha256 = [string]$spec.sha256
    }
}

# Downloads $Url to $Dest through a .part file with a size cap, progress, cancel and timeout, then
# compares the SHA-256. Throws a German message on any failure (the .part file is removed).
function Save-VxVerifiedDownload([string]$Url, [string]$Dest, [string]$Sha256, [long]$MaxBytes, [string]$What, [int]$TimeoutSec = 120) {
    if ($Url -notmatch '^https://' -and -not ($global:VxCtx.Simulate -and $Url -match '^http://127\.0\.0\.1:\d+/')) { throw ($What + ': nur HTTPS-Downloads sind erlaubt.') }
    $part = $Dest + '.part'
    $sw = [Diagnostics.Stopwatch]::StartNew()
    $resp = $null
    $out = $null
    $total = 0L
    try {
        $req = [System.Net.HttpWebRequest][System.Net.WebRequest]::Create($Url)
        $req.Method = 'GET'
        $req.Timeout = 30000
        $req.ReadWriteTimeout = 30000
        $req.UserAgent = 'VELOX'
        $req.AllowAutoRedirect = $true
        $req.MaximumAutomaticRedirections = 5
        try { $resp = $req.GetResponse() } catch {
            throw ($What + ' konnte nicht geladen werden: ' + $_.Exception.Message + ' Prüfe deine Internetverbindung (oder ob eine Firewall GitHub blockiert).')
        }
        $len = [long]$resp.ContentLength
        if ($len -gt $MaxBytes) { throw ($What + ': die Datei ist größer als erwartet – abgebrochen.') }
        $in = $resp.GetResponseStream()
        $out = [IO.File]::Open($part, [IO.FileMode]::Create, [IO.FileAccess]::Write, [IO.FileShare]::None)
        $buf = New-Object byte[] 65536
        while ($true) {
            Test-VxCancel
            if ($sw.Elapsed.TotalSeconds -gt $TimeoutSec) { throw ($What + ': Zeitüberschreitung beim Laden.') }
            $n = $in.Read($buf, 0, $buf.Length)
            if ($n -le 0) { break }
            $total += $n
            if ($total -gt $MaxBytes) { throw ($What + ': die Datei ist größer als erwartet – abgebrochen.') }
            $out.Write($buf, 0, $n)
            $p = 0.1
            if ($len -gt 0) { $p = 0.1 + 0.75 * ($total / $len) }
            Set-VxProgress $p ('{0} wird geladen – {1} von {2}' -f $What, (Format-VxBytes $total), (Format-VxBytes ([math]::Max($len, $total))))
        }
        $out.Dispose(); $out = $null
        Set-VxProgress 0.9 'Prüfsumme (SHA-256) wird geprüft …'
        $h = Get-VxFileSha256 $part
        if ($h -ne $Sha256.ToLowerInvariant()) {
            throw ($What + ': die Prüfsumme stimmt nicht (erwartet ' + $Sha256.Substring(0, 12) + '…, bekommen ' + $h.Substring(0, 12) + '…). Die Datei wurde verworfen und nicht gestartet.')
        }
        if ([IO.File]::Exists($Dest)) { [IO.File]::Delete($Dest) }
        [IO.File]::Move($part, $Dest)
        return [ordered]@{ bytes = $total; sha256 = $h; ms = [int]$sw.ElapsedMilliseconds }
    } finally {
        if ($null -ne $out) { try { $out.Dispose() } catch { $null = $_ } }
        if ($null -ne $resp) { try { $resp.Close() } catch { $null = $_ } }
        if ([IO.File]::Exists($part)) { try { [IO.File]::Delete($part) } catch { $null = $_ } }
    }
}

# Job lab-tool-install { tool: 'presentmon' }
function Invoke-VxLabToolInstallJob($Params) {
    $ctx = $global:VxCtx
    $spec = Get-VxPresentMonSpec
    $what = 'PresentMon ' + [string]$spec.version
    if ($ctx.Simulate -and -not ($ctx.ContainsKey('LabDownloadTest') -and $ctx.LabDownloadTest)) {
        foreach ($p in @(0.2, 0.5, 0.8)) { Test-VxCancel; Set-VxProgress $p ($what + ' wird geladen (Testmodus) …'); Start-Sleep -Milliseconds 120 }
        $ctx.Sim['labPresentMon'] = $true
        Save-VxSim
        Write-VxLog 'ok' ('Testmodus: ' + $what + ' gilt als geladen – es wurde nichts heruntergeladen.')
        return [ordered]@{ ok = $true; simulated = $true; tool = (Get-VxPresentMonStatus) }
    }
    $dir = Get-VxPresentMonDir
    $isNew = -not [IO.Directory]::Exists($dir)
    if ($isNew) {
        [void][IO.Directory]::CreateDirectory($dir)
        if (-not $ctx.Simulate) { Protect-VxAdminOnlyDir ([IO.Path]::GetDirectoryName($dir)) }
    }
    $dest = Get-VxPresentMonPath
    $url = [string]$spec.url
    Write-VxLog 'info' ('Lade ' + $what + ' von der offiziellen GitHub-Seite: ' + $url)
    Set-VxProgress 0.05 ($what + ' wird geladen …')
    $r = Save-VxVerifiedDownload $url $dest ([string]$spec.sha256) ([long]([long]$spec.size * 2 + 65536)) $what
    $ctx.Cache.Clear()
    Write-VxLog 'ok' ('{0} geladen ({1}) und geprüft: SHA-256 stimmt.' -f $what, (Format-VxBytes $r.bytes))
    return [ordered]@{ ok = $true; simulated = $false; tool = (Get-VxPresentMonStatus); bytes = $r.bytes }
}

# ================================================================== PresentMon CSV

function ConvertTo-VxLabDouble([string]$Text) {
    $v = 0.0
    if ([string]::IsNullOrEmpty($Text) -or $Text -eq 'NA') { return $null }
    if ([double]::TryParse($Text, [Globalization.NumberStyles]::Float, [Globalization.CultureInfo]::InvariantCulture, [ref]$v)) { return $v }
    return $null
}

# Parses a PresentMon CSV (default 2.x columns; the 1.x and --v2_metrics names are understood too).
# Frames are grouped per process + swap chain; the group with the most frames is the game (an overlay
# that draws its own swap chain has far fewer). -Process limits the result to one exe name.
# Returns @{ ok; error; frames(double[] ms); process; pid; swapChain; columns; groups; rows; insights }
function ConvertFrom-VxPresentMonCsv([string]$Text, [string]$Process = '') {
    $res = @{ ok = $false; error = ''; frames = @(); process = ''; pid = 0; swapChain = ''; groups = 0; rows = 0; insights = [ordered]@{}; columns = @() }
    if ([string]::IsNullOrWhiteSpace($Text)) { $res.error = 'Die Messung hat keine Daten geliefert.'; return $res }
    $lines = $Text.Replace("`r", '').Split("`n")
    $hi = -1
    for ($i = 0; $i -lt [math]::Min(20, $lines.Count); $i++) { if ($lines[$i].TrimStart([char]0xFEFF) -match '^Application,') { $hi = $i; break } }
    if ($hi -lt 0) { $res.error = 'Die Messdatei hat ein unbekanntes Format (keine PresentMon-Kopfzeile).'; return $res }
    $cols = $lines[$hi].TrimStart([char]0xFEFF).Split(',')
    $res.columns = $cols
    $idx = @{}
    for ($c = 0; $c -lt $cols.Count; $c++) { $idx[$cols[$c].Trim().ToLowerInvariant()] = $c }
    $pick = {
        param([string[]]$names)
        foreach ($n in $names) { if ($idx.ContainsKey($n.ToLowerInvariant())) { return [int]$idx[$n.ToLowerInvariant()] } }
        return -1
    }
    $iApp = & $pick @('Application')
    $iPid = & $pick @('ProcessID')
    $iSc = & $pick @('SwapChainAddress')
    $iFt = & $pick @('MsBetweenPresents', 'FrameTime')
    $iMode = & $pick @('PresentMode')
    $iRt = & $pick @('PresentRuntime', 'Runtime')
    $iSync = & $pick @('SyncInterval')
    $iTear = & $pick @('AllowsTearing')
    $iGpu = & $pick @('MsGPUBusy', 'GPUBusy', 'msGPUActive')
    $iDisp = & $pick @('MsUntilDisplayed', 'msUntilDisplayed')
    $iDispChange = & $pick @('MsBetweenDisplayChange', 'msBetweenDisplayChange', 'DisplayedTime')
    $iInput = & $pick @('MsAllInputToPhotonLatency', 'AllInputToPhotonLatency')
    if ($iApp -lt 0 -or $iPid -lt 0 -or $iFt -lt 0) { $res.error = 'In der Messdatei fehlen Spalten (Application, ProcessID oder MsBetweenPresents).'; return $res }
    $want = ''
    if ($Process) { $want = ([IO.Path]::GetFileName($Process)).ToLowerInvariant() }
    $groups = @{}
    $n = $cols.Count
    # hot loop: no function calls per row (PowerShell function calls cost ~50 us each)
    $sty = [Globalization.NumberStyles]::Float
    $inv = [Globalization.CultureInfo]::InvariantCulture
    $v = 0.0
    $g = $null
    $lastKey = $null
    for ($i = $hi + 1; $i -lt $lines.Count; $i++) {
        $line = $lines[$i]
        if ($line.Length -lt 3) { continue }
        $f = $line.Split(',')
        if ($f.Count -lt $n) { continue }
        if ($want -and $f[$iApp].ToLowerInvariant() -ne $want) { continue }
        if (-not [double]::TryParse($f[$iFt], $sty, $inv, [ref]$v)) { continue }
        $ft = $v
        if ($ft -le 0 -or $ft -gt 5000) { continue }
        $sc = ''
        if ($iSc -ge 0) { $sc = $f[$iSc] }
        $key = $f[$iPid] + '|' + $sc
        if ($key -ne $lastKey) {
            $g = $groups[$key]
            if ($null -eq $g) {
                $g = @{ app = $f[$iApp]; pid = $f[$iPid]; sc = $sc; ft = (New-Object System.Collections.Generic.List[double]); gpu = (New-Object System.Collections.Generic.List[double])
                    disp = (New-Object System.Collections.Generic.List[double]); input = (New-Object System.Collections.Generic.List[double]); modes = @{}; rt = @{}; sync = @{}; tear = 0; dropped = 0 }
                $groups[$key] = $g
            }
            $lastKey = $key
        }
        $g.ft.Add($ft)
        # present mode / API / sync interval: every 4th frame is plenty for the shares
        if (($g.ft.Count -band 3) -eq 1) {
            if ($iMode -ge 0) { $m = $f[$iMode]; if ($g.modes.ContainsKey($m)) { $g.modes[$m]++ } else { $g.modes[$m] = 1 } }
            if ($iRt -ge 0) { $r = $f[$iRt]; if ($g.rt.ContainsKey($r)) { $g.rt[$r]++ } else { $g.rt[$r] = 1 } }
            if ($iSync -ge 0) { $s = $f[$iSync]; if ($g.sync.ContainsKey($s)) { $g.sync[$s]++ } else { $g.sync[$s] = 1 } }
            if ($iTear -ge 0 -and $f[$iTear] -eq '1') { $g.tear += 4 }
        }
        if ($iGpu -ge 0 -and [double]::TryParse($f[$iGpu], $sty, $inv, [ref]$v) -and $v -ge 0) { $g.gpu.Add($v / $ft) }
        if ($iDisp -ge 0 -and [double]::TryParse($f[$iDisp], $sty, $inv, [ref]$v) -and $v -gt 0) { $g.disp.Add($v) }
        if ($iDispChange -ge 0 -and $f[$iDispChange] -eq 'NA') { $g.dropped++ }
        if ($iInput -ge 0 -and [double]::TryParse($f[$iInput], $sty, $inv, [ref]$v) -and $v -gt 0) { $g.input.Add($v) }
        $res.rows++
    }
    $res.groups = $groups.Count
    if ($groups.Count -eq 0) {
        $res.error = 'Keine Frames aufgezeichnet. Lief das Spiel im Vordergrund und hat es Bilder ausgegeben (nicht minimiert, nicht im Ladebildschirm)?'
        return $res
    }
    $best = $null
    foreach ($g in $groups.Values) { if ($null -eq $best -or $g.ft.Count -gt $best.ft.Count) { $best = $g } }
    $top = {
        param($h)
        $k = $null; $v = -1; $sum = 0
        foreach ($e in $h.GetEnumerator()) { $sum += [int]$e.Value; if ([int]$e.Value -gt $v) { $v = [int]$e.Value; $k = [string]$e.Key } }
        $share = 0.0
        if ($sum -gt 0) { $share = [math]::Round($v / $sum, 3) }
        return @{ key = $k; share = $share }
    }
    $mode = & $top $best.modes
    $rt = & $top $best.rt
    $sync = & $top $best.sync
    $cnt = $best.ft.Count
    $gpuShare = $null
    if ($best.gpu.Count -ge [math]::Max(10, [int]($cnt / 4))) { $gpuShare = [math]::Round((Get-VxMedian $best.gpu.ToArray()), 3) }
    $dispMs = $null
    if ($best.disp.Count -ge 10) { $dispMs = [math]::Round((Get-VxMedian $best.disp.ToArray()), 2) }
    $inputMs = $null
    if ($best.input.Count -ge 5) { $inputMs = [math]::Round((Get-VxMedian $best.input.ToArray()), 1) }
    $res.insights = [ordered]@{
        presentMode = $mode.key; presentModeShare = $mode.share; api = $rt.key
        syncInterval = $sync.key; tearing = ($best.tear -gt ($cnt / 2))
        gpuBusyShare = $gpuShare; displayMs = $dispMs; inputToPhotonMs = $inputMs
        droppedPct = [math]::Round(100.0 * $best.dropped / [math]::Max(1, $cnt), 1)
    }
    $res.frames = $best.ft.ToArray()
    $res.process = [string]$best.app
    $res.pid = [int](ConvertTo-VxLabDouble $best.pid)
    $res.swapChain = [string]$best.sc
    $res.ok = $true
    return $res
}

function Get-VxMedian([double[]]$Values) {
    if ($null -eq $Values -or $Values.Count -eq 0) { return 0.0 }
    $a = [double[]]$Values.Clone()
    [Array]::Sort($a)
    $m = [int][math]::Floor($a.Count / 2)
    if ($a.Count % 2 -eq 1) { return $a[$m] }
    return (($a[$m - 1] + $a[$m]) / 2.0)
}

# Nearest-rank percentile of an ascending sorted array (P in 0..100).
function Get-VxPercentileSorted([double[]]$Sorted, [double]$P) {
    $n = $Sorted.Count
    if ($n -eq 0) { return 0.0 }
    $rank = [int][math]::Ceiling($P / 100.0 * $n)
    if ($rank -lt 1) { $rank = 1 }
    if ($rank -gt $n) { $rank = $n }
    return $Sorted[$rank - 1]
}

# "x % low" = the average of the slowest x % of all frames, as FPS (the CapFrameX / reviewer
# definition; at least one frame).
function Get-VxLowFps([double[]]$SortedAsc, [double]$Share) {
    $n = $SortedAsc.Count
    if ($n -eq 0) { return 0.0 }
    $k = [int][math]::Floor($n * $Share)
    if ($k -lt 1) { $k = 1 }
    $sum = 0.0
    for ($i = $n - $k; $i -lt $n; $i++) { $sum += $SortedAsc[$i] }
    return (1000.0 / ($sum / $k))
}

# A "Ruckler" = a frame that takes at least twice the median AND at least 10 ms longer than it (a
# visible hitch, not ordinary frame-time noise).
function Get-VxStutterLimit([double]$Median) {
    return [math]::Max(2.0 * $Median, $Median + 10.0)
}

# Frame statistics of one run. Frame times in ms (present to present).
function Get-VxFrameStats([double[]]$FrameTimes) {
    $n = $FrameTimes.Count
    if ($n -eq 0) { return $null }
    $sorted = [double[]]$FrameTimes.Clone()
    [Array]::Sort($sorted)
    $sum = 0.0
    foreach ($x in $FrameTimes) { $sum += $x }
    $median = Get-VxPercentileSorted $sorted 50
    $limit = Get-VxStutterLimit $median
    $stutters = 0
    $stutterMs = 0.0
    foreach ($x in $FrameTimes) { if ($x -ge $limit) { $stutters++; $stutterMs += $x } }
    # six equal-time segments: their spread is the run's own measurement noise (Compare-VxLabRuns)
    $segFps = New-Object System.Collections.Generic.List[double]
    $segLow = New-Object System.Collections.Generic.List[double]
    $segLen = $sum / 6.0
    $acc = 0.0
    $cur = New-Object System.Collections.Generic.List[double]
    foreach ($x in $FrameTimes) {
        $cur.Add($x); $acc += $x
        if ($acc -ge $segLen -and $segFps.Count -lt 5) {
            $a = $cur.ToArray(); $s = 0.0; foreach ($y in $a) { $s += $y }
            [Array]::Sort($a)
            $segFps.Add(1000.0 * $a.Count / $s); $segLow.Add((Get-VxLowFps $a 0.01))
            $cur.Clear(); $acc = 0.0
        }
    }
    if ($cur.Count -gt 0) {
        $a = $cur.ToArray(); $s = 0.0; foreach ($y in $a) { $s += $y }
        [Array]::Sort($a)
        $segFps.Add(1000.0 * $a.Count / $s); $segLow.Add((Get-VxLowFps $a 0.01))
    }
    $r2 = { param($v, $d) return [math]::Round([double]$v, $d) }
    return [ordered]@{
        frames = $n
        durationSec = (& $r2 ($sum / 1000.0) 2)
        avgFps = (& $r2 (1000.0 * $n / $sum) 1)
        low1 = (& $r2 (Get-VxLowFps $sorted 0.01) 1)
        low01 = (& $r2 (Get-VxLowFps $sorted 0.001) 1)
        p50 = (& $r2 $median 2)
        p90 = (& $r2 (Get-VxPercentileSorted $sorted 90) 2)
        p95 = (& $r2 (Get-VxPercentileSorted $sorted 95) 2)
        p99 = (& $r2 (Get-VxPercentileSorted $sorted 99) 2)
        p999 = (& $r2 (Get-VxPercentileSorted $sorted 99.9) 2)
        minFt = (& $r2 $sorted[0] 2)
        maxFt = (& $r2 $sorted[$n - 1] 2)
        stutters = $stutters
        stutterLimit = (& $r2 $limit 2)
        stutterPct = (& $r2 (100.0 * $stutterMs / $sum) 2)
        segFps = @($segFps.ToArray() | ForEach-Object { [math]::Round($_, 2) })
        segLow1 = @($segLow.ToArray() | ForEach-Object { [math]::Round($_, 2) })
    }
}

# Relative standard error (%) of the segment means of one run.
function Get-VxSegmentNoise($Values) {
    $v = @($Values | ForEach-Object { [double]$_ })
    if ($v.Count -lt 2) { return 0.0 }
    $mean = 0.0; foreach ($x in $v) { $mean += $x }; $mean /= $v.Count
    if ($mean -le 0) { return 0.0 }
    $ss = 0.0; foreach ($x in $v) { $ss += ($x - $mean) * ($x - $mean) }
    $sd = [math]::Sqrt($ss / ($v.Count - 1))
    return (100.0 * ($sd / [math]::Sqrt($v.Count)) / $mean)
}

# VORHER/NACHHER: per metric the change in % and whether it is bigger than the measurement noise.
# Noise = 2 x the combined standard error of both runs' segment values (~95 %), but never below
# what games vary between two identical runs anyway (2 % for average FPS, 4 % for the 1 % low).
function Compare-VxLabRuns($Before, $After) {
    $sa = $Before.stats; $sb = $After.stats
    $metric = {
        param([string]$id, [string]$label, $va, $vb, $segA, $segB, [double]$floor, [bool]$higherIsBetter)
        $a = [double]$va; $b = [double]$vb
        $diff = 0.0
        if ($a -gt 0) { $diff = 100.0 * ($b - $a) / $a }
        $noise = 2.0 * [math]::Sqrt([math]::Pow((Get-VxSegmentNoise $segA), 2) + [math]::Pow((Get-VxSegmentNoise $segB), 2))
        if ($noise -lt $floor) { $noise = $floor }
        $sig = ([math]::Abs($diff) -gt $noise)
        $better = $null
        if ($sig) { $better = (($diff -gt 0) -eq $higherIsBetter) }
        return [ordered]@{ id = $id; label = $label; before = $a; after = $b; diffPct = [math]::Round($diff, 1); noisePct = [math]::Round($noise, 1); significant = $sig; better = $better }
    }
    $m = @(
        (& $metric 'avgFps' 'Ø FPS' $sa.avgFps $sb.avgFps $sa.segFps $sb.segFps 2.0 $true),
        (& $metric 'low1' '1 % Low' $sa.low1 $sb.low1 $sa.segLow1 $sb.segLow1 4.0 $true),
        (& $metric 'low01' '0,1 % Low' $sa.low01 $sb.low01 $sa.segLow1 $sb.segLow1 8.0 $true)
    )
    $main = $m[0]
    $de = { param([double]$v) return (Format-VxNumber ([math]::Abs($v)) 1) }
    if (-not $main.significant) {
        $verdict = 'same'
        $text = ('Unterschied innerhalb der Messschwankung (± {0} %) – kein messbarer Effekt.' -f (& $de $main.noisePct))
    } elseif ($main.better) {
        $verdict = 'better'
        $text = ('Nachher im Schnitt {0} % mehr FPS – deutlich mehr als die Messschwankung (± {1} %).' -f (& $de $main.diffPct), (& $de $main.noisePct))
    } else {
        $verdict = 'worse'
        $text = ('Nachher im Schnitt {0} % weniger FPS – mehr als die Messschwankung (± {1} %).' -f (& $de $main.diffPct), (& $de $main.noisePct))
    }
    $notes = New-Object System.Collections.Generic.List[string]
    $ga = [string](Get-VxProp (Get-VxProp $Before 'game') 'exe' '')
    $gb = [string](Get-VxProp (Get-VxProp $After 'game') 'exe' '')
    if ($ga -and $gb -and $ga -ne $gb) { $notes.Add('Zwei verschiedene Spiele – der Vergleich sagt so nichts aus.') }
    if ([math]::Abs([double]$sa.durationSec - [double]$sb.durationSec) -gt [math]::Max(5, 0.25 * [double]$sa.durationSec)) { $notes.Add('Die Messungen sind unterschiedlich lang – nimm für einen fairen Vergleich dieselbe Dauer.') }
    if ([bool](Get-VxProp $Before 'simulated' $false) -or [bool](Get-VxProp $After 'simulated' $false)) { $notes.Add('Testmodus: Beispieldaten, keine echte Messung.') }
    $low = $m[1]
    if ($low.significant -and -not $main.significant) {
        if ($low.better) { $notes.Add(('Die 1 % Lows sind aber um {0} % gestiegen – es ruckelt seltener.' -f (& $de $low.diffPct))) }
        else { $notes.Add(('Die 1 % Lows sind aber um {0} % gefallen – es ruckelt öfter.' -f (& $de $low.diffPct))) }
    }
    $stA = [int]$sa.stutters; $stB = [int]$sb.stutters
    return [ordered]@{
        verdict = $verdict; text = $text; metrics = $m; notes = $notes.ToArray()
        stutters = [ordered]@{ before = $stA; after = $stB }
        before = [string]$Before.id; after = [string]$After.id
    }
}

# Insight lines for a run (German, honest, only what the data shows).
function Get-VxRunInsightTexts($Insights, $Stats) {
    $out = New-Object System.Collections.ArrayList
    $mode = [string](Get-VxProp $Insights 'presentMode' '')
    if ($mode -match '^Hardware') { [void]$out.Add([ordered]@{ id = 'mode'; tone = 'good'; text = ('Ausgabe: „' + $mode + '“ – das Spiel umgeht den Desktop-Compositor, so wenig Verzögerung wie möglich.') }) }
    elseif ($mode -match '^Composed') { [void]$out.Add([ordered]@{ id = 'mode'; tone = 'info'; text = ('Ausgabe: „' + $mode + '“ – das Bild läuft über den Desktop (Fenstermodus). Vollbild oder ein randloses Fenster mit „Independent Flip“ spart meist ein paar Millisekunden.') }) }
    elseif ($mode) { [void]$out.Add([ordered]@{ id = 'mode'; tone = 'info'; text = ('Ausgabe: „' + $mode + '“.') }) }
    $g = Get-VxProp $Insights 'gpuBusyShare'
    if ($null -ne $g) {
        $pct = [int][math]::Round(100 * [double]$g)
        if ([double]$g -ge 0.9) { [void]$out.Add([ordered]@{ id = 'limit'; tone = 'info'; text = ('Grafikkarte zu ' + $pct + ' % der Frame-Zeit beschäftigt: GPU-Limit. Mehr FPS bringen hier vor allem niedrigere Grafikeinstellungen oder Auflösung – Windows-Tweaks kaum.') }) }
        elseif ([double]$g -le 0.75) { [void]$out.Add([ordered]@{ id = 'limit'; tone = 'info'; text = ('Grafikkarte nur zu ' + $pct + ' % der Frame-Zeit beschäftigt: Prozessor oder Spiel-Engine bremsen (CPU-Limit) – oder ein FPS-Limit/VSync greift.') }) }
        else { [void]$out.Add([ordered]@{ id = 'limit'; tone = 'info'; text = ('Grafikkarte zu ' + $pct + ' % der Frame-Zeit beschäftigt – CPU und GPU sind ungefähr im Gleichgewicht.') }) }
    }
    $d = Get-VxProp $Insights 'displayMs'
    if ($null -ne $d) { [void]$out.Add([ordered]@{ id = 'display'; tone = 'info'; text = ('Vom fertigen Frame bis zum Bildschirm vergehen im Median ' + (Format-VxNumber ([double]$d) 1) + ' ms.') }) }
    $sync = [string](Get-VxProp $Insights 'syncInterval' '')
    if ($sync -match '^[1-4]$') { [void]$out.Add([ordered]@{ id = 'vsync'; tone = 'info'; text = 'VSync ist im Spiel an (SyncInterval ' + $sync + ') – die FPS hängen an der Bildwiederholrate.' }) }
    $st = [int](Get-VxProp $Stats 'stutters' 0)
    if ($st -eq 0) { [void]$out.Add([ordered]@{ id = 'stutter'; tone = 'good'; text = 'Kein einziger Ruckler in der Messung.' }) }
    else { [void]$out.Add([ordered]@{ id = 'stutter'; tone = 'info'; text = ('{0} Ruckler (Frames ab {1} ms) – zusammen {2} % der Zeit.' -f $st, (Format-VxNumber ([double](Get-VxProp $Stats 'stutterLimit' 0)) 1), (Format-VxNumber ([double](Get-VxProp $Stats 'stutterPct' 0)) 2)) }) }
    return $out.ToArray()
}

# ================================================================== simulated PresentMon output

# Default PresentMon 2.6.1 CSV columns (no extra switches): CsvOutput.cpp, WriteCsvHeader.
function Get-VxPresentMonColumns {
    return @('Application', 'ProcessID', 'SwapChainAddress', 'PresentRuntime', 'SyncInterval', 'PresentFlags', 'AllowsTearing', 'PresentMode',
        'TimeInSeconds', 'MsBetweenSimulationStart', 'MsBetweenPresents', 'MsBetweenDisplayChange', 'MsInPresentAPI', 'MsRenderPresentLatency',
        'MsUntilDisplayed', 'CPUStartTimeInSeconds', 'MsBetweenAppStart', 'MsCPUBusy', 'MsCPUWait', 'MsGPULatency', 'MsGPUTime', 'MsGPUBusy',
        'MsGPUWait', 'MsAnimationError', 'AnimationTime', 'MsFlipDelay', 'MsAllInputToPhotonLatency', 'MsClickToPhotonLatency')
}

# A realistic CSV in the exact PresentMon format for the Testmodus: a game around $BaseFps with
# noise, a few stutters, GPU-bound; plus a small overlay swap chain. Fed through the real parser.
function New-VxSimPresentMonCsv([string]$Exe, [double]$Seconds, [int]$Seed, [double]$BaseFps = 141.0) {
    $rnd = New-Object System.Random($Seed)
    $inv = [Globalization.CultureInfo]::InvariantCulture
    $sb = New-Object System.Text.StringBuilder
    [void]$sb.Append(((Get-VxPresentMonColumns) -join ',')).Append("`n")
    $t = 0.0
    $base = 1000.0 / $BaseFps
    $i = 0
    $procId = 14872
    while ($t -lt $Seconds * 1000.0) {
        $wave = 1.0 + 0.06 * [math]::Sin($t / 4100.0) + 0.03 * [math]::Sin($t / 900.0)
        $ft = $base * $wave * (0.94 + 0.12 * $rnd.NextDouble())
        if ($rnd.NextDouble() -lt 0.0016) { $ft = $base * (2.6 + 2.5 * $rnd.NextDouble()) }
        $t += $ft
        $gpu = $ft * (0.9 + 0.07 * $rnd.NextDouble())
        $disp = 1.2 + 2.2 * $rnd.NextDouble()
        $dispChange = $ft.ToString('0.00000000000000', $inv)
        $until = $disp.ToString('0.0000', $inv)
        if ($rnd.NextDouble() -lt 0.004) { $dispChange = 'NA'; $until = 'NA' }
        $inLat = 'NA'
        if ($rnd.NextDouble() -lt 0.05) { $inLat = (14.0 + 9.0 * $rnd.NextDouble()).ToString('0.0000', $inv) }
        $row = @($Exe, $procId, '0x1F6A4B2C0D0', 'DXGI', '0', '512', '1', 'Hardware: Independent Flip',
            ($t / 1000.0).ToString('0.00000000000000', $inv), 'NA', $ft.ToString('0.00000000000000', $inv), $dispChange,
            (0.12 + 0.2 * $rnd.NextDouble()).ToString('0.00000000000000', $inv), ($gpu + 0.4).ToString('0.00000000000000', $inv), $until,
            (($t - $ft) / 1000.0).ToString('0.0000', $inv), $ft.ToString('0.0000', $inv), ($ft * 0.62).ToString('0.0000', $inv), ($ft * 0.38).ToString('0.0000', $inv),
            (0.9).ToString('0.0000', $inv), $gpu.ToString('0.0000', $inv), $gpu.ToString('0.0000', $inv), '0.0000', 'NA', '0.0000', 'NA', $inLat, 'NA')
        [void]$sb.Append(($row -join ',')).Append("`n")
        # an overlay (e.g. a launcher's in-game layer) presents its own swap chain now and then
        if ($i % 40 -eq 0) {
            $orow = @($Exe, $procId, '0x2A0C11F7E80', 'DXGI', '0', '0', '0', 'Composed: Flip', ($t / 1000.0).ToString('0.0000', $inv), 'NA', '33.3000', '33.3000', '0.1000', '1.0000', '8.0000',
                ($t / 1000.0).ToString('0.0000', $inv), '33.3000', '0.4000', '32.9000', '0.5000', '0.3000', '0.3000', '0.0000', 'NA', '0.0000', 'NA', 'NA', 'NA')
            [void]$sb.Append(($orow -join ',')).Append("`n")
        }
        $i++
    }
    return $sb.ToString()
}

# ================================================================== runs

function New-VxLabRunId {
    return ((Get-Date).ToString('yyyyMMdd-HHmmss') + '-' + (New-VxRandomHex 2))
}

function Test-VxLabRunId([string]$Id) { return ($Id -match '^[0-9]{8}-[0-9]{6}-[0-9a-f]{4}$') }

# Saves a run: <id>.json (summary) + <id>.frames.json (all frame times, rounded to 0.01 ms).
function Save-VxLabRun($Run, [double[]]$Frames) {
    $dir = Get-VxLabRunsDir
    $ft = New-Object System.Collections.Generic.List[double]
    $max = [math]::Min($Frames.Count, 120000)
    for ($i = 0; $i -lt $max; $i++) { $ft.Add([math]::Round($Frames[$i], 2)) }
    Write-VxJsonFile -Path ([IO.Path]::Combine($dir, $Run.id + '.frames.json')) -InputObject ([ordered]@{ id = $Run.id; ft = $ft.ToArray(); truncated = ($Frames.Count -gt $max) })
    Write-VxJsonFile -Path ([IO.Path]::Combine($dir, $Run.id + '.json')) -InputObject $Run
}

# Run summaries, newest first. -Tag: only runs whose tag starts with this text (e.g. "tuner:gta5:").
function Get-VxLabRunList([string]$Tag = '', [int]$Max = 200) {
    $dir = Get-VxLabRunsDir
    $list = New-Object System.Collections.ArrayList
    foreach ($f in @([IO.Directory]::GetFiles($dir, '*.json') | Sort-Object -Descending)) {
        $name = [IO.Path]::GetFileName($f)
        if ($name -like '*.frames.json') { continue }
        $id = [IO.Path]::GetFileNameWithoutExtension($name)
        if (-not (Test-VxLabRunId $id)) { continue }
        try {
            $r = Read-VxJsonFile $f
            if ($Tag -and -not ([string](Get-VxProp $r 'tag' '')).StartsWith($Tag, [StringComparison]::OrdinalIgnoreCase)) { continue }
            [void]$list.Add($r)
        } catch { $null = $_ }
        if ($list.Count -ge $Max) { break }
    }
    return $list.ToArray()
}

function Get-VxLabRun([string]$Id, [switch]$Frames) {
    if (-not (Test-VxLabRunId $Id)) { return $null }
    $dir = Get-VxLabRunsDir
    $f = [IO.Path]::Combine($dir, $Id + '.json')
    if (-not [IO.File]::Exists($f)) { return $null }
    $run = ConvertTo-VxHashtable (Read-VxJsonFile $f)
    if ($Frames) {
        $ff = [IO.Path]::Combine($dir, $Id + '.frames.json')
        $run['ft'] = @()
        if ([IO.File]::Exists($ff)) { try { $run['ft'] = @((Read-VxJsonFile $ff).ft) } catch { $null = $_ } }
    }
    return $run
}

function Remove-VxLabRun([string]$Id) {
    if (-not (Test-VxLabRunId $Id)) { return $false }
    $dir = Get-VxLabRunsDir
    $ok = $false
    foreach ($n in @(($Id + '.json'), ($Id + '.frames.json'))) {
        $f = [IO.Path]::Combine($dir, $n)
        if ([IO.File]::Exists($f)) { [IO.File]::Delete($f); $ok = $true }
    }
    return $ok
}

function Set-VxLabRunLabel([string]$Id, [string]$Label) {
    $run = Get-VxLabRun $Id
    if ($null -eq $run) { return $null }
    $l = ([string]$Label).Trim()
    if ($l.Length -gt 40) { $l = $l.Substring(0, 40) }
    $run['label'] = $l
    Write-VxJsonFile -Path ([IO.Path]::Combine((Get-VxLabRunsDir), $Id + '.json')) -InputObject $run
    return $run
}

# ================================================================== benchmark job

# Running processes whose exe name matches (exact, case-insensitive; FiveM's build-specific names
# FiveM_b3095_GTAProcess.exe match FiveM_GTAProcess.exe). @( @{ pid; name } ), biggest window first.
function Find-VxLabGameProcesses([string]$Exe) {
    $ctx = $global:VxCtx
    $rx = '^' + (Get-VxLabExeRegex $Exe) + '$'
    $out = New-Object System.Collections.ArrayList
    if ($ctx.Simulate) {
        $lab = Get-VxLabShared
        foreach ($k in @($lab.simProcs.Keys)) { if (($k + '.exe') -match $rx) { [void]$out.Add(@{ pid = [int]$lab.simProcs[$k]; name = ($k + '.exe'); ws = 1 }) } }
        if (-not $ctx.Windows) { return $out.ToArray() }
    }
    foreach ($p in @([Diagnostics.Process]::GetProcesses())) {
        try {
            if (($p.ProcessName + '.exe') -match $rx) {
                $ws = 0L
                try { $ws = $p.WorkingSet64 } catch { $ws = 0L }
                [void]$out.Add(@{ pid = $p.Id; name = ($p.ProcessName + '.exe'); ws = $ws })
            }
        } catch { $null = $_ } finally { $p.Dispose() }
    }
    return @($out.ToArray() | Sort-Object -Property @{ Expression = { $_.ws } } -Descending)
}

# Regex body for a rule/bench exe name ('*' = any characters; FiveM build names folded in).
function Get-VxLabExeRegex([string]$Exe) {
    $e = ([IO.Path]::GetFileName(([string]$Exe).Trim())).ToLowerInvariant()
    if ($e -match '^fivem_(b\d+_)?gtaprocess\.exe$') { $e = 'fivem_*gtaprocess.exe' }
    if ($e -match '^redm_(b\d+_)?gameprocess\.exe$') { $e = 'redm_*gameprocess.exe' }
    $parts = $e.Split('*')
    return ('(?i)' + (($parts | ForEach-Object { [regex]::Escape($_) }) -join '.*'))
}

# Runs PresentMon (or the test's fake) for the recording and returns the CSV text.
function Invoke-VxPresentMonCapture([int]$TargetPid, [string]$Exe, [int]$Seconds, [int]$Delay, [string]$CsvPath) {
    $ctx = $global:VxCtx
    $job = $global:VxJob
    $spec = Get-VxPresentMonSpec
    $argList = @('--output_file', $CsvPath, '--timed', [string]$Seconds, '--terminate_after_timed', '--no_console_stats',
        '--stop_existing_session', '--session_name', 'VELOX_PresentMon', '--delay', [string]$Delay)
    if ($TargetPid -gt 0) { $argList = @('--process_id', [string]$TargetPid) + $argList } else { $argList = @('--process_name', $Exe) + $argList }
    $file = $null
    $lock = $null
    $test = $null
    if ($ctx.ContainsKey('TestPresentMon')) { $test = $ctx.TestPresentMon }
    if ($ctx.Simulate -and $null -ne $test) {
        $file = [string]$test.file
        $argList = @($test.prefix) + $argList
    } else {
        $file = Get-VxPresentMonPath
        $lock = Open-VxVerifiedExe $file ([string]$spec.sha256)
        if ($null -eq $lock) { throw 'PresentMon fehlt oder wurde verändert (Prüfsumme falsch). Lade es auf dieser Seite neu.' }
    }
    $psi = New-Object System.Diagnostics.ProcessStartInfo
    $psi.FileName = $file
    $psi.Arguments = (@($argList) | ForEach-Object { ConvertTo-VxArgument ([string]$_) }) -join ' '
    $psi.UseShellExecute = $false
    $psi.CreateNoWindow = $true
    $psi.RedirectStandardInput = $true
    $psi.RedirectStandardOutput = $true
    $psi.RedirectStandardError = $true
    $psi.WorkingDirectory = [IO.Path]::GetDirectoryName($CsvPath)
    $p = $null
    $sw = [Diagnostics.Stopwatch]::StartNew()
    $cancelled = $false
    $timedOut = $false
    $res = @{ exitCode = -1; output = ''; error = '' }
    try {
        try { $p = [System.Diagnostics.Process]::Start($psi) }
        catch { throw ('PresentMon konnte nicht gestartet werden: ' + $_.Exception.Message) }
        finally { if ($null -ne $lock) { $lock.Dispose(); $lock = $null } }
        try { $p.StandardInput.Close() } catch { $null = $_ }
        $outTask = $p.StandardOutput.ReadToEndAsync()
        $errTask = $p.StandardError.ReadToEndAsync()
        $limit = $Delay + $Seconds + 45
        $lastSec = -1
        while (-not $p.WaitForExit(200)) {
            if ($null -ne $job -and $job.cancel) { $cancelled = $true; break }
            $el = $sw.Elapsed.TotalSeconds
            if ($el -gt $limit) { $timedOut = $true; break }
            $sec = [int][math]::Floor($el)
            if ($sec -ne $lastSec) {
                $lastSec = $sec
                if ($sec -lt $Delay) { Set-VxProgress (0.05 + 0.1 * $sec / [math]::Max(1, $Delay)) ('Wechsle jetzt ins Spiel – die Aufnahme startet in {0} s' -f ($Delay - $sec)) }
                elseif ($sec -lt $Delay + $Seconds) { Set-VxProgress (0.15 + 0.75 * ($sec - $Delay) / [math]::Max(1, $Seconds)) ('Aufnahme läuft – {0} von {1} s' -f ($sec - $Delay), $Seconds) }
                else { Set-VxProgress 0.92 'Aufnahme wird abgeschlossen …' }
            }
        }
        if ($cancelled -or $timedOut) {
            Stop-VxProcessTree $p
        } else {
            $p.WaitForExit()
            $res.exitCode = $p.ExitCode
            if ($outTask.Wait(3000)) { $res.output = [string]$outTask.Result }
            if ($errTask.Wait(3000)) { $res.error = ([string]$errTask.Result).Trim() }
        }
    } finally {
        if ($null -ne $lock) { $lock.Dispose() }
        if ($null -ne $p) { try { $p.Dispose() } catch { $null = $_ } }
    }
    if ($cancelled) { throw 'VX_CANCELLED' }
    if ($timedOut) { throw 'PresentMon hat nicht rechtzeitig aufgehört – die Messung wurde abgebrochen.' }
    $text = ''
    if ([IO.File]::Exists($CsvPath)) {
        $fs = New-Object System.IO.FileStream($CsvPath, [System.IO.FileMode]::Open, [System.IO.FileAccess]::Read, [System.IO.FileShare]::ReadWrite)
        try { $sr = New-Object System.IO.StreamReader($fs, [Text.Encoding]::UTF8); $text = $sr.ReadToEnd() } finally { $fs.Dispose() }
    }
    if (-not $text -and $res.exitCode -ne 0) {
        $msg = ($res.error + ' ' + $res.output).Trim()
        if ($msg -match '(?i)access|denied|elevat|privilege|administrator') { throw 'PresentMon braucht Administratorrechte für die Messung (Windows-Ereignisablaufverfolgung). Starte VELOX normal, nicht im Testmodus.' }
        if ($msg.Length -gt 300) { $msg = $msg.Substring(0, 300) }
        throw ('PresentMon hat mit Fehler ' + $res.exitCode + ' aufgehört: ' + $msg)
    }
    return $text
}

# Job lab-bench { exe, pid?, name?, gameId?, seconds (5..300), delay (0..30), label? }
function Invoke-VxLabBenchJob($Params) {
    $ctx = $global:VxCtx
    $exe = [IO.Path]::GetFileName([string](Get-VxProp $Params 'exe' ''))
    if (-not (Test-VxLabExeName $exe)) { throw 'Kein gültiges Spiel gewählt (Name der .exe).' }
    $seconds = [int](Get-VxProp $Params 'seconds' 60)
    if ($seconds -lt 5) { $seconds = 5 }
    if ($seconds -gt 300) { $seconds = 300 }
    $delay = [int](Get-VxProp $Params 'delay' 10)
    if ($delay -lt 0) { $delay = 0 }
    if ($delay -gt 30) { $delay = 30 }
    $label = ([string](Get-VxProp $Params 'label' '')).Trim()
    if ($label.Length -gt 40) { $label = $label.Substring(0, 40) }
    $gameName = ([string](Get-VxProp $Params 'name' '')).Trim()
    if (-not $gameName) { $gameName = [IO.Path]::GetFileNameWithoutExtension($exe) }
    if ($gameName.Length -gt 80) { $gameName = $gameName.Substring(0, 80) }
    $gameId = [string](Get-VxProp $Params 'gameId' '')
    if ($gameId -notmatch '^[0-9a-z]{1,16}$') { $gameId = '' }
    # tag/source: other areas (KI-Spiel-Tuner) find their own runs again by these
    $tag = [string](Get-VxProp $Params 'tag' '')
    if ($tag -notmatch '^[A-Za-z0-9:_.\-]{1,80}$') { $tag = '' }
    $source = [string](Get-VxProp $Params 'source' 'lab')
    if ($source -notmatch '^[a-z0-9-]{1,24}$') { $source = 'lab' }
    $test = $ctx.ContainsKey('TestPresentMon') -and $null -ne $ctx.TestPresentMon
    $simData = $ctx.Simulate -and -not $test
    $status = Get-VxPresentMonStatus
    if (-not $simData -and -not $test -and -not $status.verified) { throw 'PresentMon ist noch nicht geladen. Klick zuerst auf „PresentMon laden“ (ca. 1 MB, offizielle GitHub-Seite, Prüfsumme wird geprüft).' }
    Set-VxProgress 0.02 ('Suche ' + $gameName + ' …')
    $procs = @(Find-VxLabGameProcesses $exe)
    $target = $null
    if ($procs.Count -gt 0) { $target = $procs[0] }
    $want = [int](Get-VxProp $Params 'pid' 0)
    foreach ($pp in $procs) { if ($want -gt 0 -and [int]$pp.pid -eq $want) { $target = $pp } }
    if (-not $simData -and $null -eq $target) { throw ($gameName + ' läuft gerade nicht. Starte das Spiel, geh in eine echte Spielszene und starte dann die Messung.') }
    $id = New-VxLabRunId
    $csvText = ''
    if ($simData) {
        Write-VxLog 'info' ('Testmodus: Es wird nichts gemessen – VELOX erzeugt Beispieldaten im echten PresentMon-Format ({0} s).' -f $seconds)
        $steps = [math]::Max(4, [math]::Min(20, $seconds))
        $ms = 1200
        if ($ctx.ContainsKey('TestToolMs') -and $null -ne $ctx.TestToolMs) { $ms = [int]$ctx.TestToolMs }
        elseif ($env:VELOX_SIM_TOOL_MS) { $ms = [int]$env:VELOX_SIM_TOOL_MS }
        for ($i = 1; $i -le $steps; $i++) {
            Test-VxCancel
            Set-VxProgress (0.1 + 0.8 * $i / $steps) ('Aufnahme läuft (Testmodus) – {0} von {1} s' -f [int]($seconds * $i / $steps), $seconds)
            Start-Sleep -Milliseconds ([int]($ms / $steps))
        }
        $seed = [int]([DateTime]::UtcNow.Ticks % 100000)
        if ($ctx.ContainsKey('TestLabSeed') -and $null -ne $ctx.TestLabSeed) { $seed = [int]$ctx.TestLabSeed }
        $fps = 141.0
        if ($ctx.ContainsKey('TestLabFps') -and $null -ne $ctx.TestLabFps) { $fps = [double]$ctx.TestLabFps }
        $simExe = $exe
        if ($null -ne $target) { $simExe = [string]$target.name }
        $csvText = New-VxSimPresentMonCsv $simExe $seconds $seed $fps
    } else {
        $csv = [IO.Path]::Combine((Get-VxLabDir), ('capture-' + $id + '.csv'))
        $tpid = 0
        if ($null -ne $target) { $tpid = [int]$target.pid }
        Write-VxLog 'info' ('Messe {0} (Prozess {1}) für {2} s mit PresentMon {3} …' -f $gameName, $tpid, $seconds, $status.version)
        try { $csvText = Invoke-VxPresentMonCapture $tpid $exe $seconds $delay $csv }
        finally { if ([IO.File]::Exists($csv)) { try { [IO.File]::Delete($csv) } catch { $null = $_ } } }
    }
    Set-VxProgress 0.95 'Frames werden ausgewertet …'
    $procName = ''
    if ($null -ne $target) { $procName = [string]$target.name }
    $parsed = ConvertFrom-VxPresentMonCsv $csvText $procName
    if (-not $parsed.ok -and $procName) { $parsed = ConvertFrom-VxPresentMonCsv $csvText '' }
    if (-not $parsed.ok) { throw $parsed.error }
    if ($parsed.frames.Count -lt 30) { throw ('Nur ' + $parsed.frames.Count + ' Frames aufgezeichnet – zu wenig für eine Aussage. Lief das Spiel im Vordergrund?') }
    $stats = Get-VxFrameStats $parsed.frames
    $run = [ordered]@{
        id = $id; created = (Get-VxNowIso); label = $label; tag = $tag; source = $source; simulated = [bool]$simData
        game = [ordered]@{ name = $gameName; exe = $exe; process = $parsed.process; id = $gameId }
        seconds = $seconds; stats = $stats; insights = $parsed.insights
        notes = @(Get-VxRunInsightTexts $parsed.insights $stats)
        tool = [ordered]@{ name = 'PresentMon'; version = [string]$status.version }
    }
    Save-VxLabRun $run $parsed.frames
    Write-VxLog 'ok' ('{0}: Ø {1} FPS · 1 % Low {2} · 0,1 % Low {3} · {4} Ruckler ({5} Frames)' -f $gameName, (Format-VxNumber $stats.avgFps 1), (Format-VxNumber $stats.low1 1), (Format-VxNumber $stats.low01 1), $stats.stutters, $stats.frames)
    return [ordered]@{ run = $run }
}

# ================================================================== latency check

# Job lab-latency {}: timer resolution, platform clock (BCD), HPET device, DPC/ISR share per core
# over 3 s (from the processor time counters - no kernel tracing; peaks of single drivers are only
# visible in a kernel trace such as LatencyMon, the page says so).
function Invoke-VxLabLatencyJob($Params) {
    $ctx = $global:VxCtx
    Set-VxProgress 0.05 'Timer-Auflösung wird gelesen …'
    $timer = Get-VxLabTimerResolution
    Set-VxProgress 0.15 'Boot-Einstellungen werden gelesen …'
    $bcd = New-Object System.Collections.ArrayList
    $defs = @(
        @{ name = 'useplatformclock'; label = 'HPET als Zeitgeber erzwungen'; tweak = 'latency.hpet-not-forced'; good = @($null, 'no', 'false', 'off') },
        @{ name = 'useplatformtick'; label = 'Plattform-Takt erzwungen'; tweak = 'latency.platform-tick-on'; good = $null },
        @{ name = 'disabledynamictick'; label = 'Dynamischer Takt abgeschaltet'; tweak = 'latency.dynamic-tick-off'; good = $null },
        @{ name = 'tscsyncpolicy'; label = 'TSC-Abgleich'; tweak = 'latency.tsc-sync-enhanced'; good = $null }
    )
    foreach ($d in $defs) {
        $v = $null
        $err = $null
        try { $v = Get-VxBcdValue $d.name } catch { $err = Get-VxErrorText $_ }
        $state = 'default'
        if ($null -ne $err) { $state = 'unknown' } elseif ($null -ne $v) { $state = 'set' }
        $hint = $null
        if ($d.name -eq 'useplatformclock' -and $null -ne $v -and @('yes', 'on', 'true', 'ja') -contains ([string]$v).ToLowerInvariant()) { $hint = 'HPET ist als einzige Uhr erzwungen – das kostet auf heutigen PCs meist Leistung und bringt Ruckler. Der Tweak „HPET-Zwang aus“ setzt es zurück.' }
        [void]$bcd.Add([ordered]@{ name = $d.name; label = $d.label; value = $v; state = $state; tweak = $d.tweak; hint = $hint; error = $err })
    }
    Test-VxCancel
    Set-VxProgress 0.25 'HPET-Gerät wird gesucht …'
    $hpet = Get-VxLabHpetDevice
    $gtr = $null
    try {
        $g = Get-VxRegValue 'HKLM\SYSTEM\CurrentControlSet\Control\Session Manager\kernel' 'GlobalTimerResolutionRequests'
        if ($g.exists) { $gtr = [int]$g.value }
    } catch { $gtr = $null }
    Set-VxProgress 0.3 'DPC- und Interrupt-Zeit wird 3 Sekunden lang gemessen …'
    $dpc = Measure-VxLabDpc 3000
    $verdict = 'good'
    $vText = 'Treiber-Last (DPC/ISR) ist unauffällig.'
    if ($null -eq $dpc) { $verdict = 'unknown'; $vText = 'Konnte nicht gemessen werden.' }
    elseif ([double]$dpc.maxCore -ge 5) { $verdict = 'bad'; $vText = ('Ein Kern verbringt {0} % seiner Zeit in Treibern (DPC/ISR) – das kann Ruckler und Eingabeverzögerung machen. Welcher Treiber es ist, zeigt LatencyMon (kostenlos, resplendence.com).' -f (Format-VxNumber $dpc.maxCore 1)) }
    elseif ([double]$dpc.maxCore -ge 2) { $verdict = 'warn'; $vText = ('Leicht erhöhte Treiber-Last: bis {0} % auf einem Kern. Meist harmlos; bei Knacksern im Ton oder Rucklern lohnt ein Blick mit LatencyMon.' -f (Format-VxNumber $dpc.maxCore 1)) }
    Set-VxProgress 1 'Fertig'
    $win11 = [bool]$ctx.IsWin11
    return [ordered]@{
        simulated = [bool]$ctx.Simulate
        timer = $timer
        timerNote = 'Ab Windows 10 2004 gilt die Timer-Auflösung pro Programm: Spiele stellen sich ihre eigene ein. Ein Tool, das „0,5 ms“ setzt, beschleunigt deshalb nur sich selbst – auf Windows 11 wirkt es systemweit nur mit dem Tweak „Timer-Auflösung wieder systemweit“.'
        globalTimerRequests = $gtr; win11 = $win11
        bcd = $bcd.ToArray()
        hpet = $hpet
        dpc = $dpc
        dpcVerdict = $verdict; dpcText = $vText
        dpcNote = 'Gemessen wird der Anteil der CPU-Zeit in Treiber-Routinen (DPC) und Interrupts (ISR) über 3 Sekunden – ohne Kernel-Aufzeichnung. Einzelne Spitzen in Mikrosekunden sieht nur ein Kernel-Trace wie LatencyMon.'
    }
}

# Windows' HPET device (ACPI\PNP0103): present / enabled. Simulate: present and on.
function Get-VxLabHpetDevice {
    $ctx = $global:VxCtx
    if (-not $ctx.Windows) { return [ordered]@{ present = $true; enabled = $true; simulated = $true } }
    try {
        $d = @(Get-CimInstance -ClassName Win32_PnPEntity -Filter "DeviceID LIKE 'ACPI\\PNP0103%'" -ErrorAction Stop)
        if ($d.Count -eq 0) { return [ordered]@{ present = $false; enabled = $false; simulated = $false } }
        $code = [int]$d[0].ConfigManagerErrorCode
        return [ordered]@{ present = $true; enabled = ($code -ne 22); code = $code; simulated = $false }
    } catch { return [ordered]@{ present = $null; enabled = $null; simulated = $false; error = $_.Exception.Message } }
}

# ================================================================== /api/lab/*

function Get-VxLabStateDto {
    $ctx = $global:VxCtx
    $lab = Get-VxLabShared
    $runs = @(Get-VxLabRunList)
    $net = (Get-VxLabData).net
    $res = @()
    if ($null -ne $net) { $res = @($net.dnsResolvers) }
    return [ordered]@{
        simulate = [bool]$ctx.Simulate; windows = [bool]$ctx.Windows; admin = [bool]$ctx.Admin
        presentmon = (Get-VxPresentMonStatus)
        runs = $runs
        rules = @(Get-VxLabRules)
        gamemode = (Get-VxGameModeDto)
        cpu = (Get-VxLabCpuInfo)
        net = [ordered]@{ targets = @(Get-VxProp $net 'pingTargets' @()); regionNote = [string](Get-VxProp $net 'regionNote' ''); resolvers = $res; loadSource = [string](Get-VxProp (Get-VxProp $net 'load') 'source' '') }
        service = [ordered]@{ running = (Test-VxLabServiceRunning); error = $lab.error }
    }
}

function Invoke-VxLabApi($Context, [string]$Method, [string]$Path) {
    $ctx = $global:VxCtx
    $req = $Context.Request
    if ($Method -eq 'GET' -and $Path -eq '/api/lab/state') { Send-VxJson $Context 200 (Get-VxLabStateDto); return }
    if ($Method -eq 'GET' -and $Path -eq '/api/lab/gamemode') { Send-VxJson $Context 200 (Get-VxGameModeDto -Lite); return }
    if ($Method -eq 'GET' -and $Path -eq '/api/lab/monitor') {
        $since = 0
        $s = [string]$req.QueryString['since']
        if ($s -match '^\d{1,9}$') { $since = [int]$s }
        Send-VxJson $Context 200 (Get-VxLabMonitorDto $since)
        return
    }
    if ($Method -eq 'GET' -and $Path -eq '/api/lab/processes') { Send-VxJson $Context 200 ([ordered]@{ processes = @(Get-VxLabUserApps) }); return }
    if ($Method -eq 'POST' -and $Path -eq '/api/lab/rules') {
        $body = Read-VxBody $req
        try { $rules = Set-VxLabRules (Get-VxProp $body 'rules' @()) }
        catch { Send-VxError $Context 400 ([string]$_.Exception.Message); return }
        Send-VxJson $Context 200 ([ordered]@{ rules = @($rules); gamemode = (Get-VxGameModeDto) })
        return
    }
    if ($Method -eq 'POST' -and $Path -eq '/api/lab/gamemode/stop') {
        $lab = Get-VxLabShared
        $active = ($null -ne $lab.session)
        if ($active) { $lab.cmds.Enqueue('stop-session') }
        Send-VxJson $Context 200 ([ordered]@{ ok = $active })
        return
    }
    if ($Method -eq 'POST' -and $Path -eq '/api/lab/sim/game') {
        # Testmodus only: pretend a game process starts or ends (the watcher then reacts like on a real PC)
        if (-not $ctx.Simulate) { Send-VxError $Context 404 'Unbekannter API-Pfad.'; return }
        $body = Read-VxBody $req
        $exe = [IO.Path]::GetFileName([string](Get-VxProp $body 'exe' ''))
        if (-not (Test-VxLabExeName $exe)) { Send-VxError $Context 400 'Ungültiger Programmname.'; return }
        $lab = Get-VxLabShared
        $stem = [IO.Path]::GetFileNameWithoutExtension($exe)
        if ([bool](Get-VxProp $body 'running' $true)) { $lab.simProcs[$stem] = 40000 + ((Get-VxShortHash $stem).GetHashCode() -band 0x3FFF) } else { $lab.simProcs.Remove($stem) }
        Send-VxJson $Context 200 ([ordered]@{ ok = $true; running = @($lab.simProcs.Keys | ForEach-Object { $_ + '.exe' }) })
        return
    }
    $rm = [regex]::Match($Path, '^/api/lab/runs/([0-9]{8}-[0-9]{6}-[0-9a-f]{4})$')
    if ($rm.Success) {
        $id = $rm.Groups[1].Value
        if ($Method -eq 'GET') {
            $run = Get-VxLabRun $id -Frames
            if ($null -eq $run) { Send-VxError $Context 404 'Messung nicht gefunden.'; return }
            Send-VxJson $Context 200 $run
            return
        }
        if ($Method -eq 'DELETE') { Send-VxJson $Context 200 ([ordered]@{ ok = (Remove-VxLabRun $id) }); return }
        if ($Method -eq 'POST') {
            $body = Read-VxBody $req
            $run = Set-VxLabRunLabel $id ([string](Get-VxProp $body 'label' ''))
            if ($null -eq $run) { Send-VxError $Context 404 'Messung nicht gefunden.'; return }
            Send-VxJson $Context 200 $run
            return
        }
        Send-VxError $Context 405 'Methode nicht erlaubt.'
        return
    }
    $cm = [regex]::Match($Path, '^/api/lab/compare/([0-9]{8}-[0-9]{6}-[0-9a-f]{4})/([0-9]{8}-[0-9]{6}-[0-9a-f]{4})$')
    if ($cm.Success -and $Method -eq 'GET') {
        $a = Get-VxLabRun $cm.Groups[1].Value
        $b = Get-VxLabRun $cm.Groups[2].Value
        if ($null -eq $a -or $null -eq $b) { Send-VxError $Context 404 'Messung nicht gefunden.'; return }
        Send-VxJson $Context 200 (Compare-VxLabRuns $a $b)
        return
    }
    Send-VxError $Context 404 'Unbekannter API-Pfad.'
}
