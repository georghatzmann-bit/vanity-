# VELOX - tests of the hints and the tour (group "hints": core/Hints.ps1, data/hints, data/tour). Dot-sourced by tests/Run-Tests.ps1.
# Simulate mode. The rule under test: a hint exists only while a real finding says so.

function New-HintsContext([string]$Prof = 'desktop') {
    $ctx = New-TestContext -DataDir (Join-Path $AppRoot 'data') -SimProfile $Prof -Seed
    $ctx.DoctorFixture = 'healthy'
    return $ctx
}

function Get-HintIds { return @(@((Get-VxHintsDto).hints) | ForEach-Object { [string]$_.id }) }

Test-Case 'hints' 'Ohne Befund keine Hinweise: leere Liste, kein Punkt, keine "Hier zuerst"-Karte' {
    $null = New-HintsContext
    $d = Get-VxHintsDto
    Assert-Equal 0 @($d.hints).Count 'keine Hinweise'
    Assert-True ($null -eq $d.first) 'keine erste Karte'
    foreach ($a in @($d.areas.Keys)) { Assert-True (-not $d.areas[$a].dot -and $d.areas[$a].count -eq 0 -and $null -eq $d.areas[$a].level) "Bereich $a ohne Punkt" }
    Assert-Equal @((Get-VxRegisterDto).hubs | ForEach-Object { $_.id }) @($d.areas.Keys) 'Bereiche = Bereiche aus data/register.json'
}

Test-Case 'hints' 'Neustart-Merker -> Hinweis im Bereich start; weg, sobald der Merker weg ist' {
    $ctx = New-HintsContext
    $ctx.State.needs.reboot = $true
    $d = Get-VxHintsDto
    Assert-Equal @('restart') @($d.hints | ForEach-Object { $_.id }) 'Neustart-Hinweis'
    Assert-Equal 'start' $d.hints[0].area 'Bereich'
    Assert-True ($d.areas.start.dot -and $d.areas.start.badge -eq 1 -and $d.areas.start.level -eq 'important') 'Punkt am Bereich start'
    Assert-True ($d.hints[0].text -match 'neu starten' -and $d.hints[0].evidence.reboot) 'Text und Beleg'
    $ctx.State.needs.reboot = $false
    Assert-Equal 0 @((Get-VxHintsDto).hints).Count 'ohne Merker kein Hinweis'
}

Test-Case 'hints' 'PC-Doktor: kranker PC -> Hinweise aus echten Befunden (höchstens 3 + Update), gesunder PC -> keine' {
    $ctx = New-HintsContext
    $null = Invoke-TestJob 'doctor-scan' ([pscustomobject]@{})
    $healthy = @(Get-HintIds | Where-Object { $_ -like 'doctor.*' })
    Assert-Equal 0 $healthy.Count 'gesund: keine Doktor-Hinweise'
    $ctx.DoctorFixture = 'sick'
    $null = Invoke-TestJob 'doctor-scan' ([pscustomobject]@{})
    $d = Get-VxHintsDto
    $doc = @($d.hints | Where-Object { $_.id -like 'doctor.*' })
    $rep = Get-VxDoctorLast
    $bad = @(@($rep.areas) | Where-Object { $_.grade -in @('bad', 'warn') -and $_.id -ne 'velox' })
    Assert-True ($doc.Count -ge 1 -and $doc.Count -le 3) ("1-3 Doktor-Hinweise ({0})" -f $doc.Count)
    Assert-True ($doc.Count -eq [math]::Min(3, $bad.Count)) 'so viele wie echte Befunde (max. 3)'
    foreach ($h in $doc) {
        $area = @($rep.areas | Where-Object { 'doctor.' + $_.id -eq $h.id })[0]
        Assert-True ($null -ne $area -and $h.evidence.grade -eq $area.grade -and $h.text -match [regex]::Escape([string]$area.summary)) "Hinweis $($h.id) kommt aus dem Bericht"
        Assert-Equal 'health' $h.area 'Bereich health'
        Assert-Equal 'doctor' $h.page 'Seite doctor'
    }
    $prios = @($d.hints | ForEach-Object { [int]$_.priority })
    for ($i = 1; $i -lt $prios.Count; $i++) { Assert-True ($prios[$i] -le $prios[$i - 1]) 'nach Wichtigkeit sortiert' }
    Assert-True ($d.areas.health.dot -and $d.areas.health.count -ge 1) 'Punkt an Gesundheit'
    Assert-Equal $d.hints[0].id $d.first.id 'first = wichtigster sichtbarer'
    # a report older than the limit says nothing about today
    $rep['scanned'] = (Get-Date).AddDays(-200).ToString('yyyy-MM-ddTHH:mm:ss')
    Assert-Equal 0 @(Get-HintIds | Where-Object { $_ -like 'doctor.*' }).Count 'zu alter Bericht'
}

Test-Case 'hints' 'Update-Hinweis nur bei echter neuerer Version im Doktor-Bericht' {
    $ctx = New-HintsContext
    $rep = [ordered]@{ scanned = (Get-VxNowIso); simulated = $true; areas = @([ordered]@{ id = 'velox'; title = 'VELOX-Update'; grade = 'warn'; summary = 'x'; findings = @(); data = [ordered]@{ local = '4.0.0'; latest = '4.1.0'; newer = $true; error = $null } }) }
    $ctx.DoctorLast = $rep
    $h = @((Get-VxHintsDto).hints | Where-Object { $_.id -eq 'update' })
    Assert-Equal 1 $h.Count 'Update-Hinweis'
    Assert-True ($h[0].title -match '4\.1\.0' -and $h[0].text -match '4\.0\.0') 'Version im Text'
    $rep.areas[0].data.newer = $false
    Assert-Equal 0 @(Get-HintIds | Where-Object { $_ -eq 'update' }).Count 'aktuell: kein Hinweis'
}

Test-Case 'hints' 'BIOS-Check: der Job-Lauf merkt sich offene Punkte, der Hinweis folgt dem Ergebnis' {
    $ctx = New-HintsContext
    Assert-Equal 0 @(Get-HintIds | Where-Object { $_ -like 'bios.*' }).Count 'vorher nichts'
    $j = Invoke-TestJob 'bios-scan' ([pscustomobject]@{})
    Assert-Equal 'done' $j.status 'bios-scan lief'
    $todo = [int]$j.result.summary.todo
    $ids = @(Get-HintIds | Where-Object { $_ -like 'bios.*' })
    if ($todo -gt 0) {
        Assert-Equal 1 $ids.Count 'ein BIOS-Hinweis'
        $h = @((Get-VxHintsDto).hints | Where-Object { $_.id -like 'bios.*' })[0]
        Assert-Equal 'bios' $h.page 'Seite bios'
        Assert-True ($h.evidence.todo -eq $todo -and $h.evidence.total -eq [int]$j.result.summary.total) 'Beleg = Ergebnis des Checks'
    } else { Assert-Equal 0 $ids.Count 'alles erledigt = kein Hinweis' }
    Update-VxHintsFromJob 'bios-scan' ([ordered]@{ summary = [ordered]@{ ok = 5; todo = 0; unknown = 0; total = 5 }; items = @() })
    Assert-Equal 0 @(Get-HintIds | Where-Object { $_ -like 'bios.*' }).Count 'nach erledigten Punkten weg'
    Update-VxHintsFromJob 'bios-scan' ([ordered]@{ summary = [ordered]@{ ok = 2; todo = 3; unknown = 0; total = 5 }; items = @([ordered]@{ status = 'todo'; priority = 'high' }, [ordered]@{ status = 'todo'; priority = 'normal' }) })
    $h = @((Get-VxHintsDto).hints | Where-Object { $_.id -like 'bios.*' })
    Assert-True ($h.Count -eq 1 -and $h[0].id -eq 'bios.high' -and $h[0].evidence.high -eq 1) 'Punkte, die Spiele brauchen, gehen vor'
}

Test-Case 'hints' 'Neues Spiel: erste Erkennung ist nur die Grundlage, jedes spätere neue Spiel ist ein Hinweis, Bestätigen merkt es' {
    $null = New-HintsContext
    Update-VxHintsFromJob 'games-detect' ([ordered]@{ games = @(@{ name = 'GTA V' }, @{ name = 'FiveM' }) })
    Assert-Equal 0 @(Get-HintIds | Where-Object { $_ -eq 'games.new' }).Count 'Grundlage: kein Hinweis'
    Update-VxHintsFromJob 'games-detect' ([ordered]@{ games = @(@{ name = 'GTA V' }, @{ name = 'FiveM' }, @{ name = 'Valorant' }) })
    $h = @((Get-VxHintsDto).hints | Where-Object { $_.id -eq 'games.new' })
    Assert-True ($h.Count -eq 1 -and $h[0].text -match 'Valorant' -and $h[0].area -eq 'games') 'neues Spiel'
    Assert-True ((Get-VxHintsDto).areas.games.dot) 'Punkt an Spiele'
    Assert-True (Set-VxHintDismissed 'games.new') 'schließen'
    Assert-Equal 0 @(Get-HintIds | Where-Object { $_ -eq 'games.new' }).Count 'weg'
    Update-VxHintsFromJob 'games-detect' ([ordered]@{ games = @(@{ name = 'GTA V' }, @{ name = 'Valorant' }, @{ name = 'FiveM' }) })
    Assert-Equal 0 @(Get-HintIds | Where-Object { $_ -eq 'games.new' }).Count 'bestätigtes Spiel kommt nicht wieder'
    Update-VxHintsFromJob 'games-detect' ([ordered]@{ games = @(@{ name = 'GTA V' }, @{ name = 'Fortnite' }) })
    Assert-Equal 1 @(Get-HintIds | Where-Object { $_ -eq 'games.new' }).Count 'ein weiteres neues Spiel kommt'
}

Test-Case 'hints' 'Netzwerk-Test: schlechter oder alter letzter Test -> Hinweis, guter frischer Test -> keiner' {
    $ctx = New-HintsContext
    Assert-Equal 0 @(Get-HintIds | Where-Object { $_ -like 'net.*' }).Count 'noch nie getestet = kein Befund'
    $now = Get-Date
    Add-VxNetHistory ([ordered]@{ id = 'n1'; at = $now.ToString('yyyy-MM-ddTHH:mm:ss'); verdict = [ordered]@{ key = 'good'; tone = 'good'; title = 'Alles gut' }; summary = @{} })
    Assert-Equal 0 @(Get-HintIds | Where-Object { $_ -like 'net.*' }).Count 'gut und frisch'
    Add-VxNetHistory ([ordered]@{ id = 'n2'; at = $now.ToString('yyyy-MM-ddTHH:mm:ss'); verdict = [ordered]@{ key = 'bloat'; tone = 'bad'; title = 'Viele Aussetzer' }; summary = @{} })
    $h = @((Get-VxHintsDto).hints | Where-Object { $_.id -like 'net.*' })
    Assert-True ($h.Count -eq 1 -and $h[0].id -eq 'net.bad' -and $h[0].text -match 'Viele Aussetzer' -and $h[0].area -eq 'network') 'schlechter Test'
    Clear-VxNetHistory
    Add-VxNetHistory ([ordered]@{ id = 'n3'; at = $now.AddDays(-45).ToString('yyyy-MM-ddTHH:mm:ss'); verdict = [ordered]@{ key = 'good'; tone = 'good'; title = 'Alles gut' }; summary = @{} })
    $h = @((Get-VxHintsDto).hints | Where-Object { $_.id -like 'net.*' })
    Assert-True ($h.Count -eq 1 -and $h[0].id -eq 'net.old' -and $h[0].evidence.days -ge 44 -and $h[0].severity -eq 'info') 'alter Test'
    Clear-VxNetHistory
}

Test-Case 'hints' 'Empfohlene Anpassungen: nur aus dem Paket und nur wenn nach dem Scan noch welche aus sind' {
    $ctx = New-HintsContext
    Assert-Equal 0 @(Get-HintIds | Where-Object { $_ -eq 'recommend' }).Count 'ohne Scan keine Aussage'
    $null = Invoke-TestJob 'scan' ([pscustomobject]@{})
    $res = Resolve-VxPreset 'safe' $ctx.State.profile
    $open = @($res.toggles | Where-Object { (Get-VxProp (Get-VxTweak $_) 'risk') -eq 'safe' -and $ctx.State.statuses[$_] -eq 'default' })
    $h = @((Get-VxHintsDto).hints | Where-Object { $_.id -eq 'recommend' })
    if ($open.Count -ge 3) {
        Assert-True ($h.Count -eq 1 -and $h[0].evidence.count -eq $open.Count -and $h[0].area -eq 'optimize') 'Zahl = echte offene Anpassungen'
        # everything active -> no hint
        foreach ($id in $open) { $ctx.State.statuses[$id] = 'applied' }
        Assert-Equal 0 @(Get-HintIds | Where-Object { $_ -eq 'recommend' }).Count 'alles aktiv: kein Hinweis'
    } else { Assert-Equal 0 $h.Count 'zu wenige offen' }
}

Test-Case 'hints' 'Gesehen / Weg damit / Zurücksetzen: Zustand bleibt nach Neustart, ein geänderter Befund bringt den Hinweis zurück' {
    $ctx = New-HintsContext
    $ctx.State.needs.reboot = $true
    $d = Get-VxHintsDto
    Assert-True ($d.areas.start.dot) 'Punkt'
    Assert-True (Set-VxHintSeen 'restart') 'gesehen'
    $d = Get-VxHintsDto
    Assert-True (-not $d.areas.start.dot -and $d.areas.start.count -eq 1 -and $d.hints[0].seen) 'Punkt still, Karte bleibt'
    # persisted in the file of this mode
    Assert-True ([IO.File]::Exists((Get-VxHintsFile))) 'Datei geschrieben'
    $ctx.HintsStore = $null
    Assert-True ((Get-VxHintsDto).hints[0].seen) 'nach "Neustart" noch gesehen'
    # the finding changes (also logoff) -> new fingerprint -> the dot is back
    $ctx.State.needs.logoff = $true
    $d = Get-VxHintsDto
    Assert-True ($d.areas.start.dot -and -not $d.hints[0].seen) 'neuer Befund = neuer Punkt'
    Assert-True (Set-VxHintDismissed 'restart') 'weg damit'
    $d = Get-VxHintsDto
    Assert-True ($d.hints.Count -eq 0 -and @($d.dismissed) -contains 'restart' -and -not $d.areas.start.dot) 'ausgeblendet'
    $ctx.State.needs.explorer = $true
    Assert-Equal 1 @((Get-VxHintsDto).hints).Count 'weitere Änderung bringt ihn zurück'
    Assert-True (-not (Set-VxHintDismissed 'gibt-es-nicht')) 'unbekannte ID'
    Reset-VxHints
    Assert-True ((Get-VxHintsDto).hints[0].seen -eq $false) 'Zurücksetzen'
    Assert-Equal 1 (Set-VxHintsSeenFor 'start') 'Bereich als gesehen markieren'
    Assert-True (-not (Get-VxHintsDto).areas.start.dot) 'Bereich still'
}

Test-Case 'hints' 'Datei: jeder Hinweistyp hat Gewicht, Bereich aus dem Register, Seite aus dem Register und deutschen Text' {
    $null = New-HintsContext
    $d = Get-VxHintsData
    $hubs = @((Get-VxRegisterDto).hubs | ForEach-Object { $_.id })
    $pages = @(Get-VxRegisterPageIds)
    foreach ($p in @($d.kinds.PSObject.Properties)) {
        $k = $p.Value
        Assert-True ($hubs -contains [string]$k.area) "$($p.Name): Bereich $($k.area) steht im Register"
        Assert-True ($pages -contains [string]$k.page) "$($p.Name): Seite $($k.page) steht im Register"
        Assert-True (@('critical', 'important', 'info') -contains [string]$k.severity) "$($p.Name): Schwere"
        Assert-True ([int]$k.priority -ge 1 -and [int]$k.priority -le 100 -and [string]$k.title -and [string]$k.text -and [string]$k.cta) "$($p.Name): Gewicht und Text"
        Assert-True ((([string]$k.title + [string]$k.text) -replace '\{[a-z]+\}', '') -notmatch '(?i)\b(Profi|Einfach-Modus|Presets?)\b') "$($p.Name): Wortwahl"
    }
    # critical beats important beats info
    $min = @{ critical = 100; important = 100; info = 100 }; $max = @{ critical = 0; important = 0; info = 0 }
    foreach ($p in @($d.kinds.PSObject.Properties)) { $sv = [string]$p.Value.severity; $pr = [int]$p.Value.priority; $min[$sv] = [math]::Min($min[$sv], $pr); $max[$sv] = [math]::Max($max[$sv], $pr) }
    Assert-True ($min.critical -gt $max.important -and $min.important -gt $max.info) 'Gewichte folgen der Schwere'
}

Test-Case 'hints' 'Einweisung: 5-7 Schritte, jeder an einem echten Bereich, kurzer deutscher Text; Zustand: überspringen, fertig, wieder aufrufen' {
    $null = New-HintsContext
    $t = Get-VxTourDto
    Assert-True ($t.skippable -and @($t.steps).Count -ge 5 -and @($t.steps).Count -le 7) ("Schritte ({0})" -f @($t.steps).Count)
    $hubs = @((Get-VxRegisterDto).hubs | ForEach-Object { $_.id })
    $seen = @{}
    foreach ($s in @($t.steps)) {
        Assert-True ($hubs -contains $s.area) "Schritt $($s.id): Bereich $($s.area)"
        Assert-True (-not $seen.ContainsKey($s.id)) 'eindeutige ID'; $seen[$s.id] = $true
        Assert-True ($s.title.Length -le 40 -and $s.text.Length -ge 40 -and $s.text.Length -le 260) "Schritt $($s.id): kurz"
        Assert-True (($s.title + $s.text) -notmatch '(?i)\b(Profi|Einfach-Modus|Preset)') 'Wortwahl'
    }
    Assert-True (@($t.steps | Where-Object { $_.text -match 'Erweitert' }).Count -ge 1) 'der Erweitert-Schalter wird erklärt'
    Assert-True ($t.state.offered -and -not $t.state.done -and -not $t.state.skipped) 'zu Beginn angeboten'
    $r = Set-VxTourState 'step' 3
    Assert-Equal 3 $r.state.step 'Schritt gemerkt'
    $r = Set-VxTourState 'skip'
    Assert-True ($r.state.skipped -and -not $r.state.offered) 'übersprungen'
    Assert-True (-not (Get-VxHintsDto).tour.offered) 'Hinweise-DTO kennt den Zustand'
    $r = Set-VxTourState 'reset'
    Assert-True ($r.state.offered -and $r.state.step -eq 0) '"?" ruft sie wieder auf'
    $r = Set-VxTourState 'done'
    Assert-True ($r.state.done -and -not $r.state.offered -and $r.state.at) 'fertig'
    $threw = $false; try { $null = Set-VxTourState 'quatsch' } catch { $threw = $true }
    Assert-True $threw 'unbekannte Aktion'
}

Test-Case 'hints' 'HTTP: GET /api/hints, POST dismiss|seen|reset, GET/POST /api/tour' {
    $ctx = New-HintsContext
    $ctx.State.needs.reboot = $true
    $sent = New-Object System.Collections.ArrayList
    $origJson = ${function:Send-VxJson}; $origErr = ${function:Send-VxError}; $origBody = ${function:Read-VxBody}
    try {
        ${function:global:Send-VxJson} = { param($Context, [int]$Status, $Object) [void]$sent.Add(@{ status = $Status; body = $Object }) }
        ${function:global:Send-VxError} = { param($Context, [int]$Status, [string]$Message) [void]$sent.Add(@{ status = $Status; error = $Message }) }
        ${function:global:Read-VxBody} = { param($Request) return $script:HintsBody }
        $fake = [pscustomobject]@{ Request = $null }
        Assert-True (Invoke-VxHintsApi $fake 'GET' '/api/hints') 'GET /api/hints'
        Assert-True ($sent[0].status -eq 200 -and @($sent[0].body.hints).Count -eq 1) 'Liste'
        $script:HintsBody = [pscustomobject]@{ id = 'restart' }
        $null = Invoke-VxHintsApi $fake 'POST' '/api/hints/seen'
        Assert-True ($sent[1].body.ok -and -not $sent[1].body.hints.areas.start.dot) 'seen'
        $null = Invoke-VxHintsApi $fake 'POST' '/api/hints/dismiss'
        Assert-True ($sent[2].body.ok -and @($sent[2].body.hints.hints).Count -eq 0) 'dismiss'
        $null = Invoke-VxHintsApi $fake 'POST' '/api/hints/reset'
        Assert-True (@($sent[3].body.hints.hints).Count -eq 1) 'reset'
        $script:HintsBody = [pscustomobject]@{ area = 'start' }
        $null = Invoke-VxHintsApi $fake 'POST' '/api/hints/seen'
        Assert-True ($sent[4].body.ok) 'seen für einen Bereich'
        $null = Invoke-VxHintsApi $fake 'GET' '/api/tour'
        Assert-True (@($sent[5].body.steps).Count -ge 5) 'GET /api/tour'
        $script:HintsBody = [pscustomobject]@{ action = 'skip' }
        $null = Invoke-VxHintsApi $fake 'POST' '/api/tour'
        Assert-True ($sent[6].body.state.skipped) 'POST /api/tour'
        $script:HintsBody = [pscustomobject]@{ action = 'quatsch' }
        $null = Invoke-VxHintsApi $fake 'POST' '/api/tour'
        Assert-Equal 400 $sent[7].status 'falsche Aktion = 400'
        $null = Invoke-VxHintsApi $fake 'DELETE' '/api/hints'
        Assert-Equal 405 $sent[8].status 'falsche Methode = 405'
        Assert-True (-not (Invoke-VxHintsApi $fake 'GET' '/api/anderes')) 'fremder Pfad bleibt liegen'
    } finally {
        ${function:global:Send-VxJson} = $origJson; ${function:global:Send-VxError} = $origErr; ${function:global:Read-VxBody} = $origBody
    }
}

Test-Case 'hints' 'Einbau: Server leitet /api/hints und /api/tour weiter, der Job-Körper ruft Update-VxHintsFromJob, beides steht im Register' {
    $srv = [IO.File]::ReadAllText((Join-Path (Join-Path $AppRoot 'core') 'Server.ps1'), [Text.Encoding]::UTF8)
    Assert-True ($srv -match "StartsWith\('/api/hints'\)" -and $srv -match "'/api/tour'" -and $srv -match 'Invoke-VxHintsApi') 'Server-Route'
    $jobs = [IO.File]::ReadAllText((Join-Path (Join-Path $AppRoot 'core') 'Jobs.ps1'), [Text.Encoding]::UTF8)
    Assert-True ($jobs -match 'Update-VxHintsFromJob') 'Job-Haken'
    $r = Get-VxRegister
    $c = @($r.capabilities | Where-Object { $_.id -eq 'app.hints' })
    Assert-True ($c.Count -eq 1 -and @($c[0].modules) -contains 'Hints' -and @($c[0].routes) -contains '/api/hints' -and @($c[0].routes) -contains '/api/tour') 'Register: app.hints'
}

# the scan's data is documented where the UI looks
Test-Case 'hints' 'docs/V4-SPEED-HINTS.md beschreibt partial, perf, Hinweise und Einweisung' {
    $f = Join-Path (Join-Path $AppRoot 'docs') 'V4-SPEED-HINTS.md'
    Assert-True ([IO.File]::Exists($f)) 'Datei fehlt'
    $t = [IO.File]::ReadAllText($f, [Text.Encoding]::UTF8)
    foreach ($w in @('partial', 'perf', '/api/hints', '/api/tour', 'areas', 'first', 'fingerprint', 'Phase 2')) { Assert-True ($t -match [regex]::Escape($w)) "Doku nennt $w" }
}
