# VELOX - core/TunerAi.ps1
# KI-Spiel-Tuner, KI part (docs/ARCHITECTURE.md section 7c): online research through the provider the
# user picked (Claude Code CLI with ONLY the web tools, Claude API with the server-side web search tool,
# Groq with browser search) or OFFLINE from the curated knowledge base in data/tuner. Whatever the AI
# answers is NEVER trusted: every change goes through ConvertTo-VxTunerPlan, which keeps only keys,
# values, Windows items and catalog tweaks the game's schema allows and shows everything else as a
# manual checklist item. Also the decision logic after a measurement. Only function definitions.
#
# Privacy: only hardware data, the game name, the goal and the values of the schema's keys leave the PC -
# never a user name, a path or a file.

# ================================================================== schema + prompt

function Get-VxTunerResearchSchema {
    $str = @{ type = 'string' }
    $srcArr = @{ type = 'array'; items = @{ type = 'string' } }
    return [ordered]@{
        type = 'object'; additionalProperties = $false
        required = @('summary', 'changes', 'windows', 'tweaks', 'manual', 'launch', 'sources')
        properties = [ordered]@{
            summary = $str
            changes = @{ type = 'array'; items = [ordered]@{ type = 'object'; additionalProperties = $false; required = @('key', 'to', 'why', 'effect', 'tradeoff', 'risk', 'sources')
                    properties = [ordered]@{ key = $str; to = $str; why = $str; effect = $str; tradeoff = $str; risk = @{ type = 'string'; enum = @('safe', 'low', 'medium') }; sources = $srcArr } } }
            windows = @{ type = 'array'; items = [ordered]@{ type = 'object'; additionalProperties = $false; required = @('id', 'why', 'effect', 'sources')
                    properties = [ordered]@{ id = @{ type = 'string'; enum = @('gpu', 'fso') }; why = $str; effect = $str; sources = $srcArr } } }
            tweaks = @{ type = 'array'; items = [ordered]@{ type = 'object'; additionalProperties = $false; required = @('id', 'why'); properties = [ordered]@{ id = $str; why = $str } } }
            manual = @{ type = 'array'; items = [ordered]@{ type = 'object'; additionalProperties = $false; required = @('text', 'why', 'sources'); properties = [ordered]@{ text = $str; why = $str; sources = $srcArr } } }
            launch = @{ type = 'array'; items = [ordered]@{ type = 'object'; additionalProperties = $false; required = @('text', 'why'); properties = [ordered]@{ text = $str; why = $str } } }
            sources = @{ type = 'array'; items = [ordered]@{ type = 'object'; additionalProperties = $false; required = @('url', 'title'); properties = [ordered]@{ url = $str; title = $str } } }
            # optional (VELOX 4, only when the input lists allowedBoostEffects): which Windows-side boost effects fit this game
            boost = @{ type = 'array'; items = [ordered]@{ type = 'object'; additionalProperties = $false; required = @('id', 'why'); properties = [ordered]@{ id = $str; why = $str } } }
        }
    }
}

function Get-VxTunerResearchRules {
    return @'
You are the research engine of "KI-Spiel-Tuner" in VELOX, a Windows PC tweaker for German gamers. Task: find the best settings for ONE game on THIS hardware and return them as one JSON object.
1. Use web search NOW: look for current, reliable guides for this game (official docs, NVIDIA/AMD guides, developer posts, well-measured benchmarks, established community guides). Prefer sources from the last two years and measured numbers. Open the best pages and read them.
2. You may ONLY propose changes to keys in "settings" (use the exact key text) with a value that is listed as allowed there ("allowed"). Never invent keys or values. Skip keys whose current value already fits.
3. "windows" may contain only ids from "allowedWindowItems". "tweaks" only ids from "allowedTweaks". "launch": only short launch options like "-high" that the game supports, each with a reason.
4. Everything the game only offers in its in-game menu or that is not in the key list goes into "manual" (one clear sentence what to click, why).
5. Every change: why (simple German, du-form, one or two sentences), effect (honest: a measured range from a source, or "kaum messbar" - never promise FPS), tradeoff (what gets worse), risk safe|low|medium, sources = the https URLs you really read. List all URLs you used in "sources" with their page title.
6. Goal "fps": most FPS, visuals may drop. "balanced": good compromise. "quality": as pretty as possible while the target FPS stays reachable. "esport": lowest latency and best visibility, competitive shooters only.
7. Stay on user-settings files the game writes itself. Never suggest game files, injectors, cheats, config hacks outside the key list or anything an anti-cheat could flag.
8. Write all texts in German. Reply with the JSON object only (it must match the given schema), no other text.
9. If the input has "allowedBoostEffects", "boost" may list ids from it (and nothing else) that really fit THIS game on THIS hardware, each with a one-sentence reason in German. Leave out effects that do not fit.
10. If the input has "gameBuild", the player runs that specific build (for example an older Fortnite season outside the Epic launcher): search for advice that fits THAT version, not only the current one, and say so in the summary.
'@
}

# What the AI gets about the game: hardware, goal, the keys it may touch with allowed values and the
# CURRENT value. No names, no paths, no files.
function New-VxTunerResearchPayload($S, $Schema) {
    $hw = $S.hardware
    $settings = New-Object System.Collections.ArrayList
    if ($null -ne $Schema) {
        foreach ($cfg in @($Schema.configs)) {
            if ($null -eq $cfg) { continue }
            $a = @($S.analysis.configs | Where-Object { [string]$_.id -eq [string]$cfg.id })[0]
            if ($null -eq $a -or -not $a.found) { continue }
            foreach ($k in @($cfg.keys)) {
                if (-not $a.values.Contains([string]$k.key)) { continue }
                $allowed = $null
                switch ([string]$k.type) {
                    'enum' { $allowed = @($k.values | ForEach-Object { ('{0} = {1}' -f $_.v, $_.label) }) }
                    'bool' { $allowed = @(([string](Get-VxProp $k 'boolStyle' 'true/false')).Split('/')) }
                    default { $allowed = ('{0} to {1}' -f $k.min, $k.max) }
                }
                [void]$settings.Add([ordered]@{ key = [string]$k.key; label = [string]$k.label; type = [string]$k.type; allowed = $allowed; current = [string]$a.values[[string]$k.key].value })
            }
        }
    }
    $tw = New-Object System.Collections.ArrayList
    foreach ($t in @($S.analysis.tweaks)) { if ([string]$t.risk -ne 'risky' -and [string]$t.status -ne 'applied') { [void]$tw.Add([ordered]@{ id = [string]$t.id; name = [string]$t.name }) } }
    $win = @()
    if ([string]$S.analysis.windows.exePath) {
        if (-not [bool]$S.analysis.windows.gpu) { $win += 'gpu' }
        if (-not [bool]$S.analysis.windows.fso) { $win += 'fso' }
    }
    $p = [ordered]@{
        date = (Get-Date).ToString('yyyy-MM-dd')
        game = [string]$S.game.fullName
        goal = [string]$S.goal; targetFps = [int]$S.targetFps
        hardware = [ordered]@{ cpu = [string]$hw.cpu; cores = $hw.cores; gpu = [string]$hw.gpu; gpuVramGB = $hw.vramGB; ramGB = $hw.ramGB; windows = [string]$hw.os; monitorHz = $hw.monitorHz; resolution = ('{0}x{1}' -f $hw.width, $hw.height); laptop = ([string]$hw.formFactor -eq 'laptop') }
        settings = $settings.ToArray()
        allowedWindowItems = $win
        allowedTweaks = $tw.ToArray()
    }
    # VELOX 4: which build of the game this is (an old Fortnite season needs old advice) - the version texts only, never a folder name or path
    $gi = Get-VxProp $S 'gameInfo'
    if ($null -ne $gi) { $p['gameBuild'] = [ordered]@{ engineFamily = [string](Get-VxProp $gi 'family' ''); engineVersion = [string](Get-VxProp $gi 'engine' ''); gameVersion = [string](Get-VxProp $gi 'version' ''); season = [string](Get-VxProp $gi 'season' ''); outsideStore = [bool](Get-VxProp $gi 'outsideStore' $false) } }
    if (@(Get-VxProp $S 'boostAllowed' @()).Count -gt 0) { $p['allowedBoostEffects'] = @(@($S.boostAllowed) | ForEach-Object { [ordered]@{ id = [string]$_.id; label = [string]$_.label } }) }
    return $p
}

# ================================================================== the plan filter (never trust the AI)

function Get-VxTunerCleanText($Text, [int]$Max = 320) {
    $t = [regex]::Replace([string]$Text, '[\x00-\x1F<>]', ' ')
    $t = ($t -replace '\s+', ' ').Trim()
    if ($t.Length -gt $Max) { $t = $t.Substring(0, $Max - 2).TrimEnd() + ' …' }
    return $t
}

# Normalises a source URL (https only, no credentials, no tracking) or returns ''.
function ConvertTo-VxTunerSourceUrl($Url) {
    $u = ([string]$Url).Trim()
    if ($u.Length -gt 300 -or $u -notmatch '^https://[A-Za-z0-9.\-]+(:[0-9]+)?(/[^\s<>"'']*)?$') { return '' }
    if ($u -match '^https://[^/]*@') { return '' }
    return $u
}

function Get-VxTunerUrlKey([string]$Url) { return ($Url.ToLowerInvariant().TrimEnd('/') -replace '#.*$', '') }

# Resolves URLs / source ids into source objects { title; url; kind; verified }.
# $Known: url key -> kb source; $Seen: url keys the AI really opened / got as search result.
function Resolve-VxTunerChangeSources($Urls, $Titles, $Known, $Seen, $FallbackIds, $Game) {
    $out = New-Object System.Collections.ArrayList
    $have = @{}
    foreach ($raw in @($Urls)) {
        $u = ConvertTo-VxTunerSourceUrl $raw
        if (-not $u) { continue }
        $k = Get-VxTunerUrlKey $u
        if ($have.ContainsKey($k) -or $out.Count -ge 4) { continue }
        $have[$k] = $true
        $kb = $Known[$k]
        if ($null -ne $kb) { [void]$out.Add([ordered]@{ title = [string]$kb.title; url = [string]$kb.url; kind = [string]$kb.kind; verified = $true }) }
        else {
            $title = [string]$Titles[$k]
            if (-not $title) { $title = ([uri]$u).Host }
            [void]$out.Add([ordered]@{ title = (Get-VxTunerCleanText $title 120); url = $u; kind = 'web'; verified = [bool]$Seen.ContainsKey($k) })
        }
    }
    if ($out.Count -eq 0) {
        $map = Get-VxTunerSources $Game
        foreach ($id in @($FallbackIds)) {
            $s = $map[[string]$id]
            if ($null -ne $s) { [void]$out.Add([ordered]@{ title = [string]$s.title; url = [string]$s.url; kind = [string]$s.kind; verified = $true }) }
        }
    }
    return $out.ToArray()
}

# parsed = the AI answer (or the knowledge base answer), web = @{ seen = hashtable of url keys }.
# Returns the plan: changes (what VELOX would write), manual, launch, rejected, sources.
function ConvertTo-VxTunerPlan($Sess, $Schema, $Parsed, [string]$Provider, [string]$Model, $Seen, [bool]$Offline) {
    $d = Get-VxTunerData
    $common = $d.common
    $known = @{}
    $titles = @{}
    if ($null -ne $Schema) { foreach ($s in @((Get-VxTunerSources $Schema).Values)) { $known[(Get-VxTunerUrlKey ([string]$s.url))] = $s } }
    foreach ($s in @($common.sources)) { $known[(Get-VxTunerUrlKey ([string]$s.url))] = $s }
    foreach ($s in @(Get-VxProp $Parsed 'sources' @())) {
        $u = ConvertTo-VxTunerSourceUrl (Get-VxProp $s 'url' '')
        if ($u) { $titles[(Get-VxTunerUrlKey $u)] = [string](Get-VxProp $s 'title' '') }
    }
    $changes = New-Object System.Collections.ArrayList
    $manual = New-Object System.Collections.ArrayList
    $rejected = New-Object System.Collections.ArrayList
    $launch = New-Object System.Collections.ArrayList
    $seenKeys = @{}
    $n = 0
    $already = 0
    $isFiles = ($null -ne $Schema -and [string]$Schema.mode -eq 'files')
    # ---- game settings
    foreach ($c in @(Get-VxProp $Parsed 'changes' @())) {
        if ($null -eq $c) { continue }
        $key = ([string](Get-VxProp $c 'key' '')).Trim()
        $to = ([string](Get-VxProp $c 'to' '')).Trim()
        if (-not $key) { continue }
        $cfgDef = $null; $kd = $null
        if ($isFiles) {
            foreach ($cfg in @($Schema.configs)) {
                $k = Get-VxTunerKeyDef $Schema ([string]$cfg.id) $key
                if ($null -ne $k) { $cfgDef = $cfg; $kd = $k; break }
            }
        }
        $safeKey = Get-VxTunerCleanText $key 80
        if ($null -eq $kd) {
            [void]$rejected.Add([ordered]@{ what = $safeKey; reason = 'Diese Einstellung ist für dieses Spiel nicht freigegeben – VELOX ändert sie nicht.' })
            $why = Get-VxTunerCleanText (Get-VxProp $c 'why' '') 200
            [void]$manual.Add([ordered]@{ id = ('m-ki-' + $manual.Count); text = ('Im Spiel selbst prüfen: „{0}“ auf „{1}“ stellen.' -f $safeKey, (Get-VxTunerCleanText $to 40)); why = $why
                    sources = @(Resolve-VxTunerChangeSources @(Get-VxProp $c 'sources' @()) $titles $known $Seen @() $Schema); origin = 'ki' })
            continue
        }
        $mk = [string]$kd.key
        if ($seenKeys.ContainsKey($mk)) { continue }
        $seenKeys[$mk] = $true
        $acfg = @($Sess.analysis.configs | Where-Object { [string]$_.id -eq [string]$cfgDef.id })[0]
        if ($null -eq $acfg -or -not $acfg.found -or -not $acfg.values.Contains($mk)) {
            [void]$rejected.Add([ordered]@{ what = [string]$kd.label; reason = 'Der Wert steht (noch) nicht in der Einstellungsdatei – starte das Spiel einmal und ändere eine Grafikoption.' })
            continue
        }
        $tv = Test-VxTunerValue $kd $to
        if (-not $tv.ok) {
            [void]$rejected.Add([ordered]@{ what = [string]$kd.label; reason = ('„{0}“ ist kein erlaubter Wert ({1}).' -f (Get-VxTunerCleanText $to 30), $tv.reason) })
            continue
        }
        $cur = [string]$acfg.values[$mk].value
        if (Test-VxTunerSameValue $kd $cur $tv.value) { $already++; continue }
        $why = Get-VxTunerCleanText (Get-VxProp $c 'why' '')
        if (-not $why) { $why = [string]$kd.effect }
        $eff = Get-VxTunerCleanText (Get-VxProp $c 'effect' '')
        if (-not $eff) { $eff = [string]$kd.effect }
        $trd = Get-VxTunerCleanText (Get-VxProp $c 'tradeoff' '')
        if (-not $trd) { $trd = [string]$kd.tradeoff }
        $risk = [string](Get-VxProp $c 'risk' 'safe')
        if (@('safe', 'low', 'medium') -notcontains $risk) { $risk = 'safe' }
        $src = @(Resolve-VxTunerChangeSources @(Get-VxProp $c 'sources' @()) $titles $known $Seen @($kd.sources) $Schema)
        [void]$changes.Add([ordered]@{
                id = ('c' + ($changes.Count + 1)); kind = 'file'; config = [string]$cfgDef.id; key = $mk; label = [string]$kd.label; group = [string]$kd.group
                from = $cur; to = [string]$tv.value; fromLabel = (Get-VxTunerValueLabel $kd $cur); toLabel = (Get-VxTunerValueLabel $kd $tv.value)
                why = $why; effect = $eff; tradeoff = $trd; risk = $risk; impact = [int]$kd.impact; suspect = [int]$kd.suspect
                lowersQuality = ((Get-VxTunerCostRank $kd $tv.value) -lt (Get-VxTunerCostRank $kd $cur)); sources = $src })
    }
    # ---- Windows level (per-app GPU preference, fullscreen optimisation) - needs the exe
    $exe = [string]$Sess.analysis.windows.exePath
    foreach ($w in @(Get-VxProp $Parsed 'windows' @())) {
        $id = [string](Get-VxProp $w 'id' '')
        $def = @($common.windows | Where-Object { [string]$_.id -eq $id })[0]
        if ($null -eq $def) { [void]$rejected.Add([ordered]@{ what = (Get-VxTunerCleanText $id 40); reason = 'Kein bekanntes Windows-Element.' }); continue }
        if (-not $exe) { [void]$rejected.Add([ordered]@{ what = [string]$def.label; reason = 'Der Pfad zur .exe des Spiels ist unbekannt – füge das Spiel auf der Seite „Spiele“ hinzu.' }); continue }
        if (($id -eq 'gpu' -and [bool]$Sess.analysis.windows.gpu) -or ($id -eq 'fso' -and [bool]$Sess.analysis.windows.fso)) { $already++; continue }
        if (@($changes | Where-Object { [string]$_.kind -eq $id }).Count -gt 0) { continue }
        $why = Get-VxTunerCleanText (Get-VxProp $w 'why' '')
        if (-not $why) { $why = [string]$def.why }
        $eff = Get-VxTunerCleanText (Get-VxProp $w 'effect' '')
        if (-not $eff) { $eff = [string]$def.effect }
        $fid = @($def.sources)
        [void]$changes.Add([ordered]@{ id = ('c' + ($changes.Count + 1)); kind = $id; config = ''; key = $id; label = [string]$def.label; group = 'Windows'; from = 'Standard'; to = 'angepasst'; fromLabel = 'Standard'; toLabel = 'angepasst'
                why = $why; effect = $eff; tradeoff = [string]$def.tradeoff; risk = [string]$def.risk; impact = 1; suspect = 0; lowersQuality = $false
                sources = @(Resolve-VxTunerChangeSources @(Get-VxProp $w 'sources' @()) $titles $known $Seen $fid $Schema) })
    }
    # ---- VELOX catalog tweaks: only safe ones, only the ones this game's schema lists (or the two basics)
    $okTweaks = @('gaming.gamedvr-off', 'gaming.gamemode-on')
    if ($null -ne $Schema) { $okTweaks = @($Schema.tweaks | ForEach-Object { [string]$_ }) }
    foreach ($tw in @(Get-VxProp $Parsed 'tweaks' @())) {
        $tid = [string](Get-VxProp $tw 'id' '')
        $t = $null
        if ($okTweaks -contains $tid) { $t = Get-VxTweak $tid }
        if ($null -eq $t -or [string]$t.risk -eq 'risky') { [void]$rejected.Add([ordered]@{ what = (Get-VxTunerCleanText $tid 60); reason = 'Kein erlaubter VELOX-Tweak für dieses Spiel.' }); continue }
        $st = [string]$global:VxCtx.State.statuses[$tid]
        if ($st -eq 'applied') { $already++; continue }
        if ($st -eq 'na') { [void]$rejected.Add([ordered]@{ what = [string]$t.name; reason = 'Passt nicht zu diesem PC.' }); continue }
        if (@($changes | Where-Object { [string]$_.key -eq $tid }).Count -gt 0) { continue }
        $why = Get-VxTunerCleanText (Get-VxProp $tw 'why' '')
        if (-not $why) { $why = [string](Get-VxProp $t 'desc' '') }
        [void]$changes.Add([ordered]@{ id = ('c' + ($changes.Count + 1)); kind = 'tweak'; config = ''; key = $tid; label = [string]$t.name; group = 'VELOX-Tweak'; from = 'aus'; to = 'an'; fromLabel = 'Aus'; toLabel = 'An'
                why = (Get-VxTunerCleanText $why 320); effect = (Get-VxTunerCleanText (Get-VxProp $t 'info' (Get-VxProp $t 'desc' '')) 320); tradeoff = $(if (([string](Get-VxProp $t 'warning' '')).Trim()) { Get-VxTunerCleanText (Get-VxProp $t 'warning' '') 320 } else { 'Keine Nachteile bekannt.' })
                risk = $(if ([string]$t.risk -eq 'safe') { 'safe' } else { 'low' }); impact = [int](Get-VxProp $t 'impact' 1); suspect = 0; lowersQuality = $false; sources = @() })
    }
    # ---- checklist: what only the in-game menu can do (game schema first, then what the AI found)
    if ($null -ne $Schema) {
        foreach ($ci in @($Schema.checklist)) {
            if ($null -eq $ci -or @($ci.goals) -notcontains [string]$Sess.goal) { continue }
            [void]$manual.Add([ordered]@{ id = [string]$ci.id; text = [string]$ci.text; why = ''; sources = @(); origin = 'kb' })
        }
        if ([string]$Schema.mode -eq 'guide') {
            [void]$manual.Add([ordered]@{ id = 'guide-note'; text = [string]$Schema.note; why = ''; sources = @(); origin = 'kb' })
        }
    }
    foreach ($m in @(Get-VxProp $Parsed 'manual' @())) {
        $tx = Get-VxTunerCleanText (Get-VxProp $m 'text' '') 260
        if (-not $tx -or $manual.Count -ge 24) { continue }
        [void]$manual.Add([ordered]@{ id = ('m-ki-' + $manual.Count); text = $tx; why = (Get-VxTunerCleanText (Get-VxProp $m 'why' '') 200); sources = @(Resolve-VxTunerChangeSources @(Get-VxProp $m 'sources' @()) $titles $known $Seen @() $Schema); origin = 'ki' })
    }
    # ---- launch options: shown as text to copy, never written anywhere
    $lseen = @{}
    if ($null -ne $Schema) {
        foreach ($lo in @($Schema.launchOptions)) { if ($null -ne $lo -and -not $lseen.ContainsKey([string]$lo.text)) { $lseen[[string]$lo.text] = $true; [void]$launch.Add([ordered]@{ text = [string]$lo.text; why = [string]$lo.why; where = [string]$lo.where; origin = 'kb' }) } }
    }
    foreach ($lo in @(Get-VxProp $Parsed 'launch' @())) {
        $tx = ([string](Get-VxProp $lo 'text' '')).Trim()
        if (-not (Test-VxTunerLaunchText $tx)) { if ($tx) { [void]$rejected.Add([ordered]@{ what = (Get-VxTunerCleanText $tx 40); reason = 'Keine sichere Startoption.' }) }; continue }
        if ($lseen.ContainsKey($tx) -or $launch.Count -ge 6) { continue }
        $lseen[$tx] = $true
        [void]$launch.Add([ordered]@{ text = $tx; why = (Get-VxTunerCleanText (Get-VxProp $lo 'why' '') 200); where = 'Im Launcher unter Starteinstellungen eintragen.'; origin = 'ki' })
    }
    # ---- boost effects the AI picked (VELOX 4): only ids the pipeline offered for this game
    $boost = New-Object System.Collections.ArrayList
    $allowedBoost = @{}
    foreach ($b in @(Get-VxProp $Sess 'boostAllowed' @())) { $allowedBoost[[string]$b.id] = $b }
    foreach ($b in @(Get-VxProp $Parsed 'boost' @())) {
        $bid = ([string](Get-VxProp $b 'id' '')).Trim()
        if (-not $bid) { continue }
        if (-not $allowedBoost.ContainsKey($bid)) { [void]$rejected.Add([ordered]@{ what = (Get-VxTunerCleanText $bid 60); reason = 'Kein erlaubter Boost-Effekt für dieses Spiel.' }); continue }
        if (@($boost | Where-Object { [string]$_.id -eq $bid }).Count -gt 0) { continue }
        [void]$boost.Add([ordered]@{ id = $bid; label = [string]$allowedBoost[$bid].label; why = (Get-VxTunerCleanText (Get-VxProp $b 'why' '') 240) })
    }
    # ---- all sources of the plan, de-duplicated
    $all = New-Object System.Collections.ArrayList
    $sk = @{}
    foreach ($list in @(@($changes | ForEach-Object { $_.sources }), @($manual | ForEach-Object { $_.sources }))) {
        foreach ($s in @($list)) { if ($null -ne $s) { foreach ($x in @($s)) { $k = Get-VxTunerUrlKey ([string]$x.url); if (-not $sk.ContainsKey($k)) { $sk[$k] = $true; [void]$all.Add($x) } } } }
    }
    foreach ($s in @(Get-VxProp $Parsed 'sources' @())) {
        $u = ConvertTo-VxTunerSourceUrl (Get-VxProp $s 'url' '')
        if (-not $u) { continue }
        $k = Get-VxTunerUrlKey $u
        if ($sk.ContainsKey($k) -or $all.Count -ge 16) { continue }
        $sk[$k] = $true
        $kb = $known[$k]
        if ($null -ne $kb) { [void]$all.Add([ordered]@{ title = [string]$kb.title; url = [string]$kb.url; kind = [string]$kb.kind; verified = $true }) }
        else { [void]$all.Add([ordered]@{ title = (Get-VxTunerCleanText (Get-VxProp $s 'title' ([uri]$u).Host) 120); url = $u; kind = 'web'; verified = [bool]$Seen.ContainsKey($k) }) }
    }
    $summary = Get-VxTunerCleanText (Get-VxProp $Parsed 'summary' '') 400
    if (-not $summary) { $summary = ('{0} Änderungen für „{1}“.' -f $changes.Count, (Get-VxTunerGoalLabel ([string]$Sess.goal))) }
    return [ordered]@{
        created = (Get-VxNowIso); provider = $Provider; model = $Model; offline = $Offline; summary = $summary
        changes = $changes.ToArray(); manual = $manual.ToArray(); launch = $launch.ToArray(); rejected = $rejected.ToArray(); sources = $all.ToArray(); alreadySet = $already; boost = $boost.ToArray()
    }
}

# ================================================================== offline knowledge base

# The knowledge base as an AI-shaped answer, so it goes through the very same filter.
function New-VxTunerKbParsed($Sess, $Schema) {
    $changes = New-Object System.Collections.ArrayList
    $goal = [string]$Sess.goal
    $tier = [string]$Sess.hardware.tier
    $presets = Get-VxProp $Schema 'presets'
    $whyText = ('Für das Ziel „{0}“ auf {1} empfohlen.' -f (Get-VxTunerGoalLabel ([string]$Sess.goal)), (Get-VxTunerTierText ([string]$Sess.hardware.tier)))
    if ($null -ne $presets) {
        if (-not $presets.ContainsKey($goal)) { if ($presets.ContainsKey('balanced')) { $goal = 'balanced' } elseif ($presets.ContainsKey('fps')) { $goal = 'fps' } }
        $map = Get-VxProp (Get-VxProp $presets $goal) $tier
        foreach ($k in @($map.Keys)) {
            $kd = $null
            foreach ($cfg in @($Schema.configs)) { $x = Get-VxTunerKeyDef $Schema ([string]$cfg.id) ([string]$k); if ($null -ne $x) { $kd = $x; break } }
            if ($null -eq $kd) { continue }
            $v = [string]$map[$k]
            if ($v -eq '$unlimited') { $v = [string](Get-VxProp $kd 'unlimited' '0') }
            elseif ($v -eq '$target') {
                $t = [double]$Sess.targetFps
                if ($goal -eq 'esport') { $t = [double]$Sess.targetFps }
                if ($t -lt [double]$kd.min) { $t = [double]$kd.min }
                if ($t -gt [double]$kd.max) { $t = [double]$kd.max }
                $v = ([string][math]::Round($t))
            }
            $urls = New-Object System.Collections.ArrayList
            $map2 = Get-VxTunerSources $Schema
            foreach ($sid in @($kd.sources)) { $s = $map2[[string]$sid]; if ($null -ne $s) { [void]$urls.Add([string]$s.url) } }
            [void]$changes.Add([ordered]@{ key = [string]$k; to = $v; why = $whyText; effect = ''; tradeoff = ''; risk = 'safe'; sources = $urls.ToArray() })
        }
    }
    $win = New-Object System.Collections.ArrayList
    if ([string]$Sess.analysis.windows.exePath -and $null -ne $Schema -and [string]$Schema.mode -ne 'guide') { [void]$win.Add([ordered]@{ id = 'gpu'; why = ''; effect = ''; sources = @() }) }
    elseif ([string]$Sess.analysis.windows.exePath) { [void]$win.Add([ordered]@{ id = 'gpu'; why = ''; effect = ''; sources = @() }) }
    $tw = @(@($Sess.analysis.tweaks) | ForEach-Object { [ordered]@{ id = [string]$_.id; why = '' } })
    return [ordered]@{ summary = ''; changes = $changes.ToArray(); windows = $win.ToArray(); tweaks = $tw; manual = @(); launch = @(); sources = @() }
}

# ================================================================== providers (web research)

function Get-VxTunerTierText([string]$Tier) {
    foreach ($t in @((Get-VxTunerData).common.tiers)) { if ([string]$t.id -eq $Tier) { return [string]$t.label } }
    return 'deiner Hardware'
}

function Get-VxTunerTimeoutSec { return 420 }

# Reads what really happened in a Claude Code stream-json run and writes it to the job log.
# Returns @{ final; seen (url keys) }.
function Read-VxTunerCliStream([string]$Text) {
    $seen = @{}
    $final = $null
    $searches = 0; $reads = 0
    foreach ($line in @($Text -split "`n")) {
        $l = $line.Trim()
        if (-not $l.StartsWith('{')) { continue }
        $e = $null
        try { $e = ConvertFrom-VxJsonText $l } catch { continue }
        $type = [string](Get-VxProp $e 'type' '')
        if ($type -eq 'assistant') {
            foreach ($b in @(Get-VxProp (Get-VxProp $e 'message') 'content' @())) {
                if ([string](Get-VxProp $b 'type' '') -ne 'tool_use') { continue }
                $name = [string](Get-VxProp $b 'name' ''); $in = Get-VxProp $b 'input'
                if ($name -eq 'WebSearch') { $searches++; Write-VxLog 'info' ('Suche: „{0}“' -f (Get-VxTunerCleanText (Get-VxProp $in 'query' '') 140)) }
                elseif ($name -eq 'WebFetch') {
                    $u = ConvertTo-VxTunerSourceUrl (Get-VxProp $in 'url' '')
                    if ($u) { $reads++; $seen[(Get-VxTunerUrlKey $u)] = $true; Write-VxLog 'info' ('Lese: ' + $u) }
                }
            }
        } elseif ($type -eq 'user') {
            foreach ($b in @(Get-VxProp (Get-VxProp $e 'message') 'content' @())) {
                if ([string](Get-VxProp $b 'type' '') -ne 'tool_result') { continue }
                $c = Get-VxProp $b 'content'
                $txt = ''
                if ($c -is [string]) { $txt = $c } else { foreach ($p in @($c)) { $txt += ' ' + [string](Get-VxProp $p 'text' '') } }
                foreach ($m in [regex]::Matches($txt, 'https://[A-Za-z0-9.\-]+(/[^\s<>"'')\]]*)?')) { $seen[(Get-VxTunerUrlKey $m.Value)] = $true }
            }
        } elseif ($type -eq 'result') { $final = $e }
    }
    Write-VxLog 'info' ('Recherche beendet: {0} Suchen, {1} Seiten gelesen.' -f $searches, $reads)
    return @{ final = $final; seen = $seen; searches = $searches; reads = $reads }
}

function Invoke-VxTunerResearchClaudeCode([string]$System, [string]$User, $Schema) {
    $cli = Find-VxClaudeCli
    if ($null -eq $cli) { throw (Get-VxClaudeCliMissingText) }
    $model = Get-VxClaudeCodeModel
    $label = $model.Substring(0, 1).ToUpperInvariant() + $model.Substring(1)
    $dir = New-VxAiTempDir
    try {
        $sysFile = [IO.Path]::Combine($dir, 'velox-system.txt')
        [IO.File]::WriteAllText($sysFile, $System, (New-Object System.Text.UTF8Encoding($false)))
        $schemaJson = ConvertTo-VxJson $Schema
        $mode = 'full'
        if ($cli.viaCmd) { $mode = 'noschema' }
        Write-VxLog 'info' ('Claude Code ({0}) darf nur im Web suchen und Seiten lesen – keine Dateien, keine Befehle.' -f $label)
        $out = $null
        for ($attempt = 0; $attempt -lt 3; $attempt++) {
            Test-VxCancel
            $cliArgs = @('-p', '--output-format', 'stream-json', '--verbose', '--model', $model)
            $stdin = $User
            if ($mode -eq 'compat') { $stdin = $System + "`n`n---`n`n" + $User }
            else {
                $cliArgs += @('--tools', 'WebSearch,WebFetch', '--allowedTools', 'WebSearch,WebFetch', '--max-turns', '18', '--no-session-persistence', '--setting-sources', '', '--system-prompt-file', $sysFile)
                if ($mode -eq 'full') {
                    $with = @($cliArgs) + @('--json-schema', $schemaJson)
                    if ((Test-VxClaudeShellLaunch) -and (Get-VxClaudeCliLine $cli $with).Length -gt (Get-VxShellCommandLineMax)) { $mode = 'noschema' } else { $cliArgs = $with }
                }
            }
            Write-VxLog 'info' 'Starte die Recherche – das dauert meist 1 bis 4 Minuten.'
            $r = Invoke-VxClaudeCli -Cli $cli -Arguments $cliArgs -StdinText $stdin -TimeoutSec (Get-VxTunerTimeoutSec) -Cwd $dir -Step ('Claude Code ({0}) recherchiert im Web' -f $label) -ProgFrom 0.3 -ProgTo 0.85
            if (-not $r.started) { $m = $r.message; if (-not $m) { $m = 'Claude Code konnte nicht gestartet werden.' }; throw $m }
            if ($r.timedOut) { throw ('Die Recherche hat nach {0} Minuten nicht geantwortet. Versuch es noch einmal oder nimm die Wissensbasis.' -f [int]((Get-VxTunerTimeoutSec) / 60)) }
            $all = ([string]$r.output) + "`n" + ([string]$r.error)
            if ($r.exitCode -ne 0 -and $mode -ne 'compat' -and $all -match "(?i)unknown option|unrecognized option|unknown argument|error: option '") {
                Write-VxLog 'warn' 'Ältere Claude-Code-Version erkannt – neuer Versuch im einfachen Modus. (Tipp: „claude update“ in PowerShell.)'
                $mode = 'compat'; continue
            }
            $st = Read-VxTunerCliStream ([string]$r.output)
            $j = $st.final
            if ($null -eq $j) { throw (Get-VxClaudeCodeErrorText $all $model) }
            if ([bool](Get-VxProp $j 'is_error' $false)) {
                $sub = [string](Get-VxProp $j 'subtype' '')
                if ($mode -eq 'full' -and $sub -match '(?i)structured') { Write-VxLog 'warn' 'Claude Code konnte das Antwortformat nicht einhalten – neuer Versuch ohne festes Schema.'; $mode = 'noschema'; continue }
                if ($sub -match 'max_turns') { throw 'Die Recherche war der KI zu umfangreich (Rundenlimit). Versuch es noch einmal oder nimm die Wissensbasis.' }
                throw (Get-VxClaudeCodeErrorText (([string](Get-VxProp $j 'result' '')) + ' ' + $sub + ' ' + [string]$r.error) $model)
            }
            $out = @{ j = $j; seen = $st.seen }
            break
        }
        if ($null -eq $out) { throw 'Claude Code hat keine gültige Antwort geliefert. Versuch es noch einmal.' }
        $parsed = Get-VxProp $out.j 'structured_output'
        if ($null -eq $parsed -or -not (Test-VxProp $parsed 'changes')) { $parsed = ConvertFrom-VxAiJsonText ([string](Get-VxProp $out.j 'result' '')) }
        if ($null -eq $parsed) { throw 'Claude Code hat keine lesbare Antwort geliefert. Versuch es noch einmal.' }
        $usage = Get-VxProp $out.j 'usage'
        $served = $model
        $mu = Get-VxProp $out.j 'modelUsage'
        if ($null -ne $mu) {
            $names = @()
            if ($mu -is [System.Collections.IDictionary]) { $names = @($mu.Keys) } else { $names = @($mu.PSObject.Properties | ForEach-Object { $_.Name }) }
            $names = @($names | Where-Object { [string]$_ -match '^claude-' })
            if ($names.Count -gt 0) { $served = [string]$names[0] }
        }
        return @{ parsed = $parsed; provider = 'claude-code'; model = $served; seen = $out.seen
            usage = [ordered]@{ input_tokens = Get-VxProp $usage 'input_tokens' 0; output_tokens = Get-VxProp $usage 'output_tokens' 0 } }
    } finally { try { [IO.Directory]::Delete($dir, $true) } catch { $null = $_ } }
}

function Invoke-VxTunerResearchClaudeApi([string]$System, [string]$User) {
    $key = Get-VxClaudeKey
    if (-not $key) { throw 'Es ist noch kein Claude-API-Key hinterlegt. Trag ihn in den Einstellungen unter „KI“ ein.' }
    $model = [string]$global:VxCtx.Settings.claude.model
    if (-not $model) { $model = 'claude-opus-5-5' }
    Write-VxLog 'info' ('Claude ({0}) sucht über die API im Web (Anthropic berechnet 10 $ pro 1000 Suchen plus die normalen Tokens).' -f $model)
    $msgs = New-Object System.Collections.ArrayList
    [void]$msgs.Add([ordered]@{ role = 'user'; content = $User })
    $seen = @{}
    $text = ''
    $searches = 0
    $resp = $null
    for ($round = 0; $round -lt 5; $round++) {
        Test-VxCancel
        Set-VxProgress (0.3 + 0.1 * $round) ('Claude ({0}) recherchiert im Web …' -f $model)
        $body = [ordered]@{ model = $model; max_tokens = 12000; system = $System; messages = $msgs.ToArray()
            tools = @([ordered]@{ type = 'web_search_20250305'; name = 'web_search'; max_uses = 8 }) }
        $resp = Invoke-VxClaudeApi $key $body
        $content = @(Get-VxProp $resp 'content' @())
        foreach ($b in $content) {
            $bt = [string](Get-VxProp $b 'type' '')
            if ($bt -eq 'server_tool_use') { $searches++; Write-VxLog 'info' ('Suche: „{0}“' -f (Get-VxTunerCleanText (Get-VxProp (Get-VxProp $b 'input') 'query' '') 140)) }
            elseif ($bt -eq 'web_search_tool_result') {
                $rc = Get-VxProp $b 'content'
                foreach ($x in @($rc)) {
                    $u = ConvertTo-VxTunerSourceUrl (Get-VxProp $x 'url' '')
                    if ($u) { $seen[(Get-VxTunerUrlKey $u)] = $true; Write-VxLog 'info' ('Gefunden: ' + (Get-VxTunerCleanText (Get-VxProp $x 'title' $u) 90)) }
                }
            }
        }
        $stop = [string](Get-VxProp $resp 'stop_reason' '')
        if ($stop -eq 'pause_turn') { [void]$msgs.Add([ordered]@{ role = 'assistant'; content = $content }); continue }
        if ($stop -eq 'refusal') { throw 'Claude hat diese Anfrage abgelehnt.' }
        if ($stop -eq 'max_tokens') { throw 'Die Antwort von Claude war zu lang und wurde abgeschnitten. Versuch es noch einmal.' }
        $tb = @($content | Where-Object { [string](Get-VxProp $_ 'type' '') -eq 'text' })
        $text = ''
        foreach ($b in $tb) { $text += [string]$b.text + "`n" }
        break
    }
    Write-VxLog 'info' ('Recherche beendet: {0} Suchen.' -f $searches)
    $parsed = ConvertFrom-VxAiJsonText $text
    if ($null -eq $parsed) { throw 'Claude hat keine lesbare Antwort geliefert. Versuch es noch einmal.' }
    $usage = Get-VxProp $resp 'usage'
    return @{ parsed = $parsed; provider = 'claude-api'; model = [string](Get-VxProp $resp 'model' $model); seen = $seen
        usage = [ordered]@{ input_tokens = Get-VxProp $usage 'input_tokens' 0; output_tokens = Get-VxProp $usage 'output_tokens' 0; web_searches = (Get-VxProp (Get-VxProp $usage 'server_tool_use') 'web_search_requests' $searches) } }
}

function Invoke-VxTunerResearchGroq([string]$System, [string]$User) {
    $key = Get-VxGroqKey
    if (-not $key) { throw 'Es ist noch kein Groq-API-Key hinterlegt. Trag ihn in den Einstellungen unter „KI“ ein – er ist kostenlos (console.groq.com/keys).' }
    # Groq's built-in web search ("browser_search") exists for the gpt-oss models; the old compound models are retired
    $model = Get-VxGroqModelSetting
    if ($model -notmatch 'gpt-oss') { $model = 'openai/gpt-oss-120b' }
    Write-VxLog 'info' ('Groq ({0}) sucht mit der eingebauten Websuche.' -f $model)
    Set-VxProgress 0.4 ('Groq ({0}) recherchiert im Web …' -f $model)
    $body = [ordered]@{ model = $model; temperature = 0.2; max_completion_tokens = 6000; tools = @([ordered]@{ type = 'browser_search' }); reasoning_effort = 'medium'
        messages = @([ordered]@{ role = 'system'; content = $System + "`nThe JSON object must have exactly these keys: summary, changes, windows, tweaks, manual, launch, sources." }, [ordered]@{ role = 'user'; content = $User }) }
    $r = $null
    for ($attempt = 0; $attempt -lt 2; $attempt++) {
        Test-VxCancel
        $r = Send-VxHttpRequest -Method 'POST' -Url ((Get-VxGroqBaseUrl) + '/chat/completions') -Headers @{ 'Authorization' = ('Bearer ' + $key) } -Json (ConvertTo-VxJson $body) -TimeoutSec 180 -Service 'Groq' -HostText 'api.groq.com'
        if ($r.status -eq 429 -and $attempt -eq 0 -and [int]$r.retryAfter -ge 0 -and [int]$r.retryAfter -le 20) { Write-VxLog 'warn' 'Groq-Limit kurz erreicht – neuer Versuch.'; Wait-VxAiSeconds ([math]::Max(1, [int]$r.retryAfter)); continue }
        break
    }
    if ($r.status -eq 0) { throw $r.text }
    if ($r.status -eq 401) { throw 'Groq-API-Key ungültig. Bitte prüfe den Key in den Einstellungen.' }
    if ($r.status -eq 429) { throw 'Dein kostenloses Groq-Limit ist gerade aufgebraucht. Versuch es später noch einmal.' }
    if ($r.status -ne 200) { throw ('Groq kann die Websuche gerade nicht nutzen (HTTP {0}): {1}' -f $r.status, (Get-VxApiErrorMessage $r.text)) }
    $j = $null
    try { $j = ConvertFrom-VxJsonText $r.text } catch { $j = $null }
    $ch = @(Get-VxProp $j 'choices' @())
    if ($ch.Count -eq 0) { throw 'Groq hat keine Antwort geliefert.' }
    $msg = Get-VxProp $ch[0] 'message'
    $seen = @{}
    $n = 0
    foreach ($et in @(Get-VxProp $msg 'executed_tools' @())) {
        $q = Get-VxProp (Get-VxProp $et 'arguments' $null) 'query' $null
        if ($null -ne $q) { Write-VxLog 'info' ('Suche: „{0}“' -f (Get-VxTunerCleanText $q 140)) }
        foreach ($x in @(Get-VxProp (Get-VxProp $et 'search_results') 'results' @())) {
            $u = ConvertTo-VxTunerSourceUrl (Get-VxProp $x 'url' '')
            if ($u) { $n++; $seen[(Get-VxTunerUrlKey $u)] = $true; Write-VxLog 'info' ('Gefunden: ' + (Get-VxTunerCleanText (Get-VxProp $x 'title' $u) 90)) }
        }
    }
    Write-VxLog 'info' ('Recherche beendet: {0} Fundstellen.' -f $n)
    $parsed = ConvertFrom-VxAiJsonText ([string](Get-VxProp $msg 'content' ''))
    if ($null -eq $parsed) { throw 'Groq hat kein lesbares JSON geschickt. Versuch es noch einmal oder nimm Claude.' }
    $u = Get-VxProp $j 'usage'
    return @{ parsed = $parsed; provider = 'groq'; model = [string](Get-VxProp $j 'model' $model); seen = $seen
        usage = [ordered]@{ input_tokens = Get-VxProp $u 'prompt_tokens' 0; output_tokens = Get-VxProp $u 'completion_tokens' 0 } }
}

# Testmodus without a fake provider: plays a believable research (also with two things the filter must
# reject, so the "verworfen" path is visible in screenshots and tests).
function Invoke-VxTunerResearchSim($Sess, $Schema, [string]$Provider) {
    $ctx = $global:VxCtx
    $q = ('{0} best graphics settings {1}' -f [string]$Sess.game.fullName, [string]$Sess.hardware.gpu)
    $steps = @(('Suche: „{0}“' -f $q), 'Gefunden: Offizieller Grafik-Guide', 'Lese: den offiziellen Grafik-Guide', ('Suche: „{0} FPS stutter fix {1}“' -f [string]$Sess.game.name, (Get-Date).ToString('yyyy')), 'Lese: einen Community-Test mit Messwerten', 'Prüfe: Vergleiche die Empfehlungen mit deinen Einstellungen')
    $i = 0
    foreach ($s in $steps) {
        $i++
        Test-VxCancel
        Set-VxProgress (0.3 + 0.5 * $i / $steps.Count) $s
        Write-VxLog 'info' $s
        if (-not $ctx.ContainsKey('TunerFast')) { Start-Sleep -Milliseconds 450 }
    }
    $p = New-VxTunerKbParsed $Sess $Schema
    $p.summary = ('Testmodus (simulierte KI-Antwort): Empfehlungen für {0} auf deinem PC ({1}).' -f [string]$Sess.game.name, (Get-VxTunerTierText ([string]$Sess.hardware.tier)))
    $first = @($p.changes)
    if ($first.Count -gt 0) { $p.changes = @(@($first) + @([ordered]@{ key = 'graphics/NotInTheSchema'; to = '3'; why = 'Testmodus: eine Einstellung, die es nicht gibt.'; effect = ''; tradeoff = ''; risk = 'safe'; sources = @() }, [ordered]@{ key = [string]$first[0].key; to = '99'; why = 'Doppelt – wird verworfen.'; effect = ''; tradeoff = ''; risk = 'safe'; sources = @() })) }
    $p.tweaks = @(@($p.tweaks) + @([ordered]@{ id = 'security.vbs-off'; why = 'Testmodus: nicht erlaubt.' }))
    $p.manual = @([ordered]@{ text = 'Im Spiel unter Grafik die Auflösungsskalierung auf 100 % lassen.'; why = 'Testmodus: Hinweis aus dem simulierten Guide.'; sources = @() })
    return @{ parsed = $p; provider = $Provider; model = 'Testmodus'; seen = @{}; simulated = $true; usage = $null }
}

# ================================================================== job tuner-research

function Resolve-VxTunerProvider([string]$Wanted) {
    $ids = Get-VxAiProviderIds
    if ($Wanted -and $ids -contains $Wanted) { return $Wanted }
    $set = ''
    try { $set = [string]$global:VxCtx.Settings.ai.provider } catch { $set = '' }
    if ($set -and $ids -contains $set) { return $set }
    if ($null -ne (Find-VxClaudeCli)) { return 'claude-code' }
    if (Test-VxGroqKey) { return 'groq' }
    if (Test-VxClaudeKey) { return 'claude-api' }
    return 'offline'
}

# params: sessionId, provider ('' = the one from the settings)
function Invoke-VxTunerResearchJob($Params) {
    $ctx = $global:VxCtx
    $s = Get-VxTunerSessionOrThrow $Params
    $schema = $null
    if ($s.schemaId) { $schema = Get-VxTunerGame ([string]$s.schemaId) }
    $provider = Resolve-VxTunerProvider ([string](Get-VxProp $Params 'provider' ''))
    if ($provider -eq 'claude-api' -and -not (Test-VxClaudeKey)) { throw 'Es ist noch kein Claude-API-Key hinterlegt. Trag ihn in den Einstellungen unter „KI“ ein.' }
    if ($provider -eq 'groq' -and -not (Test-VxGroqKey)) { throw 'Es ist noch kein Groq-API-Key hinterlegt. Trag ihn in den Einstellungen unter „KI“ ein – er ist kostenlos (console.groq.com/keys).' }
    $payload = New-VxTunerResearchPayload $s $schema
    $sent = ConvertTo-VxJson $payload
    $name = Get-VxAiProviderName $provider
    $res = $null
    $fallback = $null
    Set-VxProgress 0.1 'Bereite die Recherche vor …'
    if ($provider -ne 'offline') {
        Write-VxLog 'info' 'Nur Hardware-Daten, Spielname und die Werte der freigegebenen Einstellungen gehen an die KI – keine Namen, keine Pfade, keine Dateien.'
        $user = "Game, goal, hardware and the settings you may change:`n`n" + $sent
        $live = (-not $ctx.Simulate) -or $ctx.ContainsKey('TestTunerLive')
        try {
            if (-not $live) { $res = Invoke-VxTunerResearchSim $s $schema $provider }
            else {
                $sys = (Get-VxTunerResearchRules) + "`n`nJSON schema of your answer:`n" + (ConvertTo-VxJson (Get-VxTunerResearchSchema))
                switch ($provider) {
                    'claude-code' { $res = Invoke-VxTunerResearchClaudeCode $sys $user (Get-VxTunerResearchSchema) }
                    'claude-api' { $res = Invoke-VxTunerResearchClaudeApi $sys $user }
                    'groq' { $res = Invoke-VxTunerResearchGroq $sys $user }
                }
            }
        } catch {
            $msg = [string]$_.Exception.Message
            if ($msg -eq 'VX_CANCELLED') { throw }
            $msg = Remove-VxStackText $msg
            Write-VxLog 'warn' ('{0}: {1}' -f $name, $msg)
            Write-VxLog 'info' 'Nehme stattdessen die eingebaute Wissensbasis (ohne Websuche).'
            $fallback = [ordered]@{ provider = $provider; error = $msg }
            $res = $null
        }
    }
    $offline = ($null -eq $res)
    if ($offline) {
        Set-VxProgress 0.5 'Lese die Wissensbasis …'
        $kb = New-VxTunerKbParsed $s $schema
        Write-VxLog 'info' ('Wissensbasis: Empfehlung für {0}, Ziel „{1}“, Hardware-Stufe „{2}“.' -f [string]$s.game.name, (Get-VxTunerGoalLabel ([string]$s.goal)), (Get-VxTunerTierText ([string]$s.hardware.tier)))
        $res = @{ parsed = $kb; provider = 'offline'; model = 'Wissensbasis'; seen = @{}; usage = $null }
    }
    Set-VxProgress 0.9 'Prüfe jeden Vorschlag gegen die Freigabeliste des Spiels …'
    $plan = ConvertTo-VxTunerPlan $s $schema $res.parsed ([string]$res.provider) ([string]$res.model) $res.seen $offline
    foreach ($r in @($plan.rejected)) { Write-VxLog 'warn' ('Verworfen: {0} – {1}' -f $r.what, $r.reason) }
    $plan['simulated'] = [bool](Get-VxProp $res 'simulated' $false)
    $plan['usage'] = $res.usage
    $plan['fallback'] = $fallback
    $plan['sent'] = $sent
    # what happened during the research, kept for the plan screen ("Protokoll der Recherche")
    $plog = New-Object System.Collections.ArrayList
    try {
        $jb = $global:VxJob
        if ($null -ne $jb) { foreach ($l in @($jb.log.ToArray())) { if ($plog.Count -lt 80) { [void]$plog.Add([ordered]@{ level = [string]$l.level; msg = [string]$l.msg }) } } }
    } catch { $null = $_ }
    $plan['log'] = $plog.ToArray()
    $s['plan'] = $plan
    $s['provider'] = [string]$res.provider
    $s['status'] = 'planned'
    Add-VxTunerHistory $s ('Plan von {0}: {1} Änderungen, {2} Quellen' -f $(if ($offline) { 'der Wissensbasis' } else { $name }), @($plan.changes).Count, @($plan.sources).Count)
    Save-VxTunerSession $s
    Write-VxLog 'ok' ('Plan fertig: {0} Änderungen, {1} manuelle Hinweise, {2} Quellen.' -f @($plan.changes).Count, @($plan.manual).Count, @($plan.sources).Count)
    Set-VxProgress 1 'Fertig'
    return [ordered]@{ session = (Get-VxTunerSessionDto $s) }
}

# ================================================================== decision after a measurement

# Looks at the NACHHER comparison of a round and says what to do. Honest: no measurable effect is said so.
function Get-VxTunerDecisionFor($S, $Round) {
    $cmp = Get-VxProp $Round 'compare'
    $rounds = @(Get-VxProp $S 'rounds' @()).Count
    $canNext = ($rounds -lt 3)
    if ($null -eq $cmp) { return [ordered]@{ action = 'none'; text = 'Ohne VORHER-Messung kann VELOX diese Runde nicht beurteilen.'; revertIds = @(); canNextRound = $canNext } }
    $metrics = @(Get-VxProp $cmp 'metrics' @())
    $avg = $metrics | Where-Object { [string]$_.id -eq 'avgFps' } | Select-Object -First 1
    $low = $metrics | Where-Object { [string]$_.id -eq 'low1' } | Select-Object -First 1
    $verdict = [string](Get-VxProp $cmp 'verdict' 'same')
    $lowWorse = ($null -ne $low -and [bool]$low.significant -and $low.better -eq $false)
    $lowBetter = ($null -ne $low -and [bool]$low.significant -and $low.better -eq $true)
    $active = @(Get-VxTunerActiveChanges $S | Where-Object { @($Round.changeIds) -contains [string]$_.id })
    $files = @($active | Where-Object { [string]$_.kind -eq 'file' })
    $byBlame = @($files | Sort-Object -Property @{ Expression = { [int]$_.suspect }; Descending = $true }, @{ Expression = { [int]$_.impact }; Descending = $true })
    $vc = Get-VxProp $Round 'valuesCheck'
    $resetNote = ''
    if ($null -ne $vc -and @($vc.reset).Count -gt 0) { $resetNote = (' Achtung: Das Spiel hat {0} Werte wieder zurückgesetzt – die Messung zeigt dann nur einen Teil.' -f @($vc.reset).Count) }
    if ($verdict -eq 'worse' -or ($lowWorse -and $verdict -ne 'better')) {
        $ids = @($byBlame | Select-Object -First 2 | ForEach-Object { [string]$_.id })
        if ($rounds -ge 3 -or $ids.Count -eq 0) {
            return [ordered]@{ action = 'revert-all'; text = ('Es ist nicht besser geworden. VELOX empfiehlt, alles zurückzusetzen und es beim Original zu lassen.' + $resetNote); revertIds = @($active | ForEach-Object { [string]$_.id }); canNextRound = $false }
        }
        $labels = (@($byBlame | Select-Object -First 2 | ForEach-Object { [string]$_.label }) -join ' und ')
        return [ordered]@{ action = 'revert-some'; text = ('Schlechter als vorher. Am ehesten schuld: {0}. VELOX empfiehlt, das zurückzunehmen und in Runde {1} noch einmal zu messen.{2}' -f $labels, ($rounds + 1), $resetNote); revertIds = $ids; canNextRound = $canNext }
    }
    if ($verdict -eq 'better' -and $lowWorse) {
        $ids = @($byBlame | Select-Object -First 1 | ForEach-Object { [string]$_.id })
        if ($ids.Count -gt 0) {
            $lab = [string]@($byBlame)[0].label
            return [ordered]@{ action = 'revert-some'; text = ('Mehr FPS, aber die 1 % Lows sind schlechter – es ruckelt öfter. Am ehesten schuld: {0}. VELOX empfiehlt, nur das zurückzunehmen.{1}' -f $lab, $resetNote); revertIds = $ids; canNextRound = $canNext }
        }
    }
    if ($verdict -eq 'better') {
        return [ordered]@{ action = 'keep'; text = ('Behalten: {0}{1}' -f [string]$cmp.text, $resetNote); revertIds = @(); canNextRound = $false }
    }
    # same: no measurable effect - quality cuts without a measurable gain go back, the rest is harmless
    $cuts = @($files | Where-Object { [bool]$_.lowersQuality -and [int]$_.impact -ge 1 })
    if ($lowBetter) { return [ordered]@{ action = 'keep'; text = ('Die FPS sind gleich, aber es ruckelt seltener (1 % Lows besser). Behalten.' + $resetNote); revertIds = @(); canNextRound = $false } }
    if ($cuts.Count -gt 0) {
        return [ordered]@{ action = 'revert-some'; text = ('Kein messbarer Unterschied (innerhalb der Messschwankung). Die Grafik-Kürzungen bringen dir also nichts – VELOX empfiehlt, diese {0} zurückzunehmen und die schönere Optik zu behalten.{1}' -f $cuts.Count, $resetNote); revertIds = @($cuts | ForEach-Object { [string]$_.id }); canNextRound = $canNext }
    }
    return [ordered]@{ action = 'keep'; text = ('Kein messbarer Unterschied, aber die Änderungen kosten dich auch nichts. Du kannst sie behalten oder alles zurücksetzen.' + $resetNote); revertIds = @(); canNextRound = $false }
}
