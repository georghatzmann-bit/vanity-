# VELOX - tests of the Netzwerk-Optimierer (group "net", core/Network.ps1). Dot-sourced by tests/Run-Tests.ps1.
# Simulate mode only: nothing real is changed; the simulated network overlay (Sim.net) stands in for adapters, DNS, MTU, QoS and hosts.

function New-NetContext {
    $null = New-TestContext -DataDir (Join-Path $AppRoot 'data')
    Clear-VxNetHistory
    $null = Invoke-TestJob 'scan' @{}
    return $global:VxCtx
}

function New-NetFakeResult([double]$Ping, [double]$Jitter, [double]$Loss, [double]$Added, [string]$Grade, [double]$DnsCur, [double]$DnsFast, [string]$Server = '') {
    $st = { param($avg, $jit, $loss) [ordered]@{ sent = 10; received = [int](10 - $loss / 10); lossPct = $loss; avgMs = $avg; minMs = $avg - 1; maxMs = $avg + 4; medianMs = $avg; jitterMs = $jit } }
    $targets = @(
        [ordered]@{ id = 'cloudflare'; label = 'Cloudflare'; method = 'icmp'; stats = (& $st $Ping $Jitter $Loss) },
        [ordered]@{ id = 'google'; label = 'Google'; method = 'icmp'; stats = (& $st $Ping $Jitter $Loss) })
    if ($Server) { $targets += [ordered]@{ id = 'custom'; label = $Server; method = 'tcp'; stats = (& $st 30 2 0) } }
    $res = [ordered]@{
        ping = [ordered]@{ targets = $targets }
        bloat = [ordered]@{ grade = $Grade; addedMs = $Added }
        dns = [ordered]@{ resolvers = @(
                [ordered]@{ id = 'current'; label = 'Dein aktueller DNS'; ip = '192.168.178.1'; tweak = $null; current = $true; fastest = $false; medianMs = $DnsCur },
                [ordered]@{ id = 'cloudflare'; label = 'Cloudflare'; ip = '1.1.1.1'; tweak = 'network.dns-cloudflare'; current = $false; fastest = $true; medianMs = $DnsFast }) }
        ipv6 = [ordered]@{ available = $false; v4Ms = $null; v6Ms = $null }
        system = [ordered]@{ autoTuning = 'normal'; adapters = @([ordered]@{ guid = '{x}'; name = 'Ethernet'; kind = 'ethernet'; status = 'up'; virtual = $false }) }
    }
    $res['summary'] = Get-VxNetSummary $res
    $res['verdict'] = Get-VxNetVerdict $res
    $res['findings'] = @(Get-VxNetFindings $res)
    return $res
}

Test-Case 'net' 'Daten: jede Tweak-ID der Netzwerk-Daten gibt es im Katalog, Schwellen und Texte sind vollständig, neue Tweaks haben Erklärung und Rückweg' {
    $null = New-NetContext
    $d = Get-VxNetData
    $ids = New-Object System.Collections.ArrayList
    foreach ($grp in @('always', 'wifi', 'ethernet', 'onJitterOrLoss', 'onTcpServer', 'onIpv6Slow')) { foreach ($x in @($d.plan.$grp)) { [void]$ids.Add([string]$x.tweak); Assert-True ([string]$x.reason).Length -gt 20 ('Grund: ' + $x.tweak) } }
    foreach ($x in @($d.tcpTweaks)) { [void]$ids.Add([string]$x) }
    foreach ($id in $ids) { Assert-True ($null -ne (Get-VxTweak $id)) ('Tweak im Katalog: ' + $id) }
    foreach ($k in @('good', 'far', 'jitter', 'bloat', 'loss', 'offline')) { Assert-True ([string]$d.verdicts.$k.title -and [string]$d.verdicts.$k.text) ('Urteil: ' + $k) }
    # the plan of Einfach never contains a risky tweak and every optional one is moderate at most
    foreach ($id in $ids) { Assert-True ([string](Get-VxTweak $id).risk -ne 'risky') ('nicht riskant: ' + $id) }
    foreach ($id in @('network.dns-negative-cache-off', 'network.tcp-timed-wait-30')) {
        $t = Get-VxTweak $id
        Assert-True ($null -ne $t -and [string]$t.desc.Length -le 150 -and [string]$t.info -and $t.risk -eq 'safe') ('neuer Tweak vollständig: ' + $id)
        foreach ($a in @($t.actions)) { Assert-True ($a.type -eq 'reg' -and $null -eq $a.default) ('rückgängig = Wert löschen: ' + $id) }
    }
    Assert-True ($d.cannot.Count -ge 3) 'Was VELOX nicht kann'
}

Test-Case 'net' 'hosts-Datei: ANSI-Umlaute im Kommentar (Notepad) bleiben beim Lesen erhalten, UTF-8 und BOM auch' {
    $d = New-TempDir 'hosts'
    $f = Join-Path $d 'hosts'
    [IO.File]::WriteAllBytes($f, [byte[]]([Text.Encoding]::ASCII.GetBytes("# Gr") + 0xFC + [Text.Encoding]::ASCII.GetBytes("n und B") + 0xE4 + [Text.Encoding]::ASCII.GetBytes("r`r`n127.0.0.1 localhost`r`n")))
    $t = Read-VxHostsFile $f
    Assert-True ($t -match '# Grün und Bär' -and $t -notmatch [string][char]0xFFFD) 'ANSI-Datei: ü und ä stimmen'
    [IO.File]::WriteAllText($f, "# Grün und Bär`r`n127.0.0.1 localhost`r`n", (New-Object System.Text.UTF8Encoding($true)))
    $t2 = Read-VxHostsFile $f
    Assert-True ($t2 -match '^# Grün und Bär' -and $t2[0] -ne [char]0xFEFF) 'UTF-8 mit BOM: unverändert, ohne BOM-Zeichen'
    [IO.File]::WriteAllText($f, "# Grün und Bär`n", (New-Object System.Text.UTF8Encoding($false)))
    Assert-True ((Read-VxHostsFile $f) -eq "# Grün und Bär`n") 'UTF-8 ohne BOM'
}

Test-Case 'net' 'Urteil: gut, hoher Ping, Schwankung, Last-Verzögerung, Paketverlust, offline - und was jeweils in den Befunden steht' {
    $null = New-NetContext
    Assert-Equal 'good' (New-NetFakeResult 10 1 0 20 'A' 20 20).verdict.key 'gut'
    Assert-Equal 'far' (New-NetFakeResult 95 2 0 20 'A' 20 20).verdict.key 'Ping hoch'
    Assert-Equal 'jitter' (New-NetFakeResult 12 14 0 20 'A' 20 20).verdict.key 'Jitter'
    Assert-Equal 'bloat' (New-NetFakeResult 12 1 0 120 'C' 20 20).verdict.key 'Bufferbloat'
    $loss = New-NetFakeResult 12 1 30 20 'A' 20 20
    Assert-Equal 'loss' $loss.verdict.key 'Verlust'
    Assert-True (@($loss.findings | Where-Object { $_.id -eq 'loss' -and $_.text -match '30' }).Count -eq 1) 'Befund nennt die Zahl'
    $off = [ordered]@{ ping = [ordered]@{ targets = @() }; bloat = [ordered]@{ grade = 'A'; addedMs = 0 }; dns = [ordered]@{ resolvers = @() }; ipv6 = $null; system = [ordered]@{ autoTuning = 'normal'; adapters = @() } }
    $off['summary'] = Get-VxNetSummary $off
    Assert-Equal 'offline' (Get-VxNetVerdict $off).key 'offline'
    $b = New-NetFakeResult 12 1 0 45 'B' 20 20
    Assert-True (@($b.findings | Where-Object { $_.id -eq 'bloat-minor' }).Count -eq 1 -and $b.verdict.key -eq 'good') 'Note B: Hinweis, aber noch „gut“'
    Assert-True (@($b.findings | Where-Object { $_.text -match 'Router' }).Count -ge 1) 'Router-Hinweis steht da, nicht als PC-Änderung'
}

Test-Case 'net' 'Plan: DNS nur bei klarem Gewinn (ms und Anteil), Nagle nur bei TCP-Server, IPv6 nur wenn gemessen langsamer, nichts Riskantes' {
    $ctx = New-NetContext
    $small = New-NetFakeResult 10 1 0 20 'A' 22 18
    Assert-Equal $null (Get-VxNetDnsGain $small) 'Unterschied 4 ms: kein Wechsel'
    Assert-True (@($small.findings | Where-Object { $_.id -eq 'dns-ok' }).Count -eq 1) 'DNS ist schnell genug'
    $big = New-NetFakeResult 10 1 0 20 'A' 40 15
    Assert-Equal 'network.dns-cloudflare' (Get-VxNetDnsGain $big).tweak 'klarer Gewinn'
    $plan = Get-VxNetPlan $big
    $ids = @($plan.items | ForEach-Object { $_.id })
    Assert-True ($ids -contains 'network.dns-cloudflare' -and $ids -contains 'network.do-bg-limit' -and $ids -contains 'flushdns') 'DNS, Hintergrund-Limit, Cache leeren'
    Assert-True ($ids -notcontains 'network.nagle-off' -and $ids -notcontains 'network.prefer-ipv4') 'Nagle und IPv4 ohne Anlass nicht'
    Assert-True ($ids -contains 'network.eee-off' -and $ids -notcontains 'network.wifi-powersave-off') 'Ethernet: EEE, kein WLAN-Tweak'
    foreach ($i in @($plan.items)) { Assert-True ($i.risk -ne 'risky') ('nicht riskant: ' + $i.id); Assert-True ($i.reason.Length -gt 15) ('Grund: ' + $i.id) }
    $srv = New-NetFakeResult 10 1 0 20 'A' 22 18 '1.2.3.4:30120'
    Assert-True (@((Get-VxNetPlan $srv).items | Where-Object { $_.id -eq 'network.nagle-off' }).Count -eq 1) 'TCP-Server: Nagle'
    $ctx.TestNetIpv6 = @{ v4 = 10; v6 = 40 }
    $v6 = Invoke-VxNetIpv6Probe
    Assert-True ($v6.available -and $v6.v6Ms -gt $v6.v4Ms) 'IPv6-Test-Fixture'
    $r6 = New-NetFakeResult 10 1 0 20 'A' 22 18
    $r6['ipv6'] = $v6; $r6['findings'] = @(Get-VxNetFindings $r6)
    Assert-True (@($r6.findings | Where-Object { $_.id -eq 'ipv6' }).Count -eq 1 -and @((Get-VxNetPlan $r6).items | Where-Object { $_.id -eq 'network.prefer-ipv4' -and $_.optional }).Count -eq 1) 'IPv6 langsamer: Vorschlag, optional'
    $ctx.TestNetIpv6 = $null
    # a tweak that is already on is skipped and said so
    $ctx.State.statuses['network.do-bg-limit'] = 'applied'
    $p2 = Get-VxNetPlan $big
    Assert-True (@($p2.items | Where-Object { $_.id -eq 'network.do-bg-limit' }).Count -eq 0 -and @($p2.skipped | Where-Object { $_.id -eq 'network.do-bg-limit' }).Count -eq 1) 'schon an: übersprungen'
}

Test-Case 'net' 'Vorher/Nachher: Rauschen heißt „Messschwankung“, echte Verbesserung heißt „besser“, Verschlechterung wird nicht beschönigt' {
    $null = New-NetContext
    $b = [ordered]@{ pingMs = 12.0; jitterMs = 1.1; lossPct = 0.0; addedMs = 37.0; dnsMs = 41.0 }
    $same = Compare-VxNetResults $b ([ordered]@{ pingMs = 12.8; jitterMs = 1.8; lossPct = 0.0; addedMs = 41.0; dnsMs = 42.0 })
    Assert-True ($same.headline -like '*innerhalb der Messschwankung*' -and $same.better -eq 0 -and $same.worse -eq 0) ('Rauschen: ' + $same.headline)
    $better = Compare-VxNetResults $b ([ordered]@{ pingMs = 11.9; jitterMs = 1.0; lossPct = 0.0; addedMs = 36.0; dnsMs = 17.0 })
    Assert-True ($better.headline -like '*besser*DNS*' -and $better.better -eq 1 -and $better.note -like '*Messschwankung*') ('DNS besser, Rest Rauschen: ' + $better.headline + ' | ' + $better.note)
    $worse = Compare-VxNetResults $b ([ordered]@{ pingMs = 30.0; jitterMs = 1.0; lossPct = 0.0; addedMs = 37.0; dnsMs = 41.0 })
    Assert-True ($worse.headline -like '*schlechter*Schwankung sein*' -and $worse.worse -eq 1) ('schlechter, ehrlich: ' + $worse.headline)
}

Test-Case 'net' 'Netzwerk-Test (Job): Ergebnis mit Urteil, Befunden, Plan; der Verlauf hält die letzten 20; Vorher/Nachher über die Test-ID' {
    $null = New-NetContext
    $j = Invoke-TestJob 'net-test' @{ server = ''; label = 'Netzwerk-Test' }
    Assert-Equal 'done' $j.status ('net-test: ' + $j.error)
    $r = $j.result
    Assert-True ($r.verdict.key -and $r.verdict.title -and $r.summary.servers -eq 3 -and $r.bloat.grade -and @($r.dns.resolvers).Count -ge 4) 'Ergebnis-Form'
    Assert-True (@($r.plan.items | Where-Object { $_.id -eq 'flushdns' }).Count -eq 1 -and @($r.plan.items).Count -ge 3) 'Plan'
    Assert-Equal 1 (@(Get-VxNetHistory).Count) 'ein Verlaufseintrag'
    $j2 = Invoke-TestJob 'net-test' @{ label = 'Nach der Optimierung'; beforeId = [string]$r.id }
    Assert-True ($null -ne $j2.result.compare -and $j2.result.compare.rows.Count -ge 4) 'Vergleich vorhanden'
    Assert-True ($j2.result.compare.headline -like '*Messschwankung*') ('ohne Änderung: Rauschen: ' + $j2.result.compare.headline)
    for ($i = 0; $i -lt 22; $i++) { Add-VxNetHistory ([ordered]@{ id = ('x' + $i); at = (Get-VxNowIso); label = 'x'; summary = [ordered]@{} }) }
    Assert-Equal 20 (@(Get-VxNetHistory).Count) 'höchstens 20'
    Assert-Equal 'x21' ([string](Get-VxProp (@(Get-VxNetHistory))[0] 'id')) 'neuester zuerst'
}

Test-Case 'net' 'Optimieren (Job): Tweaks, DNS je Adapter, MTU, Auto-Tuning, DSCP-Regel in EINEM Journal - und „Alles rückgängig“ stellt alles wieder her' {
    $null = New-NetContext
    $g = '{5B8E4A10-1111-4C2D-9A01-00AA11BB22C1}'
    $before = Find-VxNetAdapter $g
    Assert-True ($before.mtu -eq 1500 -and @($before.dnsStatic).Count -eq 0) 'Ausgangslage'
    $a = Invoke-TestJob 'net-apply' @{ label = 'Netzwerk optimieren'; tweaks = @('network.do-bg-limit', 'network.dns-negative-cache-off', 'network.dns-cloudflare'); autotuning = $true; flushDns = $true; dns = @{ servers = @('9.9.9.9', '149.112.112.112'); adapters = @($g) }; mtu = @{ guid = $g; mtu = 1492 }; qos = @{ exe = 'GTA5.exe'; dscp = 46 } }
    Assert-Equal 'done' $a.status ('net-apply: ' + $a.error)
    Assert-Equal 0 $a.result.failed ('Fehler: ' + (($a.result.results | Where-Object { -not $_.ok } | ForEach-Object { $_.id + ' ' + $_.error }) -join '; '))
    Assert-True ([bool]$a.result.backupId) 'ein Journal'
    $now = Find-VxNetAdapter $g
    Assert-True ($now.mtu -eq 1492 -and ($now.dnsStatic -join ',') -eq '9.9.9.9,149.112.112.112') 'DNS und MTU gesetzt'
    Assert-Equal 'normal' (Get-VxNetAutoTuning) 'Auto-Tuning normal'
    $pol = @(Get-VxNetQosPolicies)
    Assert-True ($pol.Count -eq 1 -and $pol[0].name -eq 'VELOX-GTA5' -and $pol[0].dscp -eq 46) 'DSCP-Regel mit VELOX-Namen'
    Assert-Equal 'applied' ([string]$global:VxCtx.State.statuses['network.do-bg-limit']) 'Tweak-Status'
    $b = Read-VxBackup ([string]$a.result.backupId)
    $kinds = @($b.entries | Where-Object { $_.op -eq 'netcfg' } | ForEach-Object { $_.kind })
    foreach ($k in @('dns', 'mtu', 'autotuning', 'qos')) { Assert-True ($kinds -contains $k) ('Journal: ' + $k) }
    $allow = Get-VxRestoreAllowList
    foreach ($e in @($b.entries)) { Assert-True ($null -eq (Test-VxEntryAllowed $e $allow)) ('erlaubt: ' + (Get-VxEntryLabel $e)) }
    # a second identical run changes nothing and writes no journal
    $a2 = Invoke-TestJob 'net-apply' @{ label = 'noch einmal'; tweaks = @('network.do-bg-limit'); autotuning = $true; dns = @{ servers = @('9.9.9.9', '149.112.112.112'); adapters = @($g) }; mtu = @{ guid = $g; mtu = 1492 }; qos = @{ exe = 'GTA5.exe'; dscp = 46 } }
    Assert-True ($a2.status -eq 'done' -and -not $a2.result.backupId) 'zweiter Lauf: nichts zu tun, kein Journal'
    $r = Invoke-TestJob 'restore' @{ backupId = [string]$a.result.backupId }
    Assert-True ($r.status -eq 'done' -and $r.result.failed -eq 0) ('Wiederherstellung: ' + $r.error + ' ' + ($r.result.errors -join '; '))
    $back = Find-VxNetAdapter $g
    Assert-True ($back.mtu -eq 1500 -and @($back.dnsStatic).Count -eq 0) 'DNS wieder automatisch, MTU 1500'
    Assert-Equal 'restricted' (Get-VxNetAutoTuning) 'Auto-Tuning zurück'
    Assert-Equal 0 @(Get-VxNetQosPolicies).Count 'DSCP-Regel weg'
    Assert-Equal 'default' ([string]$global:VxCtx.State.statuses['network.do-bg-limit']) 'Tweak zurück'
}

Test-Case 'net' 'Sicherheit: nur Netzwerk-Tweaks, nur gültige Adressen, Werte und Namen; manipulierte Journale werden abgelehnt' {
    $null = New-NetContext
    $g = '{5B8E4A10-1111-4C2D-9A01-00AA11BB22C1}'
    $bad = Invoke-TestJob 'net-apply' @{ tweaks = @('power.high-plan', 'network.nonexistent') }
    Assert-True (@($bad.result.results | Where-Object { -not $_.ok }).Count -eq 2 -and -not $bad.result.backupId) 'fremde Tweaks werden abgelehnt'
    $d1 = Invoke-TestJob 'net-apply' @{ dns = @{ servers = @('999.1.1.1'); adapters = @($g) } }
    Assert-True ($d1.result.failed -ge 1) 'ungültige DNS-Adresse'
    $d2 = Invoke-TestJob 'net-apply' @{ dns = @{ servers = @('1.1.1.1', '1.0.0.1', '8.8.8.8', '8.8.4.4', '9.9.9.9'); adapters = @($g) } }
    Assert-True ($d2.result.failed -ge 1) 'mehr als vier DNS-Server'
    $m = Invoke-TestJob 'net-apply' @{ mtu = @{ guid = $g; mtu = 100 } }
    Assert-True ($m.result.failed -ge 1) 'MTU außerhalb des Bereichs'
    $q = Invoke-TestJob 'net-apply' @{ qos = @{ exe = '..\evil;calc.exe.bat'; dscp = 46 } }
    Assert-True ($q.result.failed -ge 1) 'ungültiger Programmname'
    $q2 = Invoke-TestJob 'net-apply' @{ qos = @{ exe = 'GTA5.exe'; dscp = 99 } }
    Assert-True ($q2.result.failed -ge 1) 'DSCP über 63'
    $allow = Get-VxRestoreAllowList
    $guid = '{5B8E4A10-1111-4C2D-9A01-00AA11BB22C1}'
    $evil = @(
        @{ op = 'netcfg'; kind = 'dns'; adapter = @{ guid = 'nope'; name = 'x' }; before = @{ servers = @('1.1.1.1') } },
        @{ op = 'netcfg'; kind = 'dns'; adapter = @{ guid = $guid; name = 'x' }; before = @{ servers = @('1.1.1.1; calc') } },
        @{ op = 'netcfg'; kind = 'mtu'; adapter = @{ guid = $guid; name = 'x' }; before = 12 },
        @{ op = 'netcfg'; kind = 'autotuning'; before = 'whatever' },
        @{ op = 'netcfg'; kind = 'qos'; name = 'Evil-Policy'; before = @{ exists = $false } },
        @{ op = 'netcfg'; kind = 'qos'; name = 'VELOX-GTA5'; before = @{ exists = $true; exe = 'a b;c'; dscp = 46 } },
        @{ op = 'netcfg'; kind = 'hosts'; before = (New-Object string('a', 300000)) },
        @{ op = 'netcfg'; kind = 'powershell'; before = 'Remove-Item C:\' })
    foreach ($e in $evil) { Assert-True ($null -ne (Test-VxEntryAllowed $e $allow)) ('abgelehnt: ' + $e.kind + ' ' + ($e.name)) }
    Assert-True ($null -eq (Test-VxEntryAllowed @{ op = 'netcfg'; kind = 'qos'; name = 'VELOX-GTA5'; before = @{ exists = $true; exe = 'GTA5.exe'; dscp = 46 } } $allow)) 'gültiger Eintrag geht durch'
}

Test-Case 'net' 'MTU-Pfadtest (Testmodus): findet 1492, rät zum Absenken; bei passender MTU „nichts ändern“' {
    $null = New-NetContext
    $j = Invoke-TestJob 'net-mtu' @{}
    Assert-Equal 'done' $j.status ('net-mtu: ' + $j.error)
    Assert-True ($j.result.mtu -eq 1492 -and $j.result.recommendation -eq 'lower' -and $j.result.text -like '*1492*') 'Absenken empfohlen'
    $g = [string]$j.result.adapterGuid
    $a = Invoke-TestJob 'net-apply' @{ mtu = @{ guid = $g; mtu = [int]$j.result.mtu } }
    Assert-Equal 0 $a.result.failed 'setzen'
    $j2 = Invoke-TestJob 'net-mtu' @{}
    Assert-True ($j2.result.recommendation -eq 'keep' -and $j2.result.text -like '*nichts zu ändern*') 'danach: nichts zu ändern'
}

Test-Case 'net' 'Zurücksetzen: ohne Bestätigung nicht; Winsock/IP ausdrücklich, nicht zurückholbar; hosts-Datei wird gesichert und lässt sich wiederherstellen' {
    $null = New-NetContext
    $threw = $false
    try { $null = Invoke-VxNetResetJob @{ items = @('dns') } } catch { $threw = $true }
    Assert-True $threw 'ohne Bestätigung abgelehnt'
    $j0 = Invoke-TestJob 'net-reset' @{ items = @('format'); confirmed = $true }
    Assert-Equal 'error' $j0.status 'unbekannter Punkt'
    $hostsBefore = Get-VxNetHostsText
    Assert-True ((Get-VxHostsCustomLines $hostsBefore) -eq 2) 'Testmodus-hosts hat zwei eigene Einträge'
    $j = Invoke-TestJob 'net-reset' @{ items = @('dns', 'winsock', 'hosts'); confirmed = $true }
    Assert-Equal 'done' $j.status ('net-reset: ' + $j.error)
    Assert-True ($j.result.needsReboot -and $j.result.done.Count -eq 3) 'Neustart nötig, drei Schritte'
    Assert-Equal 0 (Get-VxHostsCustomLines (Get-VxNetHostsText)) 'hosts auf Standard'
    $b = Read-VxBackup ([string]$j.result.backupId)
    Assert-True (@($b.entries | Where-Object { $_.op -eq 'cmd' -and $_.restorable -eq $false }).Count -eq 1) 'Winsock-Reset ist als „nicht zurückholbar“ vermerkt'
    $r = Invoke-TestJob 'restore' @{ backupId = [string]$j.result.backupId }
    Assert-Equal $hostsBefore (Get-VxNetHostsText) 'hosts-Datei wieder wie vorher'
    Assert-True ($r.result.failed -eq 1 -and ($r.result.errors -join ' ') -like '*winsock*') 'der Rest wird ehrlich als nicht wiederherstellbar gemeldet'
}

Test-Case 'net' 'Adapter und Zustand: Testmodus-PC mit Ethernet, WLAN und virtuellem Adapter; die Live-Probe kennt ICMP und TCP' {
    $null = New-NetContext
    $st = Get-VxNetStateDto
    Assert-True (@($st.adapters).Count -eq 3 -and @($st.adapters | Where-Object { $_.virtual }).Count -eq 1) 'drei Adapter, einer virtuell'
    $eth = @($st.adapters | Where-Object { $_.kind -eq 'ethernet' -and -not $_.virtual })[0]
    Assert-True ($eth.status -eq 'up' -and $eth.gateway -and $eth.mtu -eq 1500 -and $eth.driver.version) 'Ethernet: IP, Gateway, MTU, Treiber'
    Assert-True ($st.cannot.Count -ge 3 -and $st.resetItems.Count -eq 4 -and $st.qos.caveat -like '*ignorieren*') 'Ehrlichkeits-Texte'
    $p1 = Invoke-VxNetProbe '1.1.1.1'
    Assert-True ($p1.method -eq 'icmp' -and $p1.simulated) 'ICMP ohne Port'
    $p2 = Invoke-VxNetProbe '1.2.3.4:30120'
    Assert-True ($p2.method -eq 'tcp' -and $p2.port -eq 30120) 'TCP mit Port'
    $threw = $false
    try { $null = Invoke-VxNetProbe 'not a host!' } catch { $threw = $true }
    Assert-True $threw 'ungültiges Ziel'
}

Test-Case 'net' 'Quelltext: Netzwerk-Änderungen laufen nur über Journal-Funktionen, Zurücksetzen verlangt eine Bestätigung, nichts wird heruntergeladen' {
    $src = [IO.File]::ReadAllText((Join-Path (Join-Path $AppRoot 'core') 'Network.ps1'), [Text.Encoding]::UTF8)
    foreach ($fn in @('Set-DnsClientServerAddress', 'Set-NetIPInterface', 'New-NetQosPolicy', 'Remove-NetQosPolicy')) {
        foreach ($m in [regex]::Matches($src, [regex]::Escape($fn))) {
            $before = $src.Substring(0, $m.Index)
            $start = $before.LastIndexOf("`nfunction ")
            $name = [regex]::Match($before.Substring($start + 1), '^function ([A-Za-z0-9-]+)').Groups[1].Value
            Assert-True ($name -match '^(Set-VxNetDnsJ|Set-VxNetMtuJ|New-VxNetQosJ|Remove-VxNetQosJ)$') ($fn + ' steht nur in einer Journal-Funktion, nicht in ' + $name)
        }
    }
    Assert-True ($src -notmatch 'Invoke-WebRequest|DownloadString|DownloadFile|Start-BitsTransfer') 'kein Download'
    Assert-True ($src -match "Das Zurücksetzen muss ausdrücklich bestätigt werden") 'Reset verlangt Bestätigung'
}

# VELOX 3 found this with "PC optimieren" + "Alles rückgängig": power settings are read from the ACTIVE plan, so a plan switch
# changes the status of every power-setting tweak - also the ones that were not part of the job.
Test-Case 'net' 'Energieplan-Wechsel: der Status aller Energie-Einstellungen wird neu gelesen, auch derer, die nicht im Auftrag standen' {
    $null = New-NetContext
    $a = Invoke-TestJob 'apply' @{ ids = @('power.disk-sleep-off'); label = 'Einstellung unter Ausbalanciert' }
    Assert-Equal 'applied' ([string]$global:VxCtx.State.statuses['power.disk-sleep-off']) 'unter Ausbalanciert an'
    $p = Invoke-TestJob 'apply' @{ ids = @('power.high-plan'); label = 'Höchstleistung' }
    Assert-Equal 'applied' ([string]$global:VxCtx.State.statuses['power.high-plan']) 'Plan gewechselt'
    # under High Performance the setting reads as default - the status of the tweak that was not in the job must follow
    Assert-Equal 'default' ([string]$global:VxCtx.State.statuses['power.disk-sleep-off']) 'andere Einstellung liest sich unter dem neuen Plan als aus'
    $r = Invoke-TestJob 'revert' @{ ids = @('power.high-plan'); label = 'Plan zurück' }
    Assert-Equal 'applied' ([string]$global:VxCtx.State.statuses['power.disk-sleep-off']) 'zurück unter Ausbalanciert: wieder an (nicht veraltet „aus“)'
    $p2 = Invoke-TestJob 'apply' @{ ids = @('power.high-plan'); label = 'Höchstleistung noch einmal' }
    Assert-Equal 'default' ([string]$global:VxCtx.State.statuses['power.disk-sleep-off']) 'wieder unter Höchstleistung: aus'
    $x = Invoke-TestJob 'restore' @{ backupId = [string]$p2.result.backupId }
    Assert-Equal 'done' $x.status 'Wiederherstellung'
    Assert-Equal 'applied' ([string]$global:VxCtx.State.statuses['power.disk-sleep-off']) 'Plan-Wiederherstellung wirkt auf alle Energie-Einstellungen'
    $null = Invoke-TestJob 'restore' @{ backupId = [string]$a.result.backupId }
}
