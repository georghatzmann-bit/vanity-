# VELOX 4 - tests of the Fähigkeiten-Register (group "register", data/register.json + core/Register.ps1) and of the
# Plan-Motor (group "plan", core/Plan.ps1 + core/PlanKinds.ps1). Dot-sourced by tests/Run-Tests.ps1. Simulate mode only.
# These are the guard rails of docs/V4-ARCHITECTURE.md: they fail when a job type, a route or a core file has no owner,
# when two capabilities claim the same one, or when a page is in two areas - i.e. when duplication comes back.

function Get-RegisterDoc {
    $null = New-TestContext -DataDir (Join-Path $AppRoot 'data')
    return (Get-VxRegister)
}

function Get-CoreText([string]$Name) { return [IO.File]::ReadAllText((Join-Path (Join-Path $AppRoot 'core') ($Name + '.ps1')), [Text.Encoding]::UTF8) }

Test-Case 'register' 'Register: gültig – keine Seite in zwei Bereichen, kein Job und keine Route mit zwei Besitzern, jede Fähigkeit hat Modul und Seite' {
    $r = Get-RegisterDoc
    $p = @(Get-VxRegisterProblems $r)
    Assert-Equal 0 $p.Count ('Probleme: ' + ($p -join ' | '))
    Assert-True (@($r.capabilities).Count -ge 20) 'Fähigkeiten vorhanden'
    $nav = @(@($r.hubs) | Where-Object { -not [bool](Get-VxProp $_ 'foot' $false) })
    # owner-approved in 4.2.3: BIOS is an area of its own - the budget is 8 areas (docs/V4-ARCHITECTURE.md section 3)
    Assert-True ($nav.Count -le 8) ('höchstens 8 Bereiche in der Seitenleiste, sind ' + $nav.Count)
    Assert-True (@($nav | Where-Object { [string]$_.id -eq 'bios' }).Count -eq 1 -and @(@($nav | Where-Object { [string]$_.id -eq 'bios' })[0].pages | ForEach-Object { [string]$_.id }) -join ',' -eq 'bios,bios-update') 'BIOS ist ein eigener Bereich mit BIOS-Check und BIOS-Update'
    Assert-True (@(@($nav | Where-Object { [string]$_.id -eq 'health' })[0].pages | Where-Object { [string]$_.id -like 'bios*' }).Count -eq 0) 'Gesundheit hat keinen BIOS-Reiter mehr (nichts doppelt)'
    $ix = @($nav | ForEach-Object { [string]$_.id })
    Assert-True ($ix.IndexOf('bios') -eq $ix.IndexOf('network') + 1 -and $ix.IndexOf('health') -eq $ix.IndexOf('bios') + 1) ('BIOS steht zwischen Netzwerk und Gesundheit: ' + ($ix -join ','))
    Assert-Equal 1 @(@($r.hubs) | Where-Object { [bool](Get-VxProp $_ 'foot' $false) }).Count 'genau ein Bereich am Fuß (Einstellungen)'
    # the rules really bite: the same file with a planted duplicate is rejected
    $bad = ConvertFrom-VxJsonText (ConvertTo-VxJson $r)
    $bad.capabilities[3].jobs = @(@($bad.capabilities[3].jobs) + 'scan')
    Assert-True ((@(Get-VxRegisterProblems $bad) -join ' ') -match "Job-Typ 'scan' gehört zwei Fähigkeiten") 'doppelter Job-Besitzer wird erkannt'
    $bad = ConvertFrom-VxJsonText (ConvertTo-VxJson $r)
    $bad.hubs[1].pages = @(@($bad.hubs[1].pages) + [pscustomobject]@{ id = 'doctor'; label = 'Doppelt'; advanced = $true })
    Assert-True ((@(Get-VxRegisterProblems $bad) -join ' ') -match "Seite 'doctor' steht in zwei Bereichen") 'Seite in zwei Bereichen wird erkannt'
    $bad = ConvertFrom-VxJsonText (ConvertTo-VxJson $r)
    $bad.hubs[1].pages = @(@($bad.hubs[1].pages) + [pscustomobject]@{ id = 'leer'; label = 'Ohne Aufgabe'; advanced = $true })
    Assert-True ((@(Get-VxRegisterProblems $bad) -join ' ') -match "Seite 'leer' besitzt keine Fähigkeit") 'Seite ohne Fähigkeit wird erkannt'
    $bad = ConvertFrom-VxJsonText (ConvertTo-VxJson $r)
    $bad.capabilities[0].page = ''
    Assert-True ((@(Get-VxRegisterProblems $bad) -join ' ') -match 'hat keine Seite als Besitzer') 'Fähigkeit ohne Besitzer wird erkannt'
}

Test-Case 'register' 'Register: jeder Job-Typ des Backends gehört genau einer Fähigkeit, und seine Funktion steht in einem Modul dieser Fähigkeit' {
    $r = Get-RegisterDoc
    $owner = @{}
    $mods = @{}
    foreach ($c in @($r.capabilities)) { foreach ($j in @($c.jobs)) { $owner[[string]$j] = [string]$c.id; $mods[[string]$j] = @(@($c.modules) | ForEach-Object { [string]$_ }) } }
    $types = @(Get-VxJobTypes)
    foreach ($t in $types) { Assert-True $owner.ContainsKey($t) ("Job-Typ '$t' steht nicht in data/register.json - trag ihn bei seiner Fähigkeit ein (docs/V4-ARCHITECTURE.md Abschnitt 2)") }
    foreach ($t in @($owner.Keys)) { Assert-True ($types -contains $t) ("Register nennt den Job-Typ '$t', den es im Backend nicht gibt") }
    foreach ($t in @(Get-VxMutatingJobTypes)) { Assert-True ($types -contains $t) ("verändernder Job-Typ '$t' ist kein Job-Typ") }
    # job type -> function (the switch in core/Jobs.ps1) -> the core file that defines it
    $jobs = Get-CoreText 'Jobs'
    $fn = @{}
    foreach ($m in [regex]::Matches($jobs, "'([a-z][a-z-]+)'\s*\{\s*\`$r\s*=\s*(Invoke-Vx[A-Za-z]+)")) { $fn[$m.Groups[1].Value] = $m.Groups[2].Value }
    $defined = @{}
    foreach ($f in @(Get-ChildItem -LiteralPath (Join-Path $AppRoot 'core') -Filter '*.ps1' -File)) {
        $txt = [IO.File]::ReadAllText($f.FullName, [Text.Encoding]::UTF8)
        foreach ($m in [regex]::Matches($txt, '(?m)^function\s+(Invoke-Vx[A-Za-z]+)')) { $defined[$m.Groups[1].Value] = [IO.Path]::GetFileNameWithoutExtension($f.Name) }
    }
    foreach ($t in $types) {
        Assert-True $fn.ContainsKey($t) ("Job-Typ '$t' hat keinen Zweig in Invoke-VxJobBody")
        $file = [string]$defined[$fn[$t]]
        Assert-True ([bool]$file) ("Funktion $($fn[$t]) für '$t' ist nirgends definiert")
        Assert-True ($mods[$t] -contains $file) ("Job-Typ '$t': $($fn[$t]) steht in core/$file.ps1, das Register nennt für '$($owner[$t])' aber nur " + ($mods[$t] -join ', '))
    }
}

Test-Case 'register' 'Register: jede Route des Servers hat einen Besitzer, jede eingetragene Route gibt es, jedes core-Modul gehört zu einer Fähigkeit' {
    $r = Get-RegisterDoc
    $prefixes = New-Object System.Collections.ArrayList
    foreach ($c in @($r.capabilities)) { foreach ($x in @($c.routes)) { [void]$prefixes.Add([string]$x) } }
    foreach ($x in @($r.infrastructure.routes)) { [void]$prefixes.Add([string]$x) }
    $found = @{}
    foreach ($f in @(Get-ChildItem -LiteralPath (Join-Path $AppRoot 'core') -Filter '*.ps1' -File)) {
        $txt = [IO.File]::ReadAllText($f.FullName, [Text.Encoding]::UTF8)
        foreach ($m in [regex]::Matches($txt, "'\^?(/api/[A-Za-z0-9/_-]*)")) {
            $route = $m.Groups[1].Value
            # only what the HTTP layer really matches: a comparison with `$Path / a regex on it
            $line = $txt.Substring([math]::Max(0, $m.Index - 60), [math]::Min(60, $m.Index))
            if ($line -notmatch 'Path|Match\(') { continue }
            $found[$route] = $f.Name
        }
    }
    Assert-True ($found.Count -ge 30) ('Routen gefunden: ' + $found.Count)
    foreach ($route in @($found.Keys)) {
        $ok = $false
        foreach ($p in $prefixes) { if ($route.StartsWith($p) -or $p.StartsWith($route)) { $ok = $true; break } }
        Assert-True $ok ("Route '$route' (core/$($found[$route])) hat keinen Besitzer in data/register.json")
    }
    foreach ($p in $prefixes) {
        $ok = $false
        foreach ($route in @($found.Keys)) { if ($route.StartsWith($p) -or $p.StartsWith($route)) { $ok = $true; break } }
        Assert-True $ok ("Register nennt die Route '$p', die der Server nicht kennt")
    }
    # modules
    $files = @(Get-ChildItem -LiteralPath (Join-Path $AppRoot 'core') -Filter '*.ps1' -File | ForEach-Object { [IO.Path]::GetFileNameWithoutExtension($_.Name) })
    $owned = @{}
    foreach ($c in @($r.capabilities)) { foreach ($m in @($c.modules)) { $owned[[string]$m] = $true } }
    foreach ($m in @($r.infrastructure.modules)) { $owned[[string]$m] = $true }
    foreach ($f in $files) { Assert-True $owned.ContainsKey($f) ("core/$f.ps1 gehört zu keiner Fähigkeit - trag das Modul in data/register.json ein") }
    foreach ($m in @($owned.Keys)) { Assert-True ($files -contains $m) ("Register nennt das Modul '$m', das es nicht gibt") }
    $names = @(Get-VxCoreNames)
    # the HTTP server is not loaded into the job runspace; everything else is
    foreach ($f in $files) { if ($f -ne 'Server') { Assert-True ($names -contains $f) ("core/$f.ps1 fehlt in Get-VxCoreNames (core/Jobs.ps1)") } }
    $velox = [IO.File]::ReadAllText((Join-Path $AppRoot 'Velox.ps1'), [Text.Encoding]::UTF8)
    foreach ($f in $files) { Assert-True ($velox -match ("'" + [regex]::Escape($f) + "'")) ("core/$f.ps1 fehlt in der Ladeliste von Velox.ps1") }
}

Test-Case 'register' 'Register: die Oberfläche bekommt Bereiche, Reiter, Aliase und Katalog-Heimaten über den Bootstrap; Kategorien mit eigener Seite existieren' {
    $r = Get-RegisterDoc
    $d = Get-VxRegisterDto
    Assert-Equal @($r.hubs).Count @($d.hubs).Count 'alle Bereiche'
    $opt = @($d.hubs | Where-Object { $_.id -eq 'optimize' })[0]
    Assert-True ($null -ne $opt -and @($opt.pages | Where-Object { -not $_.advanced }).Count -ge 1 -and @($opt.pages | Where-Object { $_.advanced }).Count -ge 1) 'Optimieren hat einfache und Erweitert-Reiter'
    Assert-Equal 'timeline' ([string]$d.aliases['backups']) 'alte Adresse #/backups führt in den Verlauf'
    Assert-Equal 'network' ([string]$d.aliases['lab/net']) 'der Netz-Check des Gaming Labs führt zu Netzwerk'
    Assert-Equal 'gamemode' ([string]$d.aliases['lab/mode']) 'der Spielmodus hat eine eigene Seite'
    $boot = Get-VxBootstrapDto
    Assert-True ($null -ne $boot.register -and @($boot.register.hubs).Count -eq @($r.hubs).Count) 'bootstrap.register'
    $cats = @($global:VxCtx.Catalog.categories | ForEach-Object { [string]$_.id })
    $pages = @(Get-VxRegisterPageIds)
    foreach ($p in $d.catalog.homes.Keys) {
        Assert-True ($cats -contains [string]$p) ("Katalog-Heimat für die unbekannte Kategorie '$p'")
        Assert-True ($pages -contains [string]$d.catalog.homes[$p]) ("Katalog-Heimat '$($d.catalog.homes[$p])' ist keine Seite")
    }
    Assert-True ($pages -contains [string]$d.catalog.default) 'Standard-Heimat ist eine Seite'
    Assert-Equal 'plan.engine' (Get-VxJobCapability 'plan-apply') 'Job -> Fähigkeit'
    Assert-Equal 'net.test' (Get-VxJobCapability 'lab-bufferbloat') 'die Netz-Messbausteine gehören dem Netzwerk'
}

# ==================================================================== plan (Plan-Motor, core/Plan.ps1)

function New-PlanContext {
    $null = New-TestContext -DataDir (Join-Path $AppRoot 'data')
    $null = Invoke-TestJob 'scan' @{}
    return $global:VxCtx
}
function New-PlanItems([string[]]$On = @(), [string[]]$Off = @(), [string[]]$Actions = @()) {
    $items = New-Object System.Collections.ArrayList
    foreach ($id in $On) { [void]$items.Add(@{ kind = 'tweak'; id = $id; op = 'on' }) }
    foreach ($id in $Off) { [void]$items.Add(@{ kind = 'tweak'; id = $id; op = 'off' }) }
    foreach ($id in $Actions) { [void]$items.Add(@{ kind = 'action'; id = $id }) }
    return $items.ToArray()
}

Test-Case 'plan' 'Vorschau: ändert nichts; unbekannt, riskant, widersprüchlich und reservierte Arten werden mit Grund verworfen; schon Aktives zählt nicht' {
    $ctx = New-PlanContext
    $before = Get-SimSnapshot
    $risky = [string]@($ctx.Catalog.tweaks | Where-Object { $_.risk -eq 'risky' -and (Get-VxTweakKind $_) -eq 'toggle' })[0].id
    $items = @(New-PlanItems -On @('gaming.gamedvr-off', 'power.ultimate-plan', 'nope.does-not-exist', $risky, 'gaming.gamedvr-off') -Off @('power.ultimate-plan'))
    $items += @{ kind = 'fantasy'; id = 'gaming.gamedvr-off' }
    $items += @{ kind = 'tweak'; id = '../etc'; op = 'on' }
    $pv = ConvertTo-VxPlanPreview @{ source = 'package'; label = 'Test'; items = $items }
    Assert-Equal 'Preset: Test' $pv.journalLabel 'Journal-Name der Quelle'
    Assert-Equal 2 $pv.counts.will 'zwei Änderungen'
    $why = @{}
    foreach ($x in @($pv.rejected)) { $why[[string]$x.id] = [string]$x.reason }
    Assert-True ($why['nope.does-not-exist'] -match 'Unbekannt') 'unbekannte Kennung'
    Assert-True ($why[$risky] -match 'Riskant') 'riskant nie in einem Paket'
    Assert-True ($why['power.ultimate-plan'] -match 'gleichzeitig') 'An und Aus zugleich'
    Assert-True ($why['../etc'] -match 'Ungültige') 'ungültige Kennung'
    Assert-True (@($pv.rejected | Where-Object { $_.reason -match 'kennt der Plan-Motor nicht' }).Count -eq 1) 'eine unbekannte Art wird abgelehnt'
    Assert-Equal 'preset' $pv.purpose 'Wiederherstellungspunkt-Gruppe'
    Assert-True ($pv.restorePoint.willCreate -and $pv.restorePoint.why -eq 'baseline') 'der allererste Lauf bekommt den Ausgangspunkt'
    Assert-Equal $before (Get-SimSnapshot) 'die Vorschau schreibt nichts'
    # manual + allowRisky lets the risky one through; ai without it does not
    Assert-Equal 1 (ConvertTo-VxPlanPreview @{ source = 'manual'; items = @(New-PlanItems -On @($risky)); options = @{ allowRisky = $true } }).counts.will 'manuell mit Bestätigung'
    Assert-Equal 0 (ConvertTo-VxPlanPreview @{ source = 'ai'; label = 'x'; items = @(New-PlanItems -On @($risky)) }).counts.will 'KI ohne Erlaubnis'
    Assert-Equal 0 (ConvertTo-VxPlanPreview @{ source = 'assistant'; label = 'x'; items = @(New-PlanItems -On @($risky)); options = @{ allowRisky = $true } }).counts.will 'Frag VELOX nie riskant'
    $bad = ''
    try { $null = ConvertTo-VxPlanPreview @{ source = 'hacker'; items = @() } } catch { $bad = [string]$_.Exception.Message }
    Assert-True ($bad -match 'Unbekannte Plan-Quelle') 'unbekannte Quelle'
    # generated labels of the Vormerken-Leiste
    Assert-Equal 'Tweaks: 2 aktiviert' (ConvertTo-VxPlanPreview @{ source = 'manual'; items = @(New-PlanItems -On @('gaming.gamedvr-off', 'power.ultimate-plan')) }).journalLabel 'Name aus der Zahl'
}

Test-Case 'plan' 'Lauf: An und Aus in EINEM Journal, geprüft, Bericht mit Lauf-Kennung – und EIN Rückgängig stellt alles wieder her' {
    $ctx = New-PlanContext
    $start = Get-SimSnapshot
    $null = Invoke-TestJob 'plan-apply' @{ plan = @{ source = 'manual'; items = @(New-PlanItems -On @('gaming.fso-off')) } }
    $mid = Get-SimSnapshot
    $nBackups = @(Get-VxBackupIds).Count
    $j = Invoke-TestJob 'plan-apply' @{ plan = @{ source = 'package'; label = 'Gaming Test'; ref = 'gaming'; items = @(New-PlanItems -On @('gaming.gamedvr-off', 'power.ultimate-plan', 'gaming.fso-off') -Off @('gaming.fso-off')) } }
    Assert-Equal 'done' $j.status ('Lauf fertig: ' + $j.error)
    $r = $j.result
    Assert-True ($r.runId -match '^[0-9]{8}-[0-9]{6}-[0-9a-f]{4}$') 'Lauf-Kennung'
    Assert-Equal 2 $r.counts.on 'zwei eingeschaltet'
    Assert-Equal 0 $r.counts.off 'das Widersprüchliche lief nicht'
    Assert-Equal 1 $r.counts.rejected 'und steht im Bericht'
    Assert-Equal 1 @($r.backupIds).Count 'EIN Journal'
    Assert-Equal ($nBackups + 1) @(Get-VxBackupIds).Count 'genau eine Sicherung mehr'
    $b = Read-VxBackup ([string]$r.backupId)
    Assert-Equal 'Preset: Gaming Test' ([string]$b.label) 'Journal-Name'
    Assert-Equal 'apply' ([string]$b.kind) 'Journal-Art'
    Assert-Equal 'applied' (Get-Status 'gaming.gamedvr-off') 'angewendet'
    Assert-True ($r.verify.checked -eq 2 -and $r.verify.ok -eq 2 -and @($r.verify.mismatches).Count -eq 0) 'zurückgelesen und bestätigt'
    Assert-True ([bool]$r.undoable) 'umkehrbar'
    # a mixed run: one off, one on - still ONE journal, kind apply; only off -> kind revert
    $j2 = Invoke-TestJob 'plan-apply' @{ plan = @{ source = 'manual'; items = @(New-PlanItems -On @('gaming.fth-off') -Off @('gaming.fso-off')) } }
    Assert-True ($j2.result.counts.on -eq 1 -and $j2.result.counts.off -eq 1 -and @($j2.result.backupIds).Count -eq 1) 'gemischt: ein Journal'
    Assert-Equal 'Tweaks: 1 aktiviert, 1 zurückgesetzt' ([string]$j2.result.journalLabel) 'Name aus beiden Zahlen'
    Assert-Equal 'default' (Get-Status 'gaming.fso-off') 'zurückgesetzt'
    $j3 = Invoke-TestJob 'plan-apply' @{ plan = @{ source = 'manual'; items = @(New-PlanItems -Off @('gaming.fth-off')) } }
    Assert-Equal 'revert' ([string](Read-VxBackup ([string]$j3.result.backupId)).kind) 'nur Aus: Journal-Art revert'
    # the timeline keeps telling the sources apart
    $ev = @(Get-VxTimelineEvents)
    Assert-True (@($ev | Where-Object { $_.type -eq 'preset' -and $_.title -eq 'Preset: Gaming Test' }).Count -eq 1) 'Verlauf: Paket'
    Assert-True (@($ev | Where-Object { $_.type -eq 'tweak-off' }).Count -ge 1) 'Verlauf: zurückgesetzt'
    # run records, newest first
    $runs = @(Get-VxPlanRuns)
    Assert-True ($runs.Count -eq 4 -and [string]$runs[2].runId -eq [string]$r.runId -and [string]$runs[2].source -eq 'package') 'Läufe gespeichert'
    # ONE undo per run, newest first: back to the state after the first single switch, then to the very start
    foreach ($id in @($j3.result.runId, $j2.result.runId, $r.runId)) {
        $u = Invoke-TestJob 'plan-undo' @{ runId = [string]$id }
        Assert-True ($u.status -eq 'done' -and $u.result.failed -eq 0 -and $u.result.restored -ge 1) ('Rückgängig ' + $id + ': ' + $u.error)
    }
    Assert-Equal $mid (Get-SimSnapshot) 'nach dem Rückgängig der drei Läufe wie davor'
    Assert-True (@(Get-VxPlanRuns | Where-Object { $_.undone }).Count -eq 3) 'Läufe als zurückgenommen markiert'
    $first = @(Get-VxPlanRuns)[3]
    $u = Invoke-TestJob 'plan-undo' @{ backupIds = @($first.backupIds) }
    Assert-Equal 'done' $u.status 'Rückgängig über Sicherungs-IDs'
    Assert-Equal $start (Get-SimSnapshot) 'alles wie am Anfang'
    $e = Invoke-TestJob 'plan-undo' @{ runId = '20200101-000000-abcd' }
    Assert-True ($e.status -eq 'error' -and $e.error -match 'gibt es nicht mehr') 'unbekannter Lauf: klare Meldung'
    $e = Invoke-TestJob 'plan-undo' @{ backupIds = @('..\..\x') }
    Assert-True ($e.status -eq 'error' -and $e.error -match 'Ungültige') 'manipulierte Sicherungs-ID abgelehnt'
}

Test-Case 'plan' 'Lauf: nichts zu tun ist kein Fehler und schreibt nichts; Einmal-Aktionen laufen im selben Job; apply / revert liefern weiter die alte Form' {
    $ctx = New-PlanContext
    $n = @(Get-VxBackupIds).Count
    $j = Invoke-TestJob 'plan-apply' @{ plan = @{ source = 'auto'; label = 'PC optimieren'; items = @(New-PlanItems -On @('nope.x')) } }
    Assert-True ($j.status -eq 'done' -and $j.result.counts.ok -eq 0 -and $null -eq $j.result.backupId -and -not $j.result.undoable) 'leerer Lauf'
    Assert-Equal $n @(Get-VxBackupIds).Count 'kein Journal'
    Assert-Equal 0 @(Get-VxPlanRuns).Count 'kein Lauf gespeichert'
    # tweak + one-shot action in one job
    $action = [string]@($ctx.Catalog.tweaks | Where-Object { (Get-VxTweakKind $_) -eq 'action' -and [string]$_.category -eq 'cleanup' -and [string](Get-VxProp $_ 'tier') -eq 'quick' })[0].id
    $j = Invoke-TestJob 'plan-apply' @{ plan = @{ source = 'auto'; label = 'PC optimieren'; items = @(New-PlanItems -On @('gaming.gamedvr-off', $action)) } }
    Assert-Equal 'done' $j.status ('mit Aktion: ' + $j.error)
    Assert-True ($j.result.counts.on -eq 1 -and @($j.result.actions.results).Count -eq 1) 'die Aktion wurde am Katalog erkannt und lief mit'
    Assert-Equal 'Preset: PC optimieren' ([string]$j.result.journalLabel) 'Start-Knopf: Name wie in VELOX 3 (der Verlauf erkennt ihn)'
    # the old jobs: same result shape as before (results without op, backupId, needs, timing)
    $a = Invoke-TestJob 'apply' @{ ids = @('gaming.fth-off'); label = 'Preset: Alt' }
    Assert-True ($a.status -eq 'done' -and $a.result.results[0].ok -and -not $a.result.results[0].Contains('op') -and $a.result.backupId -and $null -ne $a.result.timing.perTweakMs) 'apply wie bisher'
    $v = Invoke-TestJob 'revert' @{ ids = @('gaming.fth-off') }
    Assert-True ($v.status -eq 'done' -and (Get-Status 'gaming.fth-off') -eq 'default') 'revert wie bisher'
    Assert-True ((Get-VxMutatingJobTypes) -contains 'plan-apply' -and (Get-VxMutatingJobTypes) -contains 'plan-undo') 'die Plan-Jobs zählen als verändernd'
    Assert-True ((Get-VxScoreAutoJobTypes) -contains 'plan-apply') 'der PC-Score rechnet nach einem Lauf neu'
}

Test-Case 'plan' 'Server: plan-preview / plan-apply / plan-undo über HTTP, GET /api/plan/runs und /api/plan/sources' {
    $sources = Get-VxPlanSources
    foreach ($k in @('auto', 'package', 'setup', 'manual', 'ai', 'assistant', 'profile', 'apps')) { Assert-True $sources.Contains($k) ('Quelle ' + $k) }
    foreach ($k in $sources.Keys) { Assert-True ([string]$sources[$k].format -match '\{0\}' -and @('preset', 'plan', 'toggles') -contains [string]$sources[$k].purpose) ('Quelle vollständig: ' + $k) }
    Assert-True (-not $sources['auto'].risky -and -not $sources['package'].risky -and -not $sources['setup'].risky) 'Pakete und der Start-Knopf nie riskant'
    $types = @(Get-VxJobTypes)
    foreach ($t in @('plan-preview', 'plan-apply', 'plan-undo')) { Assert-True ($types -contains $t) ('Job-Typ ' + $t) }
    $server = Get-CoreText 'Server'
    Assert-True ($server -match "StartsWith\('/api/plan/'\)") 'Route /api/plan/'
    Assert-True ($server -match 'register = \(Get-VxRegisterDto\)') 'bootstrap.register'
}
