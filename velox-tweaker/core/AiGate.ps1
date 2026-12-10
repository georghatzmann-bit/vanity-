# VELOX - core/AiGate.ps1
# Claude-Code-Freischaltung (VELOX 4.1, docs/ARCHITECTURE.md section 9b): what only works with Claude Code INSTALLED and LOGGED IN.
# Owner's wish: "Claude Code analysiert zuerst dein System und legt dann individuell die Methode, die BIOS-Ziele und die Tweaks fest -
# automatisch." So everything that is automatic or individual needs it; everything a person does by hand (single switches, packages,
# undo, clean-up, PC-Doktor, network, the BIOS-Plan with menu paths) stays free.
#
# The gate sits in the BACKEND (Invoke-VxJobBody asks Assert-VxClaudeCodeGate before the job starts), never only in the UI. A locked job
# is not half-run: it ends as an error whose job record carries gate = { needsClaudeCode:true, state, feature } (job DTO field "gate").
#   state: not-installed | not-logged-in | error
# The table below is the ONE place that says what is locked - to open or close a feature, change one entry.
#
#   Get-VxCcGateFeatures          the table (id, label, why, jobs, planSources, phases) - also sent to the UI inside ai-status
#   Get-VxCcGateFeatureOf         the feature that locks a job type + params, or $null (free)
#   Get-VxCcGateState             { ready, state, account, subscription, message } from the real Claude Code status (fresh each time)
#   Assert-VxClaudeCodeGate       throws the gate error for a locked job without Claude Code
# Only function definitions.

function Get-VxCcGateFeatures {
    $why = 'Claude Code analysiert zuerst deinen PC und plant dann individuell – deshalb gibt es das nur mit Claude Code.'
    return @(
        @{ id = 'bios'; label = 'BIOS-Automatik'
            why = 'Claude Code analysiert zuerst dein BIOS und deinen PC und legt dann die Methode fest, die zu deinem System passt. Ohne Claude Code gibt es den BIOS-Plan mit Menüpfaden.'
            jobs = @('bios-settings-apply', 'bios-settings-revert', 'bios-update-apply', 'bios-usb-prepare', 'bios-tool-open'); planSources = @(); phases = @() },
        @{ id = 'analyze'; label = 'KI-Analyse und KI-Vorschlag'
            why = $why
            jobs = @('ai-analyze', 'ai-analyze-apply', 'ai', 'claude'); planSources = @('ai'); phases = @() },
        @{ id = 'games-ki'; label = 'Spiele: KI optimieren'
            why = 'Claude Code recherchiert die besten Einstellungen für dein Spiel und deinen PC – deshalb gibt es das nur mit Claude Code.'
            jobs = @('game-auto'); planSources = @(); phases = @('plan', 'run', 'auto') },
        @{ id = 'tuner'; label = 'KI-Spiel-Tuner'
            why = 'Claude Code recherchiert die Einstellungen deines Spiels und plant sie für deinen PC – deshalb gibt es das nur mit Claude Code.'
            jobs = @('tuner-research', 'tuner-apply'); planSources = @(); phases = @() }
    )
}

# The feature that locks this job (or $null). plan-apply is locked by its plan's source, game-auto by its phase.
function Get-VxCcGateFeatureOf([string]$Type, $Params) {
    foreach ($f in @(Get-VxCcGateFeatures)) {
        if (@($f.jobs) -contains $Type) {
            if ($Type -eq 'game-auto') {
                $ph = [string](Get-VxProp $Params 'phase' 'plan')
                if (@($f.phases) -notcontains $ph) { continue }
            }
            return $f
        }
        if ($Type -eq 'plan-apply' -and @($f.planSources).Count -gt 0) {
            $src = [string](Get-VxProp (Get-VxProp $Params 'plan') 'source' '')
            if (@($f.planSources) -contains $src) { return $f }
        }
    }
    return $null
}

# German reason per state - the same words the UI shows.
function Get-VxCcGateText([string]$State, $Feature) {
    $label = [string]$Feature.label
    switch ($State) {
        'not-installed' { return ('„' + $label + '“ braucht Claude Code, und Claude Code ist auf diesem PC nicht installiert. Installier es in Einstellungen › KI – mit einem Klick – und melde dich an.') }
        'not-logged-in' { return ('„' + $label + '“ braucht Claude Code, und Claude Code ist nicht angemeldet. Melde dich in Einstellungen › KI an.') }
        default { return ('„' + $label + '“ braucht Claude Code, aber Claude Code antwortet gerade nicht richtig. Prüf es in Einstellungen › KI.') }
    }
}

# Claude Code as the gate sees it. $State.ready = installed AND logged in. Fresh read every time (a writing job must not run on a stale
# answer); -MaxAgeSec lets read-only callers reuse a young answer.
function Get-VxCcGateState([int]$MaxAgeSec = 0) {
    $ctx = $global:VxCtx
    if ($MaxAgeSec -gt 0 -and $ctx.ContainsKey('CcGateCache') -and $null -ne $ctx['CcGateCache']) {
        $c = $ctx['CcGateCache']
        if (([DateTime]::UtcNow - [DateTime]$c.at).TotalSeconds -lt $MaxAgeSec) { return $c.state }
    }
    $st = $null
    try { $st = Get-VxClaudeCodeStatus } catch { $st = $null }
    $state = 'error'
    $acct = $null; $sub = $null; $msg = ''
    if ($null -ne $st) {
        $msg = [string]$st.message
        $acct = $st.account; $sub = $st.subscription
        if ([bool]$st.ready) { $state = 'ready' }
        elseif (-not [bool]$st.installed) { $state = 'not-installed' }
        elseif ([string]$st.state -eq 'logged-out') { $state = 'not-logged-in' }
        else { $state = 'error' }
    }
    $r = [ordered]@{ ready = ($state -eq 'ready'); state = $state; account = $acct; subscription = $sub; message = $msg; checkedAt = (Get-VxNowIso) }
    try { $ctx['CcGateCache'] = @{ at = [DateTime]::UtcNow; state = $r } } catch { $null = $_ }
    return $r
}

# Throws "VX_NEEDS_CC|<state>|<feature id>|<German text>" for a locked job without Claude Code (Invoke-VxJobBody turns it into
# the job's error + gate fields). Free jobs return at once.
function Assert-VxClaudeCodeGate([string]$Type, $Params) {
    $f = Get-VxCcGateFeatureOf $Type $Params
    if ($null -eq $f) { return }
    $gs = Get-VxCcGateState
    if ($gs.ready) { return }
    throw ('VX_NEEDS_CC|' + $gs.state + '|' + [string]$f.id + '|' + (Get-VxCcGateText $gs.state $f))
}

# What the UI gets inside the ai-status result: the table (without code-only fields) and the state.
function Get-VxCcGateDto($Status = $null) {
    $feat = @(Get-VxCcGateFeatures | ForEach-Object { [ordered]@{ id = [string]$_.id; label = [string]$_.label; why = [string]$_.why; jobs = @($_.jobs); planSources = @($_.planSources); phases = @($_.phases) } })
    $ready = $false; $state = 'error'
    if ($null -ne $Status) {
        $ready = [bool]$Status.ready
        if ($ready) { $state = 'ready' } elseif (-not [bool]$Status.installed) { $state = 'not-installed' } elseif ([string]$Status.state -eq 'logged-out') { $state = 'not-logged-in' }
    }
    return [ordered]@{ ready = $ready; state = $state; account = $(if ($null -ne $Status) { $Status.account } else { $null }); features = $feat }
}
