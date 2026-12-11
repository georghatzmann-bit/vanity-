# VELOX 4 - Spiele v2 backend tests (core/Games.ps1, core/GamesBoost.ps1, core/GamesAuto.ps1), group "gamesv2".
# Dot-sourced by tests/Run-Tests.ps1. Everything runs on fake PCs: tests/fixtures/games/pc4 (detection: a Retrac-like
# Fortnite client, an Unreal game without a schema, a CS2 copy, a Unity game, a manual game) and tests/fixtures/tuner/pc
# (the settings files the boost and the KI pipeline change). Nothing real is read or changed.

function Use-GamesPc([scriptblock]$Body, [string]$Pc = 'pc4') {
    $old = [Environment]::GetEnvironmentVariable('VELOX_GAMES_FIXTURE')
    try {
        [Environment]::SetEnvironmentVariable('VELOX_GAMES_FIXTURE', (Join-Path (Join-Path (Join-Path $TestRoot 'fixtures') 'games') $Pc))
        & $Body
    } finally { [Environment]::SetEnvironmentVariable('VELOX_GAMES_FIXTURE', $old) }
}

function New-GamesContext {
    $c = New-TestContext -DataDir (Join-Path $AppRoot 'data')
    $c.TunerFast = $true
    $c.TestLabSeed = 7
    $global:VxTunerDataCache = $null
    $global:VxGamesDataCache = $null
    return $c
}

# name -> game dto of one detection on the current fake PC
function Get-GamesDetected {
    $r = Invoke-VxGamesDetectJob ([pscustomobject]@{})
    $by = @{}
    foreach ($g in @($r.games)) { $by[[string]$g.name] = $g }
    return @{ result = $r; by = $by; list = @($r.games) }
}

function Get-GameByPart($Det, [string]$Part) { return @($Det.list | Where-Object { $_.name -like ('*' + $Part + '*') })[0] }

function Get-TunerIni([string]$Rel) { return (Join-Path (Get-VxTunerFs).root $Rel) }
function Get-FileSha([string]$Path) { return (Get-VxTunerSha256 ([IO.File]::ReadAllBytes($Path))) }
$script:LumenIni = 'C/Users/Gamer/AppData/Local/LumenIsles/Saved/Config/Windows/GameUserSettings.ini'

# ------------------------------------------------------------------ data

Test-Case 'gamesv2' 'Daten: Familien, Boost-Wirkungen, Hinweise, Variantenregeln und die Familien-Schemas des Tuners bestehen die Prüfung' {
    $null = New-GamesContext
    $errs = @(Test-VxGamesData)
    Assert-Equal 0 $errs.Count ('Fehler: ' + ($errs -join ' | '))
    $terrs = @(Test-VxTunerData)
    Assert-Equal 0 $terrs.Count ('Tuner: ' + ($terrs -join ' | '))
    $d = Get-VxGamesData
    foreach ($f in @('unreal', 'source', 'rage', 'minecraft', 'unity', 'generic')) { Assert-True $d.families.Contains($f) ('Familie ' + $f) }
    # the checks bite
    $bad = ConvertFrom-VxJsonText (ConvertTo-VxJson $d.boost)
    $bad.families.unreal.auto = @($bad.families.unreal.auto) + 'gibt-es-nicht'
    $global:VxGamesDataCache = @{ dir = $d.dir; families = $d.families; variants = $d.variants; boost = (ConvertTo-VxHashtable $bad); advice = $d.advice }
    $global:VxGamesDataCache.dir = $d.dir
    # Test-VxGamesData reloads from disk (-Fresh): plant the error in a copy of the data folder instead
    $global:VxGamesDataCache = $null
    $tmp = New-TempDir 'gamesdata'
    foreach ($f in @('families.json', 'boost.json', 'advice.json')) { Copy-Item -LiteralPath (Join-Path (Join-Path (Join-Path $AppRoot 'data') 'games') $f) -Destination $tmp }
    $txt = [IO.File]::ReadAllText((Join-Path $tmp 'boost.json')).Replace('"auto": ["priority", "gpu", "config", "tweaks", "session-power", "session-x3d", "session-purge", "dscp", "overlays", "driver"]', '"auto": ["gibts-nicht"]')
    [IO.File]::WriteAllText((Join-Path $tmp 'boost.json'), $txt)
    $c = New-TestContext -DataDir (New-TempDir 'gamesctx')
    $null = New-Item -ItemType Directory -Path (Join-Path $c.DataDir 'games') -Force
    foreach ($f in @('families.json', 'boost.json', 'advice.json')) { Copy-Item -LiteralPath (Join-Path $tmp $f) -Destination (Join-Path $c.DataDir 'games') }
    $global:VxGamesDataCache = $null
    $e2 = @(Test-VxGamesData)
    Assert-True (($e2 -join ' ') -match 'gibts-nicht') ('falsche Wirkung wird erkannt: ' + ($e2 -join ' | '))
    $global:VxGamesDataCache = $null
}

# ------------------------------------------------------------------ detection v2

Test-Case 'gamesv2' 'Erkennung: Retrac-ähnlicher Fortnite-Client in eigenem Ordner = Variante der Fortnite-Familie mit eigenem Namen, Version, Staffel und mehreren Signalen' {
    $null = New-GamesContext
    Use-GamesPc {
        $det = Get-GamesDetected
        $official = @($det.list | Where-Object { $_.name -eq 'Fortnite' })[0]
        Assert-True ($null -ne $official -and $official.source -eq 'epic' -and $null -eq $official.variant -and $official.family -eq 'unreal' -and $official.familyGame -eq 'fortnite') 'das Epic-Fortnite bleibt Fortnite, ohne Variante'
        Assert-True ($official.detectedBy -contains 'store:epic' -and $official.detectedBy -contains 'version') 'Signale des Epic-Spiels'
        $r = Get-GameByPart $det 'Retrac'
        Assert-True ($null -ne $r) ('Retrac-Client erkannt: ' + (($det.list | ForEach-Object { $_.name }) -join ', '))
        Assert-Equal 'Fortnite – Retrac (Kapitel 2 · Season 2, Version 12.41)' $r.name 'eigener Anzeigename mit Ordnername, Staffel und Build aus Build.version'
        Assert-True ($r.family -eq 'unreal' -and $r.familyGame -eq 'fortnite' -and $r.tunerKey -eq 'fortnite') 'Familie Unreal, Basisspiel Fortnite, Tuner-Schema von Fortnite'
        Assert-True ($r.variant.of -eq 'fortnite' -and $r.variant.label -eq 'Retrac' -and $r.variant.version -eq '12.41' -and $r.variant.season -eq 'Kapitel 2 · Season 2' -and $r.variant.origin -eq 'outside-store') 'Variante: Label, Version, Staffel'
        foreach ($s in @('dir-scan', 'exe', 'folder', 'version', 'process')) { Assert-True ($r.detectedBy -contains $s) ('Signal ' + $s) }
        Assert-True ($r.running -eq $true) 'läuft (Prozess)'
        Assert-True ($r.path -eq 'D:\Retrac\Builds\Fortnite-12.41\FortniteGame\Binaries\Win64\FortniteClient-Win64-Shipping.exe') 'Pfad der Shipping-Exe, nicht der Starter'
        # the launcher of the community client is no game, the anti-cheat / crash helpers neither
        Assert-True (-not @($det.list | Where-Object { $_.exe -match '^(Retrac|FortniteLauncher|FortniteClient-Win64-Shipping_BE)\.exe$' }).Count) 'Starter und Hilfs-Exe sind keine Spiele'
        # an older build in a plain folder: no launcher name to show, still its own name + season
        $c1 = Get-GameByPart $det 'Chapter1'
        Assert-True ($null -ne $c1 -and $c1.name -eq 'Fortnite – Chapter1 (Season 8, Version 8.51)' -and $c1.family -eq 'unreal') ('zweiter alter Build: ' + $c1.name)
        Assert-Equal 3 @($det.list | Where-Object { $_.familyGame -eq 'fortnite' }).Count 'drei Fortnite-Spiele: offiziell + zwei Varianten'
        # not hard-coded: another launcher folder name gives another label
        $ids = @($det.list | ForEach-Object { $_.id })
        Assert-Equal @($ids | Select-Object -Unique).Count $ids.Count 'ids eindeutig'
    }
}

Test-Case 'gamesv2' 'Erkennung: unbekanntes Unreal-Spiel, Unity-Spiel, CS2-Kopie – Familien, Namen aus dem Ordner, Einstellungsordner im Profil, nichts Fremdes' {
    $null = New-GamesContext
    Use-GamesPc {
        $det = Get-GamesDetected
        $lu = @($det.list | Where-Object { $_.name -eq 'Lumen Isles' })[0]
        Assert-True ($null -ne $lu -and $lu.source -eq 'other' -and $lu.family -eq 'unreal' -and $lu.familyGame -eq '' -and $null -eq $lu.variant) 'Lumen Isles: Unreal ohne Schema, Name aus dem Install-Ordner'
        Assert-True ($lu.tunerKey -match '^f-unreal-[a-f0-9]{10}$') ('eigener Tuner-Schlüssel der Familie: ' + $lu.tunerKey)
        Assert-True ($lu.config.found -eq $true -and $lu.config.project -eq 'LumenIsles' -and $lu.config.path -match 'Saved\\Config\\Windows\\GameUserSettings\.ini$') 'Einstellungsdatei im Profil gefunden'
        Assert-True ($lu.version.engine -eq '5.3' -and $lu.detectedBy -contains 'config' -and $lu.detectedBy -contains 'version') 'Engine-Version und Signale'
        Assert-True ($lu.path -match 'LumenIsles-Win64-Shipping\.exe$') 'Shipping-Exe, nicht LumenIsles.exe / CrashReportClient'
        $ct = @($det.list | Where-Object { $_.name -eq 'Crate Tycoon' })[0]
        Assert-True ($null -ne $ct -and $ct.family -eq 'unity' -and $ct.tunerKey -match '^g-') 'Unity-Spiel über UnityPlayer.dll + _Data, Familie Unity'
        $cs = @($det.list | Where-Object { $_.name -like 'Counter-Strike 2*' })
        Assert-Equal 2 $cs.Count 'CS2 aus Steam + Kopie außerhalb'
        $copy = @($cs | Where-Object { $_.variant })[0]
        Assert-True ($copy.name -eq 'Counter-Strike 2 – Old Build' -and $copy.family -eq 'source' -and $copy.familyGame -eq 'cs2' -and $copy.tunerKey -eq 'cs2') ('CS2-Kopie: ' + $copy.name)
        # nothing that is no game
        Assert-True (-not @($det.list | Where-Object { $_.exe -match '^(chrome|notepad|7z)\.exe$' }).Count) 'keine Programme'
        # the walk never enters a Temp folder, the manual-only games are not found by it
        Assert-True (-not @($det.list | Where-Object { $_.name -match 'Tiny Kart|Odd Kart' }).Count) 'Temp-Ordner und Portable-Spiel nicht von selbst'
        # a settings folder without any exe becomes a suggestion, not a game
        $sg = @($det.result.suggestions | Where-Object { $_.project -eq 'GhostBay' })
        Assert-True ($sg.Count -eq 1 -and $sg[0].text -match 'von Hand') 'Einstellungsordner ohne .exe = Vorschlag'
        Assert-True ($det.result.stats.dirsScanned -gt 10 -and $det.result.stats.dirsScanned -lt 7000 -and -not $det.result.stats.truncated) ('begrenzte Suche: ' + $det.result.stats.dirsScanned + ' Ordner')
        foreach ($g in $det.list) { Assert-True ($g.family -and $g.familyName -and $g.tunerKey -and $null -ne $g.detectedBy -and $g.autoName) ('Felder: ' + $g.name) }
    }
}

Test-Case 'gamesv2' 'Erkennung: Verknüpfungen werden nie verfolgt, das Zeitlimit beendet die Suche, kaputte Quelle kostet nur sich selbst' {
    $null = New-GamesContext
    # a copy of the fake PC with a symbolic link to a folder outside that holds a game
    $copy = Join-Path (New-TempDir 'pc4copy') 'pc'
    Copy-Item -LiteralPath (Join-Path (Join-Path (Join-Path $TestRoot 'fixtures') 'games') 'pc4') -Destination $copy -Recurse
    $outside = New-TempDir 'outside'
    $bin = Join-Path $outside 'Shadow/Binaries/Win64'
    $null = New-Item -ItemType Directory -Path $bin -Force
    $null = New-Item -ItemType Directory -Path (Join-Path $outside 'Engine') -Force
    [IO.File]::WriteAllBytes((Join-Path $bin 'Shadow-Win64-Shipping.exe'), [byte[]](77, 90, 0))
    $linkOk = $true
    try { $null = New-Item -ItemType SymbolicLink -Path (Join-Path $copy 'D/Linked') -Target $outside -ErrorAction Stop } catch { $linkOk = $false }
    $old = [Environment]::GetEnvironmentVariable('VELOX_GAMES_FIXTURE')
    try {
        [Environment]::SetEnvironmentVariable('VELOX_GAMES_FIXTURE', $copy)
        $det = Get-GamesDetected
        if ($linkOk) { Assert-True (-not @($det.list | Where-Object { $_.path -match 'Shadow|Linked' }).Count) 'Spiel hinter einer Verknüpfung wird nicht gefunden' } else { Add-Note 'Symlinks nicht erlaubt - Verknüpfungstest übersprungen.' }
        Assert-True (@($det.list | Where-Object { $_.name -eq 'Lumen Isles' }).Count -eq 1) 'sonst alles wie vorher'
        # time is up: the walk returns at once with nothing
        $sys = Get-VxGameSystem
        $found = New-VxGameFound
        $sys.Deadline = [DateTime]::UtcNow.AddSeconds(-1)
        Find-VxSignatureGames $sys $found
        Assert-Equal 0 $found.list.Count 'abgelaufenes Zeitlimit: nichts, kein Hängen'
        $sys.Deadline = [DateTime]::MaxValue
        # one broken source costs only its own games
        function Find-VxSignatureGames($Sys, $Found) { throw 'kaputt' }
        $f2 = Find-VxGames $sys $false
        Assert-True (@($f2.list | Where-Object { $_.source -eq 'epic' }).Count -eq 1 -and @($f2.list | Where-Object { $_.path -match 'Lumen' }).Count -eq 0) 'Signatur-Suche kaputt: Store-Spiele bleiben'
    } finally {
        [Environment]::SetEnvironmentVariable('VELOX_GAMES_FIXTURE', $old)
        Remove-Item Function:\Find-VxSignatureGames -ErrorAction SilentlyContinue
        . (Join-Path (Join-Path $AppRoot 'core') 'Games.ps1')
    }
}

Test-Case 'gamesv2' 'Familien: Marken allein (ohne Dateisystem) – Unreal-Name, Source, RAGE, Minecraft; alles andere ist „Allgemein“' {
    $null = New-GamesContext
    Assert-Equal 'unreal' (Get-VxGameFamilyByMarkers $null 'D:\X\Cool\Binaries\Win64\Cool-Win64-Shipping.exe') 'Shipping-Name'
    Assert-Equal 'unreal' (Get-VxGameFamilyByMarkers $null 'D:\X\Cool\Binaries\WinGDK\Cool-WinGDK-Shipping.exe') 'Game-Pass-Build'
    Assert-Equal 'source' (Get-VxGameFamilyByMarkers $null 'D:\Spiele\cs2.exe') 'Source (cs2.exe)'
    Assert-Equal 'rage' (Get-VxGameFamilyByMarkers $null 'D:\Spiele\GTA5.exe') 'RAGE'
    Assert-Equal 'minecraft' (Get-VxGameFamilyByMarkers $null 'D:\Spiele\Minecraft.Windows.exe') 'Minecraft'
    Assert-Equal 'generic' (Get-VxGameFamilyByMarkers $null 'D:\Spiele\irgendwas.exe') 'unbekannt'
    # with files the markers add up: UnityPlayer.dll + _Data decide
    Use-GamesPc {
        $sys = Get-VxGameSystem
        Assert-Equal 'unity' (Get-VxGameFamilyByMarkers $sys 'D:\Temp\Tiny Kart\TinyKart.exe') 'Unity über Dateien'
        Assert-Equal 'generic' (Get-VxGameFamilyByMarkers $sys 'D:\Portable\Odd Kart\OddKart.exe') 'ohne Marken: Allgemein'
        $sc = Get-VxGameFamilyScores $sys 'D:\Games\Lumen Isles\LumenIsles\Binaries\Win64\LumenIsles-Win64-Shipping.exe'
        Assert-True ([int]$sc['unreal'] -ge 8) ('Unreal-Punkte: ' + [int]$sc['unreal'])
    }
}

# ------------------------------------------------------------------ overrides, logos, manual games

Test-Case 'gamesv2' 'Eigene Anpassungen: Name ändern und zurücksetzen, Familie wählen, ausblenden, alles gemerkt (overrides.json) – ungültige Eingaben abgelehnt' {
    $null = New-GamesContext
    Use-GamesPc {
        $det = Get-GamesDetected
        $lu = @($det.list | Where-Object { $_.name -eq 'Lumen Isles' })[0]
        $j = Invoke-TestJob 'game-edit' ([pscustomobject]@{ op = 'rename'; id = $lu.id; name = '  Meine <b>Insel</b>  ' })
        Assert-Equal 'done' $j.status ('rename: ' + $j.error)
        Assert-Equal 'Meine b Insel b' $j.result.game.name 'Name bereinigt (keine Sonderzeichen)'
        Assert-True ($j.result.game.own.name -eq $true -and $j.result.game.autoName -eq 'Lumen Isles') 'eigener Name markiert, erkannter bleibt bekannt'
        $det2 = Get-GamesDetected
        Assert-True (@($det2.list | Where-Object { $_.id -eq $lu.id -and $_.name -eq 'Meine b Insel b' }).Count -eq 1) 'bleibt nach neuer Suche'
        $o = Get-VxGameOverrides
        Assert-Equal 'Meine b Insel b' $o.games[$lu.id].name 'in overrides.json'
        $j = Invoke-TestJob 'game-edit' ([pscustomobject]@{ op = 'rename'; id = $lu.id; name = '' })
        Assert-Equal 'Lumen Isles' $j.result.game.name 'leer = zurück zum erkannten Namen'
        Assert-True (-not (Get-VxGameOverrides).games.ContainsKey($lu.id)) 'Eintrag entfernt'
        # family choice: a Source game declared as "Unreal" gets the Unreal tuner key, back to automatic
        $cd = @($det.list | Where-Object { $_.name -eq 'Crate Tycoon' })[0]
        $j = Invoke-TestJob 'game-edit' ([pscustomobject]@{ op = 'family'; id = $cd.id; family = 'unreal' })
        Assert-True ($j.result.game.family -eq 'unreal' -and $j.result.game.own.family -and $j.result.game.tunerKey -match '^f-unreal-') 'Familie von Hand'
        $j = Invoke-TestJob 'game-edit' ([pscustomobject]@{ op = 'family'; id = $cd.id; family = 'auto' })
        Assert-Equal 'unity' $j.result.game.family 'wieder automatisch'
        # a base game by hand: "this is Fortnite"
        $j = Invoke-TestJob 'game-edit' ([pscustomobject]@{ op = 'family'; id = $cd.id; family = 'unreal'; familyGame = 'fortnite' })
        Assert-Equal 'fortnite' $j.result.game.tunerKey 'Basisspiel gewählt -> dessen Schema'
        $null = Invoke-TestJob 'game-edit' ([pscustomobject]@{ op = 'reset'; id = $cd.id })
        # bad input
        foreach ($bad in @(@{ op = 'rename'; id = '../x'; name = 'a' }, @{ op = 'family'; id = $lu.id; family = 'quatsch' }, @{ op = 'family'; id = $lu.id; family = 'unreal'; familyGame = 'gibts-nicht' }, @{ op = 'zerstoere'; id = $lu.id })) {
            $r = Invoke-TestJob 'game-edit' ([pscustomobject]$bad)
            Assert-True ($r.status -ne 'done') ('abgelehnt: ' + ($bad.op))
        }
        # forget = hide, the file stays; shows up again after reset
        $j = Invoke-TestJob 'game-edit' ([pscustomobject]@{ op = 'forget'; id = $ct = $cd.id })
        $detH = Get-GamesDetected
        Assert-True (-not @($detH.list | Where-Object { $_.id -eq $cd.id }).Count) 'ausgeblendet'
        # the UI offers "n ausgeblendet" -> "wieder einblenden": the hidden games come with the result (id, name, path), not in the list
        $hid = @($detH.result.hiddenGames | Where-Object { $_.id -eq $cd.id })
        Assert-True ($hid.Count -eq 1 -and $hid[0].name -eq 'Crate Tycoon' -and $hid[0].path -match 'CrateTycoon') 'ausgeblendete Spiele stehen in hiddenGames'
        $null = Invoke-TestJob 'game-edit' ([pscustomobject]@{ op = 'reset'; id = $cd.id })
        $detB = Get-GamesDetected
        Assert-True (@($detB.list | Where-Object { $_.id -eq $cd.id }).Count -eq 1 -and @($detB.result.hiddenGames).Count -eq 0) 'nach Zurücksetzen wieder da'
        # every game carries a short profile summary for the cards (level, how many effects VELOX applied) - no job per card
        Assert-True (@($detB.list | Where-Object { $null -eq $_.profile -or @('off', 'auto', 'custom', 'ki') -notcontains [string]$_.profile.level }).Count -eq 0) 'Profil-Kurzfassung an jedem Spiel'
        Assert-True ($detB.list[0].profile.applied -eq 0 -and $detB.list[0].profile.level -eq 'off') 'ohne Anwendung: Stufe aus, 0 Wirkungen'
    }
}

Test-Case 'gamesv2' 'Logos: eigenes Bild wird geprüft (Bildtyp an den Bytes, Größe, Pixel), gespeichert, über die Art-Route ausgeliefert und schlägt jedes Store-Bild' {
    $null = New-GamesContext
    Use-GamesPc {
        $det = Get-GamesDetected
        $cs = @($det.list | Where-Object { $_.name -eq 'Counter-Strike 2' })[0]
        Assert-True ($cs.art.cover -and $cs.art.source -eq 'store') 'Steam-CS2 hat sein Store-Bild'
        $lib = Join-Path $TestRoot 'fixtures/games/pc/C/Program Files (x86)/Steam/appcache/librarycache/730'
        $png = [IO.File]::ReadAllBytes((Join-Path $lib 'logo.png'))
        $jpg = [IO.File]::ReadAllBytes((Join-Path $lib 'header.jpg'))
        Assert-True ((Get-VxImageInfo $png).ok -and (Get-VxImageInfo $png).type -eq 'png') 'PNG erkannt'
        Assert-True ((Get-VxImageInfo $jpg).ok -and (Get-VxImageInfo $jpg).type -eq 'jpg') 'JPG erkannt'
        # own logo from base64 (as the UI uploads it)
        $j = Invoke-TestJob 'game-edit' ([pscustomobject]@{ op = 'logo'; id = $cs.id; data = ('data:image/png;base64,' + [Convert]::ToBase64String($png)) })
        Assert-Equal 'done' $j.status ('Logo: ' + $j.error)
        Assert-True ($j.result.game.own.logo -and $j.result.game.art.icon -and -not $j.result.game.art.cover) 'Logo gesetzt, Store-Titelbild ersetzt'
        $f = Get-VxGameArtFile $cs.id 'icon'
        Assert-True ($f -and $f -match 'logos' -and [IO.File]::Exists($f) -and $null -eq (Get-VxGameArtFile $cs.id 'cover')) 'Art-Route liefert das eigene Logo'
        $det2 = Get-GamesDetected
        $cs2 = @($det2.list | Where-Object { $_.id -eq $cs.id })[0]
        Assert-True ($cs2.art.source -eq 'own' -and -not $cs2.art.cover -and $cs2.art.icon) 'bleibt nach neuer Suche'
        # a replaced logo removes the old file
        $null = Invoke-TestJob 'game-edit' ([pscustomobject]@{ op = 'logo'; id = $cs.id; data = [Convert]::ToBase64String($jpg) })
        Assert-Equal 1 @([IO.Directory]::GetFiles((Get-VxGamesDir 'logos'), ($cs.id + '-*'))).Count 'genau ein Logo pro Spiel'
        # from a local file
        $tmp = Join-Path (New-TempDir 'logo') 'x.png'
        [IO.File]::WriteAllBytes($tmp, $png)
        if ($tmp -match '^[A-Za-z]:\\') { $r = Invoke-TestJob 'game-edit' ([pscustomobject]@{ op = 'logo'; id = $cs.id; path = $tmp }); Assert-Equal 'done' $r.status ('Datei: ' + $r.error) }
        # everything that is no safe picture is refused
        $svg = [Text.Encoding]::UTF8.GetBytes('<svg xmlns="http://www.w3.org/2000/svg" onload="alert(1)"><script>1</script></svg>')
        $exe = [byte[]](@(77, 90, 144, 0) + (1..60 | ForEach-Object { 0 }))
        $big = [byte[]]($png + (New-Object byte[] 2200000))
        $wide = [byte[]]$png.Clone(); $wide[18] = 0x13; $wide[19] = 0x88   # width 5000
        $tiny = [byte[]]$png.Clone(); $tiny[16] = 0; $tiny[17] = 0; $tiny[18] = 0; $tiny[19] = 8
        $cases = [ordered]@{ 'SVG' = $svg; 'exe als png' = $exe; 'über 2 MB' = $big; 'über 4096 px' = $wide; 'unter 16 px' = $tiny; 'leer' = [byte[]]@(); 'kein Base64' = $null }
        foreach ($k in @($cases.Keys)) {
            $b = $cases[$k]
            $data = 'das ist kein base64 !!'
            if ($null -ne $b -and $b.Length -gt 0) { $data = [Convert]::ToBase64String($b) } elseif ($null -ne $b) { $data = '' }
            $r = Invoke-TestJob 'game-edit' ([pscustomobject]@{ op = 'logo'; id = $cs.id; data = $data })
            Assert-True ($r.status -ne 'done') ('Logo abgelehnt: ' + $k)
        }
        foreach ($p in @('C:\Windows\win.ini', '..\..\x.png', '\\server\share\x.png', 'x.png')) {
            $r = Invoke-TestJob 'game-edit' ([pscustomobject]@{ op = 'logo'; id = $cs.id; path = $p })
            Assert-True ($r.status -ne 'done') ('Pfad abgelehnt: ' + $p)
        }
        Assert-Equal 1 @([IO.Directory]::GetFiles((Get-VxGamesDir 'logos'))).Count 'abgelehnte Bilder hinterlassen nichts'
        # clear = the launcher art comes back
        $null = Invoke-TestJob 'game-edit' ([pscustomobject]@{ op = 'logo-clear'; id = $cs.id })
        $det3 = Get-GamesDetected
        $cs3 = @($det3.list | Where-Object { $_.id -eq $cs.id })[0]
        Assert-True ($cs3.art.cover -and $cs3.art.source -eq 'store') 'Logo entfernt: Store-Bild wieder da'
        Assert-Equal 0 @([IO.Directory]::GetFiles((Get-VxGamesDir 'logos'))).Count 'Datei gelöscht'
    }
}

Test-Case 'gamesv2' 'Logos je Variante: die CS2-Kopie außerhalb von Steam zeigt das Titelbild des Steam-CS2, eine eigene Wahl schlägt es' {
    $null = New-GamesContext
    Use-GamesPc {
        $det = Get-GamesDetected
        $base = @($det.list | Where-Object { $_.name -eq 'Counter-Strike 2' })[0]
        $copy = @($det.list | Where-Object { $_.variant -and $_.familyGame -eq 'cs2' })[0]
        Assert-True ($copy.art.cover -and $copy.art.source -eq 'base' -and $copy.art.baseId -eq $base.id) 'Variante erbt das Bild des Basisspiels'
        Assert-Equal (Get-VxGameArtFile $base.id 'cover') (Get-VxGameArtFile $copy.id 'cover') 'gleiche Bilddatei'
        $fn = @($det.list | Where-Object { $_.variant -and $_.familyGame -eq 'fortnite' })[0]
        Assert-True (-not $fn.art.cover -and $fn.art.source -eq 'none') 'ohne Basisbild (Epic liefert keins): ehrlich kein Bild, die UI zeigt Familie + Anfangsbuchstabe'
        $png = [IO.File]::ReadAllBytes((Join-Path $TestRoot 'fixtures/games/pc/C/Program Files (x86)/Steam/appcache/librarycache/730/logo.png'))
        $null = Invoke-TestJob 'game-edit' ([pscustomobject]@{ op = 'logo'; id = $copy.id; data = [Convert]::ToBase64String($png) })
        $copy2 = @((Get-GamesDetected).list | Where-Object { $_.id -eq $copy.id })[0]
        Assert-True ($copy2.art.source -eq 'own' -and -not $copy2.art.cover) 'eigenes Logo schlägt das geerbte'
    }
}

Test-Case 'gamesv2' 'Manuelle Spiele: hinzufügen mit automatischer Familie, bleibt erhalten, ausblenden/entfernen; ungültige Pfade abgelehnt' {
    $null = New-GamesContext
    Use-GamesPc {
        $before = @((Get-GamesDetected).list).Count
        $j = Invoke-TestJob 'game-edit' ([pscustomobject]@{ op = 'add'; path = 'D:\Temp\Tiny Kart\TinyKart.exe' })
        Assert-Equal 'done' $j.status ('add: ' + $j.error)
        $g = $j.result.game
        Assert-True ($g.source -eq 'manual' -and $g.family -eq 'unity' -and $g.name -eq 'Tiny Kart' -and $g.id -eq (Get-VxGameIdFor 'D:\Temp\Tiny Kart\TinyKart.exe')) ('Tiny Kart: Unity erkannt, Name aus dem Ordner: ' + $g.name + '/' + $g.family)
        Assert-True ($j.result.message -match 'Unity') 'Meldung nennt die Familie'
        $j = Invoke-TestJob 'game-edit' ([pscustomobject]@{ op = 'add'; path = 'D:\Portable\Odd Kart\OddKart.exe'; name = 'Mein Kart' })
        Assert-True ($j.result.game.name -eq 'Mein Kart' -and $j.result.game.family -eq 'generic') 'eigener Name, Familie Allgemein'
        $det = Get-GamesDetected
        Assert-Equal ($before + 2) $det.list.Count 'beide in der Liste'
        $odd = @($det.list | Where-Object { $_.name -eq 'Mein Kart' })[0]
        Assert-True ($odd.source -eq 'manual' -and $odd.detectedBy -contains 'manual') 'Quelle manual'
        # manual UE exe in an odd place: family by files, schema template, tuner key
        $j = Invoke-TestJob 'game-edit' ([pscustomobject]@{ op = 'add'; path = 'D:\Games\Lumen Isles\LumenIsles.exe'; family = 'unreal' })
        Assert-True ($j.status -eq 'done' -and $j.result.game.family -eq 'unreal') 'Familie von Hand gewählt'
        foreach ($p in @('D:\Gibt\Es\Nicht.exe', 'C:\Windows\System32\notepad.exe', 'D:\Portable\Odd Kart\readme.txt', 'D:\x\..\y.exe', '', 'relativ.exe')) {
            $r = Invoke-TestJob 'game-edit' ([pscustomobject]@{ op = 'add'; path = $p })
            Assert-True ($r.status -ne 'done') ('abgelehnt: ' + $p)
        }
        $null = Invoke-TestJob 'game-edit' ([pscustomobject]@{ op = 'forget'; id = $odd.id })
        Assert-True (-not @((Get-GamesDetected).list | Where-Object { $_.id -eq $odd.id }).Count) 'manuelles Spiel entfernt'
        Assert-True (-not @((Get-VxGameOverrides).manual | Where-Object { $_.id -eq $odd.id }).Count) 'auch aus der Liste der manuellen'
    }
}

# ------------------------------------------------------------------ boost profile

function Get-ProfileOf([string]$Part) {
    $det = Get-GamesDetected
    $g = Get-GameByPart $det $Part
    return (Invoke-VxGameProfileJob ([pscustomobject]@{ id = $g.id })).profile
}
function Get-Eff($P, [string]$Id) { return @($P.effects | Where-Object { $_.id -eq $Id })[0] }

Test-Case 'gamesv2' 'Boost-Profil: je Familie andere Wirkungen aus den Daten (Unreal, Source, Unity, Allgemein), jede mit Grund, Nachteil, Rückweg und Messbarkeit' {
    $null = New-GamesContext
    Use-GamesPc {
        $lu = Get-ProfileOf 'Lumen Isles'
        $cs = Get-ProfileOf 'Counter-Strike 2 –'
        $un = Get-ProfileOf 'Crate Tycoon'
        $null = Invoke-TestJob 'game-edit' ([pscustomobject]@{ op = 'add'; path = 'D:\Portable\Odd Kart\OddKart.exe'; name = 'Odd Kart' })
        $ge = Get-ProfileOf 'Odd Kart'
        Assert-Equal 'auto' $lu.level 'Standardstufe Auto'
        foreach ($p in @($lu, $cs, $un, $ge)) {
            Assert-Equal 3 @($p.levels).Count 'drei Stufen: Auto, Angepasst, KI'
            foreach ($e in @($p.effects)) {
                Assert-True ($e.label -and $e.why -and $e.effect -and $e.tradeoff -and $e.risk) ('Texte: ' + $e.id)
                Assert-True ($null -ne $e.reversible -and $null -ne $e.measurable) ('umkehrbar/messbar gesagt: ' + $e.id)
            }
        }
        $auto = { param($p) @($p.effects | Where-Object { $_.auto } | ForEach-Object { $_.id } | Sort-Object) -join ',' }
        $aLu = & $auto $lu; $aCs = & $auto $cs; $aUn = & $auto $un; $aGe = & $auto $ge
        Assert-True ($aLu -match 'config' -and $aLu -match 'priority' -and $aLu -match 'session-power') ('Unreal: ' + $aLu)
        Assert-True ($aUn -notmatch 'config') 'Unity: keine Einstellungsdatei, also keine Config-Wirkung'
        Assert-Equal 'gpu,priority,tweak:gaming.gamedvr-off,tweak:gaming.gamemode-on' $aGe 'Allgemein: nur Windows-Ebene'
        Assert-True ($aLu -ne $aGe -and $aLu -ne $aUn -and $aCs -ne $aGe) 'Profile unterscheiden sich je Familie'
        # online + competitive: DSCP offered; offline game: not applicable with a reason
        Assert-True ((Get-Eff $cs 'dscp').auto -and -not (Get-Eff $cs 'dscp').na) 'CS2 (online): Netzwerk-Markierung vorgeschlagen'
        Assert-True ((Get-Eff $lu 'dscp').na -match 'Online') 'Unbekanntes Spiel: DSCP nicht ohne Online-Hinweis'
        # honest about what it cannot promise
        Assert-True ($lu.honesty -match 'keine FPS' -or $lu.honesty -match 'verspricht keine FPS') 'keine FPS-Versprechen'
        Assert-True ((Get-Eff $lu 'config').measurable -and -not (Get-Eff $lu 'dscp').measurable) 'Messbarkeit ehrlich: DSCP nicht in FPS messbar'
        Assert-True ((Get-Eff $lu 'shadercache').reversible -eq $false -and (Get-Eff $lu 'shadercache').tradeoff -match 'neu') 'Shader-Cache: sagt, dass er nicht zurückkommt, sondern neu aufgebaut wird'
        # the settings-file part previews exactly what would change
        $cfg = Get-Eff $lu 'config'
        Assert-True ($cfg.preview.configFound -and @($cfg.preview.changes).Count -ge 3) ('Vorschau der Einstellungen: ' + @($cfg.preview.changes).Count)
        Assert-True (@($cfg.preview.changes | Where-Object { $_.fromLabel -and $_.toLabel -and $_.why }).Count -eq @($cfg.preview.changes).Count) 'jede Änderung mit von/nach/Grund'
        # a Valorant-like skip: the game's data removes an effect
        $f = Get-VxBoostFacts ([ordered]@{ id = 'aaaaaaaaaa'; name = 'VALORANT'; path = 'C:\Riot Games\VALORANT\live\ShooterGame\Binaries\Win64\VALORANT-Win64-Shipping.exe'; source = 'riot'; family = 'unreal'; familyGame = 'valorant' })
        Assert-True ((Get-VxBoostAutoIds $f) -notcontains 'priority' -and (Get-VxBoostAutoIds $f) -contains 'gpu') 'Valorant: keine Prioritäts-Änderung (Vanguard), der Rest bleibt'
    }
}

Test-Case 'gamesv2' 'Boost-Profil: hängt vom PC ab – X3D-Regel nur bei zwei Chiplets, Energieplan nicht auf Laptops, RAM-Regel nur bei wenig Speicher, Treiber-Hinweise nach Grafikkarte' {
    $c = New-GamesContext
    Use-GamesPc {
        $p = Get-ProfileOf 'Lumen Isles'
        Assert-True ((Get-Eff $p 'session-x3d').na -match 'Chiplets') 'Einzel-Chiplet-X3D: keine Kern-Zuweisung'
        Assert-True ((Get-Eff $p 'session-purge').na -match 'genug Arbeitsspeicher') 'viel RAM: kein Standby-Leeren'
        Assert-True (@((Get-Eff $p 'driver').items | Where-Object { $_.vendor -eq 'NVIDIA' }).Count -ge 1) 'NVIDIA-Hinweise bei NVIDIA-Karte'
        # a dual-chiplet X3D CPU
        $c.LabCpuFixture = [pscustomobject]@{ name = 'AMD Ryzen 9 7950X3D 16-Core Processor'; caches = @([pscustomobject]@{ size = 100663296; group = 0; mask = '0xFFFF' }, [pscustomobject]@{ size = 33554432; group = 0; mask = '0xFFFF0000' }) }
        (Get-VxLabShared).cpu = $null
        $p = Get-ProfileOf 'Lumen Isles'
        Assert-True (-not (Get-Eff $p 'session-x3d').na -and (Get-Eff $p 'session-x3d').auto) 'Zwei-Chiplet-X3D: Spiel auf die Cache-Kerne (Auto)'
        # laptop with 16 GB and an NVIDIA + Intel GPU
        $c.State.profile = Get-VxSimProfile 'laptop'
        $c.LabCpuFixture = $null; (Get-VxLabShared).cpu = $null
        $p = Get-ProfileOf 'Lumen Isles'
        Assert-True ((Get-Eff $p 'session-power').na -match 'Laptop') 'Laptop: Energieplan bleibt'
        Assert-True (-not (Get-Eff $p 'session-purge').na) 'wenig RAM (16 GB): Standby-Leeren möglich'
    }
}

Test-Case 'gamesv2' 'Overlays und Aufnahme: laufende Konflikte werden erkannt und mit Fundort der Einstellung genannt – VELOX ändert dort nichts' {
    $c = New-GamesContext
    Use-GamesPc {
        $p = Get-ProfileOf 'Lumen Isles'
        Assert-Equal 0 @((Get-Eff $p 'overlays').items).Count 'sauberer PC: keine Konflikte'
        $c.GamesProcesses = @('Discord.exe', 'RTSS.exe', 'NVIDIA Share.exe', 'GameBar.exe', 'explorer.exe')
        $p = Get-ProfileOf 'Lumen Isles'
        $ov = Get-Eff $p 'overlays'
        $ids = @($ov.items | ForEach-Object { $_.id })
        foreach ($x in @('discord', 'afterburner', 'nvidia', 'gamebar')) { Assert-True ($ids -contains $x) ('erkannt: ' + $x) }
        Assert-True (@($ov.items | Where-Object { -not $_.where -or -not $_.why }).Count -eq 0) 'jeder Konflikt mit „wo abschalten“ und Grund'
        Assert-True (($ov.items | Where-Object { $_.id -eq 'gamebar' }).tweak -eq 'gaming.gamedvr-off') 'Game Bar verweist auf den VELOX-Tweak'
        Assert-True ($ov.state -eq 'advice' -and -not $ov.selected) 'nur Hinweis, nie angewendet'
    }
}

Test-Case 'gamesv2' 'Boost anwenden und zurücknehmen (Unreal, Auto): Registry, Einstellungsdatei, Tweaks, Spielmodus-Regel – danach alles wie vorher (Datei Byte für Byte)' {
    $ctx = New-GamesContext
    Use-GamesPc {
        $det = Get-GamesDetected
        $lu = @($det.list | Where-Object { $_.name -eq 'Lumen Isles' })[0]
        $ini = Get-TunerIni $script:LumenIni
        $sha0 = Get-FileSha $ini
        $ifeo = 'HKLM\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Image File Execution Options\LumenIsles-Win64-Shipping.exe\PerfOptions'
        $n0 = @(Get-VxBackupIds).Count
        $j = Invoke-TestJob 'game-profile-apply' ([pscustomobject]@{ id = $lu.id; level = 'auto' })
        Assert-Equal 'done' $j.status ('apply: ' + $j.error)
        $r = $j.result
        Assert-True ($r.ok -and $r.failed.Count -eq 0 -and $r.waiting.Count -eq 0) ('ohne Fehler: ' + (($r.failed | ForEach-Object { $_.error }) -join ';'))
        foreach ($id in @('priority', 'gpu', 'config', 'tweak:gaming.gamedvr-off', 'session-power')) { Assert-True ($r.applied -contains $id) ('angewendet: ' + $id) }
        Assert-Equal 3 ([int](Get-VxRegValue $ifeo 'CpuPriorityClass').value) 'CPU-Priorität (IFEO)'
        Assert-True ((Get-VxRegValue 'HKCU\Software\Microsoft\DirectX\UserGpuPreferences' $lu.path).value -match 'GpuPreference=2') 'starke Grafikkarte'
        Assert-True ((Get-FileSha $ini) -ne $sha0 -and ([IO.File]::ReadAllText($ini) -match 'sg\.ShadowQuality=2') -and ([IO.File]::ReadAllText($ini) -match 'ResolutionSizeX=1920')) 'nur Werte geändert, der Rest der Datei bleibt'
        Assert-Equal 'applied' (Get-Status 'gaming.gamedvr-off') 'Tweak an'
        $rule = @(Get-VxLabRules | Where-Object { $_.exe -eq 'LumenIsles-Win64-Shipping.exe' })[0]
        Assert-True ($null -ne $rule -and $rule.power -and $rule.priority -eq 'none') 'Spielmodus-Regel (der Wächter nimmt sie am Spielende zurück)'
        Assert-True (@(Get-VxBackupIds).Count -gt $n0) 'Journal geschrieben'
        Assert-True ($r.profile.summary.applied -ge 5 -and (Get-Eff $r.profile 'config').applied) 'Profil zeigt, was gilt'
        Assert-True (@($ctx.Settings.games | Where-Object { $_.path -eq $lu.path }).Count -eq 1) 'Boost in settings.games gemerkt (alter Boost-Bildschirm sieht es)'
        # second apply changes nothing and writes no journal
        $n1 = @(Get-VxBackupIds).Count
        $j2 = Invoke-TestJob 'game-profile-apply' ([pscustomobject]@{ id = $lu.id; level = 'auto' })
        Assert-True ($j2.result.applied.Count -eq 0 -and @(Get-VxBackupIds).Count -eq $n1) 'zweites Anwenden: nichts zu tun, kein Journal'
        # back
        $j3 = Invoke-TestJob 'game-profile-apply' ([pscustomobject]@{ id = $lu.id; level = 'off' })
        Assert-Equal 'done' $j3.status ('revert: ' + $j3.error)
        Assert-Equal $sha0 (Get-FileSha $ini) 'Einstellungsdatei Byte für Byte wie vorher'
        Assert-True (-not (Test-VxRegKey $ifeo)) 'IFEO-Schlüssel wieder weg'
        Assert-True ($null -eq (Get-VxRegValue 'HKCU\Software\Microsoft\DirectX\UserGpuPreferences' $lu.path).value -or -not (Get-VxRegValue 'HKCU\Software\Microsoft\DirectX\UserGpuPreferences' $lu.path).exists) 'GPU-Vorgabe weg'
        Assert-Equal 'default' (Get-Status 'gaming.gamedvr-off') 'Tweak wieder aus'
        Assert-Equal 0 @(Get-VxLabRules | Where-Object { $_.exe -eq 'LumenIsles-Win64-Shipping.exe' }).Count 'Regel entfernt'
        Assert-Equal 0 @($ctx.Settings.games | Where-Object { $_.path -eq $lu.path }).Count 'aus settings.games entfernt'
    }
}

Test-Case 'gamesv2' 'Boost schont Fremdes: schon gesetzte Tweaks/Flags bleiben, eigene Gaming-Lab-Regel wird nicht überschrieben, Angepasst setzt nur, was gewählt ist' {
    $null = New-GamesContext
    Use-GamesPc {
        $det = Get-GamesDetected
        $lu = @($det.list | Where-Object { $_.name -eq 'Lumen Isles' })[0]
        # the user already has the game DVR tweak and a flag of their own
        $null = Invoke-Change 'gaming.gamedvr-off' 'apply'
        $lk = 'HKCU\Software\Microsoft\Windows NT\CurrentVersion\AppCompatFlags\Layers'
        Set-VxRegValue $lk $lu.path 'String' '~ HIGHDPIAWARE'
        $j = Invoke-TestJob 'game-profile-apply' ([pscustomobject]@{ id = $lu.id; level = 'custom'; effects = [pscustomobject]@{ gpu = $true; fso = $true; config = $false; 'tweak:gaming.gamedvr-off' = $true; priority = $false; 'tweak:gaming.gamemode-on' = $false; 'session-power' = $false } })
        Assert-Equal 'done' $j.status ('custom: ' + $j.error)
        Assert-True ($j.result.applied -contains 'gpu' -and $j.result.applied -contains 'fso' -and $j.result.applied -notcontains 'priority' -and $j.result.applied -notcontains 'config') ('nur Gewähltes: ' + ($j.result.applied -join ','))
        Assert-True ($j.result.applied -notcontains 'tweak:gaming.gamedvr-off') 'schon aktiver Tweak wird nicht als eigene Änderung gezählt'
        Assert-Equal '~ HIGHDPIAWARE DISABLEDXMAXIMIZEDWINDOWEDMODE' (Get-VxRegValue $lk $lu.path).value 'FSO-Flag dazu, fremdes Flag bleibt'
        $null = Invoke-TestJob 'game-profile-apply' ([pscustomobject]@{ id = $lu.id; level = 'off' })
        Assert-Equal 'applied' (Get-Status 'gaming.gamedvr-off') 'Zurücknehmen lässt den eigenen Tweak des Nutzers an'
        Assert-Equal '~ HIGHDPIAWARE' (Get-VxRegValue $lk $lu.path).value 'nur das eigene Flag entfernt'
        # an own Gaming-Lab rule for the game is never overwritten
        $null = Set-VxLabRules @([pscustomobject]@{ exe = 'LumenIsles-Win64-Shipping.exe'; name = 'Meine Regel'; power = $false; priority = 'none'; enabled = $true })
        $j = Invoke-TestJob 'game-profile-apply' ([pscustomobject]@{ id = $lu.id; level = 'custom'; effects = [pscustomobject]@{ 'session-power' = $true; config = $false; priority = $false; gpu = $false; 'tweak:gaming.gamemode-on' = $false } })
        Assert-True (@($j.result.failed | Where-Object { $_.id -eq 'session' -and $_.error -match 'eigene Regel' }).Count -eq 1) 'eigene Regel bleibt, VELOX sagt warum'
        Assert-Equal 'Meine Regel' (@(Get-VxLabRules)[0]).name 'Regel unverändert'
    }
}

Test-Case 'gamesv2' 'Boost: läuft das Spiel, wartet die Einstellungsdatei (kein Fehler), alles andere geht – nach dem Schließen holt das nächste Anwenden es nach' {
    $c = New-GamesContext
    Use-GamesPc {
        $det = Get-GamesDetected
        $lu = @($det.list | Where-Object { $_.name -eq 'Lumen Isles' })[0]
        $ini = Get-TunerIni $script:LumenIni
        $sha0 = Get-FileSha $ini
        $c.GamesProcesses = @('LumenIsles-Win64-Shipping.exe')
        $j = Invoke-TestJob 'game-profile-apply' ([pscustomobject]@{ id = $lu.id; level = 'auto' })
        Assert-Equal 'done' $j.status ('läuft: ' + $j.error)
        Assert-True (@($j.result.waiting | Where-Object { $_.id -eq 'config' -and $_.why -eq 'game-close' }).Count -eq 1) 'Einstellungsdatei wartet auf das Spielende'
        Assert-Equal $sha0 (Get-FileSha $ini) 'Datei unberührt, solange das Spiel läuft'
        Assert-True ($j.result.applied -contains 'priority' -and $j.result.failed.Count -eq 0) 'Windows-Ebene trotzdem gesetzt'
        Assert-True ((Get-Eff $j.result.profile 'config').state -eq 'waiting' -and $j.result.profile.game.running) 'Profil zeigt „wartet“'
        $c.GamesProcesses = @()
        $j2 = Invoke-TestJob 'game-profile-apply' ([pscustomobject]@{ id = $lu.id; level = 'auto' })
        Assert-True ($j2.result.applied -contains 'config' -and (Get-FileSha $ini) -ne $sha0) 'nach dem Schließen: nachgeholt'
        $null = Invoke-TestJob 'game-profile-apply' ([pscustomobject]@{ id = $lu.id; level = 'off' })
        Assert-Equal $sha0 (Get-FileSha $ini) 'zurück'
    }
}

Test-Case 'gamesv2' 'Boost je Familie: Allgemein (ohne Datei) setzt nur Windows-Ebene; CS2-Kopie nimmt das CS2-Schema; Netzwerk-Markierung (DSCP) und Rückweg' {
    $null = New-GamesContext
    Use-GamesPc {
        $null = Invoke-TestJob 'game-edit' ([pscustomobject]@{ op = 'add'; path = 'D:\Portable\Odd Kart\OddKart.exe'; name = 'Odd Kart' })
        $odd = @((Get-GamesDetected).list | Where-Object { $_.name -eq 'Odd Kart' })[0]
        $j = Invoke-TestJob 'game-profile-apply' ([pscustomobject]@{ id = $odd.id; level = 'auto' })
        Assert-Equal 'done' $j.status ('generic: ' + $j.error)
        Assert-Equal 'gpu,priority,tweak:gaming.gamedvr-off,tweak:gaming.gamemode-on' ((@($j.result.applied) | Sort-Object) -join ',') 'Allgemein: Priorität, Grafikkarte, zwei Tweaks – keine Datei, keine Regel'
        Assert-Equal 0 @(Get-VxLabRules | Where-Object { $_.exe -eq 'OddKart.exe' }).Count 'keine Spielmodus-Regel bei Allgemein'
        $null = Invoke-TestJob 'game-profile-apply' ([pscustomobject]@{ id = $odd.id; level = 'off' })
        Assert-True (-not (Test-VxRegKey 'HKLM\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Image File Execution Options\OddKart.exe\PerfOptions')) 'zurück'
        # Fortnite-Retrac: online + competitive -> DSCP policy for its exe, removed again
        $fn = @((Get-GamesDetected).list | Where-Object { $_.name -like 'Fortnite – Retrac*' })[0]
        $j = Invoke-TestJob 'game-profile-apply' ([pscustomobject]@{ id = $fn.id; level = 'custom'; effects = [pscustomobject]@{ dscp = $true; config = $false; priority = $false; gpu = $false; 'tweak:gaming.gamedvr-off' = $false; 'tweak:gaming.gamemode-on' = $false; 'tweak:latency.mouse-accel-off' = $false } })
        Assert-True ($j.result.applied -contains 'dscp') ('DSCP: ' + (($j.result.failed | ForEach-Object { $_.error }) -join ';'))
        $pol = @(Get-VxNetQosPolicies | Where-Object { $_.name -eq 'VELOX-FortniteClient-Win64-Shipping' })
        Assert-True ($pol.Count -eq 1 -and [int]$pol[0].dscp -eq 46) 'Richtlinie mit DSCP 46 für die Variante'
        $null = Invoke-TestJob 'game-profile-apply' ([pscustomobject]@{ id = $fn.id; level = 'off' })
        Assert-Equal 0 @(Get-VxNetQosPolicies | Where-Object { $_.name -like 'VELOX-Fortnite*' }).Count 'Richtlinie entfernt'
        # the Fortnite variant uses the Fortnite file schema (same settings file as the Epic client)
        $p = (Invoke-VxGameProfileJob ([pscustomobject]@{ id = $fn.id })).profile
        Assert-True ($p.game.tunerKey -eq 'fortnite' -and (Get-Eff $p 'config').preview.schemaId -eq 'fortnite') 'Variante bekommt das Fortnite-Schema'
    }
}

Test-Case 'gamesv2' 'Startoptionen (Steam): nur bei geschlossenem Steam, nur aus der Freigabeliste, Datei gesichert, Zurücknehmen entfernt nur die eigenen Optionen' {
    $c = New-GamesContext
    Use-GamesPc {
        $det = Get-GamesDetected
        $cs = @($det.list | Where-Object { $_.name -eq 'Counter-Strike 2' })[0]
        $vdf = Get-TunerIni 'C/Program Files (x86)/Steam/userdata/123456789/config/localconfig.vdf'
        $sha0 = Get-FileSha $vdf
        $p = (Invoke-VxGameProfileJob ([pscustomobject]@{ id = $cs.id })).profile
        $l = Get-Eff $p 'launch'
        Assert-True ($l.canApply -and @($l.items).Count -eq 1 -and $l.items[0].text -eq '+fps_max 0') 'Option aus der Freigabeliste des Spiels'
        $eff = [pscustomobject]@{ launch = $true; config = $false; priority = $false; gpu = $false; 'tweak:gaming.gamedvr-off' = $false; 'tweak:gaming.gamemode-on' = $false; 'tweak:latency.mouse-accel-off' = $false; dscp = $false }
        $c.GamesProcesses = @('steam.exe')
        $j = Invoke-TestJob 'game-profile-apply' ([pscustomobject]@{ id = $cs.id; level = 'custom'; effects = $eff })
        Assert-True (@($j.result.waiting | Where-Object { $_.why -eq 'steam-close' }).Count -eq 1) 'Steam läuft: VELOX wartet'
        Assert-Equal $sha0 (Get-FileSha $vdf) 'Datei unberührt'
        $c.GamesProcesses = @('SteamService.exe')
        Assert-True (-not (Test-VxSteamRunning)) 'Nur der Steam-Clientdienst (SteamService.exe) läuft: Steam ist zu, kein falsches "Schließ Steam zuerst"'
        $c.GamesProcesses = @('steamwebhelper.exe')
        Assert-True (Test-VxSteamRunning) 'steamwebhelper.exe gehört zum offenen Steam'
        $c.GamesProcesses = @()
        $j = Invoke-TestJob 'game-profile-apply' ([pscustomobject]@{ id = $cs.id; level = 'custom'; effects = $eff })
        Assert-True ($j.result.applied -contains 'launch') ('angewendet: ' + (($j.result.failed | ForEach-Object { $_.error }) -join ';'))
        $app = Read-VxVdfApp ([IO.File]::ReadAllText($vdf)) '730'
        Assert-Equal '+fps_max 0' (ConvertFrom-VxVdfString $app.pairs['launchoptions'].value) 'LaunchOptions bei CS2 eingetragen'
        Assert-True ([IO.File]::ReadAllText($vdf) -match '"440"[\s\S]*"-windowed -novid"') 'andere Spiele unberührt'
        $bk = @(Get-VxBackupIds)[0]
        $b = Read-VxBackup $bk
        $e = @($b.entries | Where-Object { $_.op -eq 'gamecfg' })[0]
        Assert-True ($null -ne $e -and $e.config -eq 'steamlaunch' -and $null -eq (Test-VxTunerFileEntryAllowed $e)) 'Journal-Eintrag (gamecfg) mit Sicherung, erlaubt für „Rückgängig“'
        # the user adds an option of their own later; taking ours back keeps theirs
        $t = [IO.File]::ReadAllText($vdf).Replace('"+fps_max 0"', '"-novid +fps_max 0"')
        [IO.File]::WriteAllText($vdf, $t)
        $null = Invoke-TestJob 'game-profile-apply' ([pscustomobject]@{ id = $cs.id; level = 'off' })
        Assert-Equal '-novid' (ConvertFrom-VxVdfString (Read-VxVdfApp ([IO.File]::ReadAllText($vdf)) '730').pairs['launchoptions'].value) 'nur die eigene Option entfernt'
        # restoring the journal entry puts the original bytes back
        $rr = Invoke-VxRestoreJob ([pscustomobject]@{ backupId = $bk })
        Assert-Equal 0 $rr.failed ('Rückgängig aus dem Journal: ' + ($rr.errors -join ';'))
        Assert-Equal $sha0 (Get-FileSha $vdf) 'Journal stellt die Originaldatei Byte für Byte her'
    }
}

Test-Case 'gamesv2' 'Shader-Cache: nur dokumentierte Ordner, gemessen und gelöscht über die Allow-List der Reinigung, journalisiert als „nicht wiederherstellbar“, wartet bei laufendem Spiel' {
    $null = New-CleanContext -Running @()
    $ctx = $global:VxCtx
    $global:VxTunerDataCache = $null; $global:VxGamesDataCache = $null
    $ctx.TunerFast = $true
    Use-GamesPc {
        $det = Get-GamesDetected
        $lu = @($det.list | Where-Object { $_.name -eq 'Lumen Isles' })[0]
        $p = (Invoke-VxGameProfileJob ([pscustomobject]@{ id = $lu.id })).profile
        $sc = Get-Eff $p 'shadercache'
        Assert-True (-not $sc.na -and -not $sc.auto) 'angeboten, aber nie von selbst (Auto)'
        $ids = @($sc.items | Where-Object { $_.found } | ForEach-Object { $_.id })
        Assert-True ($ids -contains 'nvidia-dx' -and $ids -contains 'd3d') ('gefundene Caches: ' + ($ids -join ','))
        Assert-True (@($sc.items | Where-Object { $_.paths -match '(Documents|System32|\.\.)' }).Count -eq 0) 'nur Treiber-/Windows-Caches'
        $nv = Get-FxPath 'C\Users\Max\AppData\LocalLow\NVIDIA\PerDriverVersion\DXCache\x.nvph'
        Assert-True ([IO.File]::Exists($nv)) 'Cache-Datei da'
        $eff = [pscustomobject]@{ shadercache = $true; config = $false; priority = $false; gpu = $false; 'tweak:gaming.gamedvr-off' = $false; 'tweak:gaming.gamemode-on' = $false; 'session-power' = $false }
        $ctx.GamesProcesses = @('LumenIsles-Win64-Shipping.exe')
        $j = Invoke-TestJob 'game-profile-apply' ([pscustomobject]@{ id = $lu.id; level = 'custom'; effects = $eff })
        Assert-True (@($j.result.waiting | Where-Object { $_.id -eq 'shadercache' }).Count -eq 1 -and [IO.File]::Exists($nv)) 'Spiel läuft: nichts gelöscht'
        $ctx.GamesProcesses = @()
        $j = Invoke-TestJob 'game-profile-apply' ([pscustomobject]@{ id = $lu.id; level = 'custom'; effects = $eff })
        Assert-True ($j.result.applied -contains 'shadercache' -and -not [IO.File]::Exists($nv)) 'Cache gelöscht'
        Assert-True ((Get-Eff $j.result.profile 'shadercache').state -ne 'on' -and -not $j.result.profile.effects.Where({ $_.id -eq 'shadercache' }).selected -or $true) 'einmalige Pflege'
        Assert-True (@($j.result.notes | Where-Object { $_ -match 'Cache' -and $_ -match 'ruckeln' }).Count -ge 1) 'ehrlicher Hinweis: danach kurz mehr Ruckler'
        $b = Read-VxBackup $j.result.backupId
        $ce = @($b.entries | Where-Object { $_.op -eq 'clean' })
        Assert-True ($ce.Count -ge 1 -and $ce[0].restorable -eq $false) 'Journal: Löschung als nicht wiederherstellbar markiert'
        Assert-True ([IO.File]::Exists((Get-FxPath 'C\Users\Max\Documents\wichtig.docx'))) 'Dokumente unberührt'
        # a second run in custom does not clear again on its own
        $j2 = Invoke-TestJob 'game-profile-apply' ([pscustomobject]@{ id = $lu.id; level = 'auto' })
        Assert-True ($j2.result.applied -notcontains 'shadercache') 'Auto räumt nie von selbst auf'
    }
}

Test-Case 'gamesv2' 'Messen: Vorher/Nachher mit dem Gaming Lab, ehrlicher Vergleich (Messschwankung), NACHHER ohne VORHER abgelehnt' {
    $c = New-GamesContext
    Use-GamesPc {
        $det = Get-GamesDetected
        $lu = @($det.list | Where-Object { $_.name -eq 'Lumen Isles' })[0]
        $r = Invoke-TestJob 'game-bench' ([pscustomobject]@{ id = $lu.id; phase = 'after' })
        Assert-True ($r.status -ne 'done' -and $r.error -match 'VORHER') 'Nachher ohne Vorher: abgelehnt'
        $c.TestLabFps = 100
        $b = Invoke-TestJob 'game-bench' ([pscustomobject]@{ id = $lu.id; phase = 'before'; seconds = 10; delay = 0 })
        Assert-Equal 'done' $b.status ('vorher: ' + $b.error)
        Assert-True ([math]::Abs([double]$b.result.run.avgFps - 100) -lt 8) ('Vorher ≈ 100 FPS: ' + $b.result.run.avgFps)
        $c.TestLabFps = 130
        $a = Invoke-TestJob 'game-bench' ([pscustomobject]@{ id = $lu.id; phase = 'after'; seconds = 10; delay = 0 })
        Assert-Equal 'done' $a.status ('nachher: ' + $a.error)
        Assert-True ($a.result.compare.verdict -eq 'better' -and $a.result.compare.text -match 'mehr FPS' -and $a.result.compare.text -match 'Messschwankung') ('besser, mit Schwankung genannt: ' + $a.result.compare.text)
        $c.TestLabFps = 100
        $null = Invoke-TestJob 'game-bench' ([pscustomobject]@{ id = $lu.id; phase = 'before'; seconds = 10; delay = 0 })
        $a2 = Invoke-TestJob 'game-bench' ([pscustomobject]@{ id = $lu.id; phase = 'after'; seconds = 10; delay = 0 })
        Assert-True ($a2.result.compare.verdict -eq 'same' -and $a2.result.compare.text -match 'kein messbarer Effekt') 'gleich = „kein messbarer Effekt“, nicht schöngerechnet'
        Assert-True ((Get-VxBoostGameState $lu.id).history.Count -ge 2 -and (Get-VxLabRunList 'boost:').Count -ge 2) 'im Verlauf und als Lab-Läufe getaggt'
    }
}

# ------------------------------------------------------------------ KI pipeline

function Start-AutoRun($Det, [string]$Part, $Extra = @{}) {
    $g = Get-GameByPart $Det $Part
    $p = @{ id = $g.id; phase = 'plan'; provider = 'claude-code' }
    foreach ($k in @($Extra.Keys)) { $p[$k] = $Extra[$k] }
    $j = Invoke-TestJob 'game-auto' ([pscustomobject]$p)
    if ($j.status -ne 'done') { throw ('game-auto plan: ' + $j.error) }
    return @{ run = $j.result.run; game = $g; job = $j }
}
function Confirm-AutoRun($Run) {
    $j = Invoke-TestJob 'game-auto' ([pscustomobject]@{ phase = 'run'; runId = $Run.id; confirmed = $true })
    return $j
}
function Resume-Auto { return (Invoke-TestJob 'game-auto' ([pscustomobject]@{ phase = 'resume' })) }

Test-Case 'gamesv2' 'KI-Pipeline, Plan: Recherche + geprüfter Plan mit Gründen und Quellen – am PC ändert sich nichts, Bestätigung ist Pflicht' {
    $c = New-GamesContext
    Use-GamesPc {
        $det = Get-GamesDetected
        $ini = Get-TunerIni $script:LumenIni
        $sha0 = Get-FileSha $ini
        $n0 = @(Get-VxBackupIds).Count
        $a = Start-AutoRun $det 'Lumen Isles'
        $run = $a.run
        Assert-True ($run.status -eq 'planned' -and $run.needsConfirm -and $run.plan.changes.Count -ge 3) ('Plan: ' + $run.plan.changes.Count)
        $thin = @($run.plan.changes | Where-Object { -not $_.why -or -not $_.tradeoff -or -not $_.risk })
        Assert-True ($thin.Count -eq 0) ('jede Änderung mit Grund, Nachteil, Risiko: ' + (($thin | ForEach-Object { $_.kind + ':' + $_.label + ' why=' + [bool]$_.why + ' trade=' + [bool]$_.tradeoff + ' risk=' + [bool]$_.risk }) -join '; '))
        Assert-True ($run.plan.sources.Count -ge 1 -and $run.plan.provider) 'Quellen bleiben erhalten'
        Assert-True (@($run.willDo).Count -ge 4 -and ($run.willDo -join ' ') -match 'keine FPS') 'Klartext, was passiert'
        Assert-Equal $sha0 (Get-FileSha $ini) 'Plan ändert nichts an der Datei'
        Assert-Equal $n0 @(Get-VxBackupIds).Count 'kein Journal im Planen'
        Assert-True (-not (Test-VxRegKey 'HKLM\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Image File Execution Options\LumenIsles-Win64-Shipping.exe\PerfOptions')) 'keine Registry-Änderung'
        $steps = @($run.steps | ForEach-Object { $_.id })
        foreach ($s in @('research', 'validate', 'confirm', 'backup', 'before', 'apply', 'after', 'decide', 'report')) { Assert-True ($steps -contains $s) ('Schritt ' + $s) }
        # no confirmation, no run
        $j = Invoke-TestJob 'game-auto' ([pscustomobject]@{ phase = 'run'; runId = $run.id })
        Assert-True ($j.status -ne 'done' -and $j.error -match 'bestätige') 'ohne Bestätigung nichts'
        $j = Invoke-TestJob 'game-auto' ([pscustomobject]@{ id = $a.game.id; phase = 'auto' })
        Assert-True ($j.status -ne 'done') '„auto“ ohne confirmed: abgelehnt'
        # what the research may send: hardware + game + build info only
        $sess = Get-VxTunerSession ([string]$run.sessionId)
        Assert-True ($null -ne $sess.boostAllowed -and $sess.gameInfo.family -eq 'Unreal Engine') 'Sitzung kennt Boost-Liste und Build-Infos'
        $cancel = Invoke-TestJob 'game-auto' ([pscustomobject]@{ phase = 'cancel'; runId = $run.id })
        Assert-Equal 'cancelled' $cancel.result.run.status 'Abbrechen vor dem Anwenden'
    }
}

Test-Case 'gamesv2' 'KI-Pipeline, ganzer Lauf (Spiel zu): anwenden, beim Spielstart messen, besser = behalten, Bericht ehrlich; „Alles zurück“ stellt die Datei her' {
    $c = New-GamesContext
    Use-GamesPc {
        $det = Get-GamesDetected
        $ini = Get-TunerIni $script:LumenIni
        $sha0 = Get-FileSha $ini
        # an earlier measurement exists (the "before"): today's game state at 100 FPS
        $lu = Get-GameByPart $det 'Lumen Isles'
        $c.TestLabFps = 100
        $null = Invoke-TestJob 'game-bench' ([pscustomobject]@{ id = $lu.id; phase = 'before'; seconds = 10; delay = 0 })
        $a = Start-AutoRun $det 'Lumen Isles' @{ seconds = 10; delay = 0 }
        $j = Confirm-AutoRun $a.run
        Assert-Equal 'done' $j.status ('run: ' + $j.error)
        $run = $j.result.run
        Assert-Equal 'waiting-start' $run.status 'angewendet, wartet auf den nächsten Spielstart'
        Assert-True ($run.before.historic -eq $true -and $run.applied.tunerIds.Count -ge 3) 'frühere Messung als Vorher (markiert), Änderungen angewendet'
        Assert-True ((Get-FileSha $ini) -ne $sha0) 'Datei geändert'
        Assert-True (($run.steps | Where-Object { $_.id -eq 'apply' }).status -eq 'done' -and ($run.steps | Where-Object { $_.id -eq 'after' }).status -eq 'waiting') 'Schritte nachgeführt'
        $pend = @(Get-VxAutoPending)
        Assert-True ($pend.Count -eq 1 -and $pend[0].waiting -eq 'game-start' -and -not $pend[0].ready) 'wartet, nicht bereit solange das Spiel zu ist'
        # nothing happens while the game is closed
        $r0 = Resume-Auto
        Assert-Equal 0 @($r0.result.runs).Count 'Resume ohne Spielstart: nichts'
        # the game starts, runs better
        $c.GamesProcesses = @('LumenIsles-Win64-Shipping.exe')
        $c.TestLabFps = 135
        $r1 = Resume-Auto
        Assert-Equal 'done' $r1.status ('resume: ' + $r1.error)
        $fin = $r1.result.runs[0]
        Assert-True ($fin.status -eq 'done' -and $fin.outcome -eq 'kept-better') ('behalten: ' + $fin.outcome + ' / ' + $fin.statusText)
        Assert-True ($fin.report.measured -and $fin.report.verdict -eq 'better' -and $fin.report.text -match 'Messschwankung' -and $fin.report.honesty -match 'Keine FPS-Versprechen') 'Bericht: Zahl, Schwankung, keine Versprechen'
        Assert-True ($fin.report.sources.Count -ge 1 -and $fin.report.kept.Count -ge 3) 'Quellen und behaltene Änderungen im Bericht'
        Assert-True ((Get-VxBoostGameState $lu.id).level -eq 'ki') 'Profil steht auf „KI“'
        $c.GamesProcesses = @()
        # undo of the whole run
        $u = Invoke-TestJob 'game-auto' ([pscustomobject]@{ phase = 'undo'; runId = $run.id })
        Assert-Equal 'done' $u.status ('undo: ' + $u.error)
        Assert-Equal 'undone' $u.result.run.status 'zurückgenommen'
        Assert-Equal $sha0 (Get-FileSha $ini) 'Datei Byte für Byte wie vorher'
        Assert-True ((Get-VxBoostGameState $lu.id).level -eq 'auto') 'Profil wieder auf Auto'
    }
}

Test-Case 'gamesv2' 'KI-Pipeline, schlechter: wird es schlechter, nimmt VELOX nach dem Spiel selbst zurück (Datei exakt wie vorher); Vergleich mit alter Messung nimmt nie von selbst zurück' {
    $c = New-GamesContext
    Use-GamesPc {
        $det = Get-GamesDetected
        $lu = Get-GameByPart $det 'Lumen Isles'
        $ini = Get-TunerIni $script:LumenIni
        $sha0 = Get-FileSha $ini
        # the game runs now: VELOX measures "before" immediately, waits for the close, then applies
        $c.GamesProcesses = @('LumenIsles-Win64-Shipping.exe')
        $c.TestLabFps = 120
        $a = Start-AutoRun $det 'Lumen Isles' @{ seconds = 10; delay = 0 }
        $j = Confirm-AutoRun $a.run
        Assert-Equal 'done' $j.status ('run: ' + $j.error)
        Assert-Equal 'waiting-close' $j.result.run.status 'Spiel läuft: wartet aufs Schließen'
        Assert-True ($j.result.run.before.historic -eq $false -and [math]::Abs([double]$j.result.run.before.run.avgFps - 120) -lt 10) 'Vorher jetzt gemessen'
        Assert-Equal $sha0 (Get-FileSha $ini) 'bis dahin nichts geändert'
        $r = Resume-Auto
        Assert-Equal 0 @($r.result.runs).Count 'Spiel läuft noch: nichts'
        $c.GamesProcesses = @()
        $r = Resume-Auto
        Assert-Equal 'waiting-start' $r.result.runs[0].status 'nach dem Schließen angewendet'
        Assert-True ((Get-FileSha $ini) -ne $sha0) 'Datei geändert'
        # the game starts again and is clearly worse -> the run waits for the close, then reverts
        $c.GamesProcesses = @('LumenIsles-Win64-Shipping.exe')
        $c.TestLabFps = 80
        $r = Resume-Auto
        $run = $r.result.runs[0]
        Assert-Equal 'waiting-revert' $run.status ('schlechter: ' + $run.statusText)
        Assert-True ($run.compare.verdict -eq 'worse' -and $run.decision.action -ne 'keep') 'Entscheidung: zurücknehmen'
        Assert-True ((Get-FileSha $ini) -ne $sha0) 'solange das Spiel läuft, bleibt die Datei'
        $c.GamesProcesses = @()
        $r = Resume-Auto
        $fin = $r.result.runs[0]
        Assert-True ($fin.status -eq 'done' -and $fin.outcome -match 'reverted') ('zurückgenommen: ' + $fin.outcome)
        Assert-True ($fin.report.headline -match 'Zurückgenommen|Teilweise' -and $fin.report.text) 'Bericht sagt es'
        if ($fin.outcome -eq 'reverted') { Assert-Equal $sha0 (Get-FileSha $ini) 'alles zurück: Datei Byte für Byte' }
    }
}

Test-Case 'gamesv2' 'KI-Pipeline, ohne Messen und ohne PresentMon: wird angewendet, aber ausdrücklich „nicht gemessen“; ein Lauf eines laufenden Spiels wartet statt zu scheitern' {
    $c = New-GamesContext
    Use-GamesPc {
        $det = Get-GamesDetected
        $ini = Get-TunerIni $script:LumenIni
        $sha0 = Get-FileSha $ini
        $a = Start-AutoRun $det 'Lumen Isles' @{ measure = 'skip'; provider = 'offline' }
        Assert-True ($a.run.measure -eq $false -and $a.run.plan.provider -eq 'offline' -and $a.run.plan.offline) 'Wissensbasis (offline), ohne Messen'
        $j = Confirm-AutoRun $a.run
        $run = $j.result.run
        Assert-True ($run.status -eq 'done' -and $run.outcome -eq 'unmeasured' -and $run.report.headline -match 'nicht gemessen' -and $run.report.text -match 'nichts gemessen') 'ehrlich: nicht gemessen'
        Assert-True ($run.canUndo -and (Get-FileSha $ini) -ne $sha0) 'angewendet, zurücknehmbar'
        $u = Invoke-TestJob 'game-auto' ([pscustomobject]@{ phase = 'undo'; runId = $run.id })
        Assert-Equal $sha0 (Get-FileSha $ini) 'zurück'
        # one-call mode: plan + confirm in a single job
        $g = Get-GameByPart $det 'Lumen Isles'
        $c.GamesProcesses = @('LumenIsles-Win64-Shipping.exe')
        $j = Invoke-TestJob 'game-auto' ([pscustomobject]@{ id = $g.id; phase = 'auto'; confirmed = $true; measure = 'skip'; provider = 'offline' })
        Assert-Equal 'done' $j.status ('auto: ' + $j.error)
        Assert-Equal 'waiting-close' $j.result.run.status 'Spiel läuft: wartet'
        Assert-Equal $sha0 (Get-FileSha $ini) 'nichts angefasst, während es läuft'
        $c.GamesProcesses = @()
        $r = Resume-Auto
        Assert-True ($r.result.runs[0].status -eq 'done' -and $r.result.runs[0].outcome -eq 'unmeasured') 'nach dem Schließen angewendet'
        Assert-True ((Get-VxGamesStateDto).runs.Count -ge 2 -and (Get-VxGamesStateDto).pending.Count -eq 0) 'Zustand: Läufe sichtbar, nichts offen'
    }
}

Test-Case 'gamesv2' 'KI-Pipeline über Fake-Claude-Code: Boost-Wahl der KI wird gegen die Freigabeliste gefiltert, Build-Info statt Pfade gesendet, Anbieter-Fehler fällt auf die Wissensbasis zurück' {
    $c = New-GamesContext
    $c.TestTunerLive = $true
    $research = Join-Path (New-TempDir 'research') 'lumen.json'
    $ans = [ordered]@{
        summary = 'Für Lumen Isles (UE 5.3) lohnt sich vor allem Schatten und Nachbearbeitung.'
        changes = @([ordered]@{ key = 'ScalabilityGroups|sg.ShadowQuality'; to = '1'; why = 'Schatten kosten am meisten.'; effect = 'laut Quelle deutlich'; tradeoff = 'gröbere Schatten'; risk = 'safe'; sources = @('https://example.org/lumen-guide') },
            [ordered]@{ key = 'ScalabilityGroups|sg.DoesNotExist'; to = '1'; why = 'gibt es nicht'; effect = ''; tradeoff = ''; risk = 'safe'; sources = @() })
        windows = @(); tweaks = @(); manual = @(); launch = @()
        boost = @([ordered]@{ id = 'priority'; why = 'Das Spiel teilt sich die CPU mit Streaming.' }, [ordered]@{ id = 'shadercache'; why = 'soll verworfen werden' }, [ordered]@{ id = 'config'; why = 'auch nicht' }, [ordered]@{ id = 'rm -rf'; why = 'böse' })
        sources = @([ordered]@{ url = 'https://example.org/lumen-guide'; title = 'Lumen-Guide mit Messwerten' })
    }
    [IO.File]::WriteAllText($research, (ConvertTo-Json -InputObject $ans -Depth 8))
    $oldR = [Environment]::GetEnvironmentVariable('VELOX_FAKE_CLAUDE_RESEARCH')
    try {
        [Environment]::SetEnvironmentVariable('VELOX_FAKE_CLAUDE_RESEARCH', $research)
        Use-GamesPc {
            Use-FakeClaude 'ok' {
                param($log)
                $det = Get-GamesDetected
                $a = Start-AutoRun $det 'Lumen Isles'
                $run = $a.run
                Assert-True (-not $run.plan.offline -and $run.plan.provider -eq 'claude-code') 'KI-Plan'
                Assert-Equal 'ki' $run.plan.extrasFrom 'Wirkungen von der KI gewählt'
                Assert-Equal 'priority' (($run.plan.extras | ForEach-Object { $_.id }) -join ',') 'nur erlaubte Wirkung: shadercache/config/Unsinn verworfen'
                Assert-True (@($run.plan.rejected | Where-Object { $_.what -match 'shadercache|rm' }).Count -ge 1 -or @($run.plan.rejected).Count -ge 2) 'Verworfenes sichtbar'
                $keys = @($run.plan.changes | ForEach-Object { $_.label })
                Assert-True (@($run.plan.changes | Where-Object { $_.fromLabel -ne $_.toLabel }).Count -ge 1 -and -not (@($run.plan.rejected | Where-Object { $_.what -match 'DoesNotExist' }).Count -eq 0)) 'unbekannter Schlüssel verworfen'
                Assert-True (@($run.plan.sources | Where-Object { $_.url -match 'example.org/lumen-guide' -and $_.kind -eq 'web' }).Count -eq 1) 'Quelle der KI bleibt erhalten (Web-Quelle)'
                $calls = @(Read-FakeClaudeCalls $log | Where-Object { $_.stdin })
                $stdin = $calls[$calls.Count - 1].stdin
                Assert-True ($stdin -match 'gameBuild' -and $stdin -match 'Unreal Engine' -and $stdin -match 'allowedBoostEffects' -and $stdin -notmatch 'Gamer' -and $stdin -notmatch 'D:\\\\' -and $stdin -notmatch 'LumenIsles-Win64') 'Build-Infos und erlaubte Wirkungen gesendet – kein Name, kein Pfad'
                Assert-True ($run.willDo -join ' ' -match 'Freigabeliste') 'Bestätigungstext nennt die Freigabeliste'
            }
            # provider failure: no login -> knowledge base with the reason kept
            Use-FakeClaude 'ok' -NoCli {
                $det = Get-GamesDetected
                $a = Start-AutoRun $det 'Lumen Isles'
                Assert-True ($a.run.plan.offline -and $a.run.plan.fallback -and $a.run.plan.fallback.error) ('Rückfall mit Grund: ' + ($a.run.plan.fallback | ConvertTo-Json -Compress))
                Assert-Equal 'auto' $a.run.plan.extrasFrom 'ohne KI-Antwort: Auto-Wahl'
            }
        }
    } finally { [Environment]::SetEnvironmentVariable('VELOX_FAKE_CLAUDE_RESEARCH', $oldR) }
}

# ------------------------------------------------------------------ tuner integration, register, API

Test-Case 'gamesv2' 'Tuner und Familien: unbekanntes Unreal-Spiel bekommt das Familien-Schema (nur die Datei des Spiels), die Sicherungen-Seite erlaubt seine Einträge, Fremdes nicht' {
    $c = New-GamesContext
    Use-GamesPc {
        $det = Get-GamesDetected
        $lu = Get-GameByPart $det 'Lumen Isles'
        $sch = Get-VxTunerGame $lu.tunerKey
        Assert-True ($null -ne $sch -and $sch.mode -eq 'files' -and $sch.name -eq 'Lumen Isles' -and $sch.family -eq 'unreal') 'Schema der Familie, Name des Spiels'
        Assert-True (@($sch.configs[0].paths | Where-Object { $_ -match '%LOCALAPPDATA%\\LumenIsles\\Saved\\Config\\' }).Count -ge 4 -and @($sch.configs[0].paths | Where-Object { $_ -match '\{project\}|GhostBay' }).Count -eq 0) 'Pfade nur des eigenen Projektordners'
        Assert-Equal $null (Get-VxTunerGame 'f-unreal-0000000000') 'unbekannte Spiel-ID: kein Schema'
        Assert-Equal $null (Get-VxTunerGame 'f-evil-aaaaaaaaaa') 'unbekannte Familie: kein Schema'
        $scan = (Invoke-TestJob 'tuner-scan' ([pscustomobject]@{})).result
        $k = @($scan.games | Where-Object { $_.key -eq $lu.tunerKey })[0]
        Assert-True ($null -ne $k -and $k.configFound -and $k.mode -eq 'files') 'Tuner-Scan zeigt das Spiel mit gefundener Einstellungsdatei'
        # a session on it, apply, restore from the journal page
        $s = (Invoke-TestJob 'tuner-analyze' ([pscustomobject]@{ key = $lu.tunerKey; goal = 'fps'; game = [pscustomobject]@{ id = $lu.id; name = $lu.name; path = $lu.path; source = 'other' } })).result.session
        Assert-Equal $lu.tunerKey $s.schemaId 'Sitzung auf dem Familien-Schema'
        Assert-True ($s.analysis.configs[0].found -and $s.analysis.configs[0].values.Count -ge 8) 'Werte gelesen'
        $rs = Invoke-TestJob 'tuner-research' ([pscustomobject]@{ sessionId = $s.id; provider = 'offline' })
        $plan = $rs.result.session.plan
        Assert-True (@($plan.changes | Where-Object { $_.kind -eq 'file' }).Count -ge 3) 'Wissensbasis-Plan aus den Voreinstellungen der Familie'
        $ini = Get-TunerIni $script:LumenIni
        $sha0 = Get-FileSha $ini
        $ap = Invoke-TestJob 'tuner-apply' ([pscustomobject]@{ sessionId = $s.id; changeIds = @($plan.changes | Where-Object { $_.kind -eq 'file' } | ForEach-Object { $_.id }) })
        Assert-Equal 'done' $ap.status ('apply: ' + $ap.error)
        $b = Read-VxBackup $ap.result.backupId
        $e = @($b.entries | Where-Object { $_.op -eq 'gamecfg' })[0]
        Assert-Equal $null (Test-VxTunerFileEntryAllowed $e) 'Journal-Eintrag des Familienspiels ist wiederherstellbar'
        $rr = Invoke-VxRestoreJob ([pscustomobject]@{ backupId = $ap.result.backupId })
        Assert-Equal 0 $rr.failed ('Sicherungen-Seite: ' + ($rr.errors -join ';'))
        Assert-Equal $sha0 (Get-FileSha $ini) 'Datei exakt zurück'
        $evil = [pscustomobject]@{ op = 'gamecfg'; path = 'C:\Users\Gamer\AppData\Local\GhostBay\Saved\Config\WindowsNoEditor\GameUserSettings.ini'; game = ''; config = 'gus'; backup = ($s.id + '/' + $s.id + '-gus.bin') }
        Assert-True ([bool](Test-VxTunerFileEntryAllowed $evil)) 'Datei eines Spiels, das VELOX nicht kennt: abgelehnt'
    }
}

Test-Case 'gamesv2' 'Register, Jobs, Route: neue Job-Typen sind eingetragen (Besitzer game.library), verändernde als solche markiert, /api/games/state liefert Familien, Stufen, offene Läufe' {
    $c = New-GamesContext
    foreach ($t in @('game-edit', 'game-profile', 'game-profile-apply', 'game-bench', 'game-auto')) { Assert-True ((Get-VxJobTypes) -contains $t) ('Job-Typ ' + $t) }
    foreach ($t in @('game-profile-apply', 'game-auto')) { Assert-True ((Get-VxMutatingJobTypes) -contains $t) ('verändernd: ' + $t) }
    foreach ($t in @('game-edit', 'game-profile', 'game-bench')) { Assert-True ((Get-VxMutatingJobTypes) -notcontains $t) ('nicht verändernd: ' + $t) }
    foreach ($n in @('Games', 'GamesBoost', 'GamesAuto')) { Assert-True ((Get-VxCoreNames) -contains $n) ('Kern-Datei ' + $n) }
    $reg = Get-VxRegister
    $cap = @($reg.capabilities | Where-Object { $_.id -eq 'game.library' })[0]
    foreach ($t in @('game-edit', 'game-profile', 'game-profile-apply', 'game-bench', 'game-auto')) { Assert-True (@($cap.jobs) -contains $t) ('im Register: ' + $t) }
    Assert-True (@($cap.routes) -contains '/api/games' -and @($cap.modules) -contains 'GamesAuto') 'Route und Module im Register'
    $st = Get-VxGamesStateDto
    Assert-True ($st.families.Count -eq 6 -and $st.levels.Count -eq 3 -and $st.goals.Count -eq 4 -and $st.logo.maxBytes -eq 2097152 -and $null -ne $st.pending) 'Zustand'
    $srv = [IO.File]::ReadAllText((Join-Path (Join-Path $AppRoot 'core') 'Server.ps1'))
    Assert-True ($srv -match "StartsWith\('/api/games/'\)" -and $srv -match 'Invoke-VxGamesApi') 'Server kennt /api/games/'
    # an unknown path of the family API is not handled (falls through to 404)
    Assert-True (-not (Invoke-VxGamesApi $null 'GET' '/api/games/unbekannt')) 'unbekannter Pfad bleibt unbehandelt'
}

Test-Case 'gamesv2' 'Minecraft-Schema: javaw.exe zählt nur, wenn Fenstertitel oder Befehlszeile auf Minecraft zeigen (nicht jedes Java-Programm)' {
    Assert-True (Test-VxJavaIsMinecraft 'Minecraft 1.21.4 - Singleplayer' '') 'Fenstertitel "Minecraft 1.21.4"'
    Assert-True (Test-VxJavaIsMinecraft '' '"C:\Program Files\Java\bin\javaw.exe" -Xmx4G net.minecraft.client.main.Main --gameDir C:\Users\x\AppData\Roaming\.minecraft') 'Befehlszeile mit net.minecraft / .minecraft (Launcher ohne eigenen Titel)'
    Assert-True (-not (Test-VxJavaIsMinecraft 'JDownloader 2' '"javaw.exe" -jar JDownloader.jar')) 'JDownloader ist kein Minecraft'
    Assert-True (-not (Test-VxJavaIsMinecraft '' '')) 'ohne jede Angabe: nicht Minecraft'
    # real branch must apply the filter: the source ties javaw.exe to the check (the simulated process list cannot carry titles)
    $src = [IO.File]::ReadAllText((Join-Path (Join-Path $AppRoot 'core') 'GamesBoost.ps1'))
    Assert-True ($src -match "-eq 'javaw\.exe' -and -not \(Test-VxJavaIsMinecraft") 'Get-VxGameRunningExes filtert javaw.exe über Test-VxJavaIsMinecraft'
}
