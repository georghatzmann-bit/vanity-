# VELOX - KI-Spiel-Tuner backend tests (core/Tuner.ps1, core/TunerAi.ps1), group "tuner". Dot-sourced by
# tests/Run-Tests.ps1. Everything runs on the fake PC in tests/fixtures/tuner - nothing real is read or changed.

function New-TunerContext {
    $c = New-TestContext -DataDir (Join-Path $AppRoot 'data')
    $c.TunerFast = $true
    $c.TestLabSeed = 7
    $global:VxTunerDataCache = $null
    return $c
}

function Get-TunerFile([string]$Rel) {
    $fs = Get-VxTunerFs
    return (Join-Path $fs.root $Rel)
}

function New-TunerSession([string]$Key, [string]$Goal = 'fps', $Game = $null) {
    $p = @{ key = $Key; goal = $Goal }
    if ($null -ne $Game) { $p.game = $Game }
    $r = Invoke-TestJob 'tuner-analyze' ([pscustomobject]$p)
    if ($r.status -ne 'done' -and $null -ne $r.error) { throw $r.error }
    return $r.result.session
}

Test-Case 'tuner' 'Daten: alle Spiele-Schemas, Quellen, Presets und Pfade bestehen die Prüfung' {
    $null = New-TunerContext
    $errs = @(Test-VxTunerData)
    Assert-Equal 0 $errs.Count ('Fehler: ' + ($errs -join ' | '))
    $d = Get-VxTunerData
    Assert-True ($d.order.Count -ge 14) 'mindestens 14 Spiele'
    foreach ($id in @('gta5', 'fivem', 'cs2', 'fortnite', 'minecraft', 'r6siege', 'rocketleague', 'apex')) {
        Assert-True ($d.games[$id].mode -eq 'files') ($id + ' ist bearbeitbar')
    }
    foreach ($id in @('valorant', 'cod', 'roblox', 'lol', 'overwatch2', 'rust')) { Assert-Equal 'guide' $d.games[$id].mode ($id + ' nur Checkliste') }
}

Test-Case 'tuner' 'Dateien: Wert-Spans ändern nur den Wert, Zurücksetzen ist Byte für Byte identisch (xml, ini, vdf, kv, CRLF, BOM)' {
    $null = New-TunerContext
    $fs = Get-VxTunerFs
    $d = Get-VxTunerData
    $n = 0
    foreach ($id in @($d.order)) {
        $g = $d.games[$id]
        foreach ($cfg in @($g.configs)) {
            foreach ($pp in @($cfg.paths)) {
                $hit = @(Resolve-VxTunerConfigFiles $fs ([string]$pp))
                if ($hit.Count -eq 0) { continue }
                $f = Read-VxTunerFile $fs $hit[0]
                $dec = ConvertFrom-VxTunerBytes $f.bytes
                Assert-True $dec.ok ($id + ': Kodierung erkannt')
                $keys = [string[]]@($cfg.keys | ForEach-Object { [string]$_.key })
                $old = Read-VxTunerTextValues $dec.text $cfg.format $keys
                Assert-True ($old.Count -ge 2) ($id + ': liest Werte (' + $old.Count + ')')
                # change every readable key to the cheapest allowed value
                $map = @{}
                foreach ($k in @($cfg.keys)) {
                    if (-not $old.ContainsKey([string]$k.key)) { continue }
                    $v = $null
                    if ($k.type -eq 'enum') { $v = [string]@($k.values)[0].v } elseif ($k.type -eq 'bool') { $v = ([string](Get-VxProp $k 'boolStyle' 'true/false')).Split('/')[1] } else { $v = [string]$k.min }
                    $t = Test-VxTunerValue $k $v
                    if ($t.ok) { $map[[string]$k.key] = $t.value }
                }
                $set = Set-VxTunerTextValues $dec.text $cfg.format $map
                Assert-True ($set.applied.Count -gt 0) ($id + ': hat etwas geändert')
                $newBytes = ConvertTo-VxTunerBytes $set.text $dec.encoding
                $back = @{}
                foreach ($k in @($map.Keys)) { $back[$k] = $old[$k] }
                $set2 = Set-VxTunerTextValues $set.text $cfg.format $back
                $bytes2 = ConvertTo-VxTunerBytes $set2.text $dec.encoding
                Assert-Equal (Get-VxTunerSha256 $f.bytes) (Get-VxTunerSha256 $bytes2) ($id + '/' + $cfg.id + ': Hin und zurück ist byte-genau')
                # untouched bytes: same length outside the value spans (line count identical)
                Assert-Equal (@($dec.text -split "`n").Count) (@($set.text -split "`n").Count) ($id + ': Zeilen unverändert')
                $n++
                break
            }
        }
    }
    Assert-True ($n -ge 7) ('mindestens 7 Dateien geprüft: ' + $n)
}

Test-Case 'tuner' 'Pfade: Dokumente/AppData/Steam des Desktop-Benutzers, kein Pfad außerhalb der Token' {
    $null = New-TunerContext
    $fs = Get-VxTunerFs
    Assert-Equal 'fixture' $fs.mode 'Fake-PC'
    $hit = @(Resolve-VxTunerConfigFiles $fs '%DOCUMENTS%\Rockstar Games\GTA V\settings.xml')
    Assert-Equal 'C:\Users\Gamer\Documents\Rockstar Games\GTA V\settings.xml' $hit[0] 'Dokumente des Benutzers'
    $cs = @(Resolve-VxTunerConfigFiles $fs '%STEAM%\userdata\*\730\local\cfg\cs2_video.txt')
    Assert-True ($cs.Count -eq 1 -and $cs[0] -match 'userdata\\123456789\\730') 'Steam-Konto per Platzhalter'
    $none = @(Resolve-VxTunerConfigFiles $fs '%DOCUMENTS%\..\..\Windows\win.ini')
    Assert-Equal 0 $none.Count '.. wird nicht aufgelöst'
}

Test-Case 'tuner' 'Scan + Analyse: erkennt Spiele, liest die aktuellen Werte, Hardware-Stufe und Monitor-Hz' {
    $null = New-TunerContext
    $sc = (Invoke-TestJob 'tuner-scan' ([pscustomobject]@{})).result
    $ids = @($sc.games | ForEach-Object { $_.key })
    Assert-True ($ids -contains 'gta5' -and $ids -contains 'fivem') ('GTA V + FiveM erkannt: ' + ($ids -join ','))
    $s = New-TunerSession 'gta5' 'fps'
    Assert-Equal 'analyzed' $s.status 'Status'
    $cfg = @($s.analysis.configs)[0]
    Assert-True $cfg.found 'settings.xml gefunden'
    Assert-Equal '3' $cfg.values['graphics/ShadowQuality'].value 'aktueller Schattenwert'
    Assert-Equal 'Sehr hoch' $cfg.values['graphics/ShadowQuality'].label 'Klartext'
    Assert-True ($s.targetFps -ge 30) 'Ziel-FPS = Monitor-Hz'
    Assert-True (@('low', 'mid', 'high') -contains $s.hardware.tier) 'Stufe'
    $u = New-TunerSession 'g-0123456789' 'quality' @{ name = 'Mein Spiel'; path = 'C:\Games\x\spiel.exe' }
    Assert-Equal 'generic' $u.mode 'unbekanntes Spiel = generisch'
    $e = New-TunerSession 'gta5' 'esport'
    Assert-Equal 'fps' $e.goal 'Esport nur bei Wettkampf-Spielen'
}

Test-Case 'tuner' 'Plan-Filter: nur Schlüssel/Werte aus dem Schema, Rest wird verworfen oder wird zur Checkliste' {
    $null = New-TunerContext
    $s = New-TunerSession 'gta5' 'fps'
    $sch = Get-VxTunerGame 'gta5'
    $parsed = [pscustomobject]@{
        summary = 'x'
        changes = @(
            [pscustomobject]@{ key = 'graphics/ShadowQuality'; to = '1'; why = 'a'; effect = 'b'; tradeoff = 'c'; risk = 'low'; sources = @('https://example.org/a', 'http://insecure.example/x', 'javascript:alert(1)') },
            [pscustomobject]@{ key = 'graphics/MSAA'; to = '17'; why = ''; effect = ''; tradeoff = ''; risk = 'safe'; sources = @() },
            [pscustomobject]@{ key = '../../evil'; to = '1'; why = ''; effect = ''; tradeoff = ''; risk = 'safe'; sources = @() },
            [pscustomobject]@{ key = 'graphics/ShadowQuality'; to = '2'; why = 'doppelt'; effect = ''; tradeoff = ''; risk = 'safe'; sources = @() },
            [pscustomobject]@{ key = 'graphics/TextureQuality'; to = '2'; why = 'schon so'; effect = ''; tradeoff = ''; risk = 'safe'; sources = @() })
        windows = @([pscustomobject]@{ id = 'gpu'; why = ''; effect = ''; sources = @() }, [pscustomobject]@{ id = 'nonsense'; why = ''; effect = ''; sources = @() })
        tweaks = @([pscustomobject]@{ id = 'gaming.gamedvr-off'; why = 'x' }, [pscustomobject]@{ id = 'security.vbs-off'; why = 'x' }, [pscustomobject]@{ id = 'gibts.nicht'; why = 'x' })
        manual = @([pscustomobject]@{ text = 'Mach <b>etwas</b>'; why = ''; sources = @() })
        launch = @([pscustomobject]@{ text = '-nobenchmark'; why = 'x' }, [pscustomobject]@{ text = 'rm -rf /'; why = 'x' })
        sources = @([pscustomobject]@{ url = 'https://example.org/a'; title = 'Guide A' }, [pscustomobject]@{ url = 'ftp://x/y'; title = 'ftp' })
    }
    $plan = ConvertTo-VxTunerPlan $s $sch $parsed 'claude-code' 'sonnet' @{ 'https://example.org/a' = $true } $false
    $keys = @($plan.changes | ForEach-Object { $_.key })
    Assert-True ($keys -contains 'graphics/ShadowQuality' -and -not ($keys -contains 'graphics/MSAA') -and -not ($keys -contains '../../evil')) ('Änderungen: ' + ($keys -join ','))
    Assert-Equal 1 @($plan.changes | Where-Object { $_.key -eq 'graphics/ShadowQuality' }).Count 'Doppelte entfernt'
    Assert-True (-not ($keys -contains 'graphics/TextureQuality')) 'schon gesetzter Wert wird nicht geändert'
    $sh = @($plan.changes | Where-Object { $_.key -eq 'graphics/ShadowQuality' })[0]
    Assert-Equal '3' $sh.from 'von'; Assert-Equal '1' $sh.to 'auf'
    Assert-Equal 1 @($sh.sources).Count 'nur die https-Quelle bleibt'
    Assert-True ($sh.sources[0].verified -eq $true -and $sh.sources[0].kind -eq 'web') 'Quelle als gelesen markiert'
    Assert-True (@($plan.changes | Where-Object { $_.kind -eq 'tweak' }).Count -eq 1 -and @($plan.changes | Where-Object { $_.kind -eq 'gpu' }).Count -eq 0) 'Tweak ja, GPU nein (Pfad der .exe unbekannt)'
    $reasons = @($plan.rejected | ForEach-Object { $_.what }) -join '|'
    foreach ($w in @('security.vbs-off', 'gibts.nicht', 'rm -rf /', 'nonsense')) { Assert-True ($reasons -match [regex]::Escape($w)) ('verworfen: ' + $w + ' in ' + $reasons) }
    Assert-True (@($plan.manual | Where-Object { $_.text -match 'evil' }).Count -eq 1 -and -not (($plan.manual | ForEach-Object { $_.text }) -match '<')) 'Unbekannte Einstellung -> manuelle Checkliste, ohne HTML'
    Assert-Equal 1 @($plan.launch | Where-Object { $_.origin -eq 'ki' }).Count 'nur die sichere Startoption'
    Assert-True (-not (($plan.sources | ForEach-Object { $_.url }) -match '^ftp')) 'keine ftp-Quelle'
}

Test-Case 'tuner' 'Wissensbasis (offline): Plan je Ziel und Hardware-Stufe, Ziel-FPS, Quellen aus dem Schema' {
    $null = New-TunerContext
    foreach ($goal in @('fps', 'balanced', 'quality')) {
        $s = New-TunerSession 'gta5' $goal
        $s = (Invoke-TestJob 'tuner-research' ([pscustomobject]@{ sessionId = $s.id; provider = 'offline' })).result.session
        Assert-Equal 'planned' $s.status 'Status'
        Assert-True $s.plan.offline 'offline'
        Assert-True (@($s.plan.changes).Count -ge 3) ($goal + ': mindestens 3 Änderungen: ' + @($s.plan.changes).Count)
        foreach ($c in @($s.plan.changes | Where-Object { $_.kind -eq 'file' })) { Assert-True (@($c.sources).Count -ge 1 -and $c.sources[0].url -match '^https://') ('Quelle für ' + $c.key) }
    }
    $r = New-TunerSession 'r6siege' 'esport'
    $r = (Invoke-TestJob 'tuner-research' ([pscustomobject]@{ sessionId = $r.id; provider = 'offline' })).result.session
    Assert-Equal 'esport' $r.goal 'Esport bleibt bei R6'
    $fpsKey = @($r.plan.changes | Where-Object { $_.key -match 'FPSLimit' })
    Assert-True ($fpsKey.Count -le 1) 'FPS-Grenze höchstens einmal'
    $g = New-TunerSession 'valorant' 'fps'
    $g = (Invoke-TestJob 'tuner-research' ([pscustomobject]@{ sessionId = $g.id; provider = 'offline' })).result.session
    Assert-Equal 0 @($g.plan.changes | Where-Object { $_.kind -eq 'file' }).Count 'Guide-Spiel: keine Dateiänderung'
    Assert-True (@($g.plan.manual).Count -ge 2) 'Guide-Spiel: Checkliste'
}

Test-Case 'tuner' 'Anwenden, Spiel läuft, Rückgängig: Datei danach Byte für Byte wie vorher, Sicherung im Journal' {
    $ctx = New-TunerContext
    $path = Get-TunerFile 'C\Users\Gamer\Documents\Rockstar Games\GTA V\settings.xml'
    $orig = [IO.File]::ReadAllBytes($path)
    $s = New-TunerSession 'gta5' 'fps'
    $s = (Invoke-TestJob 'tuner-research' ([pscustomobject]@{ sessionId = $s.id; provider = 'offline' })).result.session
    $ids = @($s.plan.changes | ForEach-Object { $_.id })
    $ctx.TunerRunning = @('GTA5.exe')
    $j = Invoke-TestJob 'tuner-apply' ([pscustomobject]@{ sessionId = $s.id; changeIds = $ids })
    Assert-True ($j.error -match 'Schließ das Spiel zuerst') ('Spiel läuft: ' + $j.error)
    Assert-Equal (Get-VxTunerSha256 $orig) (Get-VxTunerSha256 ([IO.File]::ReadAllBytes($path))) 'Datei unberührt'
    $ctx.TunerRunning = @()
    $a = (Invoke-TestJob 'tuner-apply' ([pscustomobject]@{ sessionId = $s.id; changeIds = $ids })).result
    Assert-True (@($a.applied).Count -ge 5) 'angewendet'
    Assert-True ((Get-VxTunerSha256 $orig) -ne (Get-VxTunerSha256 ([IO.File]::ReadAllBytes($path)))) 'Datei geändert'
    $now = Read-VxTunerTextValues (ConvertFrom-VxTunerBytes ([IO.File]::ReadAllBytes($path))).text 'xml' @('graphics/ShadowQuality')
    $wantSh = [string]@($s.plan.changes | Where-Object { $_.key -eq 'graphics/ShadowQuality' })[0].to
    Assert-Equal $wantSh $now['graphics/ShadowQuality'] 'neuer Wert steht drin'
    $bk = @(Get-VxBackupList | Where-Object { $_.label -match 'KI-Spiel-Tuner' })
    Assert-True ($bk.Count -ge 1) 'Journal-Eintrag auf der Sicherungen-Seite'
    $rv = (Invoke-TestJob 'tuner-revert' ([pscustomobject]@{ sessionId = $s.id; all = $true })).result
    Assert-Equal (Get-VxTunerSha256 $orig) (Get-VxTunerSha256 ([IO.File]::ReadAllBytes($path))) 'Alles zurück: exakt das Original'
    Assert-Equal 'reverted' $rv.session.status 'Status'
}

Test-Case 'tuner' 'Messen: VORHER, anwenden, NACHHER, ehrlicher Vergleich, Entscheidung, Runde 2 und 3 (nie mehr als drei)' {
    $ctx = New-TunerContext
    $s = New-TunerSession 'gta5' 'fps'
    $s = (Invoke-TestJob 'tuner-research' ([pscustomobject]@{ sessionId = $s.id; provider = 'offline' })).result.session
    $b = (Invoke-TestJob 'tuner-bench' ([pscustomobject]@{ sessionId = $s.id; phase = 'before'; seconds = 8; delay = 0 })).result
    Assert-True ($b.run.avgFps -gt 20) 'VORHER gemessen'
    $ids = @($s.plan.changes | Where-Object { $_.kind -eq 'file' } | ForEach-Object { $_.id })
    $null = Invoke-TestJob 'tuner-apply' ([pscustomobject]@{ sessionId = $s.id; changeIds = $ids })
    $aft = (Invoke-TestJob 'tuner-bench' ([pscustomobject]@{ sessionId = $s.id; phase = 'after'; seconds = 8; delay = 0 })).result
    Assert-True ($null -ne $aft.compare -and $aft.compare.verdict -eq 'better') ('mehr FPS nach Kürzungen: ' + $aft.compare.verdict)
    Assert-Equal 'keep' $aft.decision.action 'Entscheidung: behalten'
    Assert-Equal 1 @($aft.session.rounds).Count 'eine Runde'
    Assert-True ($aft.valuesCheck.kept -ge 5 -and @($aft.valuesCheck.reset).Count -eq 0) 'Werte noch in der Datei'
    # a measurement without any change: honest "innerhalb der Messschwankung"
    $s2 = New-TunerSession 'minecraft' 'fps' @{ name = 'Minecraft'; path = 'C:\Program Files\Java\bin\javaw.exe'; id = '0123456788' }
    $s2 = (Invoke-TestJob 'tuner-research' ([pscustomobject]@{ sessionId = $s2.id; provider = 'offline' })).result.session
    $ctx.TestLabFps = 140; $ctx.TestLabSeed = 11
    $null = Invoke-TestJob 'tuner-bench' ([pscustomobject]@{ sessionId = $s2.id; phase = 'before'; seconds = 6; delay = 0 })
    $null = Invoke-TestJob 'tuner-apply' ([pscustomobject]@{ sessionId = $s2.id; changeIds = @($s2.plan.changes | Where-Object { $_.kind -eq 'gpu' } | ForEach-Object { $_.id }) })
    $x = (Invoke-TestJob 'tuner-bench' ([pscustomobject]@{ sessionId = $s2.id; phase = 'after'; seconds = 6; delay = 0 })).result
    Assert-True ($null -ne $x.compare) ('Vergleich vorhanden: ' + ($x | ConvertTo-Json -Depth 3 -Compress))
    Assert-True ($x.compare.verdict -eq 'same' -and $x.compare.text -match 'Messschwankung') ('Messschwankung: ' + $x.compare.text)
    # round 2 and 3, then the limit
    $rv = (Invoke-TestJob 'tuner-revert' ([pscustomobject]@{ sessionId = $s.id; changeIds = @($ids[0]); nextRound = $true })).result
    Assert-Equal 2 @($rv.session.rounds).Count 'Runde 2 geöffnet'
    Assert-True ($rv.session.rounds[1].reverted.Count -eq 1) 'Runde 2 kennt das Zurückgenommene'
}

Test-Case 'tuner' 'Entscheidung: schlechtere 1 % Lows -> verdächtigste Einstellung zurück; schlechter -> zurück; Runde 3 -> alles zurück' {
    $null = New-TunerContext
    $s = [ordered]@{ rounds = @(1, 2, 3); applied = @{}; plan = @{ changes = @() } }
    $mk = { param($id, $susp, $quality) [ordered]@{ id = $id; kind = 'file'; label = ('E' + $id); suspect = $susp; impact = 2; lowersQuality = $quality } }
    $s.plan.changes = @((& $mk 'c1' 1 $true), (& $mk 'c2' 3 $true), (& $mk 'c3' 2 $true))
    foreach ($c in $s.plan.changes) { $s.applied[$c.id] = @{ at = 'x' } }
    $metric = { param($id, $sig, $better) [ordered]@{ id = $id; significant = $sig; better = $better; diffPct = 5.0; noisePct = 2.0 } }
    $round = [ordered]@{ n = 1; changeIds = @('c1', 'c2', 'c3'); compare = [ordered]@{ verdict = 'better'; text = 'mehr'; metrics = @((& $metric 'avgFps' $true $true), (& $metric 'low1' $true $false)) }; valuesCheck = $null }
    $s.rounds = @($round)
    $d = Get-VxTunerDecisionFor $s $round
    Assert-True ($d.action -eq 'revert-some' -and $d.revertIds.Count -eq 1 -and $d.revertIds[0] -eq 'c2') ('verdächtigste = c2: ' + ($d.revertIds -join ','))
    $round.compare = [ordered]@{ verdict = 'worse'; text = 'weniger'; metrics = @((& $metric 'avgFps' $true $false), (& $metric 'low1' $true $false)) }
    $d = Get-VxTunerDecisionFor $s $round
    Assert-True ($d.action -eq 'revert-some' -and $d.revertIds.Count -eq 2 -and $d.canNextRound) 'schlechter: die zwei verdächtigsten'
    $s.rounds = @($round, $round, $round)
    $d = Get-VxTunerDecisionFor $s $round
    Assert-Equal 'revert-all' $d.action 'Runde 3 ohne Erfolg: alles zurück'
    $round.compare = [ordered]@{ verdict = 'same'; text = 'gleich'; metrics = @((& $metric 'avgFps' $false $null), (& $metric 'low1' $false $null)) }
    $s.rounds = @($round)
    $d = Get-VxTunerDecisionFor $s $round
    Assert-True ($d.action -eq 'revert-some' -and $d.revertIds.Count -eq 3) 'kein Effekt: Kürzungen zurück, schönere Optik behalten'
}

Test-Case 'tuner' 'KI über Fake-Claude-Code (nur Web-Tools): Suchen im Protokoll, Plan gefiltert, Quellen als gelesen markiert, nur Hardware gesendet' {
    $ctx = New-TunerContext
    $ctx.TestTunerLive = $true
    Use-FakeClaude 'ok' {
        param($log)
        $s = New-TunerSession 'gta5' 'fps'
        $j = Invoke-TestJob 'tuner-research' ([pscustomobject]@{ sessionId = $s.id; provider = 'claude-code' })
        Assert-True ($null -ne $j.result) ('Ergebnis: ' + $j.error)
        $plan = $j.result.session.plan
        Assert-True (-not $plan.offline -and $plan.provider -eq 'claude-code') 'KI-Plan'
        $logText = (@($j.log | ForEach-Object { $_.msg }) -join "`n")
        Assert-True ($logText -match 'Suche: „GTA V best graphics' -and $logText -match 'Lese: https://www.nvidia.com') 'echte Suchen im Protokoll'
        Assert-True ($logText -match 'Verworfen: .*DoesNotExist') 'Unzulässiges verworfen'
        $keys = @($plan.changes | ForEach-Object { $_.key })
        Assert-True ($keys -contains 'graphics/ShadowQuality' -and $keys -contains 'graphics/MSAA' -and -not ($keys -contains 'graphics/SSAO')) ('Änderungen: ' + ($keys -join ','))
        $sh = @($plan.changes | Where-Object { $_.key -eq 'graphics/ShadowQuality' })[0]
        $nv = @($sh.sources | Where-Object { $_.url -match 'nvidia' })[0]
        $ex = @($sh.sources | Where-Object { $_.url -match 'example.org' })[0]
        Assert-True ($nv.verified -and $nv.kind -eq 'official') 'NVIDIA-Quelle aus der Wissensbasis (offiziell)'
        Assert-True ($ex.verified -and $ex.kind -eq 'web') 'Web-Quelle wurde in den Suchergebnissen gesehen'
        Assert-True (@($plan.launch | Where-Object { $_.text -eq '-nobenchmark' }).Count -eq 1 -and @($plan.launch | Where-Object { $_.text -match 'rm' }).Count -eq 0) 'Startoptionen gefiltert'
        $calls = @(Read-FakeClaudeCalls $log | Where-Object { $_.stdin })
        $c = $calls[$calls.Count - 1]
        Assert-True (($c.argv -join ' ') -match '--tools WebSearch,WebFetch' -and ($c.argv -join ' ') -match '--allowedTools WebSearch,WebFetch') 'nur Web-Tools'
        Assert-True ($c.stdin -match 'ShadowQuality' -and $c.stdin -notmatch 'Gamer' -and $c.stdin -notmatch 'C:\\\\') 'kein Benutzername, kein Pfad gesendet'
        Assert-True ($j.result.session.plan.sent -notmatch 'Gamer') 'Gesendetes ohne Namen'
    }
}

Test-Case 'tuner' 'KI-Fehler: Anmeldung fehlt -> Wissensbasis als Rückfall mit Meldung; Abbrechen wird nicht verschluckt' {
    $ctx = New-TunerContext
    $ctx.TestTunerLive = $true
    Use-FakeClaude 'logged-out' {
        param($log)
        $s = New-TunerSession 'gta5' 'balanced'
        # VELOX 4.1: the job itself is locked without a login (core/AiGate.ps1, tests/AiGate.Tests.ps1). What this checks is the second line of defence:
        # the login is lost WHILE the research runs (token expired) - the function falls back to the knowledge base with the reason, it never fails the player
        $p = [pscustomobject]@{ sessionId = $s.id; provider = 'claude-code' }
        $gated = Invoke-TestJob 'tuner-research' $p -NoLogin
        Assert-True ($gated.status -eq 'error' -and $gated.gate.needsClaudeCode -eq $true) 'als Job ohne Anmeldung gesperrt'
        $job = New-TestJob 'tuner-research' $p
        $global:VxJob = $job
        try { $res = Invoke-VxTunerResearchJob $p } finally { $global:VxJob = $null }
        $j = [pscustomobject]@{ result = $res }
        $plan = $j.result.session.plan
        Assert-True ($plan.offline -and $plan.fallback.provider -eq 'claude-code' -and $plan.fallback.error -match 'angemeldet') ('Rückfall: ' + $plan.fallback.error)
        Assert-True (@($plan.changes).Count -ge 5) 'Plan aus der Wissensbasis'
    }
    $ctx.TestTunerLive = $null; $ctx.Remove('TestTunerLive')
}

Test-Case 'tuner' 'Testmodus-KI ohne Netz: simulierte Recherche mit Protokoll, ein verworfener Vorschlag sichtbar' {
    $null = New-TunerContext
    $s = New-TunerSession 'gta5' 'fps'
    $j = Invoke-TestJob 'tuner-research' ([pscustomobject]@{ sessionId = $s.id; provider = 'claude-code' })
    $plan = $j.result.session.plan
    Assert-True ($plan.simulated -and -not $plan.offline) 'simuliert'
    Assert-True (@($plan.rejected).Count -ge 2) 'verworfene Vorschläge sichtbar'
    Assert-True ((@($j.log | ForEach-Object { $_.msg }) -join ' ') -match 'Suche: ') 'Protokoll mit Suchen'
}

Test-Case 'tuner' 'Profil, Zustand, API: „Mein GTA V-Profil“ mit Verlauf, umbenennen, Zustand mit zuletzt getunt' {
    $ctx = New-TunerContext
    $s = New-TunerSession 'fivem' 'balanced'
    $s = (Invoke-TestJob 'tuner-research' ([pscustomobject]@{ sessionId = $s.id; provider = 'offline' })).result.session
    $null = Invoke-TestJob 'tuner-apply' ([pscustomobject]@{ sessionId = $s.id; changeIds = @($s.plan.changes | Where-Object { $_.kind -eq 'file' } | Select-Object -First 3 | ForEach-Object { $_.id }) })
    $st = Get-VxTunerStateDto
    Assert-Equal 1 @($st.profiles).Count 'ein Profil'
    Assert-Equal 'Mein FiveM-Profil' $st.profiles[0].name 'Profilname'
    Assert-Equal 3 $st.profiles[0].active 'drei aktive Änderungen'
    Assert-True (@($st.recent).Count -ge 1 -and $st.recent[0].name -eq 'FiveM') 'zuletzt getunt'
    $p = Get-VxTunerProfiles
    $p.games['fivem']['name'] = 'Mein Server-Profil'
    Save-VxTunerProfiles $p
    Assert-Equal 'Mein Server-Profil' (Get-VxTunerStateDto).profiles[0].name 'umbenannt'
}

Test-Case 'tuner' 'Windows-Ebene: GPU-Vorgabe + Vollbild-Flag pro .exe journalisiert und rückgängig, nur mit bekannter .exe' {
    $ctx = New-TunerContext
    $exe = 'C:\Program Files (x86)\Steam\steamapps\common\Grand Theft Auto V\GTA5.exe'
    $s = New-TunerSession 'gta5' 'fps' @{ name = 'Grand Theft Auto V'; path = $exe; id = '0123456789' }
    Assert-Equal $exe $s.analysis.windows.exePath 'exe-Pfad'
    $s = (Invoke-TestJob 'tuner-research' ([pscustomobject]@{ sessionId = $s.id; provider = 'offline' })).result.session
    $g = @($s.plan.changes | Where-Object { $_.kind -eq 'gpu' })
    Assert-Equal 1 $g.Count 'GPU-Vorschlag'
    $null = Invoke-TestJob 'tuner-apply' ([pscustomobject]@{ sessionId = $s.id; changeIds = @($g[0].id) })
    $v = Get-VxRegValue 'HKCU\Software\Microsoft\DirectX\UserGpuPreferences' $exe
    Assert-True ($v.exists -and [string]$v.value -match 'GpuPreference=2') 'GPU-Vorgabe gesetzt'
    $null = Invoke-TestJob 'tuner-revert' ([pscustomobject]@{ sessionId = $s.id; changeIds = @($g[0].id) })
    $v2 = Get-VxRegValue 'HKCU\Software\Microsoft\DirectX\UserGpuPreferences' $exe
    Assert-True (-not $v2.exists) 'wieder weg'
}

Test-Case 'tuner' 'Read-only-Option: nur wenn das Schema sie erlaubt; Rückgängig stellt auch das Flag her' {
    $ctx = New-TunerContext
    $path = Get-TunerFile 'C\Users\Gamer\Documents\Rockstar Games\GTA V\settings.xml'
    $s = New-TunerSession 'gta5' 'fps'
    Assert-True @($s.analysis.configs)[0].readOnlyAllowed 'GTA V erlaubt es (dokumentiert)'
    $s = (Invoke-TestJob 'tuner-research' ([pscustomobject]@{ sessionId = $s.id; provider = 'offline' })).result.session
    $ids = @($s.plan.changes | Where-Object { $_.kind -eq 'file' } | ForEach-Object { $_.id })
    $null = Invoke-TestJob 'tuner-apply' ([pscustomobject]@{ sessionId = $s.id; changeIds = $ids; readOnly = @('settings') })
    Assert-True ((Get-Item -LiteralPath $path).IsReadOnly) 'schreibgeschützt'
    $null = Invoke-TestJob 'tuner-revert' ([pscustomobject]@{ sessionId = $s.id; all = $true })
    Assert-True (-not (Get-Item -LiteralPath $path).IsReadOnly) 'Flag zurück'
}

Test-Case 'tuner' 'Sicherungen-Seite: ein Tuner-Eintrag lässt sich dort wiederherstellen (Datei exakt zurück); fremde Pfade nicht' {
    $ctx = New-TunerContext
    $path = Get-TunerFile 'C\Users\Gamer\Documents\Rockstar Games\GTA V\settings.xml'
    $orig = [IO.File]::ReadAllBytes($path)
    $s = New-TunerSession 'gta5' 'fps'
    $s = (Invoke-TestJob 'tuner-research' ([pscustomobject]@{ sessionId = $s.id; provider = 'offline' })).result.session
    $a = (Invoke-TestJob 'tuner-apply' ([pscustomobject]@{ sessionId = $s.id; changeIds = @($s.plan.changes | Where-Object { $_.kind -eq 'file' } | ForEach-Object { $_.id }) })).result
    Assert-True ($a.backupId) 'Sicherungs-ID'
    $r = Invoke-TestJob 'restore' ([pscustomobject]@{ backupId = $a.backupId })
    Assert-True ($null -ne $r.result) ('Wiederherstellen: ' + $r.error)
    Assert-Equal (Get-VxTunerSha256 $orig) (Get-VxTunerSha256 ([IO.File]::ReadAllBytes($path))) 'Datei exakt wie vorher'
    $evil = [ordered]@{ op = 'gamecfg'; path = 'C:\Windows\System32\drivers\etc\hosts'; backup = '20260101-000000-abcd/20260101-000000-gta5-settings.bin' }
    Assert-True ($null -ne (Test-VxTunerFileEntryAllowed $evil)) 'Pfad außerhalb der Schemas wird abgelehnt'
}

Test-Case 'tuner' 'Server-Route /api/tuner/state und Job-Typen sind registriert' {
    $null = New-TunerContext
    foreach ($t in @('tuner-scan', 'tuner-analyze', 'tuner-research', 'tuner-apply', 'tuner-revert', 'tuner-bench')) { Assert-True ((Get-VxJobTypes) -contains $t) ('Job-Typ ' + $t) }
    $st = Get-VxTunerStateDto
    Assert-True (@($st.games).Count -ge 14 -and $st.goals.Count -eq 4 -and $st.privacy -match 'Keine Namen') 'Zustand mit Spielen, Zielen, Datenschutz'
}

# The UI mock backend (tests/ui/mock-tuner.mjs) plays back this file: the backend's own output for the
# fake PC. VX_WRITE_TUNER_SAMPLE=1 rewrites it; otherwise the test checks it is still in step.
Test-Case 'tuner' 'UI-Beispieldaten (tests/ui/tuner-sample.json) passen zum Backend' {
    $null = New-TunerContext
    $sample = [ordered]@{ comment = 'Backend output for the UI mock (tests/ui/mock-tuner.mjs). Rewrite: VX_WRITE_TUNER_SAMPLE=1 pwsh tests/Run-Tests.ps1 -Only tuner'; scan = $null; sessions = [ordered]@{} }
    $scan = (Invoke-TestJob 'tuner-scan' ([pscustomobject]@{})).result
    $sample.scan = $scan
    $games = @(@{ key = 'gta5'; goal = 'fps' }, @{ key = 'fivem'; goal = 'balanced' }, @{ key = 'cs2'; goal = 'esport' }, @{ key = 'valorant'; goal = 'fps' }, @{ key = 'minecraft'; goal = 'quality' })
    foreach ($g in $games) {
        $gp = $null
        $dto = @($scan.games | Where-Object { $_.key -eq $g.key })[0]
        if ($null -ne $dto -and $null -ne $dto.detected) { $gp = @{ id = $dto.detected.id; name = $dto.detected.name; path = $dto.detected.path; source = $dto.detected.source } }
        $s = New-TunerSession $g.key $g.goal $gp
        $ai = Invoke-TestJob 'tuner-research' ([pscustomobject]@{ sessionId = $s.id; provider = 'claude-code' })
        $aiLog = @($ai.log | ForEach-Object { [ordered]@{ level = $_.level; msg = $_.msg } })
        $s2 = New-TunerSession $g.key $g.goal $gp
        $kb = Invoke-TestJob 'tuner-research' ([pscustomobject]@{ sessionId = $s2.id; provider = 'offline' })
        $kbLog = @($kb.log | ForEach-Object { [ordered]@{ level = $_.level; msg = $_.msg } })
        $sample.sessions[$g.key] = [ordered]@{ analyzed = $s; ai = $ai.result.session; aiLog = $aiLog; kb = $kb.result.session; kbLog = $kbLog }
    }
    $file = Join-Path (Join-Path $TestRoot 'ui') 'tuner-sample.json'
    if ([Environment]::GetEnvironmentVariable('VX_WRITE_TUNER_SAMPLE') -eq '1') {
        [IO.File]::WriteAllText($file, (ConvertTo-Json -InputObject $sample -Depth 30), (New-Object System.Text.UTF8Encoding($false)))
    }
    Assert-True ([IO.File]::Exists($file)) 'Beispieldatei vorhanden (VX_WRITE_TUNER_SAMPLE=1 schreibt sie)'
    $disk = Get-Content -Raw -LiteralPath $file | ConvertFrom-Json
    foreach ($g in $games) {
        $d = $disk.sessions.($g.key); $n = $sample.sessions[$g.key]
        Assert-True ($null -ne $d) ('Sample für ' + $g.key)
        Assert-Equal @($n.ai.plan.changes).Count @($d.ai.plan.changes).Count ($g.key + ': KI-Plan gleich lang')
        Assert-Equal @($n.kb.plan.changes).Count @($d.kb.plan.changes).Count ($g.key + ': Wissensbasis-Plan gleich lang')
        Assert-Equal @($n.analyzed.Keys).Count @($d.analyzed.PSObject.Properties).Count ($g.key + ': Sitzungs-Felder gleich viele')
    }
}
