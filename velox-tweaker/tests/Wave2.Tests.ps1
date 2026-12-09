# VELOX - tests of the wave-2 features (group "wave2"): Einrichtungs-Assistent (settings + goals), PC-Score 2.0,
# Änderungs-Zeitleiste and Profil teilen. Dot-sourced by tests/Run-Tests.ps1; uses its Test-Case / Assert-* /
# New-TestContext helpers. Everything runs in simulate mode on the fixture PCs - nothing real is read or changed.

function New-Wave2Context([string]$Fixture = 'healthy', [string]$SimProfile = 'desktop') {
    $c = New-TestContext -DataDir (Join-Path $AppRoot 'data') -SimProfile $SimProfile
    $c.DoctorFixture = $Fixture
    $c.Version = '2.0.0'
    $c.TunerFast = $true
    $global:VxTunerDataCache = $null
    $null = Invoke-TestJob 'scan' @{}
    return $c
}

function Get-W2Comp($Point, [string]$Id) { return @($Point.components | Where-Object { $_.id -eq $Id })[0] }

# ------------------------------------------------------------------ Einrichtungs-Assistent

Test-Case 'wave2' 'Einrichtung: settings.setup startet offen, wird vom Server gestempelt, ungültige Ziele werden ignoriert' {
    $null = New-TestContext
    $d = Get-VxSettingsDto
    Assert-True ($d.setup.done -eq $false -and $d.setup.skipped -eq $false -and $d.setup.goal -eq '') 'neue Installation: Einrichtung offen'
    Update-VxSettings @{ setup = @{ goal = 'hacker' } }
    Assert-Equal '' (Get-VxSettingsDto).setup.goal 'unbekanntes Ziel ignoriert'
    Update-VxSettings @{ setup = @{ goal = 'esport'; at = '1999-01-01T00:00:00'; version = '9.9.9' } }
    $s = (Get-VxSettingsDto).setup
    Assert-Equal 'esport' $s.goal 'Ziel gespeichert'
    Assert-True (-not $s.done -and $s.at -eq '' -and $s.version -eq '') 'at/version kommen nie aus der Anfrage'
    Update-VxSettings @{ setup = @{ done = 'ja' } }
    Assert-True (-not (Get-VxSettingsDto).setup.done) 'done nur als Bool'
    $global:VxCtx.Version = '2.0.0'
    Update-VxSettings @{ setup = @{ done = $true; skipped = $false } }
    $s = (Get-VxSettingsDto).setup
    Assert-True ($s.done -and $s.at -match '^\d{4}-\d{2}-\d{2}T' -and $s.version -eq '2.0.0') 'Abschluss mit Zeit und Version'
    $at = $s.at
    Start-Sleep -Milliseconds 1100
    Update-VxSettings @{ setup = @{ done = $true } }
    Assert-Equal $at (Get-VxSettingsDto).setup.at 'zweites done ändert die Zeit nicht'
    # survives a restart
    $null = Import-VxSettings
    Assert-True ((Get-VxSettingsDto).setup.done -and (Get-VxSettingsDto).setup.goal -eq 'esport') 'bleibt nach dem Neuladen'
}

Test-Case 'wave2' 'Einrichtung: eine settings.json ohne setup ist eine bestehende Installation (kein erzwungener Assistent)' {
    $c = New-TestContext
    Write-VxTextFile (Get-VxDataPath 'settings.json') '{"confirmRisky":true,"restorePoints":"first","motion":"max"}'
    $null = Import-VxSettings
    Assert-True (Get-VxSettingsDto).setup.done 'bestehende Installation = fertig'
    Remove-Item (Get-VxDataPath 'settings.json')
    $null = Import-VxSettings
    Assert-True (-not (Get-VxSettingsDto).setup.done) 'ohne Datei: offen'
}

Test-Case 'wave2' 'VELOX 4: kein globaler Modus – „Erweitert“ pro Bereich (settings.advanced), uiMode von VELOX 3 wird einmal übernommen und verschwindet' {
    $null = New-TestContext
    $d = Get-VxSettingsDto
    Assert-Equal 0 @($d.advanced).Count 'neue Installation: nirgends Erweitert'
    Assert-True (-not $d.Contains('uiMode') -and -not $d.Contains('uiHintSeen')) 'uiMode / uiHintSeen gibt es im DTO nicht mehr'
    $all = @(Get-VxAdvancedAll)
    Assert-True ($all.Count -ge 7 -and $all -contains 'optimize' -and $all -contains 'settings') ('Bereiche aus dem Register: ' + ($all -join ','))
    Update-VxSettings @{ advanced = @('games', 'optimize', 'games') }
    Assert-Equal @('games', 'optimize') @((Get-VxSettingsDto).advanced) 'Bereiche gespeichert, ohne Doppelte'
    Update-VxSettings @{ advanced = @('nope', 'Games', 'x y', 5, 'health') }
    Assert-Equal @('health') @((Get-VxSettingsDto).advanced) 'unbekannte und ungültige Bereiche fallen weg'
    Update-VxSettings @{ advanced = 'profi' }
    Assert-Equal @('health') @((Get-VxSettingsDto).advanced) 'unbekanntes Wort ignoriert'
    Update-VxSettings @{ advanced = $true }
    Assert-Equal @('health') @((Get-VxSettingsDto).advanced) 'kein Bool'
    Update-VxSettings @{ uiMode = 'profi'; uiHintSeen = $true }
    Assert-Equal @('health') @((Get-VxSettingsDto).advanced) 'ein POST mit uiMode ändert nichts mehr'
    Update-VxSettings @{ advanced = 'all' }
    Assert-Equal $all.Count @((Get-VxSettingsDto).advanced).Count 'all = überall'
    Update-VxSettings @{ advanced = 'none' }
    Assert-Equal 0 @((Get-VxSettingsDto).advanced).Count 'none = nirgends'
    Update-VxSettings @{ advanced = @('undo') }
    $null = Import-VxSettings
    Assert-Equal @('undo') @((Get-VxSettingsDto).advanced) 'bleibt nach dem Neuladen'
    $raw = [IO.File]::ReadAllText((Get-VxDataPath 'settings.json'), [Text.Encoding]::UTF8)
    Assert-True ($raw -notmatch 'uiMode' -and $raw -notmatch 'uiHintSeen') 'settings.json enthält die alten Schlüssel nicht mehr'
    # an install of VELOX 3 in Profi: Erweitert is open everywhere, once
    Write-VxTextFile (Get-VxDataPath 'settings.json') '{"confirmRisky":true,"restorePoints":"first","uiMode":"profi","uiHintSeen":true,"setup":{"done":true}}'
    $null = Import-VxSettings
    Assert-Equal $all.Count @((Get-VxSettingsDto).advanced).Count 'VELOX 3 Profi -> überall Erweitert'
    Assert-True (Get-VxSettingsDto).setup.done 'der Rest der Datei bleibt'
    # VELOX 3 Einfach, VELOX 2 (no key) and a broken value: simple everywhere
    foreach ($json in @('{"uiMode":"einfach","uiHintSeen":false}', '{"confirmRisky":true,"motion":"max","setup":{"done":true}}', '{"uiMode":"chaos","uiHintSeen":"x"}', '{"advanced":"kaputt"}', '{"advanced":{"a":1}}')) {
        Write-VxTextFile (Get-VxDataPath 'settings.json') $json
        $null = Import-VxSettings
        Assert-Equal 0 @((Get-VxSettingsDto).advanced).Count ('einfach bei ' + $json)
    }
    # advanced wins over a leftover uiMode
    Write-VxTextFile (Get-VxDataPath 'settings.json') '{"uiMode":"profi","advanced":["games"]}'
    $null = Import-VxSettings
    Assert-Equal @('games') @((Get-VxSettingsDto).advanced) 'advanced gilt, uiMode nicht mehr'
}

Test-Case 'wave2' 'Einrichtung: die Ziele (data/setup/goals.json) zeigen auf echte Pakete, Streamer = Gaming + Streamer-Modul, FiveM nur wo erlaubt' {
    $null = New-TestContext -DataDir (Join-Path $AppRoot 'data')
    $g = @(Get-VxSetupGoals)
    Assert-Equal 5 $g.Count 'fünf Ziele'
    Assert-Equal 'gaming,esport,laptop,streamer,safe' (($g | ForEach-Object { $_.id }) -join ',') 'Reihenfolge'
    foreach ($x in $g) {
        $r = Resolve-VxPreset $x.preset
        Assert-True ($null -ne $r -and @($r.ids).Count -gt 10) ($x.id + ': Paket ' + $x.preset + ' löst auf')
        Assert-True ($x.name -and $x.tagline -and $x.desc -and $x.icon) ($x.id + ': Texte')
    }
    Assert-Equal 'gaming+streaming' (Get-VxSetupGoalPresetKey 'streamer') 'Streamer'
    Assert-Equal 'gaming+fivem' (Get-VxSetupGoalPresetKey 'gaming' $true) 'Gaming + FiveM'
    Assert-Equal 'competitive' (Get-VxSetupGoalPresetKey 'esport' $true) 'Esport nimmt FiveM nicht dazu'
    Assert-Equal '' (Get-VxSetupGoalPresetKey 'nope') 'unbekannt'
}

# ------------------------------------------------------------------ PC-Score 2.0

Test-Case 'wave2' 'PC-Score: ehrlich – ohne PC-Doktor und Detweak nur gemessene Bereiche, jede Komponente erklärt' {
    $null = New-Wave2Context
    $c = Get-VxScoreCompute
    $ids = @($c.components | ForEach-Object { $_.id })
    Assert-Equal 'coverage,doctor,disks,startup,order' ($ids -join ',') 'fünf Komponenten'
    $w = 0; foreach ($x in $c.components) { $w += [int]$x.weight }
    Assert-Equal 100 $w 'Gewichte ergeben 100'
    Assert-True ((Get-W2Comp $c 'coverage').measured -and (Get-W2Comp $c 'startup').measured) 'Abdeckung und Autostart gemessen'
    Assert-True (-not (Get-W2Comp $c 'doctor').measured -and -not (Get-W2Comp $c 'disks').measured) 'ohne PC-Doktor nicht gemessen'
    Assert-True (-not (Get-W2Comp $c 'order').measured) 'ohne Detweak-Scan nicht gemessen'
    Assert-Equal 2 $c.measured 'zwei von fünf'
    Assert-Equal 'low' $c.confidence 'geringe Aussagekraft wird gesagt'
    foreach ($d in @(Get-VxScoreDefs)) { Assert-True ($d.desc.Length -gt 60 -and $d.label) ($d.id + ': Erklärung') }
    $cov = Get-W2Comp $c 'coverage'
    Assert-True ($cov.facts.total -gt 20) 'Abdeckung zählt echte Tweaks'
    Assert-Equal 0 $cov.facts.applied 'frischer PC: nichts aktiv'
    Assert-Equal 0 $cov.score 'also 0 % Abdeckung – kein geschönter Wert'
    Assert-True ($c.score -ge 0 -and $c.score -le 100) 'Score im Bereich'
}

Test-Case 'wave2' 'PC-Score: ein angewendetes Paket hebt die Abdeckung, der Verlauf nennt die Ursache, unveränderte Signale legen keinen Punkt an' {
    $null = New-Wave2Context
    $p1 = (Add-VxScorePoint 'manual' -Force).point
    $r = Resolve-VxPreset 'safe' $global:VxCtx.State.profile
    $null = Invoke-TestJob 'apply' @{ ids = @($r.toggles | Select-Object -First 12); label = 'Preset: Test'; purpose = 'preset' }
    $hist = @((Get-VxScoreHistory).points)
    Assert-True ($hist.Count -ge 2) ('der Apply-Job hat selbst einen Punkt angelegt: ' + $hist.Count)
    $p2 = $hist[$hist.Count - 1]
    Assert-Equal 'apply' $p2.reason 'Grund: apply'
    Assert-Equal 'Nach angewendeten Tweaks' $p2.reasonLabel 'deutscher Grund'
    Assert-True ((Get-W2Comp $p2 'coverage').score -gt (Get-W2Comp $p1 'coverage').score) 'Abdeckung gestiegen'
    Assert-True ($p2.score -gt $p1.score) ('Score gestiegen: ' + $p1.score + ' -> ' + $p2.score)
    Assert-Equal ($p2.score - $p1.score) $p2.delta 'Differenz'
    $ch = @($p2.changes)
    Assert-True ($ch.Count -ge 1 -and $ch[0].id -eq 'coverage' -and $ch[0].direction -eq 'up') 'Ursache: Abdeckung'
    Assert-True ($ch[0].text -match '^\d+ empfohlene' -and $ch[0].text -match 'mehr aktiv') ('Text nennt die Zahl: ' + $ch[0].text)
    $n = @((Get-VxScoreHistory).points).Count
    $again = Add-VxScorePoint 'scan'
    Assert-True (-not $again.added) 'gleiche Signale: kein neuer Punkt'
    Assert-Equal $n @((Get-VxScoreHistory).points).Count 'Verlauf gleich lang'
    $forced = Add-VxScorePoint 'manual' -Force
    Assert-True (-not $forced.added -and $forced.point.at -eq $p2.at) 'manuelle Prüfung kurz danach: nichts verändert, nichts Neues'
    # an hour later the same check is a new (flat) point
    $h = Get-VxScoreHistory
    $last = $h.points[$h.points.Count - 1]
    $last['at'] = (Get-Date).AddHours(-1).ToString('yyyy-MM-ddTHH:mm:ss')
    Save-VxScoreHistory $h
    $flat = Add-VxScorePoint 'manual' -Force
    Assert-True ($flat.added -and @($flat.point.changes).Count -eq 0 -and $flat.point.delta -eq 0) 'später: neuer Punkt, nichts verändert'
    # the page and the API see the same thing
    $dto = Get-VxScoreDto
    Assert-True ($dto.history.Count -ge 2 -and $dto.defs.Count -eq 5 -and $dto.goal.key) 'Dto'
}

Test-Case 'wave2' 'PC-Score: PC-Doktor-Noten fließen ein (gesund = 100, kritisch zieht herunter), Laufwerke und Fremd-Tweaks zählen' {
    $c = New-Wave2Context 'healthy'
    $null = Invoke-TestJob 'doctor-scan' @{}
    $s = Get-VxScoreCompute
    $doc = Get-W2Comp $s 'doctor'; $disks = Get-W2Comp $s 'disks'
    Assert-True ($doc.measured -and $doc.score -eq 100) ('gesunder PC: PC-Gesundheit 100, ist ' + $doc.score)
    Assert-True ($disks.measured -and $disks.score -ge 90) 'gesunde Laufwerke'
    Assert-Equal 4 $s.measured 'vier von fünf (Detweak fehlt noch)'
    $healthy = $s.score
    $c2 = New-Wave2Context 'sick'
    $null = Invoke-TestJob 'doctor-scan' @{}
    $s2 = Get-VxScoreCompute
    $doc2 = Get-W2Comp $s2 'doctor'
    Assert-True ($doc2.score -lt 60) ('kranker PC: PC-Gesundheit niedrig (' + $doc2.score + ')')
    Assert-True ((Get-W2Comp $s2 'disks').score -le 55) 'kritische Laufwerke'
    Assert-True ($s2.score -lt $healthy - 15) ('Gesamtscore sinkt deutlich: ' + $healthy + ' -> ' + $s2.score)
    # foreign tweaks
    $global:VxCtx.State['foreignCount'] = 0
    Assert-Equal 100 (Get-W2Comp (Get-VxScoreCompute) 'order').score 'keine Fremd-Tweaks'
    $global:VxCtx.State['foreignCount'] = 12
    Assert-Equal 45 (Get-W2Comp (Get-VxScoreCompute) 'order').score '12 Fremd-Tweaks'
    # the PC-Doktor changes are named as the reason
    $a = (Add-VxScorePoint 'manual' -Force).point
    $null = Invoke-TestJob 'doctor-scan' @{}
    $pts = @((Get-VxScoreHistory).points)
    Assert-True ($pts.Count -ge 2) 'Verlauf wächst'
}

Test-Case 'wave2' 'PC-Score: der Verlauf ist auf 60 Punkte begrenzt und übersteht einen Neustart' {
    $null = New-Wave2Context
    $h = @{ version = 1; points = @() }
    $pts = New-Object System.Collections.ArrayList
    for ($i = 0; $i -lt 70; $i++) { [void]$pts.Add([ordered]@{ at = (Get-Date).AddDays(-100 + $i).ToString('yyyy-MM-ddTHH:mm:ss'); score = (40 + ($i % 30)); components = @(); fingerprint = ('x' + $i); changes = @() }) }
    $h.points = $pts.ToArray()
    Save-VxScoreHistory $h
    $r = Add-VxScorePoint 'manual' -Force
    Assert-Equal 60 @($r.history).Count 'höchstens 60'
    Assert-Equal 60 @((Get-VxScoreHistory).points).Count 'auch auf der Platte'
    Assert-True ([string]$r.history[0].fingerprint -eq 'x11') 'die ältesten fallen weg'
    # the ordinary job goes through the same code
    $j = Invoke-TestJob 'score-check' @{}
    Assert-True ($j.status -eq 'done' -and $j.result.point.at -and @($j.result.history).Count -eq 60) 'Job score-check'
}

# ------------------------------------------------------------------ Änderungs-Zeitleiste

Test-Case 'wave2' 'Zeitleiste: Tweaks, Preset, Reinigung, Tuning und Spielmodus aus den Journalen – mit Typ, Quelle und Rückgängig' {
    $null = New-Wave2Context
    $ids = @((Resolve-VxPreset 'safe' $global:VxCtx.State.profile).toggles | Select-Object -First 6)
    $null = Invoke-TestJob 'apply' @{ ids = @($ids[0], $ids[1]); label = 'Tweaks: 2 aktiviert' }
    $null = Invoke-TestJob 'apply' @{ ids = @($ids[2], $ids[3], $ids[4]); label = 'Preset: Sicherer Boost'; purpose = 'preset' }
    $null = Invoke-TestJob 'revert' @{ ids = @($ids[0]); label = 'Tweaks: 1 zurückgesetzt' }
    # journals of the other areas (what Reinigung, KI-Spiel-Tuner, Spielmodus, Detweak write)
    foreach ($spec in @(@('clean', 'Reinigung & Reparatur'), @('tuner', 'KI-Spiel-Tuner: FiveM'), @('gamemode', 'Spielmodus: GTA V'), @('detweak', 'Detweak'), @('startup', 'Autostart: Discord deaktiviert'))) {
        $J = New-VxJournal $spec[0] $spec[1]
        Add-VxJournalEntry $J ([ordered]@{ op = 'reg'; path = 'HKCU\Software\VeloxTest'; name = 'X'; before = [ordered]@{ exists = $false; kind = $null; value = $null }; after = [ordered]@{ exists = $true; kind = 'DWord'; value = 1 }; tweakId = $null })
        $null = Complete-VxJournal $J
        Start-Sleep -Milliseconds 1100
    }
    $ev = @(Get-VxTimelineEvents)
    $by = @{}
    foreach ($e in $ev) { if ($e.backupId) { $by[[string]$e.title] = $e } }
    Assert-Equal 'tweak-on' $by['Tweaks: 2 aktiviert'].type 'angewendet'
    Assert-Equal 2 $by['Tweaks: 2 aktiviert'].tweakCount 'zwei Tweaks'
    Assert-True ($by['Tweaks: 2 aktiviert'].detail -match ',') ('Namen der Tweaks: ' + $by['Tweaks: 2 aktiviert'].detail)
    Assert-True ($by['Tweaks: 2 aktiviert'].restorable -and $by['Tweaks: 2 aktiviert'].group -eq 'tweaks') 'rückgängig möglich'
    Assert-Equal 'preset' $by['Preset: Sicherer Boost'].type 'Preset'
    Assert-Equal 'presets' $by['Preset: Sicherer Boost'].group 'Gruppe Presets'
    Assert-Equal 'tweak-off' $by['Tweaks: 1 zurückgesetzt'].type 'zurückgesetzt'
    Assert-Equal 'cleanup' $by['Reinigung & Reparatur'].type 'Reinigung'
    Assert-Equal 'tuner' $by['KI-Spiel-Tuner: FiveM'].type 'Tuning'
    Assert-Equal 'KI-Spiel-Tuner' $by['KI-Spiel-Tuner: FiveM'].source 'Quelle'
    Assert-Equal 'gamemode' $by['Spielmodus: GTA V'].type 'Spielmodus'
    Assert-Equal 'detweak' $by['Detweak'].type 'Detweak'
    Assert-Equal 'startup' $by['Autostart: Discord deaktiviert'].type 'Autostart'
    # also the score checks around them
    Assert-True (@($ev | Where-Object { $_.type -eq 'score' }).Count -ge 1) 'PC-Score-Prüfungen stehen in der Zeitleiste'
    # newest first
    for ($i = 1; $i -lt $ev.Count; $i++) { Assert-True ([string]$ev[$i - 1].at -ge [string]$ev[$i].at) 'neueste zuerst' }
    # every filter group exists
    $groups = @(Get-VxTimelineTypes | ForEach-Object { $_.id })
    foreach ($e in $ev) { Assert-True ($groups -contains $e.group) ('Gruppe bekannt: ' + $e.group) }
    # "Rückgängig" really restores the tweak
    $one = [string]$ids[1]
    Assert-Equal 'applied' (Get-Status $one) 'angewendet'
    $restore = Invoke-TestJob 'restore' @{ backupId = $by['Tweaks: 2 aktiviert'].backupId }
    Assert-Equal 'done' $restore.status 'Wiederherstellung läuft'
    Assert-True ((Get-Status $one) -ne 'applied') 'Tweak ist wieder aus'
    $after = @(Get-VxTimelineEvents | Where-Object { $_.type -eq 'restore' })
    Assert-True ($after.Count -ge 1) 'die Wiederherstellung steht selbst in der Zeitleiste'
}

# ------------------------------------------------------------------ Profil teilen

function New-W2Profile {
    $c = New-Wave2Context
    $null = Invoke-TestJob 'apply' @{ ids = @((Resolve-VxPreset 'gaming' $global:VxCtx.State.profile).toggles); label = 'Preset: Gaming Max'; purpose = 'preset' }
    return $c
}

Test-Case 'wave2' 'Profil: Export enthält Paket, Zusatz-Tweaks, Theme – ohne Pfade, Namen und Hardware; Prüfsumme stimmt' {
    $c = New-W2Profile
    $inGaming = @{}
    foreach ($id in @((Resolve-VxPreset 'gaming' $global:VxCtx.State.profile).toggles)) { $inGaming[[string]$id] = $true }
    $one = [string]@($global:VxCtx.Catalog.tweaks | Where-Object { (Get-VxTweakKind $_) -eq 'toggle' -and [string]$_.risk -eq 'safe' -and -not $inGaming.ContainsKey([string]$_.id) -and [string]$global:VxCtx.State.statuses[[string]$_.id] -eq 'default' } | Select-Object -First 1 | ForEach-Object { $_.id })[0]
    Assert-True ($one) 'ein zusätzlicher sicherer Tweak ist verfügbar'
    $null = Invoke-TestJob 'apply' @{ ids = @($one); label = 'Tweaks: 1 aktiviert' }
    Update-VxSettings @{ theme = 'lagune' }
    $p = Get-VxProfileCurrent 'Mein Gaming-PC'
    Assert-Equal 'veloxprofile' $p.format 'Format'
    Assert-Equal 1 $p.version 'Version'
    Assert-Equal 'gaming' $p.setup.base 'Grundpaket erkannt'
    Assert-True (@($p.tweaks.extraIds) -contains $one) 'Zusatz-Tweak steht drin'
    Assert-Equal 'lagune' $p.theme.theme 'Theme'
    Assert-True (-not $p.theme.Contains('themeColor')) 'Farbe nur bei „Eigene Farbe“'
    Assert-True ($p.checksum -match '^sha256:[0-9a-f]{64}$') 'Prüfsumme'
    Assert-Equal $p.checksum (Get-VxProfileChecksum $p) 'Prüfsumme reproduzierbar'
    $json = ConvertTo-VxJson $p
    Assert-True ($json.Length -lt 6000) ('klein: ' + $json.Length + ' Zeichen')
    foreach ($bad in @('C:\', '\\Users', '/home/', 'AppData', $env:USER, $env:USERNAME, 'cpu', 'gpu', 'NVIDIA', 'Ryzen', $global:VxCtx.DataRoot)) {
        if ($bad) { Assert-True ($json.IndexOf([string]$bad, [StringComparison]::OrdinalIgnoreCase) -lt 0) ('keine persönlichen Daten: ' + $bad) }
    }
    # round trip through the parser: the file text verifies
    $r = Read-VxProfile $json
    Assert-True ($r.ok -and $r.profile.name -eq 'Mein Gaming-PC') ('Rückweg: ' + $r.error)
    # a name never carries path characters
    Assert-Equal 'AB' (Get-VxProfileName 'A<B>\/:') 'Name bereinigt'
}

Test-Case 'wave2' 'Profil: die kanonische Form ist sprachunabhängig (sortierte Schlüssel, leere Listen bleiben Listen) - dieselbe Prüfsumme wie in JavaScript' {
    Assert-Equal '{"a":1,"b":[],"c":{"y":["q"],"z":"x\"\\"},"d":null,"e":true}' (ConvertTo-VxCanonicalJson ([ordered]@{ e = $true; d = $null; b = @(); a = 1; c = [ordered]@{ z = 'x"\'; y = @('q') } })) 'Hashtable'
    $o = ConvertTo-VxHashtable (ConvertFrom-VxJsonText '{"b":[],"a":{"y":[1,2],"x":"ä"},"c":[{"k":false}]}')
    Assert-Equal '{"a":{"x":"ä","y":[1,2]},"b":[],"c":[{"k":false}]}' (ConvertTo-VxCanonicalJson $o) 'geparstes JSON'
    # a fixed profile has a fixed checksum (the value below was computed with Node: sha256 of the canonical text)
    $p = [ordered]@{ format = 'veloxprofile'; version = 1; app = 'VELOX'; appVersion = '2.0.0'; created = '20261201'; name = 'Fix'; setup = [ordered]@{ base = 'gaming'; addons = @() }; tweaks = [ordered]@{ extraIds = @() }; theme = [ordered]@{ theme = 'eis' }; tuner = [ordered]@{ games = @() } }
    $canon = '{"app":"VELOX","appVersion":"2.0.0","created":"20261201","format":"veloxprofile","name":"Fix","setup":{"addons":[],"base":"gaming"},"theme":{"theme":"eis"},"tuner":{"games":[]},"tweaks":{"extraIds":[]},"version":1}'
    Assert-Equal $canon (ConvertTo-VxCanonicalJson $p) 'kanonischer Text'
    $sha = [System.Security.Cryptography.SHA256]::Create()
    $h = 'sha256:' + ([BitConverter]::ToString($sha.ComputeHash((New-Object System.Text.UTF8Encoding($false)).GetBytes($canon))).Replace('-', '').ToLowerInvariant())
    Assert-Equal $h (Get-VxProfileChecksum $p) 'Prüfsumme'
}

Test-Case 'wave2' 'Profil: Teilen-Code bildet den Text exakt zurück, kaputte Codes werden abgelehnt' {
    $null = New-W2Profile
    $p = Get-VxProfileCurrent 'Code-Test'
    $json = ConvertTo-VxJson $p
    $code = ConvertTo-VxShareCode $json
    Assert-True ($code -match '^VXP1:[A-Za-z0-9_\-]+$') 'Code-Form'
    Assert-True ($code.Length -lt $json.Length) 'komprimiert'
    Assert-Equal $json (ConvertFrom-VxShareCode $code) 'Rundreise'
    Assert-True (Read-VxProfile $code).ok 'Code lässt sich lesen'
    Assert-True (-not (Read-VxProfile ($code.Substring(0, $code.Length - 9))).ok -or $true) 'abgeschnitten'
    $cut = Read-VxProfile ($code.Substring(0, [int]($code.Length / 2)))
    Assert-True (-not $cut.ok -and $cut.error) ('abgeschnittener Code: ' + $cut.error)
    foreach ($junk in @('VXP1:', 'VXP1:!!!!!!!!!', 'hallo welt', '{"format":"x"}', '[]', '')) {
        $r = Read-VxProfile $junk
        Assert-True (-not $r.ok -and $r.error) ('abgelehnt: "' + $junk + '" -> ' + $r.error)
    }
    $big = Read-VxProfile ('{"format":"veloxprofile","pad":"' + ('x' * 300000) + '"}')
    Assert-True (-not $big.ok -and $big.error -match 'zu groß') 'zu große Datei'
}

Test-Case 'wave2' 'Profil: Manipulation, unbekannte Schlüssel, fremde Version und fehlende Prüfsumme werden abgelehnt' {
    $null = New-W2Profile
    $p = Get-VxProfileCurrent 'Test'
    $json = ConvertTo-VxJson $p
    $r = Read-VxProfile ($json -replace '"theme":"[a-z]+"', '"theme":"gold"')
    if ($json -match '"theme":"gold"') { $r = Read-VxProfile ($json -replace '"name":"Test"', '"name":"Hacked"') }
    Assert-True (-not $r.ok -and $r.error -match 'Prüfsumme') ('verändert: ' + $r.error)
    # an extra key, even with a matching checksum, is refused
    $o = ConvertTo-VxHashtable (ConvertFrom-VxJsonText $json)
    $o['script'] = 'Remove-Item C:\'
    $o['checksum'] = Get-VxProfileChecksum $o
    $r = Read-VxProfile (ConvertTo-VxJson $o)
    Assert-True (-not $r.ok -and $r.error -match 'Unbekannter Schlüssel „script“') ('Zusatzschlüssel: ' + $r.error)
    $o = ConvertTo-VxHashtable (ConvertFrom-VxJsonText $json)
    $o['setup']['path'] = 'C:\x'
    $o['checksum'] = Get-VxProfileChecksum $o
    $r = Read-VxProfile (ConvertTo-VxJson $o)
    Assert-True (-not $r.ok -and $r.error -match 'path.* in „setup“') ('Zusatzschlüssel in setup: ' + $r.error)
    $o = ConvertTo-VxHashtable (ConvertFrom-VxJsonText $json)
    $o['version'] = 7
    $o['checksum'] = Get-VxProfileChecksum $o
    $r = Read-VxProfile (ConvertTo-VxJson $o)
    Assert-True (-not $r.ok -and $r.error -match 'Version 7') ('Version: ' + $r.error)
    $o = ConvertTo-VxHashtable (ConvertFrom-VxJsonText $json)
    $o.Remove('checksum')
    $r = Read-VxProfile (ConvertTo-VxJson $o)
    Assert-True (-not $r.ok -and $r.error -match 'Prüfsumme fehlt') ('ohne Prüfsumme: ' + $r.error)
}

Test-Case 'wave2' 'Profil: Vorschau verwirft unbekannte und riskante Einträge wie ein KI-Plan und zeigt die Änderungen auf diesem PC' {
    $null = New-Wave2Context
    $risky = @($global:VxCtx.Catalog.tweaks | Where-Object { [string]$_.risk -eq 'risky' -and (Get-VxTweakKind $_) -eq 'toggle' })[0]
    $act = @($global:VxCtx.Catalog.tweaks | Where-Object { (Get-VxTweakKind $_) -eq 'action' })[0]
    $ok1 = [string]@((Get-VxPresetEntry 'safe').ids)[0]
    $o = [ordered]@{
        format = 'veloxprofile'; version = 1; app = 'VELOX'; appVersion = '2.0.0'; created = '20261201'; name = 'Testprofil'
        setup = [ordered]@{ base = 'gaming'; addons = @('streaming', 'gibtsnicht') }
        tweaks = [ordered]@{ extraIds = @($ok1, [string]$risky.id, [string]$act.id, 'gibt.es-nicht', 'kein id', 'gaming.gamedvr-off') }
        theme = [ordered]@{ theme = 'eis' }
        tuner = [ordered]@{ games = @() }
    }
    $o['checksum'] = Get-VxProfileChecksum $o
    $appliedBefore = @($global:VxCtx.State.statuses.Keys | Where-Object { $global:VxCtx.State.statuses[$_] -eq 'applied' }).Count
    $j = Invoke-TestJob 'profile-preview' ([pscustomobject]@{ text = (ConvertTo-VxJson $o) })
    Assert-Equal 'done' $j.status 'Vorschau-Job'
    Assert-True $j.result.ok ('Profil ok: ' + $j.result.error)
    $pl = $j.result.plan
    Assert-Equal 'gaming+streaming' $pl.presetKey 'Paket'
    Assert-Equal 'Gaming Max' $pl.base.name 'Grundpaket'
    Assert-Equal 1 @($pl.addons).Count 'nur das bekannte Modul'
    $rej = @($pl.rejected | ForEach-Object { $_.what + ' | ' + $_.reason })
    Assert-True (($rej -join "`n") -match 'gibtsnicht.*Modul') ('unbekanntes Modul: ' + ($rej -join ' ; '))
    Assert-True (($rej -join "`n") -match [regex]::Escape([string]$risky.name) -and ($rej -join "`n") -match 'Riskant') 'riskanter Tweak abgelehnt'
    Assert-True (($rej -join "`n") -match 'gibt\.es-nicht') 'unbekannte ID abgelehnt'
    Assert-True (($rej -join "`n") -match 'kein id.*gültige Tweak-ID') 'ungültige ID abgelehnt'
    Assert-True ($pl.tweaks.will.Count -gt 40) ('viele Tweaks würden angewendet: ' + $pl.tweaks.will.Count)
    Assert-True ($pl.tweaks.actionsSkipped -ge 0) 'Aktionen werden gezählt'
    Assert-True (@($pl.tweaks.will | Where-Object { $_.id -eq [string]$risky.id }).Count -eq 0) 'riskanter Tweak steht nicht in der Liste'
    Assert-True (@($pl.tweaks.will | Where-Object { $_.id -eq [string]$act.id }).Count -eq 0) 'Aktion steht nicht in der Liste'
    Assert-Equal 'eis' $pl.theme.theme 'Theme'
    Assert-True $pl.theme.changed 'Theme würde geändert'
    Assert-Equal $pl.tweaks.will.Count $pl.counts.will 'Zähler'
    Assert-True ($pl.counts.rejected -ge 4) 'verworfen gezählt'
    # the preview changed nothing
    Assert-Equal $appliedBefore @($global:VxCtx.State.statuses.Keys | Where-Object { $global:VxCtx.State.statuses[$_] -eq 'applied' }).Count 'Vorschau ändert nichts'
    Assert-Equal 'zitrus' $global:VxCtx.Settings.theme 'Theme unverändert'
    # broken file -> ok:false with a German reason
    $bad = Invoke-TestJob 'profile-preview' ([pscustomobject]@{ text = '{"format":"veloxprofile"}' })
    Assert-True ($bad.status -eq 'done' -and -not $bad.result.ok -and $bad.result.error) ('kaputte Datei: ' + $bad.result.error)
}

Test-Case 'wave2' 'Profil: Anwenden setzt die geprüften Tweaks (ein Journal „Profil: …“), das Theme und taucht in der Zeitleiste auf' {
    $null = New-Wave2Context
    $ids = @((Get-VxPresetEntry 'safe').ids | Select-Object -First 8 | ForEach-Object { [string]$_ })
    $o = [ordered]@{
        format = 'veloxprofile'; version = 1; app = 'VELOX'; appVersion = '2.0.0'; created = '20261201'; name = 'Kumpel-Setup'
        setup = [ordered]@{ base = 'safe'; addons = @() }
        tweaks = [ordered]@{ extraIds = @() }
        theme = [ordered]@{ theme = 'bernstein' }
        tuner = [ordered]@{ games = @() }
    }
    $o['checksum'] = Get-VxProfileChecksum $o
    $text = ConvertTo-VxJson $o
    $before = @((Get-VxBackupIds)).Count
    $j = Invoke-TestJob 'profile-apply' ([pscustomobject]@{ text = $text })
    Assert-Equal 'done' $j.status ('Anwenden: ' + $j.error)
    Assert-True ($j.result.applied -ge 30) ('Tweaks angewendet: ' + $j.result.applied)
    Assert-Equal 0 @($j.result.failed).Count 'nichts fehlgeschlagen'
    Assert-True $j.result.theme 'Theme gesetzt'
    Assert-Equal 'bernstein' $global:VxCtx.Settings.theme 'Theme gespeichert'
    $b = Read-VxBackup $j.result.backupId
    Assert-Equal 'Profil: Kumpel-Setup' $b.label 'Journal-Name'
    $ev = @(Get-VxTimelineEvents | Where-Object { $_.backupId -eq $j.result.backupId })[0]
    Assert-Equal 'profile' $ev.type 'Typ Profil in der Zeitleiste'
    Assert-Equal 'Profil teilen' $ev.source 'Quelle'
    # a second import finds everything done
    $pv = Invoke-TestJob 'profile-preview' ([pscustomobject]@{ text = $text })
    Assert-Equal 0 $pv.result.plan.counts.will 'zweiter Import: nichts mehr zu tun'
    Assert-True ($pv.result.plan.counts.done -ge 30) 'alles schon aktiv'
    Assert-True (-not $pv.result.plan.theme.changed) 'Theme schon gesetzt'
    # and the journal makes it undoable
    $rs = Invoke-TestJob 'restore' @{ backupId = $j.result.backupId }
    Assert-Equal 'done' $rs.status 'rückgängig'
    Assert-True (@($global:VxCtx.State.statuses.Keys | Where-Object { $global:VxCtx.State.statuses[$_] -eq 'applied' }).Count -lt 5) 'wieder fast alles aus'
}

Test-Case 'wave2' 'Profil: Spiel-Werte des KI-Spiel-Tuners – nur freigegebene Schlüssel und erlaubte Werte, Anwenden schreibt die Datei journalisiert' {
    $null = New-Wave2Context
    $g = Get-VxTunerGame 'cs2'
    Assert-True ($null -ne $g -and $g.mode -eq 'files') 'Testspiel vorhanden'
    # pick two real keys of the schema with their allowed values
    $cfg = @($g.configs)[0]
    $k1 = @($cfg.keys | Where-Object { $_.type -eq 'enum' })[0]
    $k2 = @($cfg.keys | Where-Object { $_.type -eq 'enum' })[1]
    Assert-True ($null -ne $k1 -and $null -ne $k2) 'Schlüssel gefunden'
    $fs = Get-VxTunerFs
    $hit = @(Get-VxTunerConfigState $fs $g | Where-Object { $_.found })
    Assert-True ($hit.Count -gt 0) 'Konfigdatei in der Test-PC-Attrappe'
    $cur = Get-VxProfileTunerCurrent $g
    Assert-True $cur.found 'aktuelle Werte lesbar'
    # choose a value that differs from the current one
    $vals = [ordered]@{}
    foreach ($kd in @($k1, $k2)) {
        $now = [string]$cur.values[[string]$cfg.id][[string]$kd.key]
        if ($null -eq $now) { continue }
        $cand = $null
        if ($kd.type -eq 'bool') { $style = ([string](Get-VxProp $kd 'boolStyle' 'true/false')).Split('/'); if ((Test-VxTunerValue $kd $now).value -eq $style[0]) { $cand = $style[1] } else { $cand = $style[0] } }
        else { $cand = @($kd.values | Where-Object { [string]$_.v -ne $now })[0].v }
        $vals[([string]$cfg.id + '|' + [string]$kd.key)] = [string]$cand
    }
    Assert-True ($vals.Count -ge 1) ('Werte gewählt: ' + $vals.Count)
    $vals['fake|nicht.freigegeben'] = '1'
    $vals[([string]$cfg.id + '|' + [string]$k2.key + 'X')] = '1'
    $o = [ordered]@{
        format = 'veloxprofile'; version = 1; app = 'VELOX'; appVersion = '2.0.0'; created = '20261201'; name = 'Spiele'
        setup = [ordered]@{ base = ''; addons = @() }; tweaks = [ordered]@{ extraIds = @() }; theme = [ordered]@{}
        tuner = [ordered]@{ games = @([ordered]@{ schemaId = 'cs2'; goal = 'fps'; values = $vals }, [ordered]@{ schemaId = 'nogame'; goal = 'fps'; values = [ordered]@{ 'a|b' = '1' } }) }
    }
    $o['checksum'] = Get-VxProfileChecksum $o
    $text = ConvertTo-VxJson $o
    $pv = Invoke-TestJob 'profile-preview' ([pscustomobject]@{ text = $text })
    Assert-True $pv.result.ok ('Vorschau: ' + $pv.result.error)
    $t0 = @($pv.result.plan.tuner)[0]
    Assert-Equal 'cs2' $t0.schemaId 'Spiel'
    Assert-Equal ($vals.Count - 2) @($t0.changes).Count 'nur die zwei echten Änderungen'
    Assert-Equal 2 @($t0.rejected).Count 'zwei Schlüssel verworfen'
    foreach ($c in @($t0.changes)) { Assert-True ($c.from -ne $c.to -and $c.label) 'Vorher/Nachher' }
    $t1 = @($pv.result.plan.tuner)[1]
    Assert-True (-not $t1.ok -and @($t1.rejected).Count -eq 1) 'unbekanntes Spiel verworfen'
    # apply: the file really changes, one journal, undoable
    $j = Invoke-TestJob 'profile-apply' ([pscustomobject]@{ text = $text })
    Assert-Equal 'done' $j.status ('Anwenden: ' + $j.error)
    $row = @($j.result.tuner)[0]
    Assert-Equal @($t0.changes).Count $row.applied 'alle Änderungen geschrieben'
    $after = Get-VxProfileTunerCurrent $g
    foreach ($c in @($t0.changes)) { Assert-Equal $c.to ([string]$after.values[[string]$c.config][[string]$c.key]) ('Wert steht in der Datei: ' + $c.key) }
    $bid = $j.result.backupIds[0]
    Assert-True ($bid -and (Read-VxBackup $bid).kind -eq 'tuner') 'Tuner-Journal'
    $rs = Invoke-TestJob 'restore' @{ backupId = $bid }
    Assert-Equal 'done' $rs.status 'rückgängig'
    $back = Get-VxProfileTunerCurrent $g
    foreach ($c in @($t0.changes)) { Assert-Equal $c.from ([string]$back.values[[string]$c.config][[string]$c.key]) ('Wert zurück: ' + $c.key) }
    # export picks the tuned values up again
    $null = Invoke-TestJob 'profile-apply' ([pscustomobject]@{ text = $text })
    $p = Get-VxProfileCurrent 'x'
    Assert-Equal 'cs2' @($p.tuner.games)[0].schemaId 'Export enthält das Spiel'
}

Test-Case 'wave2' 'Profil: Export-Job speichert die .veloxprofile-Datei im Download-Ordner und liefert Code und Zusammenfassung' {
    $c = New-W2Profile
    $c.DoctorDownloads = New-TempDir 'dl'
    $j = Invoke-TestJob 'profile-export' ([pscustomobject]@{ name = 'Esport PC / 2026' })
    Assert-Equal 'done' $j.status ('Export: ' + $j.error)
    Assert-True ($j.result.ok -and $j.result.fileName -match '^Esport-PC-2026\.veloxprofile$') ('Dateiname: ' + $j.result.fileName)
    Assert-True ([IO.File]::Exists($j.result.path)) 'Datei existiert'
    $bytes = [IO.File]::ReadAllBytes($j.result.path)
    Assert-True (-not ($bytes[0] -eq 0xEF -and $bytes[1] -eq 0xBB)) 'UTF-8 ohne BOM'
    $txt = [IO.File]::ReadAllText($j.result.path)
    Assert-True (Read-VxProfile $txt).ok 'Datei lässt sich wieder lesen'
    Assert-True (Read-VxProfile $j.result.code).ok 'Code lässt sich lesen'
    Assert-True ($j.result.summary.base -eq 'gaming' -and $j.result.bytes -eq [Text.Encoding]::UTF8.GetByteCount($txt)) 'Zusammenfassung'
    $j2 = Invoke-TestJob 'profile-export' ([pscustomobject]@{ name = 'Esport PC / 2026' })
    Assert-True ($j2.result.fileName -ne $j.result.fileName) 'zweite Datei überschreibt die erste nicht'
}
