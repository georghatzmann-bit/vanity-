# VELOX - tests of "Dein Plan" (group "roadmap": core/Roadmap.ps1, data/roadmap). Dot-sourced by tests/Run-Tests.ps1.
# Simulate mode. The rules under test: a step exists only while a real finding says so, it ticks itself when the user fixes the
# thing anywhere else, one plan per version, the KI may only re-word, and without a provider nothing claims KI.

# the simulated PC's RAM runs below its rated speed (a real finding of the scan); tests that do not want that say 'on'
function Set-RoadmapRam($Ctx, [string]$Profile) {
    $ram = $Ctx.State.profile['ram']
    if ($ram -is [System.Collections.IDictionary]) { $ram['profile'] = $Profile; $ram['profileConfidence'] = 'high' }
}

function New-RoadmapContext([string]$Version = '4.1.0', [bool]$SetupDone = $false, [switch]$Scanned, [string]$Ram = 'on') {
    $ctx = New-TestContext -DataDir (Join-Path $AppRoot 'data') -SimProfile 'desktop' -Seed
    $ctx.DoctorFixture = 'healthy'
    $ctx.Version = $Version
    $ctx.Settings.setup = @{ done = $SetupDone; skipped = $false; at = ''; goal = ''; version = '' }
    if ($Scanned) { $null = Invoke-TestJob 'scan' ([pscustomobject]@{}); Set-RoadmapRam $ctx $Ram }
    return $ctx
}

function Get-RoadmapStepIds($Dto) { return @(@($Dto.steps) | ForEach-Object { [string]$_.id }) }
function Get-RoadmapStep($Dto, [string]$Id) { return @(@($Dto.steps) | Where-Object { [string]$_.id -eq $Id })[0] }

# a PC that has all four findings: open package, found games, a missing RAM profile / BIOS point, no network test
function Set-RoadmapFindings($Ctx, [string[]]$Games = @('FiveM', 'Fortnite')) {
    Update-VxHintsFromJob 'games-detect' ([ordered]@{ games = @($Games | ForEach-Object { @{ name = $_ } }) })
    Update-VxHintsFromJob 'bios-scan' ([ordered]@{ summary = [ordered]@{ ok = 3; todo = 2; unknown = 0; total = 5 }; items = @(
                [ordered]@{ id = 'ram-profile'; status = 'todo'; priority = 'high'; section = 'core'; neededBy = @('FiveM') },
                [ordered]@{ id = 'rebar'; status = 'todo'; priority = 'normal'; section = 'core'; neededBy = @() }) })
}

Test-Case 'roadmap' 'Daten: jede Art hat Gewicht, Seite und Hinweise aus den echten Listen, deutscher Text ohne altes Vokabular' {
    $null = New-RoadmapContext
    $d = Get-VxRoadmapData
    $pages = @(Get-VxRegisterPageIds)
    $hintKinds = @((Get-VxHintsData).kinds.PSObject.Properties | ForEach-Object { $_.Name })
    Assert-True ([int]$d.settings.maxSteps -ge 4 -and [int]$d.settings.maxSteps -le 6) 'höchstens 6 Schritte (die Kette ist 6 lang)'
    $weights = @{}
    foreach ($p in @($d.kinds.PSObject.Properties)) {
        $k = $p.Value
        Assert-True ($pages -contains [string]$k.page) "$($p.Name): Seite $($k.page) steht im Register"
        Assert-True ([int]$k.weight -ge 1 -and [int]$k.weight -le 120 -and -not $weights.ContainsKey([int]$k.weight)) "$($p.Name): eigenes Gewicht"
        $weights[[int]$k.weight] = $true
        Assert-True (@('package', 'page') -contains [string]$k.action) "$($p.Name): Aktion"
        Assert-True ([string]$k.title -and [string]$k.text -and [string]$k.cta) "$($p.Name): Texte"
        foreach ($h in @($k.hints)) {
            $pat = [string]$h
            Assert-True (@($hintKinds | Where-Object { $_ -like $pat }).Count -gt 0) "$($p.Name): Hinweis $pat gibt es"
        }
        Assert-True ((([string]$k.title + [string]$k.text) -replace '\{[a-z]+\}', '') -notmatch '(?i)\b(Profi|Einfach-Modus|Presets?|KI sagt)\b') "$($p.Name): Wortwahl"
    }
    $chain = @('detweak', 'cleanup', 'package', 'games', 'bios', 'network')
    for ($i = 1; $i -lt $chain.Count; $i++) { Assert-True ([int]$d.kinds.($chain[$i - 1]).weight -gt [int]$d.kinds.($chain[$i]).weight) ("feste Reihenfolge: " + $chain[$i - 1] + ' vor ' + $chain[$i]) }
    Assert-True ([int]$d.kinds.doctor.weight -lt [int]$d.kinds.package.weight -and [int]$d.kinds.doctor.weight -gt [int]$d.kinds.games.weight) 'der Doktor steht nach dem Optimieren, vor den Spielen'
    Assert-True ([string]$d.kinds.detweak.text -match 'Windows-Standard' -and [string]$d.kinds.detweak.text -match 'rückgängig' -and [string]$d.kinds.detweak.text -match 'nur bekannte Fremd-Tweaks') 'Schritt 1: warum zuerst, und ehrlich: nur bekannte Fremd-Tweaks'
    foreach ($rel in @($d.releases)) {
        Assert-True ($null -ne (ConvertTo-VxRoadmapVersion ([string]$rel.since)) -and [string]$rel.title -match '^Neu in ') 'Release: Version und Titel'
        Assert-True (@($rel.items).Count -ge 3 -and @($rel.items).Count -le 4) 'Neu-Karte: 3-4 Punkte'
        Assert-True (@($rel.items | Where-Object { ([string]$_.title + ' ' + [string]$_.text) -match 'zurücksetzen' -and ([string]$_.title + ' ' + [string]$_.text) -match 'aufräumen' -and ([string]$_.title + ' ' + [string]$_.text) -match 'optimier' }).Count -ge 1) 'Neu-Karte nennt den neuen Ablauf'
        foreach ($it in @($rel.items)) { Assert-True (-not [string]$it.page -or $pages -contains [string]$it.page) "Neu: Seite $($it.page)" }
    }
    Assert-True ([string]$d.outro.page -eq 'assistant' -and [string]$d.outro.text -match 'Frag VELOX') 'Schluss: Frag VELOX'
    Assert-True ($pages -contains [string]$d.outro.page) 'Schluss-Seite im Register'
}

Test-Case 'roadmap' 'Auslöser: erster Start einer neuen Version – Neuinstallation ist "fresh", ein vorhandenes Setup ist "update"; dieselbe Version öffnet nichts neu' {
    $ctx = New-RoadmapContext -Version '4.1.0' -SetupDone $false
    $r = Update-VxRoadmapCycle
    Assert-True ($r.status -eq 'pending' -and $r.kind -eq 'fresh' -and $r.version -eq '4.1.0' -and $r.fromVersion -eq '') 'Neuinstallation'
    $ctx = New-RoadmapContext -Version '4.1.0' -SetupDone $true
    $ctx.Settings.setup.version = '4.0.0'
    $r = Update-VxRoadmapCycle
    Assert-True ($r.kind -eq 'update' -and $r.fromVersion -eq '4.0.0') 'Update von 4.0'
    $ctx = New-RoadmapContext -Version '4.1.0' -SetupDone $true
    $r = Update-VxRoadmapCycle
    Assert-True ($r.kind -eq 'update' -and $r.fromVersion -eq '') 'Update von 3.x (Setup ohne Versionsangabe)'
    # the same version again: nothing starts over
    $r.status = 'later'
    $r2 = Update-VxRoadmapCycle
    Assert-Equal 'later' $r2.status 'dieselbe Version: Zustand bleibt'
    # a newer version opens a new cycle: "Später" is forgotten, kind = update from the stored version, "Nicht mehr zeigen" is kept
    $ctx.Version = '4.2.0'
    $r3 = Update-VxRoadmapCycle
    Assert-True ($r3.status -eq 'pending' -and $r3.kind -eq 'update' -and $r3.fromVersion -eq '4.1.0' -and $r3.version -eq '4.2.0') 'neue Version = neuer Lauf'
    $r3.neverShow = $true
    $ctx.Version = '4.3.0'
    Assert-Equal 'hidden' (Update-VxRoadmapCycle).status '"Nicht mehr zeigen" gilt auch für spätere Versionen'
    # an older VERSION than the stored one (downgrade) opens nothing
    $ctx.Version = '4.0.0'
    Assert-Equal 'hidden' (Update-VxRoadmapCycle).status 'Downgrade ändert nichts'
    # the stored state survives a restart (file of this mode)
    $ctx.HintsStore = $null
    Assert-Equal '4.3.0' (Get-VxRoadmapState).version 'Zustand liegt in hints-<Modus>.json'
}

Test-Case 'roadmap' 'Test-Version: nur im Testmodus über die Umgebungsvariable' {
    $ctx = New-RoadmapContext -Version '4.1.0'
    $old = [Environment]::GetEnvironmentVariable('VELOX_ROADMAP_VERSION')
    try {
        [Environment]::SetEnvironmentVariable('VELOX_ROADMAP_VERSION', '9.9.9')
        Assert-Equal '9.9.9' (Get-VxRoadmapVersion) 'Testmodus'
        $ctx.Simulate = $false; $ctx.Windows = $true
        Assert-Equal '4.1.0' (Get-VxRoadmapVersion) 'echter Windows-PC: Umgebungsvariable zählt nie'
    } finally { [Environment]::SetEnvironmentVariable('VELOX_ROADMAP_VERSION', $old) }
}

Test-Case 'roadmap' 'Ohne Scan wird nichts gebaut (der Plan wartet), nach dem Scan genau einmal; kein Befund = kein Schritt' {
    $ctx = New-RoadmapContext
    $dto = Get-VxRoadmapDto
    Assert-True ($dto.state.status -eq 'pending' -and -not $dto.state.offered -and @($dto.steps).Count -eq 0) 'vor dem Scan: wartet'
    $ctx.State.lastScan = $null
    $dto = (Set-VxRoadmapAction 'build')
    Assert-Equal 'pending' $dto.state.status 'build ohne Scan bleibt wartend'
    $null = Invoke-TestJob 'scan' ([pscustomobject]@{})
    Set-RoadmapRam $ctx 'on'
    # the scan was done: only what the findings say. This simulated PC has no games, no BIOS result, no doctor report
    $dto = Set-VxRoadmapAction 'build'
    $ids = Get-RoadmapStepIds $dto
    Assert-True ($ids -notcontains 'games' -and $ids -notcontains 'bios' -and $ids -notcontains 'doctor') ("keine erfundenen Schritte: " + ($ids -join ','))
    Assert-True ($ids -contains 'network') 'Netzwerk noch nie getestet = Schritt'
    $stored = (Get-VxRoadmapState).createdAt
    Start-Sleep -Milliseconds 1100
    $null = Set-VxRoadmapAction 'build'
    Assert-Equal $stored (Get-VxRoadmapState).createdAt 'zweites build baut nichts neu'
}

Test-Case 'roadmap' 'Schritte aus echten Befunden: Reihenfolge nach Wirkung, höchstens fünf, jeder mit Text aus den echten Werten' {
    $ctx = New-RoadmapContext -Scanned
    Set-RoadmapFindings $ctx
    $ctx.DoctorFixture = 'sick'
    $null = Invoke-TestJob 'doctor-scan' ([pscustomobject]@{})
    $dto = Set-VxRoadmapAction 'build'
    $ids = Get-RoadmapStepIds $dto
    Assert-True ($ids.Count -ge 3 -and $ids.Count -le 6) ("Schritte: " + ($ids -join ','))
    $w = @($dto.steps | ForEach-Object { [int]$_.weight })
    for ($i = 1; $i -lt $w.Count; $i++) { Assert-True ($w[$i] -le $w[$i - 1]) 'nach Wirkung sortiert' }
    $rec = Get-VxRecommendOpen
    if (@($rec.open).Count -ge 3) {
        Assert-True ($ids.IndexOf('package') -ge 0 -and $ids.IndexOf('package') -lt $ids.IndexOf('games')) 'das Paket kommt vor den Spielen (nach Fremd-Tweaks und Aufräumen, wenn es die gibt)'
        $p = Get-RoadmapStep $dto 'package'
        Assert-True ($p.text -match [string]@($rec.open).Count -and $p.text -match [regex]::Escape([string]$rec.name) -and $p.action -eq 'package') 'Paket: echte Zahl und echter Name'
    }
    $g = Get-RoadmapStep $dto 'games'
    Assert-True ($null -ne $g -and $g.text -match 'FiveM und Fortnite' -and $g.page -eq 'games') 'Spiele: die erkannten Namen'
    $b = Get-RoadmapStep $dto 'bios'
    Assert-True ($null -ne $b -and $b.title -match 'RAM-Profil \(XMP/EXPO\) und Resizable BAR' -and $b.page -eq 'bios' -and $b.text -match 'FiveM') 'BIOS: XMP und ReBAR, das Spiel, das es braucht'
    Assert-True ($ids.IndexOf('games') -lt $ids.IndexOf('bios')) 'feste Reihenfolge: Spiele-Boost vor BIOS (auch wenn ein Spiel das BIOS-Feature braucht)'
    foreach ($s in @($dto.steps)) {
        Assert-True ($s.state -eq 'todo' -and $s.cta -eq 'Jetzt machen' -and $s.title.Length -ge 8 -and $s.text.Length -ge 40 -and -not $s.ai) "Schritt $($s.id): Knopf, Texte, keine KI"
        Assert-True (($s.title + $s.text) -notmatch '(?i)\bKI\b') "Schritt $($s.id): behauptet keine KI"
    }
    Assert-True ($dto.state.offered -and $dto.state.status -eq 'open' -and $dto.title -eq 'Dein Plan' -and $dto.intro.Length -gt 20) 'Karte offen, "Dein Plan"'
    Assert-True ($dto.progress.total -eq $ids.Count -and $dto.progress.done -eq 0 -and $dto.progress.left -eq $ids.Count) 'Fortschritt'
    Assert-True (-not $dto.ai.used -and -not $dto.whatsNew) 'ohne Anbieter: keine KI-Angabe; Neuinstallation: keine Neu-Karte'
    Assert-Equal 'assistant' $dto.outro.page 'Schluss: Frag VELOX'
}

Test-Case 'roadmap' 'Die Kette: Fremd-Tweaks zurücksetzen, aufräumen, optimieren, Spiele, BIOS, Netzwerk – fest, höchstens sechs, jeder Schritt mit Befund' {
    $ctx = New-RoadmapContext -Scanned
    $ctx.State.foreignCount = 4
    $ctx.State.profile['tempMB'] = 2400
    Set-RoadmapFindings $ctx
    $dto = Set-VxRoadmapAction 'build'
    $ids = Get-RoadmapStepIds $dto
    Assert-Equal @('detweak', 'cleanup', 'package', 'games', 'bios', 'network') $ids 'die feste Reihenfolge'
    $d = Get-RoadmapStep $dto 'detweak'
    Assert-True ($d.page -eq 'detweak' -and $d.text -match '4 Einstellungen' -and $d.text -match 'in die Quere' -and $d.text -match 'rückgängig' -and $d.text -match 'nur bekannte Fremd-Tweaks') 'Schritt 1: echte Zahl, warum zuerst, ehrlich'
    $c = Get-RoadmapStep $dto 'cleanup'
    Assert-True ($c.page -eq 'cleanup' -and $c.text -match '2,3 GB' -and $c.text -match 'Vorschau') 'Schritt 2: echte Größe, Vorschau'
    $p = Get-RoadmapStep $dto 'package'
    Assert-True ($p.title -match 'optimieren' -and $p.action -eq 'package') 'Schritt 3: optimieren, öffnet die Paket-Vorschau'
    if ($null -ne (Get-VxPresetEntry 'maximum')) { Assert-True ($p.text -match 'Maximum') 'Desktop: Maximum wird genannt' }
    $ctx.State.profile['formFactor'] = 'laptop'
    Assert-True ((Get-RoadmapStep (Get-VxRoadmapDto) 'package').text -notmatch 'Maximum') 'Laptop: kein Maximum'
    # an RAM-profile finding of a sick doctor report only adds a step when something is really red, and it sits after the package
    $ctx.State.profile['formFactor'] = 'desktop'
    $ctx.DoctorFixture = 'sick'
    $null = Invoke-TestJob 'doctor-scan' ([pscustomobject]@{})
    $dto = Set-VxRoadmapAction 'restart'
    $ids = Get-RoadmapStepIds $dto
    Assert-True ($ids.Count -le 6 -and $ids.IndexOf('detweak') -eq 0 -and $ids.IndexOf('cleanup') -eq 1 -and $ids.IndexOf('package') -eq 2) ("mit Doktor-Befund bleibt der Anfang der Kette: " + ($ids -join ','))
    if ($ids -contains 'doctor') { Assert-True ($ids.IndexOf('doctor') -eq 3) 'der Doktor kommt nach dem Optimieren' }
}

Test-Case 'roadmap' 'Schritt 1 und 2 nur bei Befund: unbekannte oder keine Fremd-Tweaks, kleiner Temp-Ordner = kein Schritt; „Schon erledigt“ sagt es ehrlich' {
    $ctx = New-RoadmapContext -Scanned
    $ctx.State.foreignCount = $null
    $ctx.State.profile['tempMB'] = 120
    $dto = Set-VxRoadmapAction 'build'
    $ids = Get-RoadmapStepIds $dto
    Assert-True ($ids -notcontains 'detweak' -and $ids -notcontains 'cleanup') 'nie gescannt und wenig Temp: keine erfundenen Schritte'
    Assert-True (@($dto.already) -notcontains 'Keine Fremd-Tweaks gefunden.') 'unbekannt ist nicht "keine gefunden"'
    $ctx = New-RoadmapContext -Scanned
    $ctx.State.foreignCount = 0
    $dto = Set-VxRoadmapAction 'build'
    Assert-True ((Get-RoadmapStepIds $dto) -notcontains 'detweak' -and @($dto.already) -contains 'Keine Fremd-Tweaks gefunden.') '0 gefunden: Schritt 1 entfällt, "Schon erledigt: keine Fremd-Tweaks gefunden"'
}

Test-Case 'roadmap' 'Abhaken: Fremd-Tweaks zurückgesetzt (alle weg oder ein Reset-Lauf), Aufräumen gelaufen (Aufräumen-Seite oder Paket mit Aufräum-Teil) oder Temp-Ordner klein' {
    $ctx = New-RoadmapContext -Scanned
    $ctx.State.foreignCount = 5
    $ctx.State.profile['tempMB'] = 3000
    $dto = Set-VxRoadmapAction 'build'
    Assert-True ((Get-RoadmapStep $dto 'detweak').state -eq 'todo' -and (Get-RoadmapStep $dto 'cleanup').state -eq 'todo') 'beide offen'
    # a reset run later: some values may stay on purpose, the step still ticks
    Start-Sleep -Milliseconds 1100
    Update-VxHintsFromJob 'detweak' ([ordered]@{ reset = 3; failed = 0 })
    $dto = Get-VxRoadmapDto
    Assert-True ((Get-RoadmapStep $dto 'detweak').state -eq 'done' -and [string](Get-RoadmapStep $dto 'detweak').doneAt) 'Reset-Lauf = erledigt'
    # a clean-up that deleted nothing does not count; one that did does (also inside a package)
    Update-VxHintsFromJob 'run-action' ([ordered]@{ results = @([ordered]@{ id = 'x'; ok = $false }); freedBytes = 0 })
    Assert-Equal 'todo' (Get-RoadmapStep (Get-VxRoadmapDto) 'cleanup').state 'fehlgeschlagen zählt nicht'
    Start-Sleep -Milliseconds 1100
    Update-VxHintsFromJob 'plan-apply' ([ordered]@{ results = @(); actions = [ordered]@{ results = @([ordered]@{ id = 'cleanup.temp-user'; ok = $true }); freedBytes = 1000 } })
    Assert-Equal 'done' (Get-RoadmapStep (Get-VxRoadmapDto) 'cleanup').state 'Aufräum-Teil eines Pakets = erledigt'
    # other ways: no foreign tweaks left, a small temp folder after the next scan
    $ctx = New-RoadmapContext -Scanned
    $ctx.State.foreignCount = 5; $ctx.State.profile['tempMB'] = 3000
    $null = Set-VxRoadmapAction 'build'
    $ctx.State.foreignCount = 0; $ctx.State.profile['tempMB'] = 80
    $dto = Get-VxRoadmapDto
    Assert-True ((Get-RoadmapStep $dto 'detweak').state -eq 'done' -and (Get-RoadmapStep $dto 'cleanup').state -eq 'done') 'nichts Fremdes mehr und kleiner Temp-Ordner'
}

Test-Case 'roadmap' 'Was schon erledigt ist, wird kein Schritt: geboostete Spiele, sauberes BIOS, ein angewendetes Paket' {
    $ctx = New-RoadmapContext -Scanned
    Update-VxHintsFromJob 'games-detect' ([ordered]@{ games = @(@{ name = 'FiveM' }) })
    $ctx.Settings.games = @([ordered]@{ id = 'g1'; name = 'FiveM'; exe = 'FiveM.exe'; path = 'C:\FiveM\FiveM.exe'; source = 'fivem'; boost = @{ priority = $true; gpu = $false; fso = $false } })
    Update-VxHintsFromJob 'bios-scan' ([ordered]@{ summary = [ordered]@{ ok = 5; todo = 0; unknown = 0; total = 5 }; items = @() })
    $rec = Get-VxRecommendOpen
    foreach ($id in @($rec.open)) { $ctx.State.statuses[$id] = 'applied' }
    Add-VxPlanRun ([ordered]@{ runId = 'r1'; at = (Get-VxNowIso); source = 'setup'; label = 'Gaming'; undone = $false })
    $dto = Set-VxRoadmapAction 'build'
    $ids = Get-RoadmapStepIds $dto
    Assert-True ($ids -notcontains 'package' -and $ids -notcontains 'games' -and $ids -notcontains 'bios') ("nichts davon ist offen: " + ($ids -join ','))
    $line = (@($dto.already) -join ' | ')
    Assert-True ($line -match 'Gaming' -and $line -match 'geboostet' -and $line -match 'BIOS') ("Schon erledigt: " + $line)
}

Test-Case 'roadmap' 'Ein Schritt hakt sich selbst ab, wenn der Nutzer die Sache woanders erledigt (Paket, Spiel, BIOS, Doktor, Netzwerk)' {
    $ctx = New-RoadmapContext -Scanned
    Set-RoadmapFindings $ctx @('FiveM', 'Fortnite')
    $ctx.DoctorFixture = 'sick'
    $null = Invoke-TestJob 'doctor-scan' ([pscustomobject]@{})
    $dto = Set-VxRoadmapAction 'build'
    $ids = Get-RoadmapStepIds $dto
    $left = $ids.Count
    # games: one of two boosted is not enough, both are
    $ctx.Settings.games = @([ordered]@{ id = 'g1'; name = 'FiveM'; exe = 'FiveM.exe'; path = 'C:\FiveM\FiveM.exe'; source = 'fivem'; boost = @{ priority = $true } })
    $g = Get-RoadmapStep (Get-VxRoadmapDto) 'games'
    Assert-True ($g.state -eq 'todo' -and $g.text -match 'Fortnite' -and $g.text -notmatch 'FiveM') 'ein Spiel geboostet: der Rest bleibt, der Text nennt nur ihn'
    $ctx.Settings.games = @($ctx.Settings.games) + @([ordered]@{ id = 'g2'; name = 'Fortnite'; exe = 'FortniteClient.exe'; path = 'C:\Fortnite\FortniteClient.exe'; source = 'epic'; boost = @{ priority = $true } })
    $dto = Get-VxRoadmapDto
    Assert-True ((Get-RoadmapStep $dto 'games').state -eq 'done' -and [string](Get-RoadmapStep $dto 'games').doneAt) 'beide geboostet = erledigt (mit Zeitpunkt)'
    # bios: a new check without open points
    Update-VxHintsFromJob 'bios-scan' ([ordered]@{ summary = [ordered]@{ ok = 5; todo = 0; unknown = 0; total = 5 }; items = @() })
    Assert-Equal 'done' (Get-RoadmapStep (Get-VxRoadmapDto) 'bios').state 'BIOS nachgeprüft = erledigt'
    # package: everything of the package is on
    if ($ids -contains 'package') {
        foreach ($id in @((Get-VxRecommendOpen).open)) { $ctx.State.statuses[$id] = 'applied' }
        Assert-Equal 'done' (Get-RoadmapStep (Get-VxRoadmapDto) 'package').state 'Paket woanders angewendet = erledigt'
    }
    # doctor: the area is not bad any more
    if ($ids -contains 'doctor') {
        $ctx.DoctorFixture = 'healthy'
        $null = Invoke-TestJob 'doctor-scan' ([pscustomobject]@{})
        Assert-Equal 'done' (Get-RoadmapStep (Get-VxRoadmapDto) 'doctor').state 'Bereich wieder gut = erledigt'
    }
    # network: a test AFTER the plan was built counts, one from before does not
    Add-VxNetHistory ([ordered]@{ id = 'old'; at = (Get-Date).AddDays(-60).ToString('yyyy-MM-ddTHH:mm:ss'); verdict = [ordered]@{ key = 'good'; tone = 'good'; title = 'Gut' }; summary = @{} })
    Assert-Equal 'todo' (Get-RoadmapStep (Get-VxRoadmapDto) 'network').state 'alter Test zählt nicht'
    Start-Sleep -Milliseconds 1100
    Add-VxNetHistory ([ordered]@{ id = 'new'; at = (Get-VxNowIso); verdict = [ordered]@{ key = 'good'; tone = 'good'; title = 'Gut' }; summary = @{} })
    $dto = Get-VxRoadmapDto
    Assert-Equal 'done' (Get-RoadmapStep $dto 'network').state 'Netzwerk-Test gemacht = erledigt'
    Assert-True ($dto.progress.done -eq $dto.progress.total - $dto.progress.left -and $dto.progress.skipped -eq 0) 'Fortschritt stimmt'
}

Test-Case 'roadmap' 'Überspringen, Später, Nicht mehr zeigen, Schließen, Neu starten – und der Zustand bleibt' {
    $ctx = New-RoadmapContext -Scanned
    Set-RoadmapFindings $ctx
    $dto = Set-VxRoadmapAction 'build'
    Assert-Equal 'open' $dto.state.status 'offen'
    $dto = Set-VxRoadmapAction 'skip-step' 'games'
    Assert-Equal 'skipped' (Get-RoadmapStep $dto 'games').state 'Schritt übersprungen'
    Assert-True ($dto.progress.skipped -eq 1 -and $dto.progress.left -eq @($dto.steps).Count - 1) 'Fortschritt zählt Übersprungenes nicht als offen'
    $dto = Set-VxRoadmapAction 'unskip-step' 'games'
    Assert-Equal 'todo' (Get-RoadmapStep $dto 'games').state 'doch machen'
    $dto = Set-VxRoadmapAction 'later'
    Assert-True ($dto.state.status -eq 'later' -and $dto.state.offered) 'Später: kleine Leiste, weiterhin angeboten'
    $ctx.HintsStore = $null
    Assert-Equal 'later' (Get-VxRoadmapDto).state.status 'Später bleibt nach dem Neustart'
    $dto = Set-VxRoadmapAction 'open'
    Assert-Equal 'open' $dto.state.status 'wieder aufgeklappt'
    $dto = Set-VxRoadmapAction 'hide'
    Assert-True ($dto.state.status -eq 'hidden' -and -not $dto.state.offered -and $dto.state.neverShow) 'Nicht mehr zeigen'
    $dto = Set-VxRoadmapAction 'later'
    Assert-Equal 'hidden' $dto.state.status 'ein versteckter Plan wird nicht von selbst wieder sichtbar'
    $dto = Set-VxRoadmapAction 'restart'
    Assert-True ($dto.state.status -eq 'open' -and -not $dto.state.neverShow -and $dto.progress.done -eq 0) 'das "?" startet ihn neu (aus den heutigen Befunden)'
    $dto = Set-VxRoadmapAction 'close'
    Assert-True ($dto.state.status -eq 'done' -and -not $dto.state.offered) 'Schließen'
    Assert-Equal 'done' (Get-VxRoadmapDto).state.status 'keine Wiederholung nach dem Abschluss'
    $threw = $false; try { $null = Set-VxRoadmapAction 'quatsch' } catch { $threw = $true }
    Assert-True $threw 'unbekannte Aktion'
}

Test-Case 'roadmap' 'Fertig: sind alle Schritte erledigt oder übersprungen, schließt sich der Plan mit einem Abschluss, einmal' {
    $ctx = New-RoadmapContext -Scanned
    Update-VxHintsFromJob 'games-detect' ([ordered]@{ games = @(@{ name = 'FiveM' }) })
    $dto = Set-VxRoadmapAction 'build'
    foreach ($id in @(Get-RoadmapStepIds $dto)) { $dto = Set-VxRoadmapAction 'skip-step' $id }
    Assert-True ($dto.state.status -eq 'done' -and $dto.state.closing -and $null -ne $dto.closing -and $dto.closing.title -eq 'Alles klar') 'alles übersprungen: ruhiger Abschluss'
    $dto = Set-VxRoadmapAction 'close'
    Assert-True ($dto.state.status -eq 'done' -and -not $dto.state.closing -and $null -eq $dto.closing) 'geschlossen'
    # all really done
    $ctx = New-RoadmapContext -Scanned
    Update-VxHintsFromJob 'games-detect' ([ordered]@{ games = @(@{ name = 'FiveM' }) })
    $dto = Set-VxRoadmapAction 'build'
    foreach ($id in @(Get-RoadmapStepIds $dto)) { if ($id -ne 'games' -and $id -ne 'network') { $null = Set-VxRoadmapAction 'skip-step' $id } }
    $ctx.Settings.games = @([ordered]@{ id = 'g1'; name = 'FiveM'; exe = 'FiveM.exe'; path = 'C:\FiveM\FiveM.exe'; source = 'fivem'; boost = @{ priority = $true } })
    Add-VxNetHistory ([ordered]@{ id = 'x'; at = (Get-Date).AddSeconds(5).ToString('yyyy-MM-ddTHH:mm:ss'); verdict = [ordered]@{ key = 'good'; tone = 'good'; title = 'Gut' }; summary = @{} })
    $dto = Get-VxRoadmapDto
    Assert-True ($dto.state.status -eq 'done' -and $dto.closing.title -eq 'Geschafft') 'wirklich erledigt: Geschafft'
    # the closing card lives only in this run of VELOX: after a restart it is gone and the plan does not come back
    $ctx.RoadmapJustCompleted = $false
    Assert-True ($null -eq (Get-VxRoadmapDto).closing -and -not (Get-VxRoadmapDto).state.offered) 'nach dem Neustart weg'
}

Test-Case 'roadmap' '"Hier zuerst" und der Plan doppeln sich nicht: was ein offener Schritt sagt, ist abgedeckt; ohne Plan wie bisher' {
    $ctx = New-RoadmapContext -Scanned
    Update-VxHintsFromJob 'games-detect' ([ordered]@{ games = @(@{ name = 'GTA V' }) })
    Update-VxHintsFromJob 'games-detect' ([ordered]@{ games = @(@{ name = 'GTA V' }, @{ name = 'FiveM' }) })
    $ctx.State.needs.reboot = $true
    $before = Get-VxHintsDto
    Assert-True (@($before.hints | Where-Object { $_.id -eq 'games.new' }).Count -eq 1 -and $before.first.id -eq 'restart') 'vor dem Plan: Neustart zuerst'
    $dto = Set-VxRoadmapAction 'build'
    Assert-Equal 'open' $dto.state.status 'Plan offen'
    $h = Get-VxHintsDto
    $games = @($h.hints | Where-Object { $_.id -eq 'games.new' })[0]
    Assert-True ($null -ne $games -and $games.covered) 'Spiel-Hinweis ist vom Schritt abgedeckt'
    Assert-True ($h.areas.games.dot) 'der Punkt am Menü bleibt (er zeigt auf eine Seite, nicht auf eine Karte)'
    Assert-Equal 'restart' $h.first.id 'der Neustart gehört nicht in den Plan und bleibt oben'
    $ctx.State.needs.reboot = $false
    Assert-True ($null -eq (Get-VxHintsDto).first -or -not (Get-VxHintsDto).first.covered) '"Hier zuerst" zeigt nie einen abgedeckten Hinweis'
    $null = Set-VxRoadmapAction 'hide'
    $h = Get-VxHintsDto
    $games = @($h.hints | Where-Object { $_.id -eq 'games.new' })[0]
    Assert-True (-not $games.covered -and -not $h.first.covered) 'ohne Plan wieder wie bisher: nichts ist abgedeckt'
}

Test-Case 'roadmap' '"Neu in 4.1": nur beim Update, nur Punkte, deren Funktion es gibt, einmalig wegklickbar' {
    $ctx = New-RoadmapContext -Version '4.1.0' -SetupDone $true -Scanned
    $ctx.Settings.setup.version = '4.0.0'
    $null = Update-VxRoadmapCycle
    $null = Set-VxRoadmapAction 'build'
    $dto = Get-VxRoadmapDto
    Assert-True ($dto.state.kind -eq 'update' -and $null -ne $dto.whatsNew -and $dto.whatsNew.title -eq 'Neu in 4.1') 'Update: Neu-Karte'
    $n = @($dto.whatsNew.items).Count
    Assert-True ($n -ge 3 -and $n -le 4) "3-4 Punkte ($n)"
    $jobsHave = (Get-VxJobTypes) -contains 'bios-plan'
    Assert-Equal $jobsHave (@($dto.whatsNew.items | Where-Object { $_.id -eq 'bios' }).Count -eq 1) 'BIOS-Punkt nur wenn es den BIOS-Plan gibt (Feature-Erkennung)'
    $hasMax = ($null -ne (Get-VxPresetEntry 'maximum'))
    Assert-Equal $hasMax (@($dto.whatsNew.items | Where-Object { $_.id -eq 'maximum' }).Count -eq 1) 'Maximum-Punkt nur wenn es das Paket gibt'
    $dto = Set-VxRoadmapAction 'dismiss-new'
    Assert-True ($null -eq $dto.whatsNew) 'wegklicken: weg'
    $ctx.HintsStore = $null
    Assert-True ($null -eq (Get-VxRoadmapDto).whatsNew) 'bleibt weg'
    # fresh install: never
    $ctx = New-RoadmapContext -Version '4.1.0' -SetupDone $false -Scanned
    $null = Set-VxRoadmapAction 'build'
    Assert-True ($null -eq (Get-VxRoadmapDto).whatsNew) 'Neuinstallation: keine Neu-Karte'
    # the release does not belong to this version yet
    $ctx = New-RoadmapContext -Version '4.0.0' -SetupDone $true -Scanned
    $null = Set-VxRoadmapAction 'build'
    Assert-True ($null -eq (Get-VxRoadmapDto).whatsNew) 'Version 4.0.0: noch nichts Neues'
    # the user already had 4.1: nothing to tell
    $ctx = New-RoadmapContext -Version '4.1.5' -SetupDone $true -Scanned
    $ctx.Settings.setup.version = '4.1.0'
    $null = Set-VxRoadmapAction 'build'
    Assert-True ($null -eq (Get-VxRoadmapDto).whatsNew) 'von 4.1.0 auf 4.1.5: 4.1 ist nicht neu'
}

Test-Case 'roadmap' 'KI-Formulierung: nur Umformulieren; ungültige Antworten werden verworfen; ohne Anbieter und bei Fehlern behauptet nichts KI' {
    $ctx = New-RoadmapContext -Scanned
    Set-RoadmapFindings $ctx
    $dto = Set-VxRoadmapAction 'build'
    $ids = Get-RoadmapStepIds $dto
    Assert-True ($dto.wording.needed -and @($dto.wording.steps).Count -eq $ids.Count) 'es gibt etwas zu formulieren'
    $threw = $false; try { $null = Invoke-VxRoadmapWordsJob ([pscustomobject]@{ provider = 'offline' }) } catch { $threw = $true }
    Assert-True $threw 'die Smart-Analyse formuliert nichts (kein Anbieter)'
    $threw = $false; try { $null = Invoke-VxRoadmapWordsJob ([pscustomobject]@{ provider = 'groq' }) } catch { $threw = $true }
    Assert-True $threw 'ohne Key kein Aufruf'
    Set-VxGroqKey 'gsk_abcdefghijklmnopqrstuvwxyz0123456789'
    $orig = ${function:Invoke-VxAiStructured}
    $script:RoadmapAiAnswer = $null; $script:RoadmapAiCalls = New-Object System.Collections.ArrayList
    try {
        ${function:global:Invoke-VxAiStructured} = { param($Provider, $System, $Digest, $Compact, $User, $Schema, $SchemaName, $MaxTokens, $Effort, $Step) [void]$script:RoadmapAiCalls.Add(@{ system = $System; user = $User; schema = $Schema }); if ($script:RoadmapAiAnswer -is [string]) { throw $script:RoadmapAiAnswer }; return @{ parsed = $script:RoadmapAiAnswer; provider = $Provider; model = 'modell-x'; usage = @{} } }
        # an answer that invents numbers, promises percentages or uses markdown is thrown away piece by piece
        $good = @{ intro = 'Schön, dass du da bist – so kommst du am schnellsten zu einem schnelleren PC.'; steps = @(@($dto.steps | ForEach-Object { @{ id = $_.id; text = ('Das lohnt sich bei deinem PC, weil VELOX es für dich geprüft hat: ' + $_.id + '.') } })) }
        $good.steps[0].text = 'Das bringt dir 40 % mehr FPS und ist garantiert.'
        if ($good.steps.Count -gt 1) { $good.steps[1].text = '**Wichtig:** mach das jetzt, es dauert nicht lange.' }
        $good.steps += @{ id = 'erfunden'; text = 'Kauf dir bitte eine neue Grafikkarte, das hilft am meisten.' }
        $script:RoadmapAiAnswer = $good
        $r = Invoke-VxRoadmapWordsJob ([pscustomobject]@{ provider = 'groq' })
        Assert-True ($r.ok -and $r.used) 'Antwort mit brauchbaren Teilen zählt'
        $w = (Get-VxRoadmapState).words
        Assert-True (-not $w.steps.ContainsKey($ids[0]) -and ($ids.Count -lt 2 -or -not $w.steps.ContainsKey($ids[1])) -and -not $w.steps.ContainsKey('erfunden')) 'erfundene Zahlen, Prozente, Markdown und unbekannte Schritte fliegen raus'
        $call = $script:RoadmapAiCalls[0]
        Assert-True ($call.system -match 'ONLY rephrase' -and $call.user -match 'ruleText' -and $call.user -notmatch '(?i)computerName|userName') 'Auftrag: nur umformulieren; keine Namen im Pass'
        $dto2 = Get-VxRoadmapDto
        if ($ids.Count -gt 2) {
            $third = Get-RoadmapStep $dto2 $ids[2]
            Assert-True ($third.ai -and $third.text -match 'VELOX es für dich geprüft' -and $dto2.ai.used -and $dto2.ai.providerName -eq 'Groq' -and $dto2.ai.model -eq 'modell-x') 'brauchbarer Schritt zeigt den KI-Text und sagt, wer ihn formuliert hat'
            Assert-Equal (Get-RoadmapStep $dto 'network').title (Get-RoadmapStep $dto2 'network').title 'Titel, Reihenfolge und Schritte bleiben die der Regeln'
        }
        Assert-True (Compare-Object $ids (Get-RoadmapStepIds $dto2) -SyncWindow 0 | Measure-Object | ForEach-Object { $_.Count -eq 0 }) 'dieselben Schritte in derselben Reihenfolge'
        Assert-True (-not $dto2.wording.needed -or $dto2.wording.steps.Count -lt $ids.Count) 'die brauchbar formulierten Schritte werden nicht noch einmal angefragt'
        # a finding changes -> the wording of that step is stale and the rule text is back (no old claim about a changed PC)
        $ctx.Settings.games = @([ordered]@{ id = 'g1'; name = 'FiveM'; exe = 'FiveM.exe'; path = 'C:\FiveM\FiveM.exe'; source = 'fivem'; boost = @{ priority = $true } })
        $g = Get-RoadmapStep (Get-VxRoadmapDto) 'games'
        Assert-True (-not $g.ai) 'geänderter Befund: wieder der Regeltext'
        # an error: no retry loop, no claim
        $ctx = New-RoadmapContext -Scanned
        Set-VxGroqKey 'gsk_abcdefghijklmnopqrstuvwxyz0123456789'
        Set-RoadmapFindings $ctx
        $dto = Set-VxRoadmapAction 'build'
        $script:RoadmapAiAnswer = 'Groq ist gerade nicht erreichbar.'
        $r = Invoke-VxRoadmapWordsJob ([pscustomobject]@{ provider = 'groq' })
        Assert-True (-not $r.ok -and -not $r.used -and $r.reason -match 'nicht erreichbar') 'Fehler wird gemeldet, bricht nichts ab'
        $dto = Get-VxRoadmapDto
        Assert-True (-not $dto.ai.used -and -not $dto.wording.needed -and @($dto.steps | Where-Object { $_.ai }).Count -eq 0) 'danach: Regeltexte, keine KI-Angabe, keine Endlosschleife'
        # an answer without anything usable is an error too
        $ctx = New-RoadmapContext -Scanned
        Set-VxGroqKey 'gsk_abcdefghijklmnopqrstuvwxyz0123456789'
        Set-RoadmapFindings $ctx
        $dto = Set-VxRoadmapAction 'build'
        $script:RoadmapAiAnswer = @{ intro = ''; steps = @() }
        $r = Invoke-VxRoadmapWordsJob ([pscustomobject]@{ provider = 'groq' })
        Assert-True (-not $r.ok -and -not (Get-VxRoadmapDto).ai.used) 'leere Antwort = Regeltexte'
    } finally { ${function:global:Invoke-VxAiStructured} = $orig }
}

Test-Case 'roadmap' 'Der Job roadmap-words läuft im Job-Körper (kein Plan, kein Anbieter = sauberer Fehler, nie ein Absturz der App)' {
    $ctx = New-RoadmapContext -Scanned
    Assert-True ((Get-VxJobTypes) -contains 'roadmap-words') 'Job-Typ bekannt'
    $j = Invoke-TestJob 'roadmap-words' ([pscustomobject]@{ provider = 'offline' })
    Assert-Equal 'error' $j.status 'ohne Anbieter: Fehler, kein Ergebnis'
    Set-VxGroqKey 'gsk_abcdefghijklmnopqrstuvwxyz0123456789'
    $j = Invoke-TestJob 'roadmap-words' ([pscustomobject]@{ provider = 'groq' })
    Assert-True ($j.status -eq 'done' -and -not $j.result.ok -and $j.result.reason -match 'keinen offenen Plan') 'noch kein Plan: nichts zu formulieren'
}

Test-Case 'roadmap' 'HTTP: GET /api/roadmap, POST action (+ id), 400 bei falscher Aktion, 405 bei falscher Methode' {
    $ctx = New-RoadmapContext -Scanned
    Update-VxHintsFromJob 'games-detect' ([ordered]@{ games = @(@{ name = 'FiveM' }) })
    $sent = New-Object System.Collections.ArrayList
    $origJson = ${function:Send-VxJson}; $origErr = ${function:Send-VxError}; $origBody = ${function:Read-VxBody}
    try {
        ${function:global:Send-VxJson} = { param($Context, [int]$Status, $Object) [void]$sent.Add(@{ status = $Status; body = $Object }) }
        ${function:global:Send-VxError} = { param($Context, [int]$Status, [string]$Message) [void]$sent.Add(@{ status = $Status; error = $Message }) }
        ${function:global:Read-VxBody} = { param($Request) return $script:RoadmapBody }
        $fake = [pscustomobject]@{ Request = $null }
        Assert-True (Invoke-VxRoadmapApi $fake 'GET' '/api/roadmap') 'GET'
        Assert-True ($sent[0].status -eq 200 -and $sent[0].body.state.status -eq 'pending') 'noch nicht gebaut'
        $script:RoadmapBody = [pscustomobject]@{ action = 'build' }
        $null = Invoke-VxRoadmapApi $fake 'POST' '/api/roadmap'
        Assert-True ($sent[1].status -eq 200 -and $sent[1].body.state.status -eq 'open' -and @($sent[1].body.steps).Count -ge 1) 'POST build'
        $script:RoadmapBody = [pscustomobject]@{ action = 'skip-step'; id = 'games' }
        $null = Invoke-VxRoadmapApi $fake 'POST' '/api/roadmap'
        Assert-Equal 'skipped' (Get-RoadmapStep $sent[2].body 'games').state 'POST skip-step mit id'
        $script:RoadmapBody = [pscustomobject]@{ action = 'quatsch' }
        $null = Invoke-VxRoadmapApi $fake 'POST' '/api/roadmap'
        Assert-Equal 400 $sent[3].status 'falsche Aktion = 400'
        $null = Invoke-VxRoadmapApi $fake 'DELETE' '/api/roadmap'
        Assert-Equal 405 $sent[4].status 'falsche Methode = 405'
        Assert-True (-not (Invoke-VxRoadmapApi $fake 'GET' '/api/anderes')) 'fremder Pfad bleibt liegen'
    } finally {
        ${function:global:Send-VxJson} = $origJson; ${function:global:Send-VxError} = $origErr; ${function:global:Read-VxBody} = $origBody
    }
}

Test-Case 'roadmap' 'Einbau: Server-Route, Register (Modul, Job, Route), keine Tour-Reste, Doku' {
    $srv = [IO.File]::ReadAllText((Join-Path (Join-Path $AppRoot 'core') 'Server.ps1'), [Text.Encoding]::UTF8)
    Assert-True ($srv -match "'/api/roadmap'" -and $srv -match 'Invoke-VxRoadmapApi') 'Server-Route'
    $r = Get-VxRegister
    $c = @($r.capabilities | Where-Object { $_.id -eq 'app.hints' })
    Assert-True ($c.Count -eq 1 -and @($c[0].modules) -contains 'Roadmap' -and @($c[0].routes) -contains '/api/roadmap' -and @($c[0].jobs) -contains 'roadmap-words') 'Register: app.hints trägt Dein Plan'
    Assert-True (-not [IO.Directory]::Exists((Join-Path (Join-Path $AppRoot 'data') 'tour')) -and -not [IO.File]::Exists((Join-Path (Join-Path $AppRoot 'ui') 'js\tour.js'))) 'die alte Tour ist ausgebaut (Daten und Code)'
    $f = Join-Path (Join-Path $AppRoot 'docs') 'V4-SPEED-HINTS.md'
    $t = [IO.File]::ReadAllText($f, [Text.Encoding]::UTF8)
    foreach ($w in @('/api/roadmap', 'roadmap-words', 'Dein Plan', 'covered', 'whatsNew')) { Assert-True ($t -match [regex]::Escape($w)) "Doku nennt $w" }
}
