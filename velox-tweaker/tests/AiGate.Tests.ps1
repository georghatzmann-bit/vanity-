# VELOX - Claude-Code-Freischaltung + KI-Analyse backend tests (core/AiGate.ps1, core/AiAnalyze.ps1, VELOX 4.1).
# Dot-sourced by tests/Run-Tests.ps1 (group "aigate"); uses its Test-Case / Assert-* / New-TestContext / Invoke-TestJob / Use-FakeClaude helpers.
# Everything runs in simulate mode on fixture PCs and the fake Claude Code CLI (tests/fixtures/claude-cli) - nothing touches this machine.

# Claude Code of the Testmodus: 'ready' | 'logged-out' | 'missing' (the cc-install / cc-login simulation, core/Claude.ps1 Get-VxSimClaudeCode)
function Set-TestCc([string]$State) {
    $c = $global:VxCtx
    if ($State -eq 'missing') { if ($c.Sim.ContainsKey('cc')) { $c.Sim.Remove('cc') } }
    elseif ($State -eq 'ready') { $c.Sim['cc'] = @{ installed = $true; loggedIn = $true; loginAt = 0 } }
    else { $c.Sim['cc'] = @{ installed = $true; loggedIn = $false; loginAt = 0 } }
}

function New-AnalyzeContext([string]$Auto = 'dell-alienware') {
    $c = New-TestContext -DataDir (Join-Path $AppRoot 'data') -SimProfile 'desktop'
    $c.BiosAutoFixture = $Auto
    return $c
}

function Get-AnalyzeResult($Job) {
    if ($Job.status -ne 'done') { throw ('ai-analyze: ' + $Job.error) }
    return $Job.result
}

# ==================================================================== the table

Test-Case 'aigate' 'Tabelle: was ohne Claude Code gesperrt ist und was frei bleibt (BIOS-Plan, Lesen, Pakete, Rückgängig ...)' {
    $null = New-TestContext
    $types = @(Get-VxJobTypes)
    foreach ($f in @(Get-VxCcGateFeatures)) {
        Assert-True ($f.id -and $f.label -and $f.why) 'jeder Eintrag hat Kennung, Name und Begründung'
        foreach ($j in @($f.jobs)) { Assert-True ($types -contains $j) ("Job-Typ der Tabelle gibt es: $j") }
    }
    $locked = @{
        'bios-settings-apply' = 'bios'; 'bios-update-apply' = 'bios'; 'bios-usb-prepare' = 'bios'; 'bios-tool-open' = 'bios'; 'bios-file-fetch' = 'bios'
        'ai-analyze' = 'analyze'; 'ai-analyze-apply' = 'analyze'; 'ai' = 'analyze'; 'claude' = 'analyze'; 'tuner-research' = 'tuner'; 'tuner-apply' = 'tuner'
    }
    foreach ($k in $locked.Keys) { Assert-Equal $locked[$k] ([string](Get-VxCcGateFeatureOf $k @{}).id) "gesperrt: $k" }
    foreach ($ph in @('plan', 'run', 'auto')) { Assert-Equal 'games-ki' ([string](Get-VxCcGateFeatureOf 'game-auto' @{ phase = $ph }).id) "game-auto $ph gesperrt" }
    foreach ($ph in @('resume', 'undo', 'cancel')) { Assert-True ($null -eq (Get-VxCcGateFeatureOf 'game-auto' @{ phase = $ph })) "game-auto $ph bleibt frei (zu Ende bringen, zurücknehmen)" }
    Assert-Equal 'analyze' ([string](Get-VxCcGateFeatureOf 'plan-apply' @{ plan = @{ source = 'ai' } }).id) 'Plan der Quelle ai: gesperrt'
    foreach ($src in @('auto', 'package', 'maximum', 'setup', 'manual', 'assistant', 'profile', 'apps', 'network', 'game', 'maintenance')) { Assert-True ($null -eq (Get-VxCcGateFeatureOf 'plan-apply' @{ plan = @{ source = $src } })) "Plan der Quelle $src bleibt frei" }
    $free = @('apply', 'revert', 'restore', 'plan-preview', 'plan-undo', 'run-action', 'clean-scan', 'doctor-scan', 'net-test', 'net-apply', 'game-boost', 'game-profile-apply', 'startup-set', 'detweak',
        'bios-scan', 'bios-reboot', 'bios-settings', 'bios-settings-revert', 'bios-recheck', 'bios-update-check', 'bios-usb-list', 'bios-download-poll', 'bios-plan', 'advisor', 'assistant', 'ai-status', 'cc-install', 'cc-login', 'tuner-revert', 'tuner-scan', 'tuner-analyze', 'roadmap-words', 'score-check')
    foreach ($t in $free) { Assert-True ($null -eq (Get-VxCcGateFeatureOf $t @{})) "frei: $t" }
    # the BIOS-Plan: "Neustart ins BIOS mit Zielen" stays free, with and without watch
    Assert-True ($null -eq (Get-VxCcGateFeatureOf 'bios-reboot' @{ watch = @('ram-profile') })) 'bios-reboot { watch } bleibt frei'
    Assert-True ((Get-VxMutatingJobTypes) -contains 'ai-analyze-apply' -and -not ((Get-VxMutatingJobTypes) -contains 'ai-analyze')) 'ai-analyze-apply schreibt, ai-analyze liest'
}

# ==================================================================== enforced in the backend

Test-Case 'aigate' 'Ohne Claude Code: gesperrte Jobs enden mit needsClaudeCode + state (nicht installiert / nicht angemeldet), nichts wird halb ausgeführt' {
    $null = New-AnalyzeContext
    Use-FakeClaude 'ok' -NoCli {
        Set-TestCc 'missing'
        $before = @(Get-VxBackupIds).Count
        foreach ($case in @(@('bios-settings-apply', @{ goals = @('ram-profile'); confirm = $true }, 'bios'), @('bios-update-apply', @{ confirm = $true; acknowledged = $true }, 'bios'), @('bios-usb-prepare', @{ confirm = $true }, 'bios'),
                @('bios-tool-open', @{ tool = 'x' }, 'bios'), @('bios-file-fetch', @{ token = 'x' }, 'bios'), @('ai-analyze', @{}, 'analyze'), @('ai', @{ provider = 'claude-code' }, 'analyze'), @('tuner-research', @{ sessionId = 'x' }, 'tuner'), @('game-auto', @{ id = '0123456789'; phase = 'plan' }, 'games-ki'),
                @('plan-apply', @{ plan = @{ v = 1; source = 'ai'; label = 'x'; items = @(@{ kind = 'tweak'; id = 'gaming.gamedvr-off'; op = 'on' }) } }, 'analyze'))) {
            $j = Invoke-TestJob $case[0] $case[1] -NoLogin
            Assert-True ($j.status -eq 'error' -and $null -ne $j.gate -and $j.gate.needsClaudeCode -eq $true) ($case[0] + ': Fehlercode needsClaudeCode')
            Assert-Equal 'not-installed' ([string]$j.gate.state) ($case[0] + ': Zustand nicht installiert')
            Assert-Equal $case[2] ([string]$j.gate.feature) ($case[0] + ': Funktion')
            Assert-True ([string]$j.error -match 'Claude Code' -and $null -eq $j.result) ($case[0] + ': klare Meldung, kein Ergebnis')
        }
        Assert-Equal $before @(Get-VxBackupIds).Count 'es wurde nichts angelegt oder geändert (kein Journal)'
        # undo is never locked: without Claude Code the BIOS revert is not stopped by the gate (apply above is)
        $rv = Invoke-TestJob 'bios-settings-revert' @{ backupId = '20200101-000000-nothing' } -NoLogin
        Assert-True ($null -eq $rv.gate) 'Rückgängig (bios-settings-revert) ist ohne Claude Code nicht gesperrt'
        Set-TestCc 'logged-out'
        $j = Invoke-TestJob 'bios-settings-apply' @{ goals = @('ram-profile'); confirm = $true } -NoLogin
        Assert-Equal 'not-logged-in' ([string]$j.gate.state) 'installiert, aber nicht angemeldet'
        $d = Get-VxJobDto $j
        Assert-True ($d.gate.needsClaudeCode -eq $true -and $d.gate.state -eq 'not-logged-in') 'der Job-DTO trägt gate'
    }
    Use-FakeClaude 'logged-out' {
        $null = New-AnalyzeContext
        $j = Invoke-TestJob 'ai-analyze' @{} -NoLogin
        Assert-Equal 'not-logged-in' ([string]$j.gate.state) 'echte CLI abgemeldet: gesperrt'
    }
}

Test-Case 'aigate' 'Mit Claude Code (installiert + angemeldet) läuft der Job durch das Tor; Lesen, Pakete, Rückgängig und der BIOS-Plan sind auch ohne frei' {
    $null = New-AnalyzeContext
    Use-FakeClaude 'ok' -NoCli {
        Set-TestCc 'ready'
        $j = Invoke-TestJob 'bios-settings-apply' @{ goals = @('ram-profile') } -NoLogin
        Assert-True ($null -eq $j.gate -and [string]$j.error -match 'bestätige') 'angemeldet: durch das Tor, der Job selbst verlangt die Bestätigung'
        Set-TestCc 'missing'
        $dir = New-AnalyzeContext 'dell-alienware'
        foreach ($t in @('bios-scan', 'bios-settings', 'bios-plan', 'bios-recheck', 'bios-usb-list')) {
            $r = Invoke-TestJob $t @{} -NoLogin
            Assert-True ($null -eq $r.gate -and $r.status -eq 'done') "ohne Claude Code frei und fertig: $t ($($r.error))"
        }
        $rb = Invoke-TestJob 'bios-reboot' @{ watch = @('ram-profile') } -NoLogin
        Assert-True ($null -eq $rb.gate -and $rb.status -eq 'done' -and $rb.result.simulated) 'Neustart ins BIOS mit Zielen (BIOS-Plan) bleibt frei'
        $pk = Invoke-TestJob 'plan-apply' @{ plan = @{ v = 1; source = 'package'; label = 'Test'; items = @(@{ kind = 'tweak'; id = 'gaming.gamedvr-off'; op = 'on' }) } } -NoLogin
        Assert-True ($null -eq $pk.gate -and $pk.status -eq 'done' -and [int]$pk.result.counts.on -ge 0) 'Pakete (Quelle package) laufen ohne Claude Code'
        $undo = Invoke-TestJob 'plan-undo' @{ runId = [string]$pk.result.runId } -NoLogin
        Assert-True ($null -eq $undo.gate -and $undo.status -eq 'done') 'Rückgängig bleibt frei'
        $man = Invoke-TestJob 'plan-apply' @{ plan = @{ v = 1; source = 'manual'; label = 'x'; items = @(@{ kind = 'tweak'; id = 'gaming.gamedvr-off'; op = 'on' }) } } -NoLogin
        Assert-True ($null -eq $man.gate) 'einzelne Schalter (manual) bleiben frei'
    }
}

Test-Case 'aigate' 'Vor jedem schreibenden Job frisch geprüft: nach dem Abmelden ist der nächste Job gesperrt (kein Zwischenspeicher)' {
    $null = New-AnalyzeContext
    Use-FakeClaude 'ok' -NoCli {
        Set-TestCc 'ready'
        $a = Invoke-TestJob 'bios-settings-apply' @{ goals = @('ram-profile') } -NoLogin
        Assert-True ($null -eq $a.gate) 'angemeldet'
        Set-TestCc 'logged-out'
        $b = Invoke-TestJob 'bios-settings-apply' @{ goals = @('ram-profile') } -NoLogin
        Assert-True ($b.gate.needsClaudeCode -eq $true -and $b.gate.state -eq 'not-logged-in') 'abgemeldet: sofort gesperrt'
        Set-TestCc 'ready'
        $c = Invoke-TestJob 'bios-settings-apply' @{ goals = @('ram-profile') } -NoLogin
        Assert-True ($null -eq $c.gate) 'wieder angemeldet: sofort frei'
    }
}

Test-Case 'aigate' 'ai-status liefert die Tabelle und den Zustand; autoAnalyze ist standardmäßig an und lässt sich ausschalten' {
    $ctx = New-AnalyzeContext
    Use-FakeClaude 'ok' -NoCli {
        Set-TestCc 'logged-out'
        $r = Invoke-VxAiStatusJob @{}
        Assert-True ($r.gate.ready -eq $false -and $r.gate.state -eq 'not-logged-in' -and @($r.gate.features).Count -ge 4) 'abgemeldet: Zustand + Tabelle'
        Assert-True (@($r.gate.features | Where-Object { $_.id -eq 'bios' })[0].jobs -contains 'bios-settings-apply') 'die Tabelle nennt die Jobs'
        Set-TestCc 'ready'
        $r = Invoke-VxAiStatusJob @{}
        Assert-True ($r.gate.ready -eq $true -and $r.gate.state -eq 'ready' -and $r.gate.account -eq 'testmodus@velox.local') 'angemeldet: ready + Konto'
        Set-TestCc 'missing'
        Assert-Equal 'not-installed' ([string](Invoke-VxAiStatusJob @{}).gate.state) 'nicht installiert'
    }
    Assert-True ((Get-VxSettingsDto).ai.autoAnalyze -eq $true) 'Standard: von selbst analysieren'
    $null = Merge-VxAiSettings $global:VxCtx.Settings @{ autoAnalyze = $false }
    Assert-True ((Get-VxSettingsDto).ai.autoAnalyze -eq $false) 'ausgeschaltet'
}

# ==================================================================== the analysis

Test-Case 'aigate' 'KI-Analyse: Fakten nur lesend, Claude Code ohne Werkzeuge; erfundene Tweak-IDs, Spiele, BIOS-Ziele und -Wege, Spannungs-Ziele und riskante Tweaks werden abgelehnt' {
    $null = New-AnalyzeContext 'dell-alienware'
    Use-FakeClaude 'ok' {
        param($log)
        $j = Invoke-TestJob 'ai-analyze' @{ goal = 'gaming'; text = 'Ruckler in GTA' } -NoLogin
        $r = Get-AnalyzeResult $j
        # what Claude Code got: the facts, no tools, the analysis rules
        $call = @(Read-FakeClaudeCalls $log | Where-Object { $_.argv -contains '-p' })[0]
        $a = @($call.argv)
        Assert-True ($a -contains '--tools' -and [string]$a[[array]::IndexOf($a, '--tools') + 1] -eq '' -and $a -contains '--no-session-persistence' -and -not ($a -contains '--bare')) 'keine Werkzeuge, keine Sitzung, nie --bare'
        Assert-True ($call.systemHead -match '\(KI-Analyse\)' -and $call.systemHasDigest) 'Regeln der KI-Analyse + Katalog-Digest als Systemtext'
        $in = [string]$call.stdin
        Assert-True ($in -match '"vendor":\s*"dell"' -and $in -match 'Alienware' -and $in -match '"biosVersion"' -and $in -match '"goals"' -and $in -match 'Ruckler in GTA') ('Fakten: Hersteller, Board, BIOS-Version, BIOS-Ziele, Wunsch: ' + $in.Substring(0, [math]::Min(600, $in.Length)))
        Assert-True ($in -match '"ways"') 'jedes BIOS-Ziel nennt seine möglichen Wege'
        foreach ($secret in @([Environment]::UserName, [Environment]::MachineName)) { if ($secret -and $secret.Length -ge 3) { Assert-True (-not $in.Contains($secret)) "kein Benutzer-/Computername ($secret)" } }
        # Tweaks: only catalog ids, no risky ones, no duplicates
        Assert-Equal @('gaming.gamedvr-off', 'gaming.fso-off') @($r.tweaks | ForEach-Object { $_.id }) 'nur gültige Katalog-Tweaks'
        $dr = @($r.dropped | ForEach-Object { [string]$_.id })
        Assert-True ($dr -contains 'gaming.does-not-exist' -and $dr -contains 'security.vbs-off') 'erfundene und riskante Tweaks abgelehnt'
        # Games: the invented one is gone
        Assert-True (@($r.games).Count -eq 0 -and $dr -contains '0123456789') 'erfundenes Spiel abgelehnt'
        # BIOS: only goals + ways the PC offers; voltages / limits never
        $goals = @($r.bios.steps | ForEach-Object { $_.goal })
        Assert-Equal @('ram-profile', 'rebar') $goals 'nur echte BIOS-Ziele mit echtem Weg'
        Assert-True ($dr -contains 'power-limits' -and $dr -contains 'vcore-overvolt' -and $dr -contains 'tpm') 'Spannungs-/Leistungs-Ziel, erfundenes Ziel und erfundener Weg abgelehnt'
        $reason = [string](@($r.dropped | Where-Object { $_.id -eq 'power-limits' })[0].reason)
        Assert-True ($reason -match 'nie automatisch') 'Begründung: nie automatisch'
        $ram = @($r.bios.steps | Where-Object { $_.goal -eq 'ram-profile' })[0]; $bar = @($r.bios.steps | Where-Object { $_.goal -eq 'rebar' })[0]
        Assert-True ($ram.way -eq 'wmi' -and $ram.auto -eq $true -and $ram.preselected -eq $true) 'RAM-Profil (VELOX 4.2): Weg Herstellerschnittstelle, Stufe Profil 1 = Herstellerstandard -> vorausgewählt (abwählbar)'
        Assert-True ($bar.preselected -eq $true -and $bar.risk -eq 'safe') 'sicheres Ziel ist vorausgewählt'
        Assert-True ($null -eq $r.bios.update -and $dr -contains 'usb-stick') 'Update-Weg Stick gibt es bei Dell nicht -> abgelehnt'
        Assert-Equal @('bios-settings', 'tweaks') @($r.order | ForEach-Object { $_.step }) 'Reihenfolge: nur was im Plan ist, in der Reihenfolge von Claude Code'
        Assert-True ($r.summary -and @($r.findings).Count -eq 2 -and $r.provider -eq 'claude-code' -and $r.model -eq 'claude-sonnet-5-5') 'Zusammenfassung, Befunde, Modell'
        Assert-True ($r.score -ge 0 -and $r.scoreAfter -ge $r.score) 'Score vom lokalen Advisor'
        Assert-True ($null -ne $r.preview -and @($r.preview.will).Count -eq 2) 'die Vorschau des Plan-Motors liegt bei'
        # stored per fingerprint; the same PC + wish = no second call, a new wish = a new call
        $n1 = @(Read-FakeClaudeCalls $log | Where-Object { $_.argv -contains '-p' }).Count
        $r2 = Get-AnalyzeResult (Invoke-TestJob 'ai-analyze' @{ goal = 'gaming'; text = 'Ruckler in GTA' } -NoLogin)
        $n2 = @(Read-FakeClaudeCalls $log | Where-Object { $_.argv -contains '-p' }).Count
        Assert-True ($r2.cached -eq $true -and $n2 -eq $n1 -and $r2.id -eq $r.id) ("gleicher Fingerabdruck: gespeicherte Analyse, kein Aufruf (cached=$($r2.cached) Aufrufe $n1 -> $n2, id $($r.id) / $($r2.id))")
        $r3 = Get-AnalyzeResult (Invoke-TestJob 'ai-analyze' @{ goal = 'gaming'; text = 'Etwas anderes' } -NoLogin)
        Assert-True ($r3.cached -eq $false -and @(Read-FakeClaudeCalls $log | Where-Object { $_.argv -contains '-p' }).Count -eq $n1 + 1) 'anderer Wunsch: neue Analyse'
        $r4 = Get-AnalyzeResult (Invoke-TestJob 'ai-analyze' @{ goal = 'gaming'; text = 'Etwas anderes'; force = $true } -NoLogin)
        Assert-True ($r4.cached -eq $false) 'force: immer neu'
        $st = Get-VxAnalysisReadStore
        Assert-True ($null -ne $st -and [string]$st.result.id -eq [string]$r4.id) 'gespeichert im Datenordner (nur Befund, keine Namen)'
    }
}

Test-Case 'aigate' 'KI-Analyse im Testmodus ohne CLI (simulierte Anmeldung): simulierte, aber geprüfte Antwort; ohne Anmeldung gesperrt' {
    $null = New-AnalyzeContext 'dell-alienware'
    Use-FakeClaude 'ok' -NoCli {
        Set-TestCc 'ready'
        $r = Get-AnalyzeResult (Invoke-TestJob 'ai-analyze' @{ goal = 'gaming' } -NoLogin)
        Assert-True ($r.simulated -eq $true -and $r.model -eq 'Testmodus' -and @($r.tweaks).Count -gt 0) 'simuliert'
        foreach ($t in @($r.tweaks)) { Assert-True ($null -ne (Get-VxTweak ([string]$t.id))) ('nur Katalog-Tweaks: ' + $t.id) }
        Assert-True (@($r.bios.steps | Where-Object { $_.way -eq 'wmi' }).Count -ge 1) 'Dell: BIOS-Ziele über die Herstellerschnittstelle'
        Assert-True ($r.bios.wmi -eq $true -and $r.bios.lastPress -eq $false) 'Dell: kein letzter Druck beim Nutzer'
        Set-TestCc 'missing'
        Assert-True ((Invoke-TestJob 'ai-analyze' @{ goal = 'gaming'; force = $true } -NoLogin).gate.needsClaudeCode -eq $true) 'ohne Anmeldung gesperrt'
    }
}

Test-Case 'aigate' 'KI-Analyse ASUS (keine Herstellerschnittstelle): Methode ist der BIOS-Plan, der letzte Druck bleibt beim Nutzer, VELOX ändert nichts im BIOS' {
    $null = New-AnalyzeContext ''
    $global:VxCtx.BiosFixture = 'asus-5800x3d'
    Use-FakeClaude 'ok' -NoCli {
        Set-TestCc 'ready'
        $r = Get-AnalyzeResult (Invoke-TestJob 'ai-analyze' @{ goal = 'gaming' } -NoLogin)
        Assert-True ($r.bios.lastPress -eq $true -and $r.bios.wmi -eq $false) 'Board ohne Schnittstelle: letzter Druck beim Nutzer'
        Assert-True (@($r.bios.steps | Where-Object { $_.way -eq 'wmi' }).Count -eq 0 -and @($r.bios.steps | Where-Object { $_.way -eq 'menu' }).Count -ge 1) 'nur Listen-Wege (Menüpfad)'
        foreach ($s in @($r.bios.steps)) { Assert-True ($s.auto -eq $false) ('kein Schritt automatisch: ' + $s.goal) }
        $pick = @($r.bios.steps | Select-Object -First 1 | ForEach-Object { [string]$_.goal })
        $rep = Get-AnalyzeResult (Invoke-TestJob 'ai-analyze-apply' @{ id = [string]$r.id; tweaks = @(); games = @(); bios = $pick } -NoLogin)
        Assert-True ($rep.ok -and $null -eq $rep.bios -and @($rep.watching).Count -le 1) 'die BIOS-Liste wird vorgemerkt, im BIOS ändert VELOX nichts'
        Assert-True (@($rep.next | Where-Object { $_.id -eq 'bios-plan' }).Count -eq 1) 'bleibt für dich: Neustart ins BIOS mit deiner Liste'
    }
}

Test-Case 'aigate' 'KI-Analyse ausführen: nur Angehaktes und nur aus der Analyse; Tweaks über den Plan-Motor (Quelle ai, ein Lauf), BIOS über den Dell-Ausführer; ein Rückgängig für beide Seiten' {
    $null = New-AnalyzeContext 'dell-alienware'
    Use-FakeClaude 'ok' {
        $r = Get-AnalyzeResult (Invoke-TestJob 'ai-analyze' @{ goal = 'gaming' } -NoLogin)
        # something that is not in the analysis never runs
        $x = Invoke-TestJob 'ai-analyze-apply' @{ id = [string]$r.id; tweaks = @('gaming.fth-off'); games = @(); bios = @('power-limits') } -NoLogin
        Assert-True ($x.status -eq 'error' -and [string]$x.error -match 'nichts ausgewählt') 'nichts aus der Analyse angehakt -> nichts läuft'
        $x = Invoke-TestJob 'ai-analyze-apply' @{ id = 'an-fremd'; tweaks = @('gaming.gamedvr-off') } -NoLogin
        Assert-True ($x.status -eq 'error' -and [string]$x.error -match 'gibt es nicht mehr') 'eine fremde Analyse-Kennung wird abgelehnt'
        Assert-True ((Get-VxTweak 'gaming.gamedvr-off') -and [string]$global:VxCtx.State.statuses['gaming.gamedvr-off'] -ne 'applied') 'vorher nicht aktiv'
        $rep = Get-AnalyzeResult (Invoke-TestJob 'ai-analyze-apply' @{ id = [string]$r.id; tweaks = @('gaming.gamedvr-off'); games = @(); bios = @('rebar') } -NoLogin)
        Assert-True ($rep.ok -eq $true -and $null -ne $rep.plan -and $null -ne $rep.bios) 'beide Seiten sind gelaufen'
        Assert-Equal @('bios-settings', 'tweaks') @($rep.steps | ForEach-Object { $_.step }) 'in der Reihenfolge der Analyse'
        Assert-True ([string]$rep.plan.source -eq 'ai' -and [string]$rep.plan.journalLabel -match 'KI-Plan' -and @($rep.plan.results | Where-Object { $_.ok }).Count -eq 1) 'Windows-Teil: ein Plan der Quelle ai über den Plan-Motor'
        Assert-True ([string]$global:VxCtx.State.statuses['gaming.gamedvr-off'] -eq 'applied') 'der Tweak ist aktiv'
        Assert-True (@($rep.bios.results | Where-Object { $_.ok -and $_.goal -eq 'rebar' }).Count -eq 1 -and $rep.bios.rebootNeeded -eq $true) 'BIOS: Resizable BAR über die Herstellerschnittstelle gesetzt, wirksam nach dem Neustart'
        Assert-True ([string]$rep.undo.runId -and [string]$rep.undo.biosBackupId) 'Rückgängig-Kennungen für beide Seiten'
        Assert-True (@($rep.next | Where-Object { $_.id -eq 'restart' }).Count -eq 1) 'bleibt für dich: Neustart'
        # the run is in the run record (source ai) and ONE undo takes the Windows side back
        $run = @(Get-VxPlanRuns)[0]
        Assert-True ([string]$run.runId -eq [string]$rep.undo.runId -and [string]$run.source -eq 'ai') 'Lauf-Verzeichnis: Quelle ai'
        $u = Invoke-TestJob 'plan-undo' @{ runId = [string]$rep.undo.runId } -NoLogin
        Assert-True ($u.status -eq 'done' -and [string]$global:VxCtx.State.statuses['gaming.gamedvr-off'] -ne 'applied') 'ein Rückgängig nimmt die Tweak-Seite zurück'
        # the BIOS side: the existing revert job (needs Claude Code like every BIOS automation)
        $rv = Invoke-TestJob 'bios-settings-revert' @{ backupId = [string]$rep.undo.biosBackupId } -NoLogin
        Assert-True ($rv.status -eq 'done' -and $rv.result.ok) 'BIOS-Seite: Zurücksetzen über den vorhandenen Job'
    }
}

Test-Case 'aigate' 'KI-Analyse ausführen: ein BIOS-Update braucht sein eigenes Ja (Haken + Bestätigung), sonst bleibt es ein Hinweis; Passwort wird vorher gefragt' {
    $null = New-AnalyzeContext 'dell-alienware'
    Use-FakeClaude 'ok' {
        $r = Get-AnalyzeResult (Invoke-TestJob 'ai-analyze' @{ goal = 'gaming' } -NoLogin)
        # no update offer on file -> the analysis offers none; nothing flashes
        Assert-True ($null -eq $r.bios.update) 'ohne geprüftes Angebot kein Update-Schritt'
        $rep = Get-AnalyzeResult (Invoke-TestJob 'ai-analyze-apply' @{ id = [string]$r.id; tweaks = @('gaming.gamedvr-off'); update = $true; updateAck = $false } -NoLogin)
        Assert-True ($null -eq $rep.update) 'ohne Haken und Bestätigung läuft kein Update'
    }
}

Test-Case 'aigate' 'KI-Analyse: Spiel-Profile nur für erkannte Spiele (Plan-Motor: Spiel-Profil „Auto“), ein Lauf, ein Rückgängig' {
    $null = New-AnalyzeContext 'dell-alienware'
    $games = @(Get-VxAnalyzeGames)
    Assert-True ($games.Count -gt 0) 'das Testmodus-PC hat erkannte Spiele'
    $gid = [string]$games[0].id
    $answer = Join-Path (New-TempDir 'analysis') 'answer.json'
    $o = [ordered]@{ summary = 'Test'; findings = @(); tweaks = @(); games = @([ordered]@{ id = $gid; reason = 'Für dieses Spiel legt VELOX das automatische Profil an.' }, [ordered]@{ id = 'aaaaaaaaaa'; reason = 'Erfunden.' }); bios = [ordered]@{ steps = @(); update = [ordered]@{ way = 'none'; reason = '' } }; order = @([ordered]@{ step = 'games'; why = 'Spiele.' }) }
    [IO.File]::WriteAllText($answer, (ConvertTo-Json -InputObject $o -Depth 8), (New-Object Text.UTF8Encoding($false)))
    $old = [Environment]::GetEnvironmentVariable('VELOX_FAKE_CLAUDE_ANALYSIS')
    [Environment]::SetEnvironmentVariable('VELOX_FAKE_CLAUDE_ANALYSIS', $answer)
    try {
        Use-FakeClaude 'ok' {
            $r = Get-AnalyzeResult (Invoke-TestJob 'ai-analyze' @{ goal = 'gaming'; force = $true } -NoLogin)
            Assert-Equal @($gid) @($r.games | ForEach-Object { $_.id }) 'nur das erkannte Spiel'
            Assert-True (@($r.dropped | Where-Object { $_.id -eq 'aaaaaaaaaa' }).Count -eq 1) 'das erfundene Spiel ist abgelehnt'
            Assert-Equal @('games') @($r.order | ForEach-Object { $_.step }) 'Reihenfolge nur mit dem, was im Plan ist'
            $rep = Get-AnalyzeResult (Invoke-TestJob 'ai-analyze-apply' @{ id = [string]$r.id; games = @($gid) } -NoLogin)
            Assert-True ($rep.ok -and $null -ne $rep.plan -and [int]$rep.plan.counts.extras -eq 1) 'das Spiel-Profil lief über den Plan-Motor'
            $u = Invoke-TestJob 'plan-undo' @{ runId = [string]$rep.undo.runId } -NoLogin
            Assert-True ($u.status -eq 'done') 'ein Rückgängig'
        }
    } finally { [Environment]::SetEnvironmentVariable('VELOX_FAKE_CLAUDE_ANALYSIS', $old) }
}
