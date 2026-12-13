# VELOX 4.2 - BIOS maximal automatisch: optionale Ziele von Claude Code (nur Herstellerstufen), harte Grenzen im Backend, Ein-Klick-Ablauf
# (core/BiosPlan.ps1 Teil "VELOX 4.2", core/AiAnalyze.ps1). Dot-sourced by tests/Run-Tests.ps1 (group "biosone").
# Alles laeuft auf Fake-PCs und der Fake-Claude-CLI - nichts wird formatiert, geflasht oder im BIOS geschrieben.

function New-OcContext([string]$Auto, [string]$Bios = '') {
    $c = New-TestContext -DataDir (Join-Path $AppRoot 'data') -SimProfile 'desktop'
    $c.BiosAutoFixture = $Auto
    if ($Bios) { $c.BiosFixture = $Bios }
    return $c
}

# A crafted Claude Code answer (VELOX_FAKE_CLAUDE_ANALYSIS): the steps are given, the rest is a minimal valid analysis.
function New-OcAnswerFile($Steps, $Games = @(), [string]$UpdateWay = 'none') {
    $o = [ordered]@{ summary = 'Test'; findings = @(); tweaks = @(); games = @($Games); bios = [ordered]@{ steps = @($Steps); update = [ordered]@{ way = $UpdateWay; reason = 'Test' } }
        order = @([ordered]@{ step = 'bios-menu'; why = 'Test' }, [ordered]@{ step = 'bios-settings'; why = 'Test' }) }
    $f = Join-Path (New-TempDir 'ocanswer') 'answer.json'
    [IO.File]::WriteAllText($f, (ConvertTo-Json -InputObject $o -Depth 8), (New-Object Text.UTF8Encoding($false)))
    return $f
}

function Invoke-OcWithAnswer([string]$File, [scriptblock]$Body) {
    $old = [Environment]::GetEnvironmentVariable('VELOX_FAKE_CLAUDE_ANALYSIS')
    [Environment]::SetEnvironmentVariable('VELOX_FAKE_CLAUDE_ANALYSIS', $File)
    try { Use-FakeClaude 'ok' $Body } finally { [Environment]::SetEnvironmentVariable('VELOX_FAKE_CLAUDE_ANALYSIS', $old) }
}

function Get-OcStep([string]$Goal, [string]$Way = 'menu', [string]$Level = '', [string]$Reason = 'Weil es zu deinem PC passt.') {
    $s = [ordered]@{ goal = $Goal; way = $Way; reason = $Reason }
    if ($Level) { $s['level'] = $Level }
    return $s
}

# ==================================================================== data + hard limits (pure)

Test-Case 'biosone' 'Daten: optionale Ziele nur sicher + Herstellerstufen, Schritte für alle vier Hersteller, Auswahl-Listen verweisen auf echte Punkte; die harten Grenzen treffen keinen erlaubten Punkt' {
    $null = New-OcContext 'gigabyte-b650-blocked' 'gigabyte-b650-7700x'
    $d = Get-VxBiosOptionalData
    Assert-Equal @('on', 'auto', 'standard') @($d.levels) 'erlaubte Stufen: nur an / Auto / Standard'
    $known = @{}
    foreach ($i in @((Import-VxBiosData).items)) { $known[[string]$i.id] = $true }
    foreach ($o in @($d.optional)) { $known[[string]$o.id] = $true }
    $known['gpu-pcie'] = $true
    foreach ($o in @($d.optional)) {
        Assert-Equal 'safe' ([string]$o.risk) ('optional + sicher: ' + $o.id)
        Assert-True (@($d.levels) -contains [string]$o.level) ('Stufe erlaubt: ' + $o.id)
        foreach ($v in @('generic', 'asus', 'msi', 'gigabyte', 'asrock')) { Assert-True (@((Select-VxPlanSteps $o $v 'amd').steps).Count -ge 2) ('Menüpfad ' + $o.id + ' / ' + $v) }
        Assert-True ([string]$o.why -and [string]$o.title -and [string]$o.levelText) ('Texte: ' + $o.id)
    }
    # the phone link (VELOX 4.2): codes unique, not used by the checklist / warnings / games, and the website knows exactly this file (byte-identical copy)
    $codes = @($d.optional | ForEach-Object { [string]$_.code })
    Assert-True ($codes.Count -gt 0 -and @($codes | Select-Object -Unique).Count -eq $codes.Count -and @($codes | Where-Object { $_ -notmatch '^[a-z]{2,3}$' }).Count -eq 0) ('Codes eindeutig, 2-3 Buchstaben: ' + ($codes -join ','))
    $rec = Import-VxBiosData
    $used = @(@($rec.items) + @($rec.warnings) + @($rec.games) | ForEach-Object { [string]$_.code })
    Assert-True (@($codes | Where-Object { $used -contains $_ }).Count -eq 0) 'kein Code kollidiert mit Checkliste, Warnungen oder Spielen'
    $site = Join-Path (Join-Path (Join-Path (Join-Path $AppRoot 'website') 'assets') (Join-Path 'data' 'bios')) 'optional-goals.json'
    if ([IO.File]::Exists($site)) { Assert-True ([IO.File]::ReadAllText($site, [Text.Encoding]::UTF8) -ceq [IO.File]::ReadAllText((Join-Path (Join-Path (Join-Path $AppRoot 'data') 'bios') 'optional-goals.json'), [Text.Encoding]::UTF8)) 'die Website kennt genau diese Datei (byte-identische Kopie)' }
    foreach ($k in @('standardPreselect', 'preselectWhenNeeded', 'hintOnly')) { foreach ($id in @($d.$k)) { Assert-True ($known.ContainsKey([string]$id)) ($k + ' nennt einen echten Punkt: ' + $id) } }
    foreach ($id in @($d.standardPreselect)) { Assert-True ((Test-VxBiosManualGoal ([string]$id)) -eq '') ('vorausgewählt und nicht gesperrt: ' + $id) }
    foreach ($id in @($d.preselectWhenNeeded) + @($d.hintOnly)) { Assert-True ((Test-VxBiosManualGoal ([string]$id)) -eq '') ('nicht gesperrt: ' + $id) }
    Assert-True (@($d.standardPreselect | Where-Object { @($d.hintOnly) -contains $_ }).Count -eq 0) 'nichts ist zugleich vorgewählt und nur Hinweis'
    # every id of the checklist: allowed ones pass, the five old "never" ones stay shut
    foreach ($i in @((Import-VxBiosData).items)) {
        $id = [string]$i.id
        $why = Test-VxBiosManualGoal $id
        if (@('power-limits', 'mem-timings', 'amd-pbo', 'x3d-locked', 'fan-curve') -contains $id) { Assert-True ($why -match 'nie automatisch') ('gesperrt: ' + $id) } else { Assert-True ($why -eq '') ('erlaubt: ' + $id + ' (' + $why + ')') }
    }
}

Test-Case 'biosone' 'Harte Grenzen (Backend): Spannungen, Multiplikatoren/Takte, Curve-Optimizer-Werte, RAM-Timings/-Spannung, Power-Limits, LLC, eigene Lüfterkurven und eigene Werte als Stufe sind nie automatisch; Secure Boot / TPM werden nie abgeschaltet' {
    $null = New-OcContext 'gigabyte-b650-blocked' 'gigabyte-b650-7700x'
    foreach ($id in @('cpu-voltage', 'vcore-overvolt', 'soc-voltage', 'vddio-mem', 'ram-voltage', 'dram-voltage', 'cpu-multiplier', 'all-core-ratio', 'bclk-overclock', 'cpu-clock', 'curve-optimizer', 'co-offset', 'undervolt-all-core', 'ram-timings', 'tcl-trcd-trp', 'power-limits', 'ppt-limit', 'pl1-pl2', 'tdp-up', 'llc-level', 'load-line', 'fan-curve', 'manual-fan', 'amd-pbo', 'x3d-locked', 'mem-timings')) {
        Assert-True ((Test-VxBiosManualGoal $id) -ne '') ('nie automatisch: ' + $id)
    }
    foreach ($lv in @('manual', 'custom', 'offset', 'overclock', 'undervolt', 'aggressive', 'max')) { Assert-True ((Test-VxBiosManualGoal 'ram-profile' $lv) -match 'nie automatisch') ('Stufe ' + $lv + ' ist gesperrt') }
    foreach ($lv in @('on', 'auto', 'standard', '')) { Assert-Equal '' (Test-VxBiosManualGoal 'ram-profile' $lv) ('Stufe ' + $lv + ' ist erlaubt') }
    Assert-True ((Test-VxBiosSwitchOff 'secure-boot' 'off' @('Valorant')) -match 'Valorant' ) 'Secure Boot aus + Anti-Cheat: abgelehnt mit dem Spielnamen'
    Assert-True ((Test-VxBiosSwitchOff 'tpm' 'disabled' @()) -match 'nie ab') 'TPM aus: nie, auch ohne Anti-Cheat'
    Assert-Equal '' (Test-VxBiosSwitchOff 'secure-boot' 'on' @('Valorant')) 'Secure Boot an ist gut'
}

# ==================================================================== analysis: optional goals + validation

Test-Case 'biosone' 'KI-Analyse Gigabyte (Ryzen, Valorant): Claude Code wählt XMP/EXPO, Resizable BAR, Secure Boot an, PBO Auto, Lüfterprofil Standard, C-States Auto - alles vorausgewählt, mit Begründung; Gefährliches in derselben Antwort wird abgelehnt' {
    $null = New-OcContext 'gigabyte-b650-blocked' 'gigabyte-b650-7700x'
    $ans = New-OcAnswerFile @(
        (Get-OcStep 'cpu-voltage' 'menu' 'manual'), (Get-OcStep 'curve-optimizer' 'menu' 'offset'), (Get-OcStep 'ram-timings' 'menu'), (Get-OcStep 'dram-voltage' 'menu'),
        (Get-OcStep 'cpu-multiplier' 'menu'), (Get-OcStep 'power-limits' 'menu'), (Get-OcStep 'amd-pbo' 'menu'), (Get-OcStep 'fan-curve' 'menu'),
        (Get-OcStep 'secure-boot' 'menu' 'off' 'Abschalten.'), (Get-OcStep 'pbo-standard' 'menu' 'manual' 'Eigene Limits.'), (Get-OcStep 'fan-profile' 'menu' 'custom' 'Eigene Kurve.'), (Get-OcStep 'c-states' 'menu' 'off' 'Abschalten.'),
        (Get-OcStep 'ram-profile' 'menu' 'on' 'Dein RAM läuft mit 4800 statt 6000 MT/s.'), (Get-OcStep 'rebar' 'menu' 'on' 'Resizable BAR ist aus.'), (Get-OcStep 'secure-boot' 'menu' 'on' 'Valorant braucht Secure Boot.'),
        (Get-OcStep 'pbo-standard' 'menu' 'auto' 'Dein Ryzen 7 7700X bleibt bei den Herstellerwerten.'), (Get-OcStep 'fan-profile' 'menu' 'standard' 'Das fertige Profil reicht.'), (Get-OcStep 'power-auto' 'menu' 'auto' 'Energiesparen auf Auto.'),
        (Get-OcStep 'c-states' 'menu' 'auto' 'Nur ein Hinweis.'))
    Invoke-OcWithAnswer $ans {
        Set-TestCc 'ready'
        $j = Invoke-TestJob 'ai-analyze' @{ goal = 'gaming'; force = $true } -NoLogin
        $r = Get-AnalyzeResult $j
        $by = @{}; foreach ($s in @($r.bios.steps)) { $by[[string]$s.goal] = $s }
        Assert-Equal @('c-states', 'fan-profile', 'pbo-standard', 'power-auto', 'ram-profile', 'rebar', 'secure-boot') @($by.Keys | Sort-Object) 'angenommen: nur Herstellerstufen und echte Ziele'
        $dropped = @($r.dropped | ForEach-Object { [string]$_.id })
        foreach ($id in @('cpu-voltage', 'curve-optimizer', 'ram-timings', 'dram-voltage', 'cpu-multiplier', 'power-limits', 'amd-pbo', 'fan-curve')) { Assert-True ($dropped -contains $id) ('abgelehnt: ' + $id) }
        $sbOff = @($r.dropped | Where-Object { $_.id -eq 'secure-boot' })
        Assert-True ($sbOff.Count -ge 1 -and [string]$sbOff[0].reason -match 'Valorant') ('Secure Boot aus: abgelehnt mit Anti-Cheat-Grund: ' + $sbOff[0].reason)
        Assert-True (@($r.dropped | Where-Object { $_.id -eq 'pbo-standard' -and $_.reason -match 'nie automatisch' }).Count -eq 1) 'PBO mit eigenen Werten (Stufe manual): abgelehnt'
        Assert-True (@($r.dropped | Where-Object { $_.id -eq 'fan-profile' }).Count -eq 1 -and @($r.dropped | Where-Object { $_.id -eq 'c-states' }).Count -eq 1) 'Lüfter custom und C-States aus: abgelehnt'
        foreach ($id in @('ram-profile', 'rebar', 'secure-boot', 'pbo-standard', 'fan-profile', 'power-auto')) { Assert-True ($by[$id].preselected -eq $true) ('vorausgewählt: ' + $id) }
        Assert-True ($by['c-states'].preselected -eq $false) 'C-States bleibt nur Hinweis (nie vorausgewählt)'
        Assert-True ($by['secure-boot'].neededBy -contains 'Valorant') 'Secure Boot: Valorant braucht es (aus den Fakten)'
        foreach ($id in @('pbo-standard', 'fan-profile', 'power-auto')) { Assert-True ($by[$id].optional -eq $true -and $by[$id].way -eq 'menu' -and $by[$id].reason -and $by[$id].levelText) ('optional, mit Begründung, nur Menü-Weg: ' + $id) }
        Assert-True ($by['ram-profile'].optional -eq $false) 'RAM-Profil ist ein Kernziel (nicht „optional“ markiert)'
        foreach ($s in @($r.bios.steps)) { Assert-True (@('on', 'auto', 'standard') -contains [string]$s.level) ('Stufe in jedem Schritt erlaubt: ' + $s.goal) }
        # what Claude Code was told: the optional goals + the never-list + the anti-cheat names
        Assert-True ($r.bios.lastPress -eq $true) 'Gigabyte: der letzte Druck bleibt beim Nutzer'
    }
}

Test-Case 'biosone' 'KI-Analyse: ohne Anti-Cheat-Spiel wird Secure Boot trotzdem nie abgeschaltet; Stufe „off“ gilt nirgends; erfundene Stufen werden abgelehnt; Fakten nennen die optionalen Ziele, ihre Stufe und die Anti-Cheat-Spiele' {
    $null = New-OcContext 'gigabyte-b650-blocked' 'gigabyte-b650-7700x'
    $ans = New-OcAnswerFile @((Get-OcStep 'tpm' 'menu' 'off'), (Get-OcStep 'virtualization' 'menu' 'off'), (Get-OcStep 'pbo-standard' 'menu' 'turbo'), (Get-OcStep 'ram-profile' 'menu' 'auto'))
    Invoke-OcWithAnswer $ans {
        param($log)
        Set-TestCc 'ready'
        $r = Get-AnalyzeResult (Invoke-TestJob 'ai-analyze' @{ goal = 'gaming'; force = $true } -NoLogin)
        Assert-Equal @('ram-profile') @($r.bios.steps | ForEach-Object { $_.goal }) 'nur der erlaubte Schritt bleibt'
        Assert-True (@($r.dropped | Where-Object { $_.id -eq 'tpm' -and $_.reason -match 'nie ab|bleiben an' }).Count -eq 1) 'TPM aus: nie'
        Assert-True (@($r.dropped | Where-Object { $_.id -eq 'virtualization' -and $_.reason -match 'Abschalten|Stufe' }).Count -eq 1) 'Virtualisierung aus: keine erlaubte Stufe'
        Assert-True (@($r.dropped | Where-Object { $_.id -eq 'pbo-standard' -and $_.reason -match 'Stufe' }).Count -eq 1) 'erfundene Stufe abgelehnt'
        $call = @(Read-FakeClaudeCalls $log | Where-Object { $_.argv -contains '-p' })[0]
        $in = [string]$call.stdin
        Assert-True ($in -match '"goal":\s*"pbo-standard"' -and $in -match '"optional":\s*true' -and $in -match '"levelText"' -and $in -match 'antiCheatGames' -and $in -match 'Valorant') ('Fakten: optionale Ziele, Stufe, Anti-Cheat-Spiele: ' + $in.Substring(0, [math]::Min(300, $in.Length)))
        Assert-True ($call.systemHead -match 'KI-Analyse') 'Regeln der KI-Analyse'
    }
    $rules = Get-VxAnalyzeRulesText
    Assert-True ($rules -match 'Curve Optimizer' -and $rules -match 'NEVER, in any answer' -and $rules -match 'switching Secure Boot or TPM off') 'die Regeln nennen die harten Grenzen'
}

Test-Case 'biosone' 'KI-Analyse im Testmodus (simulierte Antwort) Gigabyte: wählt optionale Ziele aus, alle vorausgewählt und nur Herstellerstufen' {
    $null = New-OcContext 'gigabyte-b650-blocked' 'gigabyte-b650-7700x'
    Use-FakeClaude 'ok' -NoCli {
        Set-TestCc 'ready'
        $r = Get-AnalyzeResult (Invoke-TestJob 'ai-analyze' @{ goal = 'gaming'; force = $true } -NoLogin)
        $g = @($r.bios.steps | ForEach-Object { $_.goal })
        Assert-True ($g -contains 'ram-profile' -and $g -contains 'rebar' -and $g -contains 'secure-boot') ('Kernziele: ' + ($g -join ','))
        Assert-True (@($r.bios.steps | Where-Object { $_.optional }).Count -ge 2) ('mindestens zwei optionale Ziele: ' + ($g -join ','))
        foreach ($s in @($r.bios.steps)) { Assert-True ((Test-VxBiosManualGoal ([string]$s.goal) ([string]$s.level)) -eq '') ('nichts Gesperrtes: ' + $s.goal) }
    }
}

# ==================================================================== the BIOS plan with the picks of Claude Code

Test-Case 'biosone' 'BIOS-Plan: mit Claude Code + Analyse kommt die Gruppe „Von Claude Code ausgewählt“ dazu (vorgewählt, mit Begründung, jeder Punkt nur einmal); ohne Claude Code bleibt der Plan exakt wie er war' {
    $null = New-OcContext 'gigabyte-b650-blocked' 'gigabyte-b650-7700x'
    Use-FakeClaude 'ok' -NoCli {
        Set-TestCc 'missing'
        $base = (Invoke-TestJob 'bios-plan' @{} -NoLogin).result.plan
        Assert-True (@($base.groups | Where-Object { $_.id -eq 'ai' }).Count -eq 0) 'ohne Analyse keine KI-Gruppe'
        Set-TestCc 'ready'
        $null = Get-AnalyzeResult (Invoke-TestJob 'ai-analyze' @{ goal = 'gaming'; force = $true } -NoLogin)
        $p = (Invoke-TestJob 'bios-plan' @{} -NoLogin).result.plan
        $ai = @($p.groups | Where-Object { $_.id -eq 'ai' })
        Assert-True ($ai.Count -eq 1 -and $ai[0].preselected -eq $true) 'KI-Gruppe da und vorgewählt'
        $ids = @($ai[0].items | ForEach-Object { $_.id })
        Assert-True ($ids -contains 'pbo-standard' -or $ids -contains 'fan-profile' -or $ids -contains 'power-auto') ('optionale Punkte in der Gruppe: ' + ($ids -join ','))
        Assert-True (@($ai[0].items | Where-Object { $_.id -eq 'pbo-standard' -and $_.siteCode -eq 'ps' }).Count -le 1 -and @($ai[0].items | Where-Object { $_.id -eq 'fan-profile' })[0].siteCode -eq 'fp') 'Plan-Punkte tragen den Handy-Code der Datei'
        foreach ($i in @($ai[0].items)) { Assert-True ($i.selected -and $i.aiPick -and [string]$i.aiReason -and @($i.steps).Count -ge 2 -and $i.risk -eq 'safe') ('vorgewählt, Begründung, Menüpfad, sicher: ' + $i.id) }
        $all = @(@($p.groups) | ForEach-Object { $_.items } | ForEach-Object { [string]$_.id })
        Assert-Equal @($all | Select-Object -Unique).Count $all.Count 'jeder Punkt steht nur einmal im Plan'
        $core = @(@($p.groups | Where-Object { $_.id -eq 'main' }) | ForEach-Object { $_.items } | Where-Object { $_.id -eq 'ram-profile' })
        Assert-True ($core.Count -eq 1 -and $core[0].aiPick -eq $true -and [string]$core[0].aiReason) 'RAM-Profil bleibt in der Hauptgruppe, trägt aber die Begründung von Claude Code'
        # the gate: after the logout the plan is the old one again
        Set-TestCc 'logged-out'
        $p2 = (Invoke-TestJob 'bios-plan' @{} -NoLogin).result.plan
        Assert-True (@($p2.groups | Where-Object { $_.id -eq 'ai' }).Count -eq 0) 'abgemeldet: keine KI-Gruppe'
        Assert-Equal (@($base.groups | ForEach-Object { $_.id }) -join ',') (@($p2.groups | ForEach-Object { $_.id }) -join ',') 'ohne Claude Code: dieselben Gruppen wie vorher'
        Assert-Equal $base.total $p2.total 'und derselbe Umfang'
    }
}

# ==================================================================== the one-click plan + the download folder

Test-Case 'biosone' 'bios-oneclick-plan: ohne Claude Code / Analyse gesperrt; mit beidem alle Ziele inkl. optionaler, die 3 Tasten, was VELOX nicht messen kann, ehrlicher Text; die Stick-Frage nur wenn die Analyse einen Stick-Update-Weg nennt' {
    $null = New-OcContext 'gigabyte-b650-blocked' 'gigabyte-b650-7700x'
    Use-FakeClaude 'ok' -NoCli {
        Set-TestCc 'missing'
        $r = (Invoke-TestJob 'bios-oneclick-plan' @{} -NoLogin).result
        Assert-True ($r.ok -eq $false -and $r.claudeCode.ready -eq $false -and $r.reason -match 'Claude Code') 'ohne Claude Code: nicht möglich, klarer Grund'
        Set-TestCc 'ready'
        $r = (Invoke-TestJob 'bios-oneclick-plan' @{} -NoLogin).result
        Assert-True ($r.ok -eq $false -and $r.reason -match 'analysiert') 'ohne Analyse: erst analysieren'
        $null = Get-AnalyzeResult (Invoke-TestJob 'ai-analyze' @{ goal = 'gaming'; force = $true } -NoLogin)
        $r = (Invoke-TestJob 'bios-oneclick-plan' @{} -NoLogin).result
        Assert-True ($r.ok -and $r.mode -eq 'board' -and $r.vendor -eq 'gigabyte') 'Gigabyte = Mainboard-Weg'
        $g = @($r.goals | ForEach-Object { $_.goal })
        Assert-True ($g -contains 'ram-profile' -and $g -contains 'secure-boot') ('Ziele: ' + ($g -join ','))
        Assert-True (@($r.goals | Where-Object { $_.optional }).Count -ge 2) 'optionale Ziele sind dabei und als optional gekennzeichnet'
        foreach ($x in @($r.goals | Where-Object { $_.way -eq 'menu' })) { Assert-True (@($x.menu).Count -ge 2 -and $x.reason) ('Menüpfad + Begründung: ' + $x.goal) }
        Assert-True ($r.watch -contains 'ram-profile' -and $r.watch -contains 'secure-boot') 'vorgemerkt für die Nachprüfung'
        $pbo = @($r.goals | Where-Object { $_.goal -eq 'pbo-standard' })
        Assert-True ($pbo.Count -eq 1 -and $pbo[0].siteCode -eq 'ps' -and @($r.goals | Where-Object { $_.goal -eq 'ram-profile' })[0].siteCode -eq '') 'Handy-Code nur für die optionalen Ziele der Datei (ps), nicht für Kernziele'
        Assert-True ($r.unmeasurable.Count -ge 1 -and @($r.unmeasurable | Where-Object { Test-VxBiosGoalMeasurable $_ }).Count -eq 0) ('nicht messbar (ehrlich): ' + ($r.unmeasurable -join ','))
        Assert-True (@($r.lastPress.pressList).Count -ge 2 -and @($r.lastPress.pressList).Count -le 3 -and [string]$r.lastPress.saveKey -match 'F10') ('2-3 Tasten: ' + (@($r.lastPress.pressList | ForEach-Object { $_.key })) -join ' | ')
        Assert-True ($r.honest -match 'keine Schnittstelle' -and $r.honest -match 'Gigabyte') 'ehrlich: keine Windows-Schnittstelle'
        Assert-True ($r.needsStick -eq $true -and $r.update.way -eq 'usb-stick') 'altes BIOS, Hersteller sperrt: Claude Code schlägt den Stick-Weg vor'
        Assert-Equal 30 $r.countdownSec 'Countdown 30 s'
    }
    # an OLD BIOS on a board whose vendor page VELOX cannot read: Claude Code may propose the update over download folder + stick
    $ans = New-OcAnswerFile @((Get-OcStep 'ram-profile' 'menu' 'on')) @() 'usb-stick'
    $null = New-OcContext 'gigabyte-b650-blocked' 'gigabyte-b650-7700x'
    Invoke-OcWithAnswer $ans {
        Set-TestCc 'ready'
        $r = Get-AnalyzeResult (Invoke-TestJob 'ai-analyze' @{ goal = 'gaming'; force = $true } -NoLogin)
        Assert-True ($null -ne $r.bios.update -and $r.bios.update.way -eq 'usb-stick' -and $r.bios.update.unknownLatest -eq $true -and $r.bios.update.preselected -eq $false) 'Stick-Update vorgeschlagen (BIOS alt, neue Version unbekannt), nie vorausgewählt'
        $p = (Invoke-TestJob 'bios-oneclick-plan' @{} -NoLogin).result
        Assert-True ($p.ok -and $p.needsStick -eq $true -and $p.lastPress.flash.name -match 'Q-Flash' -and @($p.lastPress.flash.steps).Count -ge 2) 'Stick nötig: Q-Flash mit seinen Tasten'
        Assert-True ($p.honest -match '3 Tasten') ('ehrlich: ' + $p.honest)
    }
    # a young BIOS: no stick update is offered
    $null = New-OcContext 'gigabyte-b650-blocked' 'gigabyte-b650-7700x'
    $global:VxCtx.Cache['dummy'] = 1
    $raw = Get-VxBiosRaw; $facts = ConvertTo-VxBiosFacts $raw @() (Import-VxBiosData)
    Assert-True ($null -ne (Get-VxAnalyzeUpdateState $facts 'gigabyte')) 'alt: Angebot da'
    $facts.bios.ageMonths = 6
    Assert-True ($null -eq (Get-VxAnalyzeUpdateState $facts 'gigabyte')) 'jung: kein Update-Angebot'
    Assert-True ($null -eq (Get-VxAnalyzeUpdateState $facts 'dell')) 'Dell: nie über den Stick-Weg'
}

Test-Case 'biosone' 'bios-download-poll: nur lokal; leerer Ordner -> nicht gefunden; die passende ZIP, die der Nutzer ablegt, wird erkannt (falsche nicht); danach kann der Stick daraus vorbereitet werden' {
    $null = New-OcContext 'gigabyte-b650-blocked' 'gigabyte-b650-7700x'
    $dl = New-TempDir 'downloads'
    $sim = Get-VxBiosSimAuto; $sim.update.board.downloadsDir = $dl
    $r = (Invoke-TestJob 'bios-download-poll' @{}).result
    Assert-True ($r.ok -and $r.found -eq $false -and @($r.candidates).Count -eq 0) 'leer: noch nichts da'
    New-VxSimBoardZip (Join-Path $dl 'irgendwas.zip') @{ zip = @(@{ name = 'foto.jpg'; size = 100 }) }
    Assert-True ((Invoke-TestJob 'bios-download-poll' @{}).result.found -eq $false) 'fremde Datei zählt nicht'
    New-VxSimBoardZip (Join-Path $dl 'mb_bios_b650-aorus-elite-ax_f8.zip') @{ zip = @(@{ name = 'B650AEAX.F8'; size = 4096 }, @{ name = 'Q-Flash.txt'; size = 200 }) }
    $r = (Invoke-TestJob 'bios-download-poll' @{}).result
    Assert-True ($r.found -and $r.best.fits -and $r.best.version -eq 'F8' -and $r.best.name -match 'f8') ('gefunden: ' + $r.best.name)
    Assert-True ($r.best.newer -eq $true) 'F8 ist neuer als das BIOS F5 des PCs'
    New-VxSimBoardZip (Join-Path $dl 'mb_bios_b650-aorus-elite-ax_f5.zip') @{ zip = @(@{ name = 'B650AEAX.F5'; size = 4096 }) }
    $same = @((Invoke-TestJob 'bios-download-poll' @{}).result.candidates | Where-Object { $_.version -eq 'F5' })
    Assert-True ($same.Count -eq 1 -and $same[0].newer -eq $false) 'die gleiche Version wie auf dem PC ist nicht neuer'
    # the stick from that file (the one confirmation of the flow = confirm + acknowledged)
    $drives = (Invoke-TestJob 'bios-usb-list' @{}).result.drives
    $ok = @($drives | Where-Object { $_.eligible })
    Assert-Equal 1 $ok.Count 'genau ein passender Stick -> die Oberfläche schlägt ihn von selbst vor'
    $p = @{ confirm = $true; acknowledged = $true; token = ''; drive = [string]$ok[0].letter; serial = [string]$ok[0].serial; source = 'downloads'; target = 'bios'; downloadPath = [string]$r.best.path }
    Use-FakeClaude 'ok' -NoCli {
        Set-TestCc 'missing'
        $x = Invoke-TestJob 'bios-usb-prepare' $p -NoLogin
        Assert-Equal 'error' $x.status 'ohne Claude Code gesperrt (Stick vorbereiten bleibt Teil der Automatik)'
        Set-TestCc 'ready'
        $x = Invoke-TestJob 'bios-usb-prepare' $p -NoLogin
        Assert-True ($x.status -eq 'done' -and $x.result.ok -and $x.result.fileOnStick -eq 'B650AEAX.F8') ('Stick vorbereitet: ' + $x.error)
    }
}

Test-Case 'biosone' 'bios-download-poll: liegen mehrere passende Dateien da, gewinnt die neueste Version (nicht die zuletzt gespeicherte); eine ältere als das BIOS des PCs ist nie „die richtige“' {
    $null = New-OcContext 'gigabyte-b650-blocked' 'gigabyte-b650-7700x'
    $dl = New-TempDir 'downloads'
    $sim = Get-VxBiosSimAuto; $sim.update.board.downloadsDir = $dl
    New-VxSimBoardZip (Join-Path $dl 'mb_bios_b650-aorus-elite-ax_f4.zip') @{ zip = @(@{ name = 'B650AEAX.F4'; size = 4096 }) }
    $r = (Invoke-TestJob 'bios-download-poll' @{}).result
    Assert-True (-not $r.found -and @($r.candidates).Count -eq 1) 'nur eine ältere Datei (F4 < F5 des PCs): nichts gefunden'
    New-VxSimBoardZip (Join-Path $dl 'mb_bios_b650-aorus-elite-ax_f8.zip') @{ zip = @(@{ name = 'B650AEAX.F8'; size = 4096 }) }
    Start-Sleep -Milliseconds 1100
    New-VxSimBoardZip (Join-Path $dl 'mb_bios_b650-aorus-elite-ax_f7.zip') @{ zip = @(@{ name = 'B650AEAX.F7'; size = 4096 }) }
    $r = (Invoke-TestJob 'bios-download-poll' @{}).result
    Assert-True ($r.found -and $r.best.version -eq 'F8') ('neueste Version gewinnt: ' + $r.best.version)
    Assert-Equal 'F8,F7,F4' ((@($r.candidates) | ForEach-Object { $_.version }) -join ',') 'Reihenfolge: passend und neu zuerst'
    Assert-Equal 'downloads' ([string]$r.best.origin) 'Herkunft: Download-Ordner'
}

Test-Case 'biosone' 'Kein „Titel: Titel: …“ (4.2.3): die Begründungen tragen den Namen nicht doppelt - weder in der Analyse noch im Ein-Klick-Plan noch im BIOS-Plan; auch eine ältere gespeicherte Analyse wird beim Lesen bereinigt' {
    Assert-Equal 'Mehr FPS in CPU-lastigen Spielen.' (Remove-VxReasonEcho 'RAM-Profil: Mehr FPS in CPU-lastigen Spielen.' 'RAM-Profil') 'Titel vorne weg'
    Assert-Equal 'Mehr FPS.' (Remove-VxReasonEcho 'RAM-Profil: RAM-Profil: mehr FPS.' 'RAM-Profil') 'auch doppelt'
    Assert-Equal 'Etwas kühler.' (Remove-VxReasonEcho 'Lüfter – etwas kühler. Stufe: Standard.' 'Lüfter' 'Standard') 'Stufe hinten weg'
    Assert-Equal 'RAM-Profilwechsel ist gut.' (Remove-VxReasonEcho 'RAM-Profilwechsel ist gut.' 'RAM-Profil') 'ohne Trennzeichen bleibt alles'
    Assert-Equal 'Nur der Titel' (Remove-VxReasonEcho 'Nur der Titel' 'Nur der Titel') 'nur der Titel bleibt stehen (nie leer)'
    $null = New-OcContext 'gigabyte-b650-blocked' 'gigabyte-b650-7700x'
    Use-FakeClaude 'ok' -NoCli {
        Set-TestCc 'ready'
        $an = Get-AnalyzeResult (Invoke-TestJob 'ai-analyze' @{ goal = 'gaming'; force = $true } -NoLogin)
        foreach ($st in @($an.bios.steps)) { Assert-True (-not ([string]$st.reason).StartsWith([string]$st.title + ':')) ('Analyse: ' + $st.reason) }
        $oc = (Invoke-TestJob 'bios-oneclick-plan' @{} -NoLogin).result
        foreach ($g in @($oc.goals)) { Assert-True (-not ([string]$g.reason).StartsWith([string]$g.title + ':') -and ([string]$g.reason) -notmatch 'Stufe: ') ('Ein-Klick: ' + $g.title + ' / ' + $g.reason) }
        $p = (Invoke-TestJob 'bios-plan' @{} -NoLogin).result.plan
        foreach ($i in @(@($p.groups) | ForEach-Object { $_.items } | Where-Object { [string]$_.aiReason })) { Assert-True (-not ([string]$i.aiReason).StartsWith([string]$i.title + ':')) ('Plan: ' + $i.aiReason) }
    }
    # an answer that repeats the title itself (as stored by 4.2.2) is cleaned when it is read
    $f = New-OcAnswerFile @((Get-OcStep 'ram-profile' 'menu' '' 'RAM-Profil (XMP/EXPO): Mehr Tempo für den Speicher.'))
    $null = New-OcContext 'gigabyte-b650-blocked' 'gigabyte-b650-7700x'
    Invoke-OcWithAnswer $f {
        Set-TestCc 'ready'
        $an = Get-AnalyzeResult (Invoke-TestJob 'ai-analyze' @{ goal = 'gaming'; force = $true } -NoLogin)
        $st = @($an.bios.steps | Where-Object { $_.goal -eq 'ram-profile' })
        Assert-True ($st.Count -eq 1 -and -not ([string]$st[0].reason).StartsWith([string]$st[0].title)) ('bereinigt: ' + [string]$st[0].title + ' / ' + [string]$st[0].reason)
    }
}

# ==================================================================== end to end

Test-Case 'biosone' 'Ende-zu-Ende Gigabyte: Analyse -> Datei aus dem Download-Ordner -> Stick -> Neustart ins BIOS mit allen vorgewählten Zielen -> (simulierter) Neustart -> Nachprüfung zeigt, was jetzt gilt und was VELOX nicht messen kann' {
    $null = New-OcContext 'gigabyte-b650-blocked' 'gigabyte-b650-7700x'
    $dl = New-TempDir 'downloads'
    $sim = Get-VxBiosSimAuto; $sim.update.board.downloadsDir = $dl
    Use-FakeClaude 'ok' -NoCli {
        Set-TestCc 'ready'
        $null = Get-AnalyzeResult (Invoke-TestJob 'ai-analyze' @{ goal = 'gaming'; force = $true } -NoLogin)
        $plan = (Invoke-TestJob 'bios-oneclick-plan' @{} -NoLogin).result
        New-VxSimBoardZip (Join-Path $dl 'mb_bios_b650-aorus-elite-ax_f8.zip') @{ zip = @(@{ name = 'B650AEAX.F8'; size = 4096 }, @{ name = 'Q-Flash.txt'; size = 200 }) }
        $poll = (Invoke-TestJob 'bios-download-poll' @{}).result
        $d = @((Invoke-TestJob 'bios-usb-list' @{}).result.drives | Where-Object { $_.eligible })[0]
        $st = Invoke-TestJob 'bios-usb-prepare' @{ confirm = $true; acknowledged = $true; token = ''; drive = [string]$d.letter; serial = [string]$d.serial; source = 'downloads'; target = 'bios'; downloadPath = [string]$poll.best.path } -NoLogin
        Assert-True ($st.status -eq 'done' -and $st.result.ok) ('Stick: ' + $st.error)
        $rb = Invoke-TestJob 'bios-reboot' @{ suspendBitLocker = $true; watch = @($plan.watch) } -NoLogin
        Assert-True ($rb.status -eq 'done' -and $rb.result.simulated -and @($rb.result.watching) -contains 'ram-profile') 'Neustart ins BIOS (nur protokolliert) mit den vorgewählten Zielen'
        # the user sets it in the BIOS (simulated) and VELOX re-reads by itself
        $s = Get-VxBiosSimAuto; $s.overlay['ram-profile'] = $true; $s.overlay['secure-boot'] = $true; $s.overlay['rebar'] = $true
        $rc = (Invoke-TestJob 'bios-recheck' @{ simulateReboot = $true } -NoLogin).result
        $by = @{}; foreach ($i in @($rc.items)) { $by[[string]$i.goal] = $i }
        Assert-Equal 'done' $by['ram-profile'].state 'RAM-Profil: erledigt'
        Assert-Equal 'done' $by['secure-boot'].state 'Secure Boot: erledigt'
        foreach ($u in @($plan.unmeasurable)) { Assert-True (-not $by.ContainsKey($u)) ('nicht Messbares wird nicht als „erledigt“ behauptet: ' + $u) }
        Assert-Equal 0 (Get-VxBiosPendingSummary).count 'Merkbuch leer'
    }
}

Test-Case 'biosone' 'Ende-zu-Ende Dell: eine Bestätigung setzt alle vorgewählten WMI-Ziele in einem Durchgang (BitLocker pausiert), Neustart, Nachprüfung automatisch; was die Schnittstelle nicht kann, bleibt als Liste' {
    $null = New-OcContext 'dell-alienware'
    Use-FakeClaude 'ok' -NoCli {
        Set-TestCc 'ready'
        $an = Get-AnalyzeResult (Invoke-TestJob 'ai-analyze' @{ goal = 'gaming'; force = $true } -NoLogin)
        $plan = (Invoke-TestJob 'bios-oneclick-plan' @{} -NoLogin).result
        Assert-True ($plan.ok -and $plan.mode -eq 'wmi' -and $plan.vendor -eq 'dell') 'Dell: Herstellerschnittstelle'
        $wmi = @($plan.goals | Where-Object { $_.way -eq 'wmi' -and $_.preselected })
        Assert-True ($wmi.Count -ge 2) ('mehrere WMI-Ziele vorgewählt: ' + (($wmi | ForEach-Object { $_.goal }) -join ','))
        Assert-True (@($wmi | Where-Object { $_.goal -eq 'ram-profile' }).Count -eq 1) 'XMP/EXPO Profil 1 ist dabei (Herstellerstandard)'
        $pick = @($plan.goals | Where-Object { $_.preselected } | ForEach-Object { $_.goal })
        $rep = Get-AnalyzeResult (Invoke-TestJob 'ai-analyze-apply' @{ id = [string]$an.id; tweaks = @(); games = @(); bios = $pick } -NoLogin)
        Assert-True ($rep.ok -and $null -ne $rep.bios -and $rep.bios.ok) 'ein Durchgang'
        Assert-True (@($rep.bios.results | Where-Object { $_.ok }).Count -eq $wmi.Count) 'alle WMI-Ziele gesetzt'
        $rb = Invoke-TestJob 'bios-reboot' @{ suspendBitLocker = $true; watch = @($rep.watching) } -NoLogin
        Assert-True ($rb.status -eq 'done') 'Neustart angeboten und (simuliert) ausgeführt'
        $rc = (Invoke-TestJob 'bios-recheck' @{ simulateReboot = $true } -NoLogin).result
        Assert-True ($rc.checked -and $rc.summary.done -ge $wmi.Count -and $rc.summary.failed -eq 0) ('Nachprüfung: ' + ($rc.summary | ConvertTo-Json -Compress))
    }
}

# ==================================================================== gate + source

Test-Case 'biosone' 'Tor: bios-oneclick-plan und bios-download-poll schreiben nichts und bleiben frei (der BIOS-Plan bleibt frei); alles, was etwas ändert, bleibt gesperrt; im Quelltext kein Schreiben ins BIOS, kein Formatieren, kein Netz' {
    $null = New-OcContext 'gigabyte-b650-blocked' 'gigabyte-b650-7700x'
    foreach ($t in @('bios-oneclick-plan', 'bios-download-poll')) {
        Assert-True ((Get-VxJobTypes) -contains $t) ($t + ' ist ein Job-Typ')
        Assert-True ($null -eq (Get-VxCcGateFeatureOf $t @{})) ($t + ' ist frei (nur Lesen)')
        Assert-True ((Get-VxMutatingJobTypes) -notcontains $t) ($t + ' ändert nichts')
    }
    foreach ($t in @('bios-usb-prepare', 'bios-settings-apply', 'ai-analyze-apply')) { Assert-True ($null -ne (Get-VxCcGateFeatureOf $t @{})) ($t + ' bleibt gesperrt') }
    $src = [IO.File]::ReadAllText((Join-Path (Join-Path $AppRoot 'core') 'BiosPlan.ps1'), [Text.Encoding]::UTF8)
    $part = $src.Substring($src.IndexOf('VELOX 4.2: optional goals'))
    foreach ($bad in @('Format-Volume', 'Start-Process', 'Invoke-VxNative', 'Invoke-WebRequest', 'Invoke-RestMethod', 'Set-VxBios', 'Remove-Item', 'shutdown', 'Write-VxJsonFile')) { Assert-True ($part.IndexOf($bad, [StringComparison]::OrdinalIgnoreCase) -lt 0) ('Ein-Klick-Teil enthält nie ' + $bad) }
}

# ==================================================================== mock data = backend (tests/ui/biosoneclick-sample.json)

Test-Case 'biosone' 'Mock-Daten = Backend (tests/ui/biosoneclick-sample.json): Analyse, Ein-Klick-Plan, BIOS-Plan mit Auswahl von Claude Code, Download-Ordner, Stick, Nachprüfung (Gigabyte) und der Dell-Durchgang' {
    $volatile = @('scanned', 'checkedAt', 'durationMs', 'appliedAt', 'startedAt', 'at', 'backupId', 'bootTime', 'modified', 'polledAt', 'fingerprint')
    function ConvertTo-OcCanon($o) {
        if ($null -eq $o) { return $null }
        if ($o -is [string]) { return ((($o -replace '\d{14}', '00000000000000') -replace 'velox-test-[a-z]+-[0-9a-f]{8}', 'velox-test-x-00000000') -replace 'an-\d{8}-\d{6}-[0-9a-f]+', 'an-00000000-000000-0000') }
        if ($o -is [System.Collections.IDictionary] -or $o -is [System.Management.Automation.PSCustomObject]) {
            $d = [ordered]@{}
            $keys = if ($o -is [System.Collections.IDictionary]) { @($o.Keys) } else { @($o.PSObject.Properties.Name) }
            foreach ($k in ($keys | Sort-Object)) {
                if ($volatile -contains [string]$k) { continue }
                $v = if ($o -is [System.Collections.IDictionary]) { $o[$k] } else { $o.$k }
                $d[[string]$k] = ConvertTo-OcCanon $v
            }
            return $d
        }
        if ($o -is [System.Collections.IEnumerable] -and $o -isnot [string]) { return ,@(foreach ($i in $o) { ConvertTo-OcCanon $i }) }
        return $o
    }
    $out = [ordered]@{}
    # --- Gigabyte B650 AORUS ELITE AX: the manufacturer says no to automatic readers -> download folder; one fitting stick; the plan with the picks of Claude Code
    $null = New-OcContext 'gigabyte-b650-blocked' 'gigabyte-b650-7700x'
    $dl = New-TempDir 'downloads'
    $sim = Get-VxBiosSimAuto; $sim.update.board.downloadsDir = $dl
    $g = [ordered]@{}
    Use-FakeClaude 'ok' -NoCli {
        Set-TestCc 'ready'
        $g.caps = Get-VxBiosCapabilities
        $g.scan = (Invoke-TestJob 'bios-scan' @{}).result
        $g.settings = (Invoke-TestJob 'bios-settings' @{}).result
        $g.check = (Invoke-TestJob 'bios-update-check' @{} -NoLogin).result
        $g.usbList = (Invoke-TestJob 'bios-usb-list' @{}).result
        $g.poll = [ordered]@{ empty = (Invoke-TestJob 'bios-download-poll' @{}).result }
        $g.analysis = Get-AnalyzeResult (Invoke-TestJob 'ai-analyze' @{ goal = 'gaming'; force = $true } -NoLogin)
        $g.plan = (Invoke-TestJob 'bios-plan' @{} -NoLogin).result
        $g.oneclick = (Invoke-TestJob 'bios-oneclick-plan' @{} -NoLogin).result
        New-VxSimBoardZip (Join-Path $dl 'mb_bios_b650-aorus-elite-ax_f8.zip') @{ zip = @(@{ name = 'B650AEAX.F8'; size = 4096 }, @{ name = 'Q-Flash.txt'; size = 200 }) }
        $g.poll.found = (Invoke-TestJob 'bios-download-poll' @{}).result
        $d = @($g.usbList.drives | Where-Object { $_.eligible })[0]
        $g.prepare = (Invoke-TestJob 'bios-usb-prepare' @{ confirm = $true; acknowledged = $true; token = ''; drive = [string]$d.letter; serial = [string]$d.serial; source = 'downloads'; target = 'bios'; downloadPath = [string]$g.poll.found.best.path } -NoLogin).result
        $rb = Invoke-TestJob 'bios-reboot' @{ suspendBitLocker = $true; watch = @($g.oneclick.watch) } -NoLogin
        $g.watch = [ordered]@{ reboot = $rb.result; recheckWaiting = (Invoke-TestJob 'bios-recheck' @{} -NoLogin).result }
        $s = Get-VxBiosSimAuto; foreach ($i in @($g.oneclick.watch)) { $s.overlay[[string]$i] = $true }
        $g.watch.recheckDone = (Invoke-TestJob 'bios-recheck' @{ simulateReboot = $true } -NoLogin).result
    }
    $out['gigabyteOc'] = $g
    # --- Dell Alienware: the vendor interface, one pass
    $null = New-OcContext 'dell-alienware'
    $dl = [ordered]@{}
    Use-FakeClaude 'ok' -NoCli {
        Set-TestCc 'ready'
        $dl.analysis = Get-AnalyzeResult (Invoke-TestJob 'ai-analyze' @{ goal = 'gaming'; force = $true } -NoLogin)
        $dl.oneclick = (Invoke-TestJob 'bios-oneclick-plan' @{} -NoLogin).result
    }
    $out['dellOc'] = $dl
    $snap = Join-Path (Join-Path (Join-Path $AppRoot 'tests') 'ui') 'biosoneclick-sample.json'
    $nowJson = ConvertTo-Json -InputObject (ConvertTo-OcCanon $out) -Depth 40 -Compress
    if ([Environment]::GetEnvironmentVariable('VELOX_UPDATE_SNAPSHOTS') -eq '1') {
        [IO.File]::WriteAllText($snap, (ConvertTo-Json -InputObject (ConvertFrom-Json $nowJson) -Depth 40) + "`n", (New-Object Text.UTF8Encoding($false)))
        Add-Note 'tests/ui/biosoneclick-sample.json neu geschrieben.'
    }
    Assert-True ([IO.File]::Exists($snap)) 'tests/ui/biosoneclick-sample.json fehlt (VELOX_UPDATE_SNAPSHOTS=1 pwsh tests/Run-Tests.ps1 -Only biosone)'
    $old = ConvertTo-Json -InputObject (ConvertTo-OcCanon (ConvertFrom-Json ([IO.File]::ReadAllText($snap, [Text.Encoding]::UTF8)))) -Depth 40 -Compress
    Assert-True ($old -eq $nowJson) 'tests/ui/biosoneclick-sample.json ist veraltet: VELOX_UPDATE_SNAPSHOTS=1 pwsh tests/Run-Tests.ps1 -Only biosone'
}
