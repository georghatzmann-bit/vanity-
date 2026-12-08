# VELOX - Gaming Lab backend tests (group "lab"), dot-sourced by tests/Run-Tests.ps1.
# Simulate mode only; the real code paths (PresentMon runner, download + SHA-256, DNS over UDP, TCP
# ping) run against local fakes on 127.0.0.1 - never the internet, never the real system.

$LabFx = Join-Path (Join-Path $TestRoot 'fixtures') 'lab'

function New-LabJob {
    $global:VxJob = [hashtable]::Synchronized(@{ id = 'lab'; type = 'lab'; cancel = $false; skip = $false; skippable = $false; progress = 0.0; step = ''
            log = [System.Collections.ArrayList]::Synchronized((New-Object System.Collections.ArrayList)); nextIndex = 0; lockObj = (New-Object object); live = $null })
    return $global:VxJob
}

function New-LabContext([switch]$RealData) {
    $dd = $FixtureData
    if ($RealData) { $dd = Join-Path $AppRoot 'data' }
    $c = New-TestContext -DataDir $dd
    $c.TestToolMs = 30
    $c.TestLabSeed = 7
    $null = New-LabJob
    return $c
}

# A one-shot fake DNS server on 127.0.0.1 (answers every A query with 1.2.3.4 after $DelayMs).
function Start-FakeDns([int]$DelayMs = 0, [switch]$Silent) {
    $u = New-Object System.Net.Sockets.UdpClient((New-Object System.Net.IPEndPoint([System.Net.IPAddress]::Loopback, 0)))
    $port = ([System.Net.IPEndPoint]$u.Client.LocalEndPoint).Port
    $sync = [hashtable]::Synchronized(@{ stop = $false; count = 0 })
    $ps = [PowerShell]::Create()
    $null = $ps.AddScript({
            param($u, $sync, $delay, $silent)
            $u.Client.ReceiveTimeout = 200
            while (-not $sync.stop) {
                $ep = New-Object System.Net.IPEndPoint([System.Net.IPAddress]::Any, 0)
                try { $q = $u.Receive([ref]$ep) } catch { continue }
                $sync.count++
                if ($silent) { continue }
                if ($delay -gt 0) { Start-Sleep -Milliseconds $delay }
                $r = New-Object System.Collections.Generic.List[byte]
                $r.Add($q[0]); $r.Add($q[1]); $r.Add(0x81); $r.Add(0x80); $r.Add(0); $r.Add(1); $r.Add(0); $r.Add(1); $r.Add(0); $r.Add(0); $r.Add(0); $r.Add(0)
                for ($i = 12; $i -lt $q.Length; $i++) { $r.Add($q[$i]) }
                foreach ($b in @(0xC0, 0x0C, 0, 1, 0, 1, 0, 0, 0, 60, 0, 4, 1, 2, 3, 4)) { $r.Add([byte]$b) }
                $a = $r.ToArray()
                [void]$u.Send($a, $a.Length, $ep)
            }
            $u.Close()
        }).AddArgument($u).AddArgument($sync).AddArgument($DelayMs).AddArgument([bool]$Silent)
    $h = $ps.BeginInvoke()
    return @{ port = $port; sync = $sync; ps = $ps; handle = $h }
}
function Stop-Fake($F) { $F.sync.stop = $true; try { [void]$F.handle.AsyncWaitHandle.WaitOne(3000); $F.ps.Dispose() } catch { $null = $_ } }

# A tiny HTTP server on 127.0.0.1 that serves $Bytes for every GET (for the download test).
function Start-FakeHttp([byte[]]$Bytes) {
    $port = Get-VxFreePort
    $l = New-Object System.Net.HttpListener
    $l.Prefixes.Add('http://127.0.0.1:' + $port + '/')
    $l.Start()
    $sync = [hashtable]::Synchronized(@{ stop = $false; count = 0 })
    $ps = [PowerShell]::Create()
    $null = $ps.AddScript({
            param($l, $bytes, $sync)
            while (-not $sync.stop) {
                $t = $l.GetContextAsync()
                while (-not $t.Wait(200)) { if ($sync.stop) { return } }
                $c = $t.Result
                $sync.count++
                $c.Response.ContentType = 'application/octet-stream'
                $c.Response.ContentLength64 = $bytes.Length
                $c.Response.OutputStream.Write($bytes, 0, $bytes.Length)
                $c.Response.Close()
            }
        }).AddArgument($l).AddArgument($Bytes).AddArgument($sync)
    $h = $ps.BeginInvoke()
    return @{ port = $port; sync = $sync; ps = $ps; handle = $h; listener = $l }
}

# ------------------------------------------------------------------ PresentMon CSV + statistics

Test-Case 'lab' 'PresentMon-CSV (2.6.1-Standardspalten): Spiel-Swapchain gewählt, Overlay und fremde Prozesse ignoriert, Kennzahlen exakt' {
    $null = New-LabContext
    $text = [IO.File]::ReadAllText((Join-Path $LabFx 'presentmon-2.6.1-gta5.csv'))
    $hdr = ($text -split "`n")[0].Trim()
    Assert-Equal ((Get-VxPresentMonColumns) -join ',') $hdr 'Fixture-Kopfzeile = Get-VxPresentMonColumns (2.6.1)'
    $p = ConvertFrom-VxPresentMonCsv $text 'GTA5.exe'
    Assert-True $p.ok ('Parser ok: ' + $p.error)
    Assert-Equal 1200 $p.frames.Count 'Frames der Haupt-Swapchain'
    Assert-Equal 2 $p.groups 'zwei Swapchains von GTA5.exe'
    Assert-Equal '0x1F6A4B2C0D0' $p.swapChain 'Swapchain mit den meisten Frames'
    Assert-Equal 14872 $p.pid 'Prozess-ID'
    Assert-Equal 'Hardware: Independent Flip' $p.insights.presentMode 'PresentMode'
    Assert-Equal 0.5 $p.insights.gpuBusyShare 'GPU-Anteil (CPU-Limit)'
    Assert-Equal 2.5 $p.insights.displayMs 'Anzeige-Verzögerung'
    Assert-Equal 0.2 $p.insights.droppedPct 'nicht angezeigte Frames (NA)'
    $all = ConvertFrom-VxPresentMonCsv $text ''
    Assert-Equal 3 $all.groups 'ohne Filter: drei Gruppen'
    Assert-Equal 1200 $all.frames.Count 'ohne Filter gewinnt trotzdem das Spiel'
    $s = Get-VxFrameStats $p.frames
    Assert-Equal 123.5 $s.avgFps 'Ø FPS = 1200 / 9,7132 s'
    Assert-Equal 56.4 $s.low1 '1 % Low = Ø der 12 langsamsten Frames'
    Assert-Equal 25.0 $s.low01 '0,1 % Low = langsamster Frame (40 ms)'
    Assert-Equal 8.6 $s.p50 'Median'
    Assert-Equal 8.6 $s.p99 'P99'
    Assert-Equal 40.0 $s.p999 'P99,9'
    Assert-Equal 40.0 $s.maxFt 'Max'
    Assert-Equal 18.6 $s.stutterLimit 'Ruckler-Grenze = max(2 x Median, Median + 10 ms)'
    Assert-Equal 4 $s.stutters 'drei 40-ms- und ein 24-ms-Hänger'
    Assert-Equal 6 @($s.segFps).Count 'sechs Segmente für die Messschwankung'
    $notes = @(Get-VxRunInsightTexts $p.insights $s)
    Assert-True (@($notes | Where-Object { $_.id -eq 'limit' -and $_.text -match 'CPU-Limit' }).Count -eq 1) 'Hinweis CPU-Limit'
    Assert-True (@($notes | Where-Object { $_.id -eq 'mode' -and $_.tone -eq 'good' }).Count -eq 1) 'Hinweis Independent Flip'
}

Test-Case 'lab' 'PresentMon-CSV: 1.x- und --v2_metrics-Spaltennamen, kaputte/leere Dateien geben eine deutsche Meldung' {
    $null = New-LabContext
    $text = [IO.File]::ReadAllText((Join-Path $LabFx 'presentmon-2.6.1-gta5.csv'))
    $v2 = $text.Replace(',MsBetweenPresents,', ',FrameTime,').Replace(',MsGPUBusy,', ',GPUBusy,')
    $p2 = ConvertFrom-VxPresentMonCsv $v2 'GTA5.exe'
    Assert-True ($p2.ok -and $p2.frames.Count -eq 1200) 'v2: FrameTime'
    $v1 = "Application,ProcessID,SwapChainAddress,Runtime,SyncInterval,PresentFlags,Dropped,TimeInSeconds,msInPresentAPI,msBetweenPresents`nGame.exe,1,0x1,DXGI,0,0,0,0.01,0.1,10.0`nGame.exe,1,0x1,DXGI,0,0,0,0.02,0.1,10.0`n"
    $p1 = ConvertFrom-VxPresentMonCsv $v1 ''
    Assert-True ($p1.ok -and $p1.frames.Count -eq 2) 'v1: msBetweenPresents'
    Assert-True (-not (ConvertFrom-VxPresentMonCsv '' '').ok) 'leer'
    $bad = ConvertFrom-VxPresentMonCsv "foo,bar`n1,2`n" ''
    Assert-True (-not $bad.ok -and $bad.error -match 'Format') ('unbekanntes Format: ' + $bad.error)
    $none = ConvertFrom-VxPresentMonCsv $text 'Other.exe'
    Assert-True (-not $none.ok -and $none.error -match 'Keine Frames') 'falscher Prozess'
    # the simulated output is the same format and goes through the same parser
    $sim = ConvertFrom-VxPresentMonCsv (New-VxSimPresentMonCsv 'GTA5.exe' 10 3 120) 'GTA5.exe'
    Assert-True ($sim.ok -and $sim.frames.Count -gt 1000) 'Testmodus-CSV'
}

Test-Case 'lab' 'VORHER/NACHHER: gleiche Läufe = innerhalb der Messschwankung, 10 % mehr FPS = messbar besser, Hinweise' {
    $null = New-LabContext
    $mk = {
        param([string]$id, [double]$scale, [string]$exe)
        $ft = New-Object System.Collections.Generic.List[double]
        $rnd = New-Object System.Random(9)
        for ($i = 0; $i -lt 6000; $i++) { $ft.Add((7.0 + 0.6 * $rnd.NextDouble()) / $scale) }
        return @{ id = $id; game = @{ exe = $exe }; stats = (Get-VxFrameStats $ft.ToArray()); simulated = $false }
    }
    $a = & $mk 'a' 1.0 'GTA5.exe'
    $b = & $mk 'b' 1.0 'GTA5.exe'
    $c = Compare-VxLabRuns $a $b
    Assert-Equal 'same' $c.verdict 'identische Läufe'
    Assert-True ($c.text -match 'innerhalb der Messschwankung') $c.text
    Assert-True ([double]$c.metrics[0].noisePct -ge 2.0) 'Mindest-Schwankung 2 %'
    $f = & $mk 'f' 1.1 'GTA5.exe'
    $c2 = Compare-VxLabRuns $a $f
    Assert-Equal 'better' $c2.verdict '10 % schneller'
    Assert-True ($c2.metrics[0].significant -and $c2.metrics[0].diffPct -gt 9) 'Ø FPS +10 %'
    Assert-True ($c2.text -match '^Nachher im Schnitt 10,0 % mehr FPS') $c2.text
    $s = & $mk 's' 0.85 'GTA5.exe'
    Assert-Equal 'worse' (Compare-VxLabRuns $a $s).verdict 'langsamer'
    $o = & $mk 'o' 1.0 'cs2.exe'
    Assert-True (@((Compare-VxLabRuns $a $o).notes) -match 'verschiedene Spiele').Count -ge 1 'Hinweis verschiedene Spiele'
}

# ------------------------------------------------------------------ benchmark job

Test-Case 'lab' 'lab-bench im Testmodus: Lauf gespeichert (tag/source für den KI-Tuner), Liste, Umbenennen, Löschen' {
    $ctx = New-LabContext
    $r = Invoke-VxLabBenchJob @{ exe = 'GTA5.exe'; name = 'GTA V'; seconds = 10; delay = 0; label = 'Vorher'; tag = 'tuner:gta5:round1:before'; source = 'tuner' }
    $run = $r.run
    Assert-True ($run.id -match '^\d{8}-\d{6}-[0-9a-f]{4}$') 'Lauf-ID'
    Assert-Equal 'tuner:gta5:round1:before' $run.tag 'tag gespeichert'
    Assert-Equal 'tuner' $run.source 'source gespeichert'
    Assert-True $run.simulated 'Testmodus markiert'
    Assert-True ([double]$run.stats.avgFps -gt 100 -and [double]$run.stats.avgFps -lt 180) ('Ø FPS plausibel: ' + $run.stats.avgFps)
    $r2 = Invoke-VxLabBenchJob @{ exe = 'GTA5.exe'; seconds = 10; delay = 0; tag = 'bad tag with spaces'; source = 'NOPE!' }
    Assert-Equal '' $r2.run.tag 'ungültiger tag wird verworfen'
    Assert-Equal 'lab' $r2.run.source 'ungültige source -> lab'
    Assert-Equal 2 @(Get-VxLabRunList).Count 'zwei Läufe'
    Assert-Equal 1 @(Get-VxLabRunList -Tag 'tuner:gta5:').Count 'Filter nach tag-Präfix'
    $full = Get-VxLabRun $run.id -Frames
    Assert-True (@($full.ft).Count -eq [int]$run.stats.frames) 'Frame-Zeiten gespeichert'
    $null = Set-VxLabRunLabel $run.id 'Nach Preset Gaming Max mit sehr langem Namen über vierzig Zeichen'
    Assert-Equal 40 ([string](Get-VxLabRun $run.id).label).Length 'Name auf 40 Zeichen gekürzt'
    Assert-True (Remove-VxLabRun $run.id) 'gelöscht'
    Assert-True ($null -eq (Get-VxLabRun $run.id)) 'weg'
    Assert-True ($null -eq (Get-VxLabRun '..\..\x')) 'Pfad-ID abgelehnt'
    Assert-True ([IO.Directory]::Exists((Join-Path $ctx.DataRoot 'lab-sim'))) 'Testmodus nutzt lab-sim'
    $err = $null
    try { $null = Invoke-VxLabBenchJob @{ exe = '..\evil.exe' } } catch { $err = $_.Exception.Message }
    Assert-True ($null -eq $err -or $err -notmatch 'evil') 'Pfadteile werden entfernt'
    try { $null = Invoke-VxLabBenchJob @{ exe = 'no-exe' }; throw 'kein Fehler' } catch { Assert-True ($_.Exception.Message -match 'Kein gültiges Spiel') $_.Exception.Message }
}

Test-Case 'lab' 'lab-bench mit echtem Prozess-Runner (Fake-PresentMon): Argumente, CSV, Auswertung, Fehlermeldung bei fehlenden Rechten' {
    $ctx = New-LabContext
    $lab = Get-VxLabShared
    $lab.simProcs['GTA5'] = 4321
    $ctx.TestPresentMon = @{ file = $HostExe; prefix = @('-NoProfile', '-File', (Join-Path $LabFx 'fake-presentmon.ps1')) }
    $r = Invoke-VxLabBenchJob @{ exe = 'GTA5.exe'; seconds = 5; delay = 0; label = 'echt' }
    Assert-Equal 123.5 $r.run.stats.avgFps 'Werte aus der Fake-PresentMon-CSV'
    Assert-Equal 4 $r.run.stats.stutters 'Ruckler'
    Assert-True (-not $r.run.simulated) 'echte Auswertung'
    Assert-Equal 0 @([IO.Directory]::GetFiles((Get-VxLabDir), 'capture-*.csv')).Count 'Mess-CSV wieder gelöscht'
    $env:VELOX_FAKE_PM_FAIL = 'denied'
    try {
        try { $null = Invoke-VxLabBenchJob @{ exe = 'GTA5.exe'; seconds = 5; delay = 0 }; throw 'kein Fehler' } catch { Assert-True ($_.Exception.Message -match 'Administratorrechte') $_.Exception.Message }
    } finally { $env:VELOX_FAKE_PM_FAIL = $null }
    $lab.simProcs.Clear()
    try { $null = Invoke-VxLabBenchJob @{ exe = 'GTA5.exe'; seconds = 5; delay = 0 }; throw 'kein Fehler' } catch { Assert-True ($_.Exception.Message -match 'läuft gerade nicht') $_.Exception.Message }
    $ctx.Remove('TestPresentMon')
}

Test-Case 'lab' 'PresentMon laden: Download über .part, SHA-256 geprüft, falsche Prüfsumme verworfen; tools.json ist fest auf GitHub-Release gepinnt' {
    $ctx = New-LabContext -RealData
    $spec = (Get-VxLabData).tools.presentmon
    Assert-True ([string]$spec.url -match '^https://github\.com/GameTechDev/PresentMon/releases/download/v[\d.]+/PresentMon-[\d.]+-x64\.exe$') ('offizielle URL: ' + $spec.url)
    Assert-True ([string]$spec.sha256 -match '^[0-9a-f]{64}$') 'SHA-256'
    Assert-Equal 'MIT' ([string]$spec.license) 'Lizenz'
    # simulated: nothing downloaded
    $r0 = Invoke-VxLabToolInstallJob @{}
    Assert-True ($r0.simulated -and (Get-VxPresentMonStatus).installed) 'Testmodus: gilt als geladen'
    # real download path against a local server
    $bytes = [Text.Encoding]::ASCII.GetBytes(('MZ fake presentmon ' * 200))
    $sha = ([BitConverter]::ToString([Security.Cryptography.SHA256]::Create().ComputeHash($bytes))).Replace('-', '').ToLowerInvariant()
    $srv = Start-FakeHttp $bytes
    try {
        $ctx.LabDownloadTest = $true
        $t = ConvertTo-VxHashtable (Get-VxLabData).tools
        $t.presentmon.url = 'http://127.0.0.1:' + $srv.port + '/PresentMon.exe'
        $t.presentmon.sha256 = $sha
        $t.presentmon.size = $bytes.Length
        $ctx.LabData.tools = $t
        $r = Invoke-VxLabToolInstallJob @{}
        Assert-True ($r.ok -and -not $r.simulated) 'geladen'
        $st = Get-VxPresentMonStatus
        Assert-True ($st.installed -and $st.verified) 'installiert + geprüft'
        Assert-True ([IO.File]::Exists((Get-VxPresentMonPath))) 'Datei im Datenordner unter tools\presentmon\<version>'
        $lock = Open-VxVerifiedExe (Get-VxPresentMonPath) $sha
        Assert-True ($null -ne $lock) 'vor dem Start geprüft und gesperrt'
        $locked = $false
        try { [IO.File]::Delete((Get-VxPresentMonPath)) } catch { $locked = $true }
        $lock.Dispose()
        if (Test-VxWindows) { Assert-True $locked 'während des Starts nicht austauschbar' }
        [IO.File]::Delete((Get-VxPresentMonPath))
        $t.presentmon.sha256 = ('0' * 64)
        $ctx.Cache.Clear()
        try { $null = Invoke-VxLabToolInstallJob @{}; throw 'kein Fehler' } catch { Assert-True ($_.Exception.Message -match 'Prüfsumme stimmt nicht') $_.Exception.Message }
        Assert-True (-not [IO.File]::Exists((Get-VxPresentMonPath))) 'falsche Datei nicht behalten'
        Assert-Equal 0 @([IO.Directory]::GetFiles((Get-VxPresentMonDir), '*.part')).Count 'keine .part-Reste'
        $t.presentmon.url = 'ftp://example.com/x.exe'
        try { $null = Invoke-VxLabToolInstallJob @{}; throw 'kein Fehler' } catch { Assert-True ($_.Exception.Message -match 'nur HTTPS') $_.Exception.Message }
    } finally { Stop-Fake $srv; try { $srv.listener.Stop() } catch { $null = $_ } }
}

# ------------------------------------------------------------------ latency + network

Test-Case 'lab' 'Latenz-Check: Timer, BCD-Werte mit Katalog-Tweak, HPET, DPC/ISR mit Urteil' {
    $ctx = New-LabContext -RealData
    $ctx.Sim.bcd['useplatformclock'] = 'Yes'
    $r = Invoke-VxLabLatencyJob @{}
    Assert-True ($null -ne $r.timer -and [double]$r.timer.finestMs -eq 0.5) 'Timer'
    $u = @($r.bcd | Where-Object { $_.name -eq 'useplatformclock' })[0]
    Assert-True ($u.state -eq 'set' -and $u.hint -match 'HPET') 'HPET erzwungen erkannt'
    foreach ($b in @($r.bcd)) { Assert-True ($null -ne (Get-VxTweak ([string]$b.tweak))) ('Katalog-Tweak existiert: ' + $b.tweak) }
    Assert-True ($r.dpc.cores.Count -ge 1 -and $r.dpcVerdict -eq 'good') 'DPC gemessen'
    Assert-True ($r.timerNote -match 'pro Programm') 'ehrlicher Hinweis zur Timer-Auflösung'
}

Test-Case 'lab' 'Netz: Ziel-Eingabe, Ping-Statistik (Jitter, Verlust), Bufferbloat-Noten, TCP-Ping gegen lokalen Port' {
    $ctx = New-LabContext -RealData
    Assert-Equal '123.45.67.89|30120' ((Resolve-VxLabTarget '123.45.67.89:30120').host + '|' + (Resolve-VxLabTarget '123.45.67.89:30120').port) 'IP:Port'
    Assert-Equal 30120 (Resolve-VxLabTarget '10.0.0.5').port 'Standard-Port FiveM'
    Assert-Equal 'play.example.de' (Resolve-VxLabTarget 'fivem://play.example.de:30121').host 'Domain + Schema'
    Assert-Equal '2001:db8::1' (Resolve-VxLabTarget '[2001:db8::1]:30120').host 'IPv6'
    foreach ($bad in @('', 'a b c', '1.2.3.4:99999', 'http://x', 'evil;rm')) { $e = $null; try { $null = Resolve-VxLabTarget $bad } catch { $e = $_ }; Assert-True ($null -ne $e) ('abgelehnt: ' + $bad) }
    $s = Get-VxPingStats @(10, 12, $null, 11, 15)
    Assert-Equal 20.0 $s.lossPct 'Verlust'
    Assert-Equal 12.0 $s.avgMs 'Ø'
    Assert-Equal 3.0 $s.jitterMs 'Jitter = Ø |Δ| aufeinanderfolgender Antworten (2, 4)'
    Assert-Equal 'bad' (Get-VxPingVerdict $s).tone 'Verlust = schlecht'
    Assert-Equal 'A+' (Get-VxBufferbloatGrade 3).grade 'A+'
    Assert-Equal 'B' (Get-VxBufferbloatGrade 45).grade 'B'
    Assert-Equal 'F' (Get-VxBufferbloatGrade 900).grade 'F'
    $l = New-Object System.Net.Sockets.TcpListener([System.Net.IPAddress]::Loopback, 0)
    $l.Start()
    try {
        $port = ([System.Net.IPEndPoint]$l.LocalEndpoint).Port
        $ms = Invoke-VxTcpPing '127.0.0.1' $port 1500
        Assert-True ($null -ne $ms -and $ms -lt 1000) ('TCP-Ping ' + $ms)
    } finally { $l.Stop() }
    Assert-True ($null -eq (Invoke-VxTcpPing '127.0.0.1' 1 500)) 'geschlossener Port = keine Antwort'
    $r = Invoke-VxLabNetJob @{ targets = @('cloudflare', 'google'); custom = '123.45.67.89:30120'; count = 10 }
    Assert-True ($r.simulated -and @($r.targets).Count -eq 3) 'Testmodus: drei Ziele, nichts gesendet'
    $bb = Invoke-VxLabBufferbloatJob @{}
    Assert-True ($bb.grade -match '^[A-F]\+?$' -and $bb.simulated) 'Bufferbloat-Testmodus'
}

Test-Case 'lab' 'DNS-Vergleich: echte UDP-Abfragen gegen lokale Fake-Server, schnellster gewinnt, toter Server wird erkannt; Resolver passen zu den Katalog-Tweaks' {
    $ctx = New-LabContext -RealData
    $net = (Get-VxLabData).net
    foreach ($r in @($net.dnsResolvers)) {
        $t = Get-VxTweak ([string]$r.tweak)
        Assert-True ($null -ne $t) ('Tweak ' + $r.tweak)
        $src = [string]$t.actions[0].apply
        Assert-True ($src.Contains("'" + $r.ip + "'") -and $src.Contains("'" + $r.ip2 + "'")) ('IPs von ' + $r.id + ' = Katalog')
    }
    $q = New-VxDnsQuery 0x1234 'fivem.net'
    Assert-Equal '12-34-01-00-00-01-00-00-00-00-00-00-05-66-69-76-65-6D-03-6E-65-74-00-00-01-00-01' ([BitConverter]::ToString($q)) 'DNS-Abfrage (RFC 1035)'
    $fast = Start-FakeDns 0
    $slow = Start-FakeDns 40
    $dead = Start-FakeDns -Silent
    try {
        $ctx.TestLabNetReal = $true
        $ctx.TestLabDns = @{ current = @('192.0.2.53'); servers = @{
                current = @{ ip = '127.0.0.1'; port = $slow.port }; cloudflare = @{ ip = '127.0.0.1'; port = $fast.port }
                google = @{ ip = '127.0.0.1'; port = $slow.port }; quad9 = @{ ip = '127.0.0.1'; port = $dead.port }; adguard = @{ ip = '127.0.0.1'; port = $slow.port }
            } }
        $one = Invoke-VxDnsQuery '127.0.0.1' $fast.port 'discord.com' 1000
        Assert-True ($one.ok -and $one.rcode -eq 0) 'Antwort gelesen'
        $r = Invoke-VxLabDnsBenchJob @{}
        Assert-True (-not $r.simulated) 'echte Abfragen'
        Assert-Equal 'cloudflare' $r.fastest 'schnellster Server'
        $q9 = @($r.resolvers | Where-Object { $_.id -eq 'quad9' })[0]
        Assert-True ($q9.unreachable -and $null -eq $q9.medianMs) 'toter Server erkannt und nach 5 Fehlversuchen übersprungen'
        Assert-True ($q9.queries -le 6) ('kein Warten auf alle Abfragen: ' + $q9.queries)
        $cur = @($r.resolvers | Where-Object { $_.current })[0]
        Assert-True ($cur.id -eq 'current' -and $null -ne $r.gainMs -and $r.gainMs -gt 0) 'aktueller DNS + Gewinn'
    } finally { Stop-Fake $fast; Stop-Fake $slow; Stop-Fake $dead; $ctx.Remove('TestLabNetReal'); $ctx.Remove('TestLabDns') }
}

# ------------------------------------------------------------------ game mode

Test-Case 'lab' 'Spielmodus-Regeln: Prüfung (gesperrte Apps, Namen, Doppelte), Speicherung pro Modus' {
    $ctx = New-LabContext
    $ok = @(Set-VxLabRules @(@{ exe = 'GTA5.exe'; name = 'GTA V'; apps = @(@{ exe = 'Discord.exe'; mode = 'suspend' }, @{ exe = 'GTA5.exe' }); priority = 'turbo'; purgeMB = 5 }))
    Assert-Equal 1 $ok.Count 'eine Regel'
    Assert-Equal 'none' $ok[0].priority 'unbekannte Priorität -> none'
    Assert-Equal 256 $ok[0].purgeMB 'Grenze mindestens 256 MB'
    Assert-Equal 1 @($ok[0].apps).Count 'das Spiel selbst ist keine App zum Pausieren'
    foreach ($blocked in @('steam.exe', 'explorer.exe', 'EasyAntiCheat.exe', 'vgc.exe', 'MsMpEng.exe', 'FiveM_b3095_GTAProcess.exe', 'msedgewebview2.exe')) {
        $e = $null
        try { $null = Set-VxLabRules @(@{ exe = 'GTA5.exe'; apps = @(@{ exe = $blocked }) }) } catch { $e = $_.Exception.Message }
        Assert-True ($e -match 'darf nicht') ('gesperrt: ' + $blocked)
    }
    $e2 = $null; try { $null = Set-VxLabRules @(@{ exe = 'a.exe' }, @{ exe = 'A.EXE' }) } catch { $e2 = $_.Exception.Message }
    Assert-True ($e2 -match 'schon eine Regel') 'doppelte Regel'
    $e3 = $null; try { $null = Set-VxLabRules @(@{ exe = 'C:\x\..\cmd' }) } catch { $e3 = $_.Exception.Message }
    Assert-True ($e3 -match 'Ungültiger Programmname') 'kein .exe'
    Assert-True ([IO.File]::Exists((Join-Path (Join-Path $ctx.DataRoot 'lab-sim') 'rules.json'))) 'rules.json im Testmodus-Ordner'
    (Get-VxLabShared).rules = $null
    Assert-Equal 'GTA5.exe' @(Get-VxLabRules)[0].exe 'wieder gelesen'
    Assert-Equal '(?i)fivem_.*gtaprocess\.exe' (Get-VxLabExeRegex 'FiveM_b2944_GTAProcess.exe') 'FiveM-Build-Namen werden zusammengefasst'
}

Test-Case 'lab' 'Spielmodus-Sitzung (Testmodus): Start beim Spiel, Energieplan + Benachrichtigungen journalisiert, Ende setzt alles zurück, Absturz-Rest wird repariert' {
    $ctx = New-LabContext -RealData
    $global:VxJob = $null
    $lab = Get-VxLabShared
    $balanced = Get-VxPlanBaseGuid 'balanced'
    Assert-Equal $balanced (Get-VxActivePlan).guid 'vorher Ausbalanciert'
    $toastBefore = ConvertTo-Json -Compress -InputObject (Get-VxRegSnapshot 'HKCU\Software\Microsoft\Windows\CurrentVersion\PushNotifications' 'ToastEnabled')
    $null = Set-VxLabRules @(@{ exe = 'GTA5.exe'; name = 'GTA V'; power = $true; priority = 'high'; quiet = $true; apps = @(@{ exe = 'Discord.exe'; name = 'Discord'; mode = 'suspend' }); timer = $true; purge = $true })
    Invoke-VxGameWatch
    Assert-True ($null -eq $lab.session) 'ohne laufendes Spiel keine Sitzung'
    $lab.simProcs['GTA5'] = 777
    Invoke-VxGameWatch
    Assert-True ($null -ne $lab.session) 'Sitzung gestartet'
    $ids = @($lab.session.actions.ToArray() | ForEach-Object { $_.id })
    foreach ($want in @('power', 'quiet', 'priority', 'app:discord.exe', 'timer', 'purge')) { Assert-True ($ids -contains $want) ('Aktion ' + $want) }
    Assert-True ((Get-VxActivePlan).guid -ne $balanced) 'Höchstleistung aktiv'
    Assert-Equal 0 ([int](Get-VxRegValue 'HKCU\Software\Microsoft\Windows\CurrentVersion\PushNotifications' 'ToastEnabled').value) 'Benachrichtigungen aus'
    Assert-True ([IO.File]::Exists((Get-VxGameSessionFile))) 'Sitzungsdatei für den Absturzfall'
    Assert-True (Get-VxGameModeDto -Lite).active 'Lite-DTO aktiv'
    $lab.simProcs.Remove('GTA5')
    Invoke-VxGameWatch
    Assert-True ($null -eq $lab.session) 'Sitzung beendet'
    Assert-Equal $balanced (Get-VxActivePlan).guid 'Energieplan zurück'
    Assert-Equal $toastBefore (ConvertTo-Json -Compress -InputObject (Get-VxRegSnapshot 'HKCU\Software\Microsoft\Windows\CurrentVersion\PushNotifications' 'ToastEnabled')) 'Benachrichtigungen wie vorher'
    Assert-Equal 'Spiel beendet' $lab.lastEnded.reason 'Grund'
    Assert-True (-not [IO.File]::Exists((Get-VxGameSessionFile))) 'Sitzungsdatei weg'
    $bk = @(Get-VxBackupList | Where-Object { $_.kind -eq 'gamemode' })
    Assert-True ($bk.Count -eq 1 -and $bk[0].restorable) 'Journal „Spielmodus: GTA V“ (wiederherstellbar)'
    $doc = Read-VxBackup $bk[0].id
    $allow = Get-VxRestoreAllowList
    foreach ($e in @($doc.entries)) { Assert-True ($null -eq (Test-VxEntryAllowed $e $allow)) ('Sicherungen dürfen ' + $e.op + ' wiederherstellen') }
    # VELOX closes mid-game: the watcher ends the session as soon as the shutdown is requested
    $ctx.Life = New-VxLifecycle
    $lab.simProcs['GTA5'] = 778
    Invoke-VxGameWatch
    Assert-True ($null -ne $lab.session) 'zweite Sitzung'
    $ctx.Life.shutdownAt = [DateTime]::UtcNow.AddSeconds(4)
    Invoke-VxGameWatch
    Assert-True ($null -eq $lab.session -and $lab.lastEnded.reason -eq 'VELOX wird geschlossen') 'beim Schließen zurückgesetzt'
    Invoke-VxGameWatch
    Assert-True ($null -eq $lab.session) 'während des Schließens keine neue Sitzung'
    $ctx.Life = $null
    # a crash left the session file behind: the next start repairs the plan
    $high = Resolve-VxPlanGuid 'high'
    Set-VxActivePlanGuid $high
    Write-VxJsonFile -Path (Get-VxGameSessionFile) -InputObject ([ordered]@{ game = 'GTA V'; started = (Get-VxNowIso); simulated = $true; planBefore = $balanced; planSet = $high; toast = $null; suspended = @() })
    Restore-VxLeftoverGameSession
    Assert-Equal $balanced (Get-VxActivePlan).guid 'Absturz-Rest: Energieplan zurück'
    Assert-True ($lab.lastEnded.reason -match 'letzten Beenden') 'Hinweis im Protokoll'
    $lab.simProcs.Clear()
}

Test-Case 'lab' 'X3D: Cache-Topologie (7950X3D-Fixture) -> V-Cache-Chiplet erkannt, kein Energieplan-Wechsel, Zuweisung; 5800X3D/Intel: nicht nötig' {
    $ctx = New-LabContext -RealData
    $global:VxJob = $null
    $ctx.LabCpuFixture = Read-VxJsonFile (Join-Path $LabFx 'cpu-7950x3d.json')
    $cpu = Get-VxLabCpuInfo -Refresh
    Assert-Equal 'dual' $cpu.x3d 'zwei Chiplets'
    Assert-True $cpu.dual 'Zuweisung möglich'
    Assert-Equal '0x000000000000FFFF' $cpu.vcacheMask 'V-Cache-Maske = Chiplet mit 96 MB'
    Assert-Equal 96 $cpu.ccds[0].l3MB 'L3'
    $lab = Get-VxLabShared
    $null = Set-VxLabRules @(@{ exe = 'cs2.exe'; name = 'CS2'; power = $true; x3d = $true; priority = 'none' })
    $lab.simProcs['cs2'] = 99
    Invoke-VxGameWatch
    $acts = @($lab.session.actions.ToArray())
    Assert-True (@($acts | Where-Object { $_.id -eq 'power' -and $_.status -eq 'skip' }).Count -eq 1) 'Energieplan bleibt bei Dual-CCD-X3D'
    Assert-True (@($acts | Where-Object { $_.id -eq 'x3d' -and $_.status -eq 'sim' }).Count -eq 1) 'Cache-Kerne gesetzt (Testmodus)'
    Assert-Equal (Get-VxPlanBaseGuid 'balanced') (Get-VxActivePlan).guid 'Plan unverändert'
    $lab.simProcs.Clear()
    Invoke-VxGameWatch
    $ctx.Remove('LabCpuFixture')
    $c2 = Get-VxLabCpuInfo -Refresh
    Assert-Equal 'single' $c2.x3d '5800X3D (Testmodus-Profil)'
    Assert-True ($c2.note -match 'nur einen Chiplet') 'Erklärung'
    $ctx.State.profile = Get-VxSimProfile 'laptop'
    Assert-Equal 'none' (Get-VxLabCpuInfo -Refresh).x3d 'Intel'
}

Test-Case 'lab' 'Live-Monitor (Testmodus): Samples mit CPU pro Kern, RAM, GPU, Platte, Netz, Prozessen; Ringpuffer 90; Daten-Dateien gültig' {
    $null = New-LabContext -RealData
    for ($i = 0; $i -lt 95; $i++) { Update-VxLabMonitor }
    $m = Get-VxLabMonitorDto 0
    Assert-Equal 90 @($m.samples).Count 'höchstens 90 Samples'
    $s = $m.samples[-1]
    Assert-True (@($s.cpu.cores).Count -eq 16 -and $s.cpu.total -gt 0) 'CPU pro Kern'
    Assert-True ($s.gpu.load -gt 0 -and $s.gpu.tempC -gt 0 -and $null -ne $s.ram.usedGB -and $null -ne $s.disk.readMBs -and $null -ne $s.net.downMbit) 'GPU/RAM/Disk/Netz'
    Assert-True (@($s.procs).Count -ge 3) 'Prozesse'
    Assert-Equal 0 @((Get-VxLabMonitorDto ([int]$m.seq)).samples).Count 'since = nur neue'
    $dto = Get-VxLabStateDto
    Assert-True ($null -ne $dto.presentmon -and $null -ne $dto.cpu -and @($dto.net.resolvers).Count -eq 4) 'Lab-Status'
    $line = ConvertFrom-VxNvidiaLine 'NVIDIA GeForce RTX 4070, 97, 8123, 12282, 66, 2790, [N/A]'
    Assert-True ($line.load -eq 97 -and $line.tempC -eq 66 -and $null -eq $line.powerW) 'nvidia-smi-Zeile, [N/A] = nicht lesbar'
}

Test-Case 'lab' 'Server: /api/lab/* über Velox.ps1 -Simulate – Status, Live-Monitor aus dem Lab-Dienst, Regeln, Spielstart erkannt, Benchmark-Job, Vergleich' {
    $dataRoot = New-TempDir 'labsrv'
    $token = New-VxRandomHex 16
    $psi = New-Object System.Diagnostics.ProcessStartInfo
    $psi.FileName = $HostExe
    $psi.Arguments = ('-NoProfile -ExecutionPolicy Bypass -File "{0}" -Simulate -NoBrowser -Port 0 -Token {1} -DataRoot "{2}"' -f (Join-Path $AppRoot 'Velox.ps1'), $token, $dataRoot)
    $psi.UseShellExecute = $false
    $psi.RedirectStandardOutput = $true
    $psi.RedirectStandardError = $true
    $psi.EnvironmentVariables['VELOX_SIM_TOOL_MS'] = '200'
    $psi.EnvironmentVariables['VELOX_LAB_WATCH_MS'] = '300'
    $proc = [System.Diagnostics.Process]::Start($psi)
    $errTask = $proc.StandardError.ReadToEndAsync()
    try {
        $url = $null
        $sw = [Diagnostics.Stopwatch]::StartNew()
        while (-not $url -and $sw.Elapsed.TotalSeconds -lt 90) {
            $lt = $proc.StandardOutput.ReadLineAsync()
            if (-not $lt.Wait(90000)) { break }
            if ($null -eq $lt.Result) { break }
            if ($lt.Result -match '^VELOX_READY (http://[^/]+/)') { $url = $Matches[1] }
        }
        if (-not $url) { throw ('kein VELOX_READY ' + $errTask.Result) }
        $H = @{ 'X-Velox-Token' = $token }
        Assert-Equal 401 (Invoke-Http 'GET' ($url + 'api/lab/state')).status 'ohne Token 401'
        $st = Invoke-Http 'GET' ($url + 'api/lab/state') $null $H
        Assert-True ($st.status -eq 200 -and $st.json.simulate -and $st.json.presentmon.version) 'Status'
        Assert-True $st.json.service.running 'Lab-Dienst läuft (eigener Runspace)'
        $m = $null
        for ($i = 0; $i -lt 30; $i++) { $m = (Invoke-Http 'GET' ($url + 'api/lab/monitor?since=0') $null $H).json; if (@($m.samples).Count -ge 2) { break }; Start-Sleep -Milliseconds 300 }
        Assert-True (@($m.samples).Count -ge 2) 'Live-Monitor liefert Samples, solange gefragt wird'
        $bad = Invoke-Http 'POST' ($url + 'api/lab/rules') @{ rules = @(@{ exe = 'GTA5.exe'; apps = @(@{ exe = 'lsass.exe' }) }) } $H
        Assert-Equal 400 $bad.status 'gesperrte App -> 400'
        $ok = Invoke-Http 'POST' ($url + 'api/lab/rules') @{ rules = @(@{ exe = 'GTA5.exe'; name = 'GTA V'; quiet = $true }) } $H
        Assert-True ($ok.status -eq 200 -and @($ok.json.rules).Count -eq 1) 'Regel gespeichert'
        $null = Invoke-Http 'POST' ($url + 'api/lab/sim/game') @{ exe = 'GTA5.exe'; running = $true } $H
        $gm = $null
        for ($i = 0; $i -lt 40; $i++) { $gm = (Invoke-Http 'GET' ($url + 'api/lab/gamemode') $null $H).json; if ($gm.active) { break }; Start-Sleep -Milliseconds 250 }
        Assert-True ($gm.active -and $gm.game -eq 'GTA V') 'Spielmodus erkennt den Spielstart'
        $null = Invoke-Http 'POST' ($url + 'api/lab/gamemode/stop') $null $H
        for ($i = 0; $i -lt 40; $i++) { $gm = (Invoke-Http 'GET' ($url + 'api/lab/gamemode') $null $H).json; if (-not $gm.active) { break }; Start-Sleep -Milliseconds 250 }
        Assert-True (-not $gm.active) '„Jetzt beenden“ beendet die Sitzung (und sie startet für dieses Spiel nicht gleich neu)'
        $null = Invoke-Http 'POST' ($url + 'api/lab/sim/game') @{ exe = 'GTA5.exe'; running = $false } $H
        $j1 = Start-JobAndWait $url $H 'lab-bench' @{ exe = 'GTA5.exe'; seconds = 10; delay = 0; label = 'Vorher' }
        $j2 = Start-JobAndWait $url $H 'lab-bench' @{ exe = 'GTA5.exe'; seconds = 10; delay = 0; label = 'Nachher'; tag = 'tuner:gta5:r1:after'; source = 'tuner' }
        $a = $j1.result.run.id; $b = $j2.result.run.id
        $run = Invoke-Http 'GET' ($url + 'api/lab/runs/' + $b) $null $H
        Assert-True ($run.status -eq 200 -and @($run.json.ft).Count -gt 1000 -and $run.json.source -eq 'tuner') 'Lauf mit Frame-Zeiten'
        $cmp = Invoke-Http 'GET' ($url + 'api/lab/compare/' + $a + '/' + $b) $null $H
        Assert-True ($cmp.status -eq 200 -and @('same', 'better', 'worse') -contains [string]$cmp.json.verdict) 'Vergleich'
        Assert-Equal 404 (Invoke-Http 'GET' ($url + 'api/lab/runs/20990101-000000-ffff') $null $H).status 'unbekannter Lauf'
        Assert-Equal 404 (Invoke-Http 'GET' ($url + 'api/lab/runs/..%2F..%2Fsettings') $null $H).status 'Pfad-Tricks'
        Assert-True ((Invoke-Http 'DELETE' ($url + 'api/lab/runs/' + $a) $null $H).json.ok) 'gelöscht'
        foreach ($t in @('lab-latency', 'lab-net', 'lab-dns-bench')) { $null = Start-JobAndWait $url $H $t @{ targets = @('cloudflare') } }
        $null = Invoke-Http 'POST' ($url + 'api/shutdown?t=' + $token) $null @{}
        Assert-True ($proc.WaitForExit(30000)) 'beendet sich'
    } finally { if (-not $proc.HasExited) { try { $proc.Kill() } catch { $null = $_ } } }
}
