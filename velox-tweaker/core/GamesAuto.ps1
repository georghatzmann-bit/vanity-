# VELOX - core/GamesAuto.ps1
# KI-Spiel-Optimierung, vollautomatisch (VELOX 4, docs/V4-GAMES.md). One job (game-auto) runs the whole pipeline:
#   Recherche (Provider-Schicht + Websuche, Quellen bleiben erhalten) -> geprüfter Plan (Schema / Freigabeliste) ->
#   Sicherung -> Anwenden -> Messen Vorher/Nachher (Gaming Lab) -> Behalten oder Zurücknehmen nach Messergebnis -> Bericht.
# The user confirms ONCE (the plan with every change, its reason and its source). Everything is journalled and revertible
# (the tuner's byte-exact backups, the profile's journal). When the game is running at the wrong moment (changes in the settings
# file need it closed, the "after" measurement needs it running) the run WAITS and continues by itself when the game starts or ends
# (phase resume; the UI polls GET /api/games/state -> pending). Honest wording: no FPS promises, "innerhalb der Messschwankung"
# is said as such, a comparison against an older measurement is marked and never reverts anything on its own.
# Only function definitions.

# ================================================================== run store (<data>\games\auto)

function Get-VxAutoDir { return (Get-VxGamesDir 'auto') }
function Test-VxAutoRunId([string]$Id) { return ($Id -match '^[0-9]{8}-[0-9]{6}-[0-9a-f]{4}$') }
function New-VxAutoRunId { return ((Get-Date).ToString('yyyyMMdd-HHmmss') + '-' + (New-VxRandomHex 2)) }

function Get-VxAutoRun([string]$Id) {
    if (-not (Test-VxAutoRunId $Id)) { return $null }
    $f = [IO.Path]::Combine((Get-VxAutoDir), $Id + '.json')
    if (-not [IO.File]::Exists($f)) { return $null }
    return (ConvertTo-VxHashtable (Read-VxJsonFile $f))
}

function Save-VxAutoRun($R) {
    $R['updated'] = Get-VxNowIso
    Write-VxJsonFile -Path ([IO.Path]::Combine((Get-VxAutoDir), [string]$R.id + '.json')) -InputObject $R
}

function Get-VxAutoRunList([int]$Max = 20) {
    $out = New-Object System.Collections.ArrayList
    foreach ($f in @([IO.Directory]::GetFiles((Get-VxAutoDir), '*.json') | Sort-Object -Descending)) {
        $id = [IO.Path]::GetFileNameWithoutExtension($f)
        if (-not (Test-VxAutoRunId $id)) { continue }
        try { [void]$out.Add((ConvertTo-VxHashtable (Read-VxJsonFile $f))) } catch { $null = $_ }
        if ($out.Count -ge $Max) { break }
    }
    return $out.ToArray()
}

function Get-VxAutoOpenStatuses { return @('waiting-close', 'waiting-start', 'waiting-revert') }

function Add-VxAutoStepLog($R, [string]$Text) {
    $l = New-Object System.Collections.ArrayList
    foreach ($x in @($R.log)) { if ($null -ne $x) { [void]$l.Add($x) } }
    [void]$l.Add([ordered]@{ t = (Get-VxNowIso); text = $Text })
    $R['log'] = $l.ToArray()
}

function Set-VxAutoStep($R, [string]$Id, [string]$Status, [string]$Note = '') {
    foreach ($s in @($R.steps)) { if ([string]$s.id -eq $Id) { $s['status'] = $Status; $s['note'] = $Note } }
}

function New-VxAutoSteps([bool]$Measure) {
    return @(
        [ordered]@{ id = 'research'; label = 'Recherche im Web'; status = 'pending'; note = '' },
        [ordered]@{ id = 'validate'; label = 'Vorschläge gegen die Freigabeliste prüfen'; status = 'pending'; note = '' },
        [ordered]@{ id = 'confirm'; label = 'Deine Bestätigung'; status = 'pending'; note = '' },
        [ordered]@{ id = 'backup'; label = 'Sicherung'; status = 'pending'; note = '' },
        [ordered]@{ id = 'before'; label = 'Messen: Vorher'; status = $(if ($Measure) { 'pending' } else { 'skipped' }); note = '' },
        [ordered]@{ id = 'apply'; label = 'Anwenden'; status = 'pending'; note = '' },
        [ordered]@{ id = 'after'; label = 'Messen: Nachher'; status = $(if ($Measure) { 'pending' } else { 'skipped' }); note = '' },
        [ordered]@{ id = 'decide'; label = 'Behalten oder zurücknehmen'; status = 'pending'; note = '' },
        [ordered]@{ id = 'report'; label = 'Bericht'; status = 'pending'; note = '' }
    )
}

# ================================================================== the plan

# Effects the KI may pick on top of the tuner's own change kinds (file / gpu / fso / tweak): only ones that are applicable, safe
# to switch on without asking again, and part of the profile catalog. Never the shader cache, never the settings file itself.
function Get-VxAutoExtrasAllowed($Profile) {
    $ok = @('priority', 'dscp', 'launch', 'session-power', 'session-x3d', 'session-purge', 'session-quiet', 'session-timer', 'session-apps')
    $out = @()
    foreach ($e in @($Profile.effects)) {
        if ($ok -notcontains [string]$e.id) { continue }
        if ($e.na) { continue }
        if ([string]$e.id -eq 'launch' -and -not [bool]$e.canApply) { continue }
        $out += [ordered]@{ id = [string]$e.id; label = [string]$e.label; why = [string]$e.why; effect = [string]$e.effect; tradeoff = [string]$e.tradeoff; risk = [string]$e.risk; auto = [bool]$e.auto }
    }
    return $out
}

function ConvertTo-VxAutoPlanDto($Plan, $Extras, [string]$ExtrasFrom) {
    $changes = @(@($Plan.changes) | ForEach-Object { [ordered]@{ id = [string]$_.id; kind = [string]$_.kind; label = [string]$_.label; group = [string]$_.group; fromLabel = [string]$_.fromLabel; toLabel = [string]$_.toLabel; why = [string]$_.why; effect = [string]$_.effect; tradeoff = [string]$_.tradeoff; risk = [string]$_.risk; lowersQuality = [bool]$_.lowersQuality; sources = @($_.sources) } })
    $searches = @(@($Plan.log) | Where-Object { [string]$_.msg -like 'Suche:*' }).Count
    $reads = @(@($Plan.log) | Where-Object { [string]$_.msg -like 'Lese:*' }).Count
    $verified = @(@($Plan.sources) | Where-Object { $_.verified }).Count
    return [ordered]@{
        summary = [string]$Plan.summary; provider = [string]$Plan.provider; model = [string]$Plan.model; offline = [bool]$Plan.offline; fallback = $Plan.fallback; simulated = [bool](Get-VxProp $Plan 'simulated' $false)
        changes = $changes; extras = @($Extras); extrasFrom = $ExtrasFrom; manual = @($Plan.manual); launch = @($Plan.launch); rejected = @($Plan.rejected); sources = @($Plan.sources)
        alreadySet = [int]$Plan.alreadySet; searches = $searches; pagesRead = $reads; sourcesVerified = $verified; sent = [string](Get-VxProp $Plan 'sent' ''); log = @($Plan.log)
    }
}

# What the run would do, in plain words, for the one confirmation.
function Get-VxAutoWillDo($Dto, [bool]$Measure) {
    $n = @($Dto.changes).Count
    $x = @($Dto.extras).Count
    $lines = New-Object System.Collections.Generic.List[string]
    $lines.Add(('{0} Änderung(en) an Spiel und Windows und {1} Wirkung(en) im Spiele-Profil – alles aus der Freigabeliste, jede mit Grund und Quelle.' -f $n, $x))
    $lines.Add('Vorher legt VELOX Sicherungen an (Datei Byte für Byte, Journal, Wiederherstellungspunkt nach deiner Einstellung). Jede Änderung lässt sich zurücknehmen.')
    if ($Measure) { $lines.Add('Danach misst VELOX mit dem Gaming Lab (PresentMon) vorher und nachher und behält nur, was sich nicht als Verschlechterung zeigt.') }
    else { $lines.Add('Es wird nicht gemessen – ob es dir etwas bringt, siehst du dann nur im Spiel.') }
    $lines.Add('Es werden keine FPS versprochen. Ein Unterschied innerhalb der Messschwankung wird auch so genannt.')
    return $lines.ToArray()
}

function ConvertTo-VxAutoRunDto($R) {
    $dto = [ordered]@{}
    foreach ($k in @('id', 'gameId', 'game', 'goal', 'provider', 'status', 'created', 'updated', 'sessionId', 'measure', 'seconds', 'before', 'after', 'compare', 'decision', 'outcome', 'report', 'steps', 'log', 'error', 'applied', 'willDo', 'canUndo')) { $dto[$k] = $R[$k] }
    $dto['plan'] = $R.plan
    $dto['needsConfirm'] = ([string]$R.status -eq 'planned')
    $dto['open'] = ((Get-VxAutoOpenStatuses) -contains [string]$R.status)
    $dto['statusText'] = Get-VxAutoStatusText $R
    return $dto
}

function Get-VxAutoStatusText($R) {
    switch ([string]$R.status) {
        'planned' { return 'Plan fertig – wartet auf deine Bestätigung.' }
        'waiting-close' { return 'Das Spiel läuft. Sobald du es schließt, wendet VELOX alles an.' }
        'waiting-start' { return 'Angewendet. Beim nächsten Spielstart misst VELOX „Nachher“ und entscheidet.' }
        'waiting-revert' { return 'Das Ergebnis war schlechter. Sobald du das Spiel schließt, nimmt VELOX die betroffenen Änderungen zurück.' }
        'done' { return [string](Get-VxProp $R.report 'headline' 'Fertig.') }
        'cancelled' { return 'Abgebrochen.' }
        'undone' { return 'Alles zurückgenommen.' }
        'failed' { return ('Fehlgeschlagen: ' + [string]$R.error) }
    }
    return [string]$R.status
}

# Job game-auto, phase "plan": research + checked plan, nothing changed on the PC.
function New-VxAutoRunPlan($E, $Params) {
    $facts = Get-VxBoostFacts $E
    $goal = [string](Get-VxProp $Params 'goal' 'balanced')
    if ((Get-VxTunerGoalIds) -notcontains $goal) { $goal = 'balanced' }
    if ($goal -eq 'esport' -and -not [bool]$facts.competitive) { $goal = 'fps' }
    $measure = ([string](Get-VxProp $Params 'measure' 'auto') -ne 'skip')
    $sec = [int](Get-VxProp $Params 'seconds' 30); if ($sec -lt 5) { $sec = 5 }; if ($sec -gt 120) { $sec = 120 }
    $delay = [int](Get-VxProp $Params 'delay' 10); if ($delay -lt 0) { $delay = 0 }; if ($delay -gt 30) { $delay = 30 }
    $gp = [pscustomobject]@{ id = [string]$facts.id; name = [string]$facts.name; path = [string]$facts.path; source = [string]$facts.source }
    # 1) analysis (hardware, settings values, Windows level) -> a tuner session
    Set-VxProgressRange 0.0 0.1
    try {
    $a = Invoke-VxTunerAnalyzeJob ([pscustomobject]@{ key = [string]$facts.tunerKey; goal = $goal; targetFps = [int](Get-VxProp $Params 'targetFps' 0); game = $gp })
    $s = Get-VxTunerSession ([string]$a.session.id)
    $profile = Get-VxBoostProfileDto $E 'auto' @{} $goal
    $allowed = @(Get-VxAutoExtrasAllowed $profile)
    $s['boostAllowed'] = @($allowed | ForEach-Object { [ordered]@{ id = $_.id; label = $_.label } })
    $var = Get-VxProp $E 'variant'
    $ver = Get-VxProp $E 'version'
    $s['gameInfo'] = [ordered]@{ family = (Get-VxGameFamilyLabel ([string]$facts.family)); engine = [string](Get-VxProp $ver 'engine' ''); version = [string](Get-VxProp $ver 'game' ''); season = [string](Get-VxProp $ver 'season' ''); outsideStore = ($null -ne $var) }
    Save-VxTunerSession $s
    # 2) research through the provider layer (web search; falls back to the knowledge base with the reason kept)
    Set-VxProgressRange 0.1 0.85
    $rs = Invoke-VxTunerResearchJob ([pscustomobject]@{ sessionId = [string]$s.id; provider = [string](Get-VxProp $Params 'provider' '') })
    } finally { Clear-VxProgressRange }
    $s = Get-VxTunerSession ([string]$s.id)
    $plan = $s.plan
    # 3) the extras: the AI's picks (already filtered to the allowed list) or, without an answer, what Auto would pick
    $extras = @()
    $from = 'ki'
    $picked = @(@($plan.boost) | ForEach-Object { [string]$_.id })
    if ($picked.Count -eq 0) {
        $from = 'auto'
        $autoIds = @(Get-VxBoostAutoIds $facts)
        $picked = @($allowed | Where-Object { $autoIds -contains [string]$_.id } | ForEach-Object { [string]$_.id })
    }
    foreach ($id in $picked) {
        $al = @($allowed | Where-Object { [string]$_.id -eq $id })[0]
        if ($null -eq $al) { continue }
        $why = [string]$al.why
        $b = @(@($plan.boost) | Where-Object { [string]$_.id -eq $id })[0]
        if ($null -ne $b -and [string]$b.why) { $why = [string]$b.why }
        $extras += [ordered]@{ id = $id; label = [string]$al.label; why = $why; effect = [string]$al.effect; tradeoff = [string]$al.tradeoff; risk = [string]$al.risk }
    }
    $pm = $true
    try { $st = Get-VxPresentMonStatus; $pm = ($global:VxCtx.Simulate -or [bool]$st.verified) } catch { $pm = $false }
    $dto = ConvertTo-VxAutoPlanDto $plan $extras $from
    $R = @{
        id = (New-VxAutoRunId); gameId = [string]$facts.id; game = [ordered]@{ name = [string]$facts.name; exe = [string]$facts.exe; family = [string]$facts.family; familyName = (Get-VxGameFamilyLabel ([string]$facts.family)); tunerKey = [string]$facts.tunerKey }
        goal = $goal; provider = [string]$plan.provider; status = 'planned'; created = (Get-VxNowIso); sessionId = [string]$s.id; measure = ($measure -and $pm); seconds = $sec; delay = $delay
        plan = $dto; before = $null; after = $null; compare = $null; decision = $null; outcome = ''; report = $null; error = ''; applied = @{ tunerIds = @(); extras = @(); journals = @() }
        steps = (New-VxAutoSteps ($measure -and $pm)); log = @(); canUndo = $false
    }
    $R['willDo'] = @(Get-VxAutoWillDo $dto ([bool]$R.measure))
    Set-VxAutoStep $R 'research' 'done' ([string]$plan.summary)
    Set-VxAutoStep $R 'validate' 'done' ('{0} Änderungen, {1} verworfen' -f @($plan.changes).Count, @($plan.rejected).Count)
    Set-VxAutoStep $R 'confirm' 'waiting' 'wartet auf dich'
    if ($measure -and -not $pm) {
        Set-VxAutoStep $R 'before' 'skipped' 'PresentMon fehlt'
        Set-VxAutoStep $R 'after' 'skipped' 'PresentMon fehlt'
        Add-VxAutoStepLog $R 'Messen ist aus: PresentMon ist noch nicht geladen (Gaming Lab → „PresentMon laden“). VELOX wendet trotzdem an, sagt aber, dass nichts gemessen wurde.'
    }
    Add-VxAutoStepLog $R ('Plan erstellt: {0} Änderungen, {1} Wirkungen, {2} Quellen ({3} gelesen).' -f @($dto.changes).Count, @($dto.extras).Count, @($dto.sources).Count, $dto.sourcesVerified)
    Save-VxAutoRun $R
    Write-VxLog 'ok' ('Plan fertig: {0} Änderungen, {1} Wirkungen im Profil, {2} Quellen. Bestätige, dann legt VELOX los.' -f @($dto.changes).Count, @($dto.extras).Count, @($dto.sources).Count)
    return $R
}

# ================================================================== running the plan

# The closest earlier measurement of this game: newest run of the exe in the last 21 days that was not itself an "after" run.
function Get-VxAutoHistoricRun([string]$Exe) {
    if (-not $Exe) { return $null }
    $limit = (Get-Date).AddDays(-21)
    foreach ($r in @(Get-VxLabRunList '' 60)) {
        $e = [string](Get-VxProp (Get-VxProp $r 'game') 'exe' '')
        if ($e -ne $Exe -and $e.ToLowerInvariant() -ne $Exe.ToLowerInvariant()) { continue }
        $tag = [string](Get-VxProp $r 'tag' '')
        if ($tag -match ':after$' -or [bool](Get-VxProp $r 'simulated' $false) -ne [bool]$global:VxCtx.Simulate) { continue }
        $c = [DateTime]::MinValue
        if (-not [DateTime]::TryParse([string](Get-VxProp $r 'created' ''), [Globalization.CultureInfo]::InvariantCulture, [Globalization.DateTimeStyles]::None, [ref]$c)) { continue }
        if ($c -lt $limit) { continue }
        return $r
    }
    return $null
}

function Invoke-VxAutoBench($R, [string]$Phase) {
    return (Invoke-VxTunerBenchJob ([pscustomobject]@{ sessionId = [string]$R.sessionId; phase = $Phase; seconds = [int]$R.seconds; delay = [int]$R.delay }))
}

# Applies the plan: the profile's extras first (they also take back older profile values), then the tuner changes.
function Invoke-VxAutoApplyStage($R, $E) {
    $facts = Get-VxBoostFacts $E
    $s = Get-VxTunerSession ([string]$R.sessionId)
    if ($null -eq $s) { throw 'Die Tuning-Sitzung dieses Laufs gibt es nicht mehr.' }
    Set-VxAutoStep $R 'backup' 'done' 'Journal und Dateisicherung vor jeder Änderung'
    $applied = @{ tunerIds = @(); extras = @(); journals = @() }
    # 1) extras through the profile (custom: everything off except the picked ids)
    $toggles = @{}
    $prof = Get-VxBoostProfileDto $E 'auto' @{} ([string]$R.goal)
    foreach ($e in @($prof.effects)) { if ([string]$e.kind -ne 'advise') { $toggles[[string]$e.id] = $false } }
    foreach ($x in @($R.plan.extras)) { $toggles[[string]$x.id] = $true }
    # what the tuner applies itself stays as it is (not touched by the profile)
    $keepTuner = @()
    foreach ($c in @($R.plan.changes)) { if ([string]$c.kind -eq 'gpu') { $keepTuner += 'gpu' } elseif ([string]$c.kind -eq 'fso') { $keepTuner += 'fso' } elseif ([string]$c.kind -eq 'tweak') { $keepTuner += ('tweak:' + [string]$c.key) } }
    foreach ($k in $keepTuner) { if ($toggles.ContainsKey($k)) { $toggles.Remove($k) } }
    $ex = Invoke-VxGameProfileApplyJob ([pscustomobject]@{ id = [string]$R.gameId; level = 'custom'; effects = ([pscustomobject]$toggles); goal = [string]$R.goal })
    $applied.extras = @($ex.applied)
    if ($ex.backupId) { $applied.journals += [string]$ex.backupId }
    if (@($ex.failed).Count -gt 0) { Add-VxAutoStepLog $R ('Profil: ' + ((@($ex.failed) | ForEach-Object { [string]$_.id + ': ' + [string]$_.error }) -join ' | ')) }
    # 2) the tuner's own changes (file values, per-app GPU, fullscreen flag, catalog tweaks)
    $ids = @(@($R.plan.changes) | ForEach-Object { [string]$_.id })
    $tuner = $null
    if ($ids.Count -gt 0) {
        $tuner = Invoke-VxTunerApplyJob ([pscustomobject]@{ sessionId = [string]$R.sessionId; changeIds = $ids })
        $applied.tunerIds = @($tuner.applied)
        if ($tuner.backupId) { $applied.journals += [string]$tuner.backupId }
        if (@($tuner.failed).Count -gt 0) { Add-VxAutoStepLog $R ('Anwenden: ' + ((@($tuner.failed) | ForEach-Object { [string]$_.error }) -join ' | ')) }
    }
    $R['applied'] = $applied
    $R['canUndo'] = ($applied.tunerIds.Count -gt 0 -or $applied.extras.Count -gt 0)
    # remember in the profile that this game is on the KI level
    $st = Get-VxBoostGameState ([string]$R.gameId)
    $kiEffects = @($applied.extras)
    if (@($applied.tunerIds).Count -gt 0) {
        $kiEffects += 'config'
        foreach ($c in @($R.plan.changes)) { if ([string]$c.kind -eq 'gpu') { $kiEffects += 'gpu' } elseif ([string]$c.kind -eq 'fso') { $kiEffects += 'fso' } elseif ([string]$c.kind -eq 'tweak') { $kiEffects += ('tweak:' + [string]$c.key) } }
    }
    $st.level = 'ki'
    $st['ki'] = @{ run = [string]$R.id; effects = @($kiEffects | Select-Object -Unique); at = (Get-VxNowIso); session = [string]$R.sessionId }
    Add-VxBoostHistory $st ('KI-Optimierung angewendet: {0} Änderungen, {1} Wirkungen' -f @($applied.tunerIds).Count, @($applied.extras).Count)
    Save-VxBoostGameState ([string]$R.gameId) $st
    $failedAll = @($ex.failed).Count + $(if ($null -ne $tuner) { @($tuner.failed).Count } else { 0 })
    $note = ('{0} Änderungen, {1} Wirkungen' -f @($applied.tunerIds).Count, @($applied.extras).Count)
    if ($failedAll -gt 0) { $note += (', {0} nicht angewendet' -f $failedAll) }
    Set-VxAutoStep $R 'apply' $(if ($failedAll -gt 0 -and @($applied.tunerIds).Count + @($applied.extras).Count -eq 0) { 'failed' } else { 'done' }) $note
    Add-VxAutoStepLog $R ('Angewendet: ' + $note)
}

# Reverts what the run did and the decision asked for. $All = the whole run.
function Invoke-VxAutoRevertStage($R, $E, [string[]]$TunerIds, [bool]$All) {
    $s = Get-VxTunerSession ([string]$R.sessionId)
    $reverted = @()
    if ($null -ne $s -and @(Get-VxTunerActiveChanges $s).Count -gt 0) {
        if ($All) { $rv = Invoke-VxTunerRevertJob ([pscustomobject]@{ sessionId = [string]$R.sessionId; all = $true }) }
        elseif ($TunerIds.Count -gt 0) { $rv = Invoke-VxTunerRevertJob ([pscustomobject]@{ sessionId = [string]$R.sessionId; changeIds = $TunerIds }) }
        if ($null -ne $rv) { $reverted = @($rv.reverted) }
    }
    if ($All) {
        $null = Invoke-VxGameProfileApplyJob ([pscustomobject]@{ id = [string]$R.gameId; level = 'off' })
        $st = Get-VxBoostGameState ([string]$R.gameId)
        $st.Remove('ki')
        $st.level = 'auto'
        Add-VxBoostHistory $st 'KI-Optimierung zurückgenommen'
        Save-VxBoostGameState ([string]$R.gameId) $st
    }
    return $reverted
}

# The final report of a run: honest, short, and with the numbers when they exist.
function New-VxAutoReport($R, [string]$Outcome) {
    $cmp = $R.compare
    $kept = @()
    $rev = @()
    if ($Outcome -eq 'reverted') { $rev = @(@($R.plan.changes) | ForEach-Object { [string]$_.label }) } else { $kept = @(@($R.plan.changes) | ForEach-Object { [string]$_.label }) }
    $head = ''
    $text = ''
    switch ($Outcome) {
        'kept-better' { $head = 'Behalten – nachher messbar besser.'; $text = [string]$cmp.text }
        'kept-same' { $head = 'Behalten – kein messbarer Unterschied.'; $text = ([string]$cmp.text + ' Die Änderungen kosten dich aber auch nichts messbares, du kannst sie behalten oder zurücknehmen.') }
        'partly-reverted' { $head = 'Teilweise zurückgenommen.'; $text = [string]$R.decision.text }
        'reverted' { $head = 'Zurückgenommen – es wurde nicht besser.'; $text = [string]$R.decision.text }
        'kept-unverified' { $head = 'Behalten – der Vergleich ist nicht eindeutig.'; $text = ([string]$R.decision.text + ' Die Vorher-Messung stammt nicht von heute, deshalb hat VELOX nichts von selbst zurückgenommen. Du kannst es mit einem Klick zurücknehmen.') }
        default { $head = 'Angewendet – nicht gemessen.'; $text = 'VELOX hat nichts gemessen. Ob es dir etwas bringt, siehst du nur im Spiel; zurücknehmen geht jederzeit mit einem Klick.' }
    }
    return [ordered]@{
        outcome = $Outcome; headline = $head; text = $text; measured = ($null -ne $cmp); verdict = $(if ($null -ne $cmp) { [string]$cmp.verdict } else { 'unmeasured' })
        before = $R.before; after = $R.after; compare = $cmp; kept = $kept; reverted = $rev; extras = @($R.applied.extras); sources = @($R.plan.sources); provider = [string]$R.provider
        honesty = 'Keine FPS-Versprechen: Messwerte schwanken von Lauf zu Lauf; ein Unterschied innerhalb der Messschwankung wird als „kein messbarer Effekt“ gewertet.'
    }
}

function Complete-VxAutoRun($R, [string]$Outcome, [string]$Headline = '', [string]$Text = '') {
    $R['outcome'] = $Outcome
    $R['status'] = 'done'
    $R['report'] = New-VxAutoReport $R $Outcome
    if ($Headline) { $R.report.headline = $Headline }
    if ($Text) { $R.report.text = $Text }
    Set-VxAutoStep $R 'report' 'done' ([string]$R.report.headline)
    Add-VxAutoStepLog $R ([string]$R.report.headline)
    Write-VxLog 'ok' ([string]$R.game.name + ': ' + [string]$R.report.headline)
}

# One step forward for a run, when the game's state allows it. Returns $true when something happened.
function Invoke-VxAutoAdvance($R, $E) {
    $running = Test-VxGameRunning $E
    switch ([string]$R.status) {
        'planned' {
            # the confirmation came with the call: measure "before" when the game runs, else apply now
            $bc = [bool]$R.measure
            Set-VxAutoStep $R 'confirm' 'done' 'bestätigt'
            if ($bc -and $running) {
                try {
                    $b = Invoke-VxAutoBench $R 'before'
                    $R.before = [ordered]@{ run = $b.run; historic = $false; at = (Get-VxNowIso) }
                    Set-VxAutoStep $R 'before' 'done' ('Ø {0} FPS' -f (Format-VxNumber ([double]$b.run.avgFps) 1))
                    Add-VxAutoStepLog $R ('VORHER gemessen: Ø {0} FPS' -f (Format-VxNumber ([double]$b.run.avgFps) 1))
                } catch {
                    if ([string]$_.Exception.Message -eq 'VX_CANCELLED') { throw }
                    $m = Get-VxErrorText $_
                    Set-VxAutoStep $R 'before' 'skipped' $m
                    Add-VxAutoStepLog $R ('Vorher-Messung nicht möglich: ' + $m)
                    $R.measure = $false
                    Set-VxAutoStep $R 'after' 'skipped' 'ohne Vorher-Messung'
                }
            } elseif ($bc) {
                $h = Get-VxAutoHistoricRun ([string]$R.game.exe)
                if ($null -ne $h) {
                    $sum = ConvertTo-VxTunerRunSummary $h
                    $s = Get-VxTunerSession ([string]$R.sessionId)
                    $s['pendingBefore'] = [string]$h.id
                    $s['pendingBeforeRun'] = $sum
                    Save-VxTunerSession $s
                    $R.before = [ordered]@{ run = $sum; historic = $true; at = [string]$h.created }
                    Set-VxAutoStep $R 'before' 'done' ('frühere Messung vom ' + [string]$h.created)
                    Add-VxAutoStepLog $R ('Das Spiel läuft nicht: VELOX nimmt die frühere Messung vom {0} als „Vorher“ (Ø {1} FPS). Der Vergleich ist dadurch ungenauer.' -f [string]$h.created, (Format-VxNumber ([double]$sum.avgFps) 1))
                } else {
                    Set-VxAutoStep $R 'before' 'skipped' 'keine frühere Messung'
                    Add-VxAutoStepLog $R 'Keine Vorher-Messung möglich (das Spiel läuft nicht, und es gibt keine frühere Messung). VELOX misst „Nachher“ trotzdem, kann aber nichts vergleichen.'
                }
            }
            if ($running) {
                $R.status = 'waiting-close'
                Set-VxAutoStep $R 'apply' 'waiting' 'wartet, bis das Spiel geschlossen ist'
                Add-VxAutoStepLog $R 'Das Spiel läuft: Änderungen an der Einstellungsdatei brauchen es geschlossen. VELOX wartet.'
                return $true
            }
            Invoke-VxAutoApplyStage $R $E
            Invoke-VxAutoAfterApply $R
            return $true
        }
        'waiting-close' {
            if ($running) { return $false }
            Invoke-VxAutoApplyStage $R $E
            Invoke-VxAutoAfterApply $R
            return $true
        }
        'waiting-start' {
            if (-not $running) { return $false }
            Invoke-VxAutoAfterStage $R $E
            return $true
        }
        'waiting-revert' {
            if ($running) { return $false }
            $dec = $R.decision
            $all = ([string]$dec.action -eq 'revert-all')
            $null = Invoke-VxAutoRevertStage $R $E @(@($dec.revertIds) | ForEach-Object { [string]$_ }) $all
            Set-VxAutoStep $R 'decide' 'done' $(if ($all) { 'alles zurückgenommen' } else { 'betroffene Änderungen zurückgenommen' })
            Complete-VxAutoRun $R $(if ($all) { 'reverted' } else { 'partly-reverted' })
            return $true
        }
    }
    return $false
}

# After the apply: measure "after" at the next game start (or finish at once when nothing is measured).
function Invoke-VxAutoAfterApply($R) {
    $hasBefore = ($null -ne $R.before)
    if ([bool]$R.measure -and $hasBefore) {
        $R.status = 'waiting-start'
        Set-VxAutoStep $R 'after' 'waiting' 'beim nächsten Spielstart'
        Add-VxAutoStepLog $R 'Beim nächsten Spielstart misst VELOX „Nachher“ (ca. 30 Sekunden in einer echten Spielszene) und entscheidet dann.'
        return
    }
    if ([bool]$R.measure -and -not $hasBefore) {
        $R.status = 'waiting-start'
        Set-VxAutoStep $R 'after' 'waiting' 'beim nächsten Spielstart (ohne Vergleich)'
        Add-VxAutoStepLog $R 'Beim nächsten Spielstart misst VELOX „Nachher“. Eine Vorher-Messung gibt es nicht, deshalb kann VELOX nicht vergleichen – du bekommst nur die Zahlen.'
        return
    }
    Set-VxAutoStep $R 'decide' 'skipped' 'nicht gemessen'
    Complete-VxAutoRun $R 'unmeasured'
}

# "After": measure, compare, decide (keep / take back), report.
function Invoke-VxAutoAfterStage($R, $E) {
    $b = Invoke-VxAutoBench $R 'after'
    $R.after = [ordered]@{ run = $b.run; at = (Get-VxNowIso) }
    Set-VxAutoStep $R 'after' 'done' ('Ø {0} FPS' -f (Format-VxNumber ([double]$b.run.avgFps) 1))
    $R.compare = $null
    if ($null -ne $b.compare) { $R.compare = [ordered]@{ verdict = [string]$b.compare.verdict; text = [string]$b.compare.text; metrics = @($b.compare.metrics); notes = @($b.compare.notes) } }
    if ($null -eq $b.compare) {
        Set-VxAutoStep $R 'decide' 'skipped' 'keine Vorher-Messung zum Vergleichen'
        $R.decision = [ordered]@{ action = 'keep'; text = 'Ohne Vorher-Messung kann VELOX nicht beurteilen, ob es besser wurde. Es bleibt alles, wie es ist.'; revertIds = @() }
        Complete-VxAutoRun $R 'unmeasured' 'Angewendet – Nachher gemessen, aber nichts zum Vergleichen.' ([string]$R.decision.text)
        return
    }
    $dec = $b.decision
    $historic = [bool](Get-VxProp $R.before 'historic' $false)
    $R.decision = [ordered]@{ action = [string]$dec.action; text = [string]$dec.text; revertIds = @($dec.revertIds); historicBefore = $historic }
    Add-VxAutoStepLog $R ('Ergebnis: ' + [string]$R.compare.text)
    $act = [string]$dec.action
    if ($act -eq 'keep' -or $act -eq 'none') {
        Set-VxAutoStep $R 'decide' 'done' 'behalten'
        $o = 'kept-same'
        if ([string]$R.compare.verdict -eq 'better') { $o = 'kept-better' }
        Complete-VxAutoRun $R $o
        return
    }
    if ($historic) {
        Set-VxAutoStep $R 'decide' 'done' 'nicht von selbst zurückgenommen (frühere Vorher-Messung)'
        Complete-VxAutoRun $R 'kept-unverified'
        return
    }
    # the result is worse: take the changes back (the settings file needs the game closed - until then the run waits)
    $R.status = 'waiting-revert'
    Set-VxAutoStep $R 'decide' 'waiting' 'wartet, bis das Spiel geschlossen ist'
    Add-VxAutoStepLog $R ('Entscheidung: ' + [string]$dec.text)
    if (-not (Test-VxGameRunning $E)) { $null = Invoke-VxAutoAdvance $R $E }
}

# ================================================================== job + state

# Job game-auto { id, phase: plan|run|auto|resume|undo|cancel, runId?, goal?, provider?, measure?: auto|skip, confirmed? }
function Invoke-VxGameAutoJob($Params) {
    $ctx = $global:VxCtx
    $phase = [string](Get-VxProp $Params 'phase' 'plan')
    if (@('plan', 'run', 'auto', 'resume', 'undo', 'cancel') -notcontains $phase) { throw 'Unbekannte Phase.' }
    if ($phase -eq 'resume') {
        $changed = New-Object System.Collections.ArrayList
        $only = [string](Get-VxProp $Params 'runId' '')
        foreach ($r in @(Get-VxAutoRunList 30)) {
            if ((Get-VxAutoOpenStatuses) -notcontains [string]$r.status) { continue }
            if ($only -and [string]$r.id -ne $only) { continue }
            $E = Get-VxGameEntryById ([string]$r.gameId)
            if ($null -eq $E) { continue }
            try {
                if (Invoke-VxAutoAdvance $r $E) { Save-VxAutoRun $r; [void]$changed.Add((ConvertTo-VxAutoRunDto $r)) }
            } catch {
                if ([string]$_.Exception.Message -eq 'VX_CANCELLED') { throw }
                $r['status'] = 'failed'; $r['error'] = Get-VxErrorText $_
                Set-VxAutoStep $r 'report' 'failed' ([string]$r.error)
                Save-VxAutoRun $r
                [void]$changed.Add((ConvertTo-VxAutoRunDto $r))
            }
        }
        return [ordered]@{ runs = $changed.ToArray(); pending = @(Get-VxAutoPending) }
    }
    if ($phase -eq 'run' -or $phase -eq 'undo' -or $phase -eq 'cancel') {
        $R = Get-VxAutoRun ([string](Get-VxProp $Params 'runId' ''))
        if ($null -eq $R) { throw 'Diesen Lauf gibt es nicht (mehr).' }
        $E = Get-VxGameEntryById ([string]$R.gameId)
        if ($null -eq $E) { throw 'Das Spiel ist VELOX nicht mehr bekannt – suche zuerst nach Spielen.' }
        if ($phase -eq 'cancel') {
            if ([string]$R.status -notin @('planned', 'waiting-close')) { throw 'Dieser Lauf hat schon etwas angewendet – nimm ihn mit „Alles zurück“ zurück.' }
            $R['status'] = 'cancelled'
            Add-VxAutoStepLog $R 'Abgebrochen – es wurde nichts geändert.'
            Save-VxAutoRun $R
            return [ordered]@{ run = (ConvertTo-VxAutoRunDto $R) }
        }
        if ($phase -eq 'undo') {
            if (Test-VxGameRunning $E) { throw ('Schließ das Spiel zuerst: ' + [string]$R.game.name + ' läuft noch.') }
            $null = Invoke-VxAutoRevertStage $R $E @() $true
            $R['status'] = 'undone'
            $R['canUndo'] = $false
            Add-VxAutoStepLog $R 'Alles zurückgenommen.'
            Save-VxAutoRun $R
            return [ordered]@{ run = (ConvertTo-VxAutoRunDto $R) }
        }
        if (-not [bool](Get-VxProp $Params 'confirmed' $false)) { throw 'Bitte bestätige den Plan.' }
        if ([string]$R.status -ne 'planned') { throw 'Dieser Plan wurde schon bestätigt.' }
    } else {
        $id = [string](Get-VxProp $Params 'id' '')
        if (-not (Test-VxGameId $id)) { throw 'Ungültiges Spiel.' }
        $E = Get-VxGameEntryById $id
        if ($null -eq $E) { throw 'Dieses Spiel ist VELOX nicht bekannt – suche zuerst nach Spielen.' }
        $R = New-VxAutoRunPlan $E $Params
        if ($phase -eq 'plan') { return [ordered]@{ run = (ConvertTo-VxAutoRunDto $R) } }
        if (-not [bool](Get-VxProp $Params 'confirmed' $false)) { throw 'Bitte bestätige die automatische Optimierung.' }
    }
    # phase run / auto: confirmed
    Set-VxProgress 0.88 'Wende den Plan an …'
    try { $null = Invoke-VxAutoAdvance $R $E } catch {
        if ([string]$_.Exception.Message -eq 'VX_CANCELLED') { Save-VxAutoRun $R; throw }
        $R['status'] = 'failed'; $R['error'] = Get-VxErrorText $_
        Save-VxAutoRun $R
        throw
    }
    Save-VxAutoRun $R
    Set-VxProgress 1 'Fertig'
    return [ordered]@{ run = (ConvertTo-VxAutoRunDto $R) }
}

# Runs that wait for the game: [ { runId; gameId; name; waiting: game-start|game-close; ready; text } ]. Read-only.
function Get-VxAutoPending {
    $out = @()
    foreach ($r in @(Get-VxAutoRunList 30)) {
        $st = [string]$r.status
        if ((Get-VxAutoOpenStatuses) -notcontains $st) { continue }
        $E = Get-VxGameEntryById ([string]$r.gameId)
        if ($null -eq $E) { continue }
        $running = Test-VxGameRunning $E
        $wait = 'game-close'
        if ($st -eq 'waiting-start') { $wait = 'game-start' }
        $ready = $(if ($wait -eq 'game-start') { $running } else { -not $running })
        $out += [ordered]@{ runId = [string]$r.id; gameId = [string]$r.gameId; name = [string]$r.game.name; status = $st; waiting = $wait; ready = [bool]$ready; running = [bool]$running; text = (Get-VxAutoStatusText $r) }
    }
    return $out
}

# GET /api/games/state, /api/games/auto/<runId>
function Get-VxGamesStateDto {
    $ctx = $global:VxCtx
    $d = Get-VxGamesData
    $runs = @(Get-VxAutoRunList 10 | ForEach-Object { [ordered]@{ id = [string]$_.id; gameId = [string]$_.gameId; name = [string]$_.game.name; status = [string]$_.status; outcome = [string]$_.outcome; created = [string]$_.created; headline = [string](Get-VxProp $_.report 'headline' ''); statusText = (Get-VxAutoStatusText $_) } })
    $pm = $null
    try { $pm = Get-VxPresentMonStatus } catch { $pm = $null }
    return [ordered]@{
        families = @((Get-VxGameFamilyIds) | ForEach-Object { Get-VxGameFamilyDto $_ })
        levels = (Get-VxBoostLevels); groups = (Get-VxBoostGroups); goals = @((Get-VxTunerData).common.goals | ForEach-Object { [ordered]@{ id = [string]$_.id; label = [string]$_.label; desc = [string]$_.desc } })
        pending = @(Get-VxAutoPending); runs = $runs; presentMon = [ordered]@{ ready = [bool](($null -ne $pm) -and ($ctx.Simulate -or [bool]$pm.verified)); installed = [bool](Get-VxProp $pm 'installed' $false) }
        logo = [ordered]@{ maxBytes = (Get-VxGameLogoMaxBytes); types = @('png', 'jpg', 'gif', 'webp', 'bmp', 'ico'); minPx = 16; maxPx = 4096 }
        simulate = [bool]$ctx.Simulate
    }
}

function Invoke-VxGamesApi($Context, [string]$Method, [string]$Path) {
    if ($Method -eq 'GET' -and $Path -eq '/api/games/state') { Send-VxJson $Context 200 (Get-VxGamesStateDto); return $true }
    $m = [regex]::Match($Path, '^/api/games/auto/([0-9]{8}-[0-9]{6}-[0-9a-f]{4})$')
    if ($m.Success -and $Method -eq 'GET') {
        $r = Get-VxAutoRun $m.Groups[1].Value
        if ($null -eq $r) { Send-VxError $Context 404 'Lauf nicht gefunden.'; return $true }
        Send-VxJson $Context 200 (ConvertTo-VxAutoRunDto $r)
        return $true
    }
    return $false
}
