# VELOX - core/Assistant.ps1
# Presets & KI: "Frag VELOX" (questions about this PC), "Genauer erklären" (one tweak, explained for
# this PC) and "Problem-Doktor" (a problem in the user's words -> likely causes + step plan). One job
# type "assistant" { mode: chat|explain|doctor, provider, question|text, history, tweakId }.
# Every answer ends in ACTION CARDS the UI renders as one-click buttons: stage tweaks (validated exactly
# like KI-Optimierer plans), open a page (Gaming Lab, PC-Doktor, KI-Spiel-Tuner, Reinigung, ...), open a
# preset of the construction kit, or run a read-only check. Same providers, keys and privacy rules as
# the KI-Optimierer (only hardware data, tweak states, local findings and optional health data are
# sent). Without a provider - or when it fails - the local Smart-Analyse answers (offline). Docs:
# docs/ARCHITECTURE.md section 9a. Only function definitions.

function Get-VxAssistantModes { return @('chat', 'explain', 'doctor') }

# Pages an action may open (route ids of the UI) with their German names.
function Get-VxAssistantPages {
    return [ordered]@{
        lab = 'Gaming Lab'; doctor = 'PC-Doktor'; tuner = 'KI-Spiel-Tuner'; cleanup = 'Reinigung'; detweak = 'Fremd-Tweaks'
        bios = 'BIOS-Optimierer'; games = 'Spiele'; presets = 'Presets'; backups = 'Sicherungen'; apps = 'Apps'
        tweaks = 'Tweaks'; advisor = 'KI-Optimierer'; settings = 'Einstellungen'
    }
}

# Read-only checks an action may start (the UI runs them; nothing changes on the PC).
function Get-VxAssistantChecks {
    return [ordered]@{
        scan = 'System neu einlesen'; detweak = 'Nach Fremd-Tweaks suchen'; cleanup = 'Speicherplatz messen'; bios = 'BIOS-Check'
        doctor = 'PC-Doktor-Check'; 'lab-net' = 'Netz-Check'; 'lab-bench' = 'FPS-Benchmark'; 'lab-monitor' = 'Live-Monitor'
    }
}

function Get-VxAssistantSchema {
    $str = [ordered]@{ type = 'string' }
    return [ordered]@{
        type = 'object'
        properties = [ordered]@{
            answer = $str
            verdict = [ordered]@{ type = 'string'; enum = @('empfohlen', 'neutral', 'eher-nicht', 'passt-nicht', 'keins') }
            causes = [ordered]@{ type = 'array'; items = [ordered]@{ type = 'object'
                    properties = [ordered]@{ title = $str; detail = $str; likelihood = [ordered]@{ type = 'string'; enum = @('hoch', 'mittel', 'gering') } }
                    required = @('title', 'detail', 'likelihood'); additionalProperties = $false } }
            steps = [ordered]@{ type = 'array'; items = [ordered]@{ type = 'object'
                    properties = [ordered]@{ title = $str; detail = $str }; required = @('title', 'detail'); additionalProperties = $false } }
            actions = [ordered]@{ type = 'array'; items = [ordered]@{ type = 'object'
                    properties = [ordered]@{
                        kind = [ordered]@{ type = 'string'; enum = @('tweaks', 'page', 'preset', 'check') }
                        ids = [ordered]@{ type = 'array'; items = $str }
                        target = $str; label = $str; reason = $str
                    }
                    required = @('kind', 'ids', 'target', 'label', 'reason'); additionalProperties = $false } }
        }
        required = @('answer', 'verdict', 'causes', 'steps', 'actions')
        additionalProperties = $false
    }
}

function Get-VxAssistantRulesText([string]$Mode) {
    $pages = ((Get-VxAssistantPages).GetEnumerator() | ForEach-Object { '{0} ({1})' -f $_.Key, $_.Value }) -join ', '
    $checks = ((Get-VxAssistantChecks).GetEnumerator() | ForEach-Object { '{0} ({1})' -f $_.Key, $_.Value }) -join ', '
    $task = switch ($Mode) {
        'explain' { 'MODE explain: explain the ONE tweak given in "tweak" for THIS PC: what it changes, whether it helps here and why (name the relevant hardware), the trade-off, and what happens if the user resets it. Set verdict to empfohlen, neutral, eher-nicht or passt-nicht. causes and steps stay empty. actions: at most 2 (e.g. stage this tweak when it is recommended and not active, or a page that measures its effect).' }
        'doctor' { 'MODE doctor: the user describes a problem. Fill causes (1 to 4 likely causes, most likely first, likelihood hoch|mittel|gering, each grounded in the PC data or clearly marked as a guess) and steps (2 to 6 steps, easiest and safest first; each title is an imperative German sentence). The answer is a 1-3 sentence diagnosis. verdict = keins. actions: 1 to 4 one-click actions for the steps VELOX can do itself.' }
        default { 'MODE chat: answer the question about this PC. verdict = keins, causes and steps stay empty. actions: 1 to 4 concrete next steps.' }
    }
    return (@'
You are "Frag VELOX", the assistant inside VELOX, a Windows 10/11 tweaking tool for gamers. You receive the user's PC as data (hardware profile without any names, which VELOX tweaks are active, the findings of VELOX's own local analysis, optional health and benchmark data) and a question.

Rules:
- Answer in simple German, addressing the user as "du". Short: 2 to 8 sentences, or a few lines starting with "- ". No markdown headings, no tables, no code blocks, no emojis.
- Ground every statement in the PC data. If the data does not show something, say so plainly ("Das sehe ich in deinen Daten nicht"). Never promise FPS numbers or percentages.
- Every answer ends in concrete actions (field "actions"), never only text. Action kinds:
  tweaks: ids = 1 to 12 tweak ids from the catalog digest that fit THIS PC and are not active; target = ""; reason = one sentence.
  page: target = one of {PAGES}; ids = [].
  preset: target = a preset key "base" or "base+addon+addon" built from the preset list (bases: safe, gaming, competitive, laptop; add-ons: privacy, streaming, fivem, polish, clean); ids = [].
  check: target = one of {CHECKS}; ids = []. Checks only read, they change nothing.
  label = short German button text (max 40 characters), reason = one German sentence why.
- When the question is about one specific game, always add a page action with target "tuner" and the label "Mit dem KI-Spiel-Tuner einrichten".
- Measuring beats guessing: for FPS or stutter questions offer check lab-bench, for ping/lag check lab-net, for crashes/bluescreens check doctor, for RAM speed / XMP / EXPO / Resizable BAR page bios.
- Tweak rules (same as the VELOX optimizer): only ids that appear in the digest, copied exactly; prefer risk "safe"; NEVER risky tweaks; never tweaks whose status is applied or na; on laptops never "laptop-bad"; vendor-tagged tweaks only for matching hardware; on an HDD system disk no "ssd" tweaks; with less than 16 GB RAM do not disable memory compression or paging; AMD Ryzen X3D CPUs with two chiplets (7900X3D, 7950X3D, 9900X3D, 9950X3D) need the "Balanced" power plan and core parking: never power plan or core parking tweaks there; situational tweaks only when the user describes that problem.
- Never tell the user to switch off security features (Defender, firewall, VBS/HVCI for anti-cheat games, UAC).
- {TASK}
- Answer only with the JSON object of the output schema: {"answer": "...", "verdict": "...", "causes": [...], "steps": [...], "actions": [{"kind": "...", "ids": [...], "target": "...", "label": "...", "reason": "..."}]}
'@).Replace('{PAGES}', $pages).Replace('{CHECKS}', $checks).Replace('{TASK}', $task)
}

# KI goal that fits a question (for the compact candidate list and the local answer).
function Get-VxAssistantGoal([string]$Text, $VxProfile) {
    $t = ([string]$Text).ToLowerInvariant()
    if ($t -match 'fivem|gta|five m') { return 'fivem' }
    if ($t -match 'stream|obs|twitch') { return 'streaming' }
    if ($t -match 'akku|batterie|laufzeit') { return 'laptop' }
    if ($t -match 'datenschutz|telemetrie|privacy|tracking|spionage') { return 'privacy' }
    if ($t -match 'ping|input|latenz|maus|esport|shooter|cs2|valorant') { return 'competitive' }
    if (Test-VxIsLaptop $VxProfile) { return 'laptop' }
    return 'gaming'
}

# Name of the game a question is about, or $null (catalog games, boosted games, common titles).
function Get-VxAssistantGame([string]$Text) {
    $t = ' ' + ([string]$Text).ToLowerInvariant() + ' '
    $known = [ordered]@{
        'fivem' = 'FiveM'; 'gta' = 'GTA V'; 'valorant' = 'Valorant'; 'cs2' = 'Counter-Strike 2'; 'counter-strike' = 'Counter-Strike 2'; 'fortnite' = 'Fortnite'
        'apex' = 'Apex Legends'; 'warzone' = 'Call of Duty: Warzone'; 'call of duty' = 'Call of Duty'; 'minecraft' = 'Minecraft'; 'rust' = 'Rust'
        'pubg' = 'PUBG'; 'overwatch' = 'Overwatch 2'; 'league of legends' = 'League of Legends'; 'dota' = 'Dota 2'; 'rocket league' = 'Rocket League'
        'rainbow six' = 'Rainbow Six Siege'; 'r6' = 'Rainbow Six Siege'; 'cyberpunk' = 'Cyberpunk 2077'; 'elden ring' = 'Elden Ring'; 'battlefield' = 'Battlefield'
        'roblox' = 'Roblox'; 'the finals' = 'The Finals'; 'marvel rivals' = 'Marvel Rivals'; 'tarkov' = 'Escape from Tarkov'; 'arc raiders' = 'ARC Raiders'
    }
    foreach ($k in $known.Keys) { if ($t -match ('[^a-z0-9]' + [regex]::Escape($k) + '[^a-z0-9]')) { return $known[$k] } }
    foreach ($g in @($global:VxCtx.Settings.games)) {
        $n = [string](Get-VxProp $g 'name' '')
        if ($n.Length -ge 4 -and $t.Contains($n.ToLowerInvariant())) { return $n }
    }
    return $null
}

# What the KI gets about this PC: no user, computer or adapter names (Get-VxClaudeProfile), no files.
# Optional extras from other areas, when their core file provides them:
#   Get-VxHealthDigest  (PC-Doktor)  -> a small ordered hashtable of health facts, no names/serials
#   Get-VxLabRunList    (Gaming Lab) -> the last benchmark runs (game, Ø FPS, 1 % / 0,1 % Low, Ruckler)
function Get-VxAssistantContext($VxProfile) {
    $ctx = $global:VxCtx
    $st = $ctx.State.statuses
    $applied = @(); $custom = @()
    foreach ($id in @($st.Keys | Sort-Object)) {
        $s = [string]$st[$id]
        if ($s -eq 'applied') { $applied += $id } elseif ($s -eq 'custom' -or $s -eq 'partial') { $custom += $id }
    }
    $findings = @(@(Get-VxFindings $VxProfile (Get-VxAssistantGoal '' $VxProfile)) | Where-Object { $_.severity -ne 'good' } | ForEach-Object { [ordered]@{ severity = $_.severity; title = $_.title; detail = $_.detail } })
    $c = [ordered]@{
        profile = (Get-VxClaudeProfile $VxProfile)
        tweaks = [ordered]@{ note = 'applied = active VELOX tweaks; changedByOtherTools = values another tool changed; every other catalog tweak is at the Windows default'; applied = $applied; changedByOtherTools = $custom }
        findings = $findings
        foreignTweaks = $ctx.State.foreignCount
    }
    $games = @(@($ctx.Settings.games) | ForEach-Object { [string](Get-VxProp $_ 'name' '') } | Where-Object { $_ } | Select-Object -First 12)
    if ($games.Count -gt 0) { $c.boostedGames = $games }
    if (Get-Command -Name 'Get-VxHealthDigest' -CommandType Function -ErrorAction SilentlyContinue) {
        try { $h = Get-VxHealthDigest; if ($null -ne $h) { $c.health = $h } } catch { Write-VxFileLog 'warn' ('Gesundheitsdaten für die KI: ' + $_.Exception.Message) }
    }
    if (Get-Command -Name 'Get-VxLabRunList' -CommandType Function -ErrorAction SilentlyContinue) {
        try {
            $runs = @(Get-VxLabRunList -Max 3 | ForEach-Object {
                    $s = Get-VxProp $_ 'stats'
                    [ordered]@{ game = [string](Get-VxProp (Get-VxProp $_ 'game') 'name' ''); label = [string](Get-VxProp $_ 'label' ''); created = [string](Get-VxProp $_ 'created' '')
                        avgFps = Get-VxProp $s 'avgFps'; low1 = Get-VxProp $s 'low1'; low01 = Get-VxProp $s 'low01'; stutters = Get-VxProp $s 'stutters' }
                })
            if ($runs.Count -gt 0) { $c.benchmarks = $runs }
        } catch { $null = $_ }
    }
    return $c
}

# Plain-text "what was sent" for the UI (one line per kind of data).
function Get-VxAssistantSent($Context) {
    $sent = @('Hardware (ohne Namen)', ('Tweak-Status ({0} aktiv)' -f @($Context.tweaks.applied).Count), ('{0} Befunde der Smart-Analyse' -f @($Context.findings).Count))
    if ($Context.Contains('health')) { $sent += 'Gesundheitsdaten (PC-Doktor)' }
    if ($Context.Contains('benchmarks')) { $sent += 'letzte FPS-Messungen' }
    return $sent
}

function New-VxAssistantAction([string]$Kind, [string]$Label, [string]$Reason, [string[]]$Ids = @(), [string]$Target = '') {
    $a = [ordered]@{ kind = $Kind; label = $Label; reason = $Reason }
    if ($Kind -eq 'tweaks') { $a.ids = @($Ids) } else { $a.target = $Target }
    return $a
}

# Validates the actions of an answer. tweaks: exactly the KI-Optimierer rules (Select-VxClaudePlan:
# known, toggle, never risky, laptop, X3D, applicable, no conflicts) and nothing already active.
# page / check: only known targets; preset: a valid key (normalised). Returns @{ actions; dropped }.
function Select-VxAssistantActions($Items, $VxProfile, [string]$Text, [string]$Mode) {
    $out = New-Object System.Collections.ArrayList
    $dropped = New-Object System.Collections.Generic.List[string]
    $pages = Get-VxAssistantPages
    $checks = Get-VxAssistantChecks
    $seen = @{}
    $claimedIds = @{}
    foreach ($a in @($Items)) {
        if ($null -eq $a -or $out.Count -ge 5) { continue }
        $kind = [string](Get-VxProp $a 'kind' '')
        $label = ([string](Get-VxProp $a 'label' '')).Trim()
        $reason = ([string](Get-VxProp $a 'reason' '')).Trim()
        if ($label.Length -gt 48) { $label = $label.Substring(0, 45).TrimEnd() + ' …' }
        if ($reason.Length -gt 300) { $reason = $reason.Substring(0, 297).TrimEnd() + ' …' }
        $target = ([string](Get-VxProp $a 'target' '')).Trim().ToLowerInvariant()
        switch ($kind) {
            'tweaks' {
                $raw = @(@(Get-VxProp $a 'ids' @()) | ForEach-Object { [string]$_ } | Where-Object { $_ -and -not $claimedIds.ContainsKey($_) } | Select-Object -First 15)
                $sel = Select-VxClaudePlan @($raw | ForEach-Object { [ordered]@{ id = $_; reason = $reason } }) $false $VxProfile
                foreach ($d in $sel.dropped) { $dropped.Add($d) }
                $ids = @()
                foreach ($p in @($sel.plan)) {
                    if ([string]$global:VxCtx.State.statuses[$p.id] -eq 'applied') { $dropped.Add("$($p.id) (schon aktiv)"); continue }
                    $ids += [string]$p.id
                }
                if ($ids.Count -eq 0) { continue }
                foreach ($i in $ids) { $claimedIds[$i] = $true }
                if (-not $label) { $label = $(if ($ids.Count -eq 1) { 'Tweak vormerken' } else { ('{0} Tweaks vormerken' -f $ids.Count) }) }
                [void]$out.Add((New-VxAssistantAction 'tweaks' $label $reason $ids))
            }
            'page' {
                if (-not $pages.Contains($target)) { $dropped.Add("Seite '$target' (unbekannt)"); continue }
                if ($seen.ContainsKey('page|' + $target)) { continue }
                $seen['page|' + $target] = $true
                if (-not $label) { $label = $pages[$target] + ' öffnen' }
                $act = New-VxAssistantAction 'page' $label $reason @() $target
                if ($target -eq 'tuner') { $g = Get-VxAssistantGame $Text; if ($g) { $act.game = $g } }
                [void]$out.Add($act)
            }
            'check' {
                if (-not $checks.Contains($target)) { $dropped.Add("Check '$target' (unbekannt)"); continue }
                if ($seen.ContainsKey('check|' + $target)) { continue }
                $seen['check|' + $target] = $true
                if (-not $label) { $label = $checks[$target] + ' starten' }
                [void]$out.Add((New-VxAssistantAction 'check' $label $reason @() $target))
            }
            'preset' {
                $k = ConvertTo-VxPresetKey $target
                if ($null -eq $k) { $dropped.Add("Preset '$target' (unbekannt)"); continue }
                if ($seen.ContainsKey('preset|' + $k.key)) { continue }
                $seen['preset|' + $k.key] = $true
                if (-not $label) { $label = 'Preset ansehen' }
                $act = New-VxAssistantAction 'preset' $label $reason @() $k.key
                $act.name = Get-VxPresetName $k.key
                [void]$out.Add($act)
            }
            default { if ($kind) { $dropped.Add("Aktion '$kind' (unbekannt)") } }
        }
    }
    # a question about one game always offers the KI-Spiel-Tuner
    $game = Get-VxAssistantGame $Text
    if ($game -and $Mode -ne 'explain' -and -not $seen.ContainsKey('page|tuner')) {
        $act = New-VxAssistantAction 'page' 'Mit dem KI-Spiel-Tuner einrichten' ('Der KI-Spiel-Tuner stellt {0} gezielt für deinen PC ein und misst das Ergebnis.' -f $game) @() 'tuner'
        $act.game = $game
        [void]$out.Add($act)
    }
    return @{ actions = $out.ToArray(); dropped = $dropped.ToArray() }
}

# Normalises a provider's answer to the assistant result.
function Complete-VxAssistantResult($Parsed, [string]$Mode, [string]$Text, $VxProfile) {
    $answer = ([string](Get-VxProp $Parsed 'answer' '')).Trim()
    if (-not $answer) { throw 'Die KI hat keine Antwort geschrieben. Versuch es noch einmal.' }
    if ($answer.Length -gt 4000) { $answer = $answer.Substring(0, 3997) + ' …' }
    $verdict = [string](Get-VxProp $Parsed 'verdict' 'keins')
    if (@('empfohlen', 'neutral', 'eher-nicht', 'passt-nicht', 'keins') -notcontains $verdict) { $verdict = 'keins' }
    if ($Mode -ne 'explain') { $verdict = 'keins' }
    $causes = @()
    foreach ($c in @(Get-VxProp $Parsed 'causes' @())) {
        $t = ([string](Get-VxProp $c 'title' '')).Trim()
        if (-not $t -or $causes.Count -ge 5) { continue }
        $l = [string](Get-VxProp $c 'likelihood' 'mittel'); if (@('hoch', 'mittel', 'gering') -notcontains $l) { $l = 'mittel' }
        $causes += [ordered]@{ title = $t; detail = ([string](Get-VxProp $c 'detail' '')).Trim(); likelihood = $l }
    }
    $steps = @()
    foreach ($s in @(Get-VxProp $Parsed 'steps' @())) {
        $t = ([string](Get-VxProp $s 'title' '')).Trim()
        if (-not $t -or $steps.Count -ge 8) { continue }
        $steps += [ordered]@{ title = $t; detail = ([string](Get-VxProp $s 'detail' '')).Trim() }
    }
    $sel = Select-VxAssistantActions (Get-VxProp $Parsed 'actions' @()) $VxProfile $Text $Mode
    foreach ($d in $sel.dropped) { Write-VxLog 'warn' ('Vorschlag verworfen: ' + $d) }
    return [ordered]@{ answer = $answer; verdict = $verdict; causes = $causes; steps = $steps; actions = $sel.actions; dropped = $sel.dropped }
}

# ------------------------------------------------------------------ local answers (offline)

# Tweaks the local Smart-Analyse recommends for a question, not active yet, best first.
function Get-VxAssistantLocalTweaks([string]$Text, $VxProfile, [int]$Max = 8) {
    $goal = Get-VxAssistantGoal $Text $VxProfile
    $tags = @(Get-VxTextTags $Text)
    $rec = @(Get-VxRecommended $goal $VxProfile $tags @(Get-VxFindings $VxProfile $goal -All))
    $pick = @($rec | Where-Object { -not $_.applied })
    if ($tags.Count -gt 0) {
        $hit = @($pick | Where-Object { @(@($_.tweak.tags) | Where-Object { $tags -contains [string]$_ }).Count -gt 0 })
        if ($hit.Count -gt 0) { $pick = $hit }
    }
    return @($pick | Select-Object -First $Max | ForEach-Object { [string]$_.id })
}

# Intents of a question -> local actions (pages / checks / presets), in a sensible order.
function Get-VxAssistantIntents([string]$Text) {
    $t = ([string]$Text).ToLowerInvariant()
    $list = New-Object System.Collections.ArrayList
    if ($t -match 'xmp|expo|d\.o\.c\.p|ram-takt|ramtakt|arbeitsspeicher.*(takt|mhz|langsam)|resizable|rebar|bios') { [void]$list.Add(@{ kind = 'page'; target = 'bios'; label = 'BIOS-Optimierer öffnen'; reason = 'Dort steht, was du im BIOS für deinen PC einstellen solltest – mit den Schritten für dein Mainboard.' }) }
    if ($t -match 'ruckel|ruckl|stutter|fps|frames|lag|hänger|haenger|mikroruckler') { [void]$list.Add(@{ kind = 'check'; target = 'lab-bench'; label = 'FPS messen'; reason = 'Ein Benchmark zeigt, ob es Ruckler gibt und ob eine Änderung wirklich hilft – vorher und nachher.' }) }
    if ($t -match 'ping|netz|wlan|wifi|lan\b|internet|paketverlust|packet|verbindung') { [void]$list.Add(@{ kind = 'check'; target = 'lab-net'; label = 'Netz-Check starten'; reason = 'Misst Ping, Schwankung und Paketverlust deiner Verbindung.' }) }
    if ($t -match 'abst[uü]rz|st[uü]rzt|bluescreen|crash|freez|friert|neustart von selbst|whea') { [void]$list.Add(@{ kind = 'check'; target = 'doctor'; label = 'PC-Doktor-Check'; reason = 'Der PC-Doktor liest Bluescreens, Absturzberichte und Hardware-Fehler aus – nur lesend.' }) }
    if ($t -match 'platz|speicher voll|festplatte voll|ssd voll|aufr[aä]um|cache|müll|muell') { [void]$list.Add(@{ kind = 'check'; target = 'cleanup'; label = 'Speicherplatz messen'; reason = 'Die Reinigung misst, wie viel Datenmüll bei dir liegt, bevor etwas gelöscht wird.' }) }
    if ($t -match 'anderes tool|andere tools|tweaker|fremd|vorher.*optimiert|optimizer') { [void]$list.Add(@{ kind = 'check'; target = 'detweak'; label = 'Nach Fremd-Tweaks suchen'; reason = 'Die Seite „Fremd-Tweaks“ findet, was andere Tools verstellt haben, und setzt es auf Wunsch zurück.' }) }
    if ($t -match 'stream|obs|twitch|aufnahme|aufnehmen') { [void]$list.Add(@{ kind = 'preset'; target = 'gaming+streaming'; label = 'Preset mit Streamer-Modus'; reason = 'Gaming Max mit Streamer-Modus: Aufnahme und Overlays bleiben an.' }) }
    if ($t -match 'akku|batterie|laufzeit') { [void]$list.Add(@{ kind = 'preset'; target = 'laptop'; label = 'Preset „Laptop & Akku“'; reason = 'Weniger Hintergrund-Aktivität und kein Turbo im Akkubetrieb.' }) }
    if ($t -match 'datenschutz|telemetrie|tracking|spionage|privacy') { [void]$list.Add(@{ kind = 'preset'; target = 'safe+privacy'; label = 'Preset mit Datenschutz'; reason = 'Sicherer Boost plus das Datenschutz-Modul.' }) }
    return $list.ToArray()
}

function Get-VxAssistantOffline([string]$Mode, [string]$Text, [string]$TweakId, $VxProfile) {
    $actions = New-Object System.Collections.ArrayList
    $lines = New-Object System.Collections.Generic.List[string]
    $causes = @(); $steps = @(); $verdict = 'keins'
    $goal = Get-VxAssistantGoal $Text $VxProfile
    $findings = @(@(Get-VxFindings $VxProfile $goal) | Where-Object { $_.severity -ne 'good' })
    if ($Mode -eq 'explain') {
        $t = Get-VxTweak $TweakId
        $st = [string]$global:VxCtx.State.statuses[$TweakId]
        $w = Test-VxWhen $t $VxProfile $false
        $tags = @(@($t.tags) | ForEach-Object { [string]$_ })
        $hw = Get-VxHardwareNote $t $VxProfile
        $lines.Add(([string]$t.desc).Trim())
        $info = [string](Get-VxProp $t 'info' '')
        if ($info) { $lines.Add($info.Trim()) }
        $why = ''
        if (-not $w.ok -or $st -eq 'na') { $verdict = 'passt-nicht'; $why = 'Bei dir passt das nicht: ' + $(if ($w.reason) { $w.reason } else { 'diese Einstellung gibt es auf deinem PC nicht.' }) }
        elseif ($tags -contains 'laptop-bad' -and (Test-VxIsLaptop $VxProfile)) { $verdict = 'passt-nicht'; $why = 'Bei dir eher nicht: Das kostet auf Laptops Akku und macht sie wärmer.' }
        elseif ((Test-VxDualCcdX3d $VxProfile) -and (Test-VxX3dHostile $t)) { $verdict = 'passt-nicht'; $why = 'Bei dir nicht: Deine Ryzen-X3D-CPU mit zwei Chiplets braucht „Ausbalanciert“ und das Kern-Parken, sonst landen Spiele auf den falschen Kernen.' }
        elseif ([string]$t.risk -eq 'risky') { $verdict = 'eher-nicht'; $why = 'Eher nicht: Das ist riskant – ' + [string](Get-VxProp $t 'warning' '') }
        elseif ([bool](Get-VxProp $t 'situational' $false)) { $verdict = 'neutral'; $why = 'Nur sinnvoll, wenn du genau dieses Problem hast – sonst bringt es nichts.' }
        else {
            $rec = @(Get-VxRecommended $goal $VxProfile @() @() | ForEach-Object { [string]$_.id })
            if ($rec -contains $TweakId) { $verdict = 'empfohlen'; $why = 'Für deinen PC empfohlen' + $(if ($hw) { ' – ' + $hw } else { '' }) + '.' }
            else { $verdict = 'neutral'; $why = 'Kann man machen, ist für deinen PC aber kein Muss' + $(if ($hw) { ' (' + $hw + ')' } else { '' }) + '.' }
        }
        $lines.Add($why)
        $warn = [string](Get-VxProp $t 'warning' '')
        if ($warn -and [string]$t.risk -ne 'risky') { $lines.Add('Nachteil: ' + $warn) }
        if ($st -eq 'applied') { $lines.Add('Bei dir ist das schon aktiv. Du kannst es jederzeit wieder zurücksetzen – VELOX hat den alten Wert gesichert.') }
        if ($verdict -eq 'empfohlen' -and $st -ne 'applied') { [void]$actions.Add([ordered]@{ kind = 'tweaks'; ids = @($TweakId); target = ''; label = 'Diesen Tweak vormerken'; reason = 'Passt zu deinem PC.' }) }
        if ($tags -contains 'fps' -or $tags -contains 'stutter') { [void]$actions.Add([ordered]@{ kind = 'check'; ids = @(); target = 'lab-bench'; label = 'Vorher/Nachher messen'; reason = 'Mit dem FPS-Benchmark siehst du, ob es bei dir wirklich etwas bringt.' }) }
    } else {
        foreach ($i in @(Get-VxAssistantIntents $Text)) { [void]$actions.Add([ordered]@{ kind = $i.kind; ids = @(); target = $i.target; label = $i.label; reason = $i.reason }) }
        $tagsQ = @(Get-VxTextTags $Text)
        $words = @($tagsQ | ForEach-Object { Get-VxTagWord $_ } | Select-Object -Unique)
        # tweaks only when the question is about something tweaks can change (or nothing else fits)
        $ids = @()
        if ($tagsQ.Count -gt 0 -or $actions.Count -eq 0) { $ids = @(Get-VxAssistantLocalTweaks $Text $VxProfile 8) }
        # findings that match the topic of the question
        $q = ([string]$Text).ToLowerInvariant()
        $topics = @($tagsQ)
        if ($q -match 'abst[uü]rz|st[uü]rzt|bluescreen|crash|freez|friert|whea') { $topics += 'crash' }
        if ($q -match 'xmp|expo|ram|arbeitsspeicher') { $topics += 'ram' }
        if ($q -match 'platz|speicher voll|festplatte|ssd|aufr[aä]um') { $topics += 'storage' }
        $map = @{ 'refresh-rate' = 'fps stutter'; 'xmp' = 'fps stutter ram'; 'vbs' = 'fps'; 'power-plan' = 'fps stutter latency input'; 'game-mode' = 'fps stutter'
            'hags' = 'fps latency'; 'game-dvr' = 'fps stutter'; 'disk-space' = 'storage crash'; 'temp-files' = 'storage'; 'uptime' = 'stutter crash'
            'startup' = 'boot quality-of-life'; 'foreign' = 'stutter crash fps'; 'ssd' = 'storage boot' }
        $rel = @($findings | Where-Object { $m = [string]$map[[string]$_.id]; @($topics | Where-Object { $m -split ' ' -contains $_ }).Count -gt 0 })
        if ($topics.Count -eq 0 -and $Mode -ne 'doctor') { $rel = @($findings | Where-Object { @('bad', 'warn') -contains $_.severity }) }
        if ($Mode -eq 'doctor') {
            $lines.Add('Das sagt die lokale Smart-Analyse zu deinem Problem:')
            foreach ($f in @($rel | Select-Object -First 3)) {
                $causes += [ordered]@{ title = $f.title; detail = $f.detail; likelihood = $(if ($f.severity -eq 'bad') { 'hoch' } else { 'mittel' }) }
            }
            if ($q -match 'abst[uü]rz|st[uü]rzt|bluescreen|crash|freez|friert|whea') { $causes += [ordered]@{ title = 'Instabile Hardware-Einstellung oder Treiber'; detail = 'Abstürze kommen oft von zu scharfem RAM-Takt (XMP/EXPO), Übertaktung oder einem fehlerhaften Treiber. Der PC-Doktor liest die genauen Fehlercodes aus.'; likelihood = 'mittel' } }
            if ($q -match 'ruckel|ruckl|stutter|fps|lag|hänger') { $causes += [ordered]@{ title = 'Hintergrund-Last und Windows-Bremsen'; detail = 'Aufnahme im Hintergrund, Stromspar-Funktionen und Hintergrund-Apps können Ruckler verursachen. Passende Tweaks stehen unten.'; likelihood = $(if ($ids.Count -gt 0) { 'mittel' } else { 'gering' }) } }
            if ($q -match 'ping|wlan|lan\b|internet|lag') { $causes += [ordered]@{ title = 'Verbindung oder Netzwerkkarte'; detail = 'WLAN, Energiesparen der Netzwerkkarte oder eine ausgelastete Leitung erhöhen den Ping. Der Netz-Check zeigt, woran es liegt.'; likelihood = 'mittel' } }
            if ($causes.Count -eq 0) { $causes += [ordered]@{ title = 'Ohne KI nicht genau zu sagen'; detail = 'Die lokale Analyse findet zu deiner Beschreibung nichts Eindeutiges. Mit einer KI (z. B. Claude Code oder Groq) bekommst du eine genauere Diagnose.'; likelihood = 'gering' } }
            $n = 0
            foreach ($a in @($actions)) { $n++; $steps += [ordered]@{ title = [string]$a.label; detail = [string]$a.reason } }
            if ($ids.Count -gt 0) { $steps += [ordered]@{ title = ('{0} passende Tweaks anwenden' -f $ids.Count); detail = 'VELOX sichert vorher alles – du kannst jede Änderung zurückholen.' } }
            $steps += [ordered]@{ title = 'Danach neu testen'; detail = 'Starte das Spiel oder die Situation noch einmal und schau, ob das Problem weg ist.' }
        } else {
            $lines.Add('Das sagt die lokale Smart-Analyse zu deiner Frage (ohne KI, offline):')
            foreach ($f in @($rel | Select-Object -First 3)) { $lines.Add('- ' + $f.title + ': ' + $f.detail) }
            if ($rel.Count -eq 0) { $lines.Add('- Bei deinem PC fällt der lokalen Analyse dazu nichts Besonderes auf.') }
            if ($words.Count -gt 0 -and $ids.Count -gt 0) { $lines.Add(('Passend zu „{0}“ gibt es bei dir {1} Tweaks, die noch nicht aktiv sind.' -f ($words -join ', '), $ids.Count)) }
            elseif ($ids.Count -gt 0) { $lines.Add(('Für deinen PC empfiehlt VELOX noch {0} Tweaks.' -f $ids.Count)) }
            $lines.Add('Für eine richtige Antwort auf deine Frage wähl oben eine KI (Claude Code, Claude oder Groq).')
        }
        if ($ids.Count -gt 0) { [void]$actions.Add([ordered]@{ kind = 'tweaks'; ids = $ids; target = ''; label = ('{0} passende Tweaks vormerken' -f $ids.Count); reason = 'Von der Smart-Analyse für deinen PC ausgewählt.' }) }
    }
    $sel = Select-VxAssistantActions $actions.ToArray() $VxProfile $Text $Mode
    $answer = ($lines -join "`n")
    if ($Mode -eq 'doctor') { $answer = 'Ohne KI kann VELOX nur die lokale Smart-Analyse befragen. Das fällt bei dir auf – und das kannst du gleich tun:' }
    return [ordered]@{ answer = $answer; verdict = $verdict; causes = $causes; steps = $steps; actions = $sel.actions; dropped = $sel.dropped }
}

# ------------------------------------------------------------------ job

# assistant { mode, provider, question|text, history:[{role,text}], tweakId } -> { mode, provider, engine,
#   model, usage, offline, fallback, answer, verdict, causes, steps, actions, dropped, sent, tweakId }
function Invoke-VxAssistantJob($Params) {
    $mode = [string](Get-VxProp $Params 'mode' 'chat')
    if ((Get-VxAssistantModes) -notcontains $mode) { $mode = 'chat' }
    $provider = [string](Get-VxProp $Params 'provider' 'offline')
    if ((Get-VxAiProviderIds) -notcontains $provider) { throw ("Unbekannte KI '{0}'." -f $provider) }
    $text = ([string](Get-VxProp $Params 'question' (Get-VxProp $Params 'text' ''))).Trim()
    if ($text.Length -gt 1500) { $text = $text.Substring(0, 1500) }
    $tweakId = [string](Get-VxProp $Params 'tweakId' '')
    $tweak = $null
    if ($mode -eq 'explain') {
        $tweak = Get-VxTweak $tweakId
        if ($null -eq $tweak) { throw 'Diesen Tweak gibt es nicht (mehr) im Katalog.' }
        if (-not $text) { $text = [string]$tweak.name }
    } elseif (-not $text) { throw 'Schreib zuerst deine Frage.' }
    $history = @()
    foreach ($h in @(@(Get-VxProp $Params 'history' @()) | Select-Object -Last 8)) {
        $r = [string](Get-VxProp $h 'role' ''); $ht = ([string](Get-VxProp $h 'text' '')).Trim()
        if (@('user', 'assistant') -notcontains $r -or -not $ht) { continue }
        if ($ht.Length -gt 1200) { $ht = $ht.Substring(0, 1200) + ' …' }
        $history += [ordered]@{ role = $r; text = $ht }
    }
    if ($provider -eq 'claude-api' -and -not (Test-VxClaudeKey)) { throw 'Es ist noch kein Claude-API-Key hinterlegt. Trag ihn in den Einstellungen unter „KI“ ein.' }
    if ($provider -eq 'groq' -and -not (Test-VxGroqKey)) { throw 'Es ist noch kein Groq-API-Key hinterlegt. Trag ihn in den Einstellungen unter „KI“ ein – er ist kostenlos (console.groq.com/keys).' }
    $prof = Confirm-VxProfile
    Set-VxProgress 0.4 'Stelle die Daten deines PCs zusammen …'
    $context = Get-VxAssistantContext $prof
    $base = [ordered]@{ mode = $mode; provider = $provider; engine = $provider; model = $null; usage = $null; offline = ($provider -eq 'offline'); fallback = $null
        sent = (Get-VxAssistantSent $context); tweakId = $(if ($tweak) { $tweakId } else { $null }) }
    $res = $null
    if ($provider -ne 'offline') {
        Write-VxLog 'info' 'Nur Hardware-Daten, Tweak-Status und Befunde gehen an die KI – keine Namen, keine Dateien.'
        $payload = [ordered]@{ mode = $mode; question = $text; conversation = $history; pc = $context }
        $digest = ''; $compact = ''
        if ($mode -eq 'explain') {
            $w = Test-VxWhen $tweak $prof $false
            $payload.tweak = [ordered]@{ id = $tweak.id; name = $tweak.name; category = $tweak.category; desc = $tweak.desc; info = (Get-VxProp $tweak 'info' ''); warning = (Get-VxProp $tweak 'warning' '')
                risk = $tweak.risk; impact = (Get-VxProp $tweak 'impact' 1); tags = @($tweak.tags); needs = $tweak.needs; situational = [bool](Get-VxProp $tweak 'situational' $false)
                status = [string]$global:VxCtx.State.statuses[$tweakId]; fitsThisPc = [bool]$w.ok; notFitReason = $w.reason
                x3dHostile = (Test-VxX3dHostile $tweak); laptopBad = (@($tweak.tags) -contains 'laptop-bad') }
            $digest = 'Presets of VELOX (key | name | type | tagline):' + "`n" + (Get-VxPresetDigest)
            $compact = $digest
        } else {
            $digest = (Get-VxCatalogDigest) + "`n`nPresets of VELOX (key | name | type | tagline):`n" + (Get-VxPresetDigest)
            $compact = (Get-VxCompactDigest (Get-VxAssistantGoal $text $prof) $text $false $prof 6000) + "`n`nPresets (key | name | type | tagline):`n" + (Get-VxPresetDigest)
        }
        $user = "Here is my PC and my question.`n`n" + (ConvertTo-VxJson $payload)
        $max = 2600; if ($mode -eq 'doctor') { $max = 3200 } elseif ($mode -eq 'explain') { $max = 1600 }
        $name = Get-VxAiProviderName $provider
        try {
            $r = Invoke-VxAiStructured -Provider $provider -System (Get-VxAssistantRulesText $mode) -Digest $digest -Compact $compact -User $user -Schema (Get-VxAssistantSchema) -SchemaName 'velox_assistant' -MaxTokens $max -Effort 'medium'
            Set-VxProgress 0.94 ('Prüfe die Vorschläge von {0} …' -f $name)
            $res = Complete-VxAssistantResult $r.parsed $mode $text $prof
            $base.model = $r.model; $base.usage = $r.usage
            if ($provider -eq 'claude-api') { $base.engine = 'claude' }
            Write-VxLog 'ok' ('{0} hat geantwortet ({1} Aktionen).' -f $name, @($res.actions).Count)
        } catch {
            $msg = [string]$_.Exception.Message
            if ($msg -eq 'VX_CANCELLED') { throw }
            $msg = Remove-VxStackText $msg
            Write-VxLog 'warn' ('{0}: {1}' -f $name, $msg)
            Write-VxLog 'info' 'Antworte stattdessen mit der lokalen Smart-Analyse.'
            $base.fallback = [ordered]@{ provider = $provider; error = $msg }
            $base.offline = $true
            $base.engine = 'local'
            $res = $null
        }
    }
    if ($null -eq $res) {
        Set-VxProgress 0.8 'Die Smart-Analyse sucht eine Antwort …'
        $res = Get-VxAssistantOffline $mode $text $tweakId $prof
        $base.engine = 'local'
        if ($provider -eq 'offline') { Write-VxLog 'ok' 'Die Smart-Analyse hat geantwortet.' }
    }
    Set-VxProgress 1 'Fertig'
    foreach ($k in @($res.Keys)) { $base[$k] = $res[$k] }
    return $base
}
