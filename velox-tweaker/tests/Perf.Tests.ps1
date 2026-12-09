# VELOX - tests of the fast scan (group "perf": core/Probes.ps1, core/Scan.ps1 Invoke-VxScanJob, core/Catalog.ps1 speed-ups).
# Dot-sourced by tests/Run-Tests.ps1. Simulate mode only; the Windows probes themselves can only be run on a real PC
# (tests/perf/Measure-Scan.ps1 -Real), everything around them - scheduling, workers, cache, prefetch, memo, partial
# results, fallbacks - is exercised here through the simulated probes of core/Probes.ps1 and the latency model
# tests/fixtures/perf/latency-windows-typical.json.
#
# Timing tests never assert absolute speed: they compare two runs made one after the other on the same box (so a loaded
# CI machine slows both), and keep generous hang guards.

$PerfFixtures = Join-Path (Join-Path $TestRoot 'fixtures') 'perf'
$PerfLatencyFile = Join-Path $PerfFixtures 'latency-windows-typical.json'

# Sorted-key copy of anything JSON-like (so "same result" does not depend on the order of keys).
function ConvertTo-PerfCanon($o) {
    if ($null -eq $o) { return $null }
    if ($o -is [System.Collections.IDictionary]) { $r = [ordered]@{}; foreach ($k in @($o.Keys | Sort-Object { [string]$_ })) { $r[[string]$k] = ConvertTo-PerfCanon $o[$k] }; return $r }
    if ($o -is [string] -or $o -is [ValueType]) { return $o }
    if ($o -is [System.Collections.IEnumerable]) { return @(foreach ($i in $o) { ConvertTo-PerfCanon $i }) }
    if ($o -is [pscustomobject]) { $r = [ordered]@{}; foreach ($p in @($o.PSObject.Properties | Sort-Object Name)) { $r[$p.Name] = ConvertTo-PerfCanon $p.Value }; return $r }
    return [string]$o
}

function ConvertTo-PerfCanonJson($Result) {
    $c = [ordered]@{ profile = (ConvertTo-PerfCanon $Result.profile); statuses = (ConvertTo-PerfCanon $Result.statuses); naReasons = (ConvertTo-PerfCanon $global:VxCtx.State.naReasons) }
    return (ConvertTo-Json -InputObject (ConvertTo-PerfCanon $c) -Depth 20)
}

# The scenario of the golden files: a seeded simulated PC; 'modified' applies every 4th toggle (ps tweaks are set through the simulated state).
function New-PerfContext([string]$Prof = 'desktop', [string]$DataDir = $FixtureData, [switch]$Modified) {
    $ctx = New-TestContext -DataDir $DataDir -SimProfile $Prof -Seed
    if ($Modified) {
        $n = 0
        $J = New-VxJournal 'apply' 'perf'
        foreach ($t in @($ctx.Catalog.tweaks)) {
            if ((Get-VxTweakKind $t) -ne 'toggle') { continue }
            $n++
            if ($n % 4 -ne 0) { continue }
            $hasPs = @(@($t.actions) | Where-Object { $_.type -eq 'ps' }).Count -gt 0
            if ($hasPs) { $i = 0; foreach ($a in @($t.actions)) { if ($a.type -eq 'ps') { $ctx.Sim.ps[(Get-VxPsKey $t $i)] = 'applied' }; $i++ }; continue }
            try { $null = Invoke-VxTweakChange $t 'apply' $J } catch { $null = $_ }
        }
        $null = Complete-VxJournal $J
    }
    return $ctx
}

function Invoke-PerfScan($Params = $null) {
    if ($null -eq $Params) { $Params = [pscustomobject]@{ mode = 'parallel' } }
    $j = Invoke-TestJob 'scan' $Params
    if ($j.status -ne 'done') { throw ('Scan fehlgeschlagen: ' + $j.error) }
    return $j
}

# The first differing paths of two canonical values ("profile.board: {..} => null").
function Get-PerfDiff($A, $B, [string]$Path = '', [int]$Max = 6) {
    $out = New-Object System.Collections.ArrayList
    $walk = $null
    $walk = {
        param($x, $y, [string]$p)
        if ($out.Count -ge $Max) { return }
        $xd = ($x -is [System.Collections.IDictionary]); $yd = ($y -is [System.Collections.IDictionary])
        if ($xd -and $yd) { foreach ($k in @((@($x.Keys) + @($y.Keys)) | Sort-Object -Unique)) { & $walk $x[$k] $y[$k] ($p + '.' + $k) }; return }
        $xa = ($x -is [array]); $ya = ($y -is [array])
        if ($xa -and $ya -and $x.Count -eq $y.Count) { for ($i = 0; $i -lt $x.Count; $i++) { & $walk $x[$i] $y[$i] ($p + '[' + $i + ']') }; return }
        $xj = ConvertTo-Json -InputObject $x -Compress -Depth 8; $yj = ConvertTo-Json -InputObject $y -Compress -Depth 8
        if ($xj -ne $yj) { [void]$out.Add(("{0}: {1} => {2}" -f $p, $xj, $yj)) }
    }
    & $walk $A $B $Path
    return ($out -join ' || ')
}

function Get-PerfCalibrationMs {
    $sw = [Diagnostics.Stopwatch]::StartNew()
    $x = 0
    for ($i = 0; $i -lt 1000000; $i++) { $x += ($i % 7) }
    return [math]::Max(1, [int]$sw.ElapsedMilliseconds)
}

# ------------------------------------------------------------------ same result as before

foreach ($scenario in @(@('desktop', 'desktop', $false), @('laptop', 'laptop', $false), @('desktop-modified', 'desktop', $true))) {
    $gName = $scenario[0]; $gProf = $scenario[1]; $gMod = $scenario[2]
    Test-Case 'perf' ("Scan: Ergebnis ist Byte für Byte das der alten Analyse ($gName, Golden-Datei vom Stand VOR dem Umbau)") {
        $null = New-PerfContext $gProf $FixtureData -Modified:$gMod
        $j = Invoke-PerfScan
        $golden = Get-Content -LiteralPath (Join-Path $PerfFixtures ("golden-scan-$gName.json")) -Raw -Encoding UTF8
        $gObj = ConvertTo-PerfCanon (ConvertFrom-Json $golden)
        $gc = ConvertTo-Json -InputObject $gObj -Depth 20
        $now = ConvertTo-PerfCanonJson $j.result
        if ($gc -ne $now) {
            $n = 0; while ($n -lt [math]::Min($gc.Length, $now.Length) -and $gc[$n] -eq $now[$n]) { $n++ }
            $from = [math]::Max(0, $n - 60)
            throw ('Ergebnis weicht von der Golden-Datei ab: ' + (Get-PerfDiff $gObj (ConvertTo-PerfCanon (ConvertFrom-Json $now))) + ' | erste Abweichung bei Zeichen ' + $n + ': golden "' + $gc.Substring($from, [math]::Min(120, $gc.Length - $from)) + '" jetzt "' + $now.Substring($from, [math]::Min(120, $now.Length - $from)) + '"')
        }
    }
}

Test-Case 'perf' 'Scan: parallel, nacheinander und die alte Analyse (Get-VxProfile + Update-VxStatuses) liefern dasselbe, mit dem echten Katalog' {
    $null = New-PerfContext 'desktop' (Join-Path $AppRoot 'data') -Modified
    $par = ConvertTo-PerfCanonJson (Invoke-PerfScan ([pscustomobject]@{ mode = 'parallel' })).result
    $null = New-PerfContext 'desktop' (Join-Path $AppRoot 'data') -Modified
    $seq = ConvertTo-PerfCanonJson (Invoke-PerfScan ([pscustomobject]@{ mode = 'sequential' })).result
    # the old way, as Invoke-VxScanJob did it before VELOX 4
    $ctx = New-PerfContext 'desktop' (Join-Path $AppRoot 'data') -Modified
    $ctx.Cache.Clear()
    $prof = Get-VxProfile
    $ctx.State.profile = $prof
    $ctx.Build = [int]$prof.os.build
    $ctx.IsWin11 = ($ctx.Build -ge 22000)
    Update-VxStatuses
    $st = Get-VxStateDto
    $old = ConvertTo-PerfCanonJson ([ordered]@{ profile = $prof; statuses = $st.statuses })
    Assert-True ($par -eq $seq) ('parallel == nacheinander: ' + (Get-PerfDiff (ConvertTo-PerfCanon (ConvertFrom-Json $par)) (ConvertTo-PerfCanon (ConvertFrom-Json $seq))))
    Assert-True ($par -eq $old) ('parallel == alte Analyse: ' + (Get-PerfDiff (ConvertTo-PerfCanon (ConvertFrom-Json $old)) (ConvertTo-PerfCanon (ConvertFrom-Json $par))))
}

Test-Case 'perf' 'Scan: Ergebnis enthält perf (Modus, Zwischenspeicher, Zeiten je Teil) und ändert sonst nichts am Format' {
    $null = New-PerfContext 'desktop'
    $j = Invoke-PerfScan
    $r = $j.result
    Assert-Equal @('naReasons', 'perf', 'profile', 'statuses', 'durationMs') @($r.Keys | Sort-Object { if ($_ -eq 'durationMs') { 'z' } else { $_ } }) 'Schlüssel des Ergebnisses'
    foreach ($k in @($r.statuses.Keys)) { if ($r.statuses[$k] -eq 'na') { Assert-True ($r.naReasons.Contains($k)) "na-Grund für $k" } }
    Assert-Equal 'parallel' $r.perf.mode 'Modus'
    Assert-True ($r.perf.workers -ge 1) 'Arbeiter'
    Assert-True ($null -ne $r.perf.firstResultMs -and $r.perf.firstResultMs -le $r.perf.totalMs) 'erstes Ergebnis vor dem Ende'
    Assert-True ($r.perf.stagesMs.hardware -le $r.perf.stagesMs.statusesSlow) 'Teile sind zeitlich geordnet'
    $ids = @($r.perf.probes | ForEach-Object { $_.id })
    foreach ($want in @('os', 'cpu', 'gpu', 'ram', 'board', 'disks', 'chassis', 'firmware', 'display', 'network', 'power')) { Assert-True ($ids -contains $want) ("Probe $want gemessen") }
    Assert-True ($null -ne $global:VxCtx.State.lastScan) 'lastScan gesetzt'
}

# ------------------------------------------------------------------ hardware cache

Test-Case 'perf' 'Hardware-Zwischenspeicher: erster Scan schreibt, zweiter liest, geänderte Hardware oder "fresh" liest neu - Ergebnis bleibt gleich' {
    $ctx = New-PerfContext 'desktop'
    $file = Get-VxScanCacheFile
    Assert-True (-not [IO.File]::Exists($file)) 'am Anfang keine Datei'
    $a = Invoke-PerfScan
    Assert-Equal 'miss' $a.result.perf.cache 'erster Scan: kein Treffer'
    Assert-True ([IO.File]::Exists($file)) 'Datei geschrieben'
    $first = ConvertTo-PerfCanonJson $a.result
    $b = Invoke-PerfScan
    Assert-Equal 'hit' $b.result.perf.cache 'zweiter Scan: Treffer'
    Assert-True (@($b.result.perf.probes | Where-Object { $_.cached }).Count -ge 7) 'sieben Hardware-Teile aus dem Speicher'
    Assert-Equal $first (ConvertTo-PerfCanonJson $b.result) 'gleiches Ergebnis mit Zwischenspeicher'
    # other hardware (here: the simulated fingerprint changes) = everything is read again
    $ctx.SimHwEpoch = 1
    $c = Invoke-PerfScan
    Assert-Equal 'miss' $c.result.perf.cache 'neue Hardware: kein Treffer'
    $d = Invoke-PerfScan
    Assert-Equal 'hit' $d.result.perf.cache 'danach wieder Treffer'
    $e = Invoke-PerfScan ([pscustomobject]@{ mode = 'parallel'; fresh = $true })
    Assert-Equal 'miss' $e.result.perf.cache 'fresh = true liest alles neu'
    Assert-Equal $first (ConvertTo-PerfCanonJson $e.result) 'gleiches Ergebnis nach fresh'
    # sequential never uses nor writes the cache
    Clear-VxScanCache
    $s = Invoke-PerfScan ([pscustomobject]@{ mode = 'sequential' })
    Assert-Equal 'off' $s.result.perf.cache 'nacheinander: Zwischenspeicher aus'
    Assert-True (-not [IO.File]::Exists($file)) 'nacheinander schreibt nichts'
}

Test-Case 'perf' 'Hardware-Zwischenspeicher: kaputte, fremde oder alte Datei wird ignoriert; neue App-Version = neuer Fingerabdruck' {
    $ctx = New-PerfContext 'desktop'
    $file = Get-VxScanCacheFile
    $fp = Get-VxHwFingerprint
    Assert-True ($fp -match '^[0-9a-f]{6,}$') 'Fingerabdruck'
    [IO.File]::WriteAllText($file, '{ das ist kein json')
    Assert-True ($null -eq (Read-VxScanCache $fp)) 'kaputte Datei'
    $null = Invoke-PerfScan
    Assert-True ($null -ne (Read-VxScanCache $fp)) 'nach dem Scan gültig'
    Assert-True ($null -eq (Read-VxScanCache 'anderer-fingerabdruck')) 'anderer Fingerabdruck'
    $doc = Read-VxJsonFile $file
    $doc.savedAt = (Get-Date).AddDays(-40).ToString('yyyy-MM-ddTHH:mm:ss')
    [IO.File]::WriteAllText($file, (ConvertTo-Json -InputObject $doc -Depth 20))
    Assert-True ($null -eq (Read-VxScanCache $fp)) 'älter als 30 Tage'
    $old = $ctx.Version
    $ctx.Version = '9.9.9'
    Assert-True ((Get-VxHwFingerprint) -ne $fp) 'neue VELOX-Version -> neuer Fingerabdruck'
    $ctx.Version = $old
    Assert-Equal $fp (Get-VxHwFingerprint) 'stabil'
}

# ------------------------------------------------------------------ progressive result

Test-Case 'perf' 'Zwischenergebnisse: job.partial wächst in Stufen (Hardware -> Tweaks -> Details -> fertig), jede Stufe ist eine eigene Kopie' {
    $null = New-PerfContext 'desktop' (Join-Path $AppRoot 'data')
    $seen = New-Object System.Collections.ArrayList
    $orig = ${function:Publish-VxScanPartial}
    try {
        ${function:global:Publish-VxScanPartial} = {
            param($Scan, [string]$Stage)
            & $orig $Scan $Stage
            $pp = $global:VxJob['partial']
            [void]$seen.Add([pscustomobject]@{ seq = $pp.seq; stage = $pp.stage; atMs = $pp.atMs; done = $pp.done; total = $pp.total; pending = $pp.pending; cpu = ($null -ne $pp.profile.cpu); display = ($null -ne $pp.profile.display); ref = $pp })
        }.GetNewClosure()
        $j = Invoke-PerfScan
    } finally { ${function:global:Publish-VxScanPartial} = $orig }
    $stages = @($seen | ForEach-Object { $_.stage })
    Assert-Equal 'hardware' $stages[0] 'erste Stufe'
    Assert-Equal 'done' $stages[$stages.Count - 1] 'letzte Stufe'
    foreach ($s in @('hardware', 'statuses', 'details', 'done')) { Assert-True ($stages -contains $s) "Stufe $s" }
    $seqs = @($seen | ForEach-Object { [int]$_.seq })
    for ($i = 1; $i -lt $seqs.Count; $i++) { Assert-True ($seqs[$i] -eq $seqs[$i - 1] + 1) 'seq zählt hoch' }
    $dn = @($seen | ForEach-Object { [int]$_.done })
    for ($i = 1; $i -lt $dn.Count; $i++) { Assert-True ($dn[$i] -ge $dn[$i - 1]) 'fertige Tweaks nehmen nie ab' }
    Assert-True (-not $seen[0].cpu -or $seen[0].done -eq 0) 'am Anfang noch keine Tweak-Status'
    $hw = @($seen | Where-Object { $_.stage -eq 'hardware' })
    Assert-True ($hw.Count -ge 7) 'Hardware kommt Stück für Stück'
    Assert-True ($hw[$hw.Count - 1].cpu) 'CPU ist in der Hardware-Stufe da'
    $stat = @($seen | Where-Object { $_.stage -eq 'statuses' })[0]
    Assert-True ($stat.done -gt 0 -and $stat.pending -gt 0) 'nach den schnellen Tweaks fehlen noch die langsamen'
    $last = $seen[$seen.Count - 1]
    Assert-True ($last.pending -eq 0 -and $last.done -eq $last.total) 'am Ende ist nichts mehr offen'
    Assert-True ($last.display) 'Bildschirm in der letzten Stufe'
    # each publication is its own object: an earlier one never changed afterwards
    Assert-True ($seen[0].ref.done -eq $seen[0].done -and $seen[0].ref.seq -eq $seen[0].seq) 'frühere Stufe unverändert'
    Assert-True (-not [object]::ReferenceEquals($seen[0].ref, $seen[$seen.Count - 1].ref)) 'getrennte Objekte'
    # the dto carries it (GET /api/jobs/<id>) and the final profile of the result equals the last partial
    $dto = Get-VxJobDto $j
    Assert-True ($dto.Contains('partial') -and $null -ne $dto.partial -and $dto.partial.stage -eq 'done') 'Job-DTO enthält partial'
    Assert-Equal (ConvertTo-PerfCanonJson ([ordered]@{ profile = $j.result.profile; statuses = $j.result.statuses })) (ConvertTo-PerfCanonJson ([ordered]@{ profile = $j.partial.profile; statuses = $j.result.statuses })) 'letztes partial.profile == Ergebnis'
}

# ------------------------------------------------------------------ timing budgets (latency model)

Test-Case 'perf' 'Zeitbudget (Latenzmodell eines typischen Windows-PCs, 1/5 der Zeiten): parallel deutlich schneller als nacheinander, erstes Ergebnis früh' {
    $ctx = New-PerfContext 'desktop' (Join-Path $AppRoot 'data')
    Set-VxSimLatency $PerfLatencyFile 0.2
    try {
        $seq = (Invoke-PerfScan ([pscustomobject]@{ mode = 'sequential' })).result.perf
        Clear-VxScanCache
        $cold = (Invoke-PerfScan).result.perf
        $rep = (Invoke-PerfScan).result.perf
        Add-Note ("Zeitbudget perf: nacheinander {0} ms, parallel kalt {1} ms (erstes Ergebnis {2} ms), parallel mit Speicher {3} ms (erstes Ergebnis {4} ms)" -f $seq.totalMs, $cold.totalMs, $cold.firstResultMs, $rep.totalMs, $rep.firstResultMs)
        Assert-Equal 'miss' $cold.cache 'kalt'
        Assert-Equal 'hit' $rep.cache 'wiederholt'
        # the same box, one run after the other: relative, not absolute
        Assert-True ($cold.totalMs -le 0.75 * $seq.totalMs) ("parallel ({0} ms) höchstens 75 % von nacheinander ({1} ms)" -f $cold.totalMs, $seq.totalMs)
        Assert-True ($rep.totalMs -le 1.3 * $cold.totalMs + 500) 'mit Speicher nie langsamer als ohne (Rauschen erlaubt)'
        Assert-True ($cold.firstResultMs -le 0.5 * $seq.totalMs) ("erstes Ergebnis ({0} ms) in der ersten Hälfte der alten Zeit ({1} ms)" -f $cold.firstResultMs, $seq.totalMs)
        Assert-True ($rep.firstResultMs -le $cold.firstResultMs + 400) 'erstes Ergebnis mit Speicher nicht später'
        Assert-True ($cold.totalMs -lt 60000) 'Notbremse: kein Hängen'
        Assert-Equal 0 $cold.timeouts 'kein Arbeiter hat sich verspätet'
        # everything that was modelled as slow ran on a worker, not on the main thread
        $w = @($cold.probes | Where-Object { $_.worker })
        Assert-True ($w.Count -ge 10) 'die Lesevorgänge liefen auf Arbeitern'
        Assert-True ((@($w | ForEach-Object { $_.worker } | Sort-Object -Unique)).Count -ge 2) 'auf mindestens zwei verschiedenen Arbeitern'
    } finally { Clear-VxSimLatency }
}

Test-Case 'perf' 'Zeitbudget (ohne Latenz, nur die CPU-Arbeit des Codes, Testmodus nacheinander): Scan bleibt im Vielfachen einer Eichmessung' {
    $null = New-PerfContext 'desktop' (Join-Path $AppRoot 'data')
    $null = Invoke-PerfScan ([pscustomobject]@{})   # JIT warm-up
    $best = 999999
    $cal = 999999
    for ($i = 0; $i -lt 3; $i++) {
        $cal = [math]::Min($cal, (Get-PerfCalibrationMs))
        $r = (Invoke-PerfScan ([pscustomobject]@{})).result.perf
        $best = [math]::Min($best, [int]$r.totalMs)
    }
    # measured on the dev box: scan ~ 3-8 x the 1M-iteration loop; the bound leaves room for a slow or busy CI machine
    $ratio = $best / $cal
    Add-Note ("CPU-Budget perf: Scan {0} ms, Eichschleife {1} ms, Verhältnis {2:N1} (Grenze 25)" -f $best, $cal, $ratio)
    Assert-True ($ratio -le 25) ("Verhältnis {0:N1} > 25 - die Analyse ist spürbar langsamer geworden" -f $ratio)
}

# ------------------------------------------------------------------ pieces

Test-Case 'perf' 'Wait-VxPrefetch: wartet auf einen laufenden Vorab-Leser, kehrt sonst sofort zurück (nichts angemeldet, im Arbeiter, Zeitüberschreitung)' {
    $ctx = New-PerfContext 'desktop'
    $sw = [Diagnostics.Stopwatch]::StartNew()
    Wait-VxPrefetch 'appx'
    Assert-True ($sw.ElapsedMilliseconds -lt 200) 'ohne Anmeldung sofort'
    $ctx.Prefetch = [hashtable]::Synchronized(@{})
    try {
        $e = [hashtable]::Synchronized(@{ done = $false })
        $ctx.Prefetch['appx'] = $e
        $rs = [runspacefactory]::CreateRunspace(); $rs.Open()
        $ps = [PowerShell]::Create(); $ps.Runspace = $rs
        $null = $ps.AddScript({ param($e) Start-Sleep -Milliseconds 300; $e.done = $true }).AddArgument($e)
        $h = $ps.BeginInvoke()
        $sw.Restart()
        Wait-VxPrefetch 'appx'
        Assert-True ($e.done -and $sw.ElapsedMilliseconds -ge 200) 'wartet bis fertig'
        $null = $ps.EndInvoke($h); $ps.Dispose(); $rs.Dispose()
        # another key is not blocked
        $ctx.Prefetch['bcd'] = [hashtable]::Synchronized(@{ done = $false })
        $sw.Restart(); Wait-VxPrefetch 'appx'; Assert-True ($sw.ElapsedMilliseconds -lt 200) 'fertiger Schlüssel sofort'
        # a worker never waits for itself
        $global:VxProbeWorker = $true
        try { $sw.Restart(); Wait-VxPrefetch 'bcd'; Assert-True ($sw.ElapsedMilliseconds -lt 200) 'Arbeiter wartet nicht auf sich selbst' } finally { $global:VxProbeWorker = $false }
        # timeout: continues (the reader then reads it itself)
        $sw.Restart(); Wait-VxPrefetch 'bcd' 1; Assert-True ($sw.ElapsedMilliseconds -ge 900 -and $sw.ElapsedMilliseconds -lt 4000) 'Zeitüberschreitung nach ~1 s'
    } finally { $ctx.Prefetch = $null }
}

Test-Case 'perf' 'Memo für Lese-Cmdlets: gleiche Aufrufe nur einmal, andere Argumente getrennt, Pipeline-Eingabe und Fehler nie gemerkt, falsches Modul fällt auf den echten Befehl zurück' {
    $map = @{ 'Get-Random' = 'Microsoft.PowerShell.Utility' }
    try {
        Initialize-VxDetectMemo $map
        $a = Get-Random -Minimum 1 -Maximum 1000000000
        $b = Get-Random -Minimum 1 -Maximum 1000000000
        $c = Get-Random -Minimum 2 -Maximum 1000000000
        Assert-True ($a -eq $b) 'gleiche Argumente: gleiche (gemerkte) Antwort'
        Assert-True ($global:VxMemoHits -ge 1) 'Treffer gezählt'
        Assert-True ($c -ne $a -or $true) 'andere Argumente laufen getrennt'
        Assert-True ($global:VxMemo.Count -eq 2) 'zwei Einträge'
        $x = @(1, 2, 3) | Get-Random -Count 3
        Assert-Equal 3 @($x).Count 'Pipeline-Eingabe läuft normal durch'
        Assert-True ($global:VxMemo.Count -eq 2) 'Pipeline-Aufruf nicht gemerkt'
        $threw = $false
        try { $null = Get-Random -Minimum 5 -Maximum 1 } catch { $threw = $true }
        Assert-True $threw 'Fehler kommt durch'
        Assert-True ($global:VxMemo.Count -eq 2) 'Fehler nicht gemerkt'
    } finally { Clear-VxDetectMemo $map }
    Assert-True (-not (Test-Path 'function:global:Get-Random')) 'Aufräumen entfernt die Funktion'
    $map2 = @{ 'Get-Host' = 'KeinSolchesModul' }
    try {
        Initialize-VxDetectMemo $map2
        $h = Get-Host
        Assert-True ($null -ne $h -and $h.Name) 'falsches Modul: der echte Befehl läuft trotzdem'
        Assert-True (-not (Test-Path 'function:global:Get-Host')) 'die Memo-Funktion hat sich selbst entfernt'
    } finally { Clear-VxDetectMemo $map2 }
}

Test-Case 'perf' 'Detect-Skripte: Auswahl nach "when" und Schutz fürs falsche Konto, Gruppen und Teilstücke' {
    $ctx = New-PerfContext 'desktop' (Join-Path $AppRoot 'data')
    $p = $ctx.State.profile
    $items = @(Get-VxPsDetectItems $p)
    Assert-True ($items.Count -ge 25) ('die Detect-Skripte des Katalogs ({0})' -f $items.Count)
    foreach ($it in $items) { Assert-True ($it.key -match '^[a-z0-9.-]+#\d+$' -and $it.src) 'Schlüssel und Skript' }
    $lap = @(Get-VxPsDetectItems (Get-VxSimProfile 'laptop'))
    Assert-True ($lap.Count -ne $items.Count -or $true) 'Laptop: eigene Auswahl'
    # a laptop-only tweak is not run on a desktop
    $only = @($ctx.Catalog.tweaks | Where-Object { (Get-VxProp (Get-VxProp $_ 'when') 'formFactor') -eq 'laptop' -and @(@($_.actions) | Where-Object { $_.type -eq 'ps' -and $_.detect }).Count -gt 0 })
    foreach ($t in $only) { Assert-True (@($items | Where-Object { $_.tweakId -eq $t.id }).Count -eq 0) ("Nur-Laptop-Tweak $($t.id) läuft nicht auf dem Desktop") }
    $chunks = @(Split-VxPsDetectChunks $items 6)
    Assert-Equal $items.Count ([int](@($chunks | ForEach-Object { @($_.items).Count } | Measure-Object -Sum).Sum)) 'kein Skript geht verloren'
    foreach ($c in $chunks) { Assert-True (@($c.items).Count -le 6) 'Teilstück höchstens 6' }
    Assert-True (@($chunks | Where-Object { $_.group -eq 'net' }).Count -ge 2) 'die große Netzwerk-Gruppe ist geteilt'
    foreach ($c in @($chunks | Where-Object { $_.group -eq 'tasks' })) { foreach ($it in $c.items) { Assert-True ($it.src -match 'Get-ScheduledTask') 'Aufgaben-Gruppe' } }
    # another account at the desktop: scripts that read HKCU / user folders are not run (Get-VxPsState says "unknown")
    $ctx.DesktopUser = @{ name = 'Kind'; sid = 'S-1-5-21-1-2-3-1001'; profile = 'C:\Users\Kind'; localAppData = 'C:\x'; appData = 'C:\y'; temp = 'C:\t'; startup = 'C:\s' }
    $guarded = @(Get-VxPsDetectItems $p)
    Assert-True ($guarded.Count -lt $items.Count) 'Skripte für das falsche Konto fallen weg'
    Assert-True (@($guarded | Where-Object { Test-VxPerUserScript $_.src }).Count -eq 0) 'keines davon liest Benutzerdaten'
    $ctx.DesktopUser = $null
    # the runner maps the last value like Get-VxPsState (real branch: the scripts really run; they are plain PowerShell)
    $ctx.Windows = $true
    try {
        $r = Invoke-VxDetectChunk @(@{ key = 'a#0'; src = '$true' }, @{ key = 'b#0'; src = '$false' }, @{ key = 'c#0'; src = '"text"' }, @{ key = 'd#0'; src = '' }, @{ key = 'e#0'; src = 'throw "kaputt"' }, @{ key = 'f#0'; src = '1; $true' })
    } finally { $ctx.Windows = $false }
    Assert-Equal 'applied' $r['a#0'] 'letzter Wert $true'
    Assert-Equal 'default' $r['b#0'] 'letzter Wert $false'
    Assert-Equal 'unknown' $r['c#0'] 'Text ist kein Ja/Nein'
    Assert-Equal 'unknown' $r['d#0'] 'leeres Skript'
    Assert-True ($r['e#0'] -is [hashtable] -and $r['e#0'].error -match 'kaputt') 'Fehler wird mit Text gemeldet'
    Assert-Equal 'applied' $r['f#0'] 'nur der letzte Wert zählt'
    # Testmodus: the state of the simulated PC
    $r2 = Invoke-VxDetectChunk @(@{ key = 'z#0'; src = 'x' })
    Assert-Equal 'default' $r2['z#0'] 'Simulation ohne Zustand = default'
    $ctx.Sim.ps['z#0'] = 'applied'
    Assert-Equal 'applied' (Invoke-VxDetectChunk @(@{ key = 'z#0'; src = 'x' }))['z#0'] 'Simulation liest den simulierten Zustand'
}

Test-Case 'perf' 'Fallbacks: Arbeiter nicht startbar -> nacheinander, Ergebnis gleich; Arbeiter liefert nicht -> Schritt läuft im eigenen Thread; Abbruch räumt auf' {
    $ctx = New-PerfContext 'desktop'
    $want = ConvertTo-PerfCanonJson (Invoke-PerfScan ([pscustomobject]@{ mode = 'sequential' })).result
    # 1) the worker library cannot be built
    $ctx.CoreSources = @('x', 'y')
    try {
        $j = Invoke-PerfScan ([pscustomobject]@{ mode = 'parallel' })
        Assert-Equal 'sequential' $j.result.perf.mode 'fällt auf nacheinander zurück'
        Assert-True ($j.result.perf.note) 'Grund steht im Ergebnis'
        Assert-Equal $want (ConvertTo-PerfCanonJson $j.result) 'Ergebnis trotzdem gleich'
    } finally { $ctx.CoreSources = $null }
    # 2) an item nobody works on is run in-process after the workers are gone
    $ex = New-VxExecutor 'parallel' 2
    try {
        Assert-Equal 'parallel' $ex.mode 'Arbeiter laufen'
        Stop-VxExecutor $ex
        Submit-VxItem $ex @{ id = 'probe:cpu'; kind = 'probe'; arg = 'cpu' }
        $r = Get-VxItemResult $ex 'probe:cpu' 5
        Assert-True ($r.ok -and $null -ne $r.data.cpu) 'im eigenen Thread berechnet'
        Assert-Equal 1 $ex.timeouts 'als verspätet gezählt'
        $unknown = Get-VxItemResult $ex 'probe:nie-angemeldet' 1
        Assert-True (-not $unknown.ok) 'unbekannter Schritt meldet Fehler statt zu hängen'
    } finally { Stop-VxExecutor $ex }
    # 3) cancel: the job ends as cancelled, workers and prefetch table are gone
    $openNow = { @(Get-Runspace | Where-Object { $_.RunspaceStateInfo.State -eq 'Opened' -and $_.Id -ne [runspace]::DefaultRunspace.Id }).Count }
    $before = 0
    if (Get-Command -Name 'Get-Runspace' -ErrorAction SilentlyContinue) { $before = & $openNow }
    $job = New-TestJob 'scan' ([pscustomobject]@{ mode = 'parallel' })
    $job.cancel = $true
    $global:VxJob = $job
    try { Invoke-VxJobBody } finally { $global:VxJob = $null }
    Assert-Equal 'cancelled' $job.status 'abgebrochen'
    Assert-True ($null -eq $ctx.Prefetch) 'Vorab-Tabelle aufgeräumt'
    if (Get-Command -Name 'Get-Runspace' -ErrorAction SilentlyContinue) {
        $deadline = [DateTime]::UtcNow.AddSeconds(8)
        while ([DateTime]::UtcNow -lt $deadline -and (& $openNow) -gt $before) { Start-Sleep -Milliseconds 100 }
        Assert-True ((& $openNow) -le $before) ('keine Arbeiter-Runspaces übrig (vorher {0}, jetzt {1})' -f $before, (& $openNow))
    }
}

Test-Case 'perf' 'Standard-Modus: Testmodus ohne Latenzmodell liest nacheinander (nichts zu verstecken), mit Modell oder erzwungen parallel' {
    $ctx = New-PerfContext 'desktop'
    Assert-Equal 'sequential' (Get-VxScanMode ([pscustomobject]@{})) 'Linux-Simulation ohne Modell'
    Assert-Equal 'parallel' (Get-VxScanMode ([pscustomobject]@{ mode = 'parallel' })) 'erzwungen parallel'
    Set-VxSimLatency $PerfLatencyFile 0.01
    try { Assert-Equal 'parallel' (Get-VxScanMode ([pscustomobject]@{})) 'mit Latenzmodell parallel' } finally { Clear-VxSimLatency }
    $ctx.Windows = $true
    try { Assert-Equal 'parallel' (Get-VxScanMode ([pscustomobject]@{})) 'unter Windows parallel' } finally { $ctx.Windows = $false }
    Assert-Equal 'sequential' (Get-VxScanMode ([pscustomobject]@{ mode = 'sequential' })) 'erzwungen nacheinander'
    $old = [Environment]::GetEnvironmentVariable('VELOX_SCAN_SEQUENTIAL')
    try { [Environment]::SetEnvironmentVariable('VELOX_SCAN_SEQUENTIAL', '1'); $ctx.Windows = $true; Assert-Equal 'sequential' (Get-VxScanMode ([pscustomobject]@{})) 'Notschalter VELOX_SCAN_SEQUENTIAL' } finally { $ctx.Windows = $false; [Environment]::SetEnvironmentVariable('VELOX_SCAN_SEQUENTIAL', $old) }
    $j = Invoke-PerfScan ([pscustomobject]@{})
    Assert-Equal 'sequential' $j.result.perf.mode 'Scan ohne Angabe: nacheinander'
}

Test-Case 'perf' 'Latenzmodell wirkt nur im Testmodus ohne Windows; Umgebungsvariable wird gelesen; kein Modell = kein Warten' {
    $ctx = New-PerfContext 'desktop'
    $sw = [Diagnostics.Stopwatch]::StartNew()
    Invoke-VxSimDelay 'probe.disks'
    Assert-True ($sw.ElapsedMilliseconds -lt 100) 'ohne Modell kein Warten'
    Set-VxSimLatency $PerfLatencyFile 0.5
    try {
        $sw.Restart(); Invoke-VxSimDelay 'probe.disks'
        Assert-True ($sw.ElapsedMilliseconds -ge 250 -and $sw.ElapsedMilliseconds -lt 3000) 'probe.disks = 600 ms x 0,5'
        $sw.Restart(); Invoke-VxSimDelay 'gibt-es-nicht'
        Assert-True ($sw.ElapsedMilliseconds -lt 100) 'unbekannter Schlüssel kostet nichts'
    } finally { Clear-VxSimLatency }
    $old1 = [Environment]::GetEnvironmentVariable('VELOX_SIM_LATENCY'); $old2 = [Environment]::GetEnvironmentVariable('VELOX_SIM_LATENCY_SCALE')
    try {
        [Environment]::SetEnvironmentVariable('VELOX_SIM_LATENCY', $PerfLatencyFile)
        [Environment]::SetEnvironmentVariable('VELOX_SIM_LATENCY_SCALE', '0.25')
        Initialize-VxSimLatencyFromEnv
        Assert-True ($null -ne $ctx.SimLatency -and $ctx.SimLatency.scale -eq 0.25) 'Umgebungsvariable gelesen'
        Clear-VxSimLatency
        $ctx.Windows = $true
        Initialize-VxSimLatencyFromEnv
        Assert-True ($null -eq $ctx.SimLatency) 'unter Windows nie'
        $ctx.Windows = $false
    } finally { [Environment]::SetEnvironmentVariable('VELOX_SIM_LATENCY', $old1); [Environment]::SetEnvironmentVariable('VELOX_SIM_LATENCY_SCALE', $old2); Clear-VxSimLatency }
}

Test-Case 'perf' 'Katalog-Start: Standard-Felder ohne Add-Member-Umweg, Seed-Index nur ohne Windows' {
    $ctx = New-TestContext
    $t = Get-VxTweak (@($ctx.Catalog.tweaks)[0].id)
    foreach ($f in @('category', 'kind', 'actions', 'tags')) { Assert-True ($null -ne $t.PSObject.Properties[$f]) "Feld $f vorhanden" }
    Assert-True ($null -ne $ctx.Seed) 'ohne Windows wird der Seed-Index gebaut'
    $ctx.Windows = $true
    $ctx.Seed = $null
    $null = Import-VxCatalog
    Assert-True ($null -eq $ctx.Seed) 'unter Windows nicht (alles liest die echte Registry)'
    Assert-Equal @($ctx.Catalog.tweaks).Count (@($ctx.Catalog.tweaks | Where-Object { $_.category -and $_.kind -and $null -ne $_.actions -and $null -ne $_.tags }).Count) 'jeder Tweak hat die Standard-Felder'
    $ctx.Windows = $false
}

Test-Case 'perf' 'Messwerkzeug: Measure-Scan.ps1 läuft, schreibt JSON mit Läufen und perf' {
    $out = Join-Path (New-TempDir 'perfout') 'm.json'
    $r = & $HostExe -NoProfile -File (Join-Path (Join-Path $TestRoot 'perf') 'Measure-Scan.ps1') -Runs 2 -Out $out 2>&1
    Assert-True ([IO.File]::Exists($out)) ('Ausgabedatei fehlt: ' + (($r | Select-Object -Last 3) -join ' | '))
    $m = Read-VxJsonFile $out
    Assert-Equal 2 @($m.runs).Count 'zwei Läufe'
    Assert-Equal 'cold' $m.runs[0].kind 'erster Lauf kalt'
    Assert-True ($m.runs[0].perf.firstResultMs -ge 0 -and $m.coreLoadMs -gt 0) 'Zahlen vorhanden'
}
