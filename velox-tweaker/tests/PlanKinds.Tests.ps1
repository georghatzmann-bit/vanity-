# VELOX - tests/PlanKinds.Tests.ps1
# Plan-Motor, part 2 (group "plankinds", core/Plan.ps1 + core/PlanKinds.ps1): conflict rules in the preview, the extra item
# kinds (Autostart, Netzwerk, Spiele-Boost, Spiel-Profil, Wartung), the autopilot's measuring step, journals of a run and
# the Verlauf with ONE event per run. Dot-sourced by tests/Run-Tests.ps1 after Games.Tests.ps1 (uses its fake PC helpers).
# Simulate mode only.

function Get-PlanStartupItem([int]$Skip = 0) {
    $all = @(Get-VxStartupItems)
    return $all[$Skip]
}

Test-Case 'plankinds' 'Konflikte in der Vorschau: Gruppen schließen sich aus, X3D-Regel, „ersetzt“ als Hinweis – für jede Quelle gleich' {
    $ctx = New-PlanContext
    # two DNS providers: the first stays, the second is dropped with the reason
    $pv = ConvertTo-VxPlanPreview @{ source = 'package'; label = 'DNS'; items = @(New-PlanItems -On @('network.dns-cloudflare', 'network.dns-google', 'gaming.gamedvr-off')) }
    Assert-Equal 2 $pv.counts.will 'Cloudflare und der andere Tweak bleiben'
    Assert-Equal 'network.dns-cloudflare' ([string]@($pv.will | Where-Object { $_.exclusive })[0].id) 'der erste der Gruppe gewinnt'
    $c = @($pv.conflicts | Where-Object { $_.rule -eq 'exclusive' })
    Assert-True ($c.Count -eq 1 -and $c[0].id -eq 'network.dns-google' -and $c[0].keptId -eq 'network.dns-cloudflare' -and $c[0].group -eq 'dns-server') 'Konflikt benannt'
    Assert-True (@($pv.rejected | Where-Object { $_.id -eq 'network.dns-google' -and $_.reason -match 'Schließt sich' }).Count -eq 1) 'mit Grund verworfen'
    Assert-Equal 1 $pv.counts.conflicts 'Zähler'
    Assert-True (@($pv.plan.items | Where-Object { $_.id -eq 'network.dns-google' }).Count -eq 0) 'steht nicht mehr im bereinigten Plan'
    # power plans
    $pv = ConvertTo-VxPlanPreview @{ source = 'ai'; label = 'x'; items = @(New-PlanItems -On @('power.ultimate-plan', 'power.high-plan')) }
    Assert-True ($pv.counts.will -eq 1 -and $pv.counts.conflicts -eq 1) 'zwei Energiepläne gleichzeitig gibt es nicht'
    # the one that is active already wins over a new one
    $null = Invoke-TestJob 'plan-apply' @{ plan = @{ source = 'manual'; items = @(New-PlanItems -On @('network.dns-google')) } }
    $pv = ConvertTo-VxPlanPreview @{ source = 'package'; label = 'x'; items = @(New-PlanItems -On @('network.dns-google', 'network.dns-quad9')) }
    Assert-True ($pv.counts.will -eq 0 -and $pv.counts.done -eq 1 -and @($pv.conflicts | Where-Object { $_.rule -eq 'exclusive' -and $_.keptId -eq 'network.dns-google' }).Count -eq 1) 'schon aktiv gewinnt'
    # replaces: information only, the switch stays in the plan
    $pv = ConvertTo-VxPlanPreview @{ source = 'manual'; items = @(New-PlanItems -On @('network.dns-quad9')) }
    $rep = @($pv.conflicts | Where-Object { $_.rule -eq 'replaces' })
    Assert-True ($pv.counts.will -eq 1 -and $rep.Count -eq 1 -and @($rep[0].replaces).Count -eq 1 -and $pv.counts.conflicts -eq 0) 'ersetzt: nur ein Hinweis, kein Konflikt'
    # a DNS server by hand (netcfg) does not combine with a DNS provider tweak of the same plan
    $items = @(New-PlanItems -On @('network.dns-cloudflare')) + @(@{ kind = 'netcfg'; id = 'dns'; value = @{ servers = @('1.1.1.1', '1.0.0.1') } })
    $pv = ConvertTo-VxPlanPreview @{ source = 'network'; label = 'x'; items = $items }
    Assert-True ($pv.counts.extras -eq 0 -and @($pv.conflicts | Where-Object { $_.group -eq 'dns-server' -and $_.rule -eq 'exclusive' }).Count -eq 1) 'DNS von Hand + DNS-Anbieter: der Anbieter gewinnt'
    # X3D with two chiplets: the rule sits in the preview, so every source gets it
    $ctx.State.profile.cpu.name = 'AMD Ryzen 9 7950X3D 16-Core Processor'
    foreach ($s in @('auto', 'package', 'ai', 'setup', 'profile')) {
        $pv = ConvertTo-VxPlanPreview @{ source = $s; label = 'x'; items = @(New-PlanItems -On @('power.ultimate-plan', 'gaming.gamedvr-off')) }
        Assert-True ($pv.counts.will -eq 1 -and @($pv.conflicts | Where-Object { $_.rule -eq 'x3d' -and $_.id -eq 'power.ultimate-plan' }).Count -eq 1 -and @($pv.na | Where-Object { $_.id -eq 'power.ultimate-plan' -and $_.reason -match 'X3D' }).Count -eq 1) ('X3D-Regel bei Quelle ' + $s)
    }
    $pv = ConvertTo-VxPlanPreview @{ source = 'manual'; items = @(New-PlanItems -On @('power.ultimate-plan')) }
    Assert-True ($pv.counts.will -eq 1 -and $pv.counts.conflicts -eq 0) 'wer den Schalter selbst umlegt, entscheidet selbst'
    $ctx.State.profile.cpu.name = 'AMD Ryzen 7 7800X3D 8-Core Processor'
    $pv = ConvertTo-VxPlanPreview @{ source = 'package'; label = 'x'; items = @(New-PlanItems -On @('power.ultimate-plan')) }
    Assert-Equal 1 $pv.counts.will 'ein einzelner Chiplet (7800X3D) braucht die Regel nicht'
}

Test-Case 'plankinds' 'Autostart (startup): Vorschau erkennt „schon so“, Anwenden schaltet den Eintrag und schreibt ein Journal, das Rückgängig des Laufs stellt es wieder her' {
    $ctx = New-PlanContext
    Initialize-VxSimSeed
    $e = Get-PlanStartupItem 0
    Assert-True ($null -ne $e) 'Testeintrag vorhanden'
    $op = 'off'
    if (-not $e.enabled) { $op = 'on' }
    $same = 'on'
    if (-not $e.enabled) { $same = 'off' }
    $pv = ConvertTo-VxPlanPreview @{ source = 'apps'; label = 'Autostart'; items = @(@{ kind = 'startup'; id = $e.id; op = $op }, @{ kind = 'startup'; id = $e.id; op = $same }, @{ kind = 'startup'; id = 'nope|nichts'; op = 'off' }, @{ kind = 'startup'; id = '../x'; op = 'off' }) }
    Assert-Equal 1 $pv.counts.extras 'ein Eintrag wird geschaltet'
    Assert-True (@($pv.rejected | Where-Object { $_.reason -match 'gleichzeitig' }).Count -eq 1) 'An und Aus zugleich'
    Assert-True (@($pv.rejected | Where-Object { $_.reason -match 'gibt es nicht' }).Count -eq 1 -and @($pv.rejected | Where-Object { $_.reason -match 'Ungültige' }).Count -eq 1) 'unbekannt und ungültig'
    Assert-True ($pv.extras[0].kind -eq 'startup' -and $pv.extras[0].risk -eq 'safe' -and $pv.undoable) 'Zeile mit Art, Risiko und umkehrbar'
    $n0 = @(Get-VxBackupIds).Count
    $j = Invoke-TestJob 'plan-apply' @{ plan = @{ source = 'apps'; label = 'Autostart'; items = @(@{ kind = 'startup'; id = $e.id; op = $op }) } }
    Assert-Equal 'done' $j.status ('Lauf: ' + $j.error)
    $r = $j.result
    Assert-True ($r.counts.extras -eq 1 -and $r.counts.failed -eq 0 -and @($r.extras.results).Count -eq 1 -and $r.extras.results[0].ok) 'Bericht: ein Eintrag geschaltet'
    Assert-Equal ($n0 + 1) @(Get-VxBackupIds).Count 'ein Journal'
    $now = @(Get-VxStartupItems | Where-Object { $_.id -eq $e.id })[0]
    Assert-Equal ($op -eq 'on') ([bool]$now.enabled) 'der Eintrag steht jetzt so'
    Assert-True ($r.undoable -and @($r.backupIds).Count -eq 1 -and @($r.journalIds).Count -eq 1) 'das Journal gehört zum Lauf'
    $u = Invoke-TestJob 'plan-undo' @{ runId = [string]$r.runId }
    Assert-True ($u.status -eq 'done' -and $u.result.failed -eq 0) ('Rückgängig: ' + $u.error)
    Assert-Equal ([bool]$e.enabled) ([bool](@(Get-VxStartupItems | Where-Object { $_.id -eq $e.id })[0]).enabled) 'wieder wie vorher'
    Assert-True ($u.result.restored -ge 1) 'ein Wert wurde zurückgestellt'
}

Test-Case 'plankinds' 'Netzwerk (netcfg): geprüfte Einstellungen laufen über net-apply in EINEM Journal; ungültige Werte werden verworfen' {
    $null = New-PlanContext
    $bad = @(
        @{ kind = 'netcfg'; id = 'dns'; value = @{ servers = @('nicht-ip') } },
        @{ kind = 'netcfg'; id = 'mtu'; value = @{ guid = '{00000000-0000-0000-0000-000000000000}'; mtu = 99999 } },
        @{ kind = 'netcfg'; id = 'qos'; value = @{ exe = '..\cmd.exe'; dscp = 46 } },
        @{ kind = 'netcfg'; id = 'qos-remove'; value = @{ name = 'a;b' } },
        @{ kind = 'netcfg'; id = 'gibt-es-nicht' })
    $pv = ConvertTo-VxPlanPreview @{ source = 'network'; label = 'x'; items = $bad }
    Assert-True ($pv.counts.extras -eq 0 -and $pv.counts.rejected -eq 5) ('alle fünf verworfen: ' + $pv.counts.rejected)
    $good = @(
        @{ kind = 'netcfg'; id = 'autotuning' }, @{ kind = 'netcfg'; id = 'flushdns' },
        @{ kind = 'netcfg'; id = 'dns'; value = @{ servers = @('1.1.1.1', '1.0.0.1'); adapters = 'all' } },
        @{ kind = 'netcfg'; id = 'qos'; value = @{ exe = 'GTA5.exe'; dscp = 46 } })
    $pv = ConvertTo-VxPlanPreview @{ source = 'network'; label = 'Netzwerk optimieren'; items = $good }
    Assert-Equal 4 $pv.counts.extras 'vier Einstellungen'
    Assert-Equal 'moderate' $pv.maxRisk 'DNS ist „mittel“'
    $n0 = @(Get-VxBackupIds).Count
    $j = Invoke-TestJob 'plan-apply' @{ plan = @{ source = 'network'; label = 'Netzwerk optimieren'; items = $good } }
    Assert-Equal 'done' $j.status ('Lauf: ' + $j.error)
    Assert-True ($j.result.counts.extras -eq 4 -and $j.result.counts.failed -eq 0) ('alle vier ok: ' + (($j.result.extras.results | Where-Object { -not $_.ok } | ForEach-Object { $_.error }) -join ';'))
    Assert-Equal ($n0 + 1) @(Get-VxBackupIds).Count 'ein Journal (net-apply)'
    Assert-True ([bool]$j.result.undoable -and @($j.result.backupIds).Count -eq 1) 'umkehrbar'
    $u = Invoke-TestJob 'plan-undo' @{ runId = [string]$j.result.runId }
    Assert-Equal 'done' $u.status 'Rückgängig'
}

Test-Case 'plankinds' 'Wartung (maintask): eine Wartungsaufgabe läuft im Plan mit, ohne Journal; unbekannte Aufgaben werden verworfen' {
    $null = New-PlanContext
    $pv = ConvertTo-VxPlanPreview @{ source = 'maintenance'; label = 'Neu prüfen'; items = @(@{ kind = 'maintask'; id = 'score' }, @{ kind = 'maintask'; id = 'format-c' }) }
    Assert-True ($pv.counts.extras -eq 1 -and $pv.counts.rejected -eq 1 -and -not $pv.undoable) 'eine gültig, nicht umkehrbar'
    $n0 = @(Get-VxBackupIds).Count
    $j = Invoke-TestJob 'plan-apply' @{ plan = @{ source = 'maintenance'; label = 'Neu prüfen'; items = @(@{ kind = 'maintask'; id = 'score' }) } }
    Assert-Equal 'done' $j.status ('Lauf: ' + $j.error)
    Assert-True ($j.result.counts.extras -eq 1 -and $j.result.extras.results[0].ok -and $j.result.extras.results[0].summary -match 'PC-Score|gemessen') ('Aufgabe lief: ' + $j.result.extras.results[0].summary)
    Assert-Equal $n0 @(Get-VxBackupIds).Count 'kein Journal'
    Assert-True (-not $j.result.undoable) 'nichts zurückzunehmen'
    Assert-Equal 'Wartung: Neu prüfen' ([string]$j.result.journalLabel) 'Name der Quelle'
}

Test-Case 'plankinds' 'Spiele (gameboost, gamecfg): ein Plan setzt den Boost und das Profil eines erkannten Spiels – Journale gehören zum Lauf, EIN Rückgängig stellt alles wieder her' {
    $ctx = New-GamesContext
    Use-GamesPc {
        $null = New-PlanContext
        $c = New-GamesContext
        $det = Get-GamesDetected
        $lu = @($det.list | Where-Object { $_.name -eq 'Lumen Isles' })[0]
        Assert-True ($null -ne $lu) 'Testspiel erkannt'
        $before = Get-SimSnapshot
        $pv = ConvertTo-VxPlanPreview @{ source = 'game'; label = 'Lumen Isles'; items = @(
                @{ kind = 'gameboost'; id = $lu.id; op = 'on' }, @{ kind = 'gamecfg'; id = $lu.id; level = 'auto' },
                @{ kind = 'gameboost'; id = 'zzzzzzzzzz'; op = 'on' }, @{ kind = 'gamecfg'; id = $lu.id; level = 'ki' }) }
        Assert-Equal 2 $pv.counts.extras 'Boost und Profil'
        Assert-Equal 2 $pv.counts.rejected 'unbekanntes Spiel und Stufe „KI“ verworfen'
        Assert-True ($pv.extras[0].category -eq 'games' -and $pv.undoable) 'als Spiele-Zeile, umkehrbar'
        $j = Invoke-TestJob 'plan-apply' @{ plan = @{ source = 'game'; label = 'Lumen Isles'; items = @(@{ kind = 'gameboost'; id = $lu.id; op = 'on' }, @{ kind = 'gamecfg'; id = $lu.id; level = 'auto' }) } }
        Assert-Equal 'done' $j.status ('Lauf: ' + $j.error)
        Assert-True ($j.result.counts.extras -eq 2 -and $j.result.counts.failed -eq 0) ('beide ok: ' + (($j.result.extras.results | Where-Object { -not $_.ok } | ForEach-Object { $_.error }) -join ';'))
        Assert-True (@($j.result.journalIds).Count -ge 1 -and @($j.result.backupIds).Count -ge 1) 'Journale im Lauf'
        $again = ConvertTo-VxPlanPreview @{ source = 'game'; label = 'Lumen Isles'; items = @(@{ kind = 'gameboost'; id = $lu.id; op = 'on' }, @{ kind = 'gamecfg'; id = $lu.id; level = 'auto' }) }
        Assert-True ($again.counts.extras -eq 0 -and $again.counts.done -eq 2) 'danach: beides schon so'
        $u = Invoke-TestJob 'plan-undo' @{ runId = [string]$j.result.runId }
        Assert-True ($u.status -eq 'done' -and $u.result.failed -eq 0) ('Rückgängig: ' + $u.error + ' ' + (($u.result.errors) -join ';'))
        $back = ConvertTo-VxPlanPreview @{ source = 'game'; label = 'x'; items = @(@{ kind = 'gameboost'; id = $lu.id; op = 'on' }) }
        Assert-Equal 1 $back.counts.extras 'der Boost ist wieder aus'
    }
}

Test-Case 'plankinds' 'Autopilot: der Messschritt liest den PC-Score vorher und nachher und sagt ehrlich, was er misst; der Lauf steht mit Messung im Lauf-Verzeichnis' {
    $null = New-PlanContext
    $goal = Get-VxScoreGoal
    $pick = @((Resolve-VxPreset ([string]$goal.key) $global:VxCtx.State.profile).toggles | Where-Object { [string]$global:VxCtx.State.statuses[[string]$_] -eq 'default' } | Select-Object -First 3)
    Assert-Equal 3 $pick.Count 'drei Tweaks des Score-Ziels'
    $j = Invoke-TestJob 'plan-apply' @{ plan = @{ source = 'auto'; label = 'PC optimieren'; items = @(New-PlanItems -On $pick); options = @{ autopilot = $true } } }
    Assert-Equal 'done' $j.status ('Lauf: ' + $j.error)
    $m = $j.result.measure
    Assert-True ($null -ne $m -and $m.kind -eq 'score' -and $null -ne $m.before -and $null -ne $m.after) 'gemessen vorher und nachher'
    Assert-True ($m.after.applied -ge $m.before.applied + 3) 'drei Tweaks mehr aktiv'
    Assert-True ($null -eq $m.delta -or $m.delta -ge 0) 'der Score fällt nach dem Optimieren nicht'
    Assert-True ($m.note -match 'keine FPS' -or $m.note -match 'misst keine FPS') 'ehrlicher Hinweis: keine FPS'
    Assert-True ([bool]$j.result.autopilot) 'als Autopilot markiert'
    $run = @(Get-VxPlanRuns)[0]
    Assert-True ($null -ne $run.measure -and [bool]$run.autopilot) 'Lauf-Verzeichnis kennt die Messung'
    # a plain run measures nothing
    $j2 = Invoke-TestJob 'plan-apply' @{ plan = @{ source = 'manual'; items = @(New-PlanItems -On @('gaming.ndis-off')) } }
    Assert-True ($null -eq $j2.result.measure -and -not [bool]$j2.result.autopilot) 'ohne Autopilot keine Messung'
}

Test-Case 'plankinds' 'Verlauf: EIN Ereignis je Lauf – auch wenn der Lauf Tweaks und Aufräum-Aktion (zwei Journale) schrieb; Rückgängig geht über die Lauf-Kennung' {
    $ctx = New-PlanContext
    $action = [string]@($ctx.Catalog.tweaks | Where-Object { (Get-VxTweakKind $_) -eq 'action' -and [string]$_.category -eq 'cleanup' -and [string](Get-VxProp $_ 'tier') -eq 'quick' })[0].id
    $j = Invoke-TestJob 'plan-apply' @{ plan = @{ source = 'auto'; label = 'PC optimieren'; items = @(New-PlanItems -On @('gaming.gamedvr-off', 'gaming.fso-off') -Actions @($action)) } }
    Assert-Equal 'done' $j.status ('Lauf: ' + $j.error)
    $r = $j.result
    Assert-True (@($r.journalIds).Count -eq 2 -and @($r.backupIds).Count -ge 1) 'Tweak-Journal und Reinigungs-Journal gehören zum Lauf'
    $ev = @(Get-VxTimelineEvents)
    $mine = @($ev | Where-Object { $_.runId -eq $r.runId })
    Assert-Equal 1 $mine.Count 'ein Ereignis für den Lauf'
    Assert-True ($mine[0].id -eq ('run:' + $r.runId) -and $mine[0].type -eq 'preset' -and $mine[0].backupId -eq $r.backupId -and $mine[0].restorable) 'Art, Journal und Rückgängig-fähig'
    Assert-Equal 2 ([int]$mine[0].journals) 'zwei Journale zusammengefasst'
    Assert-True ($mine[0].detail -match 'Aufräum') 'die Aufräum-Aktion steht im Text'
    foreach ($jid in @($r.journalIds)) { Assert-Equal 0 @($ev | Where-Object { $_.backupId -eq $jid -and $_.id -ne ('run:' + $r.runId) }).Count ('Journal ' + $jid + ' erscheint nicht noch einmal') }
    # a journal without a run record stays what it was
    $a = Invoke-TestJob 'apply' @{ ids = @('gaming.fth-off'); label = 'Alt' }
    Assert-Equal 1 @(Get-VxTimelineEvents | Where-Object { $_.backupId -eq $a.result.backupId }).Count 'alte Journale bleiben einzelne Ereignisse'
    # undo of the whole run through its id
    $u = Invoke-TestJob 'plan-undo' @{ runId = [string]$r.runId }
    Assert-True ($u.status -eq 'done' -and $u.result.failed -eq 0) 'Rückgängig über die Lauf-Kennung'
    $after = @(Get-VxTimelineEvents | Where-Object { $_.runId -eq $r.runId })[0]
    Assert-True ([bool]$after.undone) 'das Ereignis weiß, dass es zurückgenommen ist'
}

Test-Case 'plankinds' 'Profil übernehmen läuft als Plan der Quelle „profile“: ein Journal für An und Aus, Lauf-Kennung, Theme und Spiel-Werte hängen am selben Lauf' {
    $null = New-PlanContext
    $o = [ordered]@{
        format = 'veloxprofile'; version = 1; app = 'VELOX'; appVersion = '4.0.0'; created = '20261209'; name = 'Plan-Profil'
        setup = [ordered]@{ base = 'safe'; addons = @() }; tweaks = [ordered]@{ extraIds = @() }; theme = [ordered]@{ theme = 'bernstein' }; tuner = [ordered]@{ games = @() }
    }
    $o['checksum'] = Get-VxProfileChecksum $o
    $text = ConvertTo-VxJson $o
    $j = Invoke-TestJob 'profile-apply' ([pscustomobject]@{ text = $text })
    Assert-Equal 'done' $j.status ('Anwenden: ' + $j.error)
    $r = $j.result
    Assert-True ($r.runId -match '^[0-9]{8}-[0-9]{6}-[0-9a-f]{4}$') 'Lauf-Kennung im Ergebnis'
    Assert-True ($r.applied -ge 30 -and $r.theme) 'Tweaks und Theme'
    $run = @(Get-VxPlanRuns | Where-Object { $_.runId -eq $r.runId })[0]
    Assert-True ($null -ne $run -and $run.source -eq 'profile' -and $run.label -eq 'Plan-Profil') 'Lauf der Quelle profile'
    Assert-Equal 'Profil: Plan-Profil' ([string](Read-VxBackup $r.backupId).label) 'Journal-Name wie bisher'
    Assert-True ($null -ne $r.report -and $r.report.counts.ok -eq $r.applied) 'der Bericht des Plan-Motors liegt bei'
    $u = Invoke-TestJob 'plan-undo' @{ runId = [string]$r.runId }
    Assert-True ($u.status -eq 'done' -and $u.result.failed -eq 0) 'ein Rückgängig für das ganze Profil'
}
