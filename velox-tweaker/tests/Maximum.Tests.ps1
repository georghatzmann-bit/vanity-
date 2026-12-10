# VELOX - tests/Maximum.Tests.ps1
# VELOX 4.1 (group "maximum"): the new catalog tweaks (sources, detect / apply / revert, ONE undo) and the package "Maximum - alles rausholen"
# with its optional row "Noch mehr, mit Risiko" (data/presets.json base.optional): what is automatic, what is not, which rules the preview applies.
# Dot-sourced by tests/Run-Tests.ps1 after Register.Tests.ps1 (uses New-PlanContext, New-PlanItems, Get-SimSnapshot). Simulate mode only.

# The tweaks VELOX 4.1 brought (H3). Each needs real sources, a revert and an honest risk.
$script:Vx41NewIds = @(
    'services.task-maps-off', 'services.task-nettrace-off', 'services.task-office-telemetry-off', 'services.task-ceip-kernel-off',
    'services.task-mobilebroadband-off', 'services.task-location-off', 'services.task-workfolders-off', 'services.task-diagnosis-off',
    'services.lanmanserver-off',
    'system.wu-no-auto-reboot', 'system.defender-no-catchup-scan', 'system.defender-no-scan-on-update', 'system.feature-powershell2-off',
    'privacy.chrome-telemetry-off', 'privacy.firefox-telemetry-off', 'privacy.autologgers-off', 'privacy.workplace-join-off',
    'debloat.chrome-background-off', 'debloat.onedrive-backup-nag-off', 'debloat.spotlight-desktop-off', 'debloat.spotlight-settings-off',
    'latency.audio-ducking-off', 'network.nic-selective-suspend-off', 'network.wpad-off', 'power.max-cpu-state-100'
)

function Get-PresetEntryById([string]$Id) { return Get-VxPresetEntry $Id }

Test-Case 'maximum' 'Neue Tweaks (4.1): Quellen mit https-Link, ehrliches Risiko, Warnung bei „Mittel“, Detect / Apply / Revert hin und zurück' {
    $ctx = New-PlanContext
    $bad = New-Object System.Collections.ArrayList
    $rounded = 0; $na = 0; $noop = 0
    foreach ($id in $script:Vx41NewIds) {
        $t = Get-VxTweak $id
        if ($null -eq $t) { [void]$bad.Add($id + ': nicht im Katalog'); continue }
        $src = @($t.sources)
        if ($src.Count -lt 1 -or $src.Count -gt 4) { [void]$bad.Add($id + ': Quellen fehlen'); continue }
        foreach ($s in $src) { if ([string]$s.url -notmatch '^https://[^\s]+$' -or [string]::IsNullOrWhiteSpace([string]$s.title)) { [void]$bad.Add($id + ': Quelle ohne https-Link') } }
        if ([string]$t.risk -eq 'risky') { [void]$bad.Add($id + ': riskant gehört nicht in die neuen Tweaks dieses Pakets') }
        if ([string]$t.risk -eq 'moderate' -and [string]::IsNullOrWhiteSpace([string]$t.warning)) { [void]$bad.Add($id + ': „Mittel“ ohne Nachteil') }
        if ((Get-VxTweakKind $t) -ne 'toggle') { [void]$bad.Add($id + ': kein Schalter'); continue }
        # every action can be read, set and set back (detect / apply / revert exist)
        foreach ($a in @($t.actions)) {
            if ([string]$a.type -eq 'ps') { foreach ($f in @('apply', 'revert', 'detect')) { if ([string]::IsNullOrWhiteSpace([string]$a.$f)) { [void]$bad.Add($id + ': ps ohne ' + $f) } } }
        }
        $before = Get-Status $id
        if ($before -eq 'na') { $na++; continue }
        $rest = 'default'
        if (Test-TweakIsNoop $t) { $rest = 'applied'; $noop++ }
        if ($before -ne $rest) { [void]$bad.Add(($id + ': vorher ' + $before)); continue }
        $r = Invoke-Change $id 'apply'
        if (-not $r.ok -or $r.status -ne 'applied') { [void]$bad.Add(($id + ': apply -> ' + $r.status + ' ' + $r.error)); continue }
        $r = Invoke-Change $id 'revert'
        if (-not $r.ok -or $r.status -ne $rest) { [void]$bad.Add(($id + ': revert -> ' + $r.status + ' ' + $r.error)); continue }
        $rounded++
    }
    Add-Note ("Neue Tweaks 4.1: {0} hin und zurück geprüft ({1} davon schon Windows-Standard), {2} im simulierten Desktop nicht anwendbar." -f $rounded, $noop, $na)
    Assert-True ($bad.Count -eq 0) ('Probleme: ' + ($bad -join ' || '))
    Assert-True ($rounded -ge 15) 'der Großteil läuft im simulierten Desktop'
}

Test-Case 'maximum' 'Neue Tweaks (4.1): ein Plan-Lauf setzt alle, EIN Rückgängig stellt jeden vorherigen Wert exakt wieder her' {
    $ctx = New-PlanContext
    $start = Get-SimSnapshot
    $items = @(New-PlanItems -On $script:Vx41NewIds)
    $j = Invoke-TestJob 'plan-apply' @{ plan = @{ source = 'manual'; label = 'Neue Tweaks'; items = $items } }
    Assert-True ($j.status -eq 'done') 'Lauf fertig'
    Assert-True ($j.result.counts.ok -ge 15 -and $j.result.counts.failed -eq 0) ('Lauf ohne Fehler, ok=' + $j.result.counts.ok)
    Assert-True ($j.result.verify.mismatches.Count -eq 0) 'Windows liest alles so zurück, wie es gesetzt wurde'
    Assert-True ((Get-SimSnapshot) -ne $start) 'es hat sich etwas geändert'
    $u = Invoke-TestJob 'plan-undo' @{ runId = [string]$j.result.runId }
    Assert-True ($u.status -eq 'done') 'Rückgängig fertig'
    Assert-Equal $start (Get-SimSnapshot) 'alles wie vorher'
}

Test-Case 'maximum' 'Paket Maximum: Grundpaket auf Esport, nichts Riskantes automatisch, Risiko-Zeile getrennt und aus dem Paket heraus' {
    $ctx = New-PlanContext
    $mx = Get-PresetEntryById 'maximum'
    Assert-True ($null -ne $mx -and [string]$mx.type -eq 'base') 'Grundpaket vorhanden'
    Assert-Equal 'competitive' ([string]$mx.extends) 'baut auf Esport auf'
    Assert-Equal 'moderate' ([string]$mx.maxRisk) 'ehrliche Risiko-Marke'
    Assert-True (@($mx.recommendedFor).Count -eq 1 -and [string]@($mx.recommendedFor)[0] -eq 'desktop') 'nur für Desktop-PCs empfohlen'
    $comp = Get-VxPresetEntry 'competitive'
    $missing = @(@($comp.ids) | Where-Object { @($mx.ids) -notcontains $_ })
    Assert-Equal 0 $missing.Count 'enthält alles aus Esport'
    Assert-True (@($mx.ids).Count -gt @($comp.ids).Count + 10) 'bringt deutlich mehr mit'
    foreach ($id in @($mx.ids)) {
        $t = Get-VxTweak $id
        Assert-True ($null -ne $t) ('Tweak existiert: ' + $id)
        Assert-True ([string]$t.risk -ne 'risky' -and @($t.tags) -notcontains 'security-off') ('automatisch nie riskant: ' + $id)
        Assert-True ((Get-VxTweakKind $t) -eq 'toggle') ('nur Schalter: ' + $id)
    }
    $opt = $mx.optional
    Assert-True ($null -ne $opt -and [string]$opt.name -eq 'Noch mehr, mit Risiko') 'Risiko-Zeile heißt wie versprochen'
    $oids = @($opt.ids)
    Assert-True ($oids.Count -ge 3) 'mehrere Schalter in der Zeile'
    foreach ($id in $oids) {
        Assert-True (@($mx.ids) -notcontains $id) ('nicht automatisch: ' + $id)
        $t = Get-VxTweak $id
        Assert-True ($null -ne $t -and [string]$t.risk -ne 'safe') ('hat einen Preis: ' + $id)
    }
    Assert-True (@($oids | Where-Object { [string](Get-VxTweak $_).risk -eq 'risky' }).Count -ge 1) 'echt Riskantes ist dabei - aber nur hier'
    # no other base offers a risk row; the laptop package never contains anything of Maximum's own
    foreach ($b in @($ctx.Catalog.presets | Where-Object { $_.type -eq 'base' -and $_.id -ne 'maximum' })) { Assert-True ($null -eq (Get-VxProp $b 'optional')) ('keine Risiko-Zeile bei ' + $b.id) }
    $lap = Get-VxPresetEntry 'laptop'
    $own = @(@($mx.ids) | Where-Object { @($comp.ids) -notcontains $_ })
    Assert-Equal 0 @(@($lap.ids) | Where-Object { $own -contains $_ -or $oids -contains $_ }).Count 'Laptop-Paket bekommt nichts vom Maximum'
    Assert-Equal 0 @(@($lap.ids) | Where-Object { @((Get-VxTweak $_).tags) -contains 'laptop-bad' }).Count 'Laptop-Paket ohne Akku-Fresser'
    # Resolve-VxPreset knows it, the Automatisch-passend base ("safe") carries the new safe tweaks
    $r = Resolve-VxPreset 'maximum'
    Assert-True ($null -ne $r -and @($r.ids).Count -ge @($comp.ids).Count) 'Resolve-VxPreset lädt Maximum'
    $safe = Get-VxPresetEntry 'safe'
    foreach ($id in @('services.task-maps-off', 'privacy.autologgers-off', 'debloat.chrome-background-off', 'privacy.chrome-telemetry-off')) { Assert-True (@($safe.ids) -contains $id) ('Sicherer Boost enthält ' + $id) }
    foreach ($id in @('system.wu-no-auto-reboot', 'system.defender-no-catchup-scan')) { Assert-True (@($safe.ids) -notcontains $id -and @($mx.ids) -contains $id) ($id + ' nur im Maximum') }
}

Test-Case 'maximum' 'Maximum: Ryzen X3D mit zwei Chiplets lässt Energieplan und Kern-Parken weg, Exklusiv-Gruppen und Desktop-Regeln greifen in der Vorschau' {
    $ctx = New-PlanContext
    $mx = Get-VxPresetEntry 'maximum'
    $ctx.State.profile.cpu.name = 'AMD Ryzen 9 7950X3D 16-Core Processor'
    $r = Resolve-VxPreset 'maximum' $ctx.State.profile
    Assert-True (@($r.x3dSkipped) -contains 'power.ultimate-plan' -and @($r.x3dSkipped) -contains 'power.core-parking-off') 'beide X3D-Feinde stehen in x3dSkipped'
    Assert-True (@($r.ids) -notcontains 'power.core-parking-off') 'und fehlen im Paket'
    $items = @(New-PlanItems -On (@($mx.ids) + @($mx.optional.ids)))
    $pv = ConvertTo-VxPlanPreview @{ source = 'maximum'; label = 'Maximum'; items = $items; options = @{ allowRisky = $true } }
    Assert-True (@($pv.conflicts | Where-Object { $_.rule -eq 'x3d' -and $_.id -eq 'power.core-parking-off' }).Count -eq 1) 'X3D-Regel in der Vorschau'
    $ctx.State.profile.cpu.name = 'AMD Ryzen 7 7800X3D 8-Core Processor'
    $pv = ConvertTo-VxPlanPreview @{ source = 'maximum'; label = 'Maximum'; items = $items; options = @{ allowRisky = $true } }
    Assert-True (@($pv.conflicts | Where-Object { $_.rule -eq 'x3d' }).Count -eq 0) 'ein einzelner Chiplet braucht die Regel nicht'
    Assert-True (@($pv.will | Where-Object { $_.id -eq 'power.ultimate-plan' }).Count -eq 1) 'Energieplan kommt'
    # no two members of one exclusive group in the whole package + row
    $groups = @{}
    foreach ($id in (@($mx.ids) + @($mx.optional.ids))) { $g = [string](Get-VxProp (Get-VxTweak $id) 'exclusive' ''); if ($g) { if ($groups.ContainsKey($g)) { throw ('zwei Mitglieder der Gruppe ' + $g + ': ' + $groups[$g] + ' und ' + $id) }; $groups[$g] = $id } }
    Assert-Equal 0 @($pv.conflicts | Where-Object { $_.rule -eq 'exclusive' }).Count 'keine Exklusiv-Konflikte im Maximum'
    # a laptop: desktop-only switches are "not available", nothing else breaks
    $null = New-TestContext -DataDir (Join-Path $AppRoot 'data') -SimProfile laptop
    $null = Invoke-TestJob 'scan' @{}
    $pv = ConvertTo-VxPlanPreview @{ source = 'maximum'; label = 'Maximum'; items = $items; options = @{ allowRisky = $true } }
    Assert-True (@($pv.na | Where-Object { $_.id -eq 'power.cpu-idle-off' }).Count -eq 1) 'CPU-Ruhezustände aus gibt es am Laptop nicht'
    Assert-True ($pv.counts.rejected -eq 0) 'nichts wird abgelehnt'
}

Test-Case 'maximum' 'Maximum: Risiko-Zeile - ohne Erlaubnis nie, Pakete und Automatik nie riskant, mit Erlaubnis nur die angehakten, ein Rückgängig für alles' {
    $ctx = New-PlanContext
    $mx = Get-VxPresetEntry 'maximum'
    $oids = @($mx.optional.ids)
    $riskyId = [string](@($oids | Where-Object { [string](Get-VxTweak $_).risk -eq 'risky' })[0])
    $modId = [string](@($oids | Where-Object { [string](Get-VxTweak $_).risk -eq 'moderate' })[0])
    Assert-True ($riskyId -and $modId) 'je ein Riskantes und ein Mittleres in der Zeile'
    # packages and the Start button: a risky one is never part of them, whatever the options say
    foreach ($s in @('package', 'auto', 'setup')) {
        $pv = ConvertTo-VxPlanPreview @{ source = $s; label = 'x'; items = @(New-PlanItems -On @($riskyId)); options = @{ allowRisky = $true } }
        Assert-True ($pv.counts.will -eq 0 -and @($pv.rejected | Where-Object { $_.id -eq $riskyId -and $_.reason -match 'nie Teil' }).Count -eq 1) ('Quelle ' + $s + ' lehnt Riskantes ab')
    }
    # source maximum without the explicit option: the risky one is refused, the moderate one is listed
    $pv = ConvertTo-VxPlanPreview @{ source = 'maximum'; label = 'Maximum'; items = @(New-PlanItems -On @($riskyId, $modId)) }
    Assert-True (@($pv.rejected | Where-Object { $_.id -eq $riskyId -and $_.reason -match 'ausdrücklich' }).Count -eq 1) 'ohne ausdrückliche Bestätigung kein riskanter Schalter'
    Assert-True (@($pv.will | Where-Object { $_.id -eq $modId }).Count -eq 1) 'der mittlere Schalter ist normal in der Vorschau'
    # with the option the preview lists it (so the UI can show it - off by default)
    $pv = ConvertTo-VxPlanPreview @{ source = 'maximum'; label = 'Maximum'; items = @(New-PlanItems -On @($riskyId, $modId)); options = @{ allowRisky = $true } }
    Assert-True (@($pv.will | Where-Object { $_.id -eq $riskyId -and $_.risk -eq 'risky' }).Count -eq 1 -and $pv.maxRisk -eq 'risky') 'mit Erlaubnis: Riskantes wird aufgelistet und als riskant gezählt'
    Assert-Equal 'Preset: Maximum' $pv.journalLabel 'Verlauf nennt das Paket'
    # the run: only what was ticked, ONE journal, ONE undo
    $start = Get-SimSnapshot
    $base = @(@($mx.ids) | Select-Object -First 8)
    $items = @(New-PlanItems -On ($base + @($modId)))
    $j = Invoke-TestJob 'plan-apply' @{ plan = @{ source = 'package'; label = 'Maximum'; items = $items } }
    Assert-True ($j.status -eq 'done' -and $j.result.counts.failed -eq 0) 'Paket ohne Risiko-Zeile läuft'
    Assert-Equal 0 @($j.result.results | Where-Object { $_.id -eq $riskyId }).Count 'das Riskante ist nicht dabei gewesen'
    $u = Invoke-TestJob 'plan-undo' @{ runId = [string]$j.result.runId }
    Assert-Equal $start (Get-SimSnapshot) 'Rückgängig: alles wie vorher'
    $items = @(New-PlanItems -On ($base + @($modId, $riskyId)))
    $j = Invoke-TestJob 'plan-apply' @{ plan = @{ source = 'maximum'; label = 'Maximum'; items = $items; options = @{ allowRisky = $true } } }
    Assert-True ($j.status -eq 'done' -and @($j.result.results | Where-Object { $_.id -eq $riskyId -and $_.ok }).Count -eq 1) 'angehakt und erlaubt: wird gesetzt'
    Assert-Equal 'applied' (Get-Status $riskyId) 'der riskante Schalter ist an'
    $u = Invoke-TestJob 'plan-undo' @{ runId = [string]$j.result.runId }
    Assert-Equal $start (Get-SimSnapshot) 'ein Rückgängig stellt auch das Riskante zurück'
}

Test-Case 'maximum' 'Validate-Catalog: lehnt kaputte Quellen und eine Risiko-Zeile mit Automatik-Schaltern oder sicheren Schaltern ab' {
    $src = Join-Path $AppRoot 'data'
    $dir = New-TempDir 'vcat-max'
    Copy-Item -Path (Join-Path $src '*') -Destination $dir -Recurse -Force
    $runValidate = { param($d) @(& $HostExe -NoProfile -ExecutionPolicy Bypass -File (Join-Path (Join-Path $AppRoot 'tools') 'Validate-Catalog.ps1') -DataDir $d -Quiet 2>&1 | ForEach-Object { [string]$_ }) }
    $out = & $runValidate $dir
    Assert-True (($out -join "`n") -match '0 error\(s\)') 'die unveränderte Kopie ist gültig'
    # 1) a source that is not https
    $pf = Join-Path (Join-Path $dir 'tweaks') 'services.json'
    $j = [IO.File]::ReadAllText($pf, [Text.Encoding]::UTF8)
    $j2 = $j.Replace('"url": "https://learn.microsoft.com/en-us/windows/win32/taskschd/about-the-task-scheduler"', '"url": "http://x.example/a"')
    Assert-True ($j2 -ne $j) 'Testdaten vorbereitet'
    [IO.File]::WriteAllText($pf, $j2, (New-Object Text.UTF8Encoding($false)))
    $out = (& $runValidate $dir) -join "`n"
    Assert-True ($out -match 'source url must be an https link') 'Quelle ohne https wird abgelehnt'
    [IO.File]::WriteAllText($pf, $j, (New-Object Text.UTF8Encoding($false)))
    # 2) risk row with an automatic id, and with a safe tweak
    $ppf = Join-Path $dir 'presets.json'
    $p = [IO.File]::ReadAllText($ppf, [Text.Encoding]::UTF8)
    $p2 = $p.Replace('"ids": ["power.cpu-idle-off", "latency.platform-tick-on", "memory.lastaccess-off", "memory.8dot3-off", "security.hvci-off"]', '"ids": ["power.cpu-idle-off", "gaming.fth-off", "gaming.gamebar-controller-off"]')
    Assert-True ($p2 -ne $p) 'Preset-Testdaten vorbereitet'
    [IO.File]::WriteAllText($ppf, $p2, (New-Object Text.UTF8Encoding($false)))
    $out = (& $runValidate $dir) -join "`n"
    Assert-True ($out -match 'already part of the package' -and $out -match 'is safe - it belongs into the package') 'Automatik-Schalter und sichere Schalter gehören nicht in die Risiko-Zeile'
}
