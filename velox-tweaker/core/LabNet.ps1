# VELOX - core/LabNet.ps1
# Gaming Lab, part 3: Netz-Check. Ping, jitter and packet loss to public anycast targets and the
# user's own game server (IP:Port, e.g. FiveM), a bufferbloat test (ping under download and upload
# load against Cloudflare's official speed test endpoints, grade A+..F) and a DNS benchmark (raw UDP
# queries straight to each resolver - no OS cache in between). Read-only: setting the fastest DNS
# is the catalog tweak network.dns-<provider> through the normal, journalled "apply" job.
# Only function definitions.

function Get-VxLabNetData {
    $n = (Get-VxLabData).net
    if ($null -eq $n) { throw 'data/lab/net.json fehlt.' }
    return $n
}

# Tests only (simulate): run the real network code against local fake servers instead of fake data.
function Test-VxLabNetReal {
    $ctx = $global:VxCtx
    if (-not $ctx.Simulate) { return $true }
    return ($ctx.ContainsKey('TestLabNetReal') -and [bool]$ctx.TestLabNetReal)
}

# "1.2.3.4:30120", "[2001:db8::1]:30120", "play.example.de:30120", "1.2.3.4" -> @{ host; port } or throws.
function Resolve-VxLabTarget([string]$Text, [int]$DefaultPort = 30120) {
    $t = ([string]$Text).Trim()
    $t = [regex]::Replace($t, '^(?i)(fivem://|https?://)', '').TrimEnd('/')
    if (-not $t) { throw 'Bitte eine Server-Adresse eingeben (z. B. 123.45.67.89:30120).' }
    $hostPart = $t
    $port = $DefaultPort
    $m6 = [regex]::Match($t, '^\[([0-9a-fA-F:]+)\](?::(\d{1,5}))?$')
    if ($m6.Success) {
        $hostPart = $m6.Groups[1].Value
        if ($m6.Groups[2].Success) { $port = [int]$m6.Groups[2].Value }
    } else {
        $m = [regex]::Match($t, '^([^:\s]+):(\d{1,5})$')
        if ($m.Success) { $hostPart = $m.Groups[1].Value; $port = [int]$m.Groups[2].Value }
    }
    if ($port -lt 1 -or $port -gt 65535) { throw 'Der Port muss zwischen 1 und 65535 liegen.' }
    $ip = $null
    if ([System.Net.IPAddress]::TryParse($hostPart, [ref]$ip)) { return @{ host = $ip.ToString(); port = $port } }
    if ($hostPart -notmatch '^(?=.{1,253}$)([A-Za-z0-9]([A-Za-z0-9\-]{0,61}[A-Za-z0-9])?\.)+[A-Za-z]{2,63}$') { throw ('„' + $hostPart + '“ ist keine gültige IP-Adresse oder Domain.') }
    return @{ host = $hostPart.ToLowerInvariant(); port = $port }
}

# One ICMP echo; the round trip in ms or $null (lost / blocked).
function Invoke-VxIcmpPing([string]$Target, [int]$TimeoutMs = 1000) {
    $p = New-Object System.Net.NetworkInformation.Ping
    try {
        $r = $p.Send($Target, $TimeoutMs)
        if ($r.Status -eq [System.Net.NetworkInformation.IPStatus]::Success) { return [double]$r.RoundtripTime }
        return $null
    } catch { return $null } finally { $p.Dispose() }
}

# Time of a TCP handshake to host:port in ms, or $null (= what a game connection costs to open).
function Invoke-VxTcpPing([string]$Target, [int]$Port, [int]$TimeoutMs = 1500) {
    $c = New-Object System.Net.Sockets.TcpClient
    try {
        $sw = [Diagnostics.Stopwatch]::StartNew()
        $t = $c.ConnectAsync($Target, $Port)
        if (-not $t.Wait($TimeoutMs)) { return $null }
        if ($t.Status -ne [System.Threading.Tasks.TaskStatus]::RanToCompletion -or -not $c.Connected) { return $null }
        return [math]::Round($sw.Elapsed.TotalMilliseconds, 2)
    } catch { return $null } finally { try { $c.Close() } catch { $null = $_ } }
}

# Statistics of a ping series ($null = lost). Jitter = mean absolute difference of consecutive
# answers (the RFC 3550 idea, without smoothing).
function Get-VxPingStats($Samples) {
    $all = @($Samples)
    $ok = New-Object System.Collections.Generic.List[double]
    $jit = 0.0; $jn = 0; $prev = $null
    foreach ($s in $all) {
        if ($null -eq $s) { $prev = $null; continue }
        $v = [double]$s
        $ok.Add($v)
        if ($null -ne $prev) { $jit += [math]::Abs($v - $prev); $jn++ }
        $prev = $v
    }
    $sent = $all.Count
    $recv = $ok.Count
    $res = [ordered]@{ sent = $sent; received = $recv; lossPct = 0.0; avgMs = $null; minMs = $null; maxMs = $null; medianMs = $null; jitterMs = $null }
    if ($sent -gt 0) { $res.lossPct = [math]::Round(100.0 * ($sent - $recv) / $sent, 1) }
    if ($recv -gt 0) {
        $a = $ok.ToArray(); $sum = 0.0; foreach ($x in $a) { $sum += $x }
        [Array]::Sort($a)
        $res.avgMs = [math]::Round($sum / $recv, 1); $res.minMs = [math]::Round($a[0], 1); $res.maxMs = [math]::Round($a[$a.Count - 1], 1)
        $res.medianMs = [math]::Round((Get-VxMedian $a), 1)
        if ($jn -gt 0) { $res.jitterMs = [math]::Round($jit / $jn, 1) } else { $res.jitterMs = 0.0 }
    }
    return $res
}

# Rating of a ping series for gaming (German one-liner).
function Get-VxPingVerdict($Stats) {
    if ([int]$Stats.received -eq 0) { return @{ tone = 'bad'; text = 'Keine Antwort – das Ziel blockt Ping oder ist nicht erreichbar.' } }
    $loss = [double]$Stats.lossPct; $jit = [double]$Stats.jitterMs; $avg = [double]$Stats.avgMs
    if ($loss -ge 2) { return @{ tone = 'bad'; text = ('{0} % Paketverlust – das merkst du im Spiel als Lags oder „Rubberbanding“.' -f (Format-VxNumber $loss 1)) } }
    if ($jit -ge 10) { return @{ tone = 'warn'; text = ('Ping schwankt stark (Jitter {0} ms) – oft WLAN oder eine ausgelastete Leitung.' -f (Format-VxNumber $jit 1)) } }
    if ($avg -ge 80) { return @{ tone = 'warn'; text = 'Hoher Grund-Ping – der Server ist weit weg oder die Leitung langsam.' } }
    if ($loss -gt 0) { return @{ tone = 'info'; text = 'Vereinzelt verlorene Pakete – meist harmlos, bei Häufung Kabel/WLAN prüfen.' } }
    return @{ tone = 'good'; text = 'Stabil: niedriger Ping, kaum Schwankung, kein Paketverlust.' }
}

# FiveM servers answer /dynamic.json with name and player count (unless the owner switched it off).
function Get-VxFiveMServerInfo([string]$Target, [int]$Port) {
    $hostText = $Target
    if ($Target.Contains(':')) { $hostText = '[' + $Target + ']' }
    try {
        $req = [System.Net.HttpWebRequest][System.Net.WebRequest]::Create(('http://{0}:{1}/dynamic.json' -f $hostText, $Port))
        $req.Timeout = 2500; $req.ReadWriteTimeout = 2500; $req.UserAgent = 'VELOX'; $req.AllowAutoRedirect = $false
        $resp = $req.GetResponse()
        try {
            $sr = New-Object System.IO.StreamReader($resp.GetResponseStream(), [Text.Encoding]::UTF8)
            $buf = New-Object char[] 65536
            $n = $sr.Read($buf, 0, $buf.Length)
            $j = ConvertFrom-VxJsonText (New-Object string($buf, 0, $n))
        } finally { $resp.Close() }
        $name = [regex]::Replace([string](Get-VxProp $j 'hostname' ''), '\^[0-9]', '')
        $name = [regex]::Replace($name, '[\x00-\x1F]', '').Trim()
        if ($name.Length -gt 80) { $name = $name.Substring(0, 80) }
        return [ordered]@{ name = $name; players = [int](Get-VxProp $j 'clients' 0); maxPlayers = [int](Get-VxProp $j 'sv_maxclients' 0) }
    } catch { return $null }
}

# Job lab-net { targets:['cloudflare','google','quad9'], custom:'ip:port', count: 5..50 }
function Invoke-VxLabNetJob($Params) {
    $ctx = $global:VxCtx
    $net = Get-VxLabNetData
    $count = [int](Get-VxProp $Params 'count' 20)
    if ($count -lt 5) { $count = 5 }
    if ($count -gt 50) { $count = 50 }
    $want = @(Get-VxProp $Params 'targets' @('cloudflare', 'google') | ForEach-Object { [string]$_ })
    $list = New-Object System.Collections.ArrayList
    foreach ($t in @($net.pingTargets)) { if ($want -contains [string]$t.id) { [void]$list.Add(@{ id = [string]$t.id; label = [string]$t.label; host = [string]$t.host; port = 0; kind = 'icmp'; samples = (New-Object System.Collections.ArrayList); tcp = (New-Object System.Collections.ArrayList) }) } }
    $custom = ([string](Get-VxProp $Params 'custom' '')).Trim()
    if ($custom) {
        $dp = [int](Get-VxProp $net 'fivemPort' 30120)
        $tg = Resolve-VxLabTarget $custom $dp
        [void]$list.Add(@{ id = 'custom'; label = ($tg.host + ':' + $tg.port); host = $tg.host; port = [int]$tg.port; kind = 'both'; samples = (New-Object System.Collections.ArrayList); tcp = (New-Object System.Collections.ArrayList) })
    }
    if ($list.Count -eq 0) { throw 'Bitte mindestens ein Ziel auswählen.' }
    $real = Test-VxLabNetReal
    if (-not $real) { Write-VxLog 'info' 'Testmodus: Es geht kein Paket raus – VELOX zeigt Beispielwerte.' }
    $rnd = New-Object System.Random(11)
    $base = @{ cloudflare = 9.0; google = 12.5; quad9 = 10.5; custom = 31.0 }
    for ($round = 1; $round -le $count; $round++) {
        Test-VxCancel
        Set-VxProgress (0.05 + 0.9 * ($round - 1) / $count) ('Ping {0} von {1} an {2} Ziel(e) …' -f $round, $count, $list.Count)
        $sw = [Diagnostics.Stopwatch]::StartNew()
        foreach ($t in $list) {
            if ($real) {
                if ($t.kind -ne 'tcp') { [void]$t.samples.Add((Invoke-VxIcmpPing $t.host 1000)) }
                if ($t.port -gt 0) { [void]$t.tcp.Add((Invoke-VxTcpPing $t.host $t.port 1500)) }
            } else {
                $b = [double]$base[[string]$t.id]
                $v = [math]::Round($b + 1.6 * $rnd.NextDouble() + $(if ($rnd.NextDouble() -lt 0.05) { 6 } else { 0 }), 0)
                if ($t.id -eq 'custom' -and $round -eq 7) { [void]$t.samples.Add($null) } else { [void]$t.samples.Add($v) }
                if ($t.port -gt 0) { [void]$t.tcp.Add([math]::Round($v + 0.4 + 0.5 * $rnd.NextDouble(), 2)) }
            }
        }
        $rest = 250 - [int]$sw.ElapsedMilliseconds
        if (-not $real) { $rest = 25 }
        if ($rest -gt 0) { Start-Sleep -Milliseconds $rest }
    }
    $rows = New-Object System.Collections.ArrayList
    foreach ($t in $list) {
        $icmp = Get-VxPingStats $t.samples.ToArray()
        $tcpStats = $null
        if ($t.port -gt 0) { $tcpStats = Get-VxPingStats $t.tcp.ToArray() }
        $main = $icmp
        $method = 'icmp'
        # many game servers drop ICMP: then the TCP handshake is the honest ping
        if ($null -ne $tcpStats -and ([int]$icmp.received -eq 0 -or $t.kind -eq 'tcp')) { $main = $tcpStats; $method = 'tcp' }
        $info = $null
        if ($t.id -eq 'custom') {
            if ($real) { $info = Get-VxFiveMServerInfo $t.host $t.port }
            else { $info = [ordered]@{ name = 'Beispiel-RP | Testmodus'; players = 187; maxPlayers = 2048 } }
        }
        $v = Get-VxPingVerdict $main
        [void]$rows.Add([ordered]@{ id = $t.id; label = $t.label; host = $t.host; port = $t.port; method = $method; stats = $main; icmp = $icmp; tcp = $tcpStats; server = $info; tone = $v.tone; verdict = $v.text; samples = @($main.sent) })
        Write-VxLog 'ok' ('{0}: Ø {1} ms, Jitter {2} ms, Verlust {3} %' -f $t.label, $main.avgMs, $main.jitterMs, $main.lossPct)
    }
    Set-VxProgress 1 'Fertig'
    return [ordered]@{ simulated = (-not $real); count = $count; targets = $rows.ToArray(); at = (Get-VxNowIso) }
}

# ================================================================== bufferbloat

function Get-VxLabLoaderSource {
    return @'
using System;
using System.IO;
using System.Net;
using System.Threading;

namespace VxLab {
    // Keeps a line busy for the bufferbloat test: n parallel HTTP streams that download (or upload)
    // until Stop() or the byte cap. Bytes is the running total.
    public sealed class Loader {
        private long bytes;
        private volatile bool stopping;
        private Thread[] threads;
        private readonly string url;
        private readonly bool upload;
        private readonly long cap;
        private string error;

        public Loader(string url, bool upload, long cap) { this.url = url; this.upload = upload; this.cap = cap; }
        public long Bytes { get { return Interlocked.Read(ref bytes); } }
        public string Error { get { return error; } }

        public void Start(int streams) {
            if (ServicePointManager.DefaultConnectionLimit < streams * 2 + 4) ServicePointManager.DefaultConnectionLimit = streams * 2 + 4;
            threads = new Thread[streams];
            for (int i = 0; i < streams; i++) {
                threads[i] = new Thread(Run);
                threads[i].IsBackground = true;
                threads[i].Start();
            }
        }

        public void Stop() {
            stopping = true;
            if (threads == null) return;
            foreach (Thread t in threads) t.Join(3000);
        }

        private void Run() {
            byte[] buf = new byte[65536];
            if (upload) new Random().NextBytes(buf);
            while (!stopping && Interlocked.Read(ref bytes) < cap) {
                HttpWebRequest req = null;
                try {
                    req = (HttpWebRequest)WebRequest.Create(url);
                    req.Timeout = 15000;
                    req.ReadWriteTimeout = 15000;
                    req.UserAgent = "VELOX";
                    if (upload) {
                        long len = 8L * 1024 * 1024;
                        req.Method = "POST";
                        req.ContentType = "application/octet-stream";
                        req.ContentLength = len;
                        req.AllowWriteStreamBuffering = false;
                        using (Stream s = req.GetRequestStream()) {
                            long sent = 0;
                            while (sent < len && !stopping) {
                                int n = (int)Math.Min(buf.Length, len - sent);
                                s.Write(buf, 0, n);
                                sent += n;
                                Interlocked.Add(ref bytes, n);
                            }
                        }
                        if (stopping) { req.Abort(); break; }
                        using (WebResponse resp = req.GetResponse()) { resp.Close(); }
                    } else {
                        using (WebResponse resp = req.GetResponse()) {
                            using (Stream s = resp.GetResponseStream()) {
                                int n;
                                while (!stopping && (n = s.Read(buf, 0, buf.Length)) > 0) {
                                    Interlocked.Add(ref bytes, n);
                                    if (Interlocked.Read(ref bytes) >= cap) break;
                                }
                            }
                        }
                        if (stopping) req.Abort();
                    }
                } catch (Exception e) {
                    if (!stopping) { error = e.Message; Thread.Sleep(300); }
                    if (req != null) { try { req.Abort(); } catch (Exception) { } }
                }
            }
        }
    }
}
'@
}

function Initialize-VxLabLoader {
    if ($null -ne ('VxLab.Loader' -as [type])) { return }
    Add-Type -TypeDefinition (Get-VxLabLoaderSource) -Language CSharp -ErrorAction Stop
}

# Added latency under load -> grade (data/lab/net.json "grades", Waveform-style thresholds).
function Get-VxBufferbloatGrade([double]$AddedMs) {
    $net = Get-VxLabNetData
    foreach ($g in @($net.grades)) {
        $max = Get-VxProp $g 'maxMs'
        if ($null -eq $max -or $AddedMs -lt [double]$max) { return [ordered]@{ grade = [string]$g.grade; text = [string]$g.text } }
    }
    return [ordered]@{ grade = 'F'; text = '' }
}

# One load phase: the loader runs while the target is pinged every 250 ms.
function Invoke-VxLoadPhase([string]$Url, [bool]$Upload, [long]$Cap, [int]$Seconds, [string]$PingHost, [double]$P0, [double]$P1, [string]$Step) {
    $ld = New-Object VxLab.Loader($Url, $Upload, $Cap)
    $pings = New-Object System.Collections.ArrayList
    $sw = [Diagnostics.Stopwatch]::StartNew()
    $ld.Start(4)
    try {
        # the first second only fills the pipe
        while ($sw.Elapsed.TotalSeconds -lt $Seconds) {
            Test-VxCancel
            $t0 = $sw.ElapsedMilliseconds
            $r = Invoke-VxIcmpPing $PingHost 1000
            if ($null -eq $r) { $r = Invoke-VxTcpPing $PingHost 443 1000 }
            if ($sw.Elapsed.TotalSeconds -ge 1.5) { [void]$pings.Add($r) }
            $mbit = [double]$ld.Bytes * 8 / [math]::Max(0.1, $sw.Elapsed.TotalSeconds) / 1e6
            Set-VxProgress ($P0 + ($P1 - $P0) * [math]::Min(1, $sw.Elapsed.TotalSeconds / $Seconds)) ('{0} – {1} Mbit/s, Ping {2} ms' -f $Step, (Format-VxNumber $mbit 0), $(if ($null -ne $r) { [int]$r } else { '–' }))
            $rest = 250 - ($sw.ElapsedMilliseconds - $t0)
            if ($rest -gt 0) { Start-Sleep -Milliseconds $rest }
            if ($ld.Bytes -ge $Cap) { break }
        }
    } finally { $ld.Stop() }
    $secs = $sw.Elapsed.TotalSeconds
    return @{ pings = $pings.ToArray(); bytes = [long]$ld.Bytes; mbit = [math]::Round([double]$ld.Bytes * 8 / [math]::Max(0.1, $secs) / 1e6, 1); error = $ld.Error }
}

# Job lab-bufferbloat {}: idle ping, then ping during a download and an upload (Cloudflare's official
# speed test endpoints). The grade comes from the worse of both added latencies.
function Invoke-VxLabBufferbloatJob($Params) {
    $net = Get-VxLabNetData
    $load = $net.load
    $pingHost = [string]$load.pingHost
    $real = Test-VxLabNetReal
    $idle = $null; $down = $null; $up = $null
    if ($real) {
        Initialize-VxLabLoader
        Set-VxProgress 0.03 'Ruhe-Ping wird gemessen …'
        $s = New-Object System.Collections.ArrayList
        for ($i = 0; $i -lt 16; $i++) {
            Test-VxCancel
            $r = Invoke-VxIcmpPing $pingHost 1000
            if ($null -eq $r) { $r = Invoke-VxTcpPing $pingHost 443 1000 }
            [void]$s.Add($r)
            Set-VxProgress (0.03 + 0.12 * $i / 16) ('Ruhe-Ping: {0} ms' -f $(if ($null -ne $r) { [int]$r } else { '–' }))
            Start-Sleep -Milliseconds 220
        }
        $idle = Get-VxPingStats $s.ToArray()
        if ([int]$idle.received -eq 0) { throw ('Keine Antwort von ' + $pingHost + ' – ohne Internetverbindung geht der Test nicht.') }
        $dl = Invoke-VxLoadPhase ([string]$load.download) $false ([long][double]$load.maxDownloadMB * 1MB) 10 $pingHost 0.15 0.6 'Download-Last'
        $down = Get-VxPingStats $dl.pings
        $ul = Invoke-VxLoadPhase ([string]$load.upload) $true ([long][double]$load.maxUploadMB * 1MB) 8 $pingHost 0.6 0.97 'Upload-Last'
        $up = Get-VxPingStats $ul.pings
        if ($dl.bytes -lt 1MB -and $dl.error) { Write-VxLog 'warn' ('Download-Last kam nicht zustande: ' + $dl.error) }
        if ($ul.bytes -lt 1MB -and $ul.error) { Write-VxLog 'warn' ('Upload-Last kam nicht zustande: ' + $ul.error) }
        $downMbit = $dl.mbit; $upMbit = $ul.mbit; $usedMB = [math]::Round(($dl.bytes + $ul.bytes) / 1MB, 0)
    } else {
        Write-VxLog 'info' 'Testmodus: Es wird nichts geladen – VELOX zeigt ein typisches Ergebnis (Kabel-Anschluss ohne SQM).'
        foreach ($p in @(0.1, 0.3, 0.5, 0.7, 0.9)) { Test-VxCancel; Set-VxProgress $p 'Bufferbloat-Test (Testmodus) …'; Start-Sleep -Milliseconds 80 }
        $idle = Get-VxPingStats @(11, 12, 11, 13, 12, 11, 12, 12, 11, 12, 13, 11, 12, 11, 12, 12)
        $down = Get-VxPingStats @(38, 44, 51, 47, 55, 49, 46, 52, 58, 45, 50, 48, 53, 47, 49, 51, 44, 50, 56, 48, 52, 49, 47, 51, 46, 50, 53, 49, 48, 50, 52, 47, 49)
        $up = Get-VxPingStats @(18, 21, 19, 22, 20, 19, 23, 21, 20, 22, 19, 21, 20, 22, 21, 20, 19, 21, 22, 20, 21, 19, 20, 21, 22, 20)
        $downMbit = 247.3; $upMbit = 48.1; $usedMB = 0
    }
    $addDown = [math]::Max(0.0, [double]$down.medianMs - [double]$idle.medianMs)
    $addUp = [math]::Max(0.0, [double]$up.medianMs - [double]$idle.medianMs)
    if ($null -eq $down.medianMs) { $addDown = 0.0 }
    if ($null -eq $up.medianMs) { $addUp = 0.0 }
    $worst = [math]::Max($addDown, $addUp)
    $g = Get-VxBufferbloatGrade $worst
    Set-VxProgress 1 'Fertig'
    Write-VxLog 'ok' ('Bufferbloat: Note {0} – +{1} ms im Download, +{2} ms im Upload.' -f $g.grade, [int]$addDown, [int]$addUp)
    return [ordered]@{
        simulated = (-not $real); grade = $g.grade; text = $g.text; addedMs = [math]::Round($worst, 1)
        idle = $idle; download = [ordered]@{ ping = $down; addedMs = [math]::Round($addDown, 1); mbit = $downMbit }
        upload = [ordered]@{ ping = $up; addedMs = [math]::Round($addUp, 1); mbit = $upMbit }
        usedMB = $usedMB; source = [string]$load.source; at = (Get-VxNowIso)
    }
}

# ================================================================== DNS benchmark

# A standard DNS query (RD set) for the A record of $Name.
function New-VxDnsQuery([int]$Id, [string]$Name) {
    $b = New-Object System.Collections.Generic.List[byte]
    foreach ($x in @((($Id -shr 8) -band 0xFF), ($Id -band 0xFF), 0x01, 0x00, 0x00, 0x01, 0, 0, 0, 0, 0, 0)) { $b.Add([byte]$x) }
    foreach ($label in $Name.Trim('.').Split('.')) {
        $bytes = [Text.Encoding]::ASCII.GetBytes($label)
        $b.Add([byte]$bytes.Length)
        foreach ($c in $bytes) { $b.Add($c) }
    }
    foreach ($x in @(0, 0, 1, 0, 1)) { $b.Add([byte]$x) }
    return $b.ToArray()
}

# Header of an answer: @{ id; rcode; answers } or $null when it is not a DNS response.
function Read-VxDnsHeader([byte[]]$Data) {
    if ($null -eq $Data -or $Data.Length -lt 12) { return $null }
    if (($Data[2] -band 0x80) -eq 0) { return $null }
    return @{ id = ([int]$Data[0] -shl 8) -bor [int]$Data[1]; rcode = [int]($Data[3] -band 0x0F); answers = ([int]$Data[6] -shl 8) -bor [int]$Data[7] }
}

# One query straight to a resolver over UDP: @{ ok; ms; rcode } (ok = NOERROR with an answer).
function Invoke-VxDnsQuery([string]$Server, [int]$Port, [string]$Name, [int]$TimeoutMs = 1200) {
    $ip = [System.Net.IPAddress]::Parse($Server)
    $u = New-Object System.Net.Sockets.UdpClient($ip.AddressFamily)
    try {
        $u.Client.ReceiveTimeout = $TimeoutMs
        $u.Connect($ip, $Port)
        $id = Get-Random -Minimum 1 -Maximum 65535
        $q = New-VxDnsQuery $id $Name
        $sw = [Diagnostics.Stopwatch]::StartNew()
        [void]$u.Send($q, $q.Length)
        while ($true) {
            $ep = New-Object System.Net.IPEndPoint($ip, 0)
            $data = $null
            try { $data = $u.Receive([ref]$ep) } catch { return @{ ok = $false; ms = $null; rcode = -1 } }
            $h = Read-VxDnsHeader $data
            if ($null -ne $h -and $h.id -eq $id) {
                $ms = [math]::Round($sw.Elapsed.TotalMilliseconds, 1)
                return @{ ok = ($h.rcode -eq 0 -and $h.answers -gt 0); ms = $ms; rcode = $h.rcode }
            }
            if ($sw.ElapsedMilliseconds -gt $TimeoutMs) { return @{ ok = $false; ms = $null; rcode = -1 } }
        }
    } finally { $u.Close() }
}

# The DNS servers Windows uses now (adapter with a default gateway), IPv4 first.
function Get-VxCurrentDnsServers {
    $out = New-Object System.Collections.Generic.List[string]
    foreach ($ni in @([System.Net.NetworkInformation.NetworkInterface]::GetAllNetworkInterfaces())) {
        try {
            if ($ni.OperationalStatus -ne [System.Net.NetworkInformation.OperationalStatus]::Up) { continue }
            if ($ni.NetworkInterfaceType -eq [System.Net.NetworkInformation.NetworkInterfaceType]::Loopback) { continue }
            $p = $ni.GetIPProperties()
            if (@($p.GatewayAddresses).Count -eq 0) { continue }
            foreach ($d in @($p.DnsAddresses)) { if ($d.AddressFamily -eq [System.Net.Sockets.AddressFamily]::InterNetwork -and -not $out.Contains($d.ToString())) { $out.Add($d.ToString()) } }
            foreach ($d in @($p.DnsAddresses)) { if ($d.AddressFamily -eq [System.Net.Sockets.AddressFamily]::InterNetworkV6 -and -not $d.IsIPv6LinkLocal -and -not $out.Contains($d.ToString())) { $out.Add($d.ToString()) } }
        } catch { $null = $_ }
    }
    return $out.ToArray()
}

# Job lab-dns-bench {}: every resolver gets the same domains twice (first round = cold, second =
# cached at the resolver), interleaved so no resolver profits from timing. Fastest = lowest median
# among resolvers that missed at most 10 %.
function Invoke-VxLabDnsBenchJob($Params) {
    $ctx = $global:VxCtx
    $net = Get-VxLabNetData
    $real = Test-VxLabNetReal
    $domains = @($net.dnsDomains | ForEach-Object { [string]$_ })
    $res = New-Object System.Collections.ArrayList
    $current = @()
    if ($real -and -not $ctx.Simulate) { $current = @(Get-VxCurrentDnsServers) }
    if ($ctx.Simulate -and $ctx.ContainsKey('TestLabDns') -and $null -ne $ctx.TestLabDns) { $current = @($ctx.TestLabDns.current) }
    if (-not $real) { $current = @('192.168.178.1') }
    $curMarked = $false
    foreach ($r in @($net.dnsResolvers)) {
        $isCur = ($current.Count -gt 0 -and (@([string]$r.ip, [string](Get-VxProp $r 'ip2' '')) -contains $current[0]))
        if ($isCur) { $curMarked = $true }
        [void]$res.Add(@{ id = [string]$r.id; label = [string]$r.label; ip = [string]$r.ip; port = 53; tweak = [string]$r.tweak; current = $isCur; times = (New-Object System.Collections.ArrayList); cold = (New-Object System.Collections.ArrayList); miss = 0; seq = 0; dead = $false })
    }
    if ($current.Count -gt 0 -and -not $curMarked) {
        [void]$res.Insert(0, @{ id = 'current'; label = 'Dein aktueller DNS'; ip = [string]$current[0]; port = 53; tweak = $null; current = $true; times = (New-Object System.Collections.ArrayList); cold = (New-Object System.Collections.ArrayList); miss = 0; seq = 0; dead = $false })
    }
    # Netzwerk-Optimierer: the user's own DNS servers join the benchmark (params.extra = [{ label, ip }], at most 6)
    $xi = 0
    foreach ($x in @(Get-VxProp $Params 'extra' @())) {
        $xip = [string](Get-VxProp $x 'ip' '')
        $xo = $null
        if (-not [System.Net.IPAddress]::TryParse($xip, [ref]$xo)) { continue }
        if (@($res | Where-Object { $_.ip -eq $xip }).Count -gt 0) { continue }
        $xi++
        if ($xi -gt 6) { break }
        $xl = [string](Get-VxProp $x 'label' ('Eigener DNS ' + $xi))
        if ($xl.Length -gt 40) { $xl = $xl.Substring(0, 40) }
        [void]$res.Add(@{ id = ('extra' + $xi); label = $xl; ip = $xip; port = 53; tweak = $null; current = ($current.Count -gt 0 -and $current[0] -eq $xip); times = (New-Object System.Collections.ArrayList); cold = (New-Object System.Collections.ArrayList); miss = 0; seq = 0; dead = $false })
    }
    # tests: point resolvers at local fake servers (127.0.0.1:<port>)
    if ($ctx.Simulate -and $ctx.ContainsKey('TestLabDns') -and $null -ne $ctx.TestLabDns) {
        foreach ($x in $res) { $o = Get-VxProp $ctx.TestLabDns.servers $x.id; if ($null -ne $o) { $x.ip = [string]$o.ip; $x.port = [int]$o.port } }
    }
    $simMs = @{ current = 24.0; cloudflare = 10.5; google = 15.8; quad9 = 18.6; adguard = 26.4 }
    for ($i = 1; $i -le 6; $i++) { $simMs['extra' + $i] = 14.0 + 4.0 * $i }
    $total = 2 * $domains.Count
    $k = 0
    $rnd = New-Object System.Random(5)
    for ($round = 1; $round -le 2; $round++) {
        foreach ($d in $domains) {
            $k++
            Test-VxCancel
            Set-VxProgress (0.05 + 0.9 * $k / $total) ('DNS-Abfrage {0} von {1}: {2}' -f $k, $total, $d)
            $order = @($res | Sort-Object { $rnd.Next() })
            foreach ($x in $order) {
                if ($x.dead) { continue }
                $q = $null
                if ($real) { $q = Invoke-VxDnsQuery $x.ip $x.port $d 1200 }
                else {
                    $b = [double]$simMs[[string]$x.id]
                    if ($round -eq 1) { $b = $b * 1.9 + 8 }
                    $q = @{ ok = $true; ms = [math]::Round($b * (0.8 + 0.5 * $rnd.NextDouble()), 1); rcode = 0 }
                    if ($x.id -eq 'current' -and $k -eq 9) { $q = @{ ok = $false; ms = $null; rcode = -1 } }
                }
                if ($q.ok) { [void]$x.times.Add([double]$q.ms); if ($round -eq 1) { [void]$x.cold.Add([double]$q.ms) }; $x.seq = 0 }
                else { $x.miss++; $x.seq++; if ($x.seq -ge 5 -and $x.times.Count -eq 0) { $x.dead = $true } }
            }
            if (-not $real) { Start-Sleep -Milliseconds 15 }
        }
    }
    $rows = New-Object System.Collections.ArrayList
    foreach ($x in $res) {
        $t = [double[]]$x.times.ToArray()
        $q = $t.Count + [int]$x.miss
        $med = $null; $cold = $null; $warm = $null
        if ($t.Count -gt 0) { $med = [math]::Round((Get-VxMedian $t), 1) }
        if ($x.cold.Count -gt 0) { $cold = [math]::Round((Get-VxMedian ([double[]]$x.cold.ToArray())), 1) }
        [void]$rows.Add([ordered]@{ id = $x.id; label = $x.label; ip = $x.ip; tweak = $x.tweak; current = [bool]$x.current; medianMs = $med; coldMs = $cold; queries = $q; misses = [int]$x.miss; unreachable = [bool]$x.dead; fastest = $false })
    }
    $ok = @($rows | Where-Object { $null -ne $_.medianMs -and $_.misses -le [math]::Ceiling(0.1 * $_.queries) } | Sort-Object { [double]$_.medianMs })
    $fast = $null
    if ($ok.Count -gt 0) { $ok[0].fastest = $true; $fast = $ok[0] }
    $sorted = @($rows | Sort-Object @{ Expression = { if ($null -eq $_.medianMs) { 99999 } else { [double]$_.medianMs } } })
    $cur = @($rows | Where-Object { $_.current })
    $gain = $null
    if ($null -ne $fast -and $cur.Count -gt 0 -and $null -ne $cur[0].medianMs -and -not $fast.current) { $gain = [math]::Round([double]$cur[0].medianMs - [double]$fast.medianMs, 1) }
    Set-VxProgress 1 'Fertig'
    if ($null -ne $fast) { Write-VxLog 'ok' ('Schnellster DNS: {0} ({1} ms Median).' -f $fast.label, $fast.medianMs) }
    return [ordered]@{ simulated = (-not $real); domains = $domains.Count; resolvers = $sorted; fastest = $(if ($null -ne $fast) { $fast.id } else { $null }); gainMs = $gain; current = $current; at = (Get-VxNowIso) }
}
